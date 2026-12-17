#!/usr/bin/env python3
"""Gera os graficos do relatorio a partir das tabelas das experiencias.

Uso: python3 experiments/graficos.py
Le   experiments/results/<cenario>/tabela.csv (media e desvio-padrao por modo,
     criadas por experiments/tabela_e2.py)
Escreve PNG em docs/graficos/. Barras de erro = desvio-padrao entre repeticoes.
Dependencia: matplotlib.
"""
import csv
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(RAIZ, "experiments", "results")
SAIDA = os.path.join(RAIZ, "docs", "graficos")

# Cores validadas para daltonismo (azul/laranja). O laranja tem pouco contraste
# com o branco, por isso cada modo tem tambem marcador/tracejado e legenda.
MODOS = {
    "qos":  {"cor": "#257de0", "rotulo": "qos (HTB por classe)", "marca": "o", "linha": "-", "hatch": None},
    "fifo": {"cor": "#f47230", "rotulo": "fifo (fila única)", "marca": "s", "linha": "--", "hatch": "///"},
}
TEXTO, TEXTO2, GRELHA = "#191919", "#666666", "#e6e6e6"

plt.rcParams.update({
    "font.family": "serif",
    "font.serif": ["DejaVu Serif", "Times New Roman", "Liberation Serif"],
    "font.size": 9, "axes.titlesize": 10, "axes.labelsize": 9,
    "axes.edgecolor": TEXTO2, "axes.labelcolor": TEXTO, "text.color": TEXTO,
    "xtick.color": TEXTO2, "ytick.color": TEXTO2,
    "axes.spines.top": False, "axes.spines.right": False,
    "axes.grid": True, "axes.grid.axis": "y", "grid.color": GRELHA, "grid.linewidth": 0.6,
    "axes.axisbelow": True, "legend.frameon": False,
    "savefig.dpi": 200, "savefig.bbox": "tight",
})


def ler(cenario):
    """{modo: {gargalo: linha}} com os valores como float (ou None)."""
    out = {}
    with open(os.path.join(RES, cenario, "tabela.csv")) as fh:
        for l in csv.DictReader(fh):
            v = {k: (float(x) if x not in ("", None) and k != "modo" else x or None) for k, x in l.items()}
            out.setdefault(l["modo"], {})[int(float(l["gargalo_Mbit/s"]))] = v
    return out


def val(linha, col):
    return linha.get(col) or 0.0, linha.get(col + "_sd") or 0.0


def barras(ax, grupos, series, col, fmt="{:.0f}"):
    """Barras agrupadas: grupos no eixo x, uma barra por modo, com desvio-padrao."""
    n = len(series)
    larg = 0.8 / n
    for i, (modo, dados) in enumerate(series):
        m = MODOS[modo]
        xs = [g + (i - (n - 1) / 2) * larg for g in range(len(grupos))]
        ys = [val(dados[k], col)[0] for k in grupos]
        sd = [val(dados[k], col)[1] for k in grupos]
        ax.bar(xs, ys, width=larg * 0.92, color=m["cor"], hatch=m["hatch"], edgecolor="white",
               linewidth=0.8, label=m["rotulo"], yerr=sd, capsize=2,
               error_kw={"elinewidth": 0.8, "ecolor": TEXTO2})
        for x, y, s in zip(xs, ys, sd):
            ax.annotate(fmt.format(y), (x, y + s), xytext=(0, 2), textcoords="offset points",
                        ha="center", va="bottom", fontsize=7, color=TEXTO)
    ax.set_xticks(range(len(grupos)))


def legenda(fig, ax):
    """Legenda unica por baixo da figura, para nunca tapar os dados."""
    h, l = ax.get_legend_handles_labels()
    fig.legend(h, l, loc="upper center", bbox_to_anchor=(0.5, -0.07), ncol=len(l))


def guardar(fig, nome):
    os.makedirs(SAIDA, exist_ok=True)
    caminho = os.path.join(SAIDA, nome)
    fig.savefig(caminho)
    plt.close(fig)
    print("gerado", os.path.relpath(caminho, RAIZ))


def e2_latencia():
    d = ler("e2")
    g = [5, 10, 20]
    fig, axs = plt.subplots(1, 3, figsize=(9, 3.1), sharey=True)
    for ax, (col, titulo) in zip(axs, [("rtt_ef_ms", "Voz (ping EF)"),
                                       ("rtt_af41_ms", "Vídeo (ping AF41)"),
                                       ("rtt_be_ms", "Bulk (ping BE)")]):
        barras(ax, g, [("fifo", d["fifo"]), ("qos", d["qos"])], col)
        ax.set_xticklabels([f"{x} Mbit/s" for x in g])
        ax.set_title(titulo)
        ax.set_xlabel("Gargalo")
    axs[0].set_ylabel("RTT médio (ms)")
    legenda(fig, axs[0])
    fig.suptitle("E2 – Latência por classe com os três fluxos em simultâneo", y=1.03, fontsize=11)
    guardar(fig, "e2_latencia_por_classe.png")


def e2_perdas():
    d = ler("e2")
    g = [5, 10, 20]
    fig, axs = plt.subplots(1, 2, figsize=(6.5, 3.1), sharey=True)
    for ax, (col, titulo) in zip(axs, [("voz_perdas_%", "Voz (EF)"), ("video_perdas_%", "Vídeo (AF41)")]):
        barras(ax, g, [("fifo", d["fifo"]), ("qos", d["qos"])], col, fmt="{:.2f}")
        ax.set_xticklabels([f"{x} Mbit/s" for x in g])
        ax.set_title(titulo)
        ax.set_xlabel("Gargalo")
    axs[0].set_ylabel("Perdas (%)")
    legenda(fig, axs[0])
    axs[1].annotate("VIDEO_PCT=50: garantia de\n2,5 Mbit/s para 4 Mbit/s\n(corrigido no B4)",
                    xy=(0.2, 34.4), xytext=(0.9, 24), fontsize=7, color=TEXTO2,
                    arrowprops={"arrowstyle": "->", "color": TEXTO2, "lw": 0.8})
    fig.suptitle("E2 – Perdas da voz e do vídeo", y=1.03, fontsize=11)
    guardar(fig, "e2_perdas.png")


def e3_carga():
    cargas = [("1M", "1"), ("3M", "3"), ("5M", "5"), ("8M", "8"), ("max", "sem\nlimite")]
    dados = {c: ler(f"e3-{c}") for c, _ in cargas}
    xs = range(len(cargas))
    fig, axs = plt.subplots(1, 3, figsize=(9, 3.1))
    for ax, (col, titulo, yl) in zip(axs, [("rtt_ef_ms", "RTT da voz (ping EF)", "RTT médio (ms)"),
                                           ("rtt_be_ms", "RTT do bulk (ping BE)", "RTT médio (ms)"),
                                           ("voz_jitter_ms", "Jitter da voz", "Jitter médio (ms)")]):
        for modo in ("fifo", "qos"):
            m = MODOS[modo]
            ys = [val(dados[c][modo][10], col)[0] for c, _ in cargas]
            sd = [val(dados[c][modo][10], col)[1] for c, _ in cargas]
            ax.errorbar(xs, ys, yerr=sd, color=m["cor"], marker=m["marca"], markersize=5,
                        linestyle=m["linha"], linewidth=2, capsize=2, elinewidth=0.8,
                        markeredgecolor="white", markeredgewidth=1, label=m["rotulo"])
            ax.annotate(f"{ys[-1]:.0f}" if ys[-1] >= 10 else f"{ys[-1]:.1f}", (xs[-1], ys[-1]),
                        xytext=(6, 0), textcoords="offset points", va="center", fontsize=7, color=TEXTO)
        ax.set_xticks(list(xs))
        ax.set_xticklabels([r for _, r in cargas])
        ax.set_xlabel("Bulk oferecido (Mbit/s)")
        ax.set_title(titulo)
        ax.set_ylabel(yl)
        ax.set_ylim(bottom=0)
        ax.set_xlim(-0.3, len(cargas) - 0.4)
    legenda(fig, axs[0])
    fig.suptitle("E3 – Latência e jitter em função da carga (gargalo de 10 Mbit/s)", y=1.03, fontsize=11)
    guardar(fig, "e3_latencia_vs_carga.png")


def e5_pesos():
    pcts = [30, 40, 50, 70, 85]
    linhas = {p: (ler("e2")["qos"][10] if p == 50 else ler(f"e5-pct{p}")["qos"][10]) for p in pcts}
    m = MODOS["qos"]
    fig, axs = plt.subplots(1, 3, figsize=(9, 3.1))
    for ax, (col, titulo, yl, fmt) in zip(axs, [
            ("video_perdas_%", "Perdas do vídeo", "Perdas (%)", "{:.1f}"),
            ("rtt_af41_ms", "RTT do vídeo (ping AF41)", "RTT médio (ms)", "{:.0f}"),
            ("bulk_Mbit/s", "Débito do bulk", "Mbit/s", "{:.1f}")]):
        ys = [val(linhas[p], col)[0] for p in pcts]
        sd = [val(linhas[p], col)[1] for p in pcts]
        ax.errorbar(pcts, ys, yerr=sd, color=m["cor"], marker=m["marca"], markersize=5, linewidth=2,
                    capsize=2, elinewidth=0.8, markeredgecolor="white", markeredgewidth=1)
        for x, y in zip(pcts, ys):
            ax.annotate(fmt.format(y), (x, y), xytext=(0, 6), textcoords="offset points",
                        ha="center", fontsize=7, color=TEXTO)
        ax.axvline(41.5, color=TEXTO2, linewidth=0.8, linestyle=":")
        ax.set_xticks(pcts)
        ax.set_xlabel("VIDEO_PCT (%)")
        ax.set_title(titulo)
        ax.set_ylabel(yl)
        ax.set_ylim(bottom=0, top=max(ys) * 1.2 + 0.5)
    axs[0].annotate("~42%: garantia =\nvídeo no fio", xy=(41.5, 15), xytext=(52, 15),
                    fontsize=7, color=TEXTO2, va="center",
                    arrowprops={"arrowstyle": "->", "color": TEXTO2, "lw": 0.8})
    fig.suptitle("E5 – Peso do vídeo no HTB (modo qos, gargalo de 10 Mbit/s)", y=1.09, fontsize=11)
    fig.text(0.5, 1.0, "VIDEO_PCT = percentagem do gargalo garantida à classe do vídeo",
             ha="center", fontsize=8, color=TEXTO2)
    guardar(fig, "e5_peso_video.png")


def e1_bulk_sozinho():
    d = ler("e1-bulk")
    cols = [("rtt_be_ms", "BE (bulk)"), ("rtt_ef_ms", "EF (voz)"), ("rtt_af41_ms", "AF41 (vídeo)")]
    fig, ax = plt.subplots(figsize=(5, 3.1))
    n, larg = 2, 0.4
    for i, modo in enumerate(("fifo", "qos")):
        m = MODOS[modo]
        xs = [g + (i - 0.5) * larg for g in range(len(cols))]
        ys = [val(d[modo][10], c)[0] for c, _ in cols]
        sd = [val(d[modo][10], c)[1] for c, _ in cols]
        ax.bar(xs, ys, width=larg * 0.92, color=m["cor"], hatch=m["hatch"], edgecolor="white",
               linewidth=0.8, label=m["rotulo"], yerr=sd, capsize=2,
               error_kw={"elinewidth": 0.8, "ecolor": TEXTO2})
        for x, y, s in zip(xs, ys, sd):
            ax.annotate(f"{y:.0f}", (x, y + s), xytext=(0, 2), textcoords="offset points",
                        ha="center", fontsize=7)
    ax.set_xticks(range(len(cols)))
    ax.set_xticklabels([r for _, r in cols])
    ax.set_xlabel("Classe do ping")
    ax.set_ylabel("RTT médio (ms)")
    legenda(fig, ax)
    ax.set_title("E1 – Bulk sozinho a encher o gargalo de 10 Mbit/s", fontsize=11)
    guardar(fig, "e1_bulk_sozinho_rtt.png")


if __name__ == "__main__":
    e2_latencia()
    e2_perdas()
    e3_carga()
    e5_pesos()
    e1_bulk_sozinho()
