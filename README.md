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
| Controlo de acesso | nftables | Em curso |
| Policiamento e agendamento | tc (HTB e token bucket) | Em curso |
| Monitorização: sonda por classe DSCP e estado das filas do policer ([detalhes](vnfs/monitor/README.md)) | nftables + Prometheus + Grafana | Feita e validada no CORE |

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

## Arranque rápido
1. Construir a imagem das VNFs, na máquina onde corre o daemon do CORE:
   ```bash
   sudo docker build -t qosi-vnf:tp3 topology/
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
- Relatório final: a adicionar
- Vídeo de demonstração: a adicionar

Plano de trabalho interno do grupo: [`docs/PLANO_TRABALHO.md`](docs/PLANO_TRABALHO.md).
