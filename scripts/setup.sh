#!/usr/bin/env bash
# Instala as dependências (Ubuntu/Debian)
set -e
sudo apt update
sudo apt install -y mininet openvswitch-switch iperf3 python3-pip docker.io docker-compose iproute2 nftables
pip3 install scapy prometheus-client
