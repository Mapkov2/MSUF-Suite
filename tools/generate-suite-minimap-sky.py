"""Generate the original sky artwork of the minimap day/night dial.

MSUF_Suite/Core/MinimapSky.lua paints WoW Forever's day/night ring (and its
minimap preview) with these layers. The moon keeps its own colours; every
other file is a white alpha mask that the painter tints. Rain, snow, sand
and haze repeat seamlessly along the direction they scroll (one period is
half the long side), so a looping translation of one period never shows a
seam. Run with Pillow from the repository root; runtime does not depend on
Python.
"""
from pathlib import Path
from random import Random
from struct import pack
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[1] / "MSUF_Suite_Modules" / "Media" / "Minimap"
OUT.mkdir(parents=True, exist_ok=True)
SCALE = 4  # supersampling before the final LANCZOS reduction


def save(image, name, size):
    resized = image.resize(size, Image.Resampling.LANCZOS)
    # Match the Suite's existing WoW-tested TGA files exactly: uncompressed
    # top-left BGRA pixels, eight alpha bits, and no TGA 2.0 footer.
    header = bytes((0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0)) + pack("<HHBB", size[0], size[1], 32, 0x28)
    (OUT / name).write_bytes(header + resized.tobytes("raw", "BGRA"))


def white(alpha):
    """A white image whose alpha channel is the given L-mode mask."""
    image = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
    image.putalpha(alpha)
    return image


def wrapped_blur(mask, radius):
    """Blur a periodic mask without seams: blur a 3x3 tiling, keep the centre."""
    width, height = mask.size
    tiled = Image.new("L", (width * 3, height * 3))
    for i in range(3):
        for j in range(3):
            tiled.paste(mask, (i * width, j * height))
    blurred = tiled.filter(ImageFilter.GaussianBlur(radius))
    return blurred.crop((width, height, width * 2, height * 2))


def periodic(draw_one, period, vertical, seed, count, blur):
    """Draws count shapes on one square period with wrap-around."""
    mask = Image.new("L", (period, period))
    draw = ImageDraw.Draw(mask)
    rng = Random(seed)
    for _ in range(count):
        shape = draw_one(rng, period, period)
        for offset in (-period, 0, period):
            dx, dy = (0, offset) if vertical else (offset, 0)
            shape(draw, dx, dy)
    return wrapped_blur(mask, blur)


def save_tile(mask, name, vertical):
    """Reduces one period seamlessly (from a 3x3 tiling) and saves two of it."""
    side = 64
    tiled = Image.new("L", (mask.width * 3, mask.height * 3))
    for i in range(3):
        for j in range(3):
            tiled.paste(mask, (i * mask.width, j * mask.height))
    reduced = tiled.resize((side * 3, side * 3), Image.Resampling.LANCZOS).crop((side, side, side * 2, side * 2))
    full = Image.new("L", (side, side * 2) if vertical else (side * 2, side))
    full.paste(reduced, (0, 0))
    full.paste(reduced, (0, side) if vertical else (side, 0))
    save(white(full), name, full.size)


# Moon: a pale crescent, lit from the right, with a soft halo (64x64).
def moon():
    size = 64 * SCALE * 2
    centre = size / 2
    radius = size * 0.34
    disc = Image.new("L", (size, size))
    ImageDraw.Draw(disc).ellipse((centre - radius, centre - radius, centre + radius, centre + radius), fill=255)
    cut = Image.new("L", (size, size))
    cx, cy, cr = centre - radius * 0.52, centre - radius * 0.18, radius * 0.92
    ImageDraw.Draw(cut).ellipse((cx - cr, cy - cr, cx + cr, cy + cr), fill=255)
    crescent = ImageChops.subtract(disc, cut).filter(ImageFilter.GaussianBlur(SCALE * 0.6))
    shade = Image.linear_gradient("L").rotate(90).resize((size, size))
    lit = Image.new("RGBA", (size, size), (238, 236, 255, 255))
    dim = Image.new("RGBA", (size, size), (162, 160, 226, 255))
    body = Image.composite(lit, dim, shade)
    craters = Image.new("L", (size, size))
    draw = ImageDraw.Draw(craters)
    for fx, fy, fr in ((0.66, 0.40, 0.05), (0.70, 0.62, 0.04), (0.58, 0.74, 0.03)):
        x, y, r = size * fx, size * fy, size * fr
        draw.ellipse((x - r, y - r, x + r, y + r), fill=70)
    craters = craters.filter(ImageFilter.GaussianBlur(SCALE))
    body = Image.composite(Image.new("RGBA", (size, size), (140, 136, 205, 255)), body, craters)
    body.putalpha(crescent)
    halo_mask = crescent.filter(ImageFilter.GaussianBlur(size * 0.05)).point(lambda value: value * 0.55)
    halo = Image.new("RGBA", (size, size), (190, 200, 255, 0))
    halo.putalpha(halo_mask)
    image = Image.alpha_composite(halo, body)
    save(image, "SkyMoon.tga", (64, 64))


# Stars: small points and a few four-pointed sparkles (128x128).
def stars():
    size = 128 * SCALE
    mask = Image.new("L", (size, size))
    draw = ImageDraw.Draw(mask)
    rng = Random(41)
    for _ in range(46):
        x, y = rng.uniform(6, size - 6), rng.uniform(6, size - 6)
        r = rng.choice((1.0, 1.4, 1.8, 2.4)) * SCALE * 0.7
        draw.ellipse((x - r, y - r, x + r, y + r), fill=rng.randint(150, 255))
    for _ in range(6):
        x, y = rng.uniform(16, size - 16), rng.uniform(16, size - 16)
        arm, half = rng.uniform(5, 8) * SCALE, SCALE * 0.6
        draw.polygon([(x - arm, y), (x - half, y - half), (x, y - arm), (x + half, y - half),
                      (x + arm, y), (x + half, y + half), (x, y + arm), (x - half, y + half)], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(SCALE * 0.45))
    save(white(mask), "SkyStars.tga", (128, 128))


# Clouds: a band of soft puffs along the lower half, shaded underneath (128x64).
def clouds():
    width, height = 128 * SCALE, 64 * SCALE
    mask = Image.new("L", (width, height))
    draw = ImageDraw.Draw(mask)
    rng = Random(7)
    # Two rows: large low puffs, then smaller ones on top of them.
    for row, count, low, high, size in ((0, 7, 0.74, 0.9, 0.13), (1, 9, 0.52, 0.7, 0.085)):
        for i in range(count):
            x = width * (i + rng.uniform(0.15, 0.85)) / count
            y = height * rng.uniform(low, high)
            rx = width * size * rng.uniform(0.8, 1.2)
            ry = rx * rng.uniform(0.55, 0.75) * (2 if row == 0 else 1.6) * height / width
            draw.ellipse((x - rx, y - ry, x + rx, y + ry), fill=rng.randint(200, 255) if row else 255)
    mask = mask.filter(ImageFilter.GaussianBlur(SCALE * 1.6))
    shade = Image.linear_gradient("L").resize((width, height)).point(lambda value: 255 - value * 0.35)
    tone = Image.merge("RGB", (shade, shade, shade)).convert("RGBA")
    tone.putalpha(mask)
    save(tone, "SkyClouds.tga", (128, 64))


# Rain: slanted streaks; repeats every 64 rows (64x128).
def rain():
    def streak(rng, width, height):
        x, y = rng.uniform(0, width), rng.uniform(0, height)
        length, lean = rng.uniform(9, 16) * SCALE, rng.uniform(2.5, 4) * SCALE
        alpha, thickness = rng.randint(150, 255), max(1, round(SCALE * rng.uniform(0.7, 1.1)))

        def shape(draw, dx, dy):
            draw.line((x + dx, y + dy, x + dx - lean, y + dy + length), fill=alpha, width=thickness)
        return shape
    save_tile(periodic(streak, 64 * SCALE, True, 11, 26, SCALE * 0.4), "SkyRain.tga", True)


# Snow: round flakes of a few sizes; repeats every 64 rows (64x128).
def snow():
    def flake(rng, width, height):
        x, y = rng.uniform(0, width), rng.uniform(0, height)
        r, alpha = rng.choice((1.2, 1.6, 2.2, 2.8)) * SCALE, rng.randint(170, 255)

        def shape(draw, dx, dy):
            draw.ellipse((x + dx - r, y + dy - r, x + dx + r, y + dy + r), fill=alpha)
        return shape
    save_tile(periodic(flake, 64 * SCALE, True, 23, 22, SCALE * 0.5), "SkySnow.tga", True)


# Sand: long thin wisps; repeats every 64 columns (128x64).
def sand():
    def wisp(rng, width, height):
        x, y = rng.uniform(0, width), rng.uniform(0, height)
        length, rise = rng.uniform(18, 34) * SCALE, rng.uniform(-3, 3) * SCALE
        alpha, thickness = rng.randint(160, 255), max(1, round(SCALE * rng.uniform(1.4, 2.4)))

        def shape(draw, dx, dy):
            draw.line((x + dx, y + dy, x + dx + length, y + dy + rise), fill=alpha, width=thickness)
        return shape
    save_tile(periodic(wisp, 64 * SCALE, False, 31, 24, SCALE * 0.6), "SkySand.tga", False)


# Haze: wide soft fog bands; repeats every 64 columns (128x64).
def haze():
    def band(rng, width, height):
        x, y = rng.uniform(0, width), rng.uniform(0, height)
        rx, ry, alpha = rng.uniform(14, 26) * SCALE, rng.uniform(3, 6) * SCALE, rng.randint(120, 220)

        def shape(draw, dx, dy):
            draw.ellipse((x + dx - rx, y + dy - ry, x + dx + rx, y + dy + ry), fill=alpha)
        return shape
    save_tile(periodic(band, 64 * SCALE, False, 47, 16, SCALE * 4), "SkyHaze.tga", False)


moon()
stars()
clouds()
rain()
snow()
sand()
haze()
