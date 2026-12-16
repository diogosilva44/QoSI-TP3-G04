# VNF de policiamento e agendamento (`vnf-policiamento`)

Implementada com `tc` (HTB). Atua na saída `eth1` do nó `vnf-policiamento`, que é o sentido `pc` → `servidor`, e define o **gargalo** da rede. O script é [`policer.sh`](./policer.sh).

## Modos

| Comando | O que faz |
|---|---|
| `policer.sh fifo <G>` | Uma só fila limitada a `G` Mbit/s, sem distinguir classes. É a **referência** (rede sem QoS). |
| `policer.sh qos <G>` | Três classes HTB escolhidas pelo DSCP que a VNF de classificação marcou. |
| `policer.sh off` | Remove a limitação. |
| `policer.sh status` | Mostra as filas e os contadores (`tc -s`). |

`<G>` é o débito do gargalo em Mbit/s, número inteiro.

Variáveis opcionais (antes do comando):

| Variável | Por omissão | Efeito |
|---|---|---|
| `LIMITE` | `100` | Tamanho de cada fila, em pacotes. |
| `VIDEO_PCT` | `50` | Percentagem do gargalo reservada ao vídeo (modo `qos`). |
| `POLICE_VOZ_KBIT` | `0` | Se maior que 0, policia a voz a esse débito em kbit/s de IP (modo `qos`). `0` deixa o policiamento desligado. |

## Classes do modo `qos` (exemplo com G = 10 Mbit/s)

| Classe | DSCP | `rate` | `ceil` | `prio` |
|---|---|---|---|---|
| Voz | 46 (EF) | 0,3 Mbit/s | 0,3 Mbit/s | 0 (maior) |
| Vídeo | 34 (AF41) | 5 Mbit/s | 10 Mbit/s | 1 |
| Bulk | 0 (BE) | 4,7 Mbit/s | 10 Mbit/s | 2 |

`rate` é o débito garantido e `ceil` o máximo que a classe pode usar quando as outras não ocupam o link. Quando há congestionamento, a classe com menor `prio` é servida primeiro. Cada classe tem a sua fila `pfifo`, por isso, quando uma enche, só os pacotes dessa classe são descartados. O tráfego que nenhum filtro apanha vai para o bulk.

## Policiamento da voz (opcional)

Sem policiamento, a classe da voz faz *shaping*: o excesso espera na fila e só é descartado quando a fila enche. Com `POLICE_VOZ_KBIT` ligado, o filtro EF passa a ter um *token bucket* (`police rate ... burst 3k drop`) que descarta o excesso **antes** de entrar na fila.

Medido com 1 Mbit/s de voz (UDP 5001, pacotes de 160 B) a entrar numa classe limitada a 300 kbit/s:

| | Sem policer | Com policer (270 kbit/s) |
|---|---|---|
| RTT de um ping EF durante a sobrecarga | 556 ms | 19 ms |
| Descartes na classe da voz | milhares | 0 |
| Onde se descarta | no `pfifo` da classe | no filtro (contador `police`) |

Valor recomendado: `POLICE_VOZ_KBIT=270`, abaixo dos 300 kbit/s da classe. O `police` conta só os bytes de IP e o HTB conta a trama inteira (L2), por isso 300 kbit/s no policer deixaria passar mais pacotes por segundo do que o HTB escoa e a fila voltaria a encher.

## Como correr

Num terminal da VM (fora do CORE), com a sessão ativa. Os nomes dos contentores veem-se com `sudo docker ps --format '{{.Names}}'`:

```bash
sudo docker exec -i vnf-policiamento bash -s -- qos 10 < vnfs/policer/policer.sh
sudo docker exec -i vnf-policiamento bash -s -- status < vnfs/policer/policer.sh
```

Com variáveis:

```bash
sudo docker exec -i -e VIDEO_PCT=70 vnf-policiamento bash -s -- qos 5 < vnfs/policer/policer.sh
sudo docker exec -i -e POLICE_VOZ_KBIT=270 vnf-policiamento bash -s -- qos 10 < vnfs/policer/policer.sh
```

Para confirmar o que ficou aplicado:

```bash
sudo docker exec vnf-policiamento tc -s class show dev eth1
sudo docker exec vnf-policiamento tc filter show dev eth1
```

## Notas

- O script **substitui** a fila que o CORE criou na `eth1` (`netem`, com o atraso de 1 ms e o limite de 100 Mbit/s). Os modos `fifo` e `qos` usam a mesma estrutura, por isso a comparação entre eles é justa.
- A comparação válida é sempre entre `fifo` e `qos` **com o mesmo `G`**.
- A configuração `tc` vive no contentor e **perde-se** quando a sessão do CORE é reiniciada (os contentores são recriados). O XML volta a aplicar `POLICE_VOZ_KBIT=270 bash /opt/qosi/policer/policer.sh qos 10` em cada sessão. Para repor este perfil no host, usar `sudo docker exec -e POLICE_VOZ_KBIT=270 vnf-policiamento bash /opt/qosi/policer/policer.sh qos 10`.
- Os contadores de `tc -s` são cumulativos desde que a classe foi criada. Para medir uma corrida, tira uma fotografia antes e outra depois e subtrai, ou volta a correr o script para os pôr a zero.
- O `ping` normal (ICMP, DSCP 0) cai na classe do bulk. Para medir o atraso da classe da voz é preciso um ping marcado (`ping -Q 0xb8`), e o classificador tem de deixar passar o DSCP do ICMP (exceção permanente para DSCP 46/34, ligada por omissão).

## Dimensionamento do vídeo: `VIDEO_PCT` (B4)

`VIDEO_PCT` é a percentagem do gargalo garantida (`rate`) à classe do vídeo; o bulk fica com o resto (menos os 300 kbit/s da voz). Por omissão é 50, o que chega a 10 e 20 Mbit/s (5 e 10 Mbit/s garantidos para 4 Mbit/s de vídeo), mas **não a 5 Mbit/s**: 2,5 Mbit/s de garantia para 4 Mbit/s enviados dão 34% de perdas no vídeo e 378 ms de latência.

A garantia tem de cobrir o débito enviado mais cabeçalhos (cerca de 4,15 Mbit/s no fio). A 5 Mbit/s, medido com `DUR=30`:

| `VIDEO_PCT` | Vídeo | Perdas | RTT AF41 | Bulk |
|---|---|---|---|---|
| 50 | 2,63 Mbit/s | 34,4% | 378 ms | 2,10 Mbit/s |
| 70 | 3,59 Mbit/s | 10,0% | 275 ms | 1,15 Mbit/s |
| 80 | 4,00 Mbit/s | 0% | 14 ms | 0,74 Mbit/s |
| **85** | 4,00 Mbit/s | 0% | 12 ms | 0,70 Mbit/s |
| 90 | 4,00 Mbit/s | 0% | 14 ms | 0,68 Mbit/s |

Recomendado a 5 Mbit/s: `VIDEO_PCT=85` (custo: o bulk fica com cerca de 0,7 Mbit/s).

    sudo docker exec -i -e VIDEO_PCT=85 vnf-policiamento bash -s -- qos 5 < vnfs/policer/policer.sh

Dados e método em `experiments/README.md`.
