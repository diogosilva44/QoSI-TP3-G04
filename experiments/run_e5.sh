#!/usr/bin/env bash
# E5 a 10 Mbit/s: pesos do HTB (VIDEO_PCT) em qos, com os tres fluxos em simultaneo.
# Cada percentagem e um "cenario" (results/e5-pct<P>/). O 50% (omissao) esta em results/e2/qos-10M.
# Uma corrida que falhe e repetida ate 3 vezes; as falhadas ficam em results/_falhas/ (fora do Git).
#
# Variaveis opcionais: REPS=2  PCTS="30 40 70 85"  DUR=30

set -uo pipefail
cd "$(dirname "$0")/.."
REPS=${REPS:-2}
PCTS=${PCTS:-"30 40 70 85"}
mkdir -p experiments/results/_falhas
sudo -v

for p in $PCTS; do
  for rep in $(seq 1 "$REPS"); do
    dir="experiments/results/e5-pct$p/qos-10M/rep-$rep"
    if [[ -e "$dir" ]]; then echo "ja existe: $dir"; continue; fi
    for t in 1 2 3; do
      echo "== e5 VIDEO_PCT=$p rep $rep (tentativa $t) $(date +%T)"
      if VIDEO_PCT=$p DUR=${DUR:-30} experiments/run.sh "e5-pct$p" qos 10 "$rep" | tail -n 12 > /tmp/run-e5-last.txt; then
        echo "   ok"; break
      fi
      echo "   FALHOU"
      if [[ -e "$dir" ]]; then mv "$dir" "experiments/results/_falhas/e5-pct$p-rep$rep-t$t"; fi
    done
  done
done
echo "Fim: $(date +%T)"
