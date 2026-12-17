# Experiências (Parte B)

Scripts que automatizam as experiências de QoS sobre a cadeia de VNFs (CORE) e os resultados obtidos.

## Scripts

| Ficheiro | Função |
|---|---|
| `run.sh` | Uma experiência: aplica o gargalo na VNF de policiamento (`fifo` ou `qos`), lança voz, vídeo e bulk, mede pings por classe, guarda os contadores do `tc` e calcula `resumo.json` |
| `run_e2.sh` | Repete o `run.sh` para `fifo` e `qos` em vários gargalos e repetições; se uma corrida falhar, repete até 3 vezes |
| `tabela_e2.py` | Lê os `resumo.json` e calcula a média por modo e gargalo (`results/<cenario>/tabela.csv`) |
| `graficos.py` | Gera os gráficos do relatório (E1, E2, E3 e E5) a partir das tabelas, em [`docs/graficos/`](../docs/graficos/) |

## Como correr

Requer o CORE em execução (contentores das VNFs e nós `pc` e `servidor`) e `sudo`.

    experiments/run.sh <cenario> <fifo|qos> <gargalo_Mbit/s> <rep>
    DUR=30 experiments/run.sh demo qos 10 1          # uma corrida
    GARGALOS="5 10 20" REPS=3 experiments/run_e2.sh  # matriz do E2
    python3 experiments/tabela_e2.py                 # tabela do E2

Variáveis do `run.sh`: `DUR` (segundos, mínimo 20, por omissão 30), `VIDEO_PCT` (percentagem do gargalo garantida ao vídeo, por omissão 50), `VOZ_RATE` (64K), `VIDEO_RATE` (4M), `BULK_RATE` (0 = o que o TCP conseguir).

## Cronologia de cada corrida

Voz e vídeo (UDP) arrancam a 0 s; o bulk (TCP) arranca a 3 s e termina 3 s antes do fim; os pings (normal = bulk, EF = voz, AF41 = vídeo) correm entre os 5 s e `DUR - 5` s. No resumo ignoram-se os primeiros e últimos segundos, de modo a contar só o período em que os três fluxos estão ativos. O bulk arranca depois porque a ligação de controlo TCP do `iperf3` dos fluxos UDP cai na classe do bulk e ficava presa atrás dele.

Débito, perdas e jitter vêm dos logs por segundo dos **servidores**, não dos clientes (o resumo final dos clientes `iperf3` não era fiável).

## Estrutura dos resultados

`results/<cenario>/<modo>-<G>M/rep-<n>/`, com:

| Ficheiro | Conteúdo |
|---|---|
| `resumo.json` | números finais da corrida |
| `config.txt`, `policer.txt` | configuração usada |
| `tc-class.txt`, `tc-qdisc.txt`, `tc-filter.txt` | contadores do `tc` no fim |
| `ping-be.txt`, `ping-ef.txt`, `ping-af41.txt` | latência por classe |
| `servidor/porta-500x.log` | medições por segundo (5001 voz, 5002 vídeo, 5003 bulk) |
| `iperf-*/`, `cliente-*.txt`, `estado.txt` | saída dos clientes e estado da corrida |

## Resultados do E2 (média das repetições, `DUR=30`)

| Gargalo | Modo | Reps | Perdas voz | Perdas vídeo | Bulk (Mbit/s) | RTT EF (ms) | RTT AF41 (ms) |
|---|---|---|---|---|---|---|---|
| 5 | fifo | 3 | 1,23% | 0,52% | 0,74 | 184,6 | 184,2 |
| 5 | qos (`VIDEO_PCT=50`) | 3 | 0% | **34,4%** | 2,10 | 12,4 | **377,5** |
| 10 | fifo | 2 | 0,70% | 0,14% | 5,51 | 102,3 | 102,3 |
| 10 | qos | 3 | 0% | 0% | 5,41 | 14,5 | 15,4 |
| 20 | fifo | 3 | 0,13% | 0,09% | 14,21 | 62,5 | 62,5 |
| 20 | qos | 3 | 0% | 0% | 14,58 | 15,1 | 15,2 |

Com o link saturado, a QoS mantém a latência da voz e do vídeo perto de 15 ms (contra 60 a 180 ms em `fifo`), elimina as perdas e não reduz o débito do bulk. O jitter da voz só melhora de forma clara a 5 Mbit/s (0,6 ms contra 2,7 ms). A 5 Mbit/s com `VIDEO_PCT=50` o vídeo só tem 2,5 Mbit/s garantidos para 4 Mbit/s enviados, daí as perdas: ver a otimização abaixo.

## Otimização (B4): `VIDEO_PCT` a 5 Mbit/s (`results/b4/`)

Em `results/b4/qos-5M/rep-<n>`, `n` é o valor de `VIDEO_PCT` (e `+1`, `+2` nas repetições extra).

| `VIDEO_PCT` | Corridas válidas | Vídeo (Mbit/s) | Perdas vídeo | RTT AF41 (ms) | Bulk (Mbit/s) |
|---|---|---|---|---|---|
| 50 (antes) | 3 | 2,63 | 34,4% | 377,5 | 2,10 |
| 70 | 1 | 3,59 | 10,0% | 275,1 | 1,15 |
| 80 | 2 | 4,00 | 0% | 13,4 a 14,5 | 0,74 |
| **85** | 3 | 4,00 | 0% | 12,1 a 12,6 | 0,68 a 0,73 |
| 90 | 1 | 4,00 | 0% | 13,8 | 0,68 |

A garantia da classe de vídeo tem de cobrir o que ele envia (4 Mbit/s mais cabeçalhos, cerca de 4,15 Mbit/s no fio). Abaixo de 80% o vídeo perde pacotes; acima disso só se retira débito ao bulk sem ganho. Fica `VIDEO_PCT=85`, que dá margem e foi o único valor sem corridas falhadas.

## Limitações

- Cerca de metade das corridas falhava por o `iperf3` terminar os clientes UDP cedo (`control socket has closed unexpectedly`); a causa não foi identificada. O `run.sh` deteta a falha pelos logs dos servidores e o `run_e2.sh` repete a corrida.
- `fifo` a 10 Mbit/s tem só 2 repetições (a terceira falhou 6 vezes seguidas).
- Cada ponto tem 1 a 3 repetições, por isso os valores são indicativos (sem intervalos de confiança).
- Foram feitas as experiências E1, E2, E3, E5 e B4; a restante da matriz (E4) ficou por fazer; o E5 a 5 Mbit/s corresponde ao B4.

## Resultados do E3: bulk com carga crescente (`results/e3-<carga>/`, 10 Mbit/s)

`run_e3.sh` corre `fifo` e `qos` com a voz (64 kbit/s) e o vídeo (4 Mbit/s) constantes e o bulk a 1M, 3M, 5M, 8M e sem limite (`BULK_RATE`). Média das repetições (2 por ponto, 1 nos 8M); tabelas completas, com desvio-padrão, em `results/e3-*/tabela.csv`.

| Bulk oferecido | Modo | Reps | Bulk (Mbit/s) | RTT voz EF (ms) | RTT bulk (ms) | Jitter voz (ms) |
|---|---|---|---|---|---|---|
| 1M | fifo | 2 | 1,03 | 18,0 | 18,3 | 3,16 |
| 1M | qos | 2 | 1,01 | 12,1 | 19,5 | 0,60 |
| 3M | fifo | 2 | 3,00 | 27,8 | 27,3 | 4,45 |
| 3M | qos | 2 | 3,00 | 12,3 | 30,0 | 0,74 |
| 5M | fifo | 2 | 5,01 | 35,2 | 35,5 | 6,64 |
| 5M | qos | 2 | 5,00 | 13,3 | 42,4 | 0,92 |
| 8M | fifo | 1 | 5,51 | 101,1 | 101,0 | 1,50 |
| 8M | qos | 1 | 5,51 | 13,3 | 188,0 | 0,86 |
| sem limite | fifo | 2 | 5,52 | 99,2 | 98,8 | 1,46 |
| sem limite | qos | 2 | 5,38 | 15,5 | 186,1 | 1,47 |

Leitura:

- Em `fifo` a latência sobe para todas as classes com a carga (18, 28, 35 e cerca de 100 ms); em `qos` a voz e o vídeo ficam entre 12 e 16 ms e só o bulk paga a fila (cerca de 187 ms contra 100 ms em `fifo`).
- O ponto de saturação está perto de 5,5 Mbit/s de bulk (10 Mbit/s menos o vídeo e a voz): a partir daí o bulk não passa de 5,5 Mbit/s, por isso 8M e sem limite dão o mesmo.
- Com o link livre (1M) a QoS quase não se nota; o ganho aparece com a carga.
- O jitter da voz em `fifo` sobe até aos 5M e desce em saturação (hipótese, não confirmada: abaixo da saturação a fila oscila, acima fica cheia e constante); em `qos` fica abaixo de 1 ms, e a 1,5 ms nos 8M e sem limite.
- Cuidado com o 1M em `fifo`: as perdas de voz e de vídeo têm desvio-padrão maior do que a média (uma das duas repetições é atípica), por isso não se deve interpretar esse ponto.
- Falhas do `iperf3`: 13 em 31 tentativas, quase todas nos 8M (9 em 11). Por isso `fifo` a 8M só tem a rep 2 e `qos` a 8M só tem a rep 1.


## Diagnóstico das filas e integração

As pastas [integracao-01](results/integracao-01/) e [integracao-02](results/integracao-02/)
registam duas corridas de 15 s com voz a 64 kbit/s, vídeo a 4 Mbit/s e bulk TCP a
8 Mbit/s. Para isolar as filas do CORE, a saída do policiador usou temporariamente
netem a 100 Mbit/s com 1 ms, tal como os outros saltos. No fim foi reposto o perfil
QoS de 10 Mbit/s com policiamento da voz a 270 kbit/s.

| Limite netem | Novos descartes no PC | Novos descartes no classificador | Perdas voz | Perdas vídeo |
|---|---:|---:|---:|---:|
| 17 pacotes | 3 | 25 | 0/750 | 2/6250 |
| 100 pacotes | 0 | 0 | 0/750 | 0/6250 |

Os descartes são diferenças entre fim.txt e inicio.txt. Os contadores de
netem são cumulativos e incluem TCP. Uma corrida por configuração apoia
a escolha de 100 pacotes no XML, mas não permite atribuir todas as perdas
históricas às filas. Os resultados E2 anteriores usam a configuração anterior.

Na primeira pasta, comparar antes.txt e apos-bloqueio.txt com porta5004.txt.
A tentativa TCP expirou com código 124, o servidor estava à escuta e a regra
de bloqueio contou mais quatro pacotes. A sonda foi aplicada manualmente na
sessão existente. Os ficheiros 9090-query.json, 3000-health.json e 3000-search.json
na segunda pasta registam a leitura dos dois alvos e o dashboard do Grafana.

## Resultados do E5: pesos do HTB a 10 Mbit/s (`results/e5-pct<P>/`, `qos`)

`run_e5.sh` varia `VIDEO_PCT` (percentagem do gargalo garantida ao vídeo) com os três fluxos em simultâneo; o 50% (omissão) é o `qos` a 10 Mbit/s do E2. Média de 2 repetições (3 no 50%).

| `VIDEO_PCT` | Garantia do vídeo | Vídeo (Mbit/s) | Perdas vídeo | RTT AF41 (ms) | Bulk (Mbit/s) | RTT bulk (ms) |
|---|---|---|---|---|---|---|
| 30 | 3,0 Mbit/s | 3,10 | 22,4% | 319,2 | 6,39 | 163,4 |
| 40 | 4,0 Mbit/s | 4,00 | 0% | 17,7 | 5,50 | 180,8 |
| 50 (E2) | 5,0 Mbit/s | 4,00 | 0% | 15,4 | 5,41 | 176,3 |
| 70 | 7,0 Mbit/s | 4,00 | 0% | 12,6 | 5,51 | 185,2 |
| 85 | 8,5 Mbit/s | 4,00 | 0% | 12,9 | 5,50 | 192,2 |

A voz tem 0% de perdas e o ping EF fica entre 12,3 e 14,5 ms em todos os casos.

Leitura:

- Só o 30% falha: a garantia (3 Mbit/s) é inferior ao que o vídeo envia (4 Mbit/s) e ele só recebe cerca de 3,1 Mbit/s.
- A partir dos 40% o vídeo chega inteiro e o bulk fica sempre em cerca de 5,5 Mbit/s, porque o HTB empresta ao bulk a parte da garantia que o vídeo não usa. Subir o peso só melhora um pouco a latência do vídeo (17,7 para 12,6 ms).
- A regra que une o E5 e o B4 é que a garantia do vídeo deve cobrir o que ele ocupa no fio (cerca de 4,15 Mbit/s, estimativa), isto é, `VIDEO_PCT` de pelo menos 415 / gargalo em Mbit/s: cerca de 42% a 10 Mbit/s (o valor por omissão de 50% chega) e cerca de 83% a 5 Mbit/s (daí os 85%).
- Falhas do `iperf3` neste ensaio: 7 em 15 tentativas (as corridas falhadas foram repetidas até passarem).

## E1: custo da cadeia (cada fluxo sozinho)

`experiments/run_e1.sh` corre a voz, o vídeo e o bulk **sozinhos** (opção `SO=` do `run.sh`), a 10 Mbit/s, 30 s, 3 repetições, em `fifo` e `qos`. A referência é o `fifo` (mesma cadeia, sem classes), porque não é possível tirar as VNFs do caminho. Tabelas: `python3 experiments/tabela_e2.py e1-voz` (e `e1-video`, `e1-bulk`).

| Fluxo sozinho | fifo | qos |
| --- | --- | --- |
| Voz | 0% perdas, jitter 0,37 ms, RTT 11,7 ms | 0% perdas, jitter 0,34 ms, RTT 11,5 ms |
| Vídeo | 4,0 Mbit/s, 0% perdas, jitter 0,25 ms | 4,0 Mbit/s, 0% perdas, jitter 0,26 ms |
| Bulk | 9,55 Mbit/s; pings 113,8 / 113,6 / 113,9 ms | 9,55 Mbit/s; pings 113,0 / 11,7 / 11,7 ms |

Sem congestionamento o `qos` não acrescenta custo mensurável. Com o bulk sozinho a encher a fila, o `qos` mantém os pings EF e AF41 a cerca de 11,7 ms. A voz falhou no `iperf3` mesmo sozinha (uma repetição de `qos` falhou 3 vezes seguidas), por isso o arranque do bulk não explica as falhas intermitentes.
