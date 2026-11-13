#!/usr/bin/env python3
"""Gera o diagrama de Gantt do TP3 (QoSI) em PDF e PNG.

Uso:  python3 docs/gantt_tp3.py      (gera gantt_tp3.pdf e gantt_tp3.png ao lado do script)
Dependência: pip3 install matplotlib

Para atualizar o plano, edita apenas TAREFAS, ENTREGAS e FASES.
Semanas contam a partir de 1; 'inicio' e 'duracao' estão em semanas.
"""
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Patch
from matplotlib.lines import Line2D

# (nome, semana_inicio, duracao_em_semanas, estado)  estado: "feito" | "previsto"
TAREFAS = [
    ("Topologia CORE + imagem Docker",   1, 2, "feito"),
    ("Proposta + Gantt",                 1, 3, "previsto"),
    ("Geradores de tráfego",             2, 2, "previsto"),
    ("VNF classificação (DSCP)",         3, 1, "feito"),
    ("VNF controlo de acesso",           3, 1, "previsto"),
    ("VNF policiamento (tc)",            3, 2, "previsto"),
    ("VNF monitorização",                4, 1, "previsto"),
    ("Encadeamento + integração",        4, 2, "previsto"),
    ("Testes e medições",                5, 2, "previsto"),
    ("Otimização de parâmetros",         6, 1, "previsto"),
    ("Experiências finais",              7, 1, "previsto"),
    ("Relatório final + vídeo",          6, 2, "previsto"),
]

# (rótulo, semana em que termina)  -> losango no fim dessa semana
ENTREGAS = [("Proposta", 3), ("Progresso", 5), ("Final", 7)]

# (rótulo, primeira semana, última semana)
FASES = [("Fase 1", 1, 2), ("Fase 2", 3, 4), ("Fase 3", 5, 6), ("Fase 4", 7, 7)]

N_SEM = 7
COR_FEITO, COR_PREV, COR_LINHA = "#2F2F2F", "#9AA5B1", "#BBBBBB"

plt.rcParams.update({"font.family": "serif",
                     "font.serif": ["DejaVu Serif", "Times New Roman", "Liberation Serif"]})

n = len(TAREFAS) + 1                      # +1 linha para as entregas
fig, ax = plt.subplots(figsize=(9.5, 5.4))

for i, (nome, ini, dur, estado) in enumerate(TAREFAS):
    y = n - 1 - i
    ax.barh(y, dur, left=ini - 1, height=0.5,
            color=COR_FEITO if estado == "feito" else COR_PREV,
            edgecolor="black", linewidth=0.6, zorder=3)

y_ent = 0
for rotulo, sem in ENTREGAS:
    ax.plot(sem, y_ent, marker="D", color="black", markersize=7, zorder=4, clip_on=False)
    ax.text(sem - 0.15, y_ent, rotulo, ha="right", va="center", fontsize=8.5)

ax.set_yticks(range(n))
ax.set_yticklabels(["Entregas (PDF)"] + [t[0] for t in TAREFAS][::-1], fontsize=9)
ax.set_ylim(-0.7, n - 0.3)
ax.set_xlim(0, N_SEM)
ax.set_xticks([s + 0.5 for s in range(N_SEM)])
ax.set_xticklabels([f"S{s + 1}" for s in range(N_SEM)], fontsize=9)
ax.set_xticks(range(N_SEM + 1), minor=True)
ax.grid(axis="x", which="minor", color=COR_LINHA, linewidth=0.6, zorder=0)
ax.tick_params(axis="x", which="both", length=0)
ax.tick_params(axis="y", length=0)
ax.xaxis.tick_top()
for s in ("right", "bottom", "left"):
    ax.spines[s].set_visible(False)

for rotulo, a, b in FASES:                # faixa das fases por cima das semanas
    ax.annotate(rotulo, xy=((a - 1 + b) / 2, 1.075), xycoords=("data", "axes fraction"),
                ha="center", va="bottom", fontsize=9, fontweight="bold")
    ax.plot([a - 1 + 0.06, b - 0.06], [1.07, 1.07], transform=ax.get_xaxis_transform(),
            color="black", linewidth=0.8, clip_on=False)

ax.legend(handles=[Patch(facecolor=COR_FEITO, edgecolor="black", label="Concluído (no repositório)"),
                   Patch(facecolor=COR_PREV, edgecolor="black", label="Previsto"),
                   Line2D([], [], marker="D", color="black", linestyle="", label="Entrega")],
          loc="upper center", bbox_to_anchor=(0.45, -0.02), ncol=3, frameon=False, fontsize=9)

fig.tight_layout()
saida = Path(__file__).resolve().parent
fig.savefig(saida / "Diagrama_Gantt.pdf")
fig.savefig(saida / "Diagrama_Gantt.png", dpi=200)
print("Gerado:", saida / "Diagrama_Gantt.pdf", "e", saida / "Diagrama_Gantt.png")
