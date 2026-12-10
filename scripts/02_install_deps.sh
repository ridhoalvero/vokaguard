#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[02/06] Mendeteksi distro OS (/etc/os-release) dan memasang seluruh paket dependensi..."

if [ -f /etc/os-release ]; then
    # shellcheck disable=SC1091
    . /etc/os-release
    OS_ID="${ID}"
else
    echo "[ERROR] /etc/os-release tidak ditemukan! OS tidak dikenali." >&2
    exit 1
fi

case "${OS_ID}" in
    ubuntu|debian)
        echo "[INFO] Instalasi non-interaktif pada keluarga Debian/Ubuntu (${OS_ID})..."
        export DEBIAN_FRONTEND=noninteractive
        sudo apt-get update -y -qq
        sudo apt-get install -y -qq nginx postgresql postgresql-contrib golang-go gettext-base             curl iproute2 procps gnupg logrotate cron fail2ban lynis apache2-utils nmap
        ;;
    rhel|rocky|almalinux|fedora)
        echo "[INFO] Instalasi non-interaktif pada keluarga RHEL (${OS_ID})..."
        sudo dnf install -y -q epel-release || true
        sudo dnf install -y -q nginx postgresql-server postgresql golang gettext             curl iproute procps-ng gnupg2 logrotate cronie firewalld policycoreutils-python-utils             httpd-tools nmap
        sudo dnf install -y -q fail2ban lynis || true
        sudo systemctl enable --now crond >/dev/null 2>&1 || true
        sudo systemctl enable --now firewalld >/dev/null 2>&1 || true
        ;;
    *)
        echo "[ERROR] Distro '${OS_ID}' belum didukung!" >&2
        exit 1
        ;;
esac
