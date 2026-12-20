"""Generate the Skin's sliced corner textures in MSUF_Suite_Skin/Media/Shapes.

Each asset is a white rounded rectangle that fills its whole square texture.
Families are superellipse corners: round (n=2), continuous (n=4) and
squircle (n=6). A fill is the solid shape; an edgeN asset is the N-pixel rim
between the shape and its parallel curve N pixels further in. Shapes are
drawn at SUPERSAMPLE times the size and reduced with Lanczos.

The slanted families are polygons: slant1 cuts the top-left and bottom-right
corners at 45 degrees (cut = radius), slant2 the top-right and bottom-left.
slantcap1/2 are the matching control caps, as wide and tall as the pills
(2h x h) with parallelogram ends h/2 wide.

square_r0 is the Shapes page's own Square: a 20 px box without a corner,
sliced like the 4-8 px assets, so a window or control has no rounding at all.

The minimap masks (MSUF_Suite_Modules/Media/Minimap, MSUF_Suite/Core/MinimapStyle.lua)
are one 128 px square each that stretches over the whole map: rounded in the
Skin's default continuous family or slanted, corners of the Skin's window
radii per strength step at the default 190 px map, named by that radius and
written as the minimap's other TGA masks.

Usage:
  python tools/generate-shape-corners.py              write the window radii
  python tools/generate-shape-corners.py --radius 16  write one radius
  python tools/generate-shape-corners.py --slanted    write every slanted asset
  python tools/generate-shape-corners.py --minimap    write the minimap masks
  python tools/generate-shape-corners.py --square     write the own Square assets
  python tools/generate-shape-corners.py --focus 6    write one radius' focus cutouts from its fills
  python tools/generate-shape-corners.py --check      check the shape and focus assets
"""

import argparse
import bisect
import math
import struct
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageOps

ROOT = Path(__file__).resolve().parents[1]
SHAPES = ROOT / "MSUF_Suite_Skin" / "Media" / "Shapes"
MINIMAP = ROOT / "MSUF_Suite_Modules" / "Media" / "Minimap"
FAMILIES = {"round": 2.0, "continuous": 4.0, "squircle": 6.0}
SLANTED = ("slant1", "slant2")
CAPS = ("slantcap1", "slantcap2")
BORDERS = (1, 2)
SUPERSAMPLE = 16
# The 4-12 px radii are the original factory assets.
FACTORY_RADII = (4, 6, 8, 12)
WINDOW_RADII = (16, 20, 24)
FOCUS_RADII = (6, 8, 12) + WINDOW_RADII
# Geometry.lua NS.ShapeRadii and the pill heights.
SLANTED_RADII = FACTORY_RADII + WINDOW_RADII
CAP_HEIGHTS = (20, 24, 28, 32)
# The Skin's window corners per strength step (Geometry.lua SUITE_WINDOW_RADII).
MINIMAP_RADII = {"rounded": (6, 8, 16, 20, 24), "slanted": (8, 12, 16, 20, 24)}
MINIMAP_SIZE, MINIMAP_DEFAULT_MAP = 128, 190
# Mean and worst alpha difference a regenerated factory asset may show.
CHECK_MEAN_LIMIT = 1.0
CHECK_PEAK_LIMIT = 12


def texture_size(radius):
    """Return the square texture size. Geometry.lua slices it at (size - 1) / 2."""
    return 20 if radius <= 8 else 2 * radius + 8


def inside(x, y, size, radius, exponent):
    """Whether a point lies inside the rounded rectangle of this size."""
    if radius <= 0:
        return 0 <= x <= size and 0 <= y <= size
    dx = max(radius - x, x - (size - radius), 0.0)
    dy = max(radius - y, y - (size - radius), 0.0)
    if dx == 0.0 or dy == 0.0:
        return dx <= radius and dy <= radius and 0 <= x <= size and 0 <= y <= size
    return (dx / radius) ** exponent + (dy / radius) ** exponent <= 1.0


CURVE_STEPS = 720


def corner_offset(radius, exponent, border, angle):
    """Point of the top-left corner curve moved `border` along its inward normal."""
    cos, sin = math.cos(angle), math.sin(angle)
    dx = radius * cos ** (2.0 / exponent)
    dy = radius * sin ** (2.0 / exponent)
    # Gradient of (dx / r)^n + (dy / r)^n; it points away from the center.
    gx, gy = dx ** (exponent - 1.0), dy ** (exponent - 1.0)
    length = math.hypot(gx, gy) or 1.0
    return radius - dx + border * gx / length, radius - dy + border * gy / length


class InnerCurve:
    """Region bounded by the parallel curve `border` pixels inside the shape.

    The top-left curve runs from (border, radius) to (radius, border) with x
    rising as y falls, so one x per height describes it. Other corners fold
    onto it by symmetry.
    """

    def __init__(self, size, radius, exponent, border):
        self.size, self.radius, self.border = size, radius, border
        samples = [corner_offset(radius, exponent, border, math.pi / 2 * step / CURVE_STEPS)
                   for step in range(CURVE_STEPS + 1)]
        samples.sort(key=lambda point: point[1])
        self.heights = [point[1] for point in samples]
        self.widths = [point[0] for point in samples]

    def boundary(self, y):
        index = bisect.bisect_left(self.heights, y)
        if index <= 0:
            return self.widths[0]
        if index >= len(self.heights):
            return self.widths[-1]
        y0, y1 = self.heights[index - 1], self.heights[index]
        x0, x1 = self.widths[index - 1], self.widths[index]
        return x0 if y1 == y0 else x0 + (x1 - x0) * (y - y0) / (y1 - y0)

    def contains(self, x, y):
        x, y = min(x, self.size - x), min(y, self.size - y)
        if x < self.border or y < self.border:
            return False
        if x >= self.radius or y >= self.radius:
            return True
        return x >= self.boundary(y)


def render(size, radius, exponent, border):
    """Render one fill (border 0) or rim asset as an RGBA image."""
    scale = SUPERSAMPLE
    big = size * scale
    mask = Image.new("L", (big, big), 0)
    pixels = mask.load()
    inner = InnerCurve(size, radius, exponent, border) if border > 0 else None
    for py in range(big):
        y = (py + 0.5) / scale
        for px in range(big):
            x = (px + 0.5) / scale
            if inside(x, y, size, radius, exponent) and not (inner and inner.contains(x, y)):
                pixels[px, py] = 255
    alpha = mask.resize((size, size), Image.LANCZOS)
    image = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    image.putalpha(alpha)
    return image


def asset_name(family, radius, border):
    suffix = "fill" if border == 0 else "edge%d" % border
    return "%s_r%d_%s.png" % (family, radius, suffix)


def assets(radii):
    for family, exponent in FAMILIES.items():
        for radius in radii:
            for border in (0,) + BORDERS:
                yield family, exponent, radius, border


def slant_outline(family, width, height, cut):
    """Corners of a slanted shape, clockwise on screen (y grows down); the 2 families mirror the 1s."""
    if family in CAPS:
        points = [(cut, 0), (width, 0), (width - cut, height), (0, height)]
    else:
        points = [(cut, 0), (width, 0), (width, height - cut), (width - cut, height), (0, height), (0, cut)]
    if family.endswith("2"):
        points = [(width - x, y) for x, y in reversed(points)]
    return points


def inset(points, border):
    """The convex polygon `border` pixels further in: each side moves inward along its normal."""
    lines = []
    for index, (x0, y0) in enumerate(points):
        x1, y1 = points[(index + 1) % len(points)]
        dx, dy = x1 - x0, y1 - y0
        length = math.hypot(dx, dy)
        # Clockwise with y down: (-dy, dx) points inside.
        lines.append((x0 - dy / length * border, y0 + dx / length * border, dx, dy))
    corners = []
    for index, (bx, by, bdx, bdy) in enumerate(lines):
        ax, ay, adx, ady = lines[index - 1]
        t = ((bx - ax) * bdy - (by - ay) * bdx) / (adx * bdy - ady * bdx)
        corners.append((ax + adx * t, ay + ady * t))
    return corners


def render_slanted(family, width, height, cut, border):
    """Render one slanted fill (border 0) or rim asset as an RGBA image."""
    scale = SUPERSAMPLE
    mask = Image.new("L", (width * scale, height * scale), 0)
    draw = ImageDraw.Draw(mask)
    outline = slant_outline(family, width, height, cut)
    draw.polygon([(x * scale, y * scale) for x, y in outline], fill=255)
    if border:
        draw.polygon([(x * scale, y * scale) for x, y in inset(outline, border)], fill=0)
    image = Image.new("RGBA", (width, height), (255, 255, 255, 0))
    image.putalpha(mask.resize((width, height), Image.LANCZOS))
    return image


def slanted_assets(radii, caps):
    """(name, family, width, height, cut, border) of each slanted asset; boxes size like the round ones."""
    for family in SLANTED:
        for radius in radii:
            size = texture_size(radius)
            for border in (0,) + BORDERS:
                yield asset_name(family, radius, border), family, size, size, radius, border
    for family in CAPS if caps else ():
        for height in CAP_HEIGHTS:
            for border in (0,) + BORDERS:
                name = "%s_h%d_%s.png" % (family, height, "fill" if border == 0 else "edge%d" % border)
                yield name, family, height * 2, height, height // 2, border


def square_assets():
    """(name, image) of the own Square fill and rims."""
    for border in (0,) + BORDERS:
        yield asset_name("square", 0, border), render(texture_size(0), 0, FAMILIES["round"], border)


def minimap_assets():
    """(name, image) of each minimap mask: Rounded<radius>, Slant1_<radius>, Slant2_<radius>."""
    scale = MINIMAP_SIZE / MINIMAP_DEFAULT_MAP
    for suffix, border in (("", 0), ("Rim", 1)):
        for radius in MINIMAP_RADII["rounded"]:
            yield "Rounded%d%s.tga" % (radius, suffix), render(MINIMAP_SIZE, radius * scale, FAMILIES["continuous"], border)
        for radius in MINIMAP_RADII["slanted"]:
            for family in SLANTED:
                image = render_slanted(family, MINIMAP_SIZE, MINIMAP_SIZE, radius * scale, border)
                yield "%s_%d%s.tga" % (family.capitalize(), radius, suffix), image


def write_tga(path, image):
    """Uncompressed top-left BGRA without a footer, as tools/tests/suite_minimap_artwork_smoke.py checks the masks."""
    header = bytes((0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0)) + struct.pack("<HHBB", image.width, image.height, 32, 0x28)
    path.write_bytes(header + image.tobytes("raw", "BGRA"))


def write(radii):
    for family, exponent, radius, border in assets(radii):
        path = SHAPES / asset_name(family, radius, border)
        image = render(texture_size(radius), radius, exponent, border)
        image.save(path, optimize=True)
        print("wrote", path.relative_to(ROOT))


def write_slanted(radii, caps):
    for name, family, width, height, cut, border in slanted_assets(radii, caps):
        render_slanted(family, width, height, cut, border).save(SHAPES / name, optimize=True)
        print("wrote", (SHAPES / name).relative_to(ROOT))


def focus_cutouts(radii, verify=False, families=tuple(FAMILIES) + SLANTED):
    passed = True
    for family in families:
        for radius in radii:
            fill = SHAPES / asset_name(family, radius, 0)
            path = SHAPES / ("%s_r%d_outside.png" % (family, radius))
            with Image.open(fill) as source:
                alpha = ImageOps.invert(source.convert("RGBA").getchannel("A"))
            if verify:
                matches = False
                if path.is_file():
                    with Image.open(path) as cutout:
                        matches = cutout.size == alpha.size and cutout.convert("RGBA").getchannel("A").tobytes() == alpha.tobytes()
                passed = passed and matches
                print("ok  " if matches else "FAIL", path.name)
            else:
                image = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
                image.putalpha(alpha)
                image.save(path, optimize=True)
                print("wrote", path.relative_to(ROOT))
    return passed


def matches(name, made, folder=SHAPES):
    """Whether the checked-in asset `name` is the regenerated image within the factory tolerance."""
    tracked = Image.open(folder / name).convert("RGBA").getchannel("A")
    if tracked.size != made.size:
        print("FAIL", name, "size", tracked.size, "expected", made.size)
        return False
    diffs = [abs(a - b) for a, b in zip(tracked.tobytes(), made.getchannel("A").tobytes())]
    mean, peak = sum(diffs) / len(diffs), max(diffs)
    verdict = "ok" if mean <= CHECK_MEAN_LIMIT and peak <= CHECK_PEAK_LIMIT else "FAIL"
    print("%-4s %-28s mean %.2f peak %d" % (verdict, name, mean, peak))
    return verdict == "ok"


def check():
    passed = True
    for family, exponent, radius, border in assets(FACTORY_RADII + WINDOW_RADII):
        size = texture_size(radius)
        passed = matches(asset_name(family, radius, border), render(size, radius, exponent, border)) and passed
    for name, family, width, height, cut, border in slanted_assets(SLANTED_RADII, True):
        passed = matches(name, render_slanted(family, width, height, cut, border)) and passed
    for name, image in square_assets():
        passed = matches(name, image) and passed
    for name, image in minimap_assets():
        passed = matches(name, image, MINIMAP) and passed
    return focus_cutouts(FOCUS_RADII, verify=True) and passed


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--radius", type=int, action="append",
                        help="radius to write (repeatable); default: the window radii")
    parser.add_argument("--slanted", action="store_true",
                        help="write only the slanted assets and their focus cutouts")
    parser.add_argument("--minimap", action="store_true", help="write only the minimap masks")
    parser.add_argument("--square", action="store_true", help="write only the own Square assets")
    parser.add_argument("--focus", type=int, action="append",
                        help="write only this radius' focus cutouts from its checked-in fills (repeatable)")
    parser.add_argument("--check", action="store_true",
                        help="compare regenerated shape and focus assets with the checked-in files")
    args = parser.parse_args()
    if args.check:
        return 0 if check() else 1
    if args.minimap:
        for name, image in minimap_assets():
            write_tga(MINIMAP / name, image)
            print("wrote", (MINIMAP / name).relative_to(ROOT))
        return 0
    if args.focus:
        focus_cutouts(tuple(args.focus))
        return 0
    if args.square:
        for name, image in square_assets():
            image.save(SHAPES / name, optimize=True)
            print("wrote", (SHAPES / name).relative_to(ROOT))
        return 0
    if args.slanted:
        write_slanted(SLANTED_RADII, True)
        focus_cutouts(FOCUS_RADII, families=SLANTED)
        return 0
    write(tuple(args.radius) if args.radius else WINDOW_RADII)
    focus_cutouts(tuple(radius for radius in args.radius if radius in FOCUS_RADII) if args.radius else FOCUS_RADII)
    return 0


if __name__ == "__main__":
    sys.exit(main())
