"""Writes the marker under the hero, assets/keep/Marker_*.png: two rings, a circle of runes between them, and two chevrons, white, their shape in the alpha.

    python3 tools/gen_hero_marker.py <Fantasy Props MegaKit>

The runes are the pack's.
Each picture is SIZE meters across, the hero in the middle, and a chevron points at the picture's lower edge (+z). Requires NumPy and Pillow.
"""
import os

import arguments

parser = arguments.Parser(__doc__, __file__, requires=("numpy", "PIL"))
parser.add_argument("pack", metavar="PACK", help="the Fantasy Props MegaKit's folder")
args = parser.parse()

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "keep")
SIZE, N = 2.4, 512
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * SIZE - SIZE / 2
FEATHER = SIZE / N * 1.5


def inside(distance):
    return np.clip(0.5 - distance / FEATHER, 0, 1)


def ring(radius, width):
    return inside(np.abs(np.hypot(x, y) - radius) - width / 2)


def chevron(tip, wide, thick):
    """Returns a chevron whose tip is `tip` meters out, `wide` across, its arms `thick` along the way it points."""
    slope = 0.75
    front = y - (tip - np.abs(x) * slope)
    return inside(np.maximum(np.maximum(front, -front - thick), np.abs(x) - wide / 2))


def save(name, alpha):
    image = np.full((N, N, 4), 255, np.uint8)
    image[..., 3] = (np.clip(alpha, 0, 1) * 255).astype(np.uint8)
    Image.fromarray(image, "RGBA").save(os.path.join(OUT, f"Marker_{name}.png"))


save("Ring", np.maximum(ring(0.56, 0.022), ring(0.8, 0.022)))
runes = next(os.path.join(d, "T_Runes.png") for d, _, files in os.walk(args.pack) if "T_Runes.png" in files and "Textures" in d)  # white on black there, in the alpha elsewhere
# In the pack's picture the runes' middles are 0.76 of the way out from its middle; here they are 0.68 m out.
runes = Image.open(runes).convert("L").resize((round(N * 2 * 0.68 / 0.76 / SIZE),) * 2, Image.LANCZOS)
band = Image.new("L", (N, N))
band.paste(runes, ((N - runes.width) // 2,) * 2)
save("Runes", np.asarray(band) / 255)
save("Moving", chevron(0.99, 0.3, 0.12))
save("Facing", chevron(1.17, 0.22, 0.07))
