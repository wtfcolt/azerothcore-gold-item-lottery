-- By Colt/wtfcolt
--=========================================================
-- Weekly Lottery System
--=========================================================

local Lottery = {}
Lottery.NPC_ID = 900001

local GOSSIP_MAIN = 100
local GOSSIP_BUY_1 = 101
local GOSSIP_BUY_5 = 102
local GOSSIP_BUY_10 = 103
local GOSSIP_BUY_25 = 104
local GOSSIP_BUY_100 = 105

local DRAW_IN_PROGRESS = false

----------------------------------------------------------
-- CONFIG
----------------------------------------------------------

Lottery.TICKET_COST = 10000   -- 1g
Lottery.DEFAULT_POT = 1000000 -- 100g

Lottery.RARE_ITEMS =
{
    { item = 40752, count = 50 }, -- Sheckel
    { item = 49284, count = 1 },  -- Swift Spectral Tiger
    { item = 54068, count = 1 },  -- Wooly White Rhino
    { item = 35225, count = 1 },  -- X-51 Nether-Rocket X-TREME
    { item = 49290, count = 1 },  -- Magic Rooster Egg
    { item = 37719, count = 1 },  -- Swift Zhevra
    { item = 43599, count = 1 },  -- Big Blizzard Bear
    { item = 43962, count = 1 },  -- White Polar Bear
    { item = 44234, count = 1 },  -- Reins of the Traveler's Tundra Mammoth
    { item = 43959, count = 1 },  -- Reins of the Grand Black War Mammoth
    { item = 43958, count = 1 },  -- Reins of the Grand Ice Mammoth
    { item = 44225, count = 1 },  -- Reins of the Armored Brown Bear
    { item = 44224, count = 1 },  -- Reins of the Black War Bear
    { item = 41508, count = 1 },  -- Mechano-hog
    { item = 8630,  count = 1 },  -- Bengal Tiger
}

----------------------------------------------------------
-- TIME
----------------------------------------------------------

local function Now() return os.time() end
local function GetHour() return tonumber(os.date("%H", Now())) end
local function GetWeekday() return tonumber(os.date("%w", Now())) end

----------------------------------------------------------
-- GOLD
----------------------------------------------------------

local function N(v) return tonumber(v) or 0 end
local function CopperToGold(c) return math.floor(N(c) / 10000) end
local function GoldToCopper(g) return N(g) * 10000 end

----------------------------------------------------------
-- ITEM
----------------------------------------------------------

local function ChooseFeaturedItem()
    return Lottery.RARE_ITEMS[math.random(#Lottery.RARE_ITEMS)]
end

----------------------------------------------------------
-- NEXT DRAW
----------------------------------------------------------

local function CalculateNextDraw()
    local now = Now()
    local WEEK = 7 * 24 * 60 * 60

    local date = os.date("*t", now)
    local daysUntilSunday = (7 - GetWeekday()) % 7

    date.day = date.day + daysUntilSunday
    date.hour = 18
    date.min = 0
    date.sec = 0

    local draw = os.time(date)
    if draw <= now then draw = draw + WEEK end

    return draw
end

----------------------------------------------------------
-- INIT
----------------------------------------------------------

local function InitializeLottery()
    local q = CharDBQuery("SELECT id FROM lottery_state WHERE id = 1")
    if q then return end

    local reward = ChooseFeaturedItem()
    local drawTime = CalculateNextDraw()

    CharDBExecute(string.format([[
        INSERT INTO lottery_state
        (id, current_pot, featured_item, featured_count, draw_time, last_announcement_hour)
        VALUES
        (1, %u, %u, %u, %u, 0)
    ]],
        Lottery.DEFAULT_POT,
        reward.item,
        reward.count,
        drawTime
    ))

    print("[Lottery] Initialized.")
end

----------------------------------------------------------
-- STATE
----------------------------------------------------------

local function U(q, i)
    return tonumber(q:GetString(i)) or 0
end

function Lottery.GetState()
    local q = CharDBQuery([[
        SELECT current_pot, featured_item, featured_count, draw_time, last_announcement_hour
        FROM lottery_state
        WHERE id = 1
    ]])

    if not q then return nil end

    return {
        pot = U(q, 0),
        featuredItem = U(q, 1),
        featuredCount = U(q, 2),
        drawTime = U(q, 3),
        lastHour = U(q, 4)
    }
end

function Lottery.SaveState(state)
    CharDBExecute(string.format([[
        UPDATE lottery_state
        SET current_pot=%u,
            featured_item=%u,
            featured_count=%u,
            draw_time=%u,
            last_announcement_hour=%u
        WHERE id=1
    ]],
        state.pot,
        state.featuredItem,
        state.featuredCount or 1,
        state.drawTime,
        state.lastHour
    ))
end

----------------------------------------------------------
-- SAFETY HELPERS
----------------------------------------------------------

local function BuildNewState()
    local reward = ChooseFeaturedItem()
    return {
        pot = Lottery.DEFAULT_POT,
        featuredItem = reward.item,
        featuredCount = reward.count or 1,
        drawTime = CalculateNextDraw(),
        lastHour = 0
    }
end

local function RepairState(state)
    if not state then return BuildNewState() end

    if not state.drawTime or state.drawTime < 1 then
        state.drawTime = CalculateNextDraw()
    end

    if not state.pot or state.pot < 0 then
        state.pot = Lottery.DEFAULT_POT
    end

    if not state.featuredItem or state.featuredItem == 0 then
        local r = ChooseFeaturedItem()
        state.featuredItem = r.item
        state.featuredCount = r.count or 1
    end

    return state
end

local function EnsureLotteryState()
    local state = Lottery.GetState()
    if state and state.drawTime and state.drawTime > 0 then
        return state
    end

    local newState = BuildNewState()
    Lottery.SaveState(newState)
    return newState
end

----------------------------------------------------------
-- FORCE CYCLE (MOVED UP - FIXED SCOPE BUG)
----------------------------------------------------------

local function ForceNextLotteryCycle()
    CharDBExecute("DELETE FROM lottery_tickets")

    local reward = ChooseFeaturedItem()

    Lottery.SaveState({
        pot = Lottery.DEFAULT_POT,
        featuredItem = reward.item,
        featuredCount = reward.count or 1,
        drawTime = CalculateNextDraw(),
        lastHour = 0
    })
end

----------------------------------------------------------
-- MAIN LOOP
----------------------------------------------------------

local function LotteryUpdate()
    local state = EnsureLotteryState()
    state = RepairState(state)

    Lottery.SaveState(state)

    if state.drawTime <= Now() then
        print("[Lottery] Auto-recovery draw triggered")
        Lottery.PerformDraw()
    end
end

CreateLuaEvent(LotteryUpdate, 600000, 0)

----------------------------------------------------------
-- STARTUP
----------------------------------------------------------

InitializeLottery()
print("[Lottery] Loaded.")

----------------------------------------------------------
-- OPEN CHECK
----------------------------------------------------------

local function IsLotteryOpen(state)
    if not state or not state.drawTime then return true end
    if state.drawTime <= 0 then return true end
    return Now() < state.drawTime
end

----------------------------------------------------------
-- TICKETS
----------------------------------------------------------

local function GetPlayerTickets(guid)
    local q = CharDBQuery(string.format(
        "SELECT COUNT(*) FROM lottery_tickets WHERE guid=%u",
        guid
    ))
    if not q then return 0 end
    return q:GetUInt32(0)
end

local function InsertTickets(guid, account, amount)
    local values = {}
    for i = 1, amount do
        table.insert(values, string.format("(%u,%u,%u)", guid, account, Now()))
    end
    CharDBExecute("INSERT INTO lottery_tickets (guid,account,purchased) VALUES " .. table.concat(values, ","))
end

----------------------------------------------------------
-- BUY
----------------------------------------------------------

local function BuyTickets(player, amount)
    local state = Lottery.GetState()
    if not state then return end

    state = RepairState(state)

    if not IsLotteryOpen(state) then
        player:SendBroadcastMessage("Lottery is closed for this week.")
        return
    end

    local guid = player:GetGUIDLow()
    local account = player:GetAccountId()

    local cost = Lottery.TICKET_COST * amount

    if player:GetCoinage() < cost then
        player:SendBroadcastMessage("You do not have enough gold.")
        return
    end

    player:ModifyMoney(-cost)

    state.pot = state.pot + math.floor(cost * 0.9)

    InsertTickets(guid, account, amount)

    Lottery.SaveState(state)

    player:SendBroadcastMessage(string.format(
        "You purchased %d lottery tickets.",
        amount
    ))
end

----------------------------------------------------------
-- GOSSIP
----------------------------------------------------------

local function ShowMainMenu(event, player, creature)
    player:GossipClearMenu()

    local state = Lottery.GetState()
    if not state then return end

    local tickets = GetPlayerTickets(player:GetGUIDLow())

    player:GossipMenuAddItem(0, "|cff0033CCWeekly Drawing: Sundays @ 6:00 PM EST|r", 0, 0)
    player:GossipMenuAddItem(0,
        string.format("Current Jackpot: %d gold", CopperToGold(state.pot)), 0, 0)

    local itemLink = GetItemLink and GetItemLink(state.featuredItem)
        or GetItemInfo and GetItemInfo(state.featuredItem)
        or ("Item #" .. state.featuredItem)

    player:GossipMenuAddItem(0,
        string.format("Featured Reward: %s x%d", itemLink, state.featuredCount or 1), 0, 0)

    player:GossipMenuAddItem(0,
        string.format("Your Tickets: %d", tickets), 0, 0)

    player:GossipMenuAddItem(0, "Buy 1 Ticket - 1g", 0, GOSSIP_BUY_1)
    player:GossipMenuAddItem(0, "Buy 5 Tickets - 5g", 0, GOSSIP_BUY_5)
    player:GossipMenuAddItem(0, "Buy 10 Tickets - 10g", 0, GOSSIP_BUY_10)
    player:GossipMenuAddItem(0, "Buy 25 Tickets - 25g", 0, GOSSIP_BUY_25)

    player:GossipSendMenu(1, creature)
end

local function OnGossipSelect(event, player, creature, sender, intid)
    if intid == GOSSIP_BUY_1 then
        BuyTickets(player, 1)
    elseif intid == GOSSIP_BUY_5 then
        BuyTickets(player, 5)
    elseif intid == GOSSIP_BUY_10 then
        BuyTickets(player, 10)
    elseif intid == GOSSIP_BUY_25 then
        BuyTickets(player, 25)
    elseif intid == GOSSIP_BUY_100 then
        BuyTickets(player, 100)
    end

    player:GossipComplete()
end

----------------------------------------------------------
-- DRAW
----------------------------------------------------------

function Lottery.PerformDraw()
    if DRAW_IN_PROGRESS then return end
    DRAW_IN_PROGRESS = true

    local success, err = pcall(function()
        local state = Lottery.GetState()
        if not state then error("Missing lottery state") end

        local q = CharDBQuery("SELECT guid FROM lottery_tickets")
        local tickets = {}

        if q then
            repeat
                table.insert(tickets, q:GetUInt32(0))
            until not q:NextRow()
        end

        local total = #tickets

        if total == 0 then
            SendWorldMessage("|cffFFD700Lottery|r: No tickets sold. Jackpot rolls over!")
            ForceNextLotteryCycle()
            DRAW_IN_PROGRESS = false
            return
        end

        local winnerGUID = tickets[math.random(1, total)]

        local winnerName = "Offline Player"
        local winner = GetPlayerByGUID(winnerGUID)
        if winner then winnerName = winner:GetName() end

        local jackpot = state.pot
        local item = state.featuredItem
        local count = state.featuredCount or 1

        SendMail(
            "Lottery Winner!",
            string.format("Jackpot: %d gold", CopperToGold(jackpot)),
            winnerGUID, 0, 61, 0,
            jackpot, 0,
            item, count
        )

        local itemName = GetItemLink and GetItemLink(item)
            or GetItemInfo and GetItemInfo(item)
            or ("Item #" .. item)

        SendWorldMessage(string.format(
            "|cffFFD700Lottery Winner|r: %s won %d gold and %s x%d!",
            winnerName,
            CopperToGold(jackpot),
            itemName,
            count
        ))

        CharDBExecute("DELETE FROM lottery_tickets")

        ForceNextLotteryCycle()
    end)

    if not success then
        print("[Lottery ERROR]: " .. tostring(err))
        ForceNextLotteryCycle()
    end

    DRAW_IN_PROGRESS = false
    print("[Lottery] Draw completed.")
end

RegisterCreatureGossipEvent(Lottery.NPC_ID, 1, ShowMainMenu)
RegisterCreatureGossipEvent(Lottery.NPC_ID, 2, OnGossipSelect)

print("[Lottery] Registering NPC gossip for entry: " .. tostring(Lottery.NPC_ID))
