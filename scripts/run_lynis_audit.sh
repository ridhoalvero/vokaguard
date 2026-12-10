#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA A (Pertemuan 12 - UK4 Automated Lynis Security Benchmark Audit)
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

REPORT_OUT="/var/log/vokaguard/lynis_evidence_summary.txt"

if ! command -v lynis >/dev/null 2>&1; then
    echo "[ERROR] Paket 'lynis' belum terpasang. Jalankan deploy.sh terlebih dahulu." >&2
    exit 1
fi

echo "=== Menjalankan Audit Keamanan Sistem via Lynis (CIS / ISO 27001) ==="
sudo lynis audit system --quick --quiet || true

if [ -f /var/log/lynis-report.dat ]; then
    SCORE=$(sudo grep "^hardening_index=" /var/log/lynis-report.dat | cut -d'=' -f2 || echo "N/A")
    WARNINGS=$(sudo grep -c "^warning\[\]=" /var/log/lynis-report.dat || true)
    SUGGESTIONS=$(sudo grep -c "^suggestion\[\]=" /var/log/lynis-report.dat || true)

    {
        echo "=================================================="
        echo " VokaGuard UK4 Lynis Security Audit Evidence"
        echo " Timestamp        : $(date -Is)"
        echo " Hardening Index  : ${SCORE} / 100 (Target >= 80)"
        echo " Total Warnings   : ${WARNINGS}"
        echo " Total Suggestions: ${SUGGESTIONS}"
        echo "=================================================="
    } | sudo tee "${REPORT_OUT}"
    sudo chmod 0640 "${REPORT_OUT}"
else
    echo "[WARN] File /var/log/lynis-report.dat tidak ditemukan."
fi
