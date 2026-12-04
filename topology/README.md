# Topologia TP3 para CORE

```text
pc -- vnf-classificacao -- vnf-controlo-acesso -- vnf-policiamento -- vnf-monitorizacao -- servidor
```

O [XML](./topologia.xml) usa o formato do leitor atual do CORE, com serviços
personalizados através de `service_configurations/templates`. Versões antigas
do CORE podem usar outro formato de serviços.

Os extremos são nós nativos CORE; os quatro nós intermédios são Docker.
Cada VNF tem duas interfaces e encaminha IPv4. As rotas estáticas de ida
e volta arrancam pelo serviço `StaticRoute`. Não existe ligação alternativa.

| Ligação | Endereço à esquerda | Endereço à direita | Capacidade |
| --- | --- | --- | --- |
| PC — classificação | 10.0.1.1/30 (eth0) | 10.0.1.2/30 (eth0) | 100 Mbit/s |
| Classificação — controlo de acesso | 10.0.2.1/30 (eth1) | 10.0.2.2/30 (eth0) | 100 Mbit/s |
| Controlo de acesso — policiamento | 10.0.3.1/30 (eth1) | 10.0.3.2/30 (eth0) | 100 Mbit/s |
| Policiamento — monitorização | 10.0.4.1/30 (eth1) | 10.0.4.2/30 (eth0) | 100 Mbit/s |
| Monitorização — servidor | 10.0.5.1/30 (eth1) | 10.0.5.2/30 (eth0) | 100 Mbit/s |

Todas as ligações têm atraso configurado de 1000 µs por sentido e perda
configurada de 0%. Todas as ligações têm capacidade de 100 Mbit/s.

## Executar

1. Na máquina onde corre o daemon CORE, com Docker instalado e ativo,
   construir a imagem a partir desta pasta:

   ```sh
   sudo docker build -t qosi-vnf:tp3 .
   ```

2. Iniciar o daemon CORE com as permissões habituais da instalação.
3. No CORE GUI, usar **File → Open** e selecionar `topologia.xml`.
4. Iniciar a sessão. A imagem tem de existir no host do daemon.
5. Abrir um terminal no PC e testar:

   ```sh
   ping -c 4 10.0.5.2
   ```

Para um teste de tráfego, instalar `iperf3` no host CORE se necessário
(os nós nativos usam os executáveis do host). No servidor:

```sh
iperf3 -s
```

No PC:

```sh
iperf3 -c 10.0.5.2 -u -b 15M -t 30
```

## Âmbito

Esta topologia configura conectividade, rotas e classificação DSCP no sentido
PC → servidor (UDP/5001 → 46, UDP/5002 → 34, restante → 0). Ainda não configura
regras de firewall, policers, agendamento por classe ou recolha automática de métricas. O limite da ligação
no CORE não substitui a implementação da VNF de policiamento.

Não substituir a disciplina de filas de `eth1` da VNF de policiamento sem
verificar como interage com o limite aplicado pelo CORE.

Foi validada a estrutura XML, o endereçamento e a sintaxe Bash dos scripts.
Não foi possível testar a execução neste ambiente, onde CORE e Docker não
estão disponíveis para este ensaio.

Referência do formato: [leitor/escritor XML oficial do CORE](https://github.com/coreemu/core/blob/master/daemon/core/xml/corexml.py).

Testes isolados e simultâneos e validação DSCP: [guia de tráfego](../traffic/README.md).
