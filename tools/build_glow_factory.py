"""Build the MSUF Portrait Focused Glow layout from MSUF's own factory schemas."""
import argparse
import math
import struct

from build_forever_factory_preview import decode, encode
from build_modern_dark_factory import PRESETS, assignment, put, write
from build_nexus_factory import source, unit
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts

NAME = "Portrait Focused Glow"


# Texture layers follow the detached portrait holder. Only the alpha channel
# defines the falloff so both colors remain editable with Core's color picker.
HALOS = {"Player": (54, 20), "Target": (88, 27)}


def halo_texture(diameter, spread):
    side = 128
    header = struct.pack("<BBB5x4xHHBB", 0, 0, 2, side, side, 32, 8)
    pixels = bytearray(header)
    for y in range(side):
        for x in range(side):
            radius = math.hypot(x + .5 - side / 2, y + .5 - side / 2)
            distance = radius * (diameter + 2 * spread) / side - diameter / 2
            # Feather the inner lip under the portrait rim. Fade to zero
            # before the edge of the texture to avoid a square at low scale.
            inside = max(0, min(1, (distance + 2) / 2))
            outside = max(0, 1 - max(0, distance) / spread)
            pixels.extend((255, 255, 255, round(255 * inside * outside ** 2.4)))
    return bytes(pixels)


def base_frames():
    # Daylight's fku3ysts reference spans 2150 x 1209 UI units. The 250 x 40
    # wings have an independent 1.102 scale. MSUF stores their final size.
    data = source("Nexus", "Frames", "MSUF3:")
    put(data, profile=NAME)
    f = data[b"payload"]
    f[b"npcColors"] = {b"enemy": [.63, .16, .12], b"neutral": [.84, .66, .22], b"friendly": [.32, .66, .33]}
    put(f[b"general"], npcClassColorBar=False, npcTypeColorBar=False, npcTypeColorText=False,
        nameNpcClassColor=False, castbarPlayerOffsetY=-226, castbarPlayerBarWidth=201, castbarPlayerBarHeight=15,
        castbarPlayerShowIcon=False, castbarPlayerSpellNameFontSize=11, castbarPlayerTimeFontSize=11,
        castbarTargetOffsetY=-95, castbarTargetBarWidth=276, castbarTargetBarHeight=30,
        castbarFocusBarWidth=160, castbarFocusBarHeight=17, castbarFocusOffsetY=-40,
        enableFocusCastbar=True, bossCastbarWidth=156, bossCastbarHeight=14, bossCastbarOffsetY=0,
        portraitBorderColorR=.92, portraitBorderColorG=.65, portraitBorderColorB=.34, portraitBorderColorA=1)
    for key, x, size in ((b"player", -188, 54), (b"target", 188, 88)):
        row = f[key]
        target = x > 0
        unit(row, x, -407, 276, 44, "LEFT" if target else "RIGHT", 7 if target else 0)
        role = "Target" if target else "Player"
        diameter = size + 2 * HALOS[role][1]
        put(row, texLayerEnabled=True, texLayerSourceMode="CUSTOM", texLayerSizeMode="MANUAL",
            texLayerCustomTexturePath=rf"Interface\AddOns\MSUF_Suite\Media\Glow{role}.tga",
            texLayerAnchorTarget="PORTRAIT", texLayerAnchor="CENTER", texLayerWidth=diameter,
            texLayerHeight=diameter, texLayerBlendMode="ADD", texLayerLevel=1,
            texLayerColorMode="CLASS" if target else "CUSTOM", texLayerAlpha=.85 if target else .7,
            texLayerColorR=.95, texLayerColorG=.22 if target else .61, texLayerColorB=.13 if target else .38)
        put(row, portraitPlacement="DETACHED", portraitDetachedPoint="CENTER", portraitDetachedTo="CENTER",
            portraitShape="CIRCLE", portraitRender="2D" if target else "CLASS", portraitLevelOffset=8,
            portraitOffsetX=-x, portraitOffsetY=-2 if target else -152, portraitSizeOverride=size,
            portraitWidth=size, portraitHeight=size, portraitBorderStyle="REACTION" if target else "CLASS_COLOR",
            portraitBorderThickness=3, portraitBorderArt="RELIEF", portraitZoom=115, portraitClickable=False,
            showName=target, nameClassColor=False, directNamePoint="CENTER", directNameRelativePoint="CENTER",
            nameTextAnchor="CENTER", directNameWidth=198, directNameOffsetX=0, directNameOffsetY=3,
            nameFontSize=16, showLevelIndicator=target, levelIndicatorAnchor="BOTTOMRIGHT",
            levelIndicatorOffsetX=-4, levelIndicatorOffsetY=-4, reverseFillBars=target, hpFontSize=20,
            textCenter="NONE" if target else "CURRENT", hpTextCenterFontSize=20, textLeft="PERCENT" if target else "NONE",
            directHealthLeftPoint="LEFT", directHealthLeftRelativePoint="LEFT", directHealthLeftOffsetX=4,
            directHealthLeftOffsetY=3, hpTextLeftFontSize=15, showPowerText=False)
    put(f[b"player"], powerBarDetached=True, detachedPowerBarAnchorToClassPower=False,
        detachedPowerBarSyncClassPower=False, detachedPowerBarAnchorMode="CENTER", detachedPowerBarHeight=18,
        detachedPowerBarWidth=201, detachedPowerBarOffsetX=188, detachedPowerBarOffsetY=191,
        detachedPowerBarTextOnBar=True, showPowerBar=True, showPowerText=True, powerTextCenter="CURRENT",
        powerFontSize=16, powerTextCenterFontSize=16, powerTextCenterOffsetX=0, powerTextCenterOffsetY=0)
    put(f[b"bars"], classPowerWidth=201, classPowerHeight=7, classPowerOffsetX=224, classPowerOffsetY=180,
        roundedCornerStrength=5, barOutlineThickness=2)
    unit(f[b"targettarget"], -188, -29, 74, 22)
    put(f[b"targettarget"], anchorFrameName="", anchorToUnitframe="target", point="TOP", relativePoint="BOTTOM")
    unit(f[b"pet"], -188, -470, 122, 23, power=4)
    for key in (b"targettarget", b"pet"):
        put(f[key], showHP=False, textCenter="NONE", directNamePoint="CENTER", directNameRelativePoint="CENTER",
            directNameOffsetX=0, directNameOffsetY=1, nameTextAnchor="CENTER", directNameWidth=f[key][b"width"]-4)
    unit(f[b"focus"], 0, 0, 160, 34, power=5)
    unit(f[b"boss"], 0, 0, 156, 32, power=5)
    put(f[b"boss"], bossLayoutMode="VERTICAL_DOWN", spacing=-78)
    for key in [b"player", b"target", b"focus"] + [("boss%d" % i).encode() for i in range(1, 6)]:
        lane = f[b"auras3"][b"perUnit"][key]
        main = key in (b"player", b"target")
        size = 27 if main else 16
        put(lane[b"layout"], buffGroupIconSize=size, debuffGroupIconSize=size,
            buffGroupOffsetY=32 if main else -50, debuffGroupOffsetY=32 if main else -50,
            buffAnchor="TOPLEFT", debuffAnchor="TOPRIGHT")
        put(lane[b"layoutShared"], buffGrowthX="RIGHT", debuffGrowthX="LEFT", maxBuffs=4, maxDebuffs=4)
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        row = f[key]
        party = key == b"gf_party"
        put(row, point="TOPLEFT", anchorPoint="TOPLEFT", relativePoint="TOPLEFT", anchorToFrame="UIParent",
            offsetX=57 if party else 6, offsetY=-304 if party else -155, showPlayer=not party,
            width=115 if party else 50, height=40 if party else 22, spacing=16 if party else 4,
            unitsPerColumn=5, maxColumns=1 if party else 8, growth="DOWN", powerHeight=3,
            portraitMode="LEFT" if party else "OFF", portraitShape="CIRCLE", portraitRender="CLASS",
            portraitSizeOverride=46, portraitPlacement="ATTACHED", portraitBorderStyle="CLASS_COLOR",
            portraitBorderArt="RELIEF", nameFontSize=11 if party else 9, nameMaxChars=9 if party else 5,
            nameAnchor="CENTER", nameOffsetX=0, nameOffsetY=0, showGroupNumber=False, roleIcon=False,
            readyCheckY=0, readyCheckX=0, statusOffsetY=0, showHPText=False, leaderIcon=party)
        for i, lane in enumerate((b"externals", b"debuff", b"buff")):
            put(row[b"auras"][lane], x=2+i*14, y=4, size=12, max=1 if party else 0)
    return encode(inherit_frame_fonts(data), "MSUF3:")


def base_modules():
    data = source("Nexus", "Module", "MSUFM1:MSUF3:")
    m = data[b"profile"][b"suite"][b"modules"]
    a = m[b"actionbars"]
    put(a, borderColor="121012", slotColor="171319", buttonShape=1, castAnimations=True)
    for i, x in ((1, -226), (2, 226)):
        put(a, **{f"bar{i}{k}": v for k, v in dict(X=x, Y=29, Size=32, Spacing=1, Visibility=5,
            ShowEmpty=False, Rows=1, Buttons=12, KeybindSize=10, CountSize=11).items()})
    put(a, bar4Visibility=4, bar5Visibility=6, bar4Rows=2, bar4X=650, bar4Size=29,
        bar4Spacing=2, bar4Y=16, bar11Size=20, bar12Size=20, bar11X=-380, bar12X=380, bar11Y=78, bar12Y=78)
    put(m[b"cooldownManager"], ess_size=32, ess_maxIcons=6, ess_perRow=6, ess_spacing=2, ess_y=-180,
        uti_size=32, uti_gap=51, uti_perRow=6, uti_maxIcons=6, uti_spacing=2, buf_on=False)
    put(m[b"minimap"], shape=2, size=264, x=-10, y=-12, infoLocationWidth=248, infoLocationSize=13,
        infoFPS=True, infoLatency=True, infoWeather=False, infoLocationColor="f4ece4", styleGlow=True)
    put(m[b"objectives"], width=266, height=474, y=-338, x=-10, backgroundOpacity=62, backgroundColor="18131c")
    put(m[b"damageMeter"], w1X=-12, w1Y=22, w1Width=247, w1Height=196, barHeight=20,
        bgColor="1c1821", borderColor="302237", bgAlpha=88, headerColor="18141a")
    put(m[b"chat"], windowWidth=420, windowHeight=185, panelAlpha=0, borderColor="161317")
    put(m[b"dataTexts"], enabled=False)
    put(m[b"xpBar"], width=264, height=12, x=-10, y=-288, point=3, customFill="9970c8")
    put(m[b"playerAuras"], iconHeight=32, iconWidth=32, perRow=19, spacing=4, debuffOffset=82,
        x=-18, debuffX=-15, rowSpacing=4)
    put(m[b"buffReminders"], point=2, x=0, y=-18, columns=5, size=29, spacing=4)
    return encode(inherit_module_fonts(data), "MSUFM1:MSUF3:")


def skin():
    data = source("Nexus", "Skin", "MSKIN1:")
    put(data, name=NAME)
    db = data[b"payload"]
    for key in (b"accent", b"accentAlt", b"checkmark", b"microIconPressed"):
        db[b"theme"][b"colors"][key] = [.93, .61, .38, 1]
    put(db[b"geometry"], radius=6)
    put(db[b"icons"][b"microMenu"], layoutPoint="TOPRIGHT", layoutRelativePoint="TOPRIGHT",
        layoutX=-10, layoutY=-306, visibility="mouseover", buttonsPerLine=14, scale=.5, spacing=0)
    return encode(inherit_skin_fonts(data), "MSKIN1:")


def glow_edge(width, height, margin, radius, left, right):
    """Uncompressed BGRA. Transparent center, dark keyline and a soft outer falloff."""
    header = struct.pack("<BBB5x4xHHBB", 0, 0, 2, width, height, 32, 8)
    pixels = bytearray(header)
    for y in range(height):
        dy = abs(y + .5 - height / 2) - (height / 2 - margin - radius)
        for x in range(width):
            dx = abs(x + .5 - width / 2) - (width / 2 - margin - radius)
            distance = math.hypot(max(0, dx), max(0, dy)) + min(0, max(dx, dy)) - radius
            t = max(0, min(1, (x - margin) / (width - 2 * margin)))
            color = [round(a + (b - a) * t) for a, b in zip(left, right)]
            if distance < -2:
                alpha = 0
            elif distance < 0:
                color, alpha = [11, 9, 17], 243
            else:
                alpha = round(255 * (.72 * math.exp(-distance ** 2 / 4) + .28 * max(0, 1 - distance / margin) ** 2))
            pixels.extend((*reversed(color), alpha))
    return bytes(pixels)


def edge_assets():
    violet, mint = (172, 92, 228), (96, 215, 213)
    yield "Trim", glow_edge(256, 64, 10, 10, violet, mint)
    yield "Health", glow_edge(512, 128, 18, 15, (226, 109, 66), (255, 75, 59))
    yield "TargetBar", glow_edge(512, 128, 18, 15, (255, 82, 67), (98, 177, 229))
    yield "Power", glow_edge(512, 64, 10, 10, violet, mint)


def edge(row, slot, asset, anchor, width, height):
    values = dict(Enabled=True, SourceMode="CUSTOM", SizeMode="MANUAL",
                  CustomTexturePath=rf"Interface\AddOns\MSUF_Suite\Media\Glow{asset}.tga",
                  AnchorTarget=anchor, Anchor="CENTER", OffsetX=0, OffsetY=0,
                  Width=width, Height=height, BlendMode="BLEND", Level=6, ColorMode="CUSTOM",
                  ColorR=1, ColorG=1, ColorB=1, ColorTreatment="ORIGINAL", Alpha=1,
                  RoundedClip=False, FollowFrameAlpha=True, Visibility="ALWAYS")
    put(row, **{f"texLayer{slot}{k}": value for k, value in values.items()})


def frames():
    data = decode(base_frames(), "MSUF3:")
    f = data[b"payload"]
    put(f[b"general"], showRestingIndicator=False)
    for key in (b"player", b"target"):
        row = f[key]
        target = key == b"target"
        layout = f[b"auras3"][b"perUnit"][key][b"layout"]
        put(layout, buffIconHeightPercent=100, debuffIconHeightPercent=100)
        put(row, frameBarShape="ROUNDED", portraitBorderArt="FLAT",
            portraitBorderStyle="CUSTOM", portraitBorderThickness=2,
            portraitBorderColorR=.055, portraitBorderColorG=.035, portraitBorderColorB=.04,
            portraitBorderColorA=1, portraitZoom=105, texLayerColorMode="CUSTOM",
            texLayerColorR=1, texLayerColorG=.26 if target else .35,
            texLayerColorB=.14, texLayerAlpha=.98, showRestingIndicator=False)
        edge(row, 2, "TargetBar" if target else "Health", "FRAME", 297, 61)
    edge(f[b"player"], 3, "Power", "POWER", 209, 26)
    # Detached power defaults to layer 6. Its text must clear both fill and rim.
    put(f[b"player"], detachedPowerBarFrameLevelOffset=6, texLayer3Level=7, powerTextLayer=8)
    put(f[b"target"], hpTextLeftHidePercentSymbol=True, directHealthLeftOffsetX=8,
        levelIndicatorOffsetX=-9, levelIndicatorOffsetY=6)
    put(f[b"targettarget"], frameBarShape="ROUNDED")
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        put(f[key], frameBarShape="ROUNDED", roleIcon=True, borderEnabled=True, borderSize=1,
            borderR=.06, borderG=.04, borderB=.08, borderA=1)
    put(f[b"bars"], roundedCornerStrength=8, barOutlineThickness=1)
    return encode(data, "MSUF3:")


def modules():
    data = decode(base_modules(), "MSUFM1:MSUF3:")
    m = data[b"profile"][b"suite"][b"modules"]
    a = m[b"actionbars"]
    for i in (1, 2, 11, 12):
        # Mouseover remains available while exploring without a selected unit.
        settings = dict(Visibility=7, ResumeVisibility=7, UseGlobalVisibility=False,
                        CondCombine=1, CondCombat=2, CondTarget=2, CondMouseover=True,
                        FadeAlpha=0, FadeDuration=.3, Background=True, BackgroundAlpha=91,
                        BackgroundPadding=3, BackgroundBorder=0, BackgroundColor="100f15")
        put(a, **{f"bar{i}{k}": v for k, v in settings.items()})
    put(a, mouseoverShowAll=True, bar4FadeDuration=.3)
    # The native hover strip catches clicks over Glow's right action bar.
    put(m[b"bags"], bagBarVisibility=5)  # NEVER
    put(m[b"chat"], idleSeconds=10, idleAlpha=0, idleFadeDuration=.45, toolbarHoverOnly=True,
        noChatFade=False, messageFading=True, messageTimeVisible=14, messageFadeDuration=2)
    put(m[b"minimap"], trackingIcon=2, calendarIcon=2, shape=1, styleGlow=False, styleGlowScale=100, styleBackdrop=False,
        borderClassColor=False, borderSize=1, borderColor="100f17", shadowSize=2, y=-34,
        infoLocationSize=11, infoLocationColor="f7d184", infoLocationY=-4,
        infoCoordinates=False, infoFPSAnchor=7, infoFPSWidth=56, infoFPSX=5, infoFPSY=4,
        infoLatencyAnchor=9, infoLatencyWidth=58, infoLatencyX=-5, infoLatencyY=4,
        infoClockAnchor=8, infoClockY=4, infoClockSize=10, infoClockWidth=78)
    put(m[b"xpBar"], displayStyle=2, y=-10, height=14, levelTextVisibility=3, xpTextVisibility=3,
        percentTextVisibility=2, percentTextSize=10, percentTextFormat=2,
        customFill="995abf", customRested="4f7390", customPanel="151322", customBorder="171320", borderSize=1)
    put(m[b"objectives"], showHeader=True, colorStyle=2, titleSize=12, entrySize=12,
        sectionSize=13, objectiveSize=11, compactQuestRows=True, questProgressColumn=True,
        showQuestLevel=False, groupUnderlines=True, titleColor="f3ebdc", textColor="f4d989",
        dividerColor="74c3cf", backgroundColor="17141e", backgroundOpacity=78)
    put(m[b"damageMeter"], windowEntrance=2, bgColor="14121c", bgAlpha=85, barHeight=18, headerColor="18151c",
        borderColor="18141f", borderSize=1, w1Width=264, w1Height=210, w1X=-10, w1Y=12)
    put(m[b"nameplates"], nativeSize=2, friendlyNPCs=5, enemyLevelEnabled=True, enemyLevelSize=11,
        enemyHealthTextOffsetY=0, enemyHealthTextSize=11, enemyTargetStyle=10, enemyTargetLayout=2)
    return encode(data, "MSUFM1:MSUF3:")


def build():
    text = "local _, Suite = ...\n-- Portrait Focused Glow. Generated by tools/build_glow_factory.py.\n"
    for part, fn in (("Frames", frames), ("Module", modules), ("Skin", skin)):
        text += assignment("Suite.Glow" + part + "Compact", fn())
    return text


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    check = parser.parse_args().check
    write(PRESETS / "GlowFactory.lua", build(), check)
    assets = [(role, halo_texture(*geometry)) for role, geometry in HALOS.items()]
    for role, data in assets + list(edge_assets()):
        path = PRESETS.parent / "MSUF_Suite" / "Media" / f"Glow{role}.tga"
        if check:
            if path.read_bytes() != data:
                raise SystemExit("Portrait texture differs from generator " + str(path))
        else:
            path.write_bytes(data)
