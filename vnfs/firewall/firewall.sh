#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
usage() { echo "Uso: $0 {apply|check|status|disable}"; }
case "${1:-}" in
    -h|--help) usage; exit 0 ;;
    apply|check|status|disable) [[ $# == 1 ]] || { usage >&2; exit 2; } ;;
    *) usage >&2; exit 2 ;;
esac
command -v nft >/dev/null || { echo "nftables não instalado." >&2; exit 1; }
# Executar exclusivamente no namespace/contentor vnf-controlo-acesso.
case "$1" in
    apply)
        nft -f "$script_dir/firewall.nft"
        echo "Firewall aplicada; contadores reiniciados."
        ;;
    check) nft -c -f "$script_dir/firewall.nft" ;;
    status) nft -a list table inet qosi_firewall ;;
    disable)
        tables=$(nft list tables)
        if [[ "$tables" == *'table inet qosi_firewall'* ]]; then
            nft delete table inet qosi_firewall
        fi
        echo "Tabela qosi_firewall removida (ou já ausente)."
        ;;
esac
