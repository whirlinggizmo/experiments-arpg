"""Writes the drops that M4's spray of blood is drawn with, assets/keep/Spray.png:

    python3 tools/gen_blood_spray_sprites.py

4 pictures, 2 across and 2 down, of which a particle has one: a drop, its head at the top, with smaller ones behind it. White, for the engine
to color, the shape in the alpha. The suite's own. Requires NumPy and Pillow.
"""
import os

import arguments

parser = arguments.Parser(__doc__, __file__, requires=("numpy", "PIL"))
args = parser.parse()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "keep", "Spray.png")
N, SIDE = 64, 2
rng = np.random.default_rng(3)
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1

sheet = np.zeros((N * SIDE, N * SIDE))
for i in range(SIDE * SIDE):
    # Each drop is a place, a radius, and how many times as long as wide it is; they join where they are close.
    drops = [(rng.uniform(-0.1, 0.1), -0.45, rng.uniform(0.24, 0.32), 1.3)]
    drops += [(rng.uniform(-0.45, 0.45), rng.uniform(-0.2, 0.75), rng.uniform(0.07, 0.17), rng.uniform(1, 1.8)) for _ in range(4 + i)]
    field = sum(np.exp(-2.5 * (np.hypot(x - u, (y - v) / long) / r) ** 2) for u, v, r, long in drops)
    alpha = np.clip((field - 0.12) / 0.2, 0, 1) * np.clip((0.97 - np.maximum(abs(x), abs(y))) / 0.1, 0, 1)
    row, column = divmod(i, SIDE)
    sheet[row * N:(row + 1) * N, column * N:(column + 1) * N] = alpha
image = np.full((N * SIDE, N * SIDE, 2), 255, np.uint8)
image[..., 1] = np.round(np.round(sheet * 63) * 255 / 63)
Image.fromarray(image, "LA").save(OUT, optimize=True)
print(OUT, os.path.getsize(OUT))
