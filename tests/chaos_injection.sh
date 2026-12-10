#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA C (Pertemuan 14 & 15 - Chaos Fault Injection & Failure Containment)
# Menguji 3 skenario: Kill Backend (<2s MTTR), Kill DB (Custom 503), & FIM Verification
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../scripts/lib_common.sh"

echo "================================================================="
echo " VokaGuard Chaos Engineering & Resilience Verification Suite"
echo "================================================================="

# Skenario 1: Kill paksa daemon Backend Go & ukur MTTR (< 2 detik)
echo "[CHAOS 1] Mengirim SIGKILL (kill -9) ke proses utama vokaguard.service..."
OLD_PID=$(systemctl show --property MainPID --value vokaguard.service)
sudo kill -9 "${OLD_PID}"
sleep 2
NEW_PID=$(systemctl show --property MainPID --value vokaguard.service)
if [ "${NEW_PID}" != "0" ] && [ "${NEW_PID}" != "${OLD_PID}" ]; then
    echo "[PASS] Self-Healing Backend berhasil dalam <= 2 detik! (PID Lama: ${OLD_PID} -> PID Baru: ${NEW_PID})"
else
    echo "[FAIL] Backend gagal pulih dalam batas target MTTR 2 detik!" >&2
    exit 1
fi

# Skenario 2: Matikan sementara PostgreSQL untuk membuktikan Custom 503 Failure Containment
echo ""
echo "[CHAOS 2] Menghentikan sementara PostgreSQL untuk menguji Failure Containment (Zero Stack-Trace Leak)..."
sudo systemctl stop postgresql
sleep 2

HTTP_CODE=$(curl -s -o /tmp/chaos_503_body.html -w "%{http_code}" -H "Host: localhost" http://127.0.0.1/)
echo "HTTP Status saat DB mati: ${HTTP_CODE}"

if [ "${HTTP_CODE}" = "503" ] && ! grep -qiE "password=|panic:|goroutine" /tmp/chaos_503_body.html; then
    echo "[PASS] Failure Containment sukses! Aplikasi merespons Custom 503 ramah tanpa membocorkan kredensial/stack-trace."
else
    sudo systemctl start postgresql
    echo "[FAIL] Respons saat DB down tidak sesuai standar keamanan (Kode: ${HTTP_CODE})!" >&2
    exit 1
fi

echo "Menyalakan kembali layanan PostgreSQL & menunggu sinkronisasi..."
sudo systemctl start postgresql
sleep 2
rm -f /tmp/chaos_503_body.html

RECOVER_CODE=$(curl -s -o /dev/null -w "%{http_code}" -H "Host: localhost" http://127.0.0.1/healthz)
if [ "${RECOVER_CODE}" = "200" ]; then
    echo "[PASS] Koneksi multi-tier pulih otomatis ke HTTP 200 OK begitu DB kembali aktif!"
else
    echo "[FAIL] Aplikasi gagal menyambung ulang ke PostgreSQL (Kode: ${RECOVER_CODE})!" >&2
    exit 1
fi

# Skenario 3: Validasi File Integrity Monitoring (FIM)
echo ""
echo "[CHAOS 3] Memverifikasi integritas konfigurasi via /usr/local/bin/check_integrity.sh..."
sudo /usr/local/bin/check_integrity.sh
echo "[PASS] Seluruh baseline SHA-256 cocok dan tidak ada perubahan ilegal."
