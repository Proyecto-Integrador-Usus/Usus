#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="/etc/patroni/patroni.yml"
SSL_BLOCK=""

if [ -f "/etc/patroni/certs/server.crt" ] && [ -f "/etc/patroni/certs/server.key" ]; then
  mkdir -p /var/lib/postgresql/certs
  cp /etc/patroni/certs/server.crt /var/lib/postgresql/certs/server.crt
  cp /etc/patroni/certs/server.key /var/lib/postgresql/certs/server.key
  chown postgres:postgres /var/lib/postgresql/certs/server.crt /var/lib/postgresql/certs/server.key
  chmod 644 /var/lib/postgresql/certs/server.crt
  chmod 600 /var/lib/postgresql/certs/server.key
  SSL_BLOCK="        ssl: 'on'
        ssl_cert_file: '/var/lib/postgresql/certs/server.crt'
        ssl_key_file: '/var/lib/postgresql/certs/server.key'"
fi

cat > "${CONFIG_FILE}" <<EOF
scope: ${PATRONI_SCOPE:-usus-cluster}
namespace: /service/
name: ${PATRONI_NAME:?PATRONI_NAME is required}

restapi:
  listen: 0.0.0.0:${PATRONI_API_PORT:-8008}
  connect_address: ${PATRONI_CONNECT_ADDRESS:?PATRONI_CONNECT_ADDRESS is required}:${PATRONI_API_PORT:-8008}

etcd3:
  hosts: ${PATRONI_ETCD3_HOSTS:?PATRONI_ETCD3_HOSTS is required}

bootstrap:
  dcs:
    ttl: 20
    loop_wait: 5
    retry_timeout: 5
    maximum_lag_on_failover: 1048576
    synchronous_mode: true
    synchronous_mode_strict: false
    synchronous_node_count: 1
    postgresql:
      use_pg_rewind: true
      use_slots: true
      parameters:
        wal_level: replica
        hot_standby: "on"
        max_wal_senders: 10
        max_replication_slots: 10
        synchronous_commit: "on"
${SSL_BLOCK}
  initdb:
    - encoding: UTF8
    - data-checksums
  pg_hba:
    - host replication replicator 0.0.0.0/0 scram-sha-256
    - host all all 0.0.0.0/0 scram-sha-256

postgresql:
  listen: 0.0.0.0:${PATRONI_PG_PORT:-5432}
  connect_address: ${PATRONI_CONNECT_ADDRESS}:${PATRONI_PG_PORT:-5432}
  data_dir: /var/lib/postgresql/patroni/data
  bin_dir: /usr/lib/postgresql/16/bin
  authentication:
    replication:
      username: replicator
      password: ${PATRONI_REPLICATION_PASSWORD:-rep_secret_usus}
    superuser:
      username: postgres
      password: ${PATRONI_SUPERUSER_PASSWORD:-pg_secret_usus}

tags:
  nofailover: false
  noloadbalance: false
  clonefrom: false
  nosync: false
EOF

chown -R postgres:postgres /var/lib/postgresql
chown postgres:postgres "${CONFIG_FILE}"
exec gosu postgres patroni "${CONFIG_FILE}"
