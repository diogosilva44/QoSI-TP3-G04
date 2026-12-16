#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sudo apt-get update
sudo apt-get install -y iperf3 tcpdump iproute2 iputils-ping python3 curl nftables
if ! command -v docker >/dev/null; then
    sudo apt-get install -y docker.io
fi
if ! sudo docker compose version >/dev/null 2>&1; then
    sudo apt-get install -y docker-compose-v2
fi
sudo docker info >/dev/null
sudo docker build -f topology/Dockerfile -t qosi-vnf:tp3 .
sudo docker compose -f orchestration/docker-compose.yml pull
for tool in core-daemon core-gui vcmd; do
    command -v "$tool" >/dev/null || { echo "Falta $tool. Instala o CORE conforme o README." >&2; exit 1; }
done
