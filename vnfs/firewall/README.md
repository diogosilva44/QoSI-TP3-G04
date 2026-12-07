# VNF de controlo de acesso

`firewall.sh` configura `firewall.nft` com nftables, no namespace da
**vnf-controlo-acesso**, com privilégios de root/CAP_NET_ADMIN.
Não executar no host: a política drop aplica-se ao encaminhamento desse namespace.
Apenas gere a tabela `inet qosi_firewall`; não apaga as regras das outras VNFs.

## Política

- Encaminhamento bloqueado por omissão, incluindo IPv6.
- PC `10.0.1.1` → servidor `10.0.5.2`, entrada eth0/saída eth1:
  UDP 5001/5002, TCP 5001/5002/5003 e ICMP echo-request.
- Respostas e tráfego established/related entre os mesmos extremos permitidos.
- Contadores por regra, incluindo descartes inválidos e não autorizados.
- INPUT e OUTPUT não são alterados; a marcação DSCP também não.

A reaplicação é uma transação nftables: substitui as regras da tabela sem
acumular duplicados e reinicia os contadores. Não elimina o estado conntrack:
conexões já estabelecidas entre os extremos continuam permitidas.

## Teste manual no CORE

Esta etapa é isolada: não altera o Dockerfile nem o XML. Primeiro confirmar o
funcionamento antes de integrar no arranque, conforme o plano A2 → A3.
No host, com a sessão iniciada, identificar o contentor correto:

```bash
sudo docker ps --format '{{.ID}} {{.Names}}'
```

Substituir `ID_FIREWALL` pelo ID de **vnf-controlo-acesso**:

```bash
cd ~/Desktop/QoSI-TP3-G04
sudo docker exec ID_FIREWALL mkdir -p /opt/qosi/firewall
sudo docker cp vnfs/firewall/. ID_FIREWALL:/opt/qosi/firewall/
sudo docker exec ID_FIREWALL bash /opt/qosi/firewall/firewall.sh check
sudo docker exec ID_FIREWALL bash /opt/qosi/firewall/firewall.sh apply
sudo docker exec ID_FIREWALL bash /opt/qosi/firewall/firewall.sh status
```

### Fluxos permitidos e idempotência

No servidor e PC, usar os scripts conforme [guia de tráfego](../../traffic/README.md).
`ping -c 4 10.0.5.2` e os três fluxos devem funcionar. Guardar JSON e contadores.
Aplicar outra vez e confirmar que continua a existir apenas uma cadeia forward,
com as mesmas regras (contadores reiniciados); repetir os fluxos.

### Porta proibida: comparar firewall ligada e desligada

No servidor CORE, abrir um terminal e manter:

```bash
iperf3 -s -p 5004
```

No PC, testar com a firewall aplicada:

```bash
timeout 8 iperf3 -c 10.0.5.2 -p 5004 -t 2
```

Deve falhar/expirar (timeout devolve 124). O contador `nao autorizado` deve subir.
No host, desativar:

```bash
sudo docker exec ID_FIREWALL bash /opt/qosi/firewall/firewall.sh disable
```

Repetir o comando do PC: agora deve funcionar. Esperar que termine antes de
reativar, pois o estado de ligações existentes é preservado. Uma porta sem
servidor não prova bloqueio pela firewall. No fim, reativar com `apply`.

### Origem não autorizada

No PC CORE, adicionar temporariamente outro endereço (não alterar o original):

```bash
ip address add 10.0.1.3/32 dev eth0
timeout 8 iperf3 -c 10.0.5.2 -B 10.0.1.3 -p 5003 -t 2
ip address del 10.0.1.3/32 dev eth0
```

Com servidor 5003 ativo e firewall aplicada, confirmar aumento do contador
`nao autorizado`. O timeout sozinho não é prova suficiente: esta origem também
não tem uma rota de retorno dedicada na topologia. Remover sempre o alias.

## Evidências e integração posterior

Guardar `firewall.sh status` antes/depois de cada teste, os resultados permitidos
e o erro/timeout do fluxo bloqueado. A parte A3 copiará os ficheiros para a imagem
e chamará `apply` no arranque do nó 6. Até lá, repetir a cópia e aplicação depois
de recriar a sessão/contentor. `disable` retira apenas esta firewall; outras
políticas presentes no namespace continuam a ter efeito.
