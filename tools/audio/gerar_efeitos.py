#!/usr/bin/env python3
"""Gera os efeitos gravados do jogo a partir de gravações de domínio público (CC0).

Fonte: FSD50K (Freesound), só clipes com licença CC0 1.0. Cada saída é uma receita:
trechos de um ou mais clipes, com tom, filtros e volume. Sai WAV mono 22 kHz em
assets/audio/fx, e a lista do que foi usado vai para creditos_efeitos.txt.

Uso: python3 gerar_efeitos.py <pasta com os clipes <id>.wav> <json com os metadados>
"""
import json
import os
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

SR = 22050
AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "assets", "audio", "fx")

usados: dict[str, set] = {}
_cache: dict[str, np.ndarray] = {}


def clipe(cid: str) -> np.ndarray:
    if cid not in _cache:
        x, r = sf.read(os.path.join(CLIPES, cid + ".wav"), dtype="float64")
        if x.ndim > 1:
            x = x.mean(1)
        g = np.gcd(r, SR)
        _cache[cid] = resample_poly(x, SR // g, r // g)
    return _cache[cid]


def filtro(x, tipo, hz):
    return sosfiltfilt(butter(2, min(hz, SR * 0.49), tipo, fs=SR, output="sos"), x)


def tom(x, p):
    """Muda tom e duração juntos, como fita mais lenta ou mais rápida."""
    if p == 1.0:
        return x
    n = int(len(x) / p)
    return np.interp(np.arange(n) * p, np.arange(len(x)), x)


def corte(cid, a, b, p=1.0, hp=60.0, lp=0.0, ent=0.004, sai=0.06):
    """Trecho [a, b] em segundos do clipe `cid`, com pequenas rampas para não estalar."""
    x = clipe(cid)[int(max(a, 0) * SR):int(b * SR)].copy()
    x -= x.mean()
    if hp:
        x = filtro(x, "highpass", hp)
    if lp:
        x = filtro(x, "lowpass", lp)
    x = tom(x, p)
    e, s = max(int(ent * SR), 1), max(int(sai * SR), 1)
    x[:e] *= np.linspace(0, 1, e)
    x[-s:] *= np.linspace(1, 0, s) ** 1.5
    return x / (np.abs(x).max() + 1e-9), cid


def baque(hz=62.0, dur=0.5, queda=9.0):
    """Peso grave por baixo de uma pancada (sintetizado)."""
    t = np.arange(int(dur * SR)) / SR
    fase = 2 * np.pi * (hz * t - hz * 0.35 * t * t)
    return np.sin(fase) * np.exp(-t * queda) * np.minimum(t / 0.003, 1), None


def idosa(partes, semente, forca=2.8):
    """Emenda [(clipe, a, b, tom)] e envelhece a voz: mais grave, trêmula e rouca."""
    y, ids = [], []
    for cid, a, b, p in partes:
        x, _ = corte(cid, a, b, p, 250, 10000, 0.01, 0.12)
        x = x + 0.8 * filtro(filtro(x, "highpass", 1800), "lowpass", 5000)  # estridência
        y += [x / np.abs(x).max(), np.zeros(int(0.1 * SR))]
        ids.append(cid)
    y = np.concatenate(y[:-1])
    r = np.random.default_rng(semente)
    n = len(y)
    t = np.arange(n) / SR

    def lento(hz):  # ruído que varia devagar
        k = np.arange(0, t[-1] + 2 / hz, 1 / hz)
        return np.interp(t, k, r.standard_normal(len(k)))

    treme = np.sin(2 * np.pi * np.cumsum(5.6 + 0.6 * lento(1.5)) / SR)
    # Tom treme pouco (0,8%): com 2,5% virava canto tirolês.
    pos = np.cumsum(1 + 0.008 * treme + 0.006 * lento(30))
    y = np.interp(pos * (n - 1) / pos[-1], np.arange(n), y)
    rouca = np.clip(filtro(r.standard_normal(n), "lowpass", 90) * 12, -1, 1)
    y *= (1 + 0.14 * treme) * (0.8 - 0.2 * rouca)
    y = np.tanh(y / np.abs(y).max() * forca)
    # A primeira camada leva o som; as outras, mudas, só registram o crédito.
    return [(y, ids[0]), *((np.zeros(1), i) for i in ids[1:])]


def rms_ativo(x):
    """Volume médio só onde há som (ignora silêncio): é a medida usada para igualar."""
    w = int(0.05 * SR)
    e = np.sqrt(np.convolve(x**2, np.ones(w) / w, "same"))
    return np.sqrt((x[e > e.max() * 0.1] ** 2).mean())


def salva(nome, camadas, alvo):
    """Soma camadas [(som, ganho, atraso_s)], leva ao volume `alvo` (dB) e segura o pico."""
    n = max(int(d * SR) + len(s[0]) for s, _, d in camadas)
    y = np.zeros(n)
    for (x, cid), g, d in camadas:
        i = int(d * SR)
        y[i:i + len(x)] += x * g
        if cid:
            usados.setdefault(cid, set()).add(nome)
    y *= 10 ** (alvo / 20) / rms_ativo(y)
    # Joelho suave acima de -4,4 dB: não corta o topo da onda (corte seco vira chiado).
    k = 0.6
    alto = np.abs(y) > k
    y[alto] = np.sign(y[alto]) * (k + (0.9 - k) * np.tanh((np.abs(y[alto]) - k) / (0.9 - k)))
    sf.write(os.path.join(SAIDA, nome + ".wav"), y, SR, subtype="PCM_16")


def grupo(nome, alvo, *variacoes):
    for i, v in enumerate(variacoes):
        salva(f"{nome}_{i}", v if isinstance(v, list) else [(v, 1.0, 0.0)], alvo)


def receitas():
    c = corte
    # --- passos ---------------------------------------------------------------
    assoalho = [(0.53, 0.80), (1.15, 1.40), (1.72, 1.98), (2.28, 2.52), (2.83, 3.08), (3.30, 3.62)]
    grupo("passo_madeira", -21, *[c("119914", a, b, 0.95, 70, 5000) for a, b in assoalho])
    grupo("passo_madeira_forte", -17, *[
        [(c("119914", a, b, 0.86, 60, 5500), 1.0, 0), (baque(75, 0.2, 26), 0.45, 0.01)] for a, b in assoalho])
    piso = [(2.78, 3.14), (3.47, 3.83), (4.11, 4.47), (4.76, 5.09), (5.38, 5.69), (5.97, 6.32)]
    grupo("passo_cimento", -21, *[c("138058", a, b, 0.95, 90, 4500) for a, b in piso])
    grupo("passo_cimento_forte", -17, *[
        [(c("138058", a, b, 0.88, 70, 5500), 1.0, 0), (baque(70, 0.2, 26), 0.4, 0.01)] for a, b in piso])
    # Corpo-Seco: pé descalço e pesado no assoalho; em parte dos passos a tábua geme.
    # O grave sozinho sumia em caixa pequena e atrás de parede: a madeira (médios) é que
    # faz o passo ser ouvido de longe.
    pe = [(0.70, 1.00), (2.88, 3.27), (5.12, 5.48), (7.42, 7.70)]
    grupo("passo_dele", -15, *[
        [(c("221650", a, b, 0.72, 40, 3500), 0.5, 0), (c("221650", a, b, 0.72, 280, 4500), 0.7, 0),
         (c("119914", *assoalho[i], 0.68, 180, 4500), 0.9, 0.005), (baque(58, 0.3, 16), 0.35, 0.01)]
        + ([(c("164494", 1.33, 1.75, 0.8, 120, 3000), 0.3, 0.1)] if i == 1 else [])
        for i, (a, b) in enumerate(pe)])
    grupo("arrastar", -20, c("104008", 0.12, 1.12, 0.55, 60, 2200, 0.08, 0.3),
          c("104008", 2.30, 2.93, 0.5, 150, 2000, 0.08, 0.3), c("221650", 3.4, 5.0, 0.8, 60, 2500, 0.1, 0.3))
    # --- portas e móveis --------------------------------------------------------
    grupo("porta_abre", -20, c("389698", 0.15, 1.75, 1.0, 120, 6000, 0.02, 0.35), c("389699", 0.40, 2.00, 1.0, 120, 6000, 0.03, 0.35),
          c("376477", 0.05, 1.35, 1.0, 100, 6000, 0.02, 0.3), c("402464", 1.00, 2.60, 1.0, 120, 6000, 0.03, 0.35),
          c("398749", 1.00, 2.45, 1.0, 120, 6000, 0.03, 0.35))
    grupo("porta_fecha", -18,
          [(c("389699", 2.00, 2.65, 1.0, 150, 5000, 0.05, 0.1), 0.35, 0), (c("216879", 0.78, 1.15), 1, 0.6)],
          [(c("389698", 2.00, 2.65, 1.0, 150, 5000, 0.05, 0.1), 0.35, 0), (c("164524", 5.22, 5.7), 1, 0.6)],
          c("400328", 0.95, 2.10, 1.0, 90, 0, 0.05, 0.1), c("398919", 4.90, 6.10, 1.0, 90, 0, 0.05, 0.1))
    grupo("grade_abre", -18, c("399453", 0.0, 1.6, 0.95, 120, 6000, 0.03, 0.4), c("399449", 0.0, 1.8, 0.95, 100, 6000, 0.03, 0.4))
    grupo("porta_bate", -11,
          [(c("413274", 0.52, 1.0, 0.9), 1, 0), (baque(58, 0.5, 9), 0.8, 0.01)],
          [(c("218821", 0.0, 0.5, 0.8), 1, 0), (baque(55, 0.5, 9), 0.8, 0.01)],
          [(c("406628", 1.49, 1.95, 0.85), 1, 0), (baque(60, 0.5, 9), 0.8, 0.01)])
    grupo("porta_trancada", -20, c("250103", 0.12, 0.60, 1.0, 150, 7000), c("376477", 0.05, 0.60, 1.05, 150, 7000),
          c("376477", 0.67, 1.12, 1.0, 150, 7000))
    grupo("soco_porta", -11,
          [(c("422639", 0.05, 1.30, 0.85, 50, 5000), 1, 0), (baque(60, 0.4, 11), 0.6, 0.03)],
          [(c("412857", 0.98, 2.00, 0.85, 50, 5000), 1, 0), (baque(58, 0.4, 11), 0.6, 0.03)],
          [(c("412857", 2.00, 3.10, 0.82, 50, 5000), 1, 0), (baque(56, 0.4, 11), 0.6, 0.03)])
    grupo("gaveta_abre", -21, c("429144", 0.02, 0.88, 1, 150), c("412549", 0.15, 1.30, 1.1, 120),
          c("119141", 0.05, 1.10, 1.1, 120, 0, 0.02, 0.2))
    grupo("gaveta_fecha", -20, c("237936", 0.27, 1.20, 1.05), c("119141", 3.23, 4.40, 1.1, 120),
          c("413284", 5.10, 5.75, 1.0, 100))
    grupo("armario", -20, c("427296", 0.84, 1.45), c("72619", 1.72, 2.10), c("386445", 0.05, 1.10, 1.05, 120))
    grupo("tabua", -14, [(c("183453", 0.05, 0.50, 0.85), 1, 0), (c("354097", 0.46, 1.25, 0.9), 0.6, 0.1)],
          [(c("183453", 1.00, 1.50, 0.85), 1, 0), (c("349268", 0.28, 0.85, 0.9), 0.5, 0.3)],
          [(c("109359", 1.02, 1.40, 0.8), 1, 0), (c("354097", 2.52, 2.85, 0.9), 0.6, 0.15)])
    # --- objetos ----------------------------------------------------------------
    grupo("papel", -23, c("398897", 0.05, 1.05), c("398898", 0.1, 1.2), c("426815", 0.72, 1.65))
    grupo("pano", -24, c("426815", 0.02, 0.75, 0.75, 250, 2600, 0.12, 0.25), c("426815", 1.5, 2.3, 0.75, 250, 2400, 0.12, 0.25))
    grupo("rasgo", -22, c("398406", 0.70, 0.98, 0.7, 150, 4500), c("398406", 0.30, 0.95, 0.8, 150, 4500))
    grupo("tesoura", -21, c("397609", 0.0, 0.58))
    grupo("corrente", -17, 
          [(c("386173", 0.02, 0.70, 0.9, 120), 1, 0), (c("431156", 0.92, 1.72, 0.6, 200, 4000), 0.35, 0.05)],
          [(c("386172", 0.0, 0.60, 0.9, 120), 1, 0), (c("390368", 0.18, 1.05, 0.7, 200, 4000), 0.35, 0.02)],
          [(c("386173", 0.02, 0.70, 0.75, 120), 1, 0), (c("431156", 2.05, 2.60, 0.6, 200, 4000), 0.35, 0.1)])
    grupo("corrente_cai", -13, [(c("386213", 0.0, 0.7, 0.8), 1, 0), (c("104003", 0.2, 1.4, 1.0), 0.7, 0.05)])
    grupo("chaves", -20, c("433669", 0.36, 1.25), c("405698", 0.0, 0.85), c("433669", 5.24, 5.95))
    grupo("pegar", -23, [(c("426815", 3.1, 3.55, 0.8, 100, 2500, 0.02, 0.1), 0.7, 0), (c("164585", 0.1, 0.35, 1.3), 0.35, 0.0)],
          [(c("426815", 0.02, 0.4, 0.8, 100, 2500, 0.02, 0.1), 0.7, 0), (c("72619", 5.46, 5.7, 1.2), 0.3, 0.0)])
    grupo("metal", -17, c("259553", 0.14, 0.92), c("386218", 0.0, 0.6), c("386113", 0.0, 0.5, 0.8), c("14060", 0.0, 0.38, 0.8))
    grupo("vidro", -18, c("208696", *VIDRO[0], 1, 200), c("208696", *VIDRO[1], 1, 200), c("208696", *VIDRO[2], 1, 200))
    grupo("vidro_quebra", -11, [(c("245410", 0.0, 1.5), 1, 0), (c("401619", 0.05, 0.75), 0.8, 0.01), (baque(70, 0.4, 11), 0.5, 0)])
    grupo("baque", -12, [(c("389665", 0.44, 0.95, 0.9, 40), 1, 0), (baque(58, 0.5, 9), 0.7, 0.01)],
          [(c("332668", 0.03, 0.40, 0.9, 40), 1, 0), (baque(55, 0.5, 9), 0.5, 0.01)],
          [(c("13862", 0.0, 0.55, 0.9, 40), 1, 0), (baque(60, 0.5, 9), 0.6, 0.01)])
    grupo("louca", -20, c("418513", 2.15, 3.30, 0.9, 120), c("389685", 1.05, 1.36, 0.75, 120))
    grupo("porta_carro", -15, c("387981", 2.08, 2.68, 0.95, 40), c("387981", 1.10, 1.62, 0.95, 40))
    grupo("pneu_trava", -14, c("426021", 0.10, 1.36, 1.0, 120, 6000, 0.02, 0.25))
    grupo("golpe", -9, [(c("348243", 0.0, 0.5, 0.85, 40), 1, 0), (c("133282", 0.08, 0.5, 0.9, 40), 0.9, 0.01), (baque(62, 0.5, 9), 0.8, 0)],
          [(c("348243", 0.0, 0.5, 0.75, 40), 1, 0), (c("332668", 0.03, 0.4, 0.85, 40), 0.9, 0.0), (baque(58, 0.5, 9), 0.8, 0)])
    # Revólver .357 de verdade; a cauda longa vem do eco do cômodo (bus Efeitos).
    grupo("tiro", -8, *[[(c("49512", a, a + 1.25, 0.95, 35, 0, 0.001, 0.5), 1, 0), (baque(50, 0.6, 7), 0.6, 0)] for a in (0.09, 1.55, 3.11)])
    # Avó acamada: a mesma mulher nos três gritos, com pedaços e tons diferentes.
    g1, g2, g3 = ("169810", 0.32, 1.88), ("169810", 2.40, 4.20), ("169811", 0.33, 1.66)
    grupo("avo_grito", -7, *[
        [(som, 1.0, 0) for som in idosa([(*a, tom_a), (*b, tom_b)], sem)]
        for sem, (a, tom_a, b, tom_b) in enumerate([
            (g1, 0.84, g2, 0.865), (g3, 0.84, g1, 0.87), (g3, 0.80, g2, 0.84)])])
    grupo("avo_murmurio", -22, c("377737", 0.43, 8.99, 0.95, 110, 3000, 0.25, 0.6))
    # --- bichos, comida, mato -----------------------------------------------------
    grupo("mastigar", -20, c("400504", 0.15, 1.75, 0.78, 80, 3000, 0.02, 0.2), c("412310", 0.10, 1.05, 0.75, 80, 3000, 0.02, 0.2),
          c("400504", 2.42, 3.90, 0.75, 80, 3000, 0.02, 0.2))
    grupo("farejar", -18, c("353107", 0.56, 1.50, 0.78, 320, 5000, 0.02, 0.15), c("353107", 1.45, 2.40, 0.72, 320, 5000, 0.02, 0.15),
          c("369590", 1.66, 3.30, 0.80, 120, 4000, 0.05, 0.25))
    grupo("arbusto", -20, c("140776", 2.60, 4.05, 1, 250, 7000, 0.06, 0.4), c("140776", 4.34, 5.60, 1, 250, 7000, 0.06, 0.4),
          c("140776", 6.93, 8.15, 1, 250, 7000, 0.06, 0.4))
    grupo("motor", -12, c("404299", 0.05, 3.60, 0.9, 40, 5000, 0.02, 0.8))
    # --- eventos soltos da noite e da casa -------------------------------------------
    grupo("ev_grilo", -24, c("134772", 0.0, 1.9, 0.96, 1500, 0, 0.05, 0.3), c("134772", 5.05, 7.6, 1.0, 1500, 0, 0.05, 0.3),
          c("134772", 3.05, 4.75, 0.92, 1500, 0, 0.05, 0.3))
    grupo("ev_sapo", -24, c("430176", 0.0, 1.12, 0.9, 150), c("430176", 2.42, 3.02, 0.9, 150), c("430176", 3.86, 4.62, 0.9, 150))
    grupo("ev_coruja", -20, c("398734", 0.85, 3.70, 0.95, 200, 3000, 0.05, 0.3), c("203520", 8.70, 10.10, 0.95, 250, 4000, 0.05, 0.3))
    grupo("ev_cachorro", -24, c("35296", 3.55, 5.35, 0.92, 250, 2500, 0.05, 0.3), c("420451", 5.60, 6.85, 0.88, 250, 1600, 0.05, 0.3))
    grupo("ev_galho", -23, c("82802", 0.0, 0.45, 0.9, 150), c("164472", 0.05, 0.60, 0.9, 120))
    grupo("ev_rangido", -23, c("379288", 3.10, 4.12, 0.9, 150, 3500, 0.05, 0.2), c("379288", 5.00, 6.25, 0.9, 150, 3500, 0.05, 0.2),
          c("164494", 0.86, 1.55, 0.85, 100, 3500, 0.03, 0.1), c("164494", 1.33, 1.90, 0.8, 100, 3500, 0.03, 0.1))
    grupo("ev_estalo", -24, c("354098", 6.63, 6.95, 0.8, 120, 4000), c("400653", 0.0, 0.5, 0.8, 120, 4000), c("354098", 8.62, 8.85, 0.7, 120, 3500))
    grupo("ev_baque_longe", -20, c("389665", 0.44, 0.95, 0.75, 35, 350), c("332668", 0.03, 0.4, 0.7, 35, 300))


# Pisadas no vidro dentro do clipe 208696 (s).
VIDRO = [(2.53, 2.95), (3.60, 4.05), (2.12, 2.42)]


def creditos(meta):
    linhas = []
    for cid in sorted(usados, key=int):
        m = meta[cid]
        assert "publicdomain/zero" in m["license"], cid
        linhas.append(f"{cid} | {m['uploader']} | {m['title']} | {', '.join(sorted(usados[cid]))}")
    return "\n".join(linhas) + "\n"


if __name__ == "__main__":
    CLIPES = sys.argv[1]
    os.makedirs(SAIDA, exist_ok=True)
    for velho in os.listdir(SAIDA):
        if velho.endswith(".wav"):
            os.remove(os.path.join(SAIDA, velho))
    receitas()
    with open(sys.argv[2], encoding="utf-8") as f:
        texto = creditos(json.load(f))
    with open(os.path.join(AQUI, "creditos_efeitos.txt"), "w", encoding="utf-8") as f:
        f.write(texto)
    print(len(os.listdir(SAIDA)), "arquivos,", len(usados), "gravações")
