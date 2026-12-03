FROM postgres:16-bookworm

RUN apt-get update && apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    python3-psycopg2 \
    curl \
    openssl \
    gosu \
    && pip3 install --no-cache-dir --break-system-packages "patroni[etcd3]==3.3.2" \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /usr/local/bin/patroni-entrypoint.sh
RUN sed -i 's/\r$//' /usr/local/bin/patroni-entrypoint.sh \
    && chmod +x /usr/local/bin/patroni-entrypoint.sh \
    && mkdir -p /var/lib/postgresql/patroni /var/lib/postgresql/certs /etc/patroni/certs \
    && chown -R postgres:postgres /var/lib/postgresql /etc/patroni

EXPOSE 5432 8008
ENTRYPOINT ["/usr/local/bin/patroni-entrypoint.sh"]
