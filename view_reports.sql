USE banking_fraud;

CREATE OR REPLACE VIEW vw_suspicious_transactions AS
SELECT
  fa.created_ts      AS alert_time,
  fa.rule_code,
  fa.alert_reason,
  fa.score,
  t.transaction_id,
  t.txn_ts,
  t.transaction_type,
  t.amount,
  t.channel,
  t.location_city,
  c.customer_id,
  c.name            AS customer_name,
  a.account_id,
  a.account_type,
  a.balance         AS current_balance
FROM fraud_alerts fa
JOIN transactions t ON t.transaction_id = fa.transaction_id
JOIN accounts a     ON a.account_id = t.account_id
JOIN customers c    ON c.customer_id = a.customer_id
ORDER BY fa.created_ts DESC;
