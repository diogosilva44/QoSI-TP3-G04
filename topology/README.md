# Topologia TP3 para CORE

```text
pc -- vnf-classificacao -- vnf-controlo-acesso -- vnf-policiamento -- vnf-monitorizacao -- servidor
```

O [XML](./topologia.xml) usa o formato do leitor atual do CORE, com serviços
personalizados através de `service_configurations/templates`. Versões antigas
do CORE podem usar outro formato de serviços.

Os extremos (`pc` e `servidor`) são nós nativos CORE; os quatro nós intermédios
são contentores Docker (imagem `qosi-vnf:tp3`, definida em [`Dockerfile`](./Dockerfile)).
Cada VNF tem duas interfaces e encaminha IPv4. As rotas estáticas de ida
e volta arrancam pelo serviço `StaticRoute`. Não existe ligação alternativa.

## Ligações

| Ligação | Endereço à esquerda | Endereço à direita | Capacidade |
| --- | --- | --- | --- |
| PC — classificação | 10.0.1.1/30 (eth0) | 10.0.1.2/30 (eth0) | 100 Mbit/s |
| Classificação — controlo de acesso | 10.0.2.1/30 (eth1) | 10.0.2.2/30 (eth0) | 100 Mbit/s |
| Controlo de acesso — policiamento | 10.0.3.1/30 (eth1) | 10.0.3.2/30 (eth0) | 100 Mbit/s |
| Policiamento — monitorização | 10.0.4.1/30 (eth1) | 10.0.4.2/30 (eth0) | 100 Mbit/s |
| Monitorização — servidor | 10.0.5.1/30 (eth1) | 10.0.5.2/30 (eth0) | 100 Mbit/s |

Todas as ligações têm capacidade de 100 Mbit/s, atraso configurado de 1000 µs
por sentido, filas de 100 pacotes e perda configurada de 0%.

## Executar

1. Na máquina onde corre o daemon CORE, com Docker instalado e ativo,
   construir a imagem a partir da raiz do repositório:

   ```sh
   sudo docker build -f topology/Dockerfile -t qosi-vnf:tp3 .
   ```

2. Iniciar o daemon CORE com as permissões habituais da instalação.
3. No CORE GUI, usar **File → Open** e selecionar `topologia.xml`.
4. Iniciar a sessão. A imagem tem de existir no host do daemon.
5. Abrir um terminal no PC e testar a ligação ponta a ponta:

   ```sh
   ping -c 4 10.0.5.2
   ```

Para testes de tráfego, instalar `iperf3` no host CORE se necessário
(os nós nativos usam os executáveis do host). Os comandos de cada cenário
(VoIP, vídeo e bulk) estão em [`../traffic/README.md`](../traffic/README.md).
Sempre que a sessão do CORE é reiniciada, os servidores `iperf3` têm de ser
arrancados outra vez no `servidor`.

## CORE 7 e sessões sem rotas

Em algumas instalações do CORE 7, a sessão abre sem executar os scripts
`StaticRoute` guardados em `templates`. Antes de iniciar os ensaios, verificar
no terminal do `pc` com `ip route get 10.0.5.2`. A rota esperada passa por
`10.0.1.2` na `eth0`. No `servidor`, `ip route get 10.0.1.1` deve passar
por `10.0.5.1` na `eth0`.

Se faltar uma rota ou aparecer `Network is unreachable`, manter a sessão
iniciada e executar no **host**, a partir da raiz do repositório, com a
imagem construída a partir da mesma versão do projeto.

```bash
sudo python3 scripts/aplicar_config_core7.py
```

O [script de compatibilidade](../scripts/aplicar_config_core7.py) lê o XML
e executa a configuração dos seis nós. Também reaplica as políticas das VNFs,
repõe o perfil inicial do policiador e reinicia contadores. Usar antes das
medições. Se houver várias sessões, indicar a pasta correta com
`--sessao /tmp/pycore.N`, substituindo N pelo número da sessão.

Confirmar que os seis nós indicam `ok`, repetir `ping -c 4 10.0.5.2` no
`pc` e [verificar as VNFs](#confirmar-o-arranque). Se as rotas e as políticas
já estiverem ativas, dispensar este passo.

## Estado atual

- **Conectividade:** o encaminhamento ponta a ponta está validado (`ping` com sucesso através das 4 VNFs).
- **Classificação (VNF 1):** implementada com `iptables` (tabela `mangle`, cadeia `QOSI_CLASS`),
  só no sentido `pc` → `servidor`. As regras estão em [`../vnfs/classifier/classificacao.sh`](../vnfs/classifier/classificacao.sh)
  e são copiadas para a imagem; o serviço do nó `vnf-classificacao` no XML chama o script. Marcação validada com `tcpdump`:
  VoIP (UDP 5001) com DSCP 46 (`tos 0xb8`), vídeo (UDP 5002) com DSCP 34 (`tos 0x88`)
  e restante tráfego com DSCP 0, exceto ICMP já marcado com 46 ou 34.
- A [firewall](../vnfs/firewall/README.md) aplica as regras antes de ativar o encaminhamento no nó 6.
- O [policiador](../vnfs/policer/README.md) configura HTB a 10 Mbit/s e policia a voz a 270 kbit/s no nó 3.
- O nó 4 aplica a [sonda](../vnfs/monitor/README.md). O exportador e os serviços de visualização correm no host.

## Confirmar o arranque

Depois de reconstruir a imagem e iniciar uma sessão nova com o XML atualizado,
executar no host antes de lançar experiências.

```bash
sudo docker exec vnf-controlo-acesso bash /opt/qosi/firewall/firewall.sh status
sudo docker exec vnf-policiamento bash /opt/qosi/policer/policer.sh status
sudo docker exec vnf-policiamento tc -s filter show dev eth1
```

Confirmar a política `drop`, as classes HTB 1:10, 1:20 e 1:30 e a ação `police` no filtro EF.
O HTB substitui a fila `netem` de saída da eth1 do policiador, incluindo o atraso de 1 ms.
As restantes interfaces mantêm as filas do CORE. Os ensaios de [run.sh](../experiments/run.sh)
recriam as filas em FIFO ou QoS com o gargalo pedido e sem a ação opcional de policiamento
da voz. A última configuração fica ativa até ser alterada ou a sessão ser recriada.

Referência do formato: [leitor/escritor XML oficial do CORE](https://github.com/coreemu/core/blob/master/daemon/core/xml/corexml.py).

Testes automatizados isolados e simultâneos e validação DSCP: [guia de tráfego](../traffic/README.md).
