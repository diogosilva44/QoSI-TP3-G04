FROM ubuntu:24.04
ENV DEBIAN_FRONTEND=noninteractive
# Manter noble-security, usando o arquivo oficial também para esse pocket.
# No-Cache evita reutilizar índices HTTP antigos em proxies intermédios.
RUN sed -i 's|http://security.ubuntu.com/ubuntu|http://archive.ubuntu.com/ubuntu|g' /etc/apt/sources.list.d/ubuntu.sources \
    && rm -rf /var/lib/apt/lists/* \
    && apt-get -o Acquire::http::No-Cache=true -o APT::Update::Error-Mode=any update \
    && apt-get install -y --no-install-recommends \
       bash iproute2 iputils-ping procps ethtool iptables nftables \
       tcpdump iperf3 python3 ca-certificates \
    && rm -rf /var/lib/apt/lists/*
# Construir a partir da raiz: docker build -f topology/Dockerfile -t qosi-vnf:tp3 .
COPY vnfs/classifier/classificacao.sh /opt/qosi/classifier/classificacao.sh
COPY vnfs/firewall/firewall.sh vnfs/firewall/firewall.nft /opt/qosi/firewall/
COPY vnfs/policer/policer.sh /opt/qosi/policer/policer.sh
COPY vnfs/monitor/monitor.sh /opt/qosi/monitor/monitor.sh
CMD ["/bin/bash"]
