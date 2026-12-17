# Gráficos do relatório

Gerados por [`experiments/graficos.py`](../../experiments/graficos.py) a partir das tabelas `experiments/results/<cenário>/tabela.csv`, que contêm a média e o desvio-padrão por modo. As barras de erro são o desvio-padrão entre repetições. Para os gerar de novo:

```bash
python3 experiments/graficos.py
```

Em todas as figuras, azul (linha contínua, círculos) é `qos` e laranja (tracejado ou riscado, quadrados) é `fifo`. O `fifo` é a referência: a mesma cadeia e o mesmo gargalo, mas com uma só fila.

| Figura | Experiência | O que mostra |
|---|---|---|
| [`e2_latencia_por_classe.png`](e2_latencia_por_classe.png) | E2: os três fluxos em simultâneo a 5, 10 e 20 Mbit/s | Em `fifo`, todas as classes têm a mesma latência, que cresce quando o gargalo aperta (62 → 185 ms). Em `qos`, a voz fica em 12–15 ms em todos os gargalos e o vídeo também, exceto a 5 Mbit/s. O bulk paga a fila. |
| [`e2_perdas.png`](e2_perdas.png) | E2 | Em `qos`, a voz nunca perde pacotes. A 5 Mbit/s o vídeo perde 34%, porque com `VIDEO_PCT=50` só tem 2,5 Mbit/s garantidos para os 4 Mbit/s que envia. O B4 e o E5 corrigem isto. |
| [`e3_latencia_vs_carga.png`](e3_latencia_vs_carga.png) | E3: bulk de 1 Mbit/s até sem limite, gargalo de 10 Mbit/s | É o gráfico de latência em função da carga. Em `fifo`, o RTT da voz sobe com a carga (18 → 99 ms); em `qos` fica entre 12 e 16 ms. O jitter da voz em `fifo` chega a 6,6 ms antes da saturação. |
| [`e5_peso_video.png`](e5_peso_video.png) | E5: `VIDEO_PCT` de 30 a 85%, `qos` a 10 Mbit/s | Abaixo de cerca de 42% (garantia menor do que o vídeo ocupa no fio) o vídeo perde 22% e tem 319 ms. A partir daí as perdas são 0% e o bulk mantém ~5,5 Mbit/s, porque o HTB lhe empresta o que o vídeo não usa. |
| [`e1_bulk_sozinho_rtt.png`](e1_bulk_sozinho_rtt.png) | E1: o bulk sozinho a encher o gargalo de 10 Mbit/s | Mesmo só com o bulk, em `fifo` qualquer ping espera ~114 ms na fila; em `qos`, os pings EF e AF41 passam à frente (12 ms). Sem congestionamento, os outros testes do E1 mostram que o `qos` não acrescenta custo. |

**Cuidados ao interpretar:**
- Cada ponto tem 2 a 3 repetições (1 nos 8 Mbit/s do E3), por isso os valores são indicativos. Ver as limitações em [`experiments/README.md`](../../experiments/README.md).
- O E2 a 5 Mbit/s em `qos` usa `VIDEO_PCT=50`, a configuração inicial, e não a configuração otimizada.
- No E3, o ponto de 1 Mbit/s em `fifo` tem um desvio-padrão grande nas perdas: uma das repetições é atípica.
