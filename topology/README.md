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
por sentido e perda configurada de 0%.

## Executar

1. Na máquina onde corre o daemon CORE, com Docker instalado e ativo,
   construir a imagem a partir desta pasta:

   ```sh
   sudo docker build -t qosi-vnf:tp3 .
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

## Estado atual

- **Conectividade:** o encaminhamento ponta a ponta está validado (`ping` com sucesso através das 4 VNFs).
- **Classificação (VNF 1):** implementada com `iptables` (tabela `mangle`, cadeia `QOSI_CLASS`),
  só no sentido `pc` → `servidor`. As regras estão em [`../scripts/classificacao.sh`](../scripts/classificacao.sh)
  e no serviço do nó `vnf-classificacao` no XML. Marcação validada com `tcpdump`:
  VoIP (UDP 5001) com DSCP 46 (`tos 0xb8`), vídeo (UDP 5002) com DSCP 34 (`tos 0x88`)
  e restante tráfego com DSCP 0 (`tos 0x0`).
- **Por implementar:** controlo de acesso (`nftables`), policiamento e agendamento (`tc`)
  e monitorização (Prometheus e Grafana).

## Notas

- O CORE configura em cada link uma fila `netem` muito curta (`limit 17` a 100 Mbit/s),
  o que provoca perdas em todos os saltos com tráfego TCP intenso. Antes das medições
  finais, a fila será aumentada e o gargalo passará a ser definido pela VNF de policiamento.
- O limite de capacidade dos links no CORE não substitui a implementação da VNF de policiamento.
- Não substituir a disciplina de filas de `eth1` da VNF de policiamento sem
  verificar como interage com o limite aplicado pelo CORE.

Referência do formato: [leitor/escritor XML oficial do CORE](https://github.com/coreemu/core/blob/master/daemon/core/xml/corexml.py).

Testes automatizados isolados e simultâneos e validação DSCP: [guia de tráfego](../traffic/README.md).
