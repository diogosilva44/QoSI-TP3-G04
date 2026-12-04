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
