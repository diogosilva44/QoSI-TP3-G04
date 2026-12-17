# TP3 – Monitorização e Controlo de QoS via VNFs

**UC:** Qualidade de Serviço na Internet · 2026/2027 · Universidade do Minho

## Grupo 04
| Nome | Nº |
|---|---|
| Alexandre Monsanto | PG65397 |
| Diogo Silva | PG63941 |
| Orlando Costa | PG65434 |

## Descrição
Implementação de uma cadeia de VNFs (Classificador → Firewall → Policiador/Agendador → Monitor) numa topologia emulada, e avaliação do impacto em latência, jitter, throughput e perda de pacotes para tráfego VoIP, vídeo e best-effort.

A rede é emulada no [CORE](https://github.com/coreemu/core). Cada VNF é um contentor Docker com duas interfaces, e as ligações têm 100 Mbit/s e 1 ms de atraso:

```
pc ── Classificação ── Controlo de acesso ── Policiamento ── Monitorização ── servidor
10.0.1.1  (iptables)       (nftables)          (tc)         (Prometheus)    10.0.5.2
```

## Estado
| VNF | Ferramenta | Estado |
|---|---|---|
| Classificação: DSCP 46 (EF) para voz, 34 (AF41) para vídeo, 0 (BE) para o resto | iptables (`mangle`) | Feita e validada com `tcpdump` |
| Controlo de acesso | nftables | Implementado e testado no CORE. [Bloqueio da porta 5004](experiments/results/integracao-01/apos-bloqueio.txt) |
| Policiamento e agendamento | tc (HTB e token bucket) | Implementado e testado em [FIFO e QoS](experiments/README.md). Perfil inicial de 10 Mbit/s com voz policiada a 270 kbit/s |
| Monitorização: sonda por classe DSCP e estado das filas do policer ([detalhes](vnfs/monitor/README.md)) | nftables + Prometheus + Grafana | Validada no CORE. Sonda configurada pelo XML e exportador no host |

| Tráfego | Protocolo / porta | Classe |
|---|---|---|
| VoIP | UDP 5001 | EF |
| Vídeo | UDP 5002 | AF41 |
| Dados em massa | TCP 5003 | BE |

## Requisitos
- Linux (VM Ubuntu recomendada)
- CORE, com suporte para nós Docker
- Docker
- iperf3, tcpdump e tc (iproute2)
- Prometheus + Grafana (para a monitorização)

## Instalação e execução integrada

Na raiz do repositório, em Ubuntu 24.04 com [CORE instalado](https://coreemu.github.io/core/install.html),
executar `bash scripts/setup.sh`. O script instala as ferramentas, constrói a imagem
e descarrega o Prometheus e o Grafana. Se o Docker já estiver instalado, confirmar
que o serviço está ativo e que `docker compose version` funciona.

Iniciar `sudo core-daemon` se o serviço ainda não estiver ativo. Abrir a interface
do CORE noutro terminal (`core-gui` no CORE 8 ou 9; no CORE 7, `sudo core-pygui`,
porque o `core-gui` do CORE 7 é a interface antiga e não lê este XML), carregar
`topology/topologia.xml` e iniciar uma sessão nova.
No `pc`, testar `ping -c 4 10.0.5.2`. Se a sessão arrancar sem rotas, seguir
as [instruções para o CORE 7](topology/README.md#core-7-e-sessões-sem-rotas)
antes de lançar experiências.

Para acompanhar a sessão, executar no host `bash scripts/run_all.sh`.
Para iniciar também uma experiência de 30 segundos, usar em alternativa

```bash
bash scripts/run_all.sh demo qos 10 1
```

Usar um número de repetição novo em cada corrida. O ensaio gere os seus próprios
servidores iperf3 e substitui o perfil inicial do policiador. Consultar o
[guia de experiências](experiments/README.md) para os parâmetros.
O [Grafana](http://127.0.0.1:3000) pode demorar alguns segundos a abrir.
Ctrl+C termina o exportador. Para parar os serviços de apoio, executar
`sudo docker compose -f orchestration/docker-compose.yml down`.
Os dados dos volumes ficam guardados.

## Alternativa manual para testar o tráfego
1. Construir a imagem das VNFs, na máquina onde corre o daemon do CORE:
   ```bash
   sudo docker build -f topology/Dockerfile -t qosi-vnf:tp3 .
   ```
2. Abrir [`topology/topologia.xml`](topology/topologia.xml) no CORE (**File → Open**) e iniciar a sessão.
3. No terminal do `servidor`:
   ```bash
   ./traffic/servidor.sh /tmp/qosi-servidor
   ```
4. No terminal do `pc`, lançar os três fluxos durante 30 s:
   ```bash
   ./traffic/cliente.sh todos 10.0.5.2 30
   ```
5. Para verificar a marcação, capturar na `eth1` da `vnf-classificacao` e correr:
   ```bash
   ./traffic/verificar_dscp.sh captura.pcap todos
   ```

Detalhes da topologia em [`topology/README.md`](topology/README.md); detalhes do tráfego e da captura em [`traffic/README.md`](traffic/README.md).

## Estrutura do repositório
```
docs/            Proposta, relatórios, diagrama de Gantt e capturas de ecrã
topology/        Topologia CORE (XML) e imagem Docker das VNFs
vnfs/            Configuração de cada VNF
  classifier/    Classificação e marcação DSCP (iptables)
  firewall/      Controlo de acesso (nftables)
  policer/       Policiamento e agendamento (tc)
  monitor/       Recolha de métricas (Prometheus)
orchestration/   Arranque dos serviços de apoio (docker-compose)
traffic/         Geração de tráfego (iperf3) e verificação de DSCP
monitoring/      Configuração do Prometheus e dashboards do Grafana
experiments/     Resultados dos ensaios e scripts de análise
scripts/         Instalação do ambiente e execução automática
```

## Documentos
- Enunciado: [`docs/QoSI_TP3.pdf`](docs/QoSI_TP3.pdf)
- Proposta (Fase 1): [`docs/QoSI_TP3_f1.pdf`](docs/QoSI_TP3_f1.pdf)
- **Relatório final: [`docs/relatorio/relatorio.pdf`](docs/relatorio/relatorio.pdf)** (código LaTeX em [`docs/relatorio/`](docs/relatorio/))
- Gráficos dos resultados: [`docs/graficos/`](docs/graficos/)

Plano de trabalho inicial do grupo (divisão de tarefas): [`docs/PLANO_TRABALHO.md`](docs/PLANO_TRABALHO.md).
