"""Writes the pictures M4 lays on the floor, assets/keep/Blood_*.png and Scorch.png:

    python3 tools/gen_floor_decals.py

- Blood_Splat_*: a blow's blood, thrown toward the picture's top. Blood_Pool_*: what gathers under the dead. Both are white where the blood is
  thin and darker where it is thick, for the engine to tint, their shape in the alpha.
- Blood_Noise: how the blood on the zombies spreads (libwgf/m4/shaders/zombie.glsl).
- Scorch: soot, dark in the middle, its rays thinner outward.

The suite's own. Requires NumPy and Pillow.
"""
import os

import arguments

parser = arguments.Parser(__doc__, __file__, requires=("numpy", "PIL"))
args = parser.parse()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "keep")
N = 512
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1  # -1 to 1, y down


def noise(rng, cells, octaves=4):
    """Returns smooth noise of about -1 to 1, its largest patches a `cells`th of the picture."""
    total, share = np.zeros((N, N)), 1.0
    for _ in range(octaves):
        grid = Image.fromarray(rng.uniform(-1, 1, (cells + 1, cells + 1)).astype(np.float32))
        total += np.asarray(grid.resize((N, N), Image.BICUBIC)) * share
        cells, share = cells * 2, share / 2
    return total / 1.5


def drop(field, cx, cy, along, across, angle):
    """Adds a drop to `field`, which is how deep in the blood a place is: 1 in a drop's middle, 0 at its edge."""
    c, s = np.cos(angle), np.sin(angle)
    u, v = (x - cx) * c + (y - cy) * s, -(x - cx) * s + (y - cy) * c
    np.maximum(field, 1 - np.hypot(u / along, v / across), out=field)


def blood(name, field, rng):
    # The edge is a pixel or two wide, and the rim is darker, as it is where blood dries first.
    field = field + noise(rng, 14) * 0.05
    alpha = np.clip(field / 0.035, 0, 1)
    thick = np.clip(field / 0.5, 0, 1)
    rim = np.exp(-(np.clip(field, 0, None) / 0.05) ** 2)
    shade = 1 - 0.45 * thick - 0.25 * rim
    fade = np.clip((1 - np.maximum(np.abs(x), np.abs(y))) / 0.04, 0, 1)
    save(name, shade, alpha * fade)


def splat(name, seed):
    rng = np.random.default_rng(seed)
    field = np.full((N, N), -1.0)
    warp = noise(rng, 5)
    body = 1 - np.hypot(x / 0.17, (y - 0.24) / 0.27) + warp * 0.9 + noise(rng, 11) * 0.5
    np.maximum(field, body, out=field)
    for _ in range(13):  # streaks, thrown up the picture
        angle = -np.pi / 2 + rng.normal(0, 0.32)
        far = rng.uniform(0.1, 1.0)
        drop(field, np.cos(angle) * far, 0.3 + np.sin(angle) * far, rng.uniform(0.1, 0.24), rng.uniform(0.018, 0.05), angle)
    for _ in range(80):  # drops, smaller the farther they went
        angle = -np.pi / 2 + rng.normal(0, 0.75)
        far = rng.uniform(0.05, 1.2)
        size = rng.uniform(0.012, 0.05) * (1.35 - far)
        drop(field, np.cos(angle) * far, 0.3 + np.sin(angle) * far, size * rng.uniform(1, 2.4), size, angle)
    blood(name, field, rng)


def pool(name, seed):
    rng = np.random.default_rng(seed)
    field = 0.72 - np.hypot(x, y) + noise(rng, 4) * 0.3
    for _ in range(14):
        angle, far = rng.uniform(0, 2 * np.pi), rng.uniform(0.7, 0.92)
        size = rng.uniform(0.012, 0.045)
        drop(field, np.cos(angle) * far, np.sin(angle) * far, size, size, 0)
    blood(name, field, rng)


def scorch(seed):
    rng = np.random.default_rng(seed)
    r, turn = np.hypot(x, y), np.arctan2(y, x)
    rays = sum(np.cos(turn * k + rng.uniform(0, 6.28)) * a for k, a in ((5, 0.06), (9, 0.07), (17, 0.07), (31, 0.05)))
    alpha = np.clip(1.05 - (r + rays * r + noise(rng, 8) * 0.13) / 0.6, 0, 1) ** 0.8
    ash = np.clip(1 - r / 0.3 + noise(rng, 10) * 0.5, 0, 1)
    save("Scorch", 0.05 + 0.06 * ash, np.clip(alpha * 1.15, 0, 0.94))


def spread(seed):
    """The blood on the zombies: how soon a place is covered, a small picture that repeats, its shades evenly shared out."""
    rng, n = np.random.default_rng(seed), 128
    waves = np.fft.fftfreq(n) * n
    far = np.hypot(*np.meshgrid(waves, waves))
    field = np.fft.ifft2(np.fft.fft2(rng.normal(size=(n, n))) * np.where((far >= 2) & (far < 24), 1 / np.maximum(far, 1) ** 1.5, 0)).real
    even = field.ravel().argsort().argsort().reshape(n, n) / (n * n - 1)
    Image.fromarray((np.round(even * 63) * 255 / 63).astype(np.uint8), "L").save(os.path.join(OUT, "Blood_Noise.png"), optimize=True)
    print("Blood_Noise")


def save(name, shade, alpha):
    # Few shades, as they compress well and a stain is small on the screen; the shade under no alpha is one.
    image = np.empty((N, N, 2), np.uint8)
    image[..., 1] = np.round(np.clip(alpha, 0, 1) * 15) * 17
    image[..., 0] = np.where(image[..., 1] == 0, 128, np.round(np.clip(shade, 0, 1) * 31) * 255 / 31)
    Image.fromarray(image, "LA").save(os.path.join(OUT, name + ".png"), optimize=True)
    print(name)


for i in range(4):
    splat(f"Blood_Splat_{i}", 40 + i)
for i in range(2):
    pool(f"Blood_Pool_{i}", 60 + i)
scorch(80)
spread(90)
