#!/usr/bin/env bash
# E2: os tres fluxos em simultaneo, fifo e qos, a 5, 10 e 20 Mbit/s, 5 repeticoes.
# Uma corrida que falhe (faltam dados nos logs dos servidores) e repetida ate 3 vezes;
# as falhadas ficam em experiments/results/_falhas/ para analise.
#
# Variaveis opcionais: REPS=5  GARGALOS="5 10 20"  DUR=30  PAUSA=0 (segundos entre corridas)

set -uo pipefail
cd "$(dirname "$0")/.."
REPS=${REPS:-5}
GARGALOS=${GARGALOS:-"5 10 20"}
mkdir -p experiments/results/_falhas
sudo -v

for modo in fifo qos; do
  for g in $GARGALOS; do
    for rep in $(seq 1 "$REPS"); do
      dir="experiments/results/e2/$modo-${g}M/rep-$rep"
      if [[ -e "$dir" ]]; then echo "ja existe: $dir"; continue; fi
      for t in 1 2 3; do
        echo "== e2 $modo ${g}M rep $rep (tentativa $t) $(date +%T)"
        if DUR=${DUR:-30} experiments/run.sh e2 "$modo" "$g" "$rep" | tail -n 12 > /tmp/run-e2-last.txt; then
          echo "   ok"; sleep "${PAUSA:-0}"; break
        fi
        echo "   FALHOU"
        if [[ -e "$dir" ]]; then mv "$dir" "experiments/results/_falhas/e2-$modo-${g}M-rep$rep-t$t"; fi
        sleep "${PAUSA:-0}"
      done
    done
  done
done
echo "Fim: $(date +%T)"
