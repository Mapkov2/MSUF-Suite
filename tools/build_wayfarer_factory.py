"""Update the bundled Wayfarer preset from a local MSUFS3 export and build its media."""
import argparse
import struct
from copy import deepcopy
from pathlib import Path

from travel_presets import apply_travel_presets

from build_forever_factory_preview import decode, encode
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts
from build_modern_dark_factory import CORE, PRESETS, assignment, literal, write

FACTORY = PRESETS / "WayfarerFactory.lua"
BUNDLE_PREFIX = "MSUFS3:"
PARTS = (("Frames", "MSUF3:"), ("Module", "MSUFM1:MSUF3:"), ("Skin", "MSKIN1:"))
AURA_CLIENTS = b"_msufAuraClients"
GROUP_AURA_KEYS = (
    b"auras", b"privateAuras", b"spellIndicators", b"ciCustomTL", b"ciCustomTR", b"ciCustomBL",
    b"ciCustomBR", b"ciCustomC", b"ciSlotTL", b"ciSlotTR", b"ciSlotBL", b"ciSlotBR", b"ciSlotC",
)


def clear_ui_scale(general):
    """An export brings its author's UI scale, which MSUF applies as soon as the profile is active."""
    general[b"UIScale"] = {b"Scale": 1, b"_migratedFromGlobalPreset_v1": True, b"Enabled": False}
    general[b"globalUiScalePreset"] = b"auto"
    general[b"disableScaling"] = False
    general[b"msufUiScale"] = 1
    general.pop(b"uiScale", None)
    general.pop(b"globalUiScaleValue", None)


def without_ui_scale(frames):
    payloads = [frames[b"payload"]]
    if b"msuf6" in frames:
        payloads.append(frames[b"msuf6"][b"payload"])
    for payload in payloads:
        clear_ui_scale(payload[b"general"])
        # The exporter stamps its scaled UIParent height. Keep factory offsets
        # in UI units so the MSUF frames still line up with the Suite layout.
        for frame in payload.values():
            if isinstance(frame, dict) and frame.get(b"screenPositionMode") == b"relativeHeight":
                frame.pop(b"screenPositionHeight", None)
                frame.pop(b"screenPositionMode")
    return frames


def keep_retail_auras(frames, previous):
    native = frames.get(b"msuf6", frames)
    if native.get(b"auraClient") != b"Forever":
        return
    clients = native[b"payload"].setdefault(AURA_CLIENTS, {b"version": 1, b"clients": {}})[b"clients"]
    if b"Mainline" in clients:
        return
    old_native = previous.get(b"msuf6", previous)
    payload = old_native[b"payload"]
    if old_native.get(b"auraClient") == b"Forever":
        clients[b"Mainline"] = payload[AURA_CLIENTS][b"clients"][b"Mainline"]
        return
    # Early Wayfarer presets shipped a shared snapshot. Preserve the aura
    # settings it installed on Retail in the Core profile's per-client format.
    section = {b"auras3": payload[b"auras3"]}
    for unit in (b"gf_party", b"gf_raid", b"gf_mythicraid", b"gf_priority"):
        group = payload.get(unit, {})
        if entries := {key: group[key] for key in GROUP_AURA_KEYS if key in group}:
            section[unit] = entries
    clients[b"Mainline"] = section


def apply_bar_details(frames):
    """Match travel speed across the 218 and 318 unit bars, from each portrait inward."""
    for data in (frames, frames.get(b"msuf6")):
        if data is None:
            continue
        for unit, speed, strength in ((b"player", .65, .20), (b"target", .45, .15)):
            row = data[b"payload"][unit]
            row[b"healthTenths"] = row[b"powerTenths"] = True
            if unit == b"player":
                row[b"resourceTenths"] = True
            # Layer one carries the player plaque. On older hosts (and with
            # motion switched off), layer two must never cover the health fill.
            row.update({
                b"texLayer2Enabled": True, b"texLayer2SourceMode": b"CUSTOM",
                b"texLayer2CustomTexturePath": rb"Interface\AddOns\MSUF_Suite\Media\WayfarerClear.tga",
                b"texLayer2Motion": b"SWEEP", b"texLayer2MotionClip": True,
                b"texLayer2MotionReverse": unit == b"target", b"texLayer2MotionSpeed": speed,
                b"texLayer2MotionStrength": strength, b"texLayer2RoundedClip": True,
                b"texLayer2AnchorTarget": b"HEALTH", b"texLayer2ColorMode": b"CUSTOM",
                b"texLayer2ColorR": 1, b"texLayer2ColorG": .89, b"texLayer2ColorB": .68,
                b"texLayer2Visibility": b"ALWAYS", b"texLayer2BlendMode": b"BLEND",
            })


def apply_wayfarer_frames(frames):
    for data in (frames, frames.get(b"msuf6")):
        if data is None:
            continue
        payload = data[b"payload"]
        payload[b"focus"].update({b"point": b"TOPLEFT", b"relativePoint": b"TOPLEFT",
                                  b"offsetX": 234, b"offsetY": -144})
        # Let the portrait renderer choose the dragon by classification.
        payload[b"target"].update({
            b"portraitShape": b"BLIZZARD", b"portraitBlizzardElite": True,
            b"portraitDragonInInstances": True, b"portraitDragonArtwork": False,
            b"showEliteIcon": False,
            # Keep current HP above the highlight. Leave 71 units for the
            # number and its outline before the target name begins.
            b"directHealthLeftOffsetY": 4,
            b"directNameWidth": 192, b"directNameOffsetX": 12, b"directNameOffsetY": 12,
            # Center the combat icon and threat plate in the 20-unit health
            # strip. The left slant and the current HP label stay clear.
            b"combatStateIndicatorAnchor": b"LEFT", b"combatStateIndicatorSize": 14,
            b"combatStateIndicatorOffsetX": 20, b"combatStateIndicatorOffsetY": 2,
            b"threatIndicatorAnchor": b"LEFT", b"threatIndicatorSize": 11,
            b"threatIndicatorOffsetX": 40, b"threatIndicatorOffsetY": 2,
            # The gap to the player frame is 59 units at 1024 UI width.
            b"raidMarkerAnchor": b"LEFT", b"raidMarkerOffsetX": -20, b"raidMarkerOffsetY": 2,
            b"leaderIconAnchor": b"LEFT", b"leaderIconOffsetX": -40, b"leaderIconOffsetY": 2,
        })
        for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
            party = key == b"gf_party"
            payload[key].update({
                b"frameBarShape": b"SLANTED", b"slantedBarDirection": b"BOTH_UP",
                b"nameNoEllipsis": True, b"nameShortenEnabled": not party,
                b"nameMaxChars": 0 if party else 8, b"nameOffsetX": 23 if party else 6,
                b"borderEnabled": True, b"borderSize": 1, b"borderA": 1,
                b"borderR": .57, b"borderG": .446, b"borderB": .25,
            })
        # Swing timers are centered at -135 and -149, each 12 units tall.
        general = payload[b"general"]
        general.pop(b"castbarPlayerMatchWidth", None)
        general.update({
            b"castbarPlayerDetached": True, b"castbarPlayerAnchorToUtility": False,
            b"castbarPlayerMatchUnitWidth": False, b"castbarPlayerBarWidth": 196,
            b"castbarPlayerOffsetX": 0, b"castbarPlayerOffsetY": -171,
            b"castbarPlayerSpellNameMaxWidth": 100,
        })


def apply_wayfarer_modules(profile):
    suite = profile[b"profile"][b"suite"]
    modules = suite[b"modules"]
    apply_travel_presets(suite, classic=False)
    for key in (b"macroBuilder", b"combatPetStatus", b"questRewardValue", b"dialogKeys",
                b"merchantQuestNeeds", b"itemCounts", b"lootVendorRules", b"merchantLevel"):
        modules.setdefault(key, {})[b"enabled"] = True
    # R.ScreenPoint(3) is TOPLEFT. Even all twelve reminder buttons fit
    # above the player and left of the compass on a 1024-unit screen.
    modules[b"buffReminders"].update({
        b"point": 3, b"x": 64, b"y": -24, b"size": 24, b"spacing": 2, b"columns": 12,
        b"anchorTarget": b"", b"followCursor": False,
    })
    modules[b"navigationHUD"][b"compassStyle"] = 2
    modules[b"announcements"].update({
        b"animateBanner": True, b"bannerGleam": True, b"artStyle": 5, b"artOpacity": 95, b"duration": 3,
        b"levelClean": False, b"frameStyle": 3, b"frameOpacity": 65, b"y": -232,
        b"levelColor": b"ffda85", b"questColor": b"efc67d", b"zoneColor": b"f4e7ca",
    })
    # Keep combat information readable while the player is exploring.
    modules.setdefault(b"hudVisibility", {}).update({
        b"enabled": True, b"mode": 3, b"worldOnly": True, b"onTaxi": False,
        b"hover": True, b"opacity": 60, b"delay": 4, b"actionBars": True, b"damageMeter": True,
        b"dimMounted": True, b"mountedOpacity": 25, b"idleMotion": 45,
        b"healthAlert": True, b"healthThreshold": 30, b"priorityDebuffs": True,
        b"alertSize": 26, b"compactRaid": True, b"alertX": 0, b"alertY": -103,
        b"cooldownManager": False, b"dataTexts": False, b"procAlerts": False,
    })
    # The 200 x 34 warning fits between player resources and auras at 80%.
    modules[b"combatPetStatus"].update({
        b"point": 1, b"x": 80, b"y": -145, b"scale": 80, b"look": 6,
    })
    looks = suite[b"moduleLooks"]
    for key in (b"combatPetStatus", b"lootWindow", b"lootRolls"):
        looks.pop(key, None)
    looks.pop(b"damageMeter", None)
    # Center the native quest icon outside the upper-right corner, clear
    # of the name above the bar and the paired target chevrons at mid-height.
    plates = modules[b"nameplates"]
    # Reserve less space for packs, while preserving the selected plate's
    # footprint (0.92 x 1.20). Keep enemy players at their native scale.
    plates.update({b"enemyContextEnabled": True, b"enemyNpcScale": 92,
                   b"targetScaleEnabled": True, b"targetScalePercent": 120})
    for prefix in (b"enemy", b"neutral", b"friendlyNpc"):
        plates[prefix + b"QuestMarker"] = True
        plates[prefix + b"QuestMarkerAnchor"] = 4  # TOPRIGHT
        plates[prefix + b"QuestMarkerSize"] = 16
        plates[prefix + b"QuestOffsetX"] = 12
        plates[prefix + b"QuestOffsetY"] = 12
    modules[b"cooldownManager"][b"ess_gap"] = 8
    # Keep stance and pet controls beside the six essential cooldowns.
    bars = modules[b"actionbars"]
    for prefix, x in ((b"bar11", -160), (b"bar12", 160)):
        bars[prefix + b"X"], bars[prefix + b"Y"] = x, 146
        bars[prefix + b"Rows"], bars[prefix + b"Size"], bars[prefix + b"Spacing"] = 2, 20, 2
    modules.setdefault(b"lootWindow", {}).update({
        b"enabled": True, b"window": True, b"epicGlow": True, b"look": 6, b"position": 1,
        b"width": 290, b"rowHeight": 36, b"rowGap": 3, b"maxRows": 6,
        b"iconSize": 26, b"iconBorder": True, b"nameQuality": True,
        b"nameSize": 12, b"subtitleSize": 10, b"countSize": 12, b"backgroundOpacity": 90,
        b"scale": 100, b"feed": True, b"feedRows": 3, b"feedGrowth": 2,
        b"feedPoint": 7, b"feedX": 18, b"feedY": 252,
    })
    modules[b"lootRolls"].update({
        b"enabled": True, b"look": 6, b"epicGlow": True, b"point": 7, b"x": 18, b"y": 390,
        b"scale": 100, b"growth": 2,
        b"width": 380, b"rowHeight": 58, b"rowGap": 4, b"maxRows": 3,
        b"urgentTimer": True, b"showCounts": True, b"showItemLevel": True, b"showResults": True,
    })
    # The installer fits complete rows to the available right column.
    modules[b"damageMeter"].update({
        b"enabled": True, b"look": 4, b"refreshRate": 1.5, b"windowCount": 2, b"w1Type": 3, b"w2Type": 1,
        b"w1Width": 290, b"w2Width": 290, b"w1Height": 132, b"w2Height": 132,
        b"w1X": -28, b"w2X": -28, b"w1Y": 8, b"w2Y": 144,
        b"w2AnchorWindow": 2, b"w2AnchorSide": 2, b"w2AnchorGap": 4,
        b"barHeight": 14, b"barSpacing": 2, b"leftSize": 11, b"rightSize": 11,
        b"headerHeight": 20, b"headerFontSize": 11, b"headerIconSize": 14,
        b"headerTimer": False, b"headerMouseover": True, b"showTitle": True,
        b"nameMaxChars": 12, b"numberFormat": 2, b"bgColor": b"151310", b"bgAlpha": 88,
        b"headerColor": b"262119", b"titleColor": b"f1dfb8", b"borderColor": b"927343",
        b"leftColor": b"efe4ca", b"rightColor": b"f1dfb8", b"barColor": b"a28655",
    })


def profile_parts(profile):
    if profile is None:
        return tuple(literal(FACTORY, "Suite.Wayfarer" + name + "Compact") for name, _ in PARTS)
    source = profile.read_text(encoding="utf-8-sig").strip()
    if not source.startswith(BUNDLE_PREFIX):
        raise ValueError("Expected an MSUFS3 profile with Frames, Suite and Skin")
    frames, modules, skin = source.removeprefix(BUNDLE_PREFIX).splitlines()
    return frames, modules, skin


def factory_source(profile):
    frames_text, modules_text, skin_text = profile_parts(profile)
    frames = decode(frames_text, PARTS[0][1])
    modules = decode(modules_text, PARTS[1][1])
    skin = decode(skin_text, PARTS[2][1])
    if (frames.get(b"addon") != b"MSUF" or frames.get(b"kind") != b"all"
            or frames.get(b"profile") != b"Wayfarer" or modules.get(b"addon") != b"MSUF_Suite"
            or modules.get(b"format") != 1 or skin.get(b"addon") not in (b"MapkoSkin", b"MidnightSkin")
            or skin.get(b"format") != 1 or skin.get(b"kind") != b"profile"):
        raise ValueError("Unexpected Wayfarer profile components")
    unscaled = without_ui_scale(deepcopy(frames))
    if profile is not None:
        previous = literal(FACTORY, "Suite.WayfarerFramesCompact")
        keep_retail_auras(unscaled, decode(previous, PARTS[0][1]))
    if profile is None and frames != unscaled:
        raise ValueError("The bundled Wayfarer frames carry UI scaling")
    apply_bar_details(unscaled)
    apply_wayfarer_frames(unscaled)
    styled = deepcopy(modules)
    apply_wayfarer_modules(styled)
    inherit_frame_fonts(unscaled)
    inherit_module_fonts(styled)
    styled_skin = inherit_skin_fonts(deepcopy(skin))
    if styled_skin != skin:
        skin_text = encode(styled_skin, PARTS[2][1])
    if styled != modules:
        modules_text = encode(styled, PARTS[1][1])
    if frames != unscaled:
        frames_text = encode(unscaled, PARTS[0][1])
    source = "local _, Suite = ...\n-- Updated by tools/build_wayfarer_factory.py from an MSUFS3 Wayfarer export.\n"
    for (name, _), value in zip(PARTS, (frames_text, modules_text, skin_text)):
        source += assignment("Suite.Wayfarer" + name + "Compact", value)
    return source


def tga_header(width, height):
    return struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, width, height, 32, 0x28)


def plaque():
    """A small beveled plate drawn at 2x for the Core texture layer."""
    width, height = 256, 32
    pixels = bytearray()
    for y in range(height):
        cut = max(0, 8 - min(y, height - 1 - y))
        for x in range(width):
            edge = min(x - cut, width - 1 - cut - x, y, height - 1 - y)
            if edge < 0:
                rgba = (0, 0, 0, 0)
            elif edge < 2:
                rgba = (18, 15, 11, 255)
            elif edge < 4:
                rgba = (119, 99, 64, 255) if y < height / 2 else (61, 48, 32, 255)
            else:
                shade = 34 - y // 3
                rgba = (shade, shade + 1, shade + 3, 250)
                if abs(y - 15) + min(abs(x - 13), abs(x - 242)) <= 3:
                    rgba = (147, 119, 73, 255)
            red, green, blue, alpha = rgba
            pixels.extend((blue, green, red, alpha))
    return tga_header(width, height) + pixels


def endcap():
    """Beveled brass with an inset diamond, mirrored for the right end."""
    size = 64
    pixels = bytearray()
    for y in range(size):
        outer = abs(y - 32)
        for x in range(size):
            left, right = 6 + outer, 61 - outer // 4
            edge = min(x - left, right - x, 25 - outer)
            diamond = abs(x - 36) + outer
            if edge < 0:
                color = (0, 0, 0, 0)
            elif edge <= 2:
                color = (14, 13, 11, 255)
            elif edge <= 5:
                color = (165, 128, 77, 255) if y < 32 else (91, 64, 39, 255)
            elif 10 <= diamond <= 14:
                color = (148, 113, 66, 255)
            else:
                shade = max(22, 48 - y // 2)
                color = (shade + 7, shade + 3, shade, 255)
            red, green, blue, alpha = color
            pixels.extend((blue, green, red, alpha))
    return tga_header(size, size) + pixels


def ornament():
    """Quarter-pixel brass inlay. The center follows the compass bearing pin."""
    width, height = 1024, 64
    pixels = bytearray()
    for row in range(height):
        y = (row + .5) / 4 - 8
        for col in range(width):
            x = abs((col + .5) / 4 - 128)
            dy = abs(y)
            edge = (38, 25, 16, 245)
            brass = (244, 211, 140, 255) if y < 0 else (161, 119, 60, 255)
            ink = (28, 27, 24, 245)
            color = (0, 0, 0, 0)
            if x < 124 and dy <= 1.25:
                color = (206, 166, 96, 235) if -.75 < y < .25 else (35, 24, 14, 215)
            # Tapered wing tips and engraved end stops.
            wing = min(126 - x - dy * 1.6, x - 112 - dy * 1.4, 3.75 - dy)
            if wing >= 0:
                color = edge if wing < .65 else brass if wing < 1.6 else ink
            if abs(x - 119) + dy < 1.5:
                color = (255, 224, 159, 255)
            if 9 < x < 33 and abs(dy - (33 - x) * .115) < .45:
                color = brass
            if abs(x - 11.5) + dy < 2:
                color = brass
            # Hollow lozenge with a faceted amber core.
            radius = .72 * x + dy
            if radius < 5.85:
                color = edge if radius > 5.1 else brass if radius > 3.9 else ink
                if x + dy < 2.85:
                    color = (255, 243, 181, 255) if y < 0 else (230, 160, 53, 255)
            red, green, blue, alpha = color
            pixels.extend((blue, green, red, alpha))
    return tga_header(width, height) + pixels


def gleam():
    """One neutral highlight, tinted by the banner or loot quality."""
    width, height = 256, 64
    pixels = bytearray()
    for row in range(height):
        y = abs((row + .5) / height * 2 - 1)
        for col in range(width):
            x = abs((col + .5) / width * 2 - 1)
            halo = (1 - x) ** 2 * (1 - y) ** 2
            rays = (1 - x) * (1 - y) ** 15 + (1 - x) ** 22 * (1 - y) ** 3
            alpha = round(255 * min(1, .77 * halo + .66 * rays))
            pixels.extend((255, 255, 255, alpha))
    return tga_header(width, height) + pixels


def minimap_frame():
    size = 256
    pixels = bytearray()
    for y in range(size):
        vertical_edge = min(y, size - 1 - y)
        shade = round(max(0, 178 * (1 - y / 65), 158 * (1 - (size - 1 - y) / 39)))
        for x in range(size):
            horizontal_edge = min(x, size - 1 - x)
            edge = min(horizontal_edge, vertical_edge)
            if edge == 0:
                color = (19, 16, 12, 255)
            elif edge == 1:
                color = (124, 100, 64, 255) if x < 2 or y < 2 else (79, 60, 38, 255)
            elif edge == 2:
                corner = max(horizontal_edge, vertical_edge) <= 15
                color = (168, 135, 82, 255) if corner else (54, 43, 30, 255)
            elif edge == 3:
                color = (24, 20, 16, 230)
            else:
                color = (15, 14, 12, shade)
            red, green, blue, alpha = color
            pixels.extend((blue, green, red, alpha))
    return tga_header(size, size) + pixels


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", type=Path, help="new Wayfarer MSUFS3 export")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    write(FACTORY, factory_source(args.profile), args.check)
    for name, art in (("WayfarerClear.tga", tga_header(2, 2) + bytes(16)),
                      ("WayfarerCompass.tga", ornament()), ("WayfarerGleam.tga", gleam()),
                      ("WayfarerPlaque.tga", plaque()), ("WayfarerEndcap.tga", endcap()),
                      ("WayfarerMinimapFrame.tga", minimap_frame())):
        asset = CORE.parent / "Media" / name
        if args.check:
            if not asset.is_file() or asset.read_bytes() != art:
                raise SystemExit(f"{asset} is out of date")
        else:
            asset.write_bytes(art)
    print("Wayfarer profile and media " + ("match" if args.check else "written"))


if __name__ == "__main__":
    main()
