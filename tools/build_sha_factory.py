"""Build Sha Season 1 using the public MSUF and Suite profile formats."""
import argparse

from build_forever_factory_preview import encode
from build_modern_dark_factory import PRESETS, assignment, put, write
from build_nexus_factory import source, unit
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts

NAME = "Sha Season 1"


def frames():
    data = source("Nexus", "Frames", "MSUF3:")
    put(data, profile=NAME)
    f = data[b"payload"]
    put(f[b"general"], fontKey="EXPRESSWAY_BOLD", fontSize=14, nameFontSize=14, hpFontSize=16,
        nameClassColor=False, nameNpcClassColor=False, npcTypeColorText=False, showLeaderIcon=False,
        combatStateIndicatorAnchor="LEFT", combatStateIndicatorOffsetX=3, combatStateIndicatorOffsetY=3,
        combatStateIndicatorSize=12, restedStateIndicatorSize=18, restedStateIndicatorOffsetX=-22,
        restedStateIndicatorOffsetY=0, showPvpIndicator=False, castbarShowGlow=False,
        hpTextMode="CURRENT", absorbAnchorMode=3, absorbBarTexture="Solid",
        barOutlineColorR=0, barOutlineColorG=0, barOutlineColorB=0,
        castbarPlayerDetached=False, castbarPlayerOffsetY=-52, castbarPlayerBarWidth=279,
        castbarPlayerBarHeight=16, castbarPlayerTimeFontSize=12, castbarPlayerSpellNameFontSize=12,
        castbarPlayerTimeOffsetX=-3, playerCastbarOverrideEnabled=False,
        castbarTargetOffsetY=-51, castbarTargetBarWidth=244, castbarTargetBarHeight=16,
        bossCastbarOffsetX=0, bossCastbarWidth=138, bossCastbarHeight=13)
    # The percentage occupies a separate line above the strip. Use the host
    # class resource owner so the row follows the active specialization.
    put(f[b"bars"], classPowerWidthMode="player", classPowerWidth=279, classPowerHeight=8,
        classPowerOffsetX=0, classPowerOffsetY=43, classPowerShowText=True, classPowerTextAlign="RIGHT",
        classPowerTextMode="STAGGER_PERCENT", classPowerTextOffsetX=-1, classPowerTextOffsetY=12, classPowerFontSize=12,
        classPowerShowPrediction=False, showStagger=True, classPowerBgAlpha=1,
        showAltMana=False, roundedFramesEnabled=False, roundedUnitFrames=False, roundedPowerBars=False,
        roundedGroupFrames=False, roundedCastbars=False, roundedClassResources=False)
    for name, x, y, w, h, power in (
            ("player", 0, -167, 279, 34, 7), ("target", 389, -17, 244, 33, 5),
            ("targettarget", 38, 6, 196, 27, 0), ("pet", -390, -116, 161, 26, 4),
            ("focus", 389, 100, 188, 28, 4), ("boss", -300, 290, 138, 24, 4)):
        row = f[name.encode()]
        unit(row, x, y, w, h, power=power)
        player = name == "player"
        put(row, showLeaderIcon=False, showRaidMarker=not player, showPvpIndicator=False, showName=not player, showLevelIndicator=False, nameClassColor=False,
            showHP=True, hpFontSize=16 if player else 13, textRight="CURRENT", textCenter="NONE",
            directHealthRightPoint="RIGHT", directHealthRightRelativePoint="RIGHT",
            directHealthRightOffsetX=-4, directHealthRightOffsetY=power // 2, hpTextRightFontSize=16 if player else 13,
            directNamePoint="LEFT", directNameRelativePoint="LEFT", directNameOffsetX=4, directNameOffsetY=power // 2,
            directNameWidth=w-62, nameTextAnchor="LEFT", absorbAnchorMode=3, absorbBarTexture="Solid",
            showPowerText=False, powerBarDetached=False, barBackgroundTexture="Solid", fadeInOnShow=not player)
    put(f[b"targettarget"], anchorFrameName="", anchorToUnitframe="target", point="BOTTOMLEFT",
        relativePoint="BOTTOMRIGHT", portraitMode="LEFT", portraitSizeOverride=31)
    put(f[b"boss"], spacing=-49)
    for key, lane in f[b"auras3"][b"perUnit"].items():
        if key not in (b"player", b"focus", b"target", b"pet", b"targettarget") and not key.startswith(b"boss"):
            continue
        target = key == b"target"
        put(lane[b"layoutShared"], showBuffs=target, showDebuffs=target or key == b"focus",
            buffGrowthX="LEFT", debuffGrowthX="RIGHT", maxBuffs=4, maxDebuffs=6, buffPerRow=4, debuffPerRow=6)
        put(lane[b"layout"], buffAnchor="TOPRIGHT", debuffAnchor="TOPLEFT",
            buffGroupOffsetX=0, debuffGroupOffsetX=0, buffGroupOffsetY=22, debuffGroupOffsetY=22,
            buffGroupIconSize=20, debuffGroupIconSize=20, buffSpacing=1, debuffSpacing=1,
            buffIconHeightPercent=100, debuffIconHeightPercent=100)
    put(f[b"auras3"][b"shared"], animateNewIcons=True)
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        group = f[key]
        put(group, anchorPoint="LEFT", point="LEFT", relativePoint="LEFT", offsetX=14, offsetY=20,
            unitsPerColumn=5 if key == b"gf_party" else 8, maxColumns=1 if key == b"gf_party" else 5)
    return encode(inherit_frame_fonts(data), "MSUF3:")


def modules():
    data = source("Nexus", "Module", "MSUFM1:MSUF3:")
    m = data[b"profile"][b"suite"][b"modules"]
    cd = m[b"cooldownManager"]
    # Preserve the user's spell selection. Bound each group to one row so a
    # talent swap cannot generate a second row across health or the castbar.
    for prefix, count, size, y in (("ess", 9, 31, -118), ("uti", 7, 28, -204), ("buf", 4, 25, -77)):
        opts = dict(on=True, anchor=1, x=0, y=y, size=size, height=100, spacing=0, align=1, grow=1,
                    perRow=count, maxIcons=count, border=1, borderColor="070908", gap=0, zoom=7,
                    stackPos=3, stackSize=11, cdSize=12, vertical=False, keybind=False)
        put(cd, **{prefix+"_"+k: v for k, v in opts.items()})
    put(cd, animateNewIcons=True, pressFeedback=True)
    a = m[b"actionbars"]
    put(a, pressRipple=True, castAnimations=True, cooldownReadyFlash=True)
    for index in range(1, 13):
        values = dict(Visibility=1 if index in (1, 11, 12) else 4 if index == 2 else 6,
                      Rows=2 if index in (1, 2) else 1, Spacing=1, Size=32 if index < 11 else 20,
                      Point=8, X=0, Y=33, RoundButtons=False, ShowEmpty=False, Keybind=False, Macro=False,
                      Background=False, Vertical=False)
        put(a, **{f"bar{index}{k}": v for k, v in values.items()})
    put(m[b"damageMeter"], windowCount=2, w1Type=1, w2Type=3, w1X=-207, w2X=-5, w1Y=4, w2Y=4,
        w1Width=200, w2Width=200, w1Height=124, w2Height=124,
        headerOutside=False, headerSelectors=True, headerSessionShortcuts=False, headerHeight=16,
        headerIconSize=14, barHeight=20, barSpacing=1, titleSize=10, leftSize=11, rightSize=11,
        gradientEnabled=False, bgAlpha=88, headerAlpha=95, headerTimer=True, totalColumnWidth=39, rateColumnWidth=38)
    put(m.setdefault(b"actionTracker", {}), enabled=True, displayPreset=1, rows=6, rowHeight=24,
        width=280, rowGap=0, scale=70, anchorTarget=1, point=9, x=-7, y=186, growth=1,
        showHeader=False, showNames=True, showWorld=True, fontSize=15, insertAnimation=2)
    put(m[b"dataTexts"], enabled=False, bar1Enabled=False)
    put(m[b"minimap"], size=144, x=-16, y=-26, infoFPS=False, infoLatency=False,
        infoLocationAnchor=2, infoLocationY=18, infoLocationWidth=144, infoCoordinatesAnchor=8,
        infoCoordinatesY=12, infoClockAnchor=8, infoClockY=-16, infoLocationZoneColor=True)
    put(m[b"objectives"], width=232, height=510, x=-8, y=-246, showHeader=True)
    put(m[b"chat"], windowWidth=388, windowHeight=108, windowX=16, windowY=36, panelAlpha=25, fontSize=11)
    put(m[b"playerAuras"], perRow=11, iconWidth=26, iconHeight=26, spacing=5, rowSpacing=10, x=-9, y=22)
    put(m[b"buffReminders"], columns=6, point=3, x=12, y=-12, size=26, spacing=4)
    put(m[b"xpBar"], showOnGain=True, width=384)
    return encode(inherit_module_fonts(data), "MSUFM1:MSUF3:")


def skin():
    data = source("Nexus", "Skin", "MSKIN1:")
    put(data, name=NAME)
    db = data[b"payload"]
    put(db[b"geometry"], radius=1, border=1)
    for k in (b"accent", b"accentAlt", b"checkmark", b"microIconPressed"):
        db[b"theme"][b"colors"][k] = [.157, .875, .675, 1]
    put(db[b"icons"][b"microMenu"], layoutY=-196, visibility="mouseover", buttonSize=18, iconSize=16)
    return encode(inherit_skin_fonts(data), "MSKIN1:")


def build():
    result = "local _, Suite = ...\n-- Sha Season 1. Generated by tools/build_sha_factory.py.\n"
    for part, builder in (("Frames", frames), ("Module", modules), ("Skin", skin)):
        result += assignment("Suite.Sha" + part + "Compact", builder())
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    write(PRESETS / "ShaFactory.lua", build(), parser.parse_args().check)
