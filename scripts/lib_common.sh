#!/usr/bin/env bash
# Shared Strict Mode, Temp Cleanup & Signal Trapping Library
set -euo pipefail
IFS=$'\n\t'

error_handler() {
    local script_name=$1
    local line_no=$2
    local last_command=$3
    echo "[CRITICAL ERROR] (${script_name}) Perintah '${last_command}' gagal pada baris ${line_no}!" >&2
    rm -f /tmp/vokaguard_bin /tmp/chaos_503_body.html 2>/dev/null || true
    exit 1
}

trap 'error_handler "${BASH_SOURCE[1]:-${BASH_SOURCE[0]}}" "${LINENO}" "${BASH_COMMAND}"' ERR
trap 'echo "[INFO] Eksekusi skrip dibatalkan oleh pengguna (SIGINT/SIGTERM)."; rm -f /tmp/vokaguard_bin 2>/dev/null || true; exit 130' INT TERM
