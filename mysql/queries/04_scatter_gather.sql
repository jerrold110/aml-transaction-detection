USE aml;

-- Scan ACH transfers from September 1 through 5, 2022.
/*
 Scatter-gather detects payments spreading from one sender through multiple
 intermediaries and converging on one final recipient.

 scan_edges reads transactions and keeps distinct transfer records for the ACH
 scan above, excluding transfers whose sender and recipient are the same account.
 Each account is identified by its bank and account number.

 routes joins scan_edges to itself to form two-transfer routes. The first
 recipient must send the second transfer at a strictly later time. The route
 must end at an account different from the original sender. Each route keeps
 the endpoints, the intermediary, and both transaction IDs.

 endpoint_pairs groups routes by original sender and final recipient. It keeps
 pairs connected by at least two distinct intermediaries. Multiple routes
 through the same intermediary count once toward this threshold.

 matching_ids joins routes to endpoint_pairs and collects the first and second
 transfer IDs from every qualifying route. UNION DISTINCT keeps each ID once.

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
), routes AS (
    SELECT a.from_bank, a.from_account, b.to_bank, b.to_account,
           a.to_bank AS middle_bank, a.to_account AS middle_account,
           a.transaction_id AS sent_id, b.transaction_id AS forwarded_id
    FROM scan_edges AS a
    JOIN scan_edges AS b ON a.to_bank = b.from_bank AND a.to_account = b.from_account
                        AND a.ts < b.ts
    WHERE (a.from_bank, a.from_account) <> (b.to_bank, b.to_account)
), endpoint_pairs AS (
    SELECT from_bank, from_account, to_bank, to_account
    FROM routes
    GROUP BY from_bank, from_account, to_bank, to_account
    HAVING COUNT(DISTINCT middle_bank, middle_account) >= 2
), matching_ids AS (
    SELECT r.sent_id AS transaction_id FROM routes AS r
    JOIN endpoint_pairs USING (from_bank, from_account, to_bank, to_account)
    UNION DISTINCT
    SELECT r.forwarded_id FROM routes AS r
    JOIN endpoint_pairs USING (from_bank, from_account, to_bank, to_account)
)
SELECT t.* FROM (SELECT DISTINCT transaction_id FROM matching_ids) AS m JOIN transactions AS t USING (transaction_id)
ORDER BY t.ts, t.transaction_id;
