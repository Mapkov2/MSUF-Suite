"""One owner for WoW Forever's day/night sky and for the QoL card palette.

MSUF_Suite/Core/MinimapSky.lua paints the living sky in Blizzard's day/night
ring for the live minimap (MSUF_Suite_Minimap/DielSky.lua) and for the minimap
options preview (MSUF_Suite_Options/Pages/Minimap/MinimapPreviewExtras.lua,
which draws without the minimap addon). The painter returns on Retail before
it defines anything, so Retail neither loads nor shows a sky.
MSUF_Suite/Core/QoLCardPalette.lua colours the Quality of Life cards. Both load
with the core (the manifest's shared group) and exist once: no other Suite file
keeps a copy of either. The expansion shortcuts are a right-click menu on
Blizzard's expansion button (owner 2026-12-11): no card, in the game or the preview.
The behaviour is checked by suite_minimap_diel_sky_contract.lua (runtime) and
suite_minimap_basics_view_contract.lua (preview, both clients).

Usage: python tools/tests/suite_minimap_sky_owner_contract.py <repo root>
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve()
SKY, PALETTE = "Core/MinimapSky.lua", "Core/QoLCardPalette.lua"
RUNTIME = "MSUF_Suite_Minimap/DielSky.lua"
PREVIEW = "MSUF_Suite_Options/Pages/Minimap/MinimapPreviewExtras.lua"
BOOTSTRAP = "MSUF_Suite_QualityOfLife/Bootstrap.lua"
SHORTCUTS = "MSUF_Suite_QualityOfLife/MapLandingShortcuts.lua"
# Marks of the sky painter's own work: the ring and picture atlases, the sky's
# layers, its weather looks and its keyframes.
SKY_MARKS = ("UI-HUD-Minimap-Frame-Cycle", "UI-HUD-Minimap-DayCycle", "SkyStars", "SkyClouds", "SkyMoon",
             "SkyRain", "STORM_INTENSITY", "MOON.size")
# Marks of the card palette: the card alphas and the palette lookups.
PALETTE_MARKS = ("CARD_ALPHA", "looks[index] or looks[1]", "looks[config and config.look]")
PAINTER_CALLS = ("Sky.Build(", "Sky.Size(", "Sky.ReadWeather(", "Sky.ApplyWeather(", "Sky.Paint(")
failures = []


def check(ok, message):
    if not ok:
        failures.append(message)


def code(path):
    """The file without its comments."""
    text = (ROOT / path).read_text(encoding="utf-8")
    text = re.sub(r"--\[(=*)\[.*?\]\1\]", "", text, flags=re.S)
    return re.sub(r"--[^\n]*", "", text)


sources = {}
for folder in sorted(ROOT.glob("MSUF_Suite*")):
    if folder.is_dir():
        for path in folder.rglob("*.lua"):
            if "Libs" not in path.parts:
                rel = path.relative_to(ROOT).as_posix()
                sources[rel] = code(rel)

# Both helpers load with the core, as shared owners.
toc = (ROOT / "MSUF_Suite/MSUF_Suite_Mainline.toc").read_text(encoding="utf-8").splitlines()
loaded = [line.strip().replace("\\", "/") for line in toc if line.strip() and not line.startswith("#")]
manifest = json.loads((ROOT / "tools/suite_core_manifest.json").read_text(encoding="utf-8"))
for path in (SKY, PALETTE):
    check(path in loaded, "the core TOC does not load " + path)
    check(path in manifest["groups"]["shared"]["files"], path + " is not in the core manifest's shared group")
check(all(path in loaded and loaded.index(path) < loaded.index("Core/Suite.lua") for path in (SKY, PALETTE)),
      "the shared painters must load before Core/Suite.lua (the test worlds load the core up to it)")

# Retail: the painter's first statement returns before anything is defined.
sky = sources.get("MSUF_Suite/" + SKY, "")
statements = [line.strip() for line in sky.splitlines() if line.strip()]
check(statements[:2] == ["local _, NS = ...", "if not NS.Client.isForever then return end"],
      SKY + " must return on Retail before it defines anything")
check("NS.MinimapSky = Sky" in sky, SKY + " does not publish NS.MinimapSky")

# One copy of each helper.
for marks, owner, what in ((SKY_MARKS, "MSUF_Suite/" + SKY, "the day/night sky painter"),
                           (PALETTE_MARKS, "MSUF_Suite/" + PALETTE, "the QoL card palette")):
    for mark in marks:
        found = sorted(rel for rel, text in sources.items() if mark in text)
        check(found == [owner], "%s (%s) must live only in %s, found in %s" % (what, mark, owner, ", ".join(found)))
for rel, text in sources.items():
    check(not re.search(r"function S\.(QoLStyle|QoLPalette|QoLColor|PaintQoLCard)\b", text),
          rel + " defines a second copy of the QoL card palette")

# The runtime and the preview paint through the shared painter, and keep none of its work.
for path in (RUNTIME, PREVIEW):
    text = sources[path]
    for call in PAINTER_CALLS:
        check(call in text, "%s does not call the shared painter's %s" % (path, call))
    check("CreateAnimationGroup" not in text or path == PREVIEW, path + " builds sky animations of its own")
    check("SetGradient" not in text and "CreateMaskTexture" not in text, path + " paints a sky of its own")
check("local Sky = NS.MinimapSky" in sources[RUNTIME], RUNTIME + " does not take the core painter")
check("local Sky = Suite.MinimapSky" in sources[PREVIEW], PREVIEW + " does not take the core painter")
check("Sky.Motion(" in sources[PREVIEW], PREVIEW + " does not play the painter's weather motion")

check("local Palette = suite.QoLCardPalette" in sources[BOOTSTRAP]
      and "S.QoLStyle, S.QoLPalette, S.QoLColor, S.PaintQoLCard = Palette.Style, Palette.ByIndex, Palette.Color, "
          "Palette.Paint" in sources[BOOTSTRAP],
      BOOTSTRAP + " does not publish the core's QoL card palette")
# The expansion shortcuts draw nothing of their own: no shortcuts painter, card or frame.
for rel, text in sources.items():
    check("PaintShortcuts" not in text and "PaintQoLShortcuts" not in text, rel + " keeps a shortcuts card painter")
check("CreateFrame" not in sources[SHORTCUTS] and "S.QoLCard(" not in sources[SHORTCUTS],
      SHORTCUTS + " builds a frame of its own")
check("landingShortcuts" not in sources[PREVIEW], PREVIEW + " still draws the shortcuts card")

if failures:
    print("\n".join("FAIL " + failure for failure in failures))
    sys.exit(1)
print("Minimap day/night sky and QoL card palette: one shared owner each, Retail loads no sky passed")
