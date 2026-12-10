#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA D (Pertemuan 15 Slide 9 - Encrypted GPG Database Backup & Restore SOP)
# Penggunaan:
#   sudo bash scripts/backup_restore_db.sh backup
#   sudo bash scripts/backup_restore_db.sh restore [/var/backups/vokaguard/pg_backup_latest.sql.gpg]
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

ENV_FILE="/etc/vokaguard/vokaguard.env"
if [ ! -f "${ENV_FILE}" ]; then
    ENV_FILE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.env"
fi

set -a
# shellcheck disable=SC1090
source "${ENV_FILE}"
set +a

BACKUP_DIR="/var/backups/vokaguard"
LATEST_LINK="${BACKUP_DIR}/pg_backup_latest.sql.gpg"
PASSPHRASE="${BACKUP_PASSPHRASE:-${DB_PASS}}"
ACTION="${1:-backup}"

sudo mkdir -p "${BACKUP_DIR}"
sudo chmod 0700 "${BACKUP_DIR}"

case "${ACTION}" in
    backup)
        TS="$(date +%Y%m%d_%H%M%S)"
        OUT_FILE="${BACKUP_DIR}/pg_backup_${TS}.sql.gpg"
        echo "[BACKUP] Mengekspor & mengenkripsi database '${DB_NAME}' dengan GPG AES256..."
        PGPASSWORD="${DB_PASS}" pg_dump -h 127.0.0.1 -p "${DB_PORT}" -U "${DB_USER}" --clean --if-exists "${DB_NAME}" |             gpg --batch --yes --symmetric --cipher-algo AES256 --passphrase "${PASSPHRASE}" |             sudo tee "${OUT_FILE}" >/dev/null
        sudo chmod 0600 "${OUT_FILE}"
        sudo ln -sfn "${OUT_FILE}" "${LATEST_LINK}"
        echo "[SUCCESS] Backup terenkripsi tersimpan di: ${OUT_FILE}"
        ;;
    restore)
        TARGET_GPG="${2:-${LATEST_LINK}}"
        if [ ! -f "${TARGET_GPG}" ]; then
            echo "[ERROR] Arsip backup '${TARGET_GPG}' tidak ditemukan!" >&2
            exit 1
        fi
        echo "[RESTORE] 1/4 Menghentikan trafik masuk pada gateway Nginx..."
        sudo systemctl stop nginx

        echo "[RESTORE] 2/4 Mendekripsi arsip GPG & memulihkan skema/data ke PostgreSQL..."
        TMP_SQL="$(mktemp)"
        sudo gpg --batch --yes --decrypt --passphrase "${PASSPHRASE}" "${TARGET_GPG}" > "${TMP_SQL}"
        PGPASSWORD="${DB_PASS}" psql -h 127.0.0.1 -p "${DB_PORT}" -U "${DB_USER}" -d "${DB_NAME}" -v ON_ERROR_STOP=1 -f "${TMP_SQL}" >/dev/null
        rm -f "${TMP_SQL}"

        echo "[RESTORE] 3/4 Menyalakan kembali gateway Nginx..."
        sudo systemctl start nginx

        echo "[RESTORE] 4/4 Memverifikasi kesehatan aplikasi pasca-restore..."
        sleep 1
        curl -sf -H "Host: localhost" http://127.0.0.1/healthz | grep -q '"status":"ok"'
        echo "[SUCCESS] Disaster Recovery Restore selesai & layanan terverifikasi sehat!"
        ;;
    *)
        echo "Penggunaan: $0 {backup|restore [path_file_gpg]}" >&2
        exit 1
        ;;
esac
