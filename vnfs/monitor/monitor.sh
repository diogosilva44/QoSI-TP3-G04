#!/usr/bin/env bash
# Sonda da VNF de monitorizacao. Executar dentro do contentor vnf-monitorizacao.
# Conta pacotes e bytes por classe DSCP no sentido pc -> servidor
# (entra em eth0, sai em eth1). E passiva: nao descarta nem altera pacotes.
#
# Uso:  monitor.sh apply     instala a sonda (e poe os contadores a zero)
#       monitor.sh status    mostra os contadores por classe
#       monitor.sh disable   remove a sonda
#
# A partir do host, sem copiar ficheiros para o contentor:
#   sudo docker exec -i vnf-monitorizacao bash -s -- apply < vnfs/monitor/monitor.sh
set -euo pipefail

command -v nft >/dev/null || { echo "nftables nao instalado." >&2; exit 1; }

case "${1:-}" in
    apply)
        # "add" + "delete" garante que a tabela existe antes de a apagar;
        # tudo corre numa so transacao, por isso nunca fica a meio.
        nft -f - <<'NFT'
add table inet qosi_monitor
delete table inet qosi_monitor
table inet qosi_monitor {
    counter voz   { comment "DSCP 46 (EF)" }
    counter video { comment "DSCP 34 (AF41)" }
    counter bulk  { comment "DSCP 0 (BE)" }
    counter outro { comment "outro DSCP ou nao IPv4" }

    chain forward {
        # Prioridade 10: corre depois de filtros com prioridade 0,
        # por isso so conta o que e realmente encaminhado.
        type filter hook forward priority 10; policy accept;
        iifname != "eth0" accept
        oifname != "eth1" accept
        ip dscp ef   counter name "voz"   accept
        ip dscp af41 counter name "video" accept
        ip dscp cs0  counter name "bulk"  accept
        counter name "outro" accept
    }
}
NFT
        echo "Sonda aplicada (tabela inet qosi_monitor); contadores a zero."
        ;;
    status)
        nft list counters table inet qosi_monitor
        ;;
    disable)
        nft delete table inet qosi_monitor 2>/dev/null || true
        echo "Sonda removida (ou ja ausente)."
        ;;
    *)
        echo "Uso: monitor.sh {apply|status|disable}" >&2
        exit 2
        ;;
esac
