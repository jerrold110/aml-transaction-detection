# aml-transaction-detection

## Load HI-Small into MySQL 8.4

Keep the three downloaded `HI-Small_*` files in `data/` and build the image from the repository root. Set `MYSQL_ROOT_PASSWORD` in your shell before starting the container.

```powershell
docker build -t aml-mysql:local .
docker run -d --name aml-mysql --env MYSQL_ROOT_PASSWORD --volume aml-mysql-data:/var/lib/mysql aml-mysql:local
docker logs -f aml-mysql
```

Wait for `MySQL init process done. Ready for start up.` and then the server's `ready for connections` message. Initialization loads the accounts and annotated transactions on the first startup with an empty MySQL data volume. If you initialized a volume with the previous schema, use a new empty volume and container name to pick up the schema change. The `aml.transactions` table assigns each row a `transaction_id` and stores the CSV's `Is Laundering` field as `is_launder` (`1` for laundering, `0` for legitimate).

## Run a pattern query

Open the MySQL client inside the container and enter the root password when prompted.

```powershell
docker exec -it aml-mysql mysql -uroot -p aml
```

Each query finds candidate transactions from the mixed transaction table and returns full transaction rows, including `is_launder` for evaluation.

```sql
SOURCE /opt/aml/queries/01_fan_out.sql
SOURCE /opt/aml/queries/02_fan_in.sql
SOURCE /opt/aml/queries/03_gather_scatter.sql
SOURCE /opt/aml/queries/04_scatter_gather.sql
SOURCE /opt/aml/queries/05_cycle.sql
```

The queries scan ACH transfers from September 1 through 5, 2022. Edit the filters in the SQL file to change the date range or payment format. The upper time bound is exclusive. The cycle query limits paths to four transfers.

During the image build, each pattern row is matched to an existing transaction using the ten fields preceding the label. A match sets `is_launder` to `1` and adds its `pattern_type` and `pattern_attempt_id`. The attempt ID is the one-based position of the block in the patterns file. Transactions outside the patterns file keep their original label and have NULL in both pattern columns.
