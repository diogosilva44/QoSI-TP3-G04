# Relatório final

O código está em [`relatorio.tex`](relatorio.tex): um só ficheiro, com a bibliografia incluída, sem BibTeX.

## Compilar no Overleaf

1. **New Project → Blank Project**, apagar o `main.tex` e carregar o `relatorio.tex`.
2. Criar uma pasta `figuras/` e carregar estas 9 imagens do repositório:
   - `docs/printsf1/01_topologia_core_4vnfs.png`
   - `docs/printsf2/16_grafana_qos_fifo_debito.png`
   - `docs/printsf2/17_grafana_qos_fifo_descartes_filas.png`
   - `docs/printsf2/18_sonda_vs_iperf3_voz.png`
   - `docs/graficos/e1_bulk_sozinho_rtt.png`
   - `docs/graficos/e2_latencia_por_classe.png`
   - `docs/graficos/e2_perdas.png`
   - `docs/graficos/e3_latencia_vs_carga.png`
   - `docs/graficos/e5_peso_video.png`
3. Em **Menu → Main document**, escolher `relatorio.tex`, e compilar com pdfLaTeX.

Para partilhar com o grupo, usar o botão **Share** do Overleaf.

## Compilar localmente

Na pasta `docs/relatorio/`, as figuras são encontradas diretamente nas pastas do repositório:

```bash
pdflatex relatorio.tex && pdflatex relatorio.tex
```

A segunda passagem resolve as referências a figuras, tabelas e secções.

## Rever

Cada secção tem um comentário `% REVER: <nome>` com quem a deve confirmar. Os números vêm de `experiments/results/*/tabela.csv`, dos READMEs das VNFs e de `experiments/README.md`. Falta acrescentar o link do vídeo, se for feito (comentário no fim das contribuições).
