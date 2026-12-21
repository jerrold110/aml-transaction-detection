# Detecting money laundering patterns with MySQL

AML analysts need to identify groups of related transfers worth investigating. An individual payment may look routine, while the surrounding activity shows money concentrating in one account or moving through several intermediaries to a common destination.

This project uses MySQL 8.4 to flag four such patterns and return the underlying transfers for review. It uses grouped counts to identify accounts with multiple counterparties, window functions to establish the order of receipts and payouts, and a self-join to reconstruct transfers through intermediaries. Each result includes the sending and receiving accounts, transaction details, and the dataset's label for evaluating the rule.


## IBM AMLworld dataset

This project uses HI-Small, the small, higher-illicit-ratio split of IBM's synthetic AMLworld dataset. The simulator generates ordinary and laundering transactions across banks and labels them using the simulated source of funds. HI-Small contains 5,078,345 transactions, including 5,177 labeled as laundering. [Dataset on Kaggle](https://www.kaggle.com/datasets/ealtman2019/ibm-transactions-for-anti-money-laundering-aml) · [IBM research paper](https://research.ibm.com/publications/realistic-synthetic-financial-transactions-for-anti-money-laundering-models)

| Input file | Contents |
| --- | --- |
| `HI-Small_Trans.csv` | All transactions, including the sending and receiving accounts, amounts, currencies, payment formats, timestamps, and laundering labels. |
| `HI-Small_accounts.csv` | Account and entity details. |
| `HI-Small_Patterns.txt` | Selected laundering transactions grouped by simulated attempt and pattern type. |

### Eight simulated laundering patterns

![Eight AMLworld patterns shown as directed transfers between accounts](images/amlworld-patterns.png)

*Figure 2 from Altman et al., Realistic Synthetic Financial Transactions for Anti-Money Laundering Models.* [Paper, page 4](images/2306.16424v3.pdf#page=4)

| Pattern | Flow of funds |
| --- | --- |
| Fan-out | One account pays several distinct accounts. |
| Fan-in | Several distinct accounts pay one account. |
| Gather-scatter | Several accounts pay a central account, which then pays several recipients. |
| Scatter-gather | One account pays several intermediaries, which forward funds to a common recipient. |
| Simple cycle | Transfers return to the starting account without revisiting any intermediate account. |
| Random | Transfers follow a path through accounts and finish at a different account from where they started. |
| Bipartite | A group of source accounts pays a separate group of destination accounts. |
| Stack | Two bipartite layers connect source accounts to destination accounts through a group of intermediate accounts. |

### Transaction labels

The transaction CSV supplies the ground-truth label, stored as `is_launder` (1 for laundering, 0 for legitimate). Rows from the patterns file match existing transactions and annotate them with `pattern_type` and `pattern_attempt_id`. The attempt ID identifies the original block in the patterns file. These fields support evaluation of the SQL rules.


## Four SQL detection queries

All four queries read `aml.transactions` directly. The `scan_edges` expression keeps ACH transfers from September 1 through 5, 2022, with midnight on September 6 as the exclusive upper bound. The queries identify each account by its bank and account number and exclude transfers from an account to itself.

The final `SELECT` in each query takes distinct IDs from `matching_ids` and joins them to `transactions`. The output contains the full transaction rows, including both account endpoints and `is_launder`, sorted by timestamp and transaction ID. The queries select candidates based on transfer relationships, so both label values can appear.

### 1. Fan-out

One sender distributes payments to several recipients. The `senders` expression groups eligible transfers by sending account and keeps senders that paid at least **three distinct recipient accounts**. Repeated payments to the same account count once toward the threshold. `matching_ids` selects all eligible outgoing transfers from those senders, including repeat payments. Each row identifies the qualifying sender and one recipient. [01_fan_out.sql](mysql/queries/01_fan_out.sql)

### 2. Fan-in

Several senders concentrate payments in one receiving account. The `recipients` expression groups eligible transfers by receiving account and keeps recipients paid by at least **three distinct sending accounts**. Repeated payments from one account count once toward the threshold. `matching_ids` selects all eligible incoming transfers to those recipients. Each row identifies one sender and the qualifying recipient. [02_fan_in.sql](mysql/queries/02_fan_in.sql)

### 3. Gather-scatter

A hub receives payments from at least **two distinct senders** before paying at least **two distinct recipients**. [03_gather_scatter.sql](mysql/queries/03_gather_scatter.sql)

1. `first_receipts` finds the first payment from each sender to a potential hub and ranks those times earliest first. The second time marks when two distinct senders have paid the hub.
2. `last_payments` finds the hub's last payment to each recipient and ranks those times latest first. At the second-ranked time, two distinct recipients still have a payment at or after that time.
3. `hubs` keeps the account when the second receipt is strictly earlier than the second-ranked payout. This establishes that two distinct senders paid the hub before it paid two distinct recipients.
4. `matching_ids` collects inbound transfers before the payout bound and outbound transfers after the receipt bound. The hub is the recipient of each inbound transfer and the sender of each outbound transfer. Each returned transfer can fit a qualifying sequence, and different rows can fit different sequences.

### 4. Scatter-gather

One sender distributes payments through at least **two distinct intermediaries** that forward payments to the same final recipient. [04_scatter_gather.sql](mysql/queries/04_scatter_gather.sql)

1. `routes` joins eligible transfers to form two-hop paths. The first transfer's recipient must be the second transfer's sender, the second transfer must occur strictly later, and the final recipient must differ from the original sender.
2. `endpoint_pairs` groups routes by original sender and final recipient. It keeps pairs connected through at least two distinct intermediary accounts. Multiple routes through the same intermediary count once toward the threshold.
3. `matching_ids` collects both transfer IDs from each qualifying route. The intermediary appears as the recipient of the first leg and the sender of the second leg.

The recursive cycle query is outside this workflow. It enumerates time-ordered paths, so each additional hop can multiply the number of paths examined when accounts have many outgoing transfers.
