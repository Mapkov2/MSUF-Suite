"""Generate the eight original minimap glyphs on a 4 x 2 BGRA atlas."""
import argparse
import io
import math
from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "MSUF_Suite/Media/MinimapSymbols.tga"
S = 6
INK = "#101525"
PAPER = "#fff6da"
GOLD = "#ffca69"
ICE = "#8ff1e3"


def symbol(n):
    tile = Image.new("RGBA", (64 * S, 64 * S))
    d = ImageDraw.Draw(tile)

    def xy(values):
        return tuple(round(v * S) for v in values)

    def stroke(points, color=PAPER, width=4):
        d.line(xy(points), fill=color, width=round(width*S), joint="curve")
        for x, y in (points[:2], points[-2:]):
            circle(x, y, width/2, color)

    def poly(points, color):
        d.polygon(xy(points), fill=color)

    def circle(x, y, r, color, width=0):
        d.ellipse(xy((x-r, y-r, x+r, y+r)), fill=None if width else color,
                  outline=color, width=round(width*S))

    def panel(box, radius, fill):
        d.rounded_rectangle(xy(box), round(radius*S), fill=fill)

    panel((0, 0, 64, 64), 10, "#080b13")
    panel((2, 2, 62, 62), 9, "#74644d")
    panel((4, 4, 60, 60), 8, "#161c2a")
    for y in range(5, 58):
        t = ((58-y)/53)**2
        pad = max(0, 10-y)
        d.line(xy((5+pad, y, 59-pad, y)), fill=(15+int(t*32), 19+int(t*33), 30+int(t*37)), width=S)
    stroke((11, 3, 53, 3), "#bfa575", 1.5)

    if n == 0:  # Lens
        stroke((37, 37, 49, 49), GOLD, 8)
        circle(27, 27, 14, "#1c4656")
        circle(27, 27, 14, PAPER, 5)
        stroke((21, 26, 23, 22, 27, 20), ICE, 3)
    elif n == 1:  # Compass
        circle(32, 32, 20, "#d4ae69", 3)
        for k in range(4):
            x, y = math.cos(k*math.pi/2), math.sin(k*math.pi/2)
            stroke((32+16*x, 32+16*y, 32+22*x, 32+22*y), PAPER, 3)
        poly((45, 13, 39, 36, 19, 51, 25, 28), PAPER)
        poly((45, 13, 39, 36, 25, 28), "#ff9960")
        circle(32, 32, 3.5, INK)
    elif n == 2:  # Waypoint
        circle(32, 26, 16, GOLD)
        poly((18, 33, 46, 33, 32, 53), GOLD)
        circle(32, 26, 8, INK)
        circle(32, 26, 4, PAPER)
    elif n == 3:  # Reticle
        circle(32, 32, 16, ICE, 4)
        for dx, dy in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            stroke((32+10*dx, 32+10*dy, 32+22*dx, 32+22*dy), PAPER, 4)
        circle(32, 32, 4, GOLD)
    else:  # Bound pages share a silhouette, even at minimap size.
        header = ("#df4939", "#138e96", "#6361c0", "#ac5723")[n-4]
        page = (PAPER, "#ccfffa", "#202850", "#542820")[n-4]
        panel((9, 13, 55, 55), 5, PAPER)
        panel((11, 20, 53, 53), 4, page)
        panel((9, 12, 55, 25), 3, header)
        for x in (21, 43):
            stroke((x, 10, x, 18), INK, 9)
            stroke((x, 9, x, 17), PAPER, 5)
        if n == 4:
            for y in (33, 45):
                for x in (19, 32, 45):
                    panel((x-4, y-4, x+4, y+4), 1, header if (x, y) == (32, 45) else INK)
        elif n == 5:
            circle(32, 39, 12, INK, 3.5)
            stroke((32, 33, 32, 39, 37, 42), INK, 3.5)
        elif n == 6:
            circle(30, 39, 12, PAPER)
            circle(36, 36, 10, page)
            poly((42, 27, 44, 32, 49, 34, 44, 36, 42, 41, 40, 36, 35, 34, 40, 32), ICE)
        else:
            poly((32, 26, 36, 34, 46, 35, 39, 42, 41, 51, 32, 46, 23, 51, 25, 42, 18, 35, 28, 34), GOLD)
    return tile.resize((64, 64), Image.Resampling.LANCZOS)


def build():
    atlas = Image.new("RGBA", (256, 128))
    for n in range(8):
        atlas.paste(symbol(n), (64*(n%4), 64*(n//4)))
    data = io.BytesIO()
    atlas.save(data, format="TGA")
    return data.getvalue()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check:
        if OUT.read_bytes() != build():
            raise SystemExit("MinimapSymbols.tga needs rebuilding")
    else:
        OUT.write_bytes(build())
