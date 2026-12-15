"""Build the Yulu Style setup from MSUF's own media and profile schemas.

Geometry in 1920 x 1080 reference units, measured from Aur0r491's yuluUI 12.3
showcase (2KY-Q1p6Ixc): casts 0:18, party 2:17, raid 2:32, extra bars 2:49.
"""
import argparse
import math
import struct

from build_forever_factory_preview import encode
from build_modern_dark_factory import PRESETS, assignment, put, write
from build_nexus_factory import source, unit
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts

NAME = "Yulu Style"
MEDIA = PRESETS.parent / "MSUF_Suite" / "Media"


def plate_pixel(x, y, small):
    # Transparent windows leave the actual health and power bars interactive.
    # Core mirrors the same artwork for the target. Coordinates start at the top.
    if small:
        if 4 < x < 48 and 4 < y < 49:
            return 0, 0
    else:
        radius = math.hypot(x - 36, y - 36)
        if radius < 36:
            return (round(44 - .34 * y) if 28 < radius < 33 else 2), 255
        if x < 36:
            return 0, 0
        if 70 < x < 256 and 4 < y < 49:
            if x < 84 - (y - 4) * .42 or 37.5 < y < 39:
                return 1, 255
            horizontal = 40 * (1 - (x - 70) / 186)
            inset = 37 * math.exp(-min(256 - x, y - 4, 49 - y, abs(y - 38)) / 2.2)
            return 0, round(horizontal + inset)
    width = 52 if small else 260
    corner = math.hypot(max(0, abs(x - width / 2) - width / 2 + 6), max(0, abs(y - 36) - 30))
    if corner > 6:
        return 0, 0
    if (4 if small else 70) < x < width - 4 and 51 < y < 68:
        return round(17 + 10 * (1 - abs(x / width * 2 - 1))), 255
    return 1, 255


def plate(small):
    width, height = (128 if small else 512), 128
    data = bytearray(struct.pack("<BBB5x4xHHBB", 0, 0, 2, width, height, 32, 8))
    # Supersample the circular rim, slanted aperture and corners at build time.
    # Average covered color only so the transparent cutouts stay clean.
    dx, dy = (52 if small else 260) / width, 72 / height
    samples = ((.25, .25), (.75, .25), (.25, .75), (.75, .75))
    for j in range(height):
        for i in range(width):
            color = coverage = 0
            for sx, sy in samples:
                tone, alpha = plate_pixel((i + sx) * dx, 72 - (j + sy) * dy, small)
                color += tone * alpha
                coverage += alpha
            value = round(color / coverage) if coverage else 0
            data.extend((value, value, value, round(coverage / len(samples))))
    return bytes(data)


def ripple_art(name):
    """Thin rim, diffused falloff and a bright glint on the top edge."""
    side = 128
    radius = {"PressRound": .27, "PressCircle": 1, "PressSquare": .04}[name]
    data = bytearray(struct.pack("<BBB5x4xHHBB", 0, 0, 2, side, side, 32, 8))
    for j in range(side):
        for i in range(side):
            x, y = ((v + .5) / side * 2 - 1 for v in (i, j))
            dx, dy = abs(x) - 1 + radius, abs(y) - 1 + radius
            distance = math.hypot(max(0, dx), max(0, dy)) + min(0, max(dx, dy)) - radius + .11
            glint = math.exp(-((x + .14) / .34)**2 - ((y - .88) / .09)**2)
            line = .68 * math.exp(-(distance / .032)**2)
            halo = .26 * math.exp(-(distance / .105)**2)
            alpha = min(1, line + halo + .74 * glint)
            data.extend((255, 255, 255, round(255 * alpha)))
    return bytes(data)


def bar_art(name):
    """White masks for the paired outer bars and the single centre button."""
    end = name == "BarEnd"
    width, height = (256, 64) if end else (128, 128)
    w, h = (299, 67) if end else (68, 68)
    data = bytearray(struct.pack("<BBB5x4xHHBB", 0, 0, 2, width, height, 32, 8))
    for j in range(height):
        for i in range(width):
            x, y = (i + .5) * w / width, abs((j + .5) * h / height - h / 2)
            if end:
                radius = h / 2 if x < w / 2 else 7
                dx = max(0, radius - min(x, w - x))
                d = math.hypot(dx, max(0, y - h / 2 + radius)) - radius
            else:
                d = math.hypot(x - w / 2, y) - w / 2
            alpha = min(1, max(0, .5 - d * height / h))
            # The central medallion has a fine bevel between two black rims.
            tone = 255 if end else (39 if -6 < d < -3 else 3)
            data.extend((tone, tone, tone, round(255 * alpha)))
    return bytes(data)


def artwork(row, small, mirrored=False):
    asset = "MSUF Yulu Companion" if small else "MSUF Yulu Frame"
    put(row, texLayerEnabled=True, texLayerSourceMode="SHAREDMEDIA", texLayerSizeMode="MANUAL",
        texLayerTexture=asset, texLayerCustomTexturePath="",
        texLayerAnchorTarget="FRAME", texLayerAnchor="CENTER", texLayerWidth=52 if small else 260,
        texLayerHeight=72, texLayerOffsetX=0 if small else (33 if mirrored else -33),
        texLayerOffsetY=8 if small else -10, texLayerMirrorH=mirrored, texLayerBlendMode="BLEND",
        texLayerLevel=4, texLayerAlpha=1, texLayerColorMode="CUSTOM", texLayerColorTreatment="ORIGINAL",
        texLayerColorR=1, texLayerColorG=1, texLayerColorB=1, texLayerRoundedClip=False,
        texLayerVisibility="ALWAYS", texLayerFollowFrameAlpha=True, frameBarShape="SQUARE",
        portraitPlacement="DETACHED", portraitDetachedPoint="CENTER", portraitDetachedTo="CENTER",
        portraitLevelOffset=7, portraitClickable=False, portraitBorderStyle="CUSTOM",
        portraitBorderColorR=.01, portraitBorderColorG=.01, portraitBorderColorB=.01,
        hpTextLayer=9, nameTextLayer=9, powerTextLayer=9, showPvpIndicator=False)


def main_frame(f, target):
    row = f[b"target" if target else b"player"]
    unit(row, 216 if target else -216, -306, 186, 46, "RIGHT" if target else "LEFT", 10)
    artwork(row, False, target)
    put(row, portraitRender="CLASS", portraitCastSpellIcon=True, portraitShape="CIRCLE",
        healthLossStyle="ember", healthGainStyle="sweep", healthEdgeStyle="none",
        powerSmoothFill=True, powerChunkedFill=False,
        portraitFlip=not target, portraitBorderThickness=2, portraitSizeOverride=56, portraitWidth=56, portraitHeight=56,
        portraitOffsetX=127 if target else -127, portraitOffsetY=-10, portraitBgEnabled=True,
        portraitBgColorA=1, portraitBgColorR=.015, portraitBgColorG=.015, portraitBgColorB=.015,
        showName=target, directNamePoint="TOPLEFT", directNameRelativePoint="TOPLEFT",
        directNameOffsetX=9, directNameOffsetY=-4, directNameWidth=151, nameTextAnchor="TOPLEFT",
        nameFontSize=11, showLevelIndicator=target, levelIndicatorAnchor="TOPLEFT",
        levelIndicatorOffsetX=9, levelIndicatorOffsetY=-19, levelIndicatorSize=10,
        reverseFillBars=target, textCenter="NONE", textLeft="PERCENTCUR" if target else "NONE",
        textRight="NONE" if target else "CURPERCENT", powerTextLeft="NONE" if target else "CURMAX",
        powerTextRight="CURMAX" if target else "NONE", powerTextSeparator=" | ", showPowerText=True,
        colorHealthTextByHealth=True, powerTextColorByType=True, hpFontSize=11, powerFontSize=11,
        detachedPowerBarTextOnBar=False, showPower=True, powerBarDetached=False, hpBgAlpha=1)
    for slot, side, inset in (("Left", "LEFT", 6), ("Right", "RIGHT", -6)):
        for kind in ("Power", "Health"):
            prefix = "direct" + kind + slot
            put(row, **{prefix+"Point": side, prefix+"RelativePoint": side,
                        prefix+"OffsetX": inset, prefix+"OffsetY": -33})
        put(row, **{"hpText"+slot+"FontSize": 11, "powerText"+slot+"FontSize": 11})


def companion(row, x, pet):
    unit(row, x, -324, 44, 10, "LEFT")
    artwork(row, True)
    put(row, portraitRender="2D", portraitShape="SQUARE", portraitSizeMode="SEPARATE", healthLossStyle="smooth",
        portraitInnerShadow=32, portraitSizeOverride=40, portraitWidth=42, portraitHeight=34, portraitBorderThickness=1,
        portraitOffsetX=0, portraitOffsetY=22, showLevelIndicator=False,
        showName=not pet, nameFontSize=9, directNameWidth=40, nameMaxChars=5, nameNoEllipsis=True,
        nameShortenEnabled=True, nameTextAnchor="CENTER", directNamePoint="CENTER",
        directNameRelativePoint="CENTER", directNameOffsetX=0, directNameOffsetY=-15,
        showHP=pet, textCenter="PERCENT" if pet else "NONE", directHealthCenterOffsetY=-15,
        hpTextCenterFontSize=9, colorHealthTextByHealth=True)


def groups(f):
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        row = f[key]
        party = key == b"gf_party"
        point = "BOTTOMLEFT" if party else "TOPLEFT"
        put(row, point=point, anchorPoint=point, relativePoint=point, showPlayer=not party,
            width=156 if party else 50, height=56 if party else 36, spacing=13 if party else 5,
            offsetX=376 if party else 76, offsetY=325 if party else -399,
            growth="UP" if party else "RIGHT", unitsPerColumn=5, maxColumns=1 if party else 8,
            nameAnchor="CENTER", nameOffsetX=0, nameOffsetY=-19 if party else -8,
            nameFontSize=10 if party else 9, nameMaxChars=18 if party else 4, nameBarEnabled=False,
            showHP=True, showHPText=True, textCenter="NONE" if party else "PERCENT",
            textRight="DEFICIT" if party else "NONE", hpFontSize=9, hpTextCenterFontSize=9,
            hpOffsetY=0, hpTextRightFontSize=9, hpTextRightOffsetX=-5, hpTextRightOffsetY=11, hpTextCenterOffsetY=8,
            hpTextCenterHidePercentSymbol=True, colorHealthTextByHealth=True, powerHeight=5,
            powerBarEnabled=party, powerShowDamager=True, roleIcon=False, showGroupNumber=False,
            leaderIcon=False, assistIcon=False, readyCheckX=0, readyCheckY=0, phaseX=0,
            summonX=0, resurrectX=0, pvpIconX=0, statusOffsetY=0, frameBarShape="ROUNDED",
            borderEnabled=True, borderSize=3, borderR=0, borderG=0, borderB=0)
        if party:
            art = "MSUF Yulu Party"
            put(row, barTextureOverride=True, barTexture=art, barBackgroundTexture=art, hpBgAlpha=1,
                powerBarDetached=True, detachedPowerBarHeight=5, detachedPowerBarWidth=150,
                detachedPowerBarOffsetX=0, detachedPowerBarOffsetY=22, powerBarBgAlpha=1,
                nameRightInset=0, nameTextLayer=9)
        for name in (b"buff", b"debuff", b"externals"):
            lane = row[b"auras"][name]
            if party:
                debuff = name == b"debuff"
                put(lane, anchor="TOPLEFT" if debuff else "TOPRIGHT",
                    growth="LEFTDOWN" if debuff else "RIGHTDOWN", x=-8 if debuff else 8,
                    y=-6 if debuff else (-28 if name == b"externals" else 0),
                    size=26 if debuff else 21, max=5 if debuff else 3, perRow=5 if debuff else 3)
            else:
                put(lane, size=12, max=1 if name == b"debuff" else 0, x=3, y=8)


def frames():
    data = source("Nexus", "Frames", "MSUF3:")
    put(data, profile=NAME)
    f = data[b"payload"]
    f[b"npcColors"] = {b"enemy": [.84, .25, .20], b"neutral": [.98, .86, .28], b"friendly": [.32, .7, .23]}
    g = f[b"general"]
    g[b"powerColorOverrides"] = {b"MANA": [.36, .76, 1], b"RAGE": [1, .46, .38]}
    put(g, portraitBorderColorR=.01, portraitBorderColorG=.01, portraitBorderColorB=.01,
        healthLossColorR=1, healthLossColorG=.48, healthLossColorB=.12,
        healthFxEmberColorR=1, healthFxEmberColorG=.72, healthFxEmberColorB=.27,
        healthFxSweepColorR=.74, healthFxSweepColorG=1, healthFxSweepColorB=.85,
        castbarShowSpark=True, castbarSparkOverflow=False, castbarShowGlow=True,
        showRestingIndicator=True, showCombatStateIndicator=False, showPvpIndicator=False,
        restedStateIndicatorAnchor="TOPLEFT", restedStateIndicatorSize=29,
        restedStateIndicatorOffsetX=-30, restedStateIndicatorOffsetY=45,
        restedStateIndicatorSymbol="rested_blizzard_animated",
        healthGradientLowR=1, healthGradientLowG=.46, healthGradientLowB=.36,
        healthGradientMidR=1, healthGradientMidG=.84, healthGradientMidB=.36,
        healthGradientHighR=.43, healthGradientHighG=1, healthGradientHighB=.61,
        npcClassColorBar=False, npcTypeColorBar=False, npcTypeColorText=False, nameNpcClassColor=False,
        classBarBgR=.14, classBarBgG=.14, classBarBgB=.15, colorHealthTextByHealth=True,
        colorPowerTextByType=True, castbarFillDirection="LTR", castbarOpositeDirectionTarget=True,
        castbarPlayerDetached=False, castbarTargetDetached=False, castbarPlayerAnchorToUtility=False,
        castbarPlayerTimePosition="LEFT", castbarTargetTimePosition="RIGHT",
        castbarPlayerTimeOffsetX=-32, castbarTargetTimeOffsetX=32,
        castbarInterruptibleR=1, castbarInterruptibleG=.765, castbarInterruptibleB=.14,
        playerCastbarOverrideR=1, playerCastbarOverrideG=.765, playerCastbarOverrideB=.14,
        enableFocusCastbar=True, castbarFocusBarWidth=150, castbarFocusOffsetY=-56,
        bossCastbarWidth=58, bossCastbarHeight=11, bossCastbarOffsetY=-1)
    for role in ("Player", "Target"):
        main_frame(f, role == "Target")
        put(g, **{"castbar"+role+k: v for k, v in dict(BarWidth=186, BarHeight=21, OffsetX=0,
            OffsetY=-91, MatchWidth=False, ShowIcon=False, ShowSpellName=True, SpellNamePosition="CENTER",
            SpellNameAlign="CENTER", SpellNameFontSize=10, TextOffsetX=0, TimeFontSize=10).items()})
    companion(f[b"pet"], -84, True)
    companion(f[b"targettarget"], 84, False)
    put(f[b"targettarget"], anchorFrameName="", anchorToUnitframe="target", point="TOP", relativePoint="BOTTOM", offsetX=-132, offsetY=10)
    unit(f[b"focus"], 488, -60, 150, 34, power=5)
    unit(f[b"boss"], -873, 216, 58, 18)
    put(f[b"boss"], bossLayoutMode="HORIZONTAL_RIGHT", spacing=-30, nameFontSize=9, directNameWidth=56,
        directNamePoint="TOP", directNameRelativePoint="BOTTOM", directNameOffsetY=-2, nameTextAnchor="CENTER",
        textCenter="PERCENT", hpTextCenterFontSize=9, portraitMode="LEFT", portraitPlacement="DETACHED",
        portraitDetachedPoint="BOTTOM", portraitDetachedTo="TOP", portraitSizeOverride=40, portraitOffsetY=1)
    put(f[b"bars"], classPowerSmoothFill=True, smoothPowerBar=True, classPowerWidth=252, classPowerHeight=9, classPowerGap=3, classPowerOffsetX=-68,
        classPowerOffsetY=13, barOutlineThickness=2, roundedCornerStrength=5,
        roundedUnitFrames=False, roundedPowerBars=False, roundedClassResources=False)
    for key in (b"player", b"target"):
        lane = f[b"auras3"][b"perUnit"][key]
        player = key == b"player"
        put(lane[b"layout"], buffGroupIconSize=22, debuffGroupIconSize=40, buffSpacing=3, debuffSpacing=4,
            buffIconHeightPercent=100, debuffIconHeightPercent=100, buffAnchor="TOPLEFT",
            buffGroupOffsetX=0 if player else 263, buffGroupOffsetY=-46,
            debuffAnchor="TOPLEFT" if player else "TOPLEFT", debuffGroupOffsetY=106 if player else 50,
            debuffGroupOffsetX=4 if player else -4, debuffCooldownTextSize=14)
        put(lane[b"layoutShared"], showBuffs=not player, showDebuffs=True, buffGrowthX="RIGHT",
            debuffGrowthX="LEFT" if player else "RIGHT", maxBuffs=5, buffPerRow=5, maxDebuffs=6, debuffPerRow=6)
    # Animate newly shown units and newly applied auras. Keep swaps immediate.
    for key in (b"target", b"targettarget", b"focus", b"pet"):
        put(f[key], fadeInOnShow=True)
    put(f[b"auras3"][b"shared"], animateNewIcons=True)
    groups(f)
    return encode(inherit_frame_fonts(data), "MSUF3:")


def actions(a):
    put(a, buttonShape=3, borderSize=2, borderColor="131315", slotColor="09090a",
        slotAlpha=86, iconZoom=7, procGlow=2, interactionClassColor=False, interactionColor="ffce66",
        castAnimations=True, pressRipple=True, cooldownReadyFlash=True)
    # Independent action pages. Never edit spells, bindings or saved paging.
    for i, x, y, size, gap, count, pad_x, pad_y in (
            (1, -285, 50, 39, 5, 6, 20, 14), (2, 285, 50, 39, 5, 6, 20, 14),
            (3, -77, 54, 30, 6, 2, 18, 5), (4, 77, 54, 30, 6, 2, 18, 5),
            (5, 0, 42, 54, 0, 1, 7, 7), (6, -285, 98, 36, 6, 5, 20, 9),
            (7, 285, 98, 36, 6, 5, 20, 9), (11, 26, 48, 24, 5, 10, 10, 14),
            (12, 26, 48, 24, 5, 10, 10, 14)):
        vertical = i >= 11
        values = dict(Visibility=4 if i in (6, 7) else 1, Point=4 if vertical else 8, X=x, Y=y,
                      Size=size, Spacing=gap, Buttons=count, Rows=count if vertical else 1, Vertical=vertical,
                      Alpha=100, ShowEmpty=not vertical, Keybind=vertical, Macro=False, CountSize=11,
                      KeybindSize=9, CooldownSize=14, FadeDuration=.15 if i in (6, 7) else 0,
                      Background=True, BackgroundShape={1: 3, 2: 4, 5: 5}.get(i, 2),
                      BackgroundBorder=0, BackgroundColor="000000",
                      BackgroundAlpha=100 if i == 5 else 60, BackgroundPaddingX=pad_x, BackgroundPaddingY=pad_y)
        put(a, **{f"bar{i}{k}": v for k, v in values.items()})
    put(a, bar3BackgroundX=5, bar4BackgroundX=-5, bar5RoundButtons=True, bar5BackgroundColor="ffffff", bar11Point=6, bar11X=-26)


def modules():
    data = source("Nexus", "Module", "MSUFM1:MSUF3:")
    m = data[b"profile"][b"suite"][b"modules"]
    actions(m[b"actionbars"])
    # The trail fades at rest. Only the active GCD draws a circle, centred
    # on the pointer even though there is no permanent ring.
    put(m[b"cursorEffects"], enabled=True, look=5, ringShape=4, color="ffca48", size=38, opacity=95,
        showTrail=True, trailStyle=2, trailWidth=14, trailOpacity=72, trailDuration=150, trailColor="ffdc83",
        showGCD=True, gcdStyle=2, gcdColor="fff2c2", gcdDetached=False, gcdOutside=False,
        showCast=False, showDot=False, cameraHoldOnly=False, combatOnly=False, zone=1, ringWhen=1, gcdWhen=1)
    data[b"profile"][b"suite"].get(b"moduleLooks", {}).pop(b"cursorEffects", None)
    put(m[b"bags"], bagBarVisibility=2, bagBarHideMounted=True, bagBarHideInVehicle=True)
    cd = m[b"cooldownManager"]
    for prefix in ("ess_", "uti_", "buf_"):
        put(cd, **{prefix+"hideMounted": True, prefix+"hideVehicle": True, prefix+"fadeTime": .2})
    put(cd, animateNewIcons=True, pressFeedback=True, ess_readyPulse=True, pulseCombat=True,
        pulseSize=38, pulseY=-166, pulseHold=.1, ess_glowTint=True, ess_glowColor="ffcf69",
        uti_glowTint=True, uti_glowColor="ffcf69", ess_size=36, ess_perRow=5, ess_maxIcons=5, ess_spacing=4, ess_y=-221,
        uti_anchor=1, uti_y=-381, uti_size=38, uti_perRow=8, uti_maxIcons=8, uti_spacing=5,
        buf_anchor=14, buf_side=2, buf_align=3, buf_gap=20, buf_x=4, buf_y=0, buf_grow=2,
        buf_size=40, buf_spacing=4, buf_maxIcons=6, buf_perRow=6, buf_iconSkin="CUSTOM",
        buf_iconShape=3, buf_showIconBorder=False)
    put(m[b"minimap"], shape=1, size=174, point=3, x=-25, y=-38, borderSize=4, borderColor="000000",
        infoLocationAnchor=11, infoLocationBelow=True, infoLocationY=-2, infoLocationWidth=180,
        infoLocationBox=2, infoLocationBoxColor="000000", infoLocationSize=11, infoLocationColor="ffcf49",
        infoClockAnchor=1, infoClockX=8, infoClockY=-9, infoClockWidth=46, infoClockSize=12,
        infoClock24Hour=True, infoClockColor="ffcf49", infoClockShadow=True, infoCoordinates=False,
        infoFPS=False, infoLatency=False, infoWeather=False, drawerMouseover=True,
        queueStatusEnabled=True, queueStatusX=-87, queueStatusY=-30)
    put(m[b"playerAuras"], growRight=False, iconHeight=31, iconWidth=31, debuffIconWidth=31, debuffIconHeight=31,
        perRow=16, spacing=8, rowSpacing=18, x=-644, y=-9, debuffX=-15, debuffOffset=100,
        borderColor="080809", borderSize=2, showDuration=True)
    put(m[b"buffReminders"], point=3, x=1100, y=-46, columns=5, size=29, spacing=5)
    put(m[b"chat"], windowWidth=385, windowHeight=135, windowX=35, windowY=911,
        padding=12, fontSize=11, panelRound=True, panelColor="000000", panelAlpha=56, borderAlpha=0, borderSize=0,
        headerToolbar=False, tabPanel=False, hideTabArt=True, inputTop=False, inputHeight=30,
        inputColor="000000", inputAlpha=55, inputPushMessages=False, accentColor="ffd452")
    put(m[b"objectives"], x=-1670, y=-780, width=229, height=265, showHeader=True,
        backgroundColor="000000", backgroundOpacity=63, titleColor="ffcf49", entrySize=11,
        titleSize=12, sectionSize=11, objectiveSize=10, questsColor="eea039", mutedColor="acb5c5",
        textColor="ffffff", focusedColor="ffcd45", campaignColor="ffd452", dividerColor="322e21")
    put(m[b"damageMeter"], windowEntrance=2, w1X=-20, w1Y=34, w1Width=224, w1Height=124, w1HideWorld=True,
        barHeight=18, barAlpha=100, headerHeight=18, headerAlpha=0, bgAlpha=88,
        bgColor="000000", borderColor="000000", trackColor="131315", trackAlpha=100,
        titleColor="ffffff", titleSize=10, leftSize=11, rightSize=11, barSpacing=2)
    put(m[b"dataTexts"], enabled=False)
    put(m[b"xpBar"], width=760, height=12, point=8, x=0, y=0, showOnGain=True,
        percentTextVisibility=3, xpTextVisibility=3, levelTextVisibility=3, customFill="a04d88")
    put(m[b"nameplates"], nativeSize=2, enemyTextMode=2, enemyNameSize=10, enemyHealthTextSize=10,
        enemyHealthTextOffsetY=0, enemyBorderColor="000000", targetScalePercent=115)
    m[b"tooltipDetails"][b"target"] = True
    put(m[b"tooltipDetails"], enabled=True, selfTarget=True, unitClassification=True)
    put(m[b"announcements"], zoneColor="ffdc72", subtitleColor="f5f4ed", questColor="ffcc46")
    return encode(inherit_module_fonts(data), "MSUFM1:MSUF3:")


def skin():
    data = source("Nexus", "Skin", "MSKIN1:")
    put(data, name=NAME)
    db = data[b"payload"]
    colors = db[b"theme"][b"colors"]
    for key, color in {"surface": "101013", "background": "040405", "raised": "212126", "border": "050505",
                       "accent": "ffcb48", "accentBright": "ffe594", "accentAlt": "eaa031",
                       "title": "ffe6a2", "checkmark": "ffd252", "microIconPressed": "ffcb48"}.items():
        colors[key.encode()] = [c / 255 for c in bytes.fromhex(color)] + [1]
    put(db[b"geometry"], radius=6)
    put(db[b"icons"][b"microMenu"], layoutPoint="TOPRIGHT", layoutRelativePoint="TOPRIGHT",
        layoutX=-18, layoutY=-238, visibility="mouseover", buttonsPerLine=14, scale=.5, spacing=0)
    return encode(inherit_skin_fonts(data), "MSKIN1:")


def build():
    text = "local _, Suite = ...\n-- Generated by tools/build_yulu_factory.py.\n"
    for part, fn in (("Frames", frames), ("Module", modules), ("Skin", skin)):
        text += assignment("Suite.Yulu" + part + "Compact", fn())
    return text


def party_art():
    # Core clips the texture horizontally as HP changes. The black foot
    # spans both fill and missing health. Power sits on its upper 5 pixels.
    width, height = 8, 128
    data = bytearray(struct.pack("<BBB5x4xHHBB", 0, 0, 2, width, height, 32, 8))
    for j in range(height):
        y = 56 - (j + .5) * 56 / height
        v = round(255 - 39 * math.exp(-min(y, 34 - y) / 2)) if y < 34 else 0
        data.extend(bytes((v, v, v, 255)) * width)
    return bytes(data)


def artwork_files():
    yield "YuluParty", party_art()
    for name in ("YuluFrame", "YuluCompanion"):
        yield name, plate(name == "YuluCompanion")
    for name in ("BarEnd", "BarMedallion"):
        yield name, bar_art(name)
    for name in ("PressSquare", "PressRound", "PressCircle"):
        yield name, ripple_art(name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    write(PRESETS / "YuluFactory.lua", build(), check)
    for name, image in artwork_files():
        path = MEDIA / (name + ".tga")
        if check:
            if path.read_bytes() != image:
                raise SystemExit("Media differs: " + str(path))
        else:
            path.write_bytes(image)
