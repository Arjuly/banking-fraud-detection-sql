USE banking_fraud;

DROP PROCEDURE IF EXISTS run_fraud_detection;
DELIMITER $$

CREATE PROCEDURE run_fraud_detection()
BEGIN
  DECLARE v_high_withdrawal DECIMAL(18,2);
  DECLARE v_vel_count INT;
  DECLARE v_vel_minutes INT;
  DECLARE v_repeat_count INT;
  DECLARE v_repeat_minutes INT;
  DECLARE v_spike_days INT;
  DECLARE v_spike_mult DECIMAL(10,2);
  DECLARE v_lookback INT;

  -- Load parameters
  SELECT CAST(param_value AS DECIMAL(18,2)) INTO v_high_withdrawal FROM parameters WHERE param_name='high_withdrawal_threshold';
  SELECT CAST(param_value AS UNSIGNED) INTO v_vel_count FROM parameters WHERE param_name='velocity_txn_count';
  SELECT CAST(param_value AS UNSIGNED) INTO v_vel_minutes FROM parameters WHERE param_name='velocity_minutes';
  SELECT CAST(param_value AS UNSIGNED) INTO v_repeat_count FROM parameters WHERE param_name='repeat_amount_count';
  SELECT CAST(param_value AS UNSIGNED) INTO v_repeat_minutes FROM parameters WHERE param_name='repeat_amount_minutes';
  SELECT CAST(param_value AS UNSIGNED) INTO v_spike_days FROM parameters WHERE param_name='spike_lookback_days';
  SELECT CAST(param_value AS DECIMAL(10,2)) INTO v_spike_mult FROM parameters WHERE param_name='spike_multiplier';
  SELECT CAST(param_value AS UNSIGNED) INTO v_lookback FROM parameters WHERE param_name='lookback_days';

  SET @lb := NOW() - INTERVAL v_lookback DAY;

  /* R1: High-value outflow */
  INSERT IGNORE INTO fraud_alerts (transaction_id, rule_code, alert_reason, score, created_ts)
  SELECT t.transaction_id, 'HIGH_WITHDRAWAL',
         CONCAT('Outflow >= ', v_high_withdrawal), 80, NOW()
  FROM transactions t
  WHERE t.txn_ts >= @lb
    AND t.transaction_type IN ('withdrawal','transfer_out')
    AND t.amount >= v_high_withdrawal;

  /* R2: Velocity */
  INSERT IGNORE INTO fraud_alerts (transaction_id, rule_code, alert_reason, score, created_ts)
  SELECT t1.transaction_id, 'VELOCITY',
         CONCAT('>=', v_vel_count, ' txns in ', v_vel_minutes, ' min'), 70, NOW()
  FROM transactions t1
  WHERE t1.txn_ts >= @lb
    AND (
      SELECT COUNT(*) FROM transactions t2
      WHERE t2.account_id = t1.account_id
        AND t2.txn_ts BETWEEN t1.txn_ts - INTERVAL v_vel_minutes MINUTE AND t1.txn_ts
    ) >= v_vel_count;

  /* R3: Negative balance */
  INSERT IGNORE INTO fraud_alerts (transaction_id, rule_code, alert_reason, score, created_ts)
  SELECT t.transaction_id, 'NEGATIVE_BAL', 'Balance < 0 after txn', 90, NOW()
  FROM transactions t
  JOIN accounts a ON a.account_id = t.account_id
  WHERE t.txn_ts >= @lb
    AND (
      a.opening_balance +
      (SELECT COALESCE(SUM(CASE WHEN t2.transaction_type IN ('deposit','transfer_in')
                                THEN t2.amount ELSE -t2.amount END),0)
         FROM transactions t2
        WHERE t2.account_id = t.account_id
          AND (t2.txn_ts < t.txn_ts
               OR (t2.txn_ts = t.txn_ts AND t2.transaction_id <= t.transaction_id)))
    ) < 0;

  /* R4: Daily spike — safe temp table approach */
  DROP TEMPORARY TABLE IF EXISTS tmp_day_out;
  CREATE TEMPORARY TABLE tmp_day_out
  SELECT account_id, DATE(txn_ts) AS d,
         SUM(CASE WHEN transaction_type IN ('withdrawal','transfer_out') THEN amount ELSE 0 END) AS outflow
  FROM transactions
  WHERE txn_ts >= NOW() - INTERVAL (v_spike_days + 1) DAY
  GROUP BY account_id, DATE(txn_ts);

  DROP TEMPORARY TABLE IF EXISTS tmp_day_out2;
  CREATE TEMPORARY TABLE tmp_day_out2 SELECT * FROM tmp_day_out;

  DROP TEMPORARY TABLE IF EXISTS tmp_avg_prev;
  CREATE TEMPORARY TABLE tmp_avg_prev
  SELECT d1.account_id, d1.d, AVG(d2.outflow) AS avg_prev
  FROM tmp_day_out  d1
  JOIN tmp_day_out2 d2
    ON d2.account_id = d1.account_id
   AND d2.d >= DATE_SUB(d1.d, INTERVAL v_spike_days DAY)
   AND d2.d <  d1.d
  GROUP BY d1.account_id, d1.d;

  DROP TEMPORARY TABLE IF EXISTS tmp_today_spikes;
  CREATE TEMPORARY TABLE tmp_today_spikes
  SELECT a.account_id, a.d, d.outflow, a.avg_prev
  FROM tmp_avg_prev a
  JOIN tmp_day_out d ON d.account_id = a.account_id AND d.d = a.d
  WHERE a.d = CURRENT_DATE()
    AND a.avg_prev > 0
    AND d.outflow > v_spike_mult * a.avg_prev;

  INSERT IGNORE INTO fraud_alerts (transaction_id, rule_code, alert_reason, score, created_ts)
  SELECT t.transaction_id, 'DAILY_SPIKE',
         CONCAT('Daily outflow > ', v_spike_mult, 'x avg'), 60, NOW()
  FROM tmp_today_spikes s
  JOIN transactions t
    ON t.account_id = s.account_id
   AND DATE(t.txn_ts) = s.d
   AND t.transaction_type IN ('withdrawal','transfer_out');

  DROP TEMPORARY TABLE IF EXISTS tmp_today_spikes;
  DROP TEMPORARY TABLE IF EXISTS tmp_avg_prev;
  DROP TEMPORARY TABLE IF EXISTS tmp_day_out2;
  DROP TEMPORARY TABLE IF EXISTS tmp_day_out;

  /* R5: Repeat amount */
  INSERT IGNORE INTO fraud_alerts (transaction_id, rule_code, alert_reason, score, created_ts)
  SELECT t1.transaction_id, 'REPEAT_AMOUNT',
         CONCAT('same amount >=', v_repeat_count, ' in ', v_repeat_minutes, ' min'), 65, NOW()
  FROM transactions t1
  WHERE t1.txn_ts >= @lb
    AND t1.transaction_type IN ('withdrawal','transfer_out')
    AND (
      SELECT COUNT(*) FROM transactions t2
      WHERE t2.account_id = t1.account_id
        AND t2.amount = t1.amount
        AND t2.transaction_type IN ('withdrawal','transfer_out')
        AND t2.txn_ts BETWEEN t1.txn_ts - INTERVAL v_repeat_minutes MINUTE AND t1.txn_ts
    ) >= v_repeat_count;

END $$
DELIMITER ;
