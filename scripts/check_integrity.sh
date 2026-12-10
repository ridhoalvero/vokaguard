#!/usr/bin/env bash
# File Integrity Monitoring (FIM) Verification Daemon (Pertemuan 14 Slide 9)
set -euo pipefail

BASELINE_FILE="/var/log/sys_baseline.sha256"

if [ ! -f "${BASELINE_FILE}" ]; then
    logger -p auth.warning "[VOKAGUARD FIM] Baseline file ${BASELINE_FILE} belum dibuat!"
    exit 1
fi

if ! sudo sha256sum --status -c "${BASELINE_FILE}" 2>/dev/null; then
    logger -p auth.alert "[SECURITY ALERT] Perubahan file konfigurasi ilegal terdeteksi oleh VokaGuard FIM!"
    echo "[SECURITY ALERT] TAMPERING DETECTED pada $(date -Is)" | sudo tee -a /var/log/vokaguard/fim_alerts.log >&2
    exit 1
else
    logger -p auth.info "[VOKAGUARD FIM] Integritas seluruh file kritis terverifikasi aman (OK)."
fi
