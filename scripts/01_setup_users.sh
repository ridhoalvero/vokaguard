#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[01/06] Menyiapkan dedicated system user & struktur direktori idempoten..."

getent group vokaguard >/dev/null || sudo groupadd -r vokaguard

if ! id -u vokaguard >/dev/null 2>&1; then
    sudo useradd -r -g vokaguard -s /sbin/nologin -d /opt/vokaguard -m -c "VokaGuard Service Daemon" vokaguard
    echo "[INFO] System user 'vokaguard' berhasil dibuat."
else
    echo "[INFO] System user 'vokaguard' sudah tersedia."
fi

[ -d /opt/vokaguard/bin ] || sudo mkdir -p /opt/vokaguard/bin
[ -d /var/lib/vokaguard/exports ] || sudo mkdir -p /var/lib/vokaguard/exports
[ -d /var/log/vokaguard ] || sudo mkdir -p /var/log/vokaguard
[ -d /var/backups/vokaguard ] || sudo mkdir -p /var/backups/vokaguard
[ -d /etc/vokaguard ] || sudo mkdir -p /etc/vokaguard

sudo chown -R vokaguard:vokaguard /opt/vokaguard /var/lib/vokaguard /var/log/vokaguard
sudo chmod 0750 /opt/vokaguard /var/lib/vokaguard /var/lib/vokaguard/exports /var/log/vokaguard
sudo chmod 0700 /var/backups/vokaguard

chmod 0600 "${PROJECT_ROOT}/.env"
sudo cp "${PROJECT_ROOT}/.env" /etc/vokaguard/vokaguard.env
sudo chown root:vokaguard /etc/vokaguard/vokaguard.env
sudo chmod 0640 /etc/vokaguard/vokaguard.env
