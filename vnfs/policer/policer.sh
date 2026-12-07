#!/bin/bash
# VNF de policiamento e agendamento (vnf-policiamento).
#
# Uso:  policer.sh fifo <gargalo>    uma so fila limitada ao gargalo (referencia)
#       policer.sh qos  <gargalo>    tres classes HTB escolhidas pelo DSCP
#       policer.sh off               remove a limitacao
#       policer.sh status            mostra as filas e os contadores
#
# <gargalo> e o debito do link em Mbit/s (numero inteiro), por exemplo 10.
# Corre no no "vnf-policiamento" e atua na saida eth1 (sentido pc -> servidor).
#
# Variaveis opcionais (antes do comando):
#   IF=eth1        interface onde se aplica
#   LIMITE=100     tamanho de cada fila, em pacotes
#   VIDEO_PCT=50   percentagem do gargalo reservada ao video (modo qos)
#   POLICE_VOZ_KBIT=0   se > 0, policia a voz a esse debito (kbit/s de IP), modo qos

set -eu

MODO=${1:-}
GARGALO=${2:-}
IF=${IF:-eth1}
LIMITE=${LIMITE:-100}
VIDEO_PCT=${VIDEO_PCT:-50}
VOZ_KBIT=300                 # debito maximo da voz (G.711 usa ~64 kbit/s)
POLICE_VOZ_KBIT=${POLICE_VOZ_KBIT:-0}   # 0 = policiamento desligado

uso() {
    sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
}

command -v tc >/dev/null || { echo "Falta o comando tc (iproute2)." >&2; exit 1; }

# Apaga a disciplina de filas atual (inclui a que o CORE criou com o netem)
limpar() { tc qdisc del dev "$IF" root 2>/dev/null || true; }

# Envia para a classe $2 os pacotes cujo campo TOS/DSCP e $1 (a mascara ignora os bits ECN)
filtro() {
    tc filter add dev "$IF" parent 1: protocol ip prio 1 u32 \
        match ip tos "$1" 0xfc flowid "$2"
}

# Os debitos ficam em kbit/s
total_kbit() {
    [[ "$GARGALO" =~ ^[0-9]+$ && "$GARGALO" -ge 1 ]] || {
        echo "O gargalo tem de ser um numero inteiro de Mbit/s (ex.: 10)." >&2; exit 1; }
    TOTAL=$((GARGALO * 1000))
}

case "$MODO" in
    fifo)
        total_kbit
        limpar
        tc qdisc add dev "$IF" root handle 1: htb default 10
        tc class add dev "$IF" parent 1: classid 1:10 htb rate ${TOTAL}kbit ceil ${TOTAL}kbit
        tc qdisc add dev "$IF" parent 1:10 handle 10: pfifo limit "$LIMITE"
        echo "fifo: ${GARGALO} Mbit/s, uma fila de ${LIMITE} pacotes, sem distinguir classes."
        ;;
    qos)
        total_kbit
        VIDEO_KBIT=$((TOTAL * VIDEO_PCT / 100))
        BULK_KBIT=$((TOTAL - VOZ_KBIT - VIDEO_KBIT))
        [[ "$BULK_KBIT" -gt 0 ]] || { echo "Debito insuficiente para as tres classes." >&2; exit 1; }
        [[ "$POLICE_VOZ_KBIT" =~ ^[0-9]+$ ]] || { echo "POLICE_VOZ_KBIT tem de ser um numero inteiro (kbit/s)." >&2; exit 1; }
        limpar
        tc qdisc add dev "$IF" root handle 1: htb default 30
        # Classe pai: o gargalo
        tc class add dev "$IF" parent 1: classid 1:1 htb rate ${TOTAL}kbit ceil ${TOTAL}kbit
        # Voz (EF): prioridade maxima, limitada a ${VOZ_KBIT} kbit/s
        tc class add dev "$IF" parent 1:1 classid 1:10 htb rate ${VOZ_KBIT}kbit ceil ${VOZ_KBIT}kbit prio 0
        # Video (AF41): garante ${VIDEO_PCT}% do gargalo e pode usar o que sobrar
        tc class add dev "$IF" parent 1:1 classid 1:20 htb rate ${VIDEO_KBIT}kbit ceil ${TOTAL}kbit prio 1
        # Bulk (best effort): fica com o resto e pode usar o que sobrar
        tc class add dev "$IF" parent 1:1 classid 1:30 htb rate ${BULK_KBIT}kbit ceil ${TOTAL}kbit prio 2
        for c in 10 20 30; do
            tc qdisc add dev "$IF" parent 1:$c handle $c: pfifo limit "$LIMITE"
        done
        if [[ "$POLICE_VOZ_KBIT" -gt 0 ]]; then
            # Voz (EF) com policiamento: o que exceder o debito e descartado antes de entrar na fila
            tc filter add dev "$IF" parent 1: protocol ip prio 1 u32 \
                match ip tos 0xb8 0xfc \
                police rate ${POLICE_VOZ_KBIT}kbit burst 3k drop flowid 1:10
            echo "policiamento da voz: ${POLICE_VOZ_KBIT} kbit/s de IP (burst 3 kB)."
        else
            filtro 0xb8 1:10     # DSCP 46 (EF)   -> voz
        fi
        filtro 0x88 1:20     # DSCP 34 (AF41) -> video
        echo "qos: ${GARGALO} Mbit/s -> voz ${VOZ_KBIT} kbit/s (prio 0), video ${VIDEO_KBIT} kbit/s (prio 1), bulk ${BULK_KBIT} kbit/s (prio 2)."
        ;;
    off)
        limpar
        echo "Limitacao removida (a eth1 deixa de ter gargalo; para repor o do CORE, reiniciar a sessao)."
        ;;
    status)
        tc -s qdisc show dev "$IF"
        tc -s class show dev "$IF"
        ;;
    *)
        uso
        ;;
esac
