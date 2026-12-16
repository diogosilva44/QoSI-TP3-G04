#!/usr/bin/env bash
# Com a sessão CORE ativa, iniciar a monitorização e, opcionalmente, um ensaio.
set -euo pipefail
cd "$(dirname "$0")/.."
if (( $# != 0 && $# != 4 )); then
    echo "Uso: $0 [cenario fifo|qos gargalo_Mbit repeticao]" >&2
    exit 2
fi
for tool in docker vcmd python3 curl iperf3; do
    command -v "$tool" >/dev/null || { echo "Falta $tool. Ver scripts/setup.sh." >&2; exit 1; }
done
engine=(docker)
if ! docker info >/dev/null 2>&1; then
    sudo -v
    engine=(sudo docker)
fi
compose=("${engine[@]}" compose -f orchestration/docker-compose.yml)
"${engine[@]}" exec vnf-classificacao iptables -t mangle -S QOSI_CLASS >/dev/null
"${engine[@]}" exec vnf-controlo-acesso nft list table inet qosi_firewall >/dev/null
"${engine[@]}" exec vnf-policiamento tc class show dev eth1
"${engine[@]}" exec vnf-monitorizacao nft list table inet qosi_monitor >/dev/null
DOCKER="${engine[*]}" PORTA=9101 python3 vnfs/monitor/exporter.py &
exporter=$!
trap 'kill "$exporter" 2>/dev/null || true' EXIT
for attempt in {1..20}; do
    kill -0 "$exporter"
    if metrics=$(curl -fs --max-time 3 http://127.0.0.1:9101/metrics); then break; fi
    sleep 0.25
done
kill -0 "$exporter"
if [[ $(grep -c '^qosi_alvo_up{.*} 1$' <<<"${metrics:-}") -ne 2 ]]; then
    echo "Falhou a leitura do monitor ou do policiador." >&2
    exit 1
fi
"${compose[@]}" up -d
echo "Grafana em http://127.0.0.1:3000. Ctrl+C termina o exportador."
if (( $# )); then
    bash experiments/run.sh "$@"
fi
wait "$exporter"
