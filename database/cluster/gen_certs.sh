#!/usr/bin/env bash
set -euo pipefail

CERT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/certs"
mkdir -p "${CERT_DIR}"

openssl req -new -x509 -days 365 -nodes \
  -subj "/C=MX/ST=Aguascalientes/L=Aguascalientes/O=USUS/CN=usus-cluster" \
  -out "${CERT_DIR}/server.crt" \
  -keyout "${CERT_DIR}/server.key"

chmod 644 "${CERT_DIR}/server.crt"
chmod 600 "${CERT_DIR}/server.key"
echo "Certificados TLS generados en ${CERT_DIR}"
