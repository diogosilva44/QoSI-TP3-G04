# VNF de monitorização (`vnf-monitorizacao`)

Recolhe métricas por classe de serviço e mostra-as em tempo real no Grafana. Tem três partes:

| Parte | Onde corre | O que faz |
|---|---|---|
| [`monitor.sh`](./monitor.sh) | Contentor `vnf-monitorizacao` | Sonda passiva em `nftables`: conta pacotes e bytes por DSCP (voz, vídeo, bulk e outro) no sentido `pc` → `servidor`. Não descarta nem altera pacotes. |
| [`exporter.py`](./exporter.py) | Host (VM), fora do CORE | Em cada pedido do Prometheus, lê por `docker exec` os contadores da sonda e as estatísticas `tc` da `eth1` da `vnf-policiamento`. Publica tudo em `http://localhost:9101/metrics`. Só usa a biblioteca padrão do Python. |
| [`docker-compose.yml`](../../orchestration/docker-compose.yml) | Host | Prometheus (lê o exportador a cada 1 s) e Grafana com o dashboard já configurado. |

```
vnf-policiamento ──► vnf-monitorizacao ──► servidor
   tc (eth1)            sonda nftables
       │                      │
       └──── docker exec ─────┴──► exporter.py :9101 ──► Prometheus :9090 ──► Grafana :3000
```

O exportador corre no host porque a sessão do CORE não tem rede para o host. Assim não é preciso mudar a topologia, e é a mesma forma que usamos para aplicar o policer (`docker exec`).

O policer também tem de ser lido, porque é no gargalo que os pacotes são descartados e ficam em fila. A sonda, depois do gargalo, só vê o que sobreviveu.

## Como correr

Com a sessão do CORE iniciada, num terminal da VM, na raiz do repositório.

**No CORE 7** (a VM `xubuncore`), a sessão arranca sem rotas: o CORE 7 ignora os scripts dos nós guardados no `topologia.xml`. Antes de tudo, aplicá-los com:

```bash
sudo python3 scripts/aplicar_config_core7.py
```

Cada nó deve aparecer com `ok`, e `ping -c 4 10.0.5.2` no `pc` deve passar.

1. Confirmar os nomes dos contentores. Devem ser `vnf-policiamento` e `vnf-monitorizacao`:
   ```bash
   sudo docker ps --format '{{.Names}}'
   ```
   Se forem outros, usar `MONITOR=... POLICER=...` no passo 3.
2. O XML aplica a sonda automaticamente. Para reiniciar os contadores manualmente, executar
   ```bash
   sudo docker exec -i vnf-monitorizacao bash -s -- apply < vnfs/monitor/monitor.sh
   ```
3. Arrancar o exportador e deixar este terminal aberto:
   ```bash
   sudo python3 vnfs/monitor/exporter.py
   ```
   Corre com `sudo` porque usa o `docker`. Em alternativa, `DOCKER="sudo docker" python3 vnfs/monitor/exporter.py`.
4. Noutro terminal, arrancar o Prometheus e o Grafana:
   ```bash
   sudo docker compose -f orchestration/docker-compose.yml up -d
   ```
5. Abrir o Grafana em <http://localhost:3000>. O dashboard **QoSI TP3 – Cadeia de VNFs** abre logo, sem login.
   Para editar, entrar com `admin`/`admin`.

Para parar: Ctrl+C no exportador e `sudo docker compose -f orchestration/docker-compose.yml down`.

### Verificação rápida

```bash
curl -s localhost:9101/metrics | grep -v '^#'
sudo docker exec -i vnf-monitorizacao bash -s -- status < vnfs/monitor/monitor.sh
```

As linhas `qosi_alvo_up` devem estar a `1`. Com tráfego a passar, os contadores `qosi_monitor_*` devem subir, e o Prometheus deve mostrar o alvo `UP` em <http://localhost:9090/targets>.

## Métricas

| Métrica | Origem | Significado |
|---|---|---|
| `qosi_monitor_pacotes_total{classe}` / `qosi_monitor_bytes_total{classe}` | sonda | O que chegou ao fim da cadeia, por classe (`voz`, `video`, `bulk`, `outro`). Bytes de IP. |
| `qosi_policer_bytes_total{classe}` / `qosi_policer_pacotes_total{classe}` | `tc` | O que o gargalo enviou. O HTB conta a trama Ethernet, por isso dá um pouco mais do que a sonda. |
| `qosi_policer_descartes_total{classe}` | `tc` | Pacotes descartados porque a fila da classe encheu. |
| `qosi_policer_fila_pacotes{classe}` / `qosi_policer_fila_bytes{classe}` | `tc` | Ocupação atual da fila. Uma fila cheia significa mais atraso. |
| `qosi_policer_overlimits_total{classe}` | `tc` | Vezes que a classe teve de esperar por débito. |
| `qosi_policer_rate_bits{classe}` / `qosi_policer_ceil_bits{classe}` | `tc` | Débito garantido e máximo de cada classe. |
| `qosi_policer_modo{modo}` | `tc` | `off`, `fifo` ou `qos`, conforme o que o `policer.sh` aplicou. |
| `qosi_alvo_up{alvo}` | exportador | `1` se a leitura dessa VNF correu bem. |

As classes do policer seguem o `policer.sh`. No modo `qos`, `1:10`, `1:20` e `1:30` são `voz`, `video` e `bulk`, e `1:1` é o `total`. No modo `fifo` só existe a classe `total`.

## Dashboard

[`monitoring/grafana/dashboards/qosi.json`](../../monitoring/grafana/dashboards/qosi.json), atualizado a cada 2 s:

- modo do policer, estado das leituras, gargalo e perdas nos últimos 30 s;
- débito à saída da cadeia (sonda) e débito enviado pelo gargalo, por classe;
- descartes por segundo e percentagem de perdas no gargalo, por classe;
- ocupação das filas, em pacotes e em bytes.

## Limitações

- Só mede o sentido `pc` → `servidor`, que é onde estão a marcação e o gargalo.
- O jitter e o RTT não vêm daqui: vêm do `iperf3` e do `ping`, e são tratados na análise das experiências.
- A sonda e a configuração `tc` perdem-se quando a sessão do CORE é reiniciada. O XML repõe automaticamente a sonda e o perfil QoS de 10 Mbit/s.
- Os pings marcados (`ping -Q 0xb8` e `-Q 0x88`) mantêm o DSCP por causa da exceção ICMP do classificador, por isso a sonda conta-os como `voz` e `video`. Num ensaio com esses pings, os contadores dessas classes dão um pouco mais do que o `iperf3`.
- O exportador lê o texto de `tc -s class show`, porque em várias versões do `iproute2` o `-j` não tem efeito nesse comando.

## Testes feitos

### No CORE (VM `xubuncore`, CORE 7)

**A sonda conta exatamente o tráfego que passa.** Num ensaio só de voz (30 s, 100 kbit/s, pacotes de 160 B, resultados em [`experiments/results/monitor/comparar-voz-3`](../../experiments/results/monitor/comparar-voz-3)):

| | Pacotes | Bytes |
|---|---|---|
| `iperf3` (recebidos no servidor) | 2344 | 375 040 de dados |
| Sonda (`counter voz`) | 2345 | 440 704 de IP |

![Sonda e iperf3 no mesmo ensaio](../../docs/printsf2/18_sonda_vs_iperf3_voz.png)

O pacote a mais é o datagrama de arranque que o `iperf3` envia antes do teste (4 B de dados). Os bytes batem certo: 2344 × (160 + 28) + (4 + 28) = 440 704. A diferença de +17,5% em relação ao `iperf3` é o peso dos cabeçalhos IP e UDP em pacotes de 160 B.

**O dashboard mostra o efeito da QoS.** Os três fluxos durante 60 s, com gargalo de 10 Mbit/s, primeiro em `qos` e depois em `fifo` ([`experiments/results/monitor/`](../../experiments/results/monitor/)):

![Débito por classe, qos e fifo](../../docs/printsf2/16_grafana_qos_fifo_debito.png)
![Descartes e filas, qos e fifo](../../docs/printsf2/17_grafana_qos_fifo_descartes_filas.png)

- Em `qos`, só a fila do bulk enche e só o bulk perde pacotes; as filas da voz e do vídeo ficam perto de zero.
- Em `fifo`, a fila única fica cheia (90 a 99 pacotes) e todos os fluxos esperam nela. O `tc` só tem a classe `total`, e é a sonda que mostra o débito de cada classe.

| `iperf3` | `qos` | `fifo` |
|---|---|---|
| Voz: jitter / perdas | 1,37 ms / 0% | 4,82 ms / 0,27% |
| Vídeo: jitter / perdas | 1,17 ms / 0% | 2,23 ms / 0,31% |
| Bulk | 5,38 Mbit/s | 4,99 Mbit/s |

É um único ensaio de cada modo, por isso serve para validar a monitorização e não como resultado final. As experiências com repetições estão em [`experiments/`](../../experiments/).

### Sem o CORE

Num *namespace* de rede local com o `policer.sh qos 10` e a sonda, com 3 s de voz a 0,2 Mbit/s, vídeo a 6 Mbit/s e bulk a 12 Mbit/s:

- a voz não teve descartes, o vídeo perdeu 237 pacotes e o bulk 2230;
- os contadores do exportador eram iguais aos do `nft`;
- a passagem para `fifo` foi detetada, e sem a sonda o exportador marcou `qosi_alvo_up{alvo="monitor"} 0` sem falhar.

A leitura do `tc` também foi validada com a saída real do CORE em [`docs/printsf2/15_tc_bulk_sozinho.txt`](../../docs/printsf2/15_tc_bulk_sozinho.txt).

A leitura dos dois alvos pelo Prometheus e o carregamento do dashboard Grafana foram verificados na [sessão CORE](../../experiments/results/integracao-02/).
