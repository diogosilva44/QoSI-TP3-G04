#!/usr/bin/env bash
# Executar no nó servidor; Ctrl+C termina apenas os processos deste script.
set -euo pipefail
command -v iperf3 >/dev/null || { echo "Instala iperf3 neste host." >&2; exit 1; }
out=${1:-resultados-servidor}
mkdir -p "$out"
out=$(cd "$out" && pwd)
pids=()
cleanup() {
    trap - EXIT INT TERM
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
    for pid in "${pids[@]}"; do wait "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for port in 5001 5002 5003; do
    iperf3 -s -p "$port" >"$out/porta-$port.log" 2>&1 &
    pids+=("$!")
done
sleep 1
for pid in "${pids[@]}"; do
    kill -0 "$pid" 2>/dev/null || { echo "Falha ao iniciar servidor; consulta $out." >&2; exit 1; }
done
echo "Servidores ativos nas portas 5001, 5002 e 5003. Logs: $out. Terminar: Ctrl+C."
# Se um servidor terminar, encerrar os restantes para evitar ensaios incompletos.
wait -n "${pids[@]}"
echo "Um servidor terminou; a encerrar os restantes." >&2
exit 1
