# Banking Transaction Fraud Detection (SQL, MySQL 8)

Detect suspicious banking transactions using pure SQL: window functions, triggers, stored procedures, and a daily scheduler.

## 🔧 Tech
- MySQL 8.0+
- MySQL Workbench (or CLI)

## 📦 What’s inside
- `schema.sql` – Database + tables + trigger (keeps balances updated)
- `sample_data.sql` – Fake customers, accounts, and transactions (+ transfer helper)
- `fraud_detection.sql` – `run_fraud_detection()` with rules + optional daily event
- `view_reports.sql` – `vw_suspicious_transactions` reporting view

## 🚀 Quick Start
1. Open MySQL Workbench and connect to your server.
2. Run **`schema.sql`**.
3. Run **`sample_data.sql`**.
4. Run **`fraud_detection.sql`**.
5. Run **`view_reports.sql`**.
6. Execute:
   ```sql
   USE banking_fraud;
   CALL run_fraud_detection();
   SELECT * FROM vw_suspicious_transactions;
