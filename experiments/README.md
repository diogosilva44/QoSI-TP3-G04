# Experiências (Parte B)

Scripts que automatizam as experiências de QoS sobre a cadeia de VNFs (CORE) e os resultados obtidos.

## Scripts

| Ficheiro | Função |
|---|---|
| `run.sh` | Uma experiência: aplica o gargalo na VNF de policiamento (`fifo` ou `qos`), lança voz, vídeo e bulk, mede pings por classe, guarda os contadores do `tc` e calcula `resumo.json` |
| `run_e2.sh` | Repete o `run.sh` para `fifo` e `qos` em vários gargalos e repetições; se uma corrida falhar, repete até 3 vezes |
| `tabela_e2.py` | Lê os `resumo.json` e calcula a média por modo e gargalo (`results/<cenario>/tabela.csv`) |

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
- Foram feitas as experiências E2 e B4; as restantes da matriz (E1, E3, E4, E5) ficaram por fazer.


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
