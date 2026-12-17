#!/usr/bin/env bash
# Corre UMA experiencia completa e guarda os resultados em
#   experiments/results/<cenario>/<modo>-<gargalo>M/rep-<n>/
#
# Uso: experiments/run.sh <cenario> <fifo|qos> <gargalo Mbit/s> <repeticao>
# Ex.: experiments/run.sh e2 qos 10 1
#
# Corre na VM (fora do CORE), com a sessao ativa. Variaveis opcionais:
#   DUR=30                duracao da voz e do video, em segundos (minimo 20)
#   VOZ_RATE=64K VIDEO_RATE=4M BULK_RATE=0   debitos (valores da proposta; 0 = TCP sem limite)
#   VIDEO_PCT=50          percentagem do gargalo reservada ao video (modo qos)
#   ICMP_EXC=1            1 = preserva apenas DSCP 46/34 do ICMP (medir latencia por classe)
#   DEST=10.0.5.2         destino dos fluxos
#   SO=voz|video|bulk     corre so esse fluxo (E1); por omissao correm os tres
#
# Cronologia: voz e video a 0 s; bulk de 3 s a DUR-3 s; pings de 5 s a DUR-5 s.
# Ficheiros por repeticao: resumo.json (debito, perdas, jitter por segundo e RTT),
# ping-*.txt, tc-*.txt, iperf-*/ (JSON dos clientes) e servidor/ (logs por segundo).

set -euo pipefail

# Guarda o stdin do terminal: um comando lancado com & num script fica com stdin=/dev/null
# e o vcmd comporta-se mal assim. Os comandos em segundo plano recebem este descritor (<&3).
exec 3<&0

CENARIO=${1:-}; MODO=${2:-}; G=${3:-}; REP=${4:-}
DUR=${DUR:-30}
DEST=${DEST:-10.0.5.2}
VOZ_RATE=${VOZ_RATE:-64K}
VIDEO_RATE=${VIDEO_RATE:-4M}
BULK_RATE=${BULK_RATE:-0}
VIDEO_PCT=${VIDEO_PCT:-50}
ICMP_EXC=${ICMP_EXC:-1}
SO=${SO:-}

uso() { sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }
[[ -n "$CENARIO" && "$MODO" =~ ^(fifo|qos)$ && "$G" =~ ^[0-9]+$ && "$REP" =~ ^[0-9]+$ ]] || uso
[[ -z "$SO" || "$SO" =~ ^(voz|video|bulk)$ ]] || { echo "SO tem de ser voz, video ou bulk." >&2; exit 1; }
[[ "$DUR" =~ ^[0-9]+$ && "$DUR" -ge 20 ]] || { echo "DUR tem de ser um inteiro >= 20." >&2; exit 1; }

# Pasta do repositorio (a pasta acima de experiments/) e pasta desta repeticao
REPO=$(cd "$(dirname "$0")/.." && pwd)
OUT="$REPO/experiments/results/$CENARIO/$MODO-${G}M/rep-$REP"
[[ ! -e "$OUT" ]] || { echo "Ja existe: $OUT (apaga-o ou usa outra repeticao)." >&2; exit 1; }

# Sessao do CORE: descobre o numero (pycore.1, pycore.2, ...) em vez de o escrever fixo
SESS=$(ls -d /tmp/pycore.* 2>/dev/null | sort -V | tail -1 || true)
[[ -n "$SESS" && -e "$SESS/pc" && -e "$SESS/servidor" ]] || { echo "Sessao do CORE nao encontrada (esta a correr?)." >&2; exit 1; }

sudo -v
sudo docker inspect vnf-policiamento >/dev/null 2>&1 || { echo "Falta o contentor vnf-policiamento." >&2; exit 1; }

# Executa um comando num no do CORE (pc ou servidor)
no() { local n=$1; shift; sudo vcmd -c "$SESS/$n" -- "$@"; }

parar_servidores() { no servidor pkill -x iperf3 2>/dev/null || true; }
SRV_PID=""
limpar_tudo() {
    trap - EXIT
    parar_servidores
    [[ -z "$SRV_PID" ]] || wait "$SRV_PID" 2>/dev/null || true
}
trap limpar_tudo EXIT
trap 'exit 130' INT

mkdir -p "$OUT"
printf 'cenario=%s\nmodo=%s\ngargalo_mbit=%s\nrepeticao=%s\ndur_s=%s\nvoz=%s\nvideo=%s\nbulk=%s\nvideo_pct=%s\nicmp_exc=%s\ninicio_utc=%s\n' \
    "$CENARIO" "$MODO" "$G" "$REP" "$DUR" "$VOZ_RATE" "$VIDEO_RATE" "$BULK_RATE" "$VIDEO_PCT" "$ICMP_EXC" "$(date -u +%FT%TZ)" > "$OUT/config.txt"

# 1. Gargalo (recria as classes, por isso os contadores do tc comecam a zero)
echo ">> gargalo: $MODO a $G Mbit/s"
sudo docker exec -i -e VIDEO_PCT="$VIDEO_PCT" vnf-policiamento bash -s -- "$MODO" "$G" \
    < "$REPO/vnfs/policer/policer.sh" | tee "$OUT/policer.txt"

# 2. Reaplicar o classificador comum: elimina também a antiga exceção ICMP geral.
# ICMP_EXC=1 preserva só 46/34; 0 repõe todas as marcas ICMP a zero.
sudo docker exec -i -e ICMP_EXC="$ICMP_EXC" vnf-classificacao bash -s \
    < "$REPO/vnfs/classifier/classificacao.sh"

# 3. Servidores iperf3 no no "servidor", em segundo plano, com logs novos
echo ">> servidores"
parar_servidores; sleep 1
no servidor bash "$REPO/traffic/servidor.sh" "$OUT/servidor" > "$OUT/servidor-stdout.txt" 2>&1 <&3 &
SRV_PID=$!
sleep 3

# 4. Fluxos no no "pc". Voz e video primeiro (a negociacao do iperf3 passa pela rede ainda
#    livre); o bulk entra 3 s depois e sai 3 s antes, para o fim dos testes de voz e video
#    tambem nao apanhar a fila cheia. Os pings (normal=bulk, EF=voz, AF41=video) ficam
#    dentro da janela de congestionamento.
echo ">> fluxos: voz e video ${DUR} s; bulk de 3 s a $((DUR - 3)) s (voz $VOZ_RATE, video $VIDEO_RATE, bulk $BULK_RATE)"
CLIS=()
if [[ -z "$SO" || "$SO" == voz ]]; then
    no pc env VOZ_RATE="$VOZ_RATE" bash "$REPO/traffic/cliente.sh" voz "$DEST" "$DUR" "$OUT/iperf-voz" \
        > "$OUT/cliente-voz.txt" 2>&1 <&3 & CLIS+=($!)
fi
if [[ -z "$SO" || "$SO" == video ]]; then
    no pc env VIDEO_RATE="$VIDEO_RATE" bash "$REPO/traffic/cliente.sh" video "$DEST" "$DUR" "$OUT/iperf-video" \
        > "$OUT/cliente-video.txt" 2>&1 <&3 & CLIS+=($!)
fi
sleep 3
if [[ -z "$SO" || "$SO" == bulk ]]; then
    no pc env BULK_RATE="$BULK_RATE" bash "$REPO/traffic/cliente.sh" bulk "$DEST" "$((DUR - 6))" "$OUT/iperf-bulk" \
        > "$OUT/cliente-bulk.txt" 2>&1 <&3 & CLIS+=($!)
fi
sleep 2
N=$(( (DUR - 10) * 5 ))
PINGS=()
no pc ping -i 0.2 -c "$N" "$DEST"          > "$OUT/ping-be.txt"   2>&1 <&3 & PINGS+=($!)
no pc ping -i 0.2 -c "$N" -Q 0xb8 "$DEST"  > "$OUT/ping-ef.txt"   2>&1 <&3 & PINGS+=($!)
no pc ping -i 0.2 -c "$N" -Q 0x88 "$DEST"  > "$OUT/ping-af41.txt" 2>&1 <&3 & PINGS+=($!)

# Espera pelos pings e depois pelos clientes, no maximo 10 s. Se algum ficar preso, termina-se:
# os dados por segundo ja estao nos logs dos servidores.
for p in "${PINGS[@]}"; do wait "$p" || true; done
vivos() { local p; for p in "${CLIS[@]}"; do kill -0 "$p" 2>/dev/null && return 0; done; return 1; }
ESPERA=0
while vivos && [[ "$ESPERA" -lt 10 ]]; do sleep 1; ESPERA=$((ESPERA + 1)); done
if vivos; then
    ESTADO=encravado
    no pc pkill -x iperf3 2>/dev/null || true
    for p in "${CLIS[@]}"; do wait "$p" 2>/dev/null || true; done
else
    ESTADO=ok
    for p in "${CLIS[@]}"; do wait "$p" || ESTADO=erro; done
fi

# 5. Estado do tc logo apos os fluxos
sudo docker exec vnf-policiamento tc -s class show dev eth1  > "$OUT/tc-class.txt"
sudo docker exec vnf-policiamento tc -s qdisc show dev eth1  > "$OUT/tc-qdisc.txt"
sudo docker exec vnf-policiamento tc filter show dev eth1    > "$OUT/tc-filter.txt"

# 6. Termina os servidores (o SIGTERM faz o iperf3 escrever o que tinha em memoria)
parar_servidores
wait "$SRV_PID" 2>/dev/null || true
SRV_PID=""

# 7. Os ficheiros criados dentro dos nos pertencem ao root: passam para ti
sudo chown -R "$(id -u):$(id -g)" "$OUT"
echo "clientes_iperf=$ESTADO" > "$OUT/estado.txt"

# 8. Resumo: debito, perdas e jitter por segundo (logs dos servidores) e RTT dos pings
stty sane 2>/dev/null || true
echo; echo "== Resumo ($CENARIO, $MODO, ${G} Mbit/s, rep $REP, clientes: $ESTADO) =="
RES=ok
python3 - "$OUT" "$DUR" "$SO" <<'PY' || RES=erro
import json, re, sys

out, dur = sys.argv[1], int(sys.argv[2])
so = sys.argv[3] if len(sys.argv) > 3 else ""
UN = {"": 1, "K": 1e3, "M": 1e6, "G": 1e9}
pat = re.compile(
    r"^\[\s*\d+\]\s+([\d.]+)-([\d.]+)\s+sec\s+[\d.]+\s+\w?Bytes\s+([\d.]+)\s+(\w?)bits/sec"
    r"(?:\s+([\d.]+)\s+ms\s+(\d+)/(\d+))?")

def fluxo(porta, ini, fim):
    """Linhas por segundo do log do servidor, sem os 'ini' primeiros e os 'fim' ultimos segundos."""
    pts = []
    try:
        linhas = open(f"{out}/servidor/porta-{porta}.log").read().splitlines()
    except OSError:
        linhas = []
    for l in linhas:
        m = pat.match(l)
        if not m:
            continue
        a, b = float(m.group(1)), float(m.group(2))
        if not (0.5 <= b - a <= 1.5):
            continue
        pts.append((float(m.group(3)) * UN[m.group(4)] / 1e6, m.group(5), m.group(6), m.group(7)))
    uteis = pts[ini:len(pts) - fim] if len(pts) > ini + fim else []
    mbps = [p[0] for p in uteis]
    jit = [float(p[1]) for p in uteis if p[1] is not None]
    lost = sum(int(p[2]) for p in uteis if p[2] is not None)
    tot = sum(int(p[3]) for p in uteis if p[3] is not None)
    r = {"intervalos": len(uteis),
         "mbps_medio": round(sum(mbps) / len(mbps), 3) if mbps else None}
    if jit:
        r["perdas_pct"] = round(100 * lost / tot, 2) if tot else 0.0
        r["jitter_medio_ms"] = round(sum(jit) / len(jit), 3)
        r["jitter_max_ms"] = round(max(jit), 3)
    return r

def ping(nome):
    r = {}
    try:
        t = open(f"{out}/ping-{nome}.txt").read()
    except OSError:
        return r
    m = re.search(r"([\d.]+)% packet loss", t)
    if m:
        r["perdas_pct"] = float(m.group(1))
    m = re.search(r"= ([\d.]+)/([\d.]+)/([\d.]+)/([\d.]+) ms", t)
    if m:
        r["rtt_min_ms"], r["rtt_medio_ms"], r["rtt_max_ms"] = (float(m.group(i)) for i in (1, 2, 3))
    return r

res = {"voz": fluxo(5001, 5, 5), "video": fluxo(5002, 5, 5), "bulk": fluxo(5003, 2, 1),
       "ping": {n: ping(n) for n in ("be", "ef", "af41")}}
json.dump(res, open(f"{out}/resumo.json", "w"), indent=2)

for n in ("voz", "video"):
    r = res[n]
    if so and so != n:
        continue
    print(f"{n:5s} {r['mbps_medio']} Mbit/s, perdas {r.get('perdas_pct')}%, "
          f"jitter medio {r.get('jitter_medio_ms')} ms (max {r.get('jitter_max_ms')}), {r['intervalos']} s")
if not so or so == "bulk":
    print(f"bulk  {res['bulk']['mbps_medio']} Mbit/s, {res['bulk']['intervalos']} s")
for n, r in res["ping"].items():
    print(f"ping {n:5s} rtt medio {r.get('rtt_medio_ms')} ms, max {r.get('rtt_max_ms')} ms, perdas {r.get('perdas_pct')}%")

ok = ((so not in ("", "voz") or res["voz"]["intervalos"] >= dur - 14)
      and (so not in ("", "video") or res["video"]["intervalos"] >= dur - 14)
      and (so not in ("", "bulk") or res["bulk"]["intervalos"] >= dur - 13))
if not ok:
    print("AVISO: faltam intervalos nos logs dos servidores.")
sys.exit(0 if ok else 1)
PY
echo "dados_servidores=$RES" >> "$OUT/estado.txt"
echo "Resultados em: $OUT"
[[ "$RES" == ok ]] || exit 1
