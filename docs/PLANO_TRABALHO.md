# Plano de trabalho: o que falta e divisão em três

Baseado no [enunciado](QoSI_TP3.pdf), na [proposta](QoSI_TP3_f1.pdf) e no estado do repositório a 04/12/2026.
Cada pessoa fica com uma VNF por implementar e uma parte transversal (integração, experiências ou análise).
Os nomes são uma sugestão, com base no que cada um já fez. Podem trocar.

| Parte | Quem (sugestão) | VNF | Parte transversal |
| --- | --- | --- | --- |
| **A** | Orlando | Controlo de acesso (`nftables`) | Topologia, integração da cadeia e reprodutibilidade |
| **B** | Diogo | Policiamento e agendamento (`tc`) | Execução das experiências e otimização |
| **C** | Alexandre | Monitorização (Prometheus + Grafana) | Análise, gráficos e montagem dos relatórios |

## 1. Ponto de situação

| Tarefa do enunciado | Estado |
| --- | --- |
| Fase 1: topologia, arquitetura, cenários, proposta | Feito |
| Geradores de tráfego (`traffic/`) | Feito |
| VNF de classificação (DSCP) | Feito, validado com `tcpdump` |
| VNF de controlo de acesso | **Falta**: só encaminha, há um `TODO` no XML |
| VNF de policiamento e agendamento | **Falta** |
| VNF de monitorização | **Falta**: `prometheus.yml` sem targets |
| Orquestração e scripts | **Falta**: `docker-compose.yml` e `run_all.sh` vazios; `setup.sh` instala Mininet e OVS, que não usamos, e não trata do CORE nem da imagem |
| Testes de cada VNF isolada | **Falta**, exceto a classificação |
| Experiências com/sem VNFs, congestionamento, atraso e perdas | **Falta**: só existe um ensaio funcional (`qosi-teste-01`) |
| Otimização de parâmetros | **Falta** |
| Relatório de progresso (3–5 páginas, fim da S5) | **Não está no repositório**: confirmar se já foi entregue |
| Relatório final (10–15 páginas) e vídeo (5–10 min), fim da S7 | **Falta** |

> **Prazos:** confirmar as datas exatas na plataforma. Cada dia de atraso custa 10%.

## 2. A resolver primeiro, em conjunto

1. **Filas dos links do CORE (parte A).** No `qosi-teste-01` houve 1,9% de perdas na voz e 1,6% no vídeo com
   cerca de 14 Mbit/s em links de 100 Mbit/s. A causa provável é a fila `netem` de 17 pacotes.
   Enquanto houver perdas fora do gargalo, as medições não servem para comparar nada.
2. **Taxas dos fluxos.** A proposta usa 64 kbit/s, 4 Mbit/s e TCP sem limite. Os scripts usam por omissão
   100K, 6M e 8M. Sugestão: usar os valores da proposta em todas as experiências
   (`VOZ_RATE=64K VIDEO_RATE=4M BULK_RATE=0`) e mudar os valores por omissão do `cliente.sh`.
3. **Interface entre as partes.** Cada VNF tem um script próprio que pode correr várias vezes sem duplicar regras:

   | Ficheiro | Dono |
   | --- | --- |
   | `vnfs/classifier/classificacao.sh` (mover de `scripts/`) | A |
   | `vnfs/firewall/firewall.sh` | A |
   | `vnfs/policer/policer.sh <modo> <gargalo>`, com modo `fifo` ou `qos` | B |
   | `vnfs/monitor/exporter.py` | C |

   O `Dockerfile` copia os scripts para `/opt/qosi/` e o XML só os chama, para não haver regras repetidas em
   dois sítios (como acontece hoje com a classificação). **Só a parte A edita `topologia.xml` e `Dockerfile`**.
   O XML é difícil de juntar no Git, por isso B e C pedem as alterações a A.

## 3. Parte A: controlo de acesso, integração e reprodutibilidade

**A1. Corrigir as filas do CORE**
- Ver a fila em cada nó com `tc -s qdisc show` e aumentar o limite (por exemplo, para 1000 pacotes),
  num script ou nas opções do link. Confirmar que o CORE não repõe o valor antigo ao reiniciar a sessão.
- *Pronto quando:* o modo `todos` a 64K/4M/8M, sem gargalo, dá 0% de perdas UDP, ou muito perto disso.

**A2. VNF de controlo de acesso (`nftables`)**
- Cadeia `forward` com política `drop` e contadores em cada regra.
- Permitir: ligações `established,related`; e, de `10.0.1.1` para `10.0.5.2`, UDP 5001 e 5002, TCP 5001–5003 e ICMP echo.
- **Atenção:** o `iperf3 -u` abre também uma ligação TCP de controlo na mesma porta. Sem TCP 5001 e 5002, os testes UDP não arrancam.
- Testes: fluxos permitidos passam; uma porta não autorizada (ex.: 5004) e um IP de origem diferente são bloqueados.
  Guardar o resultado e os contadores (`nft list ruleset`).

**A3. Integração da cadeia**
- Passar os scripts das VNFs para a imagem e chamá-los no XML.
- Ativar a rede de controlo do CORE, ou outra forma de o host chegar aos contentores. A parte C precisa disto
  para o Prometheus, por isso convém testar cedo.
- Poder ligar e desligar as VNFs sem mudar a topologia, para o cenário "sem VNFs".

**A4. Reprodutibilidade**
- `scripts/setup.sh`: dependências reais (Docker, iperf3, tcpdump, nftables), instruções para o CORE e `docker build`.
- `scripts/run_all.sh`: verificar pré-requisitos, arrancar a monitorização e lançar as experiências da parte B.
- Atualizar o `README.md` principal, que ainda fala em Mininet e Open vSwitch.
- *Pronto quando:* um colega segue só o README numa máquina limpa e chega ao fim de um ensaio.

## 4. Parte B: policiamento, agendamento e experiências

**B1. VNF de policiamento (`tc`, na saída `eth1` da `vnf-policiamento`)**
- `fifo <gargalo>`: uma só fila com o mesmo débito, sem distinguir classes. É a **referência**.
- `qos <gargalo>`: HTB com três classes, filtradas pelo DSCP. Ponto de partida para 10 Mbit/s:

  | Classe | DSCP | `rate` | `ceil` | `prio` |
  | --- | --- | --- | --- | --- |
  | Voz | 46 (EF) | 0,3 Mbit/s | 0,3 Mbit/s | 0 |
  | Vídeo | 34 (AF41) | 5 Mbit/s | 10 Mbit/s | 1 |
  | Bulk | 0 (BE) | 4,7 Mbit/s | 10 Mbit/s | 2 |

- Policiar a voz com token bucket (`police rate ... burst ... drop`), para que um fluxo marcado como EF não monopolize o link.
- **Atenção:** a `eth1` já tem a fila criada pelo CORE. Substituí-la pode tirar o atraso de 1 ms desse link.
  O importante é que `fifo` e `qos` fiquem com o mesmo atraso, e que isso fique documentado.
- Teste isolado: enviar voz acima do limite e confirmar o corte; enviar só bulk e confirmar que usa o gargalo todo.
  Guardar `tc -s class show dev eth1`.

**B2. Automatizar as experiências (`experiments/`)**
- Um script que recebe cenário, gargalo e número da repetição, e guarda o JSON do `iperf3`, o `ping` e as estatísticas do `tc`.
- Nomes fixos, para a parte C processar: `results/<cenario>/<modo>-<gargalo>M/rep-<n>/`.
- Nos cenários com congestionamento, o bulk arranca primeiro e só depois entram a voz e o vídeo.
- **Atenção à latência por classe:** o classificador põe DSCP 0 em tudo o que não é UDP 5001/5002, incluindo o `ping`.
  Um `ping` normal mede só a fila de best effort, mesmo com `-Q 0xb8`. Para medir as outras classes, combinar com A uma
  exceção no classificador que preserve o DSCP 46 e 34 só em ICMP, e explicá-la no relatório.

**B3. Matriz mínima de experiências** (30 s cada, 5 repetições, média e desvio-padrão)

| # | Cenário | Modos | Gargalo | O que mostra |
| --- | --- | --- | --- | --- |
| E1 | Cada fluxo isolado | sem VNFs, cadeia completa | sem gargalo | Sobrecarga das VNFs |
| E2 | Os três em simultâneo | `fifo`, `qos` | 5, 10 e 20 Mbit/s | Efeito da QoS (resultado principal) |
| E3 | Bulk com carga crescente | `fifo`, `qos` | 10 Mbit/s | Gráfico de latência em função da carga |
| E4 | Os três, com `netem` (ex.: +20 ms, 1% de perdas) | `fifo`, `qos` | 10 Mbit/s | Condições semelhantes às da Internet |
| E5 | Vários pesos HTB | `qos` | 5 e 10 Mbit/s | Otimização e compensações |

"Sem VNFs" significa os mesmos nós só a encaminhar, sem regras. Comparar `qos` com a rede sem gargalo não seria justo:
a comparação é sempre entre `fifo` e `qos` **com o mesmo débito**.

**B4. Otimização**
- A 5 Mbit/s, dar 50% ao vídeo não chega para os seus 4 Mbit/s. É um bom caso para ajustar pesos e discutir o que o bulk perde.
- *Pronto quando:* há uma configuração recomendada, com números antes e depois.

## 5. Parte C: monitorização, análise e relatórios

**C1. VNF de monitorização**
- `exporter.py` na `vnf-monitorizacao`, com `prometheus-client`: bytes e pacotes por classe DSCP, lidos de contadores
  `nftables` ou `iptables` (pedir a A para incluir a dependência na imagem).
- As perdas acontecem na VNF de policiamento, portanto não se veem a partir da VNF 4. É preciso recolher também
  os `dropped` e `backlog` por classe de `tc -s -j class show dev eth1` na `vnf-policiamento`.
- Teste: comparar o débito do exportador com o do `iperf3`. O exportador conta cabeçalhos, por isso dá um pouco mais.

**C2. Prometheus e Grafana**
- `orchestration/docker-compose.yml` com os dois serviços. As VNFs continuam a ser lançadas pelo CORE.
- Preencher `monitoring/prometheus.yml` e guardar a fonte de dados e o dashboard em ficheiros, para abrir já configurado.
- Dashboard: débito, perdas e ocupação da fila por classe. Jitter e RTT vêm do `iperf3` e do `ping`, na análise.
- Se a rede de controlo do CORE não funcionar, plano B: o exportador corre no host e lê os contadores com `docker exec`.
- *Pronto quando:* se vê em tempo real o bulk a ser limitado e a voz intacta. Serve também para o vídeo.

**C3. Análise (`experiments/analise.py`)**
- Ler os JSON da parte B, gerar um CSV com média e desvio-padrão e fazer os gráficos.
- Não esperar pelos dados finais: desenvolver já com o `qosi-teste-01`, que tem o mesmo formato JSON.
- Gráficos mínimos: jitter, perdas e débito por classe (`fifo` e `qos`), latência em função da carga e efeito dos pesos HTB.

**C4. Montagem dos relatórios**
- Criar o documento, juntar as secções, uniformizar o texto, as figuras e as referências, e atualizar o Gantt.

## 6. Relatórios e vídeo

Cada um escreve sobre o que fez; C junta tudo e todos reveem.

| Secção do relatório final | Quem |
| --- | --- |
| Introdução, contexto NFV e DiffServ | C |
| Topologia, classificação, controlo de acesso, orquestração | A |
| Policiamento e agendamento, metodologia das experiências, otimização | B |
| Monitorização, resultados e gráficos | C |
| Discussão: VNFs e hardware dedicado, sobrecarga, escalabilidade | A (sobrecarga e escalabilidade), B (compensações) |
| Conclusão, referências e registo de contribuições | Todos |

- **Relatório de progresso (3–5 páginas):** excertos de código das VNFs, primeiros resultados (basta o E2 a 10 Mbit/s) e capturas de ecrã.
- **Vídeo (5–10 min):** A mostra a topologia e o bloqueio na firewall; B compara `fifo` e `qos`; C mostra o Grafana e os gráficos.
  Publicar no YouTube ou Vimeo e pôr o link no relatório.

## 7. Ordem e dependências

| Etapa | A | B | C |
| --- | --- | --- | --- |
| 1. Em paralelo | A1 filas, A2 firewall | B1 `policer.sh` | C1 exportador, C3 com o `qosi-teste-01` |
| 2. Integrar | A3 cadeia e rede de controlo | B2 scripts (precisa de A1) | C2 Grafana (precisa de A3) |
| 3. Medir | A4 scripts e README | B3 experiências, começando pelo E2 | Relatório de progresso, gráficos |
| 4. Fechar | Teste numa máquina limpa | B4 otimização | Relatório final |

Se o tempo apertar, cortar primeiro o E4 e o E5 a 5 Mbit/s e reduzir para 3 repetições.
Não cortar o E2: é a comparação com e sem QoS que o enunciado pede. Extras (classificação com ML, SDN) só no fim.

## 8. Regras no Git

- Um ramo por tarefa (`a2-firewall`, `b1-policer`, ...) e revisão rápida de um colega antes de juntar à `main`.
- Cada um faz commit do seu trabalho com a sua conta: o enunciado pede registo de contribuições.
- Não pôr mais capturas completas no repositório (a do `qosi-teste-01` tem 54 MB). Usar `tcpdump -s 96` e
  capturas curtas, ou guardar só o resultado do `verificar_dscp.sh`.
