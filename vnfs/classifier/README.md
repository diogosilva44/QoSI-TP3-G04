# VNF de classificação

As regras estão apenas em `vnfs/classifier/classificacao.sh`. O Dockerfile copia
o script para `/opt/qosi/classifier/classificacao.sh` e o arranque do nó 2 em
`topology/topologia.xml` chama esse ficheiro. Atuam no sentido PC → servidor, eth0 → eth1.

- UDP/5001: DSCP 46 (EF).
- UDP/5002: DSCP 34 (AF41).
- ICMP já marcado com 46 ou 34: preserva a marca para medir RTT por classe.
- Restante tráfego, incluindo outros DSCP em ICMP: DSCP 0.

A exceção é aplicada antes da regra que repõe DSCP a zero. Não marca pings
normais como prioritários e não dá permissões adicionais na firewall.

A partir da raiz do repositório, para atualizar uma sessão já ativa:

```bash
sudo docker exec -i vnf-classificacao bash -s < vnfs/classifier/classificacao.sh
sudo docker exec vnf-classificacao iptables -t mangle -nvL QOSI_CLASS
```

Para novas sessões, reconstruir primeiro a imagem a partir da raiz do repositório:

```bash
sudo docker build -f topology/Dockerfile -t qosi-vnf:tp3 .
```

Depois reabrir `topology/topologia.xml` no CORE e iniciar a sessão. A imagem antiga
não contém o script e não funciona com este XML. A reconstrução não atualiza os
contentores já ativos; reiniciar a sessão para usar a imagem nova.
O script pode ser reaplicado: recria as regras sem duplicar o salto FORWARD e
reinicia os contadores. Remove também a exceção geral criada por versões antigas
de `experiments/run.sh`. As ligações conntrack não são alteradas.

`experiments/run.sh` usa o mesmo script antes de cada ensaio. `ICMP_EXC=0`
desativa a exceção nesse ensaio; `1` é o valor por omissão.

## Verificação no CORE

No PC, executar `ping -c 4 -Q 0xb8 10.0.5.2` (EF),
`ping -c 4 -Q 0x88 10.0.5.2` (AF41), um ping normal e
`ping -c 4 -Q 0x28 10.0.5.2` (outra marca, deve ser reposta a 0).
Na eth1 do classificador observar com:

```bash
tcpdump -ni eth1 -vv 'icmp and src host 10.0.1.1 and dst host 10.0.5.2'
```

Esperado sem ECN: TOS 0xb8, 0x88, 0x00 e 0x00, respetivamente.
A captura valida a marca; diferenças de RTT só são esperadas com agendamento
por classe ativo e carga controlada.
