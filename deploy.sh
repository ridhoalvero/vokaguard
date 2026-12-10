#!/usr/bin/env bash
# ==============================================================================
# VokaGuard Master Idempotent Orchestrator (Mendukung P13 ./deploy.sh & P15 Zero-Touch)
# ==============================================================================
set -euo pipefail
IFS=$'\n\t'

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export PROJECT_ROOT

# shellcheck disable=SC1091
source "${PROJECT_ROOT}/scripts/lib_common.sh"

DEPLOY_ENV="development"
for arg in "$@"; do
    case "${arg}" in
        --env=*)
            DEPLOY_ENV="${arg#*=}"
            ;;
    esac
done
export DEPLOY_ENV

# Zero-Touch Provisioning (Pertemuan 15 Slide 5):
# Jika dijalankan pada Clean VM baru tanpa file .env, buat otomatis dari env.example
# lengkap dengan password acak kriptografis tanpa meminta prompt keyboard!
if [ ! -f "${PROJECT_ROOT}/.env" ]; then
    echo "[INFO] Clean VM terdeteksi (file .env belum ada). Men-generate .env otomatis (Zero-Touch Mode: ${DEPLOY_ENV})..."
    cp "${PROJECT_ROOT}/env.example" "${PROJECT_ROOT}/.env"
    RAND_DB_PASS="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
    RAND_GPG_PASS="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
    sed -i "s|^DB_PASS=.*|DB_PASS=${RAND_DB_PASS}|" "${PROJECT_ROOT}/.env"
    sed -i "s|^BACKUP_PASSPHRASE=.*|BACKUP_PASSPHRASE=${RAND_GPG_PASS}|" "${PROJECT_ROOT}/.env"
    chmod 0600 "${PROJECT_ROOT}/.env"
fi

set -a
# shellcheck disable=SC1091
source "${PROJECT_ROOT}/.env"
set +a

# Validasi variabel wajib
: "${APP_PORT:?Variabel APP_PORT wajib didefinisikan di .env!}"
: "${DOMAIN_NAME:?Variabel DOMAIN_NAME wajib didefinisikan di .env!}"
: "${DB_HOST:?Variabel DB_HOST wajib didefinisikan di .env!}"
: "${DB_PORT:?Variabel DB_PORT wajib didefinisikan di .env!}"
: "${DB_NAME:?Variabel DB_NAME wajib didefinisikan di .env!}"
: "${DB_USER:?Variabel DB_USER wajib didefinisikan di .env!}"
: "${DB_PASS:?Variabel DB_PASS wajib didefinisikan di .env!}"

echo "======================================================"
echo " Memulai Idempotent Deployment VokaGuard (${DEPLOY_ENV})"
echo "======================================================"

bash "${PROJECT_ROOT}/scripts/01_setup_users.sh"
bash "${PROJECT_ROOT}/scripts/02_install_deps.sh"
bash "${PROJECT_ROOT}/scripts/03_setup_postgres.sh"
bash "${PROJECT_ROOT}/scripts/04_build_and_service.sh"
bash "${PROJECT_ROOT}/scripts/05_configure_sec.sh"
bash "${PROJECT_ROOT}/scripts/06_cis_fim_logrotate.sh"

echo "======================================================"
echo " [SUCCESS] Deployment Selesai 100% Secara Idempoten!"
echo " Verifikasi penuh: ./tests/verify_health.sh --full"
echo "======================================================"
