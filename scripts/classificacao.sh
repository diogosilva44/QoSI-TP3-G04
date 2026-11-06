#!/bin/bash
set -eu
# Classificacao IPv4 no sentido PC -> servidor
iptables -t mangle -N QOSI_CLASS 2>/dev/null || true
iptables -t mangle -F QOSI_CLASS
iptables -t mangle -C FORWARD -i eth0 -o eth1 -j QOSI_CLASS 2>/dev/null ||
    iptables -t mangle -A FORWARD -i eth0 -o eth1 -j QOSI_CLASS
iptables -t mangle -A QOSI_CLASS -j DSCP --set-dscp 0
iptables -t mangle -A QOSI_CLASS -p udp --dport 5001 -j DSCP --set-dscp 46
iptables -t mangle -A QOSI_CLASS -p udp --dport 5002 -j DSCP --set-dscp 34
