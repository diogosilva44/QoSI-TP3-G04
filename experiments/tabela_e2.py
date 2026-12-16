#!/usr/bin/env python3
"""Tabela resumo de um cenario: media e desvio-padrao das repeticoes por modo e gargalo.

Uso: python3 experiments/tabela_e2.py [cenario]      (por omissao: e2)
Le  experiments/results/<cenario>/<modo>-<G>M/rep-*/resumo.json
Escreve a tabela no ecra (media±desvio) e em experiments/results/<cenario>/tabela.csv
(desvio-padrao da amostra; com uma so repeticao fica a 0).
"""
import csv
import glob
import json
import os
import re
import statistics as st
import sys

cenario = sys.argv[1] if len(sys.argv) > 1 else "e2"
base = os.path.join(os.path.dirname(os.path.abspath(__file__)), "results", cenario)

# (nome da coluna, caminho dentro do resumo.json)
COLUNAS = [
    ("voz_perdas_%", ("voz", "perdas_pct")),
    ("voz_jitter_ms", ("voz", "jitter_medio_ms")),
    ("video_Mbit/s", ("video", "mbps_medio")),
    ("video_perdas_%", ("video", "perdas_pct")),
    ("video_jitter_ms", ("video", "jitter_medio_ms")),
    ("bulk_Mbit/s", ("bulk", "mbps_medio")),
    ("rtt_be_ms", ("ping", "be", "rtt_medio_ms")),
    ("rtt_ef_ms", ("ping", "ef", "rtt_medio_ms")),
    ("rtt_af41_ms", ("ping", "af41", "rtt_medio_ms")),
]


def valor(d, caminho):
    for k in caminho:
        if not isinstance(d, dict) or k not in d:
            return None
        d = d[k]
    return d if isinstance(d, (int, float)) else None


grupos = {}
for d in glob.glob(os.path.join(base, "*-*M")):
    m = re.fullmatch(r"(fifo|qos)-(\d+)M", os.path.basename(d))
    if not m:
        continue
    modo, g = m.group(1), int(m.group(2))
    for f in sorted(glob.glob(os.path.join(d, "rep-*", "resumo.json"))):
        try:
            with open(f) as fh:
                grupos.setdefault((g, modo), []).append(json.load(fh))
        except (OSError, ValueError):
            print("aviso: nao consegui ler", f, file=sys.stderr)

if not grupos:
    sys.exit("sem resultados em " + base)

linhas = []   # para o CSV (media e desvio em colunas separadas)
ecra = []     # para o ecra (media±desvio)
for (g, modo) in sorted(grupos, key=lambda k: (k[0], 0 if k[1] == "fifo" else 1)):
    reps = grupos[(g, modo)]
    csv_l = {"gargalo_Mbit/s": g, "modo": modo, "reps": len(reps)}
    ecra_l = {"gargalo_Mbit/s": g, "modo": modo, "reps": len(reps)}
    for nome, caminho in COLUNAS:
        vs = [v for v in (valor(r, caminho) for r in reps) if v is not None]
        if vs:
            m_ = round(st.mean(vs), 2)
            s_ = round(st.stdev(vs), 2) if len(vs) > 1 else 0.0
            csv_l[nome], csv_l[nome + "_sd"] = m_, s_
            ecra_l[nome] = f"{m_}±{s_}"
        else:
            csv_l[nome], csv_l[nome + "_sd"] = "", ""
            ecra_l[nome] = ""
    linhas.append(csv_l)
    ecra.append(ecra_l)

campos_ecra = ["gargalo_Mbit/s", "modo", "reps"] + [c[0] for c in COLUNAS]
larg = {c: max(len(c), max(len(str(l[c])) for l in ecra)) for c in campos_ecra}
print("  ".join(c.ljust(larg[c]) for c in campos_ecra))
for l in ecra:
    print("  ".join(str(l[c]).ljust(larg[c]) for c in campos_ecra))

campos_csv = ["gargalo_Mbit/s", "modo", "reps"]
for nome, _ in COLUNAS:
    campos_csv += [nome, nome + "_sd"]
saida = os.path.join(base, "tabela.csv")
with open(saida, "w", newline="") as fh:
    w = csv.DictWriter(fh, fieldnames=campos_csv)
    w.writeheader()
    w.writerows(linhas)
print("\nGuardado em", saida)
