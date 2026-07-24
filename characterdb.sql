-- Weekly Lottery State

DROP TABLE IF EXISTS `lottery_state`;

CREATE TABLE `lottery_state` (
    `id` TINYINT UNSIGNED NOT NULL,
    `current_pot` INT UNSIGNED NOT NULL DEFAULT 1000000,
    `featured_item` INT UNSIGNED NOT NULL DEFAULT 0,
    `featured_count` INT UNSIGNED NOT NULL DEFAULT 1,
    `draw_time` INT UNSIGNED NOT NULL DEFAULT 0,
    `last_announcement_hour` TINYINT UNSIGNED NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;


-- Lottery Tickets
DROP TABLE IF EXISTS `lottery_tickets`;

CREATE TABLE `lottery_tickets` (
    `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `guid` INT UNSIGNED NOT NULL,
    `account` INT UNSIGNED NOT NULL,
    `purchased` INT UNSIGNED NOT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_guid` (`guid`),
    KEY `idx_account` (`account`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8;
