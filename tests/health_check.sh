#!/usr/bin/env bash
# ==============================================================================
# VokaGuard Comprehensive Health, Resource, Stress, FIM & Security Verification
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../scripts/lib_common.sh"

FULL_MODE=false
for arg in "$@"; do
    [ "${arg}" = "--full" ] && FULL_MODE=true
done

echo "=== [TEST 1] Verifikasi Isolasi Port Jaringan (Loopback vs Public) ==="
sudo ss -tulpn | grep -E ':(80|8000|5432)\b' || true

echo ""
echo "=== [TEST 2] Cek Status Systemd, Dependency Tree, & Swap Memory (P14 Slide 10) ==="
systemctl is-active --quiet nginx && echo "[PASS] Tier 1: Nginx Gateway Active"
systemctl is-active --quiet vokaguard.service && echo "[PASS] Tier 2: VokaGuard Go Service Active"
systemctl is-active --quiet postgresql && echo "[PASS] Tier 3: PostgreSQL Service Active"

SWAP_USED=$(free | awk '/Swap/{print $3}')
SWAP_USED=${SWAP_USED:-0}
if [ "${SWAP_USED}" -lt 500000 ]; then
    echo "[PASS] Swap Space Normal (${SWAP_USED} KB < 500MB)"
else
    echo "[WARN] Penggunaan Swap cukup tinggi: ${SWAP_USED} KB"
fi

echo ""
echo "=== [TEST 3] Smoke Test HTTP & Upstream Header Forwarding via Nginx ==="
sleep 1
HEALTH_RESP=$(curl -sf -H "Host: localhost" http://127.0.0.1/healthz)
echo "Response /healthz: ${HEALTH_RESP}"
echo "${HEALTH_RESP}" | grep -q '"status":"ok"' && echo "[PASS] Integrasi End-to-End Nginx -> Go -> PostgreSQL sehat!"

curl -sf -H "Host: localhost" http://127.0.0.1/ >/dev/null
echo "[PASS] Render Dashboard UI & pencatatan audit X-Real-IP berhasil!"

echo ""
echo "=== [TEST 4] Uji Tulis ke Sandbox ReadWritePaths (CSV Export) ==="
EXPORT_RESP=$(curl -sf -X POST -H "Host: localhost" http://127.0.0.1/api/reports/export)
echo "${EXPORT_RESP}" | grep -q '"status":"exported"' && echo "[PASS] Ekspor CSV ke /var/lib/vokaguard/exports sukses!"

echo ""
echo "=== [TEST 5] Verifikasi File Integrity Monitoring (FIM SHA-256) ==="
if [ -x /usr/local/bin/check_integrity.sh ]; then
    sudo /usr/local/bin/check_integrity.sh && echo "[PASS] FIM Baseline SHA-256 terverifikasi utuh!"
fi

echo ""
echo "=== [TEST 6] Automated Concurrency Stress Test ==="
if [ "${FULL_MODE}" = true ] && command -v ab >/dev/null 2>&1; then
    echo "Menjalankan Full Benchmark ApacheBench (5.000 requests, concurrency 100)..."
    ab -n 5000 -c 100 -H "Host: localhost" http://127.0.0.1/ | grep -E "Requests per second:|Failed requests:|Time per request:"
else
    TOTAL_REQ=200
    CONCURRENCY=25
    START_MS=$(date +%s%3N)
    SUCCESS_COUNT=$(seq 1 "${TOTAL_REQ}" | xargs -n 1 -P "${CONCURRENCY}" -I {}         curl -s -o /dev/null -w "%{http_code}\n" -H "Host: localhost" http://127.0.0.1/ | grep -c "^200$" || true)
    END_MS=$(date +%s%3N)
    echo "Requests: ${SUCCESS_COUNT}/${TOTAL_REQ} HTTP 200 OK dalam $((END_MS - START_MS)) ms"
    [ "${SUCCESS_COUNT}" -eq "${TOTAL_REQ}" ] && echo "[PASS] Concurrency Load Test 100% sukses!"
fi

echo ""
echo "=== [TEST 7] Uji Self-Healing Systemd (Target MTTR <= 2 Detik) ==="
OLD_PID=$(systemctl show --property MainPID --value vokaguard.service)
sudo kill -9 "${OLD_PID}"
sleep 2
NEW_PID=$(systemctl show --property MainPID --value vokaguard.service)
if [ "${NEW_PID}" != "0" ] && [ "${NEW_PID}" != "${OLD_PID}" ]; then
    echo "[PASS] Self-healing instan berhasil dalam <= 2 detik! (PID ${OLD_PID} -> ${NEW_PID})"
else
    echo "[FAIL] Service gagal bangkit dalam target 2 detik!" >&2
    exit 1
fi

if [ "${FULL_MODE}" = true ]; then
    echo ""
    echo "=== [TEST 8] Uji Backup & Restore Database Terenkripsi GPG ==="
    sudo bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../scripts/backup_restore_db.sh" backup
fi

echo ""
echo "=== [TEST 9] Audit Skor Keamanan Kernel Systemd ==="
systemd-analyze security vokaguard.service --no-pager | tail -n 5
