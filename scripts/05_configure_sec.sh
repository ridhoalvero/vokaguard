#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA A (Pertemuan 12 - UK4 Defense in Depth, Firewalld, MAC, SSH, Fail2ban)
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[05/06] Menjalankan Perimeter Security Hardening (Firewall, MAC, SSH, Fail2ban, Sudoers)..."

# 1. Kernel Sysctl Tuning Idempoten
SYSCTL_FILE="/etc/sysctl.d/99-vokaguard.conf"
sudo touch "${SYSCTL_FILE}"
sudo chmod 0644 "${SYSCTL_FILE}"

for param in "vm.swappiness = 10" "net.core.somaxconn = 2048" "net.ipv4.tcp_syncookies = 1"; do
    sudo grep -qxF "${param}" "${SYSCTL_FILE}" || echo "${param}" | sudo tee -a "${SYSCTL_FILE}" >/dev/null
done
sudo sysctl --system >/dev/null 2>&1 || true

# 2. Mandatory Access Control (SELinux pada RHEL/Rocky atau AppArmor pada Ubuntu)
if command -v getenforce >/dev/null 2>&1; then
    SELINUX_MODE="$(getenforce || true)"
    if [ "${SELINUX_MODE}" != "Disabled" ]; then
        echo "[INFO] Mengonfigurasi SELinux Booleans & File Context (/opt/vokaguard)..."
        sudo setsebool -P httpd_can_network_connect on || true
        sudo setsebool -P httpd_can_network_connect_db on || true
        if command -v semanage >/dev/null 2>&1; then
            sudo semanage fcontext -a -t httpd_sys_content_t "/opt/vokaguard(/.*)?" 2>/dev/null ||                 sudo semanage fcontext -m -t httpd_sys_content_t "/opt/vokaguard(/.*)?" 2>/dev/null || true
            sudo restorecon -Rv /opt/vokaguard >/dev/null 2>&1 || true
        fi
    fi
elif command -v aa-status >/dev/null 2>&1; then
    echo "[INFO] Memverifikasi status profil AppArmor pada Debian/Ubuntu..."
    sudo aa-status --enabled 2>/dev/null || true
fi

# 3. Network Packet Filtering & Rich Rules (Firewalld / UFW)
MGMT_NET="${MGMT_SUBNET:-192.168.10.0/24}"
if command -v firewall-cmd >/dev/null 2>&1 && sudo systemctl is-active --quiet firewalld; then
    echo "[INFO] Menerapkan kebijakan zona & Rich Rules pada firewalld..."
    sudo firewall-cmd --permanent --zone=public --add-service=http >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-service=https >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-service=ssh >/dev/null
    # Rich Rule: Whitelist manajemen subnet & contoh blokir IP penyerang dengan logging
    sudo firewall-cmd --permanent --zone=public --add-rich-rule="rule family="ipv4" source address="${MGMT_NET}" service name="ssh" accept" >/dev/null
    sudo firewall-cmd --permanent --zone=public --add-rich-rule='rule family="ipv4" source address="203.0.113.45" log prefix="BLOCKED_ATTACKER: " level="warning" drop' >/dev/null
    # Pastikan port database 5432 & backend 8000 TIDAK terbuka ke zona publik
    sudo firewall-cmd --permanent --zone=public --remove-port=5432/tcp >/dev/null 2>&1 || true
    sudo firewall-cmd --permanent --zone=public --remove-port=8000/tcp >/dev/null 2>&1 || true
    sudo firewall-cmd --reload >/dev/null
elif command -v ufw >/dev/null 2>&1; then
    if sudo ufw status | grep -q "Status: active"; then
        sudo ufw allow 22/tcp >/dev/null
        sudo ufw allow 80/tcp >/dev/null
        sudo ufw deny 5432/tcp >/dev/null
        sudo ufw deny 8000/tcp >/dev/null
    fi
fi

# 4. OpenSSH Server Hardening (Safe Mode: hanya kunci PasswordAuthentication=no jika authorized_keys sudah ada)
if [ -d /etc/ssh/sshd_config.d ]; then
    sudo cp "${PROJECT_ROOT}/configs/50-hardening.conf" /etc/ssh/sshd_config.d/50-hardening.conf
    if [ -s "${HOME}/.ssh/authorized_keys" ] || [ -s /root/.ssh/authorized_keys ]; then
        sudo grep -qxF "PasswordAuthentication no" /etc/ssh/sshd_config.d/50-hardening.conf ||             echo "PasswordAuthentication no" | sudo tee -a /etc/ssh/sshd_config.d/50-hardening.conf >/dev/null
    else
        echo "[WARN] SSH authorized_keys belum terdeteksi; PasswordAuthentication tetap diizinkan sementara agar VM tidak terkunci."
    fi
    if sudo sshd -t 2>/dev/null; then
        sudo systemctl reload sshd 2>/dev/null || sudo systemctl reload ssh 2>/dev/null || true
    fi
fi

# 5. Fail2ban Intrusion Prevention Setup
if command -v fail2ban-client >/dev/null 2>&1 || [ -d /etc/fail2ban ]; then
    sudo mkdir -p /etc/fail2ban
    sudo cp "${PROJECT_ROOT}/configs/jail.local" /etc/fail2ban/jail.local
    if command -v firewall-cmd >/dev/null 2>&1 && sudo systemctl is-active --quiet firewalld; then
        sudo grep -qxF "banaction = firewallcmd-rich-rules" /etc/fail2ban/jail.local ||             sudo sed -i '/^\[DEFAULT\]/a banaction = firewallcmd-rich-rules' /etc/fail2ban/jail.local
    fi
    sudo systemctl enable --now fail2ban >/dev/null 2>&1 || true
    sudo systemctl restart fail2ban >/dev/null 2>&1 || true
fi

# 6. Granular Sudoers dengan validasi visudo -cf
sudo cp "${PROJECT_ROOT}/configs/sudoers-vokaguard" /etc/sudoers.d/vokaguard-admin
sudo chmod 0440 /etc/sudoers.d/vokaguard-admin
sudo visudo -cf /etc/sudoers.d/vokaguard-admin >/dev/null
