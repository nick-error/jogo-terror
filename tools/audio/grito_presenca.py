"""Rodada 23: grito do Corpo-Seco "mais alto" sem subir volume.

O grito já sai no teto digital (pico -0,3 dBFS, RMS -4 dBFS): volume a mais só passa pelo
limitador do Master. O que ainda dá para ganhar é volume PERCEBIDO: o ouvido é bem mais
sensível entre 2 e 5 kHz, e o grito original tem quase tudo entre 400 Hz e 2 kHz. Então:
  1) realce de presença (+4 dB em 3 kHz),
  2) saturação forte (tanh, drive 4) e pico de volta a 0,97.
Lê tools/audio/grito_base/grito_N.wav (o áudio já emendado da rodada 14) e grava
assets/audio/grito_N.wav. Imprime o LUFS (volume percebido) antes e depois.
Precisa de numpy, scipy e pyloudnorm.
"""
import sys
import wave
from pathlib import Path

import numpy as np
import pyloudnorm
from scipy.signal import lfilter

ROOT = Path(__file__).resolve().parents[2]
SR = 44100


def read(p):
    with wave.open(str(p)) as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0


def write(p, a):
    with wave.open(str(p), "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(a, -1, 1) * 32767).astype(np.int16).tobytes())


def peaking(a, f0, gain_db, q):
    # Biquad "peaking EQ" do RBJ cookbook.
    A = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * f0 / SR
    al = np.sin(w0) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w0), 1 - al * A]
    d = [1 + al / A, -2 * np.cos(w0), 1 - al / A]
    return lfilter(np.array(b) / d[0], np.array(d) / d[0], a)


def process(a):
    # Testado (LUFS do grito_0, original -3,1): só saturar mais (drive 3) dá -0,3; realce
    # de 7 dB sem saturar dá -4,7 (PIOR: o realce cria picos e o resto desce). O meio-termo
    # é realce leve + saturação forte: mais brilho e ~3 LU a mais.
    x = peaking(a, 3000, 4.0, 0.8)
    x = np.tanh(4.0 * x / np.abs(x).max())
    return x / np.abs(x).max() * 0.97


def main():
    meter = pyloudnorm.Meter(SR)
    for k in range(3):
        src = read(ROOT / ("tools/audio/grito_base/grito_%d.wav" % k))
        # O arquivo repete do fim para o começo: os filtros começam já "aquecidos" com o
        # final do próprio grito, para a emenda continuar sem estalo.
        n = int(0.1 * SR)
        out = process(np.concatenate([src[-n:], src]))[n:]
        write(ROOT / ("assets/audio/grito_%d.wav" % k), out)
        print("grito_%d: LUFS %.1f -> %.1f, RMS %.1f -> %.1f dBFS" % (k,
            meter.integrated_loudness(src), meter.integrated_loudness(out),
            20 * np.log10(np.sqrt((src ** 2).mean())), 20 * np.log10(np.sqrt((out ** 2).mean()))))


if __name__ == "__main__":
    sys.exit(main())
