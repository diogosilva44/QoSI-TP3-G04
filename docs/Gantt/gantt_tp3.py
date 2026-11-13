#!/usr/bin/env python3
"""Gera o diagrama de Gantt do TP3 (QoSI) em PDF e PNG.

Uso:  python3 docs/gantt_tp3.py      (gera gantt_tp3.pdf e gantt_tp3.png ao lado do script)
Dependência: pip3 install matplotlib

Para atualizar o plano, edita apenas TAREFAS, ENTREGAS e FASES.
Semanas contam a partir de 1; 'inicio' e 'duracao' estão em semanas.
Estado: "feito" = cor escura; "previsto" = tom claro da mesma cor.
"""
from pathlib import Path
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Patch
from matplotlib.lines import Line2D
from matplotlib.colors import to_rgb, to_hex

# categoria -> cor base
CORES = {
    "Planeamento e base":  "#3B5B92",
    "VNFs":                "#2E7D6B",
    "Integração e testes": "#B5651D",
    "Relatório":           "#7A4E8C",
}

# (nome, categoria, semana_inicio, duracao_em_semanas, estado)  estado: "feito" | "previsto"
TAREFAS = [
    ("Topologia CORE + imagem Docker", "Planeamento e base",  1, 2, "feito"),
    ("Proposta + Gantt",               "Planeamento e base",  1, 2, "feito"),
    ("Geradores de tráfego",           "Planeamento e base",  2, 2, "previsto"),
    ("VNF classificação (DSCP)",       "VNFs",                3, 1, "feito"),
    ("VNF controlo de acesso",         "VNFs",                3, 1, "previsto"),
    ("VNF policiamento (tc)",          "VNFs",                3, 2, "previsto"),
    ("VNF monitorização",              "VNFs",                4, 1, "previsto"),
    ("Encadeamento + integração",      "Integração e testes", 4, 2, "previsto"),
    ("Testes e medições",              "Integração e testes", 5, 2, "previsto"),
    ("Otimização de parâmetros",       "Integração e testes", 6, 1, "previsto"),
    ("Experiências finais",            "Integração e testes", 7, 1, "previsto"),
    ("Relatório final + vídeo",        "Relatório",           6, 2, "previsto"),
]

# (rótulo, semana em que termina)  -> losango no fim dessa semana
ENTREGAS = [("Proposta", 3), ("Progresso", 5), ("Final", 7)]

# (rótulo, primeira semana, última semana)
FASES = [("Fase 1", 1, 2), ("Fase 2", 3, 4), ("Fase 3", 5, 6), ("Fase 4", 7, 7)]

N_SEM = 7
COR_LINHA = "#BBBBBB"


def claro(cor, f=0.6):
    """Mistura a cor com branco (f = fração de branco)."""
    return to_hex(tuple(c + (1 - c) * f for c in to_rgb(cor)))


plt.rcParams.update({"font.family": "serif",
                     "font.serif": ["DejaVu Serif", "Times New Roman", "Liberation Serif"]})

n = len(TAREFAS) + 1                      # +1 linha para as entregas
fig, ax = plt.subplots(figsize=(9.5, 5.8))

for i, (nome, cat, ini, dur, estado) in enumerate(TAREFAS):
    base = CORES[cat]
    ax.barh(n - 1 - i, dur, left=ini - 1, height=0.5,
            color=base if estado == "feito" else claro(base),
            edgecolor=base, linewidth=0.9, zorder=3)

for rotulo, sem in ENTREGAS:
    ax.plot(sem, 0, marker="D", color="black", markersize=7, zorder=4, clip_on=False)
    ax.text(sem - 0.15, 0, rotulo, ha="right", va="center", fontsize=8.5)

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

legenda = [Patch(facecolor=c, edgecolor=c, label=k) for k, c in CORES.items()]
legenda += [Patch(facecolor="#555555", edgecolor="#555555", label="Concluído (tom escuro)"),
            Patch(facecolor=claro("#555555"), edgecolor="#555555", label="Previsto (tom claro)"),
            Line2D([], [], marker="D", color="black", linestyle="", label="Entrega")]
ax.legend(handles=legenda, loc="upper center", bbox_to_anchor=(0.45, -0.02),
          ncol=4, frameon=False, fontsize=8.5)

fig.tight_layout()
saida = Path(__file__).resolve().parent
fig.savefig(saida / "Diagrama_Gantt.pdf")
fig.savefig(saida / "Diagrama_Gantt.png", dpi=200)
print("Gerado:", saida / "Diagrama_Gantt.pdf", "e", saida / "Diagrama_Gantt.png")