#!/usr/bin/env bash
# ==============================================================================
# MODUL ANGGOTA C (Pertemuan 14 - Cross-Team Black-Box Auditor: Nmap & ApacheBench)
# Digunakan untuk menguji ketahanan server sendiri maupun VM milik Kelompok Mitra
# Contoh pakai: bash tests/peer_audit_suite.sh 192.168.10.50
# ==============================================================================
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../scripts/lib_common.sh"

TARGET_IP="${1:-127.0.0.1}"
EVIDENCE_DIR="${2:-/tmp/peer_audit_evidence_${TARGET_IP}}"
mkdir -p "${EVIDENCE_DIR}"

echo "================================================================="
echo " Memulai Cross-Team Peer Audit terhadap Target: ${TARGET_IP}"
echo " Direktori Bukti Audit: ${EVIDENCE_DIR}"
echo "================================================================="

# 1. Surface & Port Scanning dengan Nmap
if command -v nmap >/dev/null 2>&1; then
    echo "[1/3] Menjalankan pemindaian port TCP Nmap pada ${TARGET_IP}..."
    nmap -Pn -sT -sV -T4 -p 22,80,443,3306,5432,6379,8000,8080 "${TARGET_IP}" | tee "${EVIDENCE_DIR}/nmap_scan.txt"
    if grep -E "^(3306|5432|8000)/tcp[[:space:]]+open" "${EVIDENCE_DIR}/nmap_scan.txt" >/dev/null; then
        echo "[WARNING - CRITICAL FINDING] Port private/database terdeteksi terbuka pada ${TARGET_IP}!"
    else
        echo "[PASS] Zero-Trust Port Compliance: Port database & internal app tertutup rapat."
    fi
else
    echo "[SKIP] Paket 'nmap' belum terpasang di mesin auditor."
fi

# 2. Stress Testing Beban Tinggi dengan ApacheBench (5.000 request, concurrency 100)
echo ""
if command -v ab >/dev/null 2>&1; then
    echo "[2/3] Menjalankan Stress Load Test ApacheBench (5.000 requests, concurrency 100)..."
    ab -n 5000 -c 100 "http://${TARGET_IP}/" | tee "${EVIDENCE_DIR}/apachebench_5000.txt"
    grep -E "Requests per second:|Failed requests:|Time per request:" "${EVIDENCE_DIR}/apachebench_5000.txt" || true
else
    echo "[INFO] Utilitas 'ab' tidak ditemukan, menjalankan fallback paralel curl (500 req, 50 workers)..."
    seq 1 500 | xargs -n 1 -P 50 -I {} curl -s -o /dev/null -w "%{http_code}\n" "http://${TARGET_IP}/" | sort | uniq -c | tee "${EVIDENCE_DIR}/curl_stress.txt"
fi

# 3. Pemeriksaan Kebocoran Header & Stack Trace Error
echo ""
echo "[3/3] Memeriksa HTTP Security Headers & Server Token Disclosure..."
curl -sI "http://${TARGET_IP}/" | tee "${EVIDENCE_DIR}/http_headers.txt"

echo ""
echo "[DONE] Seluruh bukti pengujian silang tersimpan di: ${EVIDENCE_DIR}"
