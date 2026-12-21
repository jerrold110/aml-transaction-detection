FROM python:3.11-alpine AS prepare
WORKDIR /data
COPY data/HI-Small_Trans.csv data/HI-Small_Patterns.txt ./
COPY mysql/prepare_transactions.py ./
RUN python prepare_transactions.py

FROM mysql:8.4

ENV MYSQL_DATABASE=aml

COPY --from=prepare --chown=mysql:mysql /data/transactions.csv /var/lib/mysql-files/
COPY --chown=mysql:mysql data/HI-Small_accounts.csv /var/lib/mysql-files/
COPY mysql/init/ /docker-entrypoint-initdb.d/
COPY mysql/queries/ /opt/aml/queries/
