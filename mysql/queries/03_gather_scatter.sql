USE aml;

-- Scan ACH transfers from September 1 through 5, 2022.
/*
 Gather-scatter detects an account collecting funds from multiple senders
 before distributing funds to multiple recipients.

 scan_edges reads transactions and keeps distinct transfer records for the ACH
 scan above, excluding transfers whose sender and recipient are the same account.
 Each account is identified by its bank and account number.

 first_receipts finds the first payment from each distinct sender to each
 receiving account. It ranks senders by that timestamp, earliest first.
 Rank two gives the time by which two distinct senders have paid the account.

 last_payments finds the last payment from each paying account to each distinct
 recipient. It ranks recipients by that timestamp, latest first. At the rank-two
 timestamp, at least two distinct recipients still have a payment at or after it.

 hubs joins the rank-two rows from first_receipts and last_payments for the same
 account. It keeps accounts whose second receipt is strictly earlier than the
 rank-two payout timestamp. This puts receipts from two senders before payouts
 to two recipients.

 matching_ids collects eligible inbound transfers strictly before the rank-two
 payout timestamp and eligible outbound transfers strictly after the second
 receipt timestamp. Each transfer can fit a qualifying sequence, and different
 transfers can belong to different sequences. UNION DISTINCT keeps each ID once.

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
), first_receipts AS (
    SELECT to_bank, to_account, MIN(ts) AS first_ts,
           ROW_NUMBER() OVER (PARTITION BY to_bank, to_account ORDER BY MIN(ts)) AS sender_rank
    FROM scan_edges
    GROUP BY to_bank, to_account, from_bank, from_account
), last_payments AS (
    SELECT from_bank, from_account, MAX(ts) AS last_ts,
           ROW_NUMBER() OVER (PARTITION BY from_bank, from_account ORDER BY MAX(ts) DESC) AS recipient_rank
    FROM scan_edges
    GROUP BY from_bank, from_account, to_bank, to_account
), hubs AS (
    -- The second distinct sender must arrive before the latest time at which two
    -- distinct recipients can still be paid. These bounds identify both sets of legs.
    SELECT r.to_bank AS bank_id, r.to_account AS account_number,
           r.first_ts AS second_receipt, p.last_ts AS last_possible_scatter
    FROM first_receipts AS r
    JOIN last_payments AS p ON p.from_bank = r.to_bank AND p.from_account = r.to_account
    WHERE r.sender_rank = 2 AND p.recipient_rank = 2 AND r.first_ts < p.last_ts
), matching_ids AS (
    SELECT e.transaction_id FROM scan_edges AS e
    JOIN hubs AS h ON h.bank_id = e.to_bank AND h.account_number = e.to_account
                  AND e.ts < h.last_possible_scatter
    UNION DISTINCT
    SELECT e.transaction_id FROM scan_edges AS e
    JOIN hubs AS h ON h.bank_id = e.from_bank AND h.account_number = e.from_account
                  AND e.ts > h.second_receipt
)
SELECT t.* FROM (SELECT DISTINCT transaction_id FROM matching_ids) AS m JOIN transactions AS t USING (transaction_id)
ORDER BY t.ts, t.transaction_id;
