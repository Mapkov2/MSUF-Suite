"""Bake white, tintable cursor masks with continuous coverage at small UI scales."""
import math
import struct
from pathlib import Path


def coverage(distance, blur):
    t = min(1.0, max(0.0, .5 - distance / blur))
    return t * t * (3 - 2 * t)


def surface(kind, x, y, thickness):
    if kind == "Stroke":
        # The line stretches along the horizontal axis. Feather both ends slightly.
        return 1, (1 - abs(x) ** 16) * (.7 * math.exp(-17*y*y) + .3 * math.exp(-5*y*y))
    r = math.hypot(x, y)
    if kind == "Disc":
        return 1, coverage(r - .91, .16)
    if kind.startswith("Arc"):
        # Native cooldown swipes take a whole texture, not an atlas region.
        half = .0525 * int(kind[3:] or 2)
        return 1, coverage(abs(r - (.945 - half)) - half, .083)
    # Cell 2 is the original mask. Extend only the inner edge, keeping
    # the gaps between neighboring segments open even at full thickness.
    inset = .05 * (thickness - 2)
    distance = max(0, r - .865, .865 - inset - r)
    if kind != "Thin":
        sector = math.tau / 20
        angle = abs((math.atan2(y, x) + sector/2) % sector - sector/2)
        distance = math.hypot(distance, .865 * max(0, angle - (.062 if kind == "Segments" else 0)))
    half = .066 if kind == "Dots" else .049
    ink = coverage(distance - half, .068)
    edge = coverage(distance - half - .048, .084)
    return ink, .76 * edge + .24 * ink


def render(kind):
    n = 64 if kind == "Stroke" else 128
    width = 4 * n if kind in ("Segments", "Thin", "Dots") else n
    data = bytearray(struct.pack("<BBB5xHHHHBB", 0, 0, 2, 0, 0, width, n, 32, 8))
    for j in range(n):
        for i in range(width):
            cell, x = divmod(i, n)
            color, opacity = surface(kind, (2*x+1)/n-1, (2*j+1)/n-1, cell + 1)
            c = round(color * 255)
            data.extend((c, c, c, round(opacity * 255)))
    return data


if __name__ == "__main__":
    media = Path(__file__).resolve().parents[1] / "MSUF_Suite" / "Media"
    for shape in ("Segments", "Thin", "Dots", "Arc1", "Arc", "Arc3", "Arc4", "Disc", "Stroke"):
        (media / f"Cursor{shape}.tga").write_bytes(render(shape))
