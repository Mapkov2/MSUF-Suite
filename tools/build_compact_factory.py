"""Build the two compact setup profiles from Suite's own Nexus schemas."""
import argparse

from build_forever_factory_preview import encode
from build_modern_dark_factory import PRESETS, assignment, put, write
from build_nexus_factory import source, unit

LAYOUTS = {"Centered": "Centered UI", "Deck": "Steam Deck"}
MODULE = "MSUFM1:MSUF3:"


def groups(db, deck):
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        row = db[key]
        party = key == b"gf_party"
        width = (148 if deck else 116) if party else 94
        anchor = "BOTTOMLEFT" if deck else "LEFT"
        put(row, point=anchor, relativePoint=anchor, anchorPoint=anchor,
            offsetX=(144 if party else 16) if deck else (580 if party else 14),
            offsetY=(95 if party else 84) if deck else 4,
            width=width, height=48 if party else 39, spacing=4, maxColumns=1 if party else 5,
            unitsPerColumn=5 if party else 4 if key == b"gf_mythicraid" else 8,
            nameFontSize=14 if deck and party else 11, nameMaxChars=8 if party else 6,
            nameClassColor=deck, nameColorMode="CLASS" if deck else "CUSTOM",
            powerBarEnabled=False, powerHeight=0, roleIconY=2, roleIconX=2,
            threatTextEnabled=False, pvpIconY=2, pvpIconX=62,
            readyCheckX=width // 2 - 8, summonX=width // 2 - 22,
            resurrectX=8 - width // 2, phaseX=16, raidMarkerX=-15,
            groupNumberY=2, statusTextSize=10)
        for i, lane in enumerate((b"externals", b"debuff", b"buff")):
            put(row[b"auras"][lane], x=17 + i * 14, y=2, size=12, stackSize=8, cooldownSize=8)


def frames(name, deck):
    env = source("Nexus", "Frames", "MSUF3:")
    put(env, profile=name)
    db = env[b"payload"]
    player, target = db[b"player"], db[b"target"]
    # Virtual 1000-unit canvas. The compact player has exactly the width of
    # twelve keys. Keep all twelve bindings accessible on the main bar.
    unit(player, -310 if deck else 0, -112 if deck else -240, 190 if deck else 299,
         56 if deck else 20, power=9 if deck else 0)
    unit(target, 310 if deck else 230, -112 if deck else -164, 190 if deck else 148,
         56 if deck else 34, power=9 if deck else 5)
    unit(db[b"focus"], 310 if deck else 230, -255 if deck else -279, 164 if deck else 148, 32, power=5)
    unit(db[b"pet"], -310 if deck else -228, -232 if deck else -250, 146 if deck else 126, 28, power=4)
    companion = db[b"targettarget"]
    unit(companion, 0, -28, 130, 16)
    put(companion, anchorFrameName="", anchorToUnitframe="target", point="TOP", relativePoint="BOTTOM",
        showHP=False, textCenter="NONE", directNamePoint="CENTER", directNameRelativePoint="CENTER",
        directNameOffsetX=0, directNameOffsetY=0, directNameWidth=122, nameFontSize=10)
    unit(db[b"boss"], 340 if deck else 418, 315, 142, 30, power=4)
    put(db[b"boss"], bossLayoutMode="VERTICAL_DOWN", spacing=-75)
    for row in (player, target):
        put(row, showName=deck or row is target, showHP=deck or row is target,
            textCenter="PERCENT" if deck else "NONE", directNameWidth=row[b"width"] - 10,
            nameFontSize=18 if deck else 12, directNameOffsetY=3,
            hpTextCenterFontSize=15 if deck else 11, hpFontSize=15 if deck else 11,
            directHealthCenterPoint="RIGHT", directHealthCenterRelativePoint="BOTTOMRIGHT",
            directHealthCenterOffsetX=-3, directHealthCenterOffsetY=6)
    if not deck:
        put(player, showPowerBar=True, showPowerText=True, powerTextCenter="CURRENT",
            powerBarDetached=True, detachedPowerBarWidth=299, detachedPowerBarHeight=13,
            detachedPowerBarOffsetX=0, detachedPowerBarOffsetY=36, powerFontSize=10,
            powerTextCenterFontSize=10, textCenter="NONE")
    put(db[b"bars"], roundedFramesEnabled=False, roundedUnitFrames=False, roundedPowerBars=False,
        roundedGroupFrames=False, roundedCastbars=False, roundedClassResources=False,
        classPowerWidth=190 if deck else 299, classPowerHeight=7,
        classPowerOffsetX=-2, classPowerOffsetY=-59 if deck else 30)
    put(db[b"general"], castbarPlayerBarWidth=336 if deck else 299,
        castbarPlayerBarHeight=21, castbarPlayerOffsetY=-262 if deck else -167,
        castbarTargetBarWidth=target[b"width"], castbarTargetOffsetY=27 if deck else 20,
        castbarFocusBarWidth=db[b"focus"][b"width"], castbarFocusOffsetY=18,
        bossCastbarWidth=142, bossCastbarHeight=14)
    for key, lane in db[b"auras3"][b"perUnit"].items():
        if key not in (b"player", b"target", b"focus") and not key.startswith(b"boss"):
            continue
        row = db[b"boss" if key.startswith(b"boss") else key]
        offset = -row[b"height"] - (18 if key.startswith(b"boss") or key == b"player" else 8)
        if key == b"player" and not deck:
            offset = 56
        put(lane[b"layout"], buffGroupOffsetY=offset, debuffGroupOffsetY=offset,
            buffGroupIconSize=16, debuffGroupIconSize=16, buffSpacing=2, debuffSpacing=2)
        put(lane[b"layoutShared"], maxBuffs=3, maxDebuffs=3)
    if deck:
        # Pet auras have no unit-specific geometry in the base profile.
        pet = {b"layout": {}, b"layoutShared": {}}
        put(pet, overrideLayout=True, overrideSharedLayout=True)
        for kind, anchor, direction in (("buff", "TOPRIGHT", "LEFT"), ("debuff", "TOPLEFT", "RIGHT")):
            put(pet[b"layout"], **{kind + "Anchor": anchor, kind + "GroupOffsetX": 0, kind + "GroupOffsetY": -34,
                kind + "GroupIconSize": 16, kind + "Spacing": 2, kind + "IconHeightPercent": 100})
            put(pet[b"layoutShared"], **{kind + "GrowthX": direction, kind + "GrowthY": "DOWN",
                kind + "PerRow": 3, "max" + kind.capitalize() + "s": 3})
        db[b"auras3"][b"perUnit"][b"pet"] = pet
    groups(db, deck)
    return encode(env, "MSUF3:")


def buttons(config, deck):
    put(config, buttonShape=1, borderColor="101216", borderSize=1, borderClassColor=False)
    for index in (1, 2, 3, 4, 5, 11, 12):
        special = index > 10
        visibility = (5 if deck else 1) if index <= 2 else 4
        if deck:
            point, x, y = 7, (12, 12, 348, 348, 684)[index-1] if not special else 684, 6
            if index in (2, 4, 11, 12):
                y = 68 if index == 12 else 38
        else:
            point, x, y = 5, 0, -294 if index == 1 else -268
            if index == 3:
                y = -414
            elif index in (4, 5):
                x, y = (230 if index == 4 else -230), -420
            elif special:
                x, y = (-112 if index == 11 else 112), -452
        values = dict(Visibility=visibility, Point=point, X=x, Y=y, FadeDuration=.2,
                      Buttons=10 if special else 12, Size=20 if special else 26 if deck else 24,
                      Spacing=1, Rows=2 if index in (4, 5) and not deck else 1,
                      HeightPercent=100, Vertical=False, KeybindSize=9, CountSize=10, CooldownSize=12,
                      LeftEndcap=1, RightEndcap=1, ShowEmpty=False, ClickThrough=False, HideGamepad=False)
        put(config, **{f"bar{index}{k}": v for k, v in values.items()})

def modules(deck):
    env = source("Nexus", "Module", MODULE)
    m = env[b"profile"][b"suite"][b"modules"]
    accent = "f1b269" if deck else "78b7e9"
    buttons(m[b"actionbars"], deck)
    put(m[b"nameplates"], enemyTargetMarker=True, enemyTargetStyle=10, enemyTargetLayout=2,
        enemyTargetColor=accent if deck else "ffffff", enemyTargetMarkerSize=18, enemyTargetOffsetX=0)
    put(m[b"cooldownManager"], ess_y=-152 if deck else -320, ess_perRow=5 if deck else 10,
        ess_maxIcons=5 if deck else 10, ess_size=30 if deck else 27, ess_spacing=3,
        ess_cdSize=12, ess_stackSize=10, uti_on=deck, uti_perRow=6, uti_maxIcons=6,
        uti_size=25, uti_gap=6, uti_spacing=3, buf_gap=10 if deck else 20,
        buf_size=22, buf_spacing=3, buf_side=2 if deck else 1, buf_maxIcons=6, buf_perRow=6)
    put(m[b"minimap"], point=9 if deck else 3, x=-14, y=12 if deck else -28, size=302 if deck else 228,
        infoLocationWidth=176, infoClockAnchor=2 if deck else 8, infoClockY=23 if deck else 1,
        infoCoordinates=False, infoFPS=False, infoLatency=False, infoLocationColor="ffffff",
        infoLocationSize=15 if deck else 12, infoClock=not deck, borderColor="101216")
    put(m[b"dataTexts"], bar1Enabled=True, bar1Visibility=1, bar1Point=9 if deck else 3,
        bar1X=-14, bar1Y=314 if deck else -256, bar1Width=302 if deck else 228,
        bar1Height=27 if deck else 22, bar1AccentColor=accent, bar1BackgroundOpacity=84)
    put(m[b"objectives"], enabled=True, nativeOutsideRaids=False, width=302 if deck else 228,
        height=478 if deck else 508, x=-14, y=-76 if deck else -280,
        showHeader=True, groupQuestsByHeader=True, groupReadyQuests=True,
        entrySize=16 if deck else 13, objectiveSize=14 if deck else 12, sectionSize=16 if deck else 13,
        questCurrentZoneFirst=True, showQuestObjectiveIcons=True, showQuestItems=True,
        backgroundColor="101216", backgroundOpacity=36 if deck else 77, titleColor=accent,
        focusedColor=accent, groupUnderlines=True, dividerColor="554231" if deck else "324052")
    put(m[b"chat"], windowWidth=535 if deck else 388, windowHeight=278 if deck else 207,
        windowX=18, windowY=638 if deck else 24, panelAlpha=44 if deck else 78,
        fontSize=16 if deck else 12, accentColor=accent, idleSeconds=10 if deck else 0,
        idleAlpha=0 if deck else 20, idleFadeDuration=.35, animateInput=True)
    put(m[b"damageMeter"], windowCount=1 if deck else 2, visibility=2, w1Type=1,
        w1Width=222, w1Height=140, w1X=-8, w1Y=8, w2Type=3, w2X=-233, w2Y=8, w2Width=222,
        w2Height=140, w1HideWorld=False, w2HideWorld=False, w1LoadVisibility=3, w2LoadVisibility=3)
    if deck:
        put(m[b"damageMeter"], w1X=-350, w1Y=84, w1Height=110, w1LoadVisibility=5)
    put(m[b"xpBar"], width=238 if deck else 299, height=20 if deck else 11,
        point=3 if deck else 5, x=-14 if deck else 0, y=-12 if deck else -313,
        displayStyle=2, borderSize=1, customFill="e58d31" if deck else "9162c0",
        xpTextSize=13 if deck else 9, levelTextSize=13 if deck else 9, percentTextSize=13 if deck else 9)
    put(m[b"buffReminders"], size=24, columns=6, spacing=4, point=2, x=0, y=-14)
    put(m[b"playerAuras"], x=-12 if deck else -54, y=674 if deck else 0,
        iconWidth=28, iconHeight=28, spacing=4, perRow=6 if deck else 8)
    put(m[b"playerAuras"], debuffOffset=68)
    if deck:
        # The buff container starts after Blizzard's 15-unit collapse button.
        put(m[b"playerAuras"], debuffX=-15)
    for key in (b"lootRolls", b"lootToastFilter", b"characterPanel", b"questProgress", b"announcements"):
        put(m.setdefault(key, {}), enabled=True)
    put(m[b"announcements"], anchor=1, x=0, y=-54, scale=70, animateBanner=True,
        showBoxArt=False, showFrame=True, frameStyle=2, colorStyle=2, zoneColor=accent,
        backgroundColor="101216", backgroundOpacity=75, questColor=accent)
    put(m[b"questProgress"], cardStyle=2, animate=True, maxNotices=2, width=320, x=0, y=-142,
        backgroundColor="101216", questTitleColor=accent, progressColor=accent, duration=3.5)
    return encode(env, MODULE)


def skin(name, deck):
    env = source("Nexus", "Skin", "MSKIN1:")
    put(env, name=name)
    db = env[b"payload"]
    put(db[b"theme"], menuAnimations=True)
    put(db[b"geometry"], radius=4 if deck else 1)
    if deck:
        for key in (b"accent", b"accentAlt", b"checkmark", b"microIconPressed"):
            db[b"theme"][b"colors"][key] = [.95, .65, .31, 1]
    corner = "BOTTOMRIGHT" if deck else "TOPRIGHT"
    put(db[b"icons"][b"microMenu"], layoutPoint=corner, layoutRelativePoint=corner,
        layoutX=-350 if deck else -247, layoutY=12 if deck else -126,
        orientation="horizontal" if deck else "vertical", buttonsPerLine=7 if deck else 14)
    if deck:
        put(db[b"icons"][b"microMenu"], layoutWidth=222, scale=.79)
    return encode(env, "MSKIN1:")


def build(key):
    text = "local _, Suite = ...\n-- Generated by tools/build_compact_factory.py.\n"
    deck, name = key == "Deck", LAYOUTS[key]
    for part, compact in (("Frames", frames(name, deck)), ("Module", modules(deck)), ("Skin", skin(name, deck))):
        text += assignment("Suite." + key + part + "Compact", compact)
    return text


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for key in LAYOUTS:
        write(PRESETS / (key + "Factory.lua"), build(key), args.check)
