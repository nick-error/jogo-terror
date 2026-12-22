"""Rodada 23: sons do rádio velho do paiol (tudo sintetizado aqui, sem áudio de terceiros).

  radio_musica_0.wav  ~40 s de valsa de sanfona "saindo de um rádio de válvula":
                      faixa estreita (350 Hz a 3,2 kHz), oscilação lenta de afinação,
                      chiado e estalos.
  radio_chiado_0.wav  3 s de estática (fora de estação), emenda para repetir.
  radio_liga_0.wav    estalo da chave + zumbido das válvulas esquentando (2,5 s).
Precisa de numpy e scipy.
"""
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, lfilter

ROOT = Path(__file__).resolve().parents[2]
SR = 22050
rng = np.random.default_rng(23)


def write(name, a):
    a = a / max(np.abs(a).max(), 1e-9) * 0.9
    with wave.open(str(ROOT / "assets/audio/fx" / name), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((a * 32767).astype(np.int16).tobytes())


def band(a, lo, hi, order=2):
    b, c = butter(order, [lo / (SR / 2), hi / (SR / 2)], "band")
    return lfilter(b, c, a)


def note_hz(n):
    return 440.0 * 2 ** ((n - 69) / 12)


def reed(freq, dur, amp=1.0):
    """Palheta de sanfona: duas vozes levemente desafinadas (o "musette") e harmônicos."""
    t = np.arange(int(dur * SR)) / SR
    out = np.zeros_like(t)
    for det in (1.0, 1.006):
        for h in range(1, 9):
            out += np.sin(2 * np.pi * freq * det * h * t) / h ** 1.1
    env = np.minimum(1, t / 0.03) * np.minimum(1, (dur - t) / 0.06).clip(0, 1)
    return out * env * amp


def waltz():
    bpm = 104.0
    beat = 60.0 / bpm
    # Lá menor. (nota MIDI, batidas). 16 compassos de melodia, tocados duas vezes
    # (a segunda uma oitava acima nos compassos 9-16).
    mel = [(76, 2), (74, 1), (72, 2), (71, 1), (69, 3), (64, 3),
           (72, 2), (71, 1), (69, 2), (68, 1), (69, 3), (71, 3),
           (72, 2), (74, 1), (76, 2), (77, 1), (76, 2), (74, 1), (72, 3),
           (71, 2), (72, 1), (74, 2), (71, 1), (69, 6),
           (81, 2), (79, 1), (77, 2), (76, 1), (74, 3), (69, 3),
           (77, 2), (76, 1), (74, 2), (72, 1), (71, 3), (68, 3),
           (69, 2), (71, 1), (72, 2), (74, 1), (76, 2), (71, 1), (68, 3), (69, 6)]
    chords = [[57, 60, 64], [57, 60, 64], [52, 56, 59], [57, 60, 64],
              [53, 57, 60], [52, 56, 59], [57, 60, 64], [52, 56, 59]]
    total_beats = sum(d for _, d in mel)
    reps = 2
    n = int((total_beats * reps + 3) * beat * SR)
    out = np.zeros(n)
    pos = 0.0
    for r in range(reps):
        for m, d in mel:
            s = int(pos * beat * SR)
            seg = reed(note_hz(m + (12 if r == 1 and m < 72 else 0)), d * beat * 0.95, 0.5)
            out[s:s + len(seg)] += seg[: n - s]
            pos += d
    # Baixo no 1º tempo e acorde no 2º e 3º.
    bars = int(total_beats * reps / 3)
    for b in range(bars):
        ch = chords[(b // 2) % len(chords)]
        s = int(b * 3 * beat * SR)
        seg = reed(note_hz(ch[0] - 12), beat * 0.8, 0.45)
        out[s:s + len(seg)] += seg[: n - s]
        for k in (1, 2):
            s2 = int((b * 3 + k) * beat * SR)
            for nn in ch:
                seg = reed(note_hz(nn), beat * 0.45, 0.16)
                out[s2:s2 + len(seg)] += seg[: n - s2]
    return out


def radio(a):
    # Oscilação lenta de afinação (disco/transmissão): reamostra com taxa variando.
    t = np.arange(len(a)) / SR
    rate = 1.0 + 0.004 * np.sin(2 * np.pi * 0.45 * t) + 0.002 * np.sin(2 * np.pi * 1.7 * t)
    idx = np.cumsum(rate)
    idx = idx[idx < len(a) - 1]
    a = np.interp(idx, np.arange(len(a)), a)
    a = band(a, 350, 3200)
    a = np.tanh(2.2 * a / np.abs(a).max())
    # Chiado de fundo, desvanecimento lento (fading de onda média) e estalos.
    hiss = band(rng.standard_normal(len(a)), 800, 6000) * 0.05
    fade = 0.8 + 0.2 * np.sin(2 * np.pi * 0.11 * np.arange(len(a)) / SR + 1.0)
    crack = np.zeros(len(a))
    for p in rng.integers(0, len(a), 140):
        crack[p] = rng.uniform(-1, 1) * 0.6
    crack = band(crack, 1000, 7000)
    out = a * fade + hiss + crack
    env = np.minimum(1, np.arange(len(out)) / (0.8 * SR))
    env *= np.minimum(1, (len(out) - np.arange(len(out))) / (1.5 * SR))
    return out * env


def static(dur):
    n = int(dur * SR)
    x = band(rng.standard_normal(n), 300, 7000)
    # Pulsos de interferência e um assobio que varia (heteródino).
    t = np.arange(n) / SR
    whistle = np.sin(2 * np.pi * (1800 + 400 * np.sin(2 * np.pi * 0.7 * t)) * t) * 0.08
    am = 0.7 + 0.3 * np.sin(2 * np.pi * 3.1 * t) ** 2
    out = x * am * 0.5 + whistle
    m = int(0.05 * SR)  # emenda: o fim cruza com o começo
    out[:m] = out[:m] * np.linspace(0, 1, m) + out[-m:] * np.linspace(1, 0, m)
    return out[:-m]


def power_on():
    n = int(2.5 * SR)
    t = np.arange(n) / SR
    click = np.zeros(n)
    click[:300] = rng.standard_normal(300) * np.exp(-np.arange(300) / 40)
    hum = (np.sin(2 * np.pi * 60 * t) + 0.5 * np.sin(2 * np.pi * 120 * t) + 0.3 * np.sin(2 * np.pi * 180 * t))
    hum *= np.minimum(1, t / 1.8) * 0.35
    rise = band(rng.standard_normal(n), 500, 5000) * np.clip((t - 1.2) / 1.3, 0, 1) * 0.25
    return click + hum + rise


if __name__ == "__main__":
    write("radio_musica_0.wav", radio(waltz()[: int(42 * SR)]))
    write("radio_chiado_0.wav", static(3.0))
    write("radio_liga_0.wav", power_on())
    print("ok")
