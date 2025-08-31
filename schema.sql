-- ========================
-- Banking Fraud Detection
-- Schema + Trigger + Params
-- ========================

DROP DATABASE IF EXISTS banking_fraud;
CREATE DATABASE banking_fraud;
USE banking_fraud;

-- Customers
CREATE TABLE customers (
  customer_id INT PRIMARY KEY AUTO_INCREMENT,
  name        VARCHAR(100) NOT NULL,
  email       VARCHAR(120) UNIQUE,
  phone       VARCHAR(20)
);

-- Accounts
CREATE TABLE accounts (
  account_id        INT PRIMARY KEY AUTO_INCREMENT,
  customer_id       INT NOT NULL,
  account_type      ENUM('savings','checking') NOT NULL,
  opening_balance   DECIMAL(18,2) NOT NULL DEFAULT 0,
  balance           DECIMAL(18,2) NOT NULL DEFAULT 0,
  status            ENUM('active','blocked','closed') NOT NULL DEFAULT 'active',
  created_at        DATETIME NOT NULL DEFAULT NOW(),
  FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- Transactions
CREATE TABLE transactions (
  transaction_id BIGINT PRIMARY KEY AUTO_INCREMENT,
  account_id     INT NOT NULL,
  transaction_type ENUM('deposit','withdrawal','transfer_out','transfer_in') NOT NULL,
  amount         DECIMAL(18,2) NOT NULL CHECK (amount >= 0),
  txn_ts         DATETIME NOT NULL,
  channel        ENUM('ATM','POS','ONLINE','BRANCH') DEFAULT 'ONLINE',
  location_city  VARCHAR(80),
  counterparty_account_id INT NULL,
  note           VARCHAR(255),
  FOREIGN KEY (account_id) REFERENCES accounts(account_id)
);

CREATE INDEX idx_txn_account_ts   ON transactions(account_id, txn_ts);
CREATE INDEX idx_txn_type_amount  ON transactions(transaction_type, amount);

-- Fraud alerts
CREATE TABLE fraud_alerts (
  alert_id       BIGINT PRIMARY KEY AUTO_INCREMENT,
  transaction_id BIGINT NOT NULL,
  rule_code      VARCHAR(40) NOT NULL,
  alert_reason   VARCHAR(255) NOT NULL,
  score          INT NOT NULL DEFAULT 50,
  created_ts     DATETIME NOT NULL DEFAULT NOW(),
  UNIQUE KEY uk_alert (transaction_id, rule_code),
  FOREIGN KEY (transaction_id) REFERENCES transactions(transaction_id)
);

-- Parameters (tunable thresholds)
CREATE TABLE parameters (
  param_name  VARCHAR(64) PRIMARY KEY,
  param_value VARCHAR(64) NOT NULL
);

INSERT INTO parameters (param_name, param_value) VALUES
('high_withdrawal_threshold', '50000'),
('velocity_txn_count',        '3'),
('velocity_minutes',          '2'),
('repeat_amount_count',       '3'),
('repeat_amount_minutes',     '10'),
('spike_lookback_days',       '14'),
('spike_multiplier',          '3'),
('lookback_days',             '30');

-- Trigger to auto-update balances
DELIMITER $$
DROP TRIGGER IF EXISTS trg_txn_after_insert $$
CREATE TRIGGER trg_txn_after_insert
AFTER INSERT ON transactions
FOR EACH ROW
BEGIN
  DECLARE delta DECIMAL(18,2);
  IF NEW.transaction_type IN ('deposit','transfer_in') THEN
    SET delta = NEW.amount;
  ELSEIF NEW.transaction_type IN ('withdrawal','transfer_out') THEN
    SET delta = -NEW.amount;
  ELSE
    SET delta = 0;
  END IF;

  UPDATE accounts
  SET balance = balance + delta
  WHERE account_id = NEW.account_id;
END $$
DELIMITER ;
