#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[03/06] Mengonfigurasi & mengisolasi PostgreSQL menggunakan configs/database.cnf..."

if [ -x /usr/bin/postgresql-setup ] && [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
    sudo /usr/bin/postgresql-setup --initdb
fi

sudo systemctl enable --now postgresql

PG_CONF=$(sudo -u postgres psql -tAc "SHOW config_file;" | tr -d '[:space:]')
PG_HBA=$(sudo -u postgres psql -tAc "SHOW hba_file;" | tr -d '[:space:]')
PG_CONF_DIR=$(dirname "${PG_CONF}")

sudo mkdir -p "${PG_CONF_DIR}/conf.d"
sudo cp "${PROJECT_ROOT}/configs/database.cnf" "${PG_CONF_DIR}/conf.d/99-vokaguard-hardening.conf"
sudo chown -R postgres:postgres "${PG_CONF_DIR}/conf.d"
sudo chmod 0600 "${PG_CONF_DIR}/conf.d/99-vokaguard-hardening.conf"

INCLUDE_LINE="include_dir = 'conf.d'"
if ! sudo grep -qxF "${INCLUDE_LINE}" "${PG_CONF}"; then
    echo "${INCLUDE_LINE}" | sudo tee -a "${PG_CONF}" >/dev/null
fi

sudo systemctl restart postgresql

if ! sudo grep -q "vokaguard_hba_rule" "${PG_HBA}"; then
    TMP_HBA=$(mktemp)
    {
        echo "# vokaguard_hba_rule"
        echo "host ${DB_NAME} ${DB_USER} 127.0.0.1/32 scram-sha-256"
        sudo cat "${PG_HBA}"
    } > "${TMP_HBA}"
    sudo cp "${TMP_HBA}" "${PG_HBA}"
    sudo chown postgres:postgres "${PG_HBA}"
    sudo chmod 0600 "${PG_HBA}"
    rm -f "${TMP_HBA}"
    sudo systemctl reload postgresql
fi

sudo -u postgres psql -v ON_ERROR_STOP=1 <<-EOSQL
SET password_encryption = 'scram-sha-256';
DO \$\$
BEGIN
    IF NOT EXISTS (SELECT FROM pg_catalog.pg_roles WHERE rolname = '${DB_USER}') THEN
        CREATE ROLE ${DB_USER} LOGIN PASSWORD '${DB_PASS}';
    ELSE
        ALTER ROLE ${DB_USER} WITH LOGIN PASSWORD '${DB_PASS}';
    END IF;
END
\$\$;
EOSQL

if ! sudo -u postgres psql -tAc "SELECT 1 FROM pg_database WHERE datname='${DB_NAME}'" | grep -q 1; then
    sudo -u postgres createdb -O "${DB_USER}" "${DB_NAME}"
fi

PGPASSWORD="${DB_PASS}" psql -h 127.0.0.1 -p "${DB_PORT}" -U "${DB_USER}" -d "${DB_NAME}" -v ON_ERROR_STOP=1 -f "${PROJECT_ROOT}/configs/schema.sql" >/dev/null
