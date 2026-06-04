#!/usr/bin/env bash
set -euo pipefail

ACS_SQL_HOST="${ACS_SQL_HOST:-db}"
ACS_SQL_PORT="${ACS_SQL_PORT:-3306}"
ACS_SQL_USERID="${ACS_SQL_USERID:-root}"
ACS_SQL_PASSWORD="${ACS_SQL_PASSWORD:-123456}"
ACS_SQL_DATABASE="${ACS_SQL_DATABASE:-tpm2}"
ACS_PORT="${ACS_PORT:-2323}"

TPM_INTERFACE_TYPE="${TPM_INTERFACE_TYPE:-socsim}"
TPM_SERVER_NAME="${TPM_SERVER_NAME:-tpm-sim}"
TPM_SERVER_TYPE="${TPM_SERVER_TYPE:-mssim}"
TPM_COMMAND_PORT="${TPM_COMMAND_PORT:-2321}"
TPM_PLATFORM_PORT="${TPM_PLATFORM_PORT:-2322}"

export ACS_SQL_HOST ACS_SQL_PORT ACS_SQL_USERID ACS_SQL_PASSWORD ACS_SQL_DATABASE ACS_PORT
export TPM_INTERFACE_TYPE TPM_SERVER_NAME TPM_SERVER_TYPE TPM_COMMAND_PORT TPM_PLATFORM_PORT
export LD_LIBRARY_PATH="/usr/local/lib:${LD_LIBRARY_PATH:-}"
export PATH="/usr/local/bin:${PATH}"

require_secret() {
    local name="$1"
    if [[ ! -f "/run/acs-secrets/${name}" ]]; then
        echo "ERROR: missing /run/acs-secrets/${name}" >&2
        exit 2
    fi
}

require_secret pcakey.pem
require_secret pcacert.pem
require_secret rootcerts.txt
require_secret imakey.der

ln -sf /run/acs-secrets/pcakey.pem /opt/acs/pcakey.pem
ln -sf /run/acs-secrets/pcacert.pem /opt/acs/pcacert.pem
ln -sf /run/acs-secrets/imakey.der /opt/acs/imakey.der

echo "Waiting for MariaDB at ${ACS_SQL_HOST}:${ACS_SQL_PORT}..."
until mysqladmin ping \
    --host="${ACS_SQL_HOST}" \
    --port="${ACS_SQL_PORT}" \
    --user="${ACS_SQL_USERID}" \
    --password="${ACS_SQL_PASSWORD}" \
    --silent >/dev/null 2>&1; do
    sleep 2
done

echo "Ensuring database ${ACS_SQL_DATABASE} exists..."
mysql \
    --host="${ACS_SQL_HOST}" \
    --port="${ACS_SQL_PORT}" \
    --user="${ACS_SQL_USERID}" \
    --password="${ACS_SQL_PASSWORD}" \
    --execute="CREATE DATABASE IF NOT EXISTS \`${ACS_SQL_DATABASE}\`;"

if ! mysql \
    --host="${ACS_SQL_HOST}" \
    --port="${ACS_SQL_PORT}" \
    --user="${ACS_SQL_USERID}" \
    --password="${ACS_SQL_PASSWORD}" \
    --database="${ACS_SQL_DATABASE}" \
    --batch --skip-column-names \
    --execute="SHOW TABLES LIKE 'machines';" | grep -q '^machines$'; then
    echo "Initializing ACS database schema..."
    mysql \
        --host="${ACS_SQL_HOST}" \
        --port="${ACS_SQL_PORT}" \
        --user="${ACS_SQL_USERID}" \
        --password="${ACS_SQL_PASSWORD}" \
        --database="${ACS_SQL_DATABASE}" < /opt/acs/dbinit.sql
fi

echo "Waiting for IBM TPM simulator at ${TPM_SERVER_NAME}:${TPM_COMMAND_PORT}..."
until nc -z "${TPM_SERVER_NAME}" "${TPM_COMMAND_PORT}" >/dev/null 2>&1; do
    sleep 2
done

echo "Initializing IBM TPM simulator..."
tsspowerup || true
tssstartup || true

cd /opt/acs
echo "Starting IBM ACS server on port ${ACS_PORT}..."
exec ./server -vv -root /run/acs-secrets/rootcerts.txt -imacert /opt/acs/imakey.der
