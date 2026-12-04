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

## Plano de trabalho
O que falta fazer e a divisão pelos três: [docs/PLANO_TRABALHO.md](docs/PLANO_TRABALHO.md).

## Estrutura do repositório
```
docs/            Proposta, relatório de progresso, relatório final, diagramas
topology/        Scripts da topologia (Mininet/CORE)
vnfs/            Código e Dockerfile de cada VNF
  classifier/    Classificação e marcação DSCP
  firewall/      Controlo de acesso (iptables/nftables)
  policer/       Policiamento / agendamento (tc, token bucket)
  monitor/       Recolha de métricas (sFlow/Prometheus)
orchestration/   Encadeamento das VNFs (docker-compose, scripts)
traffic/         Geradores de tráfego (iperf3, Scapy)
monitoring/      Configuração Prometheus e dashboards Grafana
experiments/     Scripts das experiências e resultados (CSV, gráficos)
scripts/         Setup do ambiente e execução automática
```

## Requisitos
- Linux (VM Ubuntu recomendada)
- Mininet ou CORE, Open vSwitch
- Docker e docker-compose
- iperf3, Scapy, tc (iproute2)
- Prometheus + Grafana
