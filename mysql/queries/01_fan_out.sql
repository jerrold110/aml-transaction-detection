USE aml;

-- Scan ACH transfers from September 1 through 5, 2022.
/*
 Fan-out detects one account distributing payments to many recipients.

 scan_edges reads transactions and keeps distinct transfer records for the ACH
 scan above, excluding transfers whose sender and recipient are the same account.
 Each account is identified by its bank and account number.

 senders groups scan_edges by sender and keeps accounts that paid at least three
 distinct recipients. Repeated payments to one recipient count once here.

 matching_ids joins scan_edges to senders and collects every eligible transfer
 sent by a qualifying account, including repeated payments to the same recipient.

 The final SELECT takes distinct IDs from matching_ids and joins them back to
 transactions by transaction_id. It returns the full rows, including is_launder,
 and sorts them by timestamp and then transaction ID. The label is included for
 review and plays no role in selecting the matches.
 */
WITH scan_edges AS (
    SELECT DISTINCT transaction_id, ts, from_bank, from_account, to_bank, to_account
    FROM transactions
    WHERE (from_bank, from_account) <> (to_bank, to_account)
      AND ts >= TIMESTAMP '2022-09-01 00:00:00'
      AND ts < TIMESTAMP '2022-09-06 00:00:00'
      AND payment_format = 'ACH'
), senders AS (
    SELECT from_bank, from_account
    FROM scan_edges
    GROUP BY from_bank, from_account
    HAVING COUNT(DISTINCT to_bank, to_account) >= 3
), matching_ids AS (
    SELECT e.transaction_id FROM scan_edges AS e
    JOIN senders AS s ON s.from_bank = e.from_bank AND s.from_account = e.from_account
)
SELECT t.* FROM (SELECT DISTINCT transaction_id FROM matching_ids) AS m JOIN transactions AS t USING (transaction_id)
ORDER BY t.ts, t.transaction_id;
