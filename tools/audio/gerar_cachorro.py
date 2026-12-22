#!/usr/bin/env python3
"""Versões livres (CC0) do latido, do ganido e do gemido, para trocar os da Barkopedia.

Uso: python3 gerar_cachorro.py <pasta com os clipes <id>.wav> <json com os metadados>
"""
import json
import os
import sys

import numpy as np

import gerar_efeitos as g


def satura(x, forca):
    return np.tanh(x / np.abs(x).max() * forca)


def junta(*partes):
    """Emenda [(som, atraso_s)] num som só, para saturar tudo junto."""
    n = max(int(d * g.SR) + len(x) for (x, _), d in partes)
    y = np.zeros(n)
    for (x, cid), d in partes:
        i = int(d * g.SR)
        y[i:i + len(x)] += x
        g.usados.setdefault(cid, set()).add(ATUAL)
    return y


ATUAL = ""

if __name__ == "__main__":
    g.CLIPES = sys.argv[1]
    g.SAIDA = os.path.join(g.AQUI, "..", "..", "assets", "audio", "cachorro_livre")
    os.makedirs(g.SAIDA, exist_ok=True)
    c = g.corte
    # Latido: cachorro grande e bravo preso numa corrente (a gravação tem a corrente junto).
    ATUAL = "latido"
    y = junta((c("427871", 2.20, 3.90, 0.90, 90, 0, 0.01, 0.1), 0), (c("427871", 3.96, 5.70, 0.90, 90, 0, 0.01, 0.4), 1.80))
    g.salva("latido", [((satura(y, 5.0), None), 1, 0)], -5)
    # Ganido: dois choros seguidos, o segundo mais fraco.
    ATUAL = "ganido"
    y = junta((c("118969", 0.22, 2.36, 1.38, 250, 0, 0.01, 0.2), 0), (c("118969", 2.88, 3.75, 1.32, 250, 0, 0.02, 0.3), 1.75))
    g.salva("ganido", [((satura(y, 2.2), None), 1, 0)], -8)
    # Gemido do Corpo-Seco: uivo dissonante bem mais grave.
    ATUAL = "gemido"
    y = junta((c("155310", 0.20, 2.32, 0.73, 120, 5000, 0.05, 0.5), 0))
    g.salva("gemido", [((satura(y, 1.6), None), 1, 0)], -10)
    meta = json.load(open(sys.argv[2], encoding="utf-8"))
    with open(os.path.join(g.AQUI, "creditos_cachorro.txt"), "w", encoding="utf-8") as f:
        for cid in sorted(g.usados, key=int):
            assert "publicdomain/zero" in meta[cid]["license"], cid
            f.write(f"{cid} | {meta[cid]['uploader']} | {meta[cid]['title']} | {', '.join(sorted(g.usados[cid]))}\n")
