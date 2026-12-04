#!/usr/bin/env bash
set -euo pipefail
usage() {
    echo "Uso: $0 [todos|voz|video|bulk] [servidor=10.0.5.2] [segundos=30] [diretorio-novo]"
    echo "Variáveis: VOZ_RATE=100K VIDEO_RATE=6M BULK_RATE=8M (0 = TCP sem limite)."
}
[[ ${1:-} != --help ]] || { usage; exit 0; }
mode=${1:-todos}
host=${2:-10.0.5.2}
duration=${3:-30}
out=${4:-resultados/$(date -u +%Y%m%dT%H%M%SZ)-$mode-$$}
case "$mode" in todos|voz|video|bulk) ;; *) usage >&2; exit 2;; esac
[[ "$duration" =~ ^[1-9][0-9]*$ ]] || { echo "Duração deve ser um inteiro positivo." >&2; exit 2; }
[[ -n "$host" && "$host" != -* ]] || { echo "Servidor inválido." >&2; exit 2; }
command -v iperf3 >/dev/null || { echo "Instala iperf3 neste host." >&2; exit 1; }
voz_rate=${VOZ_RATE:-100K}
video_rate=${VIDEO_RATE:-6M}
bulk_rate=${BULK_RATE:-8M}
for rate in "$voz_rate" "$video_rate" "$bulk_rate"; do
    [[ "$rate" =~ ^[0-9]+([.][0-9]+)?[KMG]?$ ]] || { echo "Taxa inválida: $rate" >&2; exit 2; }
done
for rate in "$voz_rate" "$video_rate"; do
    [[ "$rate" =~ [1-9] ]] || { echo "As taxas UDP devem ser positivas." >&2; exit 2; }
done
mkdir -p "$(dirname "$out")"
mkdir "$out" || { echo "Usa um diretório novo para não sobrescrever resultados." >&2; exit 1; }
out=$(cd "$out" && pwd)
printf 'inicio_utc=%s\nmodo=%s\nservidor=%s\nduracao_s=%s\nvoz_rate=%s\nvideo_rate=%s\nbulk_rate=%s\n'     "$(date -u +%FT%TZ)" "$mode" "$host" "$duration" "$voz_rate" "$video_rate" "$bulk_rate" >"$out/ensaio.txt"
iperf3 --version >"$out/iperf3-version.txt"
pids=()
names=()
cleanup() {
    trap - EXIT INT TERM
    for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
    for pid in "${pids[@]}"; do wait "$pid" 2>/dev/null || true; done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
launch() {
    local name=$1
    shift
    iperf3 -c "$host" -t "$duration" -i 1 -J "$@" >"$out/$name.json" 2>"$out/$name.stderr" &
    pids+=("$!")
    names+=("$name")
}
# Não marcar DSCP no emissor: a marcação deve ser feita pela VNF.
if [[ "$mode" == todos || "$mode" == voz ]]; then
    launch voz -p 5001 -u -b "$voz_rate" -l 160
fi
if [[ "$mode" == todos || "$mode" == video ]]; then
    launch video -p 5002 -u -b "$video_rate" -l 1200
fi
if [[ "$mode" == todos || "$mode" == bulk ]]; then
    launch bulk -p 5003 -b "$bulk_rate"
fi
status=0
for i in "${!pids[@]}"; do
    if wait "${pids[$i]}"; then
        printf '%s=ok\n' "${names[$i]}" >>"$out/estado.txt"
    else
        code=$?
        printf '%s=erro:%s\n' "${names[$i]}" "$code" >>"$out/estado.txt"
        status=1
    fi
done
# Todos os filhos já foram recolhidos.
pids=()
echo "Resultados: $out"
exit "$status"
