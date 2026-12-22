#!/usr/bin/env python3
"""Pinta as texturas do jogo (assets/tex/*.png). Rodar da raiz: python3 tools/gen_tex.py

Estilo: PS1. Resolução baixa, cor quantizada com dithering, mas cada superfície DESENHADA
(tábuas com prego e nó, reboco rachado mostrando tijolo, barra pintada na parede) em vez
de só ruído. Tudo repete sem emenda na horizontal; as de parede têm a altura de um andar.
"""
import os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "tex")
rng = np.random.default_rng(1998)


# --- ferramentas --------------------------------------------------------------------------

def noise(h, w, sy, sx=None, seed=None):
    """Ruído suave e periódico 0..1. sy/sx = tamanho das manchas em pixels."""
    sx = sx or sy
    r = np.random.default_rng(seed) if seed is not None else rng
    f = np.fft.rfft2(r.standard_normal((h, w)))
    ky = np.fft.fftfreq(h)[:, None] * sy
    kx = np.fft.rfftfreq(w)[None, :] * sx
    f *= np.exp(-(ky ** 2 + kx ** 2) * 6.0)
    f[0, 0] = 0
    a = np.fft.irfft2(f, (h, w))
    a = a / (a.std() + 1e-9)
    return np.clip(a * 0.2 + 0.5, 0, 1)


def fbm(h, w, s, sx=None):
    sx = sx or s
    return (noise(h, w, s, sx) * 0.5 + noise(h, w, s / 2.5, sx / 2.5) * 0.3 + noise(h, w, s / 6, sx / 6) * 0.2)


def ramp(v, *cols):
    """Mapeia 0..1 para uma sequência de cores."""
    v = np.clip(v, 0, 1)
    xs = np.linspace(0, 1, len(cols))
    c = np.array(cols, float)
    return np.stack([np.interp(v, xs, c[:, i]) for i in range(3)], -1)


def mix(a, b, m):
    m = np.clip(m, 0, 1)[..., None]
    return a * (1 - m) + np.array(b, float) * m


def dark(a, m):
    return a * (1 - np.clip(m, 0, 1))[..., None]


def step(v, a, b):
    t = np.clip((v - a) / (b - a + 1e-9), 0, 1)
    return t * t * (3 - 2 * t)


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0 - 0.47


def save(name, rgb, a=None, levels=40):
    h, w = rgb.shape[:2]
    d = np.tile(BAYER, (h // 4 + 1, w // 4 + 1))[:h, :w, None]
    q = np.clip(np.floor(rgb * levels + d + 0.5) / levels, 0, 1)
    im = (q * 255).astype(np.uint8)
    if a is not None:
        im = np.dstack([im, (np.clip(a, 0, 1) * 255).astype(np.uint8)])
    Image.fromarray(im).save(os.path.join(OUT, name + ".png"))


def cracks(h, w, n, length, width=1, branch=0.25):
    """Rachaduras: passeios aleatórios que descem, com ramos. Máscara 0..1."""
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)

    def walk(x, y, ang, ln, depth):
        for _ in range(int(ln)):
            nx, ny = x + np.cos(ang) * 3, y + np.sin(ang) * 3
            for ox in (-w, 0, w):
                d.line([x + ox, y, nx + ox, ny], fill=255, width=width)
            x, y = nx, ny
            ang += rng.normal(0, 0.45)
            if depth < 2 and rng.random() < branch * 0.3:
                walk(x, y, ang + rng.choice([-1, 1]) * rng.uniform(0.5, 1.1), ln * 0.5, depth + 1)
    for _ in range(n):
        walk(rng.uniform(0, w), rng.uniform(0, h * 0.7), rng.uniform(0.6, 2.5), length * rng.uniform(0.5, 1.2), 0)
    return np.asarray(im) / 255.0


def drips(h, w, n, top=0, maxlen=0.7):
    """Escorridos de umidade descendo do topo."""
    m = np.zeros((h, w))
    ys = np.arange(h)[:, None]
    for _ in range(n):
        x = rng.uniform(0, w)
        ln = h * rng.uniform(0.15, maxlen)
        wd = rng.uniform(1.0, 4.5)
        dx = np.abs((np.arange(w) - x + w / 2) % w - w / 2)[None, :]
        prof = np.clip(1 - dx / wd, 0, 1) * np.clip(1 - (ys - top) / ln, 0, 1) * (ys >= top)
        m = np.maximum(m, prof * rng.uniform(0.4, 1.0))
    return m


def bricks(h, w, bw, bh, a, b, mortar, gap=1):
    y, x = np.mgrid[0:h, 0:w]
    row = y // bh
    xo = (x + (row % 2) * (bw // 2)) % w
    ci = xo // bw
    tone = np.random.default_rng(7).random((h // bh + 2, w // bw + 2))[row, ci]
    v = tone * 0.6 + fbm(h, w, 10) * 0.6 - 0.1
    c = ramp(v, a, b)
    lx, ly = xo % bw, y % bh
    c = np.where((ly == gap)[..., None], c * 1.18, c)
    c = np.where((ly == bh - 1)[..., None], c * 0.72, c)
    joint = (lx < gap) | (ly < gap)
    return np.where(joint[..., None], np.array(mortar) * (0.7 + 0.5 * noise(h, w, 4))[..., None], c)


def planks(h, w, n, base, seams=True, joints=False, nails=True, rough=0.5, seed=3):
    """Tábuas em pé (veio na vertical). n tábuas na largura."""
    r = np.random.default_rng(seed)
    out = np.zeros((h, w, 3))
    pw = w / n
    for i in range(n):
        x0, x1 = int(round(i * pw)), int(round((i + 1) * pw))
        cw = x1 - x0
        tone = r.uniform(0.75, 1.15)
        g = noise(h, w, 60, 1.6, seed * 100 + i)[:, :cw]
        g2 = noise(h, w, 25, 3.5, seed * 100 + i + 50)[:, :cw]
        # Veio ondulado: a coluna de ruído é deslocada pela onda; nós desviam o veio.
        yy, xx = np.mgrid[0:h, 0:cw]
        warp = 0.0
        for _ in range(r.integers(0, 2 + (cw > 14))):
            ky, kx = r.uniform(0, h), r.uniform(cw * 0.25, cw * 0.75)
            dy = (yy - ky + h / 2) % h - h / 2
            dd = np.sqrt((dy / 2.2) ** 2 + (xx - kx) ** 2)
            warp = warp + np.exp(-(dd / 3.2) ** 2)
        v = g * 0.55 + g2 * 0.45 + (np.sin(xx * 1.7 + g2 * 9) * 0.05)
        c = ramp(v * 1.5 - 0.25, *base) * tone
        c = dark(c, np.clip(warp, 0, 1) * 0.65)
        if joints:  # emenda de topo em alturas diferentes
            jy = int(r.uniform(0, h))
            c[jy % h] *= 0.3
            c[(jy + 1) % h] *= 1.15
            if nails:
                for q in (-4, 5):
                    for nx in (2, cw - 4):
                        c[(jy + q) % h, nx:nx + 2] *= 0.35
        elif nails:
            for ny in (int(h * 0.08), int(h * 0.92)):
                for nx in (int(cw * 0.25), int(cw * 0.75)):
                    c[ny:ny + 2, nx:nx + 2] *= 0.3
        if seams:
            c[:, 0] *= 0.22
            if cw > 6:
                c[:, 1] *= 0.7
                c[:, -1] *= 0.6
                c[:, 2] *= 1.12
        out[:, x0:x1] = c
    return out


def blob_alpha(s, r0, rough, seed, drops=0):
    """Mancha irregular: raio perturbado por ruído angular + respingos soltos."""
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:s, 0:s] - s / 2 + 0.5
    ang = np.arctan2(y, x)
    rad = np.hypot(x, y)
    edge = np.zeros_like(rad)
    for k in range(2, 11):
        edge += r.normal(0, 1) * np.cos(k * ang + r.uniform(0, 6.28)) / k ** 0.7
    a = (rad < s * r0 * (1 + rough * edge * 0.3)).astype(float)
    for _ in range(drops):
        t = r.uniform(0, 6.28)
        d = s * r.uniform(r0 * 1.0, 0.47)
        q = r.uniform(0.6, 3.0) * (1.2 - d / s)
        a = np.maximum(a, (np.hypot(x - np.cos(t) * d, y - np.sin(t) * d) < q))
    return a


# --- paredes (256 px = um andar de altura, topo da imagem = teto) -----------------------------

def reboco(h, w):
    n = fbm(h, w, 60)
    c = ramp(n, (0.34, 0.30, 0.23), (0.50, 0.46, 0.37), (0.58, 0.55, 0.46))
    c *= (0.93 + 0.14 * noise(h, w, 3))[..., None]
    return c


def falha(c, h, w, thr, seed):
    """Reboco caído: borda iluminada em cima, sombra embaixo e tijolo aparecendo."""
    m = noise(h, w, 34, 40, seed) * 0.75 + noise(h, w, 8, None, seed + 1) * 0.25
    y = np.arange(h)[:, None] / h
    m = m - 0.10 * np.abs(y - 0.42)
    hole = m > thr
    br = bricks(h, w, 32, 11, (0.27, 0.12, 0.07), (0.42, 0.21, 0.13), (0.30, 0.26, 0.21), 2) * 0.85
    br = np.where(np.roll(~hole, 2, 0)[..., None], br * 0.45, br)      # sombra da borda de cima
    rim = (m > thr - 0.022) & ~hole
    c = np.where(rim[..., None], c * 1.18 + 0.03, c)
    return np.where(hole[..., None], br, c)


def t_reboco_sujo():
    h = w = 256
    c = reboco(h, w)
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    # Barra pintada a óleo até ~1,1 m, azul-esverdeada desbotada, com filete escuro.
    top = 0.635
    lascado = fbm(h, w, 14)
    barra = ramp(fbm(h, w, 50), (0.12, 0.20, 0.20), (0.19, 0.29, 0.28), (0.25, 0.36, 0.33))
    m = (y > top) & (lascado < 0.60)
    c = np.where(m[..., None], barra, c)
    fil = (y > top - 0.012) & (y < top + 0.006) & (lascado < 0.63)
    c = np.where(fil[..., None], np.array([0.17, 0.09, 0.07]), c)
    c = falha(c, h, w, 0.715, 41)
    c = dark(c, cracks(h, w, 5, 26) * 0.55)
    c = dark(c, drips(h, w, 16) * 0.42)
    c = mix(c, (0.10, 0.10, 0.06), step(y, 0.90, 1.0) * (0.35 + 0.5 * fbm(h, w, 18)))   # mofo subindo do rodapé
    c = dark(c, step(1 - y, 0.90, 1.0) * 0.45)                                        # fuligem no teto
    save("reboco_sujo", c)
    # Versão lisa (sem barra) para muretas, lajes e remendos.
    c = dark(reboco(128, 128), step(fbm(128, 128, 26), 0.56, 0.74) * 0.45)
    save("reboco_liso", dark(c, cracks(128, 128, 3, 14) * 0.5))


def t_parede():
    h = w = 256
    n = fbm(h, w, 60)
    c = ramp(n, (0.44, 0.41, 0.34), (0.60, 0.57, 0.49), (0.68, 0.66, 0.58))
    c *= (0.94 + 0.12 * noise(h, w, 3))[..., None]
    y = np.arange(h)[:, None] / h * np.ones((1, w))
    c = falha(c, h, w, 0.69, 77)
    c = dark(c, cracks(h, w, 4, 30) * 0.5)
    c = dark(c, drips(h, w, 10) * 0.35)
    c = mix(c, (0.26, 0.15, 0.09), step(y, 0.82, 1.0) * (0.25 + 0.6 * fbm(h, w, 16)))  # respingo de terra vermelha
    save("parede", c)


def t_papel():
    h = w = 256
    y, x = np.mgrid[0:h, 0:w]
    fundo = ramp(fbm(h, w, 70), (0.27, 0.23, 0.14), (0.38, 0.33, 0.21), (0.44, 0.39, 0.26))
    listra = ((x // 16) % 2 == 0)
    fundo = np.where(listra[..., None], fundo * 0.86, fundo)
    # Damasco: medalhão desenhado uma vez (32x44) e carimbado em xadrez.
    im = Image.new("L", (32, 44), 0)
    d = ImageDraw.Draw(im)
    d.ellipse([11, 12, 20, 29], outline=255)
    d.ellipse([14, 16, 17, 24], fill=255)
    for s in (-1, 1):
        d.arc([15.5 + s * 9 - 6, 6, 15.5 + s * 9 + 6, 20], 200 if s > 0 else 270, 340 if s < 0 else 270 + 90, fill=255)
        d.line([15.5 + s * 5, 28, 15.5 + s * 10, 24], fill=255)
        d.line([15.5 + s * 4, 31, 15.5 + s * 9, 33], fill=255)
        d.point([15.5 + s * 12, 21], fill=255)
    d.line([15, 30, 15, 39], fill=255); d.line([16, 30, 16, 39], fill=255)
    d.line([15, 4, 15, 11], fill=255)
    d.polygon([(15, 2), (12, 7), (15, 11), (19, 7)], fill=255)
    med = np.asarray(im) / 255.0
    pat = np.zeros((h, w))
    for j in range(-1, 12):
        for i in range(8):
            yy, xx = j * 22, i * 32 + (16 if j % 2 else 0)
            if j % 2 == 0 and i % 1 == 0 or True:
                for k in range(44):
                    if 0 <= yy + k < h:
                        pat[yy + k, (xx + np.arange(32)) % w] = np.maximum(pat[yy + k, (xx + np.arange(32)) % w], med[k])
    c = mix(fundo, (0.30, 0.13, 0.10), pat * (0.45 + 0.4 * noise(h, w, 12)))
    # Papel rasgado (mostra o reboco), com a beirada clara enrolada.
    r = noise(h, w, 40, 16, 91) * 0.7 + noise(h, w, 9, 5, 92) * 0.3
    ras = r > 0.665
    reb = reboco(h, w) * 0.72
    c = np.where(((r > 0.645) & ~ras)[..., None], c * 0.6 + np.array([0.24, 0.22, 0.17]), c)
    c = np.where(ras[..., None], np.where(np.roll(~ras, 2, 0)[..., None], reb * 0.55, reb), c)
    c = dark(c, drips(h, w, 15, 0, 0.55) * 0.5)
    c = mix(c, (0.17, 0.12, 0.06), step(fbm(h, w, 46), 0.56, 0.72) * 0.55)       # manchas de umidade
    # Lambri de madeira embaixo (~0,95 m) com régua, painéis e rodapé.
    top = 174
    lam = planks(h, w, 16, [(0.10, 0.055, 0.03), (0.19, 0.11, 0.06), (0.26, 0.16, 0.09)], nails=False, seed=11)
    lam = lam * np.where(((x % 64) < 5) | ((x % 64) > 59), 1.25, 1.0)[..., None]
    lam = np.where((((x % 64) == 5) | ((x % 64) == 59))[..., None], lam * 0.4, lam)
    c = np.where((y >= top)[..., None], lam, c)
    faixa = planks(h, w, 1, [(0.13, 0.07, 0.04), (0.25, 0.15, 0.08), (0.30, 0.19, 0.11)], seams=False, nails=False, seed=12)
    fx = np.transpose(faixa[:, :, :], (1, 0, 2))
    for a, b in ((top, top + 9), (h - 20, h)):
        c[a:b] = fx[a:b]
        c[a] = c[a] * 1.5
        c[b - 1] *= 0.35
        if a > 0 and a != h - 20:
            c[b:b + 3] *= 0.5
    c[top - 3:top] *= 0.6
    c[:8] = fx[:8] * 0.9
    c[8:12] *= 0.4
    c = dark(c, step(y / h, 0.93, 1.0) * 0.4)
    save("papel_parede", c)


def t_azulejo():
    h = w = 256
    y, x = np.mgrid[0:h, 0:w]
    s = 16
    tone = np.random.default_rng(5).random((h // s, w // s))[y // s, x // s]
    c = ramp(tone * 0.5 + fbm(h, w, 40) * 0.5, (0.40, 0.40, 0.33), (0.52, 0.52, 0.45), (0.58, 0.59, 0.53))
    lx, ly = x % s, y % s
    c = np.where(((lx == 1) | (ly == 1))[..., None], c * 1.15, c)
    c = np.where(((lx == s - 1) | (ly == s - 1))[..., None], c * 0.8, c)
    # Faixa decorada azul (azulejo português) na linha de 1,5 m.
    f0 = 112
    fa = (y >= f0) & (y < f0 + s)
    q = np.abs(lx - 7.5) + np.abs(ly - 7.5)
    des = ((q > 5) & (q < 7)) | (q < 2.5) | ((np.abs(lx - 7.5) > 6) & (np.abs(ly - 7.5) > 6))
    c = np.where((fa & des)[..., None], np.array([0.13, 0.20, 0.34]), c)
    # Azulejos caídos (cimento com marcas) e trincados.
    r = np.random.default_rng(17)
    for _ in range(9):
        i, j = r.integers(0, 16), r.integers(8, 16)
        cim = ramp(noise(s, s, 5, None, int(r.integers(9999))), (0.17, 0.15, 0.12), (0.28, 0.25, 0.20))
        c[j * s:(j + 1) * s, i * s:(i + 1) * s] = cim
        c[j * s:j * s + 2, i * s:(i + 1) * s] *= 0.5
    c = np.where(((lx == 0) | (ly == 0))[..., None], np.array([0.13, 0.12, 0.09]), c)
    # Acima de 1,65 m: pintura velha.
    cima = y < 104
    pint = ramp(fbm(h, w, 50), (0.31, 0.32, 0.26), (0.44, 0.45, 0.37))
    pint = dark(pint, step(fbm(h, w, 22), 0.58, 0.7) * 0.5)
    c = np.where(cima[..., None], pint, c)
    c[102:104] *= 0.45
    c = mix(c, (0.23, 0.15, 0.06), drips(h, w, 14, 30, 0.8) * 0.65)     # ferrugem escorrendo
    c = mix(c, (0.08, 0.09, 0.05), step(y / h, 0.80, 1.0) * fbm(h, w, 12) * 1.1)
    c = dark(c, cracks(h, w, 3, 20) * 0.6)
    save("azulejo", c)


# --- pisos e forro --------------------------------------------------------------------------

def t_ladrilho():
    """Ladrilho hidráulico: 2 desenhos em xadrez, gasto nos lugares de passagem."""
    h = w = 128
    y, x = np.mgrid[0:h, 0:w]
    s = 32
    lx, ly = x % s - 15.5, y % s - 15.5
    par = ((x // s + y // s) % 2 == 0)
    q = np.abs(lx) + np.abs(ly)
    r = np.hypot(lx, ly)
    ang = np.arctan2(ly, lx)
    c = np.ones((h, w, 3)) * np.array([0.40, 0.37, 0.29])
    est = r < 9 + 4 * np.cos(ang * 4)
    canto = np.hypot(np.abs(lx) - 15.5, np.abs(ly) - 15.5) < 7
    c = np.where((est & par)[..., None], np.array([0.27, 0.10, 0.08]), c)
    c = np.where(((r < 4) & par)[..., None], np.array([0.42, 0.38, 0.28]), c)
    c = np.where(((q < 15) & ~par)[..., None], np.array([0.15, 0.17, 0.17]), c)
    c = np.where(((q < 9) & ~par)[..., None], np.array([0.38, 0.35, 0.27]), c)
    c = np.where(((q < 4) & ~par)[..., None], np.array([0.27, 0.10, 0.08]), c)
    c = np.where(canto[..., None], np.array([0.15, 0.17, 0.17]), c)
    c = np.where(((x % s == 0) | (y % s == 0))[..., None], np.array([0.09, 0.08, 0.06]), c)
    g = fbm(h, w, 34)
    c = mix(c, (0.26, 0.22, 0.16), step(g, 0.5, 0.75) * 0.6)
    c = mix(c, (0.08, 0.06, 0.04), step(fbm(h, w, 20), 0.55, 0.75) * 0.75)
    c *= (0.85 + 0.25 * noise(h, w, 2.5))[..., None]
    c = dark(c, cracks(h, w, 3, 14) * 0.6)
    save("ladrilho", c)


def t_piso():
    h = w = 128
    c = planks(h, w, 8, [(0.12, 0.07, 0.04), (0.23, 0.145, 0.085), (0.32, 0.21, 0.12)], joints=True, seed=21)
    c = mix(c, (0.06, 0.045, 0.03), step(fbm(h, w, 34), 0.52, 0.74) * 0.75)
    c = np.where((noise(h, w, 30, 1.2) > 0.86)[..., None], c * 1.35, c)   # arranhões
    save("piso_sujo", c)


def t_forro():
    """Forro saia-e-camisa: tábuas alternadas em dois níveis, pintura saindo, goteira."""
    h = w = 128
    c = planks(h, w, 8, [(0.17, 0.14, 0.10), (0.27, 0.235, 0.17), (0.34, 0.30, 0.22)], seed=31)
    x = np.arange(w) // 16
    c *= np.where(x % 2 == 0, 0.72, 1.0)[None, :, None]
    m = fbm(h, w, 40)
    c = mix(c, (0.14, 0.085, 0.045), step(m, 0.55, 0.62) * 0.6)
    c = mix(c, (0.09, 0.06, 0.035), (np.abs(m - 0.585) < 0.012) * 0.7)     # borda da mancha de goteira
    save("forro", c)


def t_cimento():
    h = w = 128
    c = ramp(fbm(h, w, 40), (0.10, 0.09, 0.08), (0.17, 0.155, 0.135), (0.23, 0.21, 0.18))
    c *= (0.85 + 0.3 * noise(h, w, 2))[..., None]
    c = mix(c, (0.05, 0.045, 0.035), step(fbm(h, w, 24), 0.56, 0.7) * 0.7)
    c = dark(c, cracks(h, w, 5, 16) * 0.65)
    save("chao_porao", c)


# --- madeira ----------------------------------------------------------------------------------

def t_madeiras():
    m = [(0.17, 0.10, 0.055), (0.30, 0.19, 0.105), (0.40, 0.27, 0.15)]
    t = [(0.07, 0.045, 0.028), (0.15, 0.095, 0.06), (0.22, 0.145, 0.09)]
    c = planks(128, 128, 8, m, seed=51)
    save("madeira", dark(c, step(fbm(128, 128, 30), 0.58, 0.78) * 0.5))
    c = planks(128, 128, 8, t, seed=52)
    save("tabua_escura", dark(c, step(fbm(128, 128, 30), 0.58, 0.78) * 0.5))
    for nm, b, sd in (("madeira_lisa", m, 53), ("tabua_lisa", t, 54)):
        c = planks(128, 128, 2, b, seams=False, nails=False, seed=sd)
        # Desgaste: riscos claros e manchas de mão/gordura.
        c = np.where((noise(128, 128, 22, 1.2) > 0.88)[..., None], c * 1.4, c)
        c = dark(c, step(fbm(128, 128, 26), 0.56, 0.75) * 0.45)
        save(nm, c)


def t_porta():
    """Porta almofadada de fazenda: tinta a óleo descascando em cima da madeira."""
    h, w = 192, 80
    mad = planks(h, w, 2, [(0.10, 0.06, 0.035), (0.21, 0.13, 0.075), (0.30, 0.19, 0.11)], seams=False, nails=False, seed=61)
    tinta = ramp(fbm(h, w, 50, 20), (0.17, 0.15, 0.10), (0.27, 0.24, 0.165), (0.33, 0.295, 0.21))
    y, x = np.mgrid[0:h, 0:w]
    base = y / h
    solta = noise(h, w, 14, 5) * 0.6 + noise(h, w, 40, 12) * 0.4 + 0.22 * step(base, 0.72, 1.0) + 0.10 * g_mao(x, y)
    c = np.where((solta > 0.56)[..., None], mad, tinta)
    c = np.where(((solta > 0.545) & (solta <= 0.56))[..., None], c * 1.3, c)
    for (x0, y0, x1, y1) in ((10, 10, 36, 78), (44, 10, 70, 78), (10, 92, 36, 180), (44, 92, 70, 180)):
        c[y0:y1, x0:x0 + 2] *= 0.35; c[y0:y0 + 2, x0:x1] *= 0.35          # rebaixo: sombra em cima/esquerda
        c[y0:y1, x1 - 2:x1] *= 1.45; c[y1 - 2:y1, x0:x1] *= 1.45          # luz embaixo/direita
        c[y0 + 7:y0 + 8, x0 + 6:x1 - 6] *= 1.35; c[y1 - 8:y1 - 7, x0 + 6:x1 - 6] *= 0.5
        c[y0 + 7:y1 - 7, x0 + 6:x0 + 7] *= 1.3; c[y0 + 7:y1 - 7, x1 - 7:x1 - 6] *= 0.5
    c = mix(c, (0.06, 0.045, 0.03), step(base, 0.86, 1.0) * 0.7)
    for k in range(4):                                                     # arranhões de unha
        xx = 47 + k * 4
        for j in range(30):
            c[104 + j + k, (xx + j // 9) % w] = (0.33, 0.23, 0.14)
    save("porta", c)


def g_mao(x, y):
    return np.exp(-(((x - 72) / 14) ** 2 + ((y - 108) / 22) ** 2))


# --- pedra, tijolo, telha, metal ----------------------------------------------------------------

def t_pedra():
    h = w = 128
    r = np.random.default_rng(8)
    ny, nx = 7, 5
    pts, tone = [], []
    for j in range(ny):
        for i in range(nx):
            pts.append(((j + 0.5 + r.uniform(-0.22, 0.22)) * h / ny, (i + 0.5 * (j % 2) + r.uniform(-0.2, 0.2)) * w / nx % w))
            tone.append(r.uniform(0.2, 0.95))
    y, x = np.mgrid[0:h, 0:w]
    ds = []
    for (py, px) in pts:
        dy = np.abs((y - py + h / 2) % h - h / 2) * 1.35
        dx = np.abs((x - px + w / 2) % w - w / 2)
        ds.append((np.hypot(dy, dx)))
    ds = np.stack(ds) + (noise(h, w, 9) * 7)[None]
    o = np.sort(ds, 0)
    k = np.argmin(ds, 0)
    edge = o[1] - o[0]
    c = ramp(np.array(tone)[k] * 0.6 + fbm(h, w, 14) * 0.5 - 0.05, (0.17, 0.165, 0.15), (0.33, 0.32, 0.29), (0.45, 0.44, 0.40))
    lit = np.clip((np.roll(edge, -2, 0) - np.roll(edge, 2, 0)) * 0.03, -0.3, 0.3)
    c = c * (1 + lit)[..., None]
    c = np.where((edge < 2.6)[..., None], np.array([0.10, 0.09, 0.075]) * (0.7 + 0.6 * noise(h, w, 4))[..., None], c)
    c = mix(c, (0.09, 0.115, 0.06), step(fbm(h, w, 30), 0.56, 0.72) * 0.6)    # limo
    save("pedra", c)


def t_tijolo():
    h = w = 128
    c = bricks(h, w, 32, 16, (0.27, 0.11, 0.065), (0.46, 0.21, 0.13), (0.27, 0.24, 0.19), 2)
    c = mix(c, (0.07, 0.05, 0.04), step(fbm(h, w, 30), 0.55, 0.75) * 0.6)
    c = dark(c, cracks(h, w, 3, 14) * 0.5)
    save("tijolo", c)


def t_telha():
    """Telha colonial: fileiras de canas arredondadas com a ponta sombreada."""
    h = w = 128
    y, x = np.mgrid[0:h, 0:w]
    row = y // 32
    xx = (x + (row % 2) * 8) % 16
    v = np.sin((xx + 0.5) / 16 * np.pi)
    tone = np.random.default_rng(2).random((4, 9))[row, ((x + (row % 2) * 8) // 16) % 8]
    c = ramp(v * 0.6 + tone * 0.35 + noise(h, w, 5) * 0.2 - 0.1, (0.10, 0.045, 0.03), (0.32, 0.14, 0.08), (0.48, 0.24, 0.14))
    ly = y % 32
    c = c * (1.1 - 0.35 * (ly / 32))[..., None]
    c = np.where((ly > 28 + 2 * (1 - v))[..., None], c * 0.3, c)
    c = mix(c, (0.09, 0.10, 0.055), step(fbm(h, w, 26), 0.54, 0.7) * 0.7)
    save("telha", c)


def t_metais():
    h = w = 128
    # Zinco ondulado enferrujado.
    x = np.arange(w)[None, :] * np.ones((h, 1))
    onda = 0.75 + 0.35 * np.sin(x / 8 * 2 * np.pi)
    f = fbm(h, w, 40, 20)
    c = ramp(f * 1.6 - 0.35, (0.13, 0.06, 0.035), (0.33, 0.165, 0.08), (0.40, 0.25, 0.14), (0.36, 0.36, 0.34))
    c = c * onda[..., None]
    c = dark(c, drips(h, w, 12, 0, 0.9) * 0.4)
    save("ferrugem", c)
    # Metal pintável (é tingido no jogo: fica cinza neutro, só com riscos e pontos de ferrugem).
    c = ramp(fbm(h, w, 50) * 0.7 + noise(h, w, 2, 30) * 0.3, (0.27, 0.28, 0.285), (0.34, 0.35, 0.355), (0.40, 0.41, 0.41))
    c = np.where((noise(h, w, 1.2, 26) > 0.9)[..., None], c * 1.25, c)
    ox = fbm(h, w, 18)
    c = mix(c, (0.24, 0.13, 0.07), step(ox, 0.66, 0.74) * 0.8)
    c = dark(c, (np.abs(ox - 0.655) < 0.01) * 0.35)
    save("metal", c)


# --- orgânicos ------------------------------------------------------------------------------------

def t_solo():
    h = w = 128
    c = ramp(fbm(h, w, 40), (0.11, 0.065, 0.035), (0.21, 0.13, 0.075), (0.30, 0.19, 0.11))
    c *= (0.8 + 0.4 * noise(h, w, 2))[..., None]
    ped = noise(h, w, 4)
    c = np.where((ped > 0.86)[..., None], np.array([0.34, 0.29, 0.23]), c)
    c = np.where((np.roll(ped > 0.86, 1, 0) & (ped <= 0.86))[..., None], c * 0.5, c)
    save("terra", c)
    c = ramp(fbm(h, w, 30), (0.06, 0.042, 0.026), (0.12, 0.085, 0.052), (0.18, 0.135, 0.085))
    save("lama", c * (0.85 + 0.3 * noise(h, w, 3))[..., None])
    # Grama: lâminas curtas em tons secos, com falhas de terra.
    c = ramp(fbm(h, w, 40), (0.07, 0.09, 0.035), (0.13, 0.155, 0.06), (0.21, 0.215, 0.085))
    lam = noise(h, w, 7, 1.3)
    c *= (0.6 + 0.8 * lam)[..., None]
    c = mix(c, (0.17, 0.115, 0.065), step(fbm(h, w, 26), 0.60, 0.70) * 0.8)
    save("grama", c)
    c = ramp(noise(h, w, 2.2) * 0.6 + fbm(h, w, 40) * 0.4, (0.06, 0.06, 0.065), (0.11, 0.11, 0.115), (0.18, 0.18, 0.175))
    c = dark(c, cracks(h, w, 5, 22) * 0.6)
    c = mix(c, (0.045, 0.045, 0.05), step(fbm(h, w, 36), 0.6, 0.63) * 0.7)  # remendo
    save("asfalto", c)
    c = ramp(noise(h, w, 1.3, 14) * 1.4 - 0.2, (0.20, 0.16, 0.06), (0.42, 0.35, 0.15), (0.58, 0.50, 0.25))
    save("palha", dark(c, (np.arange(h) % 32 < 2)[:, None] * np.ones((1, w)) * 0.5))


def t_pano():
    h = w = 64
    y, x = np.mgrid[0:h, 0:w]
    c = ramp(fbm(h, w, 34) * 0.8 + 0.1, (0.17, 0.17, 0.19), (0.26, 0.26, 0.29), (0.33, 0.33, 0.36))
    c *= np.where((x + y) % 2 == 0, 1.06, 0.92)[..., None]
    c *= (0.82 + 0.36 * noise(h, w, 40, 7))[..., None]                       # dobras
    c = dark(c, step(fbm(h, w, 16), 0.60, 0.72) * 0.45)
    save("pano", c)


def t_pele():
    """Couro humano seco: rugas finas na vertical, veias, manchas escuras."""
    h = w = 128
    v = noise(h, w, 26, 2.2) * 0.5 + fbm(h, w, 26) * 0.5
    c = ramp(v * 1.3 - 0.15, (0.085, 0.06, 0.042), (0.21, 0.165, 0.115), (0.31, 0.26, 0.19))
    c = dark(c, cracks(h, w, 7, 22, 1, 0.8) * 0.45)
    c = mix(c, (0.07, 0.035, 0.03), step(fbm(h, w, 20), 0.60, 0.74) * 0.75)
    c = np.where((noise(h, w, 3) > 0.9)[..., None], c * 1.3, c)
    save("pele", c)


# --- recortes (alpha) --------------------------------------------------------------------------------

def t_plantas():
    im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(4)

    def folha(x, y, ang, ln, wd, col):
        p, q = [], []
        for t in np.linspace(0, 1, 9):
            a = ang + t * t * 1.5 * np.sign(np.cos(ang))
            px = x + np.cos(ang) * ln * t
            py = y + np.sin(ang) * ln * t + ln * 0.55 * t * t
            k = wd * np.sin(np.pi * min(t + 0.12, 1.0))
            p.append((px, py - k)); q.append((px, py + k))
        d.polygon(p + q[::-1], fill=col + (255,))
        d.line([(a_[0], (a_[1] + b_[1]) / 2) for a_, b_ in zip(p, q)], fill=tuple(int(c * 1.35) for c in col) + (255,))
    for px in (22, 64, 105):
        top = r.integers(12, 26)
        d.line([px, 127, px + r.integers(-3, 4), top], fill=(74, 72, 30, 255), width=4)
        d.line([px - 1, 127, px - 1, top], fill=(104, 98, 44, 255), width=1)
        for k in range(9):
            y = top + 8 + k * 11
            s = 1 if k % 2 else -1
            seco = r.random() < 0.45
            col = (92, 78, 36) if seco else (44 + int(r.integers(0, 18)), 58 + int(r.integers(0, 16)), 22)
            folha(px, y, -0.75 if s > 0 else np.pi + 0.75, r.uniform(24, 36), 2.6, col)
        for k in range(-2, 3):
            d.line([px, top, px + k * 4, top - 12 + abs(k) * 2], fill=(126, 108, 58, 255), width=1)
        ey = top + r.integers(38, 52)
        d.ellipse([px + 2, ey, px + 9, ey + 19], fill=(112, 100, 48, 255))
        d.line([px + 6, ey, px + 9, ey - 6], fill=(70, 40, 20, 255))
    im.save(os.path.join(OUT, "milho.png"))

    # Galhada: copa rala com galhos à mostra.
    im = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def galho(x, y, a, ln, wd):
        nx, ny = x + np.cos(a) * ln, y + np.sin(a) * ln
        d.line([x, y, nx, ny], fill=(30, 23, 16, 255), width=max(1, int(wd)))
        if ln > 7:
            for s in (-1, 1):
                galho(nx, ny, a + s * r.uniform(0.25, 0.75), ln * r.uniform(0.62, 0.84), wd * 0.65)
        if ln < 17:
            for _ in range(7):
                fx, fy = nx + r.normal(0, 6), ny + r.normal(0, 5)
                g = int(r.integers(0, 16))
                d.ellipse([fx - 2, fy - 1.6, fx + 2, fy + 1.6], fill=(22 + g, 33 + g, 15 + g // 2, 255))
    galho(64, 127, -np.pi / 2, 27, 6)
    im.save(os.path.join(OUT, "copa.png"))

    im = Image.new("RGBA", (64, 32), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(46):
        x = r.uniform(4, 60); t = r.uniform(8, 30)
        g = int(r.integers(0, 26))
        d.line([x, 31, x + r.uniform(-7, 7), 31 - t], fill=(40 + g, 48 + g, 18 + g // 2, 255), width=1)
    im.save(os.path.join(OUT, "capim.png"))

    im = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    a = np.asarray(im).copy()
    n = noise(64, 64, 6)
    g = noise(64, 64, 2)
    a[..., 0] = 18 + g * 26; a[..., 1] = 30 + g * 30; a[..., 2] = 12 + g * 14
    a[..., 3] = (n > 0.42) * 255
    Image.fromarray(a).save(os.path.join(OUT, "folhas.png"))


def t_manchas():
    """Decalques de chão/parede: sangue, sujeira, arrasto, mão, teia. RGBA."""
    s = 64
    for i in range(3):
        a = blob_alpha(s, 0.27 + 0.03 * i, 1.0, 60 + i, 26)
        v = fbm(s, s, 14)
        c = ramp(v, (0.10, 0.005, 0.008), (0.20, 0.012, 0.014), (0.28, 0.02, 0.02))
        save("sangue_%d" % i, c, a * (0.82 + 0.18 * v))
    for i in range(2):
        a = blob_alpha(s, 0.36, 1.3, 80 + i, 8) * step(fbm(s, s, 9), 0.30, 0.52)
        y, x = np.mgrid[0:s, 0:s] - s / 2 + 0.5
        a *= 1 - step(np.hypot(x, y) / (s / 2), 0.55, 1.0)
        save("sujeira_%d" % i, np.ones((s, s, 3)) * np.array([0.045, 0.034, 0.022]), a * 0.8)
    # Rastro de corpo arrastado (repete na vertical).
    x = np.arange(s)[None, :] * np.ones((s, 1))
    a = noise(s, s, 60, 2.4) * 0.7 + noise(s, s, 24, 5) * 0.3
    m = step(a, 0.42, 0.62) * (1 - step(np.abs(x - 31.5) / 32, 0.55, 0.95))
    save("arrasto", np.ones((s, s, 3)) * np.array([0.17, 0.012, 0.014]), m * 0.9)
    # Mão espalmada que escorregou.
    im = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(im)
    d.ellipse([20, 22, 42, 42], fill=255)
    for (x0, y0, x1, y1) in ((23, 26, 15, 9), (28, 23, 25, 4), (34, 23, 35, 4), (39, 25, 45, 9), (40, 35, 53, 26)):
        d.line([x0, y0, x1, y1], fill=255, width=5)
        d.ellipse([x1 - 3, y1 - 3, x1 + 3, y1 + 3], fill=255)
    for x0 in (22, 27, 33, 38):
        d.line([x0, 38, x0 + 1, 52 + (x0 * 7) % 11], fill=200, width=3)
    m = np.asarray(im) / 255.0 * step(noise(s, s, 5), 0.25, 0.5)
    save("mao", np.ones((s, s, 3)) * np.array([0.22, 0.015, 0.015]), m * 0.9)
    # Teia de canto (quarto de círculo, canto em cima à esquerda).
    im = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(im)
    ang = np.linspace(0, np.pi / 2, 7)
    for t in ang:
        d.line([0, 0, np.cos(t) * 62, np.sin(t) * 62], fill=170)
    for q in (14, 24, 35, 47, 58):
        for t0, t1 in zip(ang[:-1], ang[1:]):
            tm = (t0 + t1) / 2
            d.line([np.cos(t0) * q, np.sin(t0) * q, np.cos(tm) * q * 0.88, np.sin(tm) * q * 0.88, np.cos(t1) * q, np.sin(t1) * q], fill=130)
    save("teia", np.ones((s, s, 3)) * 0.42, np.asarray(im) / 255.0)


def t_corpo_seco():
    """Rosto do Corpo-Seco: projeção frontal (128x160) numa cabeça alongada. As órbitas,
    a boca e as rachaduras são PINTADAS, que é o que dá a cara de PS1 dos vilões da
    Puppet Combo. Os olhos acesos são malha à parte."""
    h, w = 160, 128
    y, x = np.mgrid[0:h, 0:w]
    v = noise(h, w, 30, 3) * 0.55 + fbm(h, w, 24) * 0.45
    c = ramp(v * 1.2 - 0.1, (0.13, 0.095, 0.065), (0.29, 0.23, 0.16), (0.42, 0.355, 0.26))
    cx = 63.5
    dx = np.abs(x - cx)

    def g(px, py, sx, sy):
        return np.exp(-(((dx - px) / sx) ** 2 + ((y - py) / sy) ** 2))
    c *= (1 + 0.5 * g(24, 92, 8, 7) + 0.40 * g(20, 48, 14, 4) + 0.3 * g(0, 30, 26, 14))[..., None]   # luz: maçã, sobrancelha, testa
    c = dark(c, 1.0 * g(20, 67, 13, 13))                 # órbitas
    c = dark(c, 1.0 * g(20, 67, 9, 10))
    c = dark(c, 0.8 * g(27, 112, 7, 16))                 # bochecha chupada
    c = dark(c, 0.55 * g(50, 70, 10, 26))                # têmpora
    nariz = (dx < 1.5 + (y - 76) * 0.42) & (y > 76) & (y < 93)
    c = np.where((nariz & (dx > 0.8))[..., None], np.array([0.022, 0.012, 0.01]), c)
    # Boca: rasgada de canto a canto, preta, dentes compridos e falhados.
    boca = (((x - cx) / 25) ** 2 + ((y - 121) / 14) ** 2) < 1 + 0.25 * (noise(h, w, 6) - 0.5)
    c = np.where((boca)[..., None], np.array([0.018, 0.006, 0.006]), c)
    c = dark(c, np.clip(1.4 - np.abs(np.hypot((x - cx) / 25, (y - 121) / 14) - 1.05) * 9, 0, 1) * 0.55 * ~boca)
    r = np.random.default_rng(12)
    for up in (True, False):
        for i in range(9):
            if r.random() < 0.18:
                continue
            tx = cx - 20 + i * 5 + r.uniform(-0.6, 0.6)
            half = 14 * np.sqrt(max(0, 1 - ((tx - cx) / 25) ** 2))
            ln = r.uniform(4.5, 10)
            y0 = 121 - half - 1 if up else 121 + half + 1
            prog = (y - y0) / ln if up else (y0 - y) / ln
            m = (prog >= 0) & (prog <= 1) & (np.abs(x - tx) < 2.0 * (1 - prog * 0.45))
            tom = np.array([0.46, 0.39, 0.23]) * r.uniform(0.6, 1.05)
            c = np.where(m[..., None], tom * (1 - 0.55 * (1 - np.clip(prog, 0, 1)))[..., None], c)
    c = dark(c, cracks(h, w, 8, 14, 1, 0.8) * 0.6 * ~boca)
    # Rugas na testa e fios de costura apodrecida nos cantos da boca.
    for ry in (24, 32, 40):
        c = dark(c, np.clip(1 - np.abs(y - ry - 3 * np.cos(dx / 11)), 0, 1) * (dx < 30) * 0.55)
    c = mix(c, (0.10, 0.015, 0.012), (g(0, 142, 14, 12) + 0.7 * g(24, 122, 5, 6)) * 0.7 * step(noise(h, w, 20, 3), 0.35, 0.6))
    save("corpo_rosto", c)
    # Cabelo: mechas compridas e falhadas (alpha), topo cheio e pontas ralas.
    h, w = 128, 64
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    for _ in range(170):
        x0 = r.uniform(0, w); ln = r.uniform(0.35, 1.0) * h
        g0 = int(r.integers(10, 44))
        pts, px = [], x0
        for t in np.linspace(0, 1, 10):
            pts.append((px, t * ln)); px += r.normal(0, 1.6)
        d.line(pts, fill=(g0 + 8, g0 + 3, g0, 255), width=2 if r.random() < 0.35 else 1)
    im.save(os.path.join(OUT, "cabelo.png"))
    # Mortalha rasgada (alpha): pano de enterro encardido de terra, barra em farrapos.
    h, w = 128, 128
    c = ramp(fbm(h, w, 40) * 0.6 + noise(h, w, 60, 5) * 0.5, (0.12, 0.10, 0.075), (0.26, 0.235, 0.18), (0.39, 0.36, 0.29))
    y, x = np.mgrid[0:h, 0:w]
    c *= np.where((x + y) % 2 == 0, 1.05, 0.94)[..., None]
    c = mix(c, (0.13, 0.075, 0.04), step(y / h, 0.35, 1.0) * (0.35 + 0.8 * fbm(h, w, 14)))
    c = mix(c, (0.14, 0.015, 0.012), step(fbm(h, w, 22), 0.60, 0.68) * 0.8)
    corte = 0.55 + 0.45 * noise(1, w, 1, 9, 5)[0] + 0.10 * noise(1, w, 1, 2.2, 6)[0]
    a = (y / h < corte[None, :]).astype(float)
    a *= ~((noise(h, w, 16, 5, 7) > 0.80) & (y > 24))
    c = np.where((np.roll(a, -2, 0) < 0.5)[..., None], c * 0.5, c)
    save("mortalha", c, a)


def t_senhora():
    """Rosto da senhora da calçada (projeção frontal 96x112) e o estampado do vestido."""
    h, w = 112, 96
    y, x = np.mgrid[0:h, 0:w]
    c = ramp(fbm(h, w, 26), (0.40, 0.26, 0.19), (0.54, 0.37, 0.28), (0.60, 0.43, 0.33))
    dx = np.abs(x - 47.5)

    def g(px, py, sx, sy):
        return np.exp(-(((dx - px) / sx) ** 2 + ((y - py) / sy) ** 2))
    c = dark(c, 0.5 * g(16, 50, 11, 7) + 0.35 * g(30, 80, 7, 16) + 0.35 * g(9, 72, 3, 9))
    c *= (1 + 0.22 * g(22, 66, 8, 6) + 0.2 * g(0, 62, 4, 9))[..., None]
    olho = ((dx - 16) / 7.5) ** 2 + ((y - 51) / 3.6) ** 2 < 1
    c = np.where(olho[..., None], np.array([0.62, 0.58, 0.50]), c)
    iris = np.hypot(dx - 16, y - 51) < 3.0
    c = np.where((iris & olho)[..., None], np.array([0.07, 0.05, 0.04]), c)
    c = np.where((olho & (y < 49))[..., None], np.array([0.22, 0.13, 0.10]), c)
    c = np.where(((np.abs(y - 41 - dx * 0.10) < 1.3) & (dx > 8) & (dx < 26))[..., None], np.array([0.45, 0.42, 0.38]), c)
    c = np.where(((np.abs(y - 73) < 1.4) & (dx > 3) & (dx < 7))[..., None], np.array([0.16, 0.08, 0.06]), c)
    c = np.where((np.abs(y - 86 - dx * 0.10) < 1.4)[..., None] & (dx < 14)[..., None], np.array([0.25, 0.09, 0.08]), c)
    for ry, am in ((24, 24), (30, 27), (36, 20)):
        c = dark(c, np.clip(1 - np.abs(y - ry - 1.5 * np.cos(x / 6)), 0, 1) * (dx < am) * 0.35)
    for k in range(5):
        c = dark(c, np.clip(1 - np.abs(y - 58 - k * 2 - (dx - 24) * (0.25 * k - 0.4)), 0, 1) * (dx > 24) * (dx < 34) * 0.3)
    save("senhora_rosto", c)
    h = w = 64
    c = ramp(noise(h, w, 40, 6), (0.13, 0.17, 0.29), (0.20, 0.26, 0.41))
    im = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(im)
    r = np.random.default_rng(3)
    for j in range(4):
        for i in range(4):
            fx, fy = i * 16 + (8 if j % 2 else 0), j * 16 + 6
            for a in range(5):
                d.ellipse([fx + 2.4 * np.cos(a * 1.256) - 1, fy + 2.4 * np.sin(a * 1.256) - 1, fx + 2.4 * np.cos(a * 1.256) + 1, fy + 2.4 * np.sin(a * 1.256) + 1], fill=255)
    c = mix(c, (0.62, 0.55, 0.45), np.asarray(im) / 255.0)
    save("chita", c)


def _retrato(seed, riscado):
    """Retrato oval sépia, moldura de madeira. `riscado` = rosto arranhado até o papel."""
    h, w = 96, 72
    r = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    c = planks(h, w, 1, [(0.10, 0.055, 0.03), (0.20, 0.12, 0.06), (0.30, 0.19, 0.10)], seams=False, nails=False, seed=seed)
    b = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
    c = np.where((b == 0)[..., None], c * 0.4, c)
    c = np.where((b == 2)[..., None], c * 1.7, c)
    c = np.where((b == 6)[..., None], c * 0.3, c)
    im = Image.new("RGB", (w, h), (118, 100, 70))
    d = ImageDraw.Draw(im)
    cx = 36 + r.integers(-1, 2)
    mulher = seed % 2 == 0
    roupa = tuple(int(v) for v in r.integers(26, 48, 1).repeat(3) * np.array([1.0, 0.85, 0.65]))
    d.ellipse([cx - 25, 62, cx + 25, 120], fill=roupa)
    d.rectangle([cx - 5, 52, cx + 5, 66], fill=(142, 118, 84))
    if mulher:
        d.ellipse([cx - 15, 20, cx + 15, 58], fill=(36, 28, 20))
        d.ellipse([cx - 6, 14, cx + 6, 25], fill=(36, 28, 20))
        d.ellipse([cx - 3, 66, cx + 3, 72], fill=(150, 130, 95))
    d.ellipse([cx - 11, 25, cx + 11, 56], fill=(160, 134, 96))
    if not mulher:
        d.pieslice([cx - 12, 21, cx + 12, 45], 180, 360, fill=(40, 31, 22))
        d.rectangle([cx - 6, 47, cx + 6, 49], fill=(50, 38, 27))
        d.polygon([(cx - 4, 66), (cx + 4, 66), (cx, 88)], fill=(120, 106, 80))
    for s in (-1, 1):
        d.ellipse([cx + s * 5 - 3, 36, cx + s * 5 + 3, 41], fill=(98, 78, 54))
        d.point([cx + s * 5, 38], fill=(14, 10, 8)); d.point([cx + s * 5 + 1, 38], fill=(14, 10, 8))
    d.line([cx, 40, cx, 45], fill=(120, 96, 66)); d.line([cx - 4, 51, cx + 4, 51], fill=(82, 54, 40))
    foto = np.asarray(im) / 255.0
    ov = ((x - 35.5) / 25) ** 2 + ((y - 47.5) / 37) ** 2
    foto = foto * (1.05 - 0.55 * np.clip(ov, 0, 1) ** 2)[..., None] * (0.85 + 0.3 * noise(h, w, 9))[..., None]
    if riscado:
        im2 = Image.new("L", (w, h), 0)
        d2 = ImageDraw.Draw(im2)
        for _ in range(17):
            y0 = r.uniform(27, 53)
            d2.line([cx - r.uniform(8, 15), y0 + r.uniform(-9, 9), cx + r.uniform(8, 15), y0 + r.uniform(-9, 9)], fill=255, width=1 + int(r.random() < 0.4))
        foto = mix(foto, (0.62, 0.57, 0.46), np.asarray(im2) / 255.0 * 0.95)
    c = np.where(((b > 6) & (ov >= 1))[..., None], np.array([0.33, 0.28, 0.19]) * (0.8 + 0.4 * noise(h, w, 6))[..., None], c)
    c = np.where((ov < 1)[..., None], foto, c)
    c = np.where(((ov >= 1) & (ov < 1.08))[..., None], np.array([0.36, 0.26, 0.12]), c)
    return c


def t_quadros():
    for i in range(4):
        save("retrato_%d" % i, _retrato(100 + i, i >= 2))
    # Cartaz de desaparecido (foto xerocada; o texto miúdo é só mancha, o título se lê).
    r = np.random.default_rng(6)
    for i in range(2):
        h, w = 96, 68
        im = Image.new("RGB", (w, h), (150, 142, 116))
        d = ImageDraw.Draw(im)
        pix = {"S": "111100111001111", "U": "101101101101111", "M": "101111111101101", "I": "111010010010111", "D": "110101101101110", "O": "111101101101111"}
        for k, ch in enumerate("SUMIDO"):
            for j, on in enumerate(pix[ch]):
                if on == "1":
                    px, py = 7 + k * 9 + (j % 3) * 2, 6 + (j // 3) * 2
                    d.rectangle([px, py, px + 1, py + 1], fill=(110, 16, 12))
        f = Image.fromarray((_retrato(110 + i, False) * 255).astype(np.uint8)).crop((12, 12, 60, 84)).convert("L").resize((38, 46))
        im.paste(Image.merge("RGB", (f, f, f)).point(lambda v: min(255, int(v * 1.2) + 8)), (15, 20))
        for j in range(6):
            x = 8
            while x < 58:
                ln = int(r.integers(2, 8))
                d.line([x, 71 + j * 4, min(x + ln, 60), 71 + j * 4], fill=(62, 56, 46)); x += ln + 2
        c = np.asarray(im) / 255.0
        c = mix(c, (0.28, 0.19, 0.09), step(fbm(h, w, 26), 0.5, 0.75) * 0.6)
        if i == 1:                                         # riscado com X
            im = Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)); d = ImageDraw.Draw(im)
            d.line([14, 20, 53, 67], fill=(96, 8, 8), width=3); d.line([52, 21, 15, 66], fill=(96, 8, 8), width=3)
            c = np.asarray(im) / 255.0
        save("sumido_%d" % i, c)
    # Espelho manchado e estilhaçado.
    h, w = 96, 64
    y, x = np.mgrid[0:h, 0:w]
    c = ramp(y / h * 0.6 + fbm(h, w, 30) * 0.5, (0.17, 0.20, 0.20), (0.08, 0.10, 0.105), (0.13, 0.15, 0.15))
    c = np.where((np.abs(x - y * 0.5 - 6) < 3)[..., None], c * 1.7, c)
    im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im)
    for a in np.linspace(0, 6.28, 12)[:-1]:
        px, py, aa = 39.0, 34.0, a + r.normal(0, 0.12)
        for _ in range(14):
            nx, ny = px + np.cos(aa) * 7, py + np.sin(aa) * 7
            d.line([px, py, nx, ny], fill=255); px, py = nx, ny; aa += r.normal(0, 0.14)
    for q in (6, 13):
        pts = [(39 + np.cos(a) * q * r.uniform(0.8, 1.2), 34 + np.sin(a) * q * r.uniform(0.8, 1.2)) for a in np.linspace(0, 6.28, 10)]
        d.line(pts + pts[:1], fill=200)
    c = mix(c, (0.55, 0.58, 0.56), np.asarray(im) / 255.0 * 0.8)
    c = mix(c, (0.05, 0.035, 0.02), step(np.maximum(np.abs(x - 31.5) / 32, np.abs(y - 47.5) / 48) + fbm(h, w, 12) * 0.4, 0.95, 1.2))
    save("espelho", c)
    # Tapete persa gasto.
    h, w = 128, 192
    y, x = np.mgrid[0:h, 0:w]
    b = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
    verm, azul, ouro = np.array([0.25, 0.055, 0.045]), np.array([0.06, 0.075, 0.13]), np.array([0.40, 0.29, 0.14])
    c = np.ones((h, w, 3)) * verm
    c = np.where((b < 22)[..., None], azul, c)
    z = (np.abs((x + y) % 16 - 8) + np.abs((x - y) % 16 - 8))
    c = np.where(((b >= 7) & (b < 18) & (z < 6))[..., None], ouro, c)
    for q in (4, 20):
        c = np.where(((b == q) | (b == q + 1))[..., None], ouro, c)
    q = np.abs(x - 95.5) / 62 + np.abs(y - 63.5) / 36
    for r0, r1, k in ((0.0, 0.18, ouro), (0.18, 0.5, azul), (0.5, 0.56, ouro), (0.92, 0.98, ouro)):
        c = np.where(((q >= r0) & (q < r1))[..., None], k, c)
    fl = ((x % 24 - 12) ** 2 + (y % 20 - 10) ** 2 < 9) & (q > 1.05) & (b > 24)
    c = np.where(fl[..., None], ouro * 0.8, c)
    c *= np.where((y % 2 == 0), 1.05, 0.88)[..., None]
    g = fbm(h, w, 40)
    c = mix(c, (0.19, 0.155, 0.11), step(g, 0.55, 0.7) * 0.7)
    c = mix(c, (0.05, 0.02, 0.018), step(fbm(h, w, 34), 0.58, 0.68) * 0.85)
    a = (b > 1 + 3 * noise(h, w, 5)).astype(float)
    save("tapete", c, a * 0.999)
    # Régua de altura das crianças, riscada a lápis; a última marca está perto do teto.
    h, w = 192, 64
    im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im)
    for k, py in enumerate((172, 163, 156, 146, 139, 131)):
        d.line([16, py, 38 + (k % 3) * 3, py - (k % 2)], fill=235)
        for j in range(5):
            d.line([42 + j * 3, py - 2 + (j * 7 + k) % 4, 44 + j * 3, py + 1 - (j * 5 + k) % 4], fill=200)
    a = np.asarray(im) / 255.0
    c = np.ones((h, w, 3)) * np.array([0.62, 0.58, 0.48])
    im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im)
    for k in range(5):
        d.line([4 + k, 20 + k, 60 - k, 17 + (k * 3) % 5], fill=255, width=2)
    pix = {"E": "111100110100111", "L": "100100100100111"}
    for k, ch in enumerate("ELE"):
        for j, on in enumerate(pix[ch]):
            if on == "1":
                d.rectangle([14 + k * 13 + (j % 3) * 3, 30 + (j // 3) * 3, 16 + k * 13 + (j % 3) * 3, 32 + (j // 3) * 3], fill=255)
    b2 = np.asarray(im) / 255.0
    c = np.where((b2 > 0)[..., None], np.array([0.26, 0.02, 0.018]), c)
    save("altura", c, np.maximum(a * 0.9, b2 * 0.92))
    # Quatro garras arrastadas no comprimento da parede.
    h, w = 64, 256
    im = Image.new("L", (w, h), 0); d = ImageDraw.Draw(im); im3 = Image.new("L", (w, h), 0); d3 = ImageDraw.Draw(im3)
    for k in range(4):
        x0, x1 = 8 + k * 7 + r.uniform(0, 8), 225 - (k * 23) % 50 + r.uniform(0, 14)
        pts = [(q, 12 + k * 12 + 3.5 * np.sin(q / 34 + k * 0.25) + r.normal(0, 0.5)) for q in np.arange(x0, x1, 6)]
        d.line(pts, fill=255, width=3); d3.line([(a_, b_ + 2) for a_, b_ in pts], fill=255, width=1)
    a, b2 = np.asarray(im) / 255.0, np.asarray(im3) / 255.0
    save("garras", np.where((b2 > 0)[..., None], np.array([0.50, 0.46, 0.38]), np.ones((h, w, 3)) * np.array([0.04, 0.03, 0.022])), np.maximum(a * 0.95, b2 * 0.9))
    # Folhinha de calendário com os dias riscados.
    h, w = 80, 60
    im = Image.new("RGB", (w, h), (146, 138, 112)); d = ImageDraw.Draw(im)
    d.rectangle([0, 0, w, 34], fill=(56, 70, 58)); d.polygon([(0, 34), (18, 14), (34, 28), (46, 18), (60, 34)], fill=(34, 42, 34)); d.ellipse([40, 5, 50, 15], fill=(150, 132, 84))
    for j in range(5):
        for i in range(7):
            px, py = 5 + i * 7, 41 + j * 7
            d.rectangle([px + 1, py + 1, px + 3, py + 4], fill=(70, 62, 50))
            if j * 7 + i < 23:
                d.line([px, py, px + 5, py + 5], fill=(112, 16, 12)); d.line([px + 5, py, px, py + 5], fill=(112, 16, 12))
    c = np.asarray(im) / 255.0
    save("folhinha", mix(c, (0.25, 0.17, 0.08), step(fbm(h, w, 24), 0.5, 0.75) * 0.6))


def t_ceu():
    """Lua cheia com halo (RGBA) para o céu do sítio."""
    s = 128
    y, x = np.mgrid[0:s, 0:s] - s / 2 + 0.5
    r = np.hypot(x, y)
    disco = r < 22
    c = np.ones((s, s, 3)) * np.array([0.55, 0.60, 0.78])
    c = np.where(disco[..., None], ramp(fbm(s, s, 14), (0.55, 0.52, 0.42), (0.93, 0.90, 0.78)), c)
    a = np.where(disco, 1.0, np.clip(0.42 * np.exp(-(r - 22) / 13), 0, 1) * (1 - step(r, 45, 63)))
    save("lua", c, a, 63)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for k, f in list(globals().items()):
        if k.startswith("t_") and callable(f):
            f()
