#!/bin/bash
set -eu
# ICMP_EXC=0 permite uma experiência sem preservar as marcas dos pings.
ICMP_EXC=${ICMP_EXC:-1}
case "$ICMP_EXC" in 0|1) ;; *) echo "ICMP_EXC deve ser 0 ou 1." >&2; exit 2;; esac
# Classificacao IPv4 no sentido PC -> servidor
iptables -t mangle -N QOSI_CLASS 2>/dev/null || true
iptables -t mangle -F QOSI_CLASS
iptables -t mangle -C FORWARD -i eth0 -o eth1 -j QOSI_CLASS 2>/dev/null ||
    iptables -t mangle -A FORWARD -i eth0 -o eth1 -j QOSI_CLASS
if [ "$ICMP_EXC" = 1 ]; then
    # Preservar apenas EF/AF41 nos pings de medição, antes da reposição DSCP.
    iptables -t mangle -A QOSI_CLASS -p icmp -m dscp --dscp 46 -j RETURN
    iptables -t mangle -A QOSI_CLASS -p icmp -m dscp --dscp 34 -j RETURN
fi
iptables -t mangle -A QOSI_CLASS -j DSCP --set-dscp 0
iptables -t mangle -A QOSI_CLASS -p udp --dport 5001 -j DSCP --set-dscp 46
iptables -t mangle -A QOSI_CLASS -p udp --dport 5002 -j DSCP --set-dscp 34
