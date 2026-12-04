#!/usr/bin/env bash
# Analisa uma captura feita em eth1 do classificador, no sentido PC -> servidor.
set -euo pipefail
[[ $# -ge 1 && $# -le 2 ]] || { echo "Uso: $0 captura.pcap [todos|voz|video|bulk]" >&2; exit 2; }
pcap=$1
mode=${2:-todos}
case "$mode" in todos|voz|video|bulk) ;; *) echo "Modo inválido." >&2; exit 2;; esac
command -v tcpdump >/dev/null || { echo "Instala tcpdump." >&2; exit 1; }
[[ -r "$pcap" ]] || { echo "Captura ilegível: $pcap" >&2; exit 1; }
count() {
    tcpdump -nn -r "$pcap" "$1" | awk 'END {print NR+0}'
}
check() {
    local name=$1 proto=$2 port=$3 tos=$4 total wrong
    local filter="ip and src host 10.0.1.1 and dst host 10.0.5.2 and $proto dst port $port"
    total=$(count "$filter")
    wrong=$(count "($filter) and (ip[1] & 0xfc != $tos)")
    if [[ "$total" -eq 0 || "$wrong" -ne 0 ]]; then
        echo "FALHOU $name: $total pacotes, $wrong com DSCP inesperado."
        return 1
    fi
    echo "OK $name: $total pacotes com DSCP esperado."
}
# DSCP ocupa os seis bits superiores; ignorar ECN nos dois inferiores.
status=0
if [[ "$mode" == todos || "$mode" == voz ]]; then check voz udp 5001 0xb8 || status=1; fi
if [[ "$mode" == todos || "$mode" == video ]]; then check video udp 5002 0x88 || status=1; fi
if [[ "$mode" == todos || "$mode" == bulk ]]; then check bulk tcp 5003 0x00 || status=1; fi
exit "$status"
