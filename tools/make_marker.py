"""Writes the marker under the hero, assets/keep/Marker_*.png: a ring and two chevrons, white, their shape in the alpha.

    python3 tools/make_marker.py

Each picture is SIZE meters across, the hero in the middle, and a chevron points at the picture's lower edge (+z). Requires NumPy and Pillow.
"""
import os

import numpy as np
from PIL import Image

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


save("Ring", ring(0.62, 0.035))
save("Moving", chevron(0.86, 0.3, 0.12))
save("Facing", chevron(1.08, 0.22, 0.07))
