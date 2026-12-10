#!/usr/bin/env bash
# shellcheck disable=SC1091
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib_common.sh"

echo "[04/06] Mengompilasi binary Golang, memasang Systemd Unit & Nginx Reverse Proxy..."

(
    cd "${PROJECT_ROOT}/app"
    if [ ! -f go.sum ]; then
        go mod tidy
    fi
    CGO_ENABLED=0 go build -ldflags="-s -w" -o /tmp/vokaguard_bin .
)
sudo install -o vokaguard -g vokaguard -m 0750 /tmp/vokaguard_bin /opt/vokaguard/bin/vokaguard.release
sudo ln -sfn /opt/vokaguard/bin/vokaguard.release /opt/vokaguard/bin/vokaguard
sudo chown -h vokaguard:vokaguard /opt/vokaguard/bin/vokaguard
rm -f /tmp/vokaguard_bin

sudo cp "${PROJECT_ROOT}/systemd/vokaguard.service" /etc/systemd/system/vokaguard.service
sudo cp "${PROJECT_ROOT}/systemd/vokaguard.socket" /etc/systemd/system/vokaguard.socket
sudo chmod 0644 /etc/systemd/system/vokaguard.service /etc/systemd/system/vokaguard.socket
sudo systemctl daemon-reload
sudo systemctl enable --now vokaguard.service
sudo systemctl restart vokaguard.service

sudo mkdir -p /etc/nginx/sites-available
# shellcheck disable=SC2016
envsubst '${APP_PORT} ${DOMAIN_NAME}' < "${PROJECT_ROOT}/configs/nginx.conf.template" | sudo tee /etc/nginx/sites-available/vokaguard.conf >/dev/null

sudo ln -sfn /etc/nginx/sites-available/vokaguard.conf /etc/nginx/conf.d/vokaguard.conf
sudo rm -f /etc/nginx/sites-enabled/default

sudo nginx -t
sudo systemctl enable --now nginx
sudo systemctl reload nginx
