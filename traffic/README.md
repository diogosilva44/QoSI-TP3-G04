# Tráfego e validação da classificação

Executar numa sessão CORE já iniciada. Os comandos seguintes usam caminhos
absolutos: substituir `/CAMINHO/QoSI-TP3-G04` pelo caminho do repositório no host.
PC e servidor são nós nativos CORE e precisam de `bash` e `iperf3` no host.
O verificador precisa de `tcpdump`.

## Fluxos

| Fluxo | Protocolo/porta | Carga predefinida | DSCP esperado |
| --- | --- | --- | --- |
| Voz simulada | UDP/5001 | 100 kbit/s, payload de 160 bytes | 46 (EF) |
| Vídeo simulado | UDP/5002 | 6 Mbit/s, payload de 1200 bytes | 34 (AF41) |
| Bulk | TCP/5003 | 8 Mbit/s (taxa de envio solicitada) | 0 |

Voz e vídeo são aproximações sintéticas, sem codecs ou RTP. Os valores de `-b`
referem-se ao tráfego da aplicação, sem contabilizar todos os cabeçalhos.
O TCP continua sujeito ao controlo de congestionamento e pode ficar abaixo da taxa.
O cliente não define DSCP: a VNF é responsável pela marcação.

## 1. Iniciar o servidor

No terminal do nó **servidor**, endereço `10.0.5.2`:

```bash
cd /CAMINHO/QoSI-TP3-G04
./traffic/servidor.sh /tmp/qosi-servidor
```

Manter o terminal aberto. Ctrl+C termina os três processos criados pelo script.
Não executar outros servidores nas mesmas portas. Os logs permitem diagnosticar
portas ocupadas. Apenas um ensaio por vez deve usar estes servidores.

## 2. Capturar no classificador

No terminal da **vnf-classificacao**, antes de iniciar o cliente:

```bash
tcpdump -ni eth1 -U -w /tmp/classificacao.pcap \
  'ip and src host 10.0.1.1 and dst host 10.0.5.2 and (udp dst port 5001 or udp dst port 5002 or tcp dst port 5003)'
```

A captura deve ser feita na saída `eth1`, depois da marcação em FORWARD.
Terminar com Ctrl+C quando o cliente acabar. Cada ensaio deve ter uma captura
nova. Não reutilizar o mesmo nome se quiserem preservar a captura anterior.

## 3. Executar no PC

No terminal do **pc**, endereço `10.0.1.1`:

```bash
cd /CAMINHO/QoSI-TP3-G04
./traffic/cliente.sh voz 10.0.5.2 30 /tmp/qosi-resultados/voz-01
./traffic/cliente.sh video 10.0.5.2 30 /tmp/qosi-resultados/video-01
./traffic/cliente.sh bulk 10.0.5.2 30 /tmp/qosi-resultados/bulk-01
./traffic/cliente.sh todos 10.0.5.2 30 /tmp/qosi-resultados/todos-01
```

Começar pelos ensaios isolados. Para cada captura, selecionar o mesmo modo no
verificador. Em `todos`, os três processos são lançados em paralelo, com pequeno
desfasamento de arranque; não existe sincronização exata ao nível do pacote.
Cada execução cria um diretório novo e recusa sobrescrever resultados.

Para alterar taxas:

```bash
VOZ_RATE=100K VIDEO_RATE=6M BULK_RATE=0 ./traffic/cliente.sh todos
```

`BULK_RATE=0` deixa o TCP tentar usar toda a capacidade disponível. As taxas UDP
devem ser positivas. Com os valores predefinidos, a carga é inferior aos
100 Mbit/s das ligações: este é um teste funcional, sem congestionamento garantido.
Não constitui ainda uma experiência de avaliação de policiamento/agendamento.

## 4. Verificar DSCP

Na VNF, se os scripts estiverem disponíveis, ou num host onde se copie a captura:

```bash
/CAMINHO/QoSI-TP3-G04/traffic/verificar_dscp.sh /tmp/classificacao.pcap todos
```

Se o repositório não estiver montado nos contentores, copiar o script para a VNF
ou copiar a captura para o host antes de verificar. O caminho da captura pertence
ao sistema de ficheiros do contentor; não assumir que `/tmp` é partilhado.
O script exige pacotes de cada fluxo selecionado e rejeita qualquer marca errada.
Ignora os bits ECN. EF corresponde a TOS `0xb8`, AF41 a `0x88`, e BE a `0x00`
(sem ECN). Uma captura vazia falha a verificação.

Consultar também, na VNF:

```bash
iptables -t mangle -nvL QOSI_CLASS
```

Os contadores complementam a captura; não são automaticamente guardados.

## Resultados

Cada diretório do cliente contém:

- `ensaio.txt`: início UTC, destino, duração e taxas solicitadas;
- `iperf3-version.txt`: versão usada;
- `voz.json`, `video.json`, `bulk.json`: resultados dos fluxos selecionados;
- ficheiros `.stderr`: mensagens de erro por fluxo;
- `estado.txt`: sucesso ou erro de cada processo.

O cliente devolve código diferente de zero se algum fluxo falhar. Consultar também
o campo `error` do JSON em caso de resultados incompletos. Os resultados UDP do
recetor incluem jitter e perda; TCP fornece throughput e retransmissões conforme
a versão. RTT requer uma medição separada, por exemplo com `ping`.
Guardar os diretórios e capturas selecionados em `experiments/results/` para a
análise e o relatório. Estes scripts ainda não calculam gráficos nem configuram QoS.

## Cenários manuais da Fase 1

Os comandos abaixo preservam os parâmetros usados nos ensaios da Fase 1.
Diferem dos valores predefinidos dos scripts (100K/6M/8M). Para executar os
scripts com as taxas da Fase 1, usar:

```bash
VOZ_RATE=64K VIDEO_RATE=4M BULK_RATE=0 ./traffic/cliente.sh todos
```

O modo `todos` inicia os processos quase ao mesmo tempo. O cenário manual
com bulk a arrancar primeiro, descrito abaixo, é um cenário distinto.
Não iniciar os servidores manuais enquanto `servidor.sh` estiver a usar as portas.

### Comandos manuais

Cenários de tráfego de teste gerados com `iperf3`. As portas coincidem com as regras de `vnfs/classifier/classificacao.sh`, que marca cada fluxo com a classe DSCP correspondente (classificação por porta e protocolo).

Endereços: `pc` = 10.0.1.1, `servidor` = 10.0.5.2.

| Tráfego | Protocolo / porta | Comando no `servidor` | Comando no `pc` | DSCP | `tos` esperado |
|---|---|---|---|---|---|
| VoIP | UDP 5001 | `iperf3 -s -p 5001 -D` | `iperf3 -c 10.0.5.2 -p 5001 -u -b 64k -l 160 -t 30` | 46 (EF) | 0xb8 |
| Vídeo | UDP 5002 | `iperf3 -s -p 5002 -D` | `iperf3 -c 10.0.5.2 -p 5002 -u -b 4M -l 1200 -t 30` | 34 (AF41) | 0x88 |
| Bulk (best effort) | TCP 5003 | `iperf3 -s -p 5003 -D` | `iperf3 -c 10.0.5.2 -p 5003 -t 30` | 0 (BE) | 0x0 |

### Parâmetros

- **VoIP:** emula G.711, com 50 pacotes/s de 160 B de payload (50 × 160 × 8 = 64 kbit/s).
- **Vídeo:** 4 Mbit/s em pacotes de 1200 B.
- **Bulk:** TCP sem limite de débito.
- `-u` usa UDP, `-b` define o débito alvo, `-l` o tamanho de cada pacote e `-t` a duração em segundos.

### Verificação da marcação DSCP

Na `vnf-controlo-acesso`, enquanto o tráfego corre no `pc`:

```bash
tcpdump -i eth0 -n -v udp port 5001    # VoIP: tos 0xb8
tcpdump -i eth0 -n -v udp port 5002    # Vídeo: tos 0x88
tcpdump -i eth0 -n -v tcp port 5003    # Bulk: tos 0x0
```

A marcação é feita na `vnf-classificacao`, só no sentido `pc` → `servidor`.

### Cenário com congestionamento

Para a Fase 3, os três tráfegos correm em simultâneo (o bulk arranca primeiro, para encher a rede).