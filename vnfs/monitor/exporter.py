#!/usr/bin/env python3
"""Exportador Prometheus da cadeia de VNFs (corre no host, fora do CORE).

Em cada pedido a /metrics le, com `docker exec`:
  - os contadores por classe DSCP da sonda nftables da vnf-monitorizacao
    (o que chegou ao fim da cadeia);
  - as estatisticas tc da saida eth1 da vnf-policiamento
    (o que o gargalo enviou, descartou e tem em fila, por classe).

So usa a biblioteca padrao. Uso:
    python3 vnfs/monitor/exporter.py            # escuta em :9101
    DOCKER="sudo docker" python3 vnfs/monitor/exporter.py
Variaveis: PORTA, DOCKER, MONITOR, POLICER, POLICER_IF, TIMEOUT.
"""
import json
import os
import re
import shlex
import subprocess
import time
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORTA = int(os.environ.get("PORTA", "9101"))
DOCKER = shlex.split(os.environ.get("DOCKER", "docker"))
MONITOR = os.environ.get("MONITOR", "vnf-monitorizacao")
POLICER = os.environ.get("POLICER", "vnf-policiamento")
POLICER_IF = os.environ.get("POLICER_IF", "eth1")
TIMEOUT = float(os.environ.get("TIMEOUT", "3"))

# Classes HTB criadas por vnfs/policer/policer.sh no modo qos.
CLASSES_QOS = {"1:1": "total", "1:10": "voz", "1:20": "video", "1:30": "bulk"}


def docker_exec(contentor, *cmd):
    """Corre um comando no contentor e devolve o que ele escreve."""
    r = subprocess.run([*DOCKER, "exec", contentor, *cmd],
                       capture_output=True, text=True, timeout=TIMEOUT, check=True)
    return r.stdout


def ler_monitor():
    dados = json.loads(docker_exec(MONITOR, "nft", "-j", "list", "counters",
                                   "table", "inet", "qosi_monitor"))
    return {c["name"]: (c["packets"], c["bytes"])
            for item in dados["nftables"] if (c := item.get("counter"))}


# O tc le-se em texto: em varias versoes do iproute2 o "-j" e ignorado em
# "class show". O formato de texto e estavel, por exemplo:
#   class htb 1:30 parent 1:1 leaf 30: prio 2 rate 4700Kbit ceil 10Mbit burst ...
#    Sent 12480629 bytes 8269 pkt (dropped 9, overlimits 7771 requeues 0)
#    backlog 0b 0p requeues 0
RE_CLASSE = re.compile(r"^class htb (\S+) .*?\brate (\S+) ceil (\S+)")
RE_SENT = re.compile(r"Sent (\d+) bytes (\d+) pkt \(dropped (\d+), overlimits (\d+)")
RE_BACKLOG = re.compile(r"backlog (\d+)([KMG]?)b (\d+)p")
DEBITO = {"bit": 1, "Kbit": 1e3, "Mbit": 1e6, "Gbit": 1e9}
TAMANHO = {"": 1, "K": 1024, "M": 1024 ** 2, "G": 1024 ** 3}


def debito_bits(texto):
    """'4700Kbit' -> 4700000.0 (o tc usa multiplos de 1000 para debitos)."""
    m = re.fullmatch(r"([\d.]+)([KMG]?bit)", texto)
    return float(m.group(1)) * DEBITO[m.group(2)] if m else None


def ler_classes_tc(texto):
    """Converte a saida de 'tc -s class show' em {handle: {metrica: valor}}."""
    classes, atual = {}, None
    for linha in texto.splitlines():
        if m := RE_CLASSE.match(linha):
            atual = classes[m.group(1)] = {"rate": debito_bits(m.group(2)),
                                           "ceil": debito_bits(m.group(3))}
        elif atual is not None and (m := RE_SENT.search(linha)):
            atual.update(bytes=int(m.group(1)), packets=int(m.group(2)),
                         drops=int(m.group(3)), overlimits=int(m.group(4)))
        elif atual is not None and (m := RE_BACKLOG.search(linha)):
            atual.update(backlog=int(m.group(1)) * TAMANHO[m.group(2)], qlen=int(m.group(3)))
    return classes


def classificar(htb):
    """Diz o modo do policer.sh e da nome as classes."""
    if not htb:
        return "off", {}
    if "1:1" in htb:                      # modo qos: pai 1:1 e tres folhas
        return "qos", {CLASSES_QOS[h]: c for h, c in htb.items() if h in CLASSES_QOS}
    return "fifo", {"total": c for c in htb.values()}   # modo fifo: uma so classe


def ler_policer():
    return classificar(ler_classes_tc(
        docker_exec(POLICER, "tc", "-s", "class", "show", "dev", POLICER_IF)))


class Metricas:
    def __init__(self):
        self.linhas = []
        self.vistos = set()

    def add(self, nome, tipo, ajuda, valor, **labels):
        if nome not in self.vistos:
            self.vistos.add(nome)
            self.linhas += [f"# HELP {nome} {ajuda}", f"# TYPE {nome} {tipo}"]
        lab = ",".join(f'{k}="{v}"' for k, v in labels.items())
        self.linhas.append(f"{nome}{{{lab}}} {valor}" if lab else f"{nome} {valor}")

    def texto(self):
        return "\n".join(self.linhas) + "\n"


def recolher():
    m = Metricas()
    def medir(ler):
        inicio = time.monotonic()
        try:
            return ler(), time.monotonic() - inicio
        except Exception as e:                  # contentor parado, sonda por aplicar, ...
            print(f"[exporter] falha em {ler.__name__}: {e}", flush=True)
            return None, time.monotonic() - inicio

    with ThreadPoolExecutor(2) as ex:           # as duas leituras correm em paralelo
        fut = {"monitor": ex.submit(medir, ler_monitor), "policer": ex.submit(medir, ler_policer)}
        res = {}
        for alvo, f in fut.items():
            res[alvo], duracao = f.result()
            m.add("qosi_alvo_up", "gauge", "1 se a leitura da VNF correu bem.",
                  int(res[alvo] is not None), alvo=alvo)
            m.add("qosi_alvo_leitura_segundos", "gauge", "Tempo da leitura via docker exec.",
                  round(duracao, 4), alvo=alvo)

    if res["monitor"] is not None:
        for classe, (pacotes, octetos) in sorted(res["monitor"].items()):
            m.add("qosi_monitor_pacotes_total", "counter",
                  "Pacotes encaminhados pela vnf-monitorizacao (pc -> servidor), por classe DSCP.",
                  pacotes, classe=classe)
            m.add("qosi_monitor_bytes_total", "counter",
                  "Bytes IP encaminhados pela vnf-monitorizacao (pc -> servidor), por classe DSCP.",
                  octetos, classe=classe)

    if res["policer"] is not None:
        modo, classes = res["policer"]
        for mo in ("off", "fifo", "qos"):
            m.add("qosi_policer_modo", "gauge", "Modo atual da vnf-policiamento (1 = ativo).",
                  int(mo == modo), modo=mo)
        for classe, c in sorted(classes.items()):
            for nome, chave, tipo, ajuda in (
                ("qosi_policer_bytes_total", "bytes", "counter", "Bytes enviados pela classe HTB."),
                ("qosi_policer_pacotes_total", "packets", "counter", "Pacotes enviados pela classe HTB."),
                ("qosi_policer_descartes_total", "drops", "counter", "Pacotes descartados na classe HTB."),
                ("qosi_policer_overlimits_total", "overlimits", "counter",
                 "Vezes que a classe excedeu o debito (pacote teve de esperar)."),
                ("qosi_policer_fila_bytes", "backlog", "gauge", "Bytes em fila na classe."),
                ("qosi_policer_fila_pacotes", "qlen", "gauge", "Pacotes em fila na classe."),
            ):
                if chave in c:
                    m.add(nome, tipo, ajuda, c[chave], classe=classe)
            for nome, chave, ajuda in (
                ("qosi_policer_rate_bits", "rate", "Debito garantido da classe (bit/s)."),
                ("qosi_policer_ceil_bits", "ceil", "Debito maximo da classe (bit/s)."),
            ):
                if isinstance(c.get(chave), (int, float)):
                    m.add(nome, "gauge", ajuda, c[chave], classe=classe)
    return m.texto()


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path.split("?")[0] != "/metrics":
            self.send_response(404)
            self.end_headers()
            self.wfile.write(b"Usar /metrics\n")
            return
        corpo = recolher().encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
        self.send_header("Content-Length", str(len(corpo)))
        self.end_headers()
        self.wfile.write(corpo)

    def log_message(self, *args):        # nao encher o terminal com um log por pedido
        pass


if __name__ == "__main__":
    print(f"[exporter] http://127.0.0.1:{PORTA}/metrics  (monitor={MONITOR}, "
          f"policer={POLICER}:{POLICER_IF}, docker={' '.join(DOCKER)})", flush=True)
    ThreadingHTTPServer(("127.0.0.1", PORTA), Handler).serve_forever()
