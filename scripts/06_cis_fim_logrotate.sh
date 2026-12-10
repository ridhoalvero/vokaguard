#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA C (Pertemuan 14 - CIS Level 1 Lockdown, FIM Cron, & Logrotate)
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[06/06] Menegakkan CIS Benchmark Lockdown, File Integrity Monitoring (FIM), & Logrotate..."

# 1. Nonaktifkan legacy network services yang rentan (Pertemuan 14 Slide 8)
for svc in telnet.socket rsh.socket rexec.socket tftp.socket avahi-daemon; do
    if systemctl is-active --quiet "${svc}" 2>/dev/null; then
        sudo systemctl stop "${svc}" && sudo systemctl disable "${svc}"
    fi
done

# 2. Penegakan hak akses file autentikasi sensitif
sudo chmod 0600 /etc/shadow
[ -f /etc/gshadow ] && sudo chmod 0600 /etc/gshadow
sudo chmod 0644 /etc/passwd /etc/group
sudo chmod 0440 /etc/sudoers

# 3. Kunci akun sistem tidak aktif (CIS Level 1)
for sys_user in bin daemon adm lp sync shutdown halt mail operator games ftp; do
    if id "${sys_user}" >/dev/null 2>&1; then
        sudo passwd -l "${sys_user}" >/dev/null 2>&1 || true
    fi
done

# 4. Pasang kebijakan retensi log 30 hari (/etc/logrotate.d/vokaguard)
sudo cp "${PROJECT_ROOT}/configs/logrotate-vokaguard" /etc/logrotate.d/vokaguard
sudo chmod 0644 /etc/logrotate.d/vokaguard

# 5. Setup File Integrity Monitoring (FIM) Baseline SHA-256 & Hourly Cron
sudo install -o root -g root -m 0750 "${PROJECT_ROOT}/scripts/check_integrity.sh" /usr/local/bin/check_integrity.sh

FIM_TARGETS=(
    /etc/passwd
    /etc/shadow
    /etc/nginx/nginx.conf
    /etc/systemd/system/vokaguard.service
)
[ -f /etc/ssh/sshd_config ] && FIM_TARGETS+=(/etc/ssh/sshd_config)
[ -f /etc/nginx/sites-available/vokaguard.conf ] && FIM_TARGETS+=(/etc/nginx/sites-available/vokaguard.conf)

sudo sha256sum "${FIM_TARGETS[@]}" | sudo tee /var/log/sys_baseline.sha256 >/dev/null
sudo chmod 0600 /var/log/sys_baseline.sha256

# Jadwalkan pemeriksaan integritas otomatis setiap jam via /etc/cron.d/vokaguard-fim (Idempoten)
echo "0 * * * * root /usr/local/bin/check_integrity.sh" | sudo tee /etc/cron.d/vokaguard-fim >/dev/null
sudo chmod 0644 /etc/cron.d/vokaguard-fim
