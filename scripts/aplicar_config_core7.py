#!/usr/bin/env python3
"""Aplica a configuracao de cada no definida em topology/topologia.xml.

Porque existe: o XML guarda o script de cada no (rotas e, na classificacao,
as regras DSCP) no formato <templates> das versoes novas do CORE. O CORE 7
ignora essa parte, e a sessao arranca sem rotas ("Network is unreachable").

Este script le esses scripts do proprio XML e corre-os nos nos:
  - nos Docker (VNFs): docker exec -i <nome> bash -s
  - nos nativos (pc, servidor): vcmd -c /tmp/pycore.<sessao>/<nome> -- bash <ficheiro>

Uso, num terminal da VM (fora do CORE), com a sessao ja iniciada:
    sudo python3 scripts/aplicar_config_core7.py
    sudo python3 scripts/aplicar_config_core7.py --dry-run   # so mostra o que faria
Opcoes: --xml CAMINHO, --sessao /tmp/pycore.N
"""
import argparse
import glob
import os
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def ler_xml(caminho):
    """Devolve [(nome, e_docker, nome_ficheiro, script)] pela ordem do XML."""
    raiz = ET.parse(caminho).getroot()
    nos = {d.get("id"): d for d in raiz.iter("device")}
    resultado = []
    for servico in raiz.iter("service"):
        no = servico.get("node")
        if no is None:            # <service> dentro de <device> so indica o nome
            continue
        d = nos[no]
        for t in servico.iter("template"):
            resultado.append((d.get("name"), d.get("class") == "docker", t.get("name"), t.text or ""))
    return resultado


def encontrar_sessao():
    sessoes = sorted(glob.glob("/tmp/pycore.*"), key=os.path.getmtime)
    if not sessoes:
        sys.exit("Nao encontrei /tmp/pycore.*: a sessao do CORE esta iniciada?")
    if len(sessoes) > 1:
        print(f"Aviso: ha {len(sessoes)} sessoes; uso a mais recente ({sessoes[-1]}). "
              "Usa --sessao para escolher outra.")
    return sessoes[-1]


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--xml", default=os.path.join(RAIZ, "topology", "topologia.xml"))
    ap.add_argument("--sessao", help="pasta da sessao, ex.: /tmp/pycore.1")
    ap.add_argument("--dry-run", action="store_true", help="mostra o que faria, sem executar")
    a = ap.parse_args()

    configs = ler_xml(a.xml)
    sessao = None
    falhas = 0
    for nome, e_docker, ficheiro, script in configs:
        if e_docker:
            cmd, entrada, tmp = ["docker", "exec", "-i", nome, "bash", "-s"], script, None
        else:
            sessao = sessao or a.sessao or (None if a.dry_run else encontrar_sessao()) or "/tmp/pycore.N"
            # Os nos nativos partilham o sistema de ficheiros da VM: basta um ficheiro temporario.
            tmp = tempfile.NamedTemporaryFile("w", suffix="-" + ficheiro, delete=False)
            tmp.write(script)
            tmp.close()
            cmd, entrada = ["vcmd", "-c", os.path.join(sessao, nome), "--", "bash", tmp.name], None
        print(f"== {nome} ({'docker' if e_docker else 'nativo'}): {ficheiro}")
        if a.dry_run:
            print("   " + " ".join(cmd))
            print("   " + "\n   ".join(script.strip().splitlines()))
        else:
            r = subprocess.run(cmd, input=entrada, text=True, capture_output=True)
            if r.returncode != 0:
                falhas += 1
                print(f"   FALHOU (codigo {r.returncode}): {(r.stderr or r.stdout).strip()}")
            else:
                print("   ok")
        if tmp:
            os.unlink(tmp.name)

    if not a.dry_run:
        print("\nTudo aplicado. Testar no pc: ping -c 4 10.0.5.2" if not falhas
              else f"\n{falhas} no(s) falharam; ver mensagens acima.")
    sys.exit(1 if falhas else 0)


if __name__ == "__main__":
    main()
