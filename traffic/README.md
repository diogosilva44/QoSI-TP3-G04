# Tráfego

Cenários de tráfego de teste gerados com `iperf3`. As portas coincidem com as regras de `scripts/classificacao.sh`, que marca cada fluxo com a classe DSCP correspondente (classificação por porta e protocolo).

Endereços: `pc` = 10.0.1.1, `servidor` = 10.0.5.2.

| Tráfego | Protocolo / porta | Comando no `servidor` | Comando no `pc` | DSCP | `tos` esperado |
|---|---|---|---|---|---|
| VoIP | UDP 5001 | `iperf3 -s -p 5001 -D` | `iperf3 -c 10.0.5.2 -p 5001 -u -b 64k -l 160 -t 30` | 46 (EF) | 0xb8 |
| Vídeo | UDP 5002 | `iperf3 -s -p 5002 -D` | `iperf3 -c 10.0.5.2 -p 5002 -u -b 4M -l 1200 -t 30` | 34 (AF41) | 0x88 |
| Bulk (best effort) | TCP 5003 | `iperf3 -s -p 5003 -D` | `iperf3 -c 10.0.5.2 -p 5003 -t 30` | 0 (BE) | 0x0 |

## Parâmetros

- **VoIP:** emula G.711, com 50 pacotes/s de 160 B de payload (50 × 160 × 8 = 64 kbit/s).
- **Vídeo:** 4 Mbit/s em pacotes de 1200 B.
- **Bulk:** TCP sem limite de débito.
- `-u` usa UDP, `-b` define o débito alvo, `-l` o tamanho de cada pacote e `-t` a duração em segundos.

## Verificação da marcação DSCP

Na `vnf-controlo-acesso`, enquanto o tráfego corre no `pc`:

```bash
tcpdump -i eth0 -n -v udp port 5001    # VoIP: tos 0xb8
tcpdump -i eth0 -n -v udp port 5002    # Vídeo: tos 0x88
tcpdump -i eth0 -n -v tcp port 5003    # Bulk: tos 0x0
```

A marcação é feita na `vnf-classificacao`, só no sentido `pc` → `servidor`.

## Cenário com congestionamento

Para a Fase 3, os três tráfegos correm em simultâneo (o bulk arranca primeiro, para encher a rede).