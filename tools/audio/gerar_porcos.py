"""Rodada 24: porcos do chiqueiro. Gravações reais CC0 (FSD50K, subconjunto CC0
Atotti/fsd50k-cc0-Qwen3-Omni-captioned no huggingface.co; o id é o do Freesound).

Uso: python3 gerar_porcos.py <pasta com <id>.wav a 22050 Hz mono>
  porco_grito_0  171765 inteiro (leitão gritando)
  porco_grito_1  180180, 0,35-1,85 s (grito)
  porco_ronco_0  233183 inteiro (fungada/ronco)
  porco_ronco_1  344972, 0-3,0 s (fungadas)
"""
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

SR = 22050
OUT = Path(__file__).resolve().parents[2] / "assets/audio/fx"
RECEITAS = [
    ("porco_grito_0", "171765", 0.0, None, 0.95),
    ("porco_grito_1", "180180", 0.35, 1.85, 0.95),
    ("porco_ronco_0", "233183", 0.0, None, 0.8),
    ("porco_ronco_1", "344972", 0.0, 3.0, 0.8),
]


def main(pasta):
    for nome, cid, a, b, pico in RECEITAS:
        x, r = sf.read(Path(pasta) / (cid + ".wav"))
        assert r == SR
        x = x[int(a * SR): None if b is None else int(b * SR)].copy()
        x -= x.mean()
        e = int(0.01 * SR)
        x[:e] *= np.linspace(0, 1, e)
        x[-e * 4:] *= np.linspace(1, 0, e * 4)
        sf.write(OUT / (nome + ".wav"), x / np.abs(x).max() * pico, SR, subtype="PCM_16")
        print(nome, round(len(x) / SR, 2))


if __name__ == "__main__":
    main(sys.argv[1])
