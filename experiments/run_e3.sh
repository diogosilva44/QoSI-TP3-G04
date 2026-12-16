#!/usr/bin/env bash
# E3: voz e video constantes, bulk com carga crescente, fifo e qos a 10 Mbit/s.
# Cada carga e um "cenario" (results/e3-<carga>/). 0 = bulk sem limite (e3-max).
# Uma corrida que falhe e repetida ate 3 vezes; as falhadas ficam em results/_falhas/ (fora do Git).
#
# Variaveis opcionais: REPS=2  CARGAS="1M 3M 5M 8M 0"  DUR=30

set -uo pipefail
cd "$(dirname "$0")/.."
REPS=${REPS:-2}
CARGAS=${CARGAS:-"1M 3M 5M 8M 0"}
mkdir -p experiments/results/_falhas
sudo -v

for c in $CARGAS; do
  nome=$c
  [[ $c == 0 ]] && nome=max
  for modo in fifo qos; do
    for rep in $(seq 1 "$REPS"); do
      dir="experiments/results/e3-$nome/$modo-10M/rep-$rep"
      if [[ -e "$dir" ]]; then echo "ja existe: $dir"; continue; fi
      for t in 1 2 3; do
        echo "== e3 bulk=$nome $modo rep $rep (tentativa $t) $(date +%T)"
        if BULK_RATE=$c DUR=${DUR:-30} experiments/run.sh "e3-$nome" "$modo" 10 "$rep" | tail -n 12 > /tmp/run-e3-last.txt; then
          echo "   ok"; break
        fi
        echo "   FALHOU"
        if [[ -e "$dir" ]]; then mv "$dir" "experiments/results/_falhas/e3-$nome-$modo-rep$rep-t$t"; fi
      done
    done
  done
done
echo "Fim: $(date +%T)"
