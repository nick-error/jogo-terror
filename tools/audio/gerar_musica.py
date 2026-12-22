#!/usr/bin/env python3
"""Compõe as trilhas, as ambiências e os sustos orquestrais do Corpo-Seco.

Os instrumentos são amostras reais CC0 (Versilian VSCO, no Freesound). Tudo é escrito num
buffer circular: a cauda de cada nota e do eco dá a volta e cai no começo, então o loop
fecha sem emenda e sem estalo.

Uso: python3 gerar_musica.py <pasta com os clipes <id>.wav> <json com os metadados>
"""
import json
import os
import subprocess
import sys

import numpy as np
import soundfile as sf
from scipy.signal import butter, resample_poly, sosfiltfilt

SR = 32000
AQUI = os.path.dirname(os.path.abspath(__file__))
SAIDA = os.path.join(AQUI, "..", "..", "assets", "audio", "musica")
rng = np.random.default_rng(1998)

# instrumento -> {nota MIDI: id do Freesound}
BANCO = {
    "cello": {47: "372815", 36: "372817", 50: "372833", 40: "372822", 53: "372824", 74: "372820"},
    "cello_trem": {57: "372853", 59: "372854", 71: "372855", 60: "372857", 50: "372858", 40: "372860", 53: "372862"},
    "cello_spic": {57: "372775", 47: "372776", 36: "372778", 40: "372782", 50: "372806"},
    "viola": {72: "374443", 83: "374454", 50: "374457"},
    "violinos_trem": {69: "374600", 83: "374613", 72: "374614", 76: "374606", 79: "374609"},
    "violinos_spic": {83: "374536", 57: "374544", 72: "374548", 86: "374550", 79: "374576"},
    "violino_trem": {84: "373796", 91: "373790", 69: "373792", 64: "373798"},
    "tuba": {34: "374265", 46: "374266", 41: "374270", 50: "374269"},
    "harpa": {69: "373556", 72: "373563", 76: "373568", 65: "373570", 62: "373565", 59: "373559", 52: "373567",
              45: "373555", 81: "373571", 83: "373560"},
}
AVULSOS = {
    "timpano": "373920", "timpano_2": "373921", "timpano_3": "373933", "timpano_rufo": "373944",
    "gongo": "375532", "gongo_mf": "375533", "gongo_rufo": "375546", "gongo_risca": "375552", "gongo_risca_2": "375550",
    "gongo_risca_3": "375551", "gongo_tapa": "375555", "prato_cresce": "375519", "prato": "375511", "sino_raspa": "375595",
}
usados: dict[str, set] = {}
_cache: dict[str, np.ndarray] = {}
peca = ""


def clipe(cid):
    usados.setdefault(cid, set()).add(peca)
    if cid not in _cache:
        x, r = sf.read(os.path.join(CLIPES, cid + ".wav"), dtype="float64")
        x = x.mean(1) if x.ndim > 1 else x
        g = np.gcd(r, SR)
        x = resample_poly(x, SR // g, r // g)
        nivel = np.abs(x).max()
        ini = np.argmax(np.abs(x) > nivel * 0.03)  # tira o silêncio antes do ataque
        _cache[cid] = x[max(ini - 100, 0):] / nivel
    return _cache[cid]


def filtro(x, tipo, hz, ordem=2):
    return sosfiltfilt(butter(ordem, hz, tipo, fs=SR, output="sos"), x)


def esticar(x, n, volta=0.6):
    """Alonga uma nota sustentada repetindo o miolo com emendas cruzadas longas."""
    if len(x) >= n:
        return x[:n].copy()
    f = int(volta * SR)
    miolo = x[int(len(x) * 0.25):int(len(x) * 0.7)]
    y = x[:int(len(x) * 0.7)].copy()
    a = np.sin(np.linspace(0, np.pi / 2, f))
    while len(y) < n:
        y[-f:] = y[-f:] * a[::-1] + miolo[:f] * a
        y = np.concatenate([y, miolo[f:]])
    return y[:n]


class Fita:
    """Buffer estéreo circular de `dur` segundos."""

    def __init__(self, dur):
        self.n = int(dur * SR)
        self.seco = np.zeros((self.n, 2))
        self.eco = np.zeros((self.n, 2))

    def poe(self, x, t, ganho=1.0, pan=0.0, eco=0.35):
        a = (pan + 1) * np.pi / 4
        st = np.outer(x * ganho, [np.cos(a), np.sin(a)])
        i = np.arange(int(t * SR), int(t * SR) + len(x)) % self.n
        # Som maior que a fita daria a volta por cima dele mesmo: soma índice a índice.
        np.add.at(self.seco, i, st)
        if eco:
            np.add.at(self.eco, i, st * eco)

    def nota(self, inst, midi, t, dur, ganho=1.0, pan=0.0, ent=0.02, sai=0.3, eco=0.35, desafina=0.0):
        base = min(BANCO[inst], key=lambda m: abs(m - midi))
        x = clipe(BANCO[inst][base])
        p = 2 ** ((midi - base + desafina) / 12)
        n = int(dur * SR)
        x = esticar(x, int(n * p) + 2) if inst not in ("cello_spic", "violinos_spic", "harpa") else x[:int(n * p) + 2]
        y = np.interp(np.arange(int((len(x) - 1) / p)) * p, np.arange(len(x)), x)
        e, s = max(int(ent * SR), 1), max(int(sai * SR), 1)
        e, s = min(e, len(y) // 2), min(s, len(y) // 2)
        y[:e] *= np.sin(np.linspace(0, np.pi / 2, e)) ** 2
        y[-s:] *= np.cos(np.linspace(0, np.pi / 2, s)) ** 2
        self.poe(y, t, ganho, pan, eco)

    def solta(self, nome, t, ganho=1.0, pan=0.0, p=1.0, dur=0.0, lp=0.0, eco=0.35, ent=0.0, sai=0.4):
        x = clipe(AVULSOS.get(nome, nome))
        if dur:
            x = x[:int(dur * p * SR)]
        y = np.interp(np.arange(int(len(x) / p)) * p, np.arange(len(x)), x)
        if lp:
            y = filtro(y, "lowpass", lp)
        s = min(int(sai * SR), len(y) // 2)
        y[-s:] *= np.linspace(1, 0, s) ** 2
        if ent:
            e = int(ent * SR)
            y[:e] *= np.linspace(0, 1, e) ** 2
        self.poe(y, t, ganho, pan, eco)

    def fecha(self, cauda=2.6, abafa=3500):
        """Eco por convolução circular (a cauda também dá a volta no loop)."""
        m = int(cauda * SR)
        t = np.arange(m) / SR
        saida = self.seco.copy()
        for c in range(2):
            ir = np.random.default_rng(50 + c).standard_normal(m) * np.exp(-t * 6.9 / cauda)
            ir = filtro(ir, "lowpass", abafa)
            ir[:int(0.012 * SR)] = 0
            ir /= np.sqrt((ir**2).sum())
            saida[:, c] += np.fft.irfft(np.fft.rfft(self.eco[:, c]) * np.fft.rfft(ir, self.n), self.n)
        return saida


def rms(x):
    return np.sqrt((x**2).mean())


def joelho(y, k=0.6, teto=0.9):
    alto = np.abs(y) > k
    y[alto] = np.sign(y[alto]) * (k + (teto - k) * np.tanh((np.abs(y[alto]) - k) / (teto - k)))
    return y


def grava(nome, y, alvo, ogg=True):
    y = joelho(y * 10 ** (alvo / 20) / rms(y))
    wav = os.path.join("/tmp" if ogg else SAIDA, nome + ".wav")
    sf.write(wav, y, SR, subtype="PCM_16")
    if ogg:
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5",
                        os.path.join(SAIDA, nome + ".ogg")], check=True)
    print(f"{nome}: {len(y) / SR:.1f} s")


def musica_menu():
    """Mesma melodia do menu antigo (cai e para em sol#), agora numa harpa velha e distante."""
    f = Fita(64)
    melodia = [76, 72, 69, 71, 72, 69, 68, 64]
    for volta, (t0, fim) in enumerate([(2.0, 8), (34.0, 6)]):
        for i, m in enumerate(melodia[:fim]):
            t = t0 + i * 2.35 + rng.uniform(-0.06, 0.06)
            f.nota("harpa", m, t, 5.0, 0.42, rng.uniform(-0.3, 0.3), 0.002, 1.5, 0.9, 0.18 * np.sin(i * 1.7 + volta))
            if i in (0, 4, 7):
                f.nota("harpa", m - 24 if m - 24 >= 45 else m - 12, t + 0.03, 6.0, 0.25, 0, 0.002, 2, 0.9)
    for t, m in [(0, 45), (16, 41), (32, 45), (48, 40)]:
        f.nota("cello", m, t, 18.0, 0.20, -0.2, 4.0, 4.0, 0.5)
        f.nota("cello", m - 5 if m > 41 else m, t + 1, 17.0, 0.14, 0.3, 5.0, 5.0, 0.5)
    f.nota("viola", 80, 24, 9.0, 0.045, 0.5, 4.0, 4.0, 1.0)
    f.nota("viola", 81, 55, 9.0, 0.045, -0.5, 4.0, 4.0, 1.0)
    f.solta("gongo_risca", 21, 0.10, 0.6, 0.6, lp=2500, eco=0.8, ent=0.5)
    f.solta("gongo_rufo", 46, 0.10, -0.3, 0.6, dur=16, lp=400, eco=0.6, ent=5, sai=6)
    grava("musica_menu", f.fecha(3.2, 3000), -25)


def musica():
    """Exploração: quase silêncio. Notas graves longas, arcos raros e metal raspado ao longe."""
    f = Fita(112)
    for t, m, d in [(0, 33, 24), (22, 36, 20), (44, 32, 22), (68, 33, 24), (90, 40, 22)]:
        f.nota("cello", m, t, d, 0.30, rng.uniform(-0.2, 0.2), 6.0, 7.0, 0.5)
        f.nota("cello", m + 7 if m != 32 else m + 6, t + 4, d - 6, 0.10, rng.uniform(-0.4, 0.4), 6.0, 6.0, 0.6)
    for t, m in [(9, 69), (12.4, 68), (31, 64), (52, 69), (54.6, 71), (57.9, 68), (79, 62), (101, 64), (104.2, 63)]:
        f.nota("harpa", m, t, 5.0, 0.20, rng.uniform(-0.6, 0.6), 0.002, 2, 1.1, rng.uniform(-0.15, 0.15))
    for t, m, d in [(17, 80, 8), (39, 81, 9), (63, 75, 10), (86, 80, 8)]:
        f.nota("violino_trem", m, t, d, 0.030, rng.choice([-0.7, 0.7]), 3.5, 3.5, 1.2)
    for t, nome, p in [(27, "gongo_risca", 0.55), (48, "gongo_risca_2", 0.5), (73, "gongo_risca_3", 0.6), (96, "gongo_risca", 0.45)]:
        f.solta(nome, t, 0.13, rng.uniform(-0.8, 0.8), p, lp=2200, eco=1.0, ent=0.6)
    f.solta("gongo_rufo", 60, 0.14, 0, 0.5, dur=14, lp=300, eco=0.6, ent=5, sai=6)
    grava("musica", f.fecha(3.5, 2500), -26)


def tensao():
    """Ele perdeu o jogador e procura: arcos trêmulos que crescem e recuam, sem batida."""
    f = Fita(56)
    for t, m, d in [(0, 38, 16), (14, 39, 16), (28, 38, 16), (42, 37, 16)]:
        f.nota("cello_trem", m + 12, t, d, 0.28, -0.3, 4.5, 4.5, 0.4)
        f.nota("cello", m, t, d, 0.30, 0.1, 3.0, 4.0, 0.3)
    for t, a, b, d in [(3, 76, 77, 9), (13, 75, 76, 8), (22, 79, 80, 10), (33, 76, 77, 7), (41, 81, 82, 11), (50, 75, 76, 8)]:
        f.nota("violinos_trem", a, t, d, 0.13, -0.5, 3.5, 2.5, 0.6)
        f.nota("violinos_trem", b, t + 0.7, d - 0.7, 0.12, 0.5, 3.5, 2.5, 0.6)
    for t, p in [(10, 0.7), (30, 0.6), (47, 0.75)]:
        f.solta("gongo_risca_2", t, 0.22, rng.uniform(-0.6, 0.6), p, lp=4000, eco=0.8, ent=0.3)
    f.solta("prato_cresce", 24, 0.10, 0.3, 0.7, eco=0.5)
    grava("tensao", f.fecha(2.4, 3500), -19)


def grave_analogico(f0, dur):
    """Baixo de sintetizador sujo, estilo trilha de terror em VHS."""
    t = np.arange(int(dur * SR)) / SR
    x = sum(np.sin(2 * np.pi * f0 * k * t) / k for k in range(1, 14))
    x = np.tanh(x * 2.2) * np.exp(-t * 5.0)
    x[:80] *= np.linspace(0, 1, 80)
    x[-200:] *= np.linspace(1, 0, 200)
    return filtro(x, "lowpass", 900)


def perseguicao():
    """Caçada, 150 bpm, 32 compassos em 4 partes diferentes (51 s). A antiga repetia a cada 4 s."""
    batida = 60 / 150
    comp = batida * 4
    f = Fita(comp * 32)
    baixo = [33, 33, 34, 33, 33, 33, 36, 35]
    for c in range(32):
        parte, t0 = c // 8, c * comp
        r = baixo[c % 8] + (1 if parte == 2 else 0)
        hz = 440 * 2 ** ((r - 69) / 12)
        # Colcheias graves com acentos deslocados: 3+3+2 nas partes 1 e 3, retas nas 2 e 4.
        acento = (0, 3, 6) if parte in (0, 2) else (0, 2, 4, 6)
        for k in range(8):
            t = t0 + k * batida / 2
            forte = k in acento
            f.poe(grave_analogico(hz, 0.24), t, 0.42 if forte else 0.20, 0, 0.05)
            if parte > 0 or k in acento:
                nota = r + 12 + (1 if k == 7 else 0)
                f.nota("cello_spic", nota, t + rng.uniform(0, 0.008), 0.5, 0.55 if forte else 0.28, -0.25, 0.001, 0.15, 0.25)
            if parte == 3 and k % 2:
                f.nota("violinos_spic", 81 + (c + k) % 3, t, 0.35, 0.22, 0.45, 0.001, 0.1, 0.3)
        f.solta(["timpano", "timpano_3"][c % 2], t0, 0.75, 0.1, 0.72, dur=1.4, eco=0.3)
        if parte in (1, 3):
            f.solta("timpano_2", t0 + batida * 2.5, 0.55, -0.1, 0.75, dur=1.0, eco=0.3)
        if c % 4 == 3:
            for k in range(4):
                f.solta("timpano_3", t0 + batida * (3 + k / 4), 0.35 + 0.1 * k, 0, 0.8, dur=0.7, eco=0.25)
    # Cordas agudas em semitons: entram, sobem e somem, nunca iguais.
    for c, d, notas in [(2, 5, (80, 81)), (8, 7, (81, 82, 76)), (16, 4, (84, 85)), (21, 3, (83, 84, 78)), (24, 8, (86, 87, 81))]:
        for j, m in enumerate(notas):
            f.nota("violinos_trem" if j % 2 == 0 else "violino_trem", m, c * comp + 0.05 * j, d * comp, 0.17,
                   (-0.6, 0.6, 0.0)[j], 1.2, 0.6, 0.35)
    for c, m in [(0, 34), (4, 33), (12, 35), (16, 34), (20, 40), (24, 34), (28, 33), (30, 36)]:
        f.nota("tuba", m, c * comp, 1.9, 0.55, 0.15, 0.01, 0.4, 0.4)
        f.nota("tuba", m + 6, c * comp, 1.9, 0.30, -0.15, 0.01, 0.4, 0.4)
    for c in (8, 16, 24):
        f.solta("prato_cresce", c * comp - 4.2, 0.22, 0.2, 1.0, eco=0.3)
        f.solta("gongo_tapa", c * comp, 0.45, 0, 0.8, dur=5, eco=0.3)
    f.solta("gongo_tapa", 0, 0.45, 0, 0.8, dur=5, eco=0.3)
    for t, p in [(6.2, 1.3), (19.5, 1.6), (33.0, 1.2), (44.0, 1.7)]:
        f.solta("gongo_risca", t, 0.35, rng.uniform(-0.7, 0.7), p, eco=0.4)
    grava("perseguicao", f.fecha(1.4, 4500), -15)


def ruido_filtrado(n, tipo, hz):
    """Ruído contínuo que também fecha em círculo (filtrado no domínio da frequência)."""
    esp = np.fft.rfft(rng.standard_normal(n))
    fr = np.fft.rfftfreq(n, 1 / SR)
    if tipo == "marrom":
        esp *= 1 / np.maximum(fr, 25) * (fr > 25) / (1 + (fr / hz) ** 2)
    else:
        esp *= np.exp(-((np.log2(np.maximum(fr, 1) / hz)) ** 2) * 2)
    x = np.fft.irfft(esp, n)
    return x / rms(x)


def lento(n, periodos):
    """Curva 0..1 que sobe e desce devagar, com número inteiro de voltas no loop."""
    t = np.arange(n) / n
    y = sum(np.sin(2 * np.pi * (p * t + rng.random())) for p in periodos)
    return (y - y.min()) / (y.max() - y.min())


def tapete(f, cid, a, b, ganho, hp, lp, tons=(0.96, 1.04)):
    """Cobre a fita inteira com pedaços sorteados de uma gravação, emendados devagar."""
    x = filtro(filtro(clipe(cid), "highpass", hp), "lowpass", lp)
    t, dur, cruz = 0.0, f.n / SR, 2.0
    while t < dur - 0.01:
        d = min(rng.uniform(6.0, 9.0), b - a)
        passo = d - cruz
        if dur - (t + passo) < 3.0:
            passo = dur - t
        p = rng.uniform(*tons)
        ini = rng.uniform(a, max(b - d, a))
        s = x[int(ini * SR):int((ini + d) * SR)]
        n = int((passo + cruz) * SR)
        s = np.interp(np.linspace(0, len(s) - 1, n), np.arange(len(s)), s) if abs(n / len(s) - 1) < 0.25 else esticar(s, n)
        c = int(cruz * SR)
        s = s.copy()
        s[:c] *= np.sin(np.linspace(0, np.pi / 2, c))
        s[-c:] *= np.cos(np.linspace(0, np.pi / 2, c))
        f.poe(s, t, ganho, rng.uniform(-0.5, 0.5), 0)
        t += passo


def ambiencias():
    global peca
    # Noite no mato: gravação feita à noite no Brasil (sapos e grilos), com vento por cima.
    peca = "amb_externo"
    f = Fita(72)
    tapete(f, "370864", 0.3, 20.0, 1.0, 250, 7000)
    v = ruido_filtrado(f.n, "marrom", 350) * (0.25 + 0.75 * lento(f.n, (2, 3, 5)))
    y = f.fecha(1.0)
    y = y / rms(y) + np.outer(v * 0.9, [0.7, 0.7])
    grava("amb_externo", y, -30)
    # Casa: ar parado e, de vez em quando, um sopro de vento lá fora.
    peca = "amb_interno"
    n = 80 * SR
    casa = ruido_filtrado(n, "marrom", 220) * (0.6 + 0.4 * lento(n, (1, 3)))
    ar = ruido_filtrado(n, "faixa", 420) * 0.22 + ruido_filtrado(n, "faixa", 750) * 0.12 * lento(n, (3, 4, 7)) ** 2
    y = np.outer(casa, [0.7, 0.7]) + np.outer(ar, [0.7, 0.6])
    grava("amb_interno", y, -31)
    # Cativeiro: quarto abafado, mais grave e mais perto.
    peca = "amb_cativeiro"
    n = 48 * SR
    y = ruido_filtrado(n, "marrom", 160) * (0.75 + 0.25 * lento(n, (1, 2))) + 0.25 * ruido_filtrado(n, "faixa", 260)
    f = Fita(48)
    f.solta("gongo_rufo", 14, 0.5, 0, 0.45, dur=12, lp=220, eco=0.6, ent=5, sai=6)
    grava("amb_cativeiro", np.outer(y, [0.7, 0.7]) + f.fecha(2.5, 600) * 2.0, -20)


def sustos():
    global peca
    # "susto": ataque de cordas em semitons com pancada.
    peca = "susto"
    f = Fita(4.2)
    for j, m in enumerate((81, 82, 87, 76)):
        f.nota("violinos_trem", m, 0.0, 2.4, 0.45, (-0.6, 0.6, 0.1, -0.2)[j], 0.004, 1.6, 0.5)
    f.nota("cello_trem", 45, 0.0, 2.2, 0.5, 0, 0.004, 1.5, 0.4)
    f.nota("cello_trem", 46, 0.0, 2.2, 0.5, 0.2, 0.004, 1.5, 0.4)
    f.solta("timpano_3", 0, 1.0, 0, 0.7, dur=1.8, eco=0.4)
    f.solta("gongo_tapa", 0, 0.6, 0, 1.1, dur=1.8, eco=0.4)
    grava("susto", f.fecha(1.2, 5000), -13, ogg=False)
    # "jumpscare": grito humano real mais grave, cordas, gongo e pancada, tudo estourado.
    peca = "jumpscare"
    f = Fita(4.0)
    f.solta("169628", 0.0, 1.4, 0.0, 0.85, dur=2.4, eco=0.35, sai=0.9)
    f.solta("395736", 0.02, 0.8, 0.2, 0.9, dur=2.0, eco=0.35, sai=0.9)
    for j, m in enumerate((86, 87, 92)):
        f.nota("violinos_trem", m, 0.0, 2.2, 0.22, (-0.6, 0.6, 0)[j], 0.003, 1.2, 0.3)
    f.solta("gongo_tapa", 0, 0.5, 0, 1.0, dur=2.0, eco=0.3)
    f.solta("timpano_3", 0, 0.9, 0, 0.6, dur=1.6, eco=0.3)
    y = f.fecha(0.9, 5000)
    y = np.tanh(y / np.abs(y).max() * 5.0)
    y[-SR:] *= np.linspace(1, 0, SR)[:, None]
    grava("jumpscare", y[:int(3.2 * SR)] * np.minimum(1, np.linspace(6.4, 0, int(3.2 * SR)))[:, None], -7, ogg=False)


if __name__ == "__main__":
    CLIPES = sys.argv[1]
    os.makedirs(SAIDA, exist_ok=True)
    for fn in (musica_menu, musica, tensao, perseguicao):
        peca = fn.__name__
        fn()
    ambiencias()
    sustos()
    meta = json.load(open(sys.argv[2], encoding="utf-8"))
    with open(os.path.join(AQUI, "creditos_musica.txt"), "w", encoding="utf-8") as arq:
        for cid in sorted(usados, key=int):
            assert "publicdomain/zero" in meta[cid]["license"], cid
            arq.write(f"{cid} | {meta[cid]['uploader']} | {meta[cid]['title']} | {', '.join(sorted(usados[cid]))}\n")
