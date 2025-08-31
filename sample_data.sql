USE banking_fraud;

-- Customers
INSERT INTO customers (name, email, phone) VALUES
('Aarav Mehta', 'aarav@example.com', '9876500001'),
('Aditi Rao',   'aditi@example.com', '9876500002');

-- Accounts
INSERT INTO accounts (customer_id, account_type, opening_balance, balance)
VALUES
(1, 'savings',  20000, 20000),
(1, 'checking', 10000, 10000),
(2, 'savings',  50000, 50000);

-- Helper procedure for transfers
DELIMITER $$
DROP PROCEDURE IF EXISTS make_transfer $$
CREATE PROCEDURE make_transfer(
  IN p_from INT, IN p_to INT, IN p_amount DECIMAL(18,2),
  IN p_ts DATETIME, IN p_note VARCHAR(255)
)
BEGIN
  INSERT INTO transactions(account_id, transaction_type, amount, txn_ts, channel, counterparty_account_id, note)
  VALUES (p_from, 'transfer_out', p_amount, p_ts, 'ONLINE', p_to, p_note);

  INSERT INTO transactions(account_id, transaction_type, amount, txn_ts, channel, counterparty_account_id, note)
  VALUES (p_to, 'transfer_in',  p_amount, p_ts, 'ONLINE', p_from, p_note);
END $$
DELIMITER ;

-- Transactions (with suspicious patterns)
INSERT INTO transactions(account_id, transaction_type, amount, txn_ts, channel, location_city, note)
VALUES
(1, 'deposit',     15000, NOW() - INTERVAL 8 DAY,  'BRANCH', 'Mumbai', 'Salary'),
(1, 'withdrawal',   6000, NOW() - INTERVAL 1 DAY,  'ATM',    'Mumbai', 'ATM cash'),
(1, 'withdrawal',  52000, NOW() - INTERVAL 2 HOUR, 'ATM',    'Mumbai', 'Large cash'), -- high value
(1, 'withdrawal',    999, NOW() - INTERVAL 70 MINUTE, 'POS', 'Mumbai', 'Small spend'),
(2, 'deposit',     20000, NOW() - INTERVAL 9 DAY,   'BRANCH','Delhi',  'Salary'),
(2, 'withdrawal',   3000, NOW() - INTERVAL 20 MINUTE,'POS',  'Delhi',  'Shopping'),
(2, 'withdrawal',   3000, NOW() - INTERVAL 12 MINUTE,'POS',  'Delhi',  'Shopping'),
(2, 'withdrawal',   3000, NOW() - INTERVAL 5 MINUTE, 'POS',  'Delhi',  'Shopping');   -- repeats

CALL make_transfer(2, 1, 45000, NOW() - INTERVAL 3 DAY, 'Big transfer');
