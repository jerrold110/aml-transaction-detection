USE aml;

CREATE TABLE accounts (
    bank_name VARCHAR(128) NOT NULL,
    bank_id VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    account_number VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    entity_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    entity_name VARCHAR(128) NOT NULL,
    PRIMARY KEY (bank_id, account_number)
);

CREATE TABLE transactions (
    transaction_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT PRIMARY KEY,
    ts DATETIME NOT NULL,
    from_bank VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    from_account VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    to_bank VARCHAR(16) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    to_account VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    amount_received DECIMAL(24, 6) NOT NULL,
    receiving_currency VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    amount_paid DECIMAL(24, 6) NOT NULL,
    payment_currency VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    payment_format VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    is_launder TINYINT UNSIGNED NOT NULL CHECK (is_launder IN (0, 1)),
    pattern_type VARCHAR(24) CHARACTER SET ascii COLLATE ascii_bin,
    pattern_attempt_id INT UNSIGNED
);

LOAD DATA INFILE '/var/lib/mysql-files/HI-Small_accounts.csv'
INTO TABLE accounts CHARACTER SET utf8mb4
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY '"'
LINES TERMINATED BY '\n' IGNORE 1 LINES
(bank_name, bank_id, account_number, entity_id, @entity_name)
SET entity_name = TRIM(TRAILING '\r' FROM @entity_name);

LOAD DATA INFILE '/var/lib/mysql-files/transactions.csv'
INTO TABLE transactions CHARACTER SET ascii
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' ESCAPED BY '"'
LINES TERMINATED BY '\n' IGNORE 1 LINES
(@ts, from_bank, from_account, to_bank, to_account, amount_received,
 receiving_currency, amount_paid, payment_currency, payment_format, is_launder, @pattern_type, @pattern_attempt_id)
SET ts = STR_TO_DATE(@ts, '%Y/%m/%d %H:%i'),
    pattern_type = NULLIF(@pattern_type, ''),
    pattern_attempt_id = NULLIF(@pattern_attempt_id, '');

ALTER TABLE transactions
    ADD INDEX ix_sender_time (from_bank, from_account, ts),
    ADD INDEX ix_recipient_time (to_bank, to_account, ts),
    ADD INDEX ix_time (ts),
    ADD INDEX ix_format_time (payment_format, ts),
    ADD INDEX ix_pattern_type (pattern_type);
