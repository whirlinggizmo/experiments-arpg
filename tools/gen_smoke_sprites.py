"""Writes the puff that M4's smoke and dust are drawn with, assets/keep/Smoke.png:

    python3 tools/gen_smoke_sprites.py

16 pictures, 4 across and 4 down, played in order over a particle's life: a puff that billows and thins out. White, for the engine to color, its
shape in the alpha. The suite's own. Requires NumPy and Pillow.
"""
import os

import arguments

parser = arguments.Parser(__doc__, __file__, requires=("numpy", "PIL"))
args = parser.parse()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "keep", "Smoke.png")
N, SIDE = 64, 4
rng = np.random.default_rng(7)
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1


def volume():
    """Returns smooth noise of about -1 to 1 over a picture and time, which the pictures are slices of."""
    waves = [np.fft.fftfreq(n) * n for n in (SIDE * SIDE * 2, N * 2, N * 2)]
    t, v, u = np.meshgrid(*waves, indexing="ij")
    far = np.sqrt((t * 1.6) ** 2 + u ** 2 + v ** 2)
    field = np.fft.ifftn(np.fft.fftn(rng.normal(size=far.shape)) * np.where((far >= 2) & (far < 22), 1 / np.maximum(far, 1) ** 2.1, 0)).real
    return field / field.std() / 2


noise = volume()
sheet = np.zeros((N * SIDE, N * SIDE), np.uint8)
for i in range(SIDE * SIDE):
    age = i / (SIDE * SIDE - 1)
    here = noise[i, :N, :N]
    dense = 0.62 + 0.13 * age - np.hypot(x, y) + here * (0.28 + 0.12 * age)
    alpha = np.clip(dense / (0.45 + 0.25 * age), 0, 1) * np.clip(0.85 + here * 0.3, 0, 1)
    alpha *= np.clip((0.96 - np.hypot(x, y)) / 0.15, 0, 1)  # nothing at the picture's edge
    row, column = divmod(i, SIDE)
    sheet[row * N:(row + 1) * N, column * N:(column + 1) * N] = np.round(np.round(alpha * 63) * 255 / 63)
image = np.full((N * SIDE, N * SIDE, 2), 255, np.uint8)
image[..., 1] = sheet
Image.fromarray(image, "LA").save(OUT, optimize=True)
print(OUT, os.path.getsize(OUT))
