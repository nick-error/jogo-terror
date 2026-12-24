"""Rodada 25: tiro do revólver mais forte (Nick, 24/12: "está muito baixo").

O arquivo já batia no teto (pico -0,9 dBFS), então o ganho de volume de verdade vem do jogo:
o "tiro" agora sai no bus Grito (direto no Master, sem os -9 dB do Mundo) e abaixa o resto
por um instante. Aqui o som fica mais DENSO e mais longo, para não soar fino lá em cima:
  1) estalo: realce de 3,5 kHz só nos primeiros 30 ms (o "crack" do disparo),
  2) peito: senoide de 55 Hz caindo, por baixo,
  3) saturação (tanh, drive 3),
  4) cauda de sala (ruído filtrado que decai em ~0,9 s), porque o bus Grito não tem eco.
Lê tools/audio/tiro_base/tiro_N.wav (o tiro da rodada 13, Freesound 49512 CC0) e grava
assets/audio/fx/tiro_N.wav. Imprime o LUFS antes e depois. Precisa de numpy, scipy, pyloudnorm, soundfile.
"""
from pathlib import Path

import numpy as np
import pyloudnorm
import soundfile as sf
from scipy.signal import butter, fftconvolve, lfilter, sosfilt

ROOT = Path(__file__).resolve().parents[2]
SR = 22050


def peaking(a, f0, gain_db, q):
    A = 10 ** (gain_db / 40)
    w0 = 2 * np.pi * f0 / SR
    al = np.sin(w0) / (2 * q)
    b = [1 + al * A, -2 * np.cos(w0), 1 - al * A]
    d = [1 + al / A, -2 * np.cos(w0), 1 - al / A]
    return lfilter(np.array(b) / d[0], np.array(d) / d[0], a)


def process(a, seed):
    n_tail = int(0.9 * SR)
    x = np.concatenate([a, np.zeros(n_tail)])
    # 1) estalo só no começo
    crack = peaking(x, 3500, 9.0, 0.9) - x
    env = np.zeros_like(x)
    k = int(0.03 * SR)
    env[:k] = 1.0
    env[k:k * 3] = np.linspace(1, 0, k * 2)
    x = x + crack * env
    # 2) peito grave
    t = np.arange(len(x)) / SR
    x += 0.55 * np.sin(2 * np.pi * (55 * t - 18 * t * t)) * np.exp(-t * 7) * np.minimum(t / 0.002, 1)
    # 3) saturação
    x = np.tanh(3.0 * x / np.abs(x).max())
    # 4) cauda de sala: ruído decaindo, abafado, convoluído com o próprio tiro
    r = np.random.default_rng(seed)
    ir_t = np.arange(int(0.9 * SR)) / SR
    ir = r.standard_normal(len(ir_t)) * np.exp(-ir_t * 6.5)
    ir = sosfilt(butter(2, 3500, "lowpass", fs=SR, output="sos"), ir)
    ir[: int(0.012 * SR)] = 0.0  # pré-atraso: as paredes respondem depois do estalo
    wet = fftconvolve(x, ir)[: len(x)]
    x = x + 0.35 * wet / np.abs(wet).max()
    x = np.tanh(1.6 * x / np.abs(x).max())
    fade = int(0.05 * SR)
    x[-fade:] *= np.linspace(1, 0, fade)
    return x / np.abs(x).max() * 0.97


def main():
    meter = pyloudnorm.Meter(SR, block_size=0.2)
    for k in range(3):
        src, sr = sf.read(ROOT / f"tools/audio/tiro_base/tiro_{k}.wav")
        assert sr == SR
        out = process(src, 25 + k)
        sf.write(ROOT / f"assets/audio/fx/tiro_{k}.wav", out, SR, subtype="PCM_16")
        print("tiro_%d: LUFS %.1f -> %.1f, duração %.2f -> %.2f s" % (
            k, meter.integrated_loudness(src), meter.integrated_loudness(out), len(src) / SR, len(out) / SR))


if __name__ == "__main__":
    main()
