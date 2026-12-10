#!/usr/bin/env bash
# Zero-Touch Verification Entrypoint (Pertemuan 15 Slide 5 Compliance)
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec bash "${SCRIPT_DIR}/health_check.sh" "$@"
