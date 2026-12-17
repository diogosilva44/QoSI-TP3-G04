#!/usr/bin/env bash
# E1: custo da cadeia de VNFs. Cada fluxo (voz, video, bulk) corre SOZINHO, em fifo e em qos,
# a 10 Mbit/s. Cada fluxo e um "cenario" (results/e1-<fluxo>/).
# Uma corrida que falhe e repetida ate 3 vezes; as falhadas ficam em results/_falhas/ (fora do Git).
#
# Variaveis opcionais: REPS=3  FLUXOS="voz video bulk"  DUR=30

set -uo pipefail
cd "$(dirname "$0")/.."
REPS=${REPS:-3}
FLUXOS=${FLUXOS:-"voz video bulk"}
mkdir -p experiments/results/_falhas
sudo -v

for f in $FLUXOS; do
  for modo in fifo qos; do
    for rep in $(seq 1 "$REPS"); do
      dir="experiments/results/e1-$f/$modo-10M/rep-$rep"
      if [[ -e "$dir" ]]; then echo "ja existe: $dir"; continue; fi
      for t in 1 2 3; do
        echo "== e1 $f $modo rep $rep (tentativa $t) $(date +%T)"
        if SO=$f DUR=${DUR:-30} experiments/run.sh "e1-$f" "$modo" 10 "$rep" | tail -n 12 > /tmp/run-e1-last.txt; then
          echo "   ok"; break
        fi
        echo "   FALHOU"
        if [[ -e "$dir" ]]; then mv "$dir" "experiments/results/_falhas/e1-$f-$modo-rep$rep-t$t"; fi
      done
    done
  done
done
echo "Fim: $(date +%T)"
