"""Build Nexus from the bundled MSUF frame, module and skin schemas."""
import argparse

from build_forever_factory_preview import decode, encode
from build_modern_dark_factory import PRESETS, assignment, literal, put, write
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts


def source(layout, part, prefix):
    return decode(literal(PRESETS / (layout + "Factory.lua"), layout + part + "Compact"), prefix)


def unit(config, x, y, width, height, portrait=None, power=0):
    for key in list(config):
        if key.startswith(b"direct") or key in (b"anchorToUnitframe", b"_screenRefH",
                                                b"screenPositionMode", b"screenPositionHeight"):
            del config[key]
    put(config, enabled=True, anchorFrameName="UIParent", point="CENTER", relativePoint="CENTER",
        offsetX=x, offsetY=y, width=width, height=height, cooldownAnchorFrameTop=False,
        healthColorMode="CLASS", barTexture="Solid", hpBarAlpha=1, hpBgAlpha=.88,
        showName=True, showHP=True, showPowerBar=power > 0, powerBarHeight=power or 4,
        # Direct text slots share the frame center. A thin embedded strip is
        # visual only. The player's detached resource bar opts into its own text.
        embedPowerBarIntoHealth=True, powerBarDetached=False, showPowerText=False,
        powerBarAlpha=1, powerBarBgAlpha=.85, nameClassColor=True, nameColorMode="DEFAULT",
        nameFontSize=12, hpFontSize=12, hpTextCenterFontSize=12, powerFontSize=9,
        showLevelIndicator=portrait is not None, levelIndicatorSize=13, levelIndicatorDifficultyColor=True,
        textLeft="NONE", textRight="NONE", textCenter="CURPERCENT", hpTextSeparator=" | ",
        powerTextLeft="NONE", powerTextRight="NONE", powerTextCenter="NONE",
        powerOffsetX=0, powerOffsetY=0, hpOffsetX=0, hpOffsetY=0, directTextLayout=True,
        directHealthCenterPoint="CENTER", directHealthCenterRelativePoint="CENTER",
        directHealthCenterOffsetX=0, directHealthCenterOffsetY=(power + 1) // 2,
        directPowerCenterPoint="CENTER", directPowerCenterRelativePoint="CENTER",
        directPowerCenterOffsetX=0, directPowerCenterOffsetY=0,
        portraitMode=portrait or "OFF", portraitPlacement="ATTACHED", portraitShape="SQUARE",
        portraitSizeMode="UNIFORM", portraitRender="2D", portraitSizeOverride=height,
        portraitWidth=height, portraitHeight=height, portraitOffsetX=0, portraitOffsetY=0,
        portraitAlpha=100, portraitBorderStyle="CUSTOM", portraitBorderThickness=1,
        portraitBorderColorR=.13, portraitBorderColorG=.13, portraitBorderColorB=.13, portraitBorderColorA=1)
    right = portrait == "RIGHT"
    side = "RIGHT" if right else "LEFT"
    put(config, directNamePoint="BOTTOM" + side, directNameRelativePoint="TOP" + side,
        nameTextAnchor="TOP" + side, directNameWidth=width + (height if portrait else 0) - 30,
        directNameOffsetX=(height if right else -height) if portrait else 0, directNameOffsetY=2,
        nameOffsetX=0, nameOffsetY=0, levelIndicatorAnchor="TOPLEFT" if right else "TOPRIGHT",
        # TOPLEFT/TOPRIGHT anchors use the top of the level text. Leave the
        # entire line above health, on the same baseline as the name.
        levelIndicatorOffsetX=12 if right else -12, levelIndicatorOffsetY=18 if portrait else 10)


def groups(db):
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        row = db[key]
        party = key == b"gf_party"
        for field in (b"screenPositionMode", b"screenPositionHeight", b"positionMigrationCount",
                      b"positionMigrationDX", b"positionMigrationDY"):
            row.pop(field, None)
        put(row, enabled=True, showPlayer=True, anchorToFrame="UIParent", positionMode="GRID_BOUNDS_V2",
            point="LEFT", anchorPoint="LEFT", relativePoint="LEFT", offsetX=400 if party else 10,
            offsetY=0 if party else 36, width=150 if party else 120, height=60 if party else 54,
            growth="DOWN", spacing=6, unitsPerColumn=5, maxColumns=1 if party else 4 if key == b"gf_mythicraid" else 8,
            nameAnchor="TOPLEFT", nameOffsetX=3, nameOffsetY=-3, nameFontSize=12, nameBarEnabled=False,
            gfBarMode="class", healthColorMode="CLASS", barTexture="Solid", portraitMode="OFF",
            nameClassColor=True, nameColorMode="CLASS", showHPText=False, showPowerText=False,
            textLeft="NONE", textCenter="NONE", textRight="NONE", powerBarEnabled=True, powerHeight=6,
            fontOverride=True, nameShortenEnabled=True, nameNoEllipsis=True, nameClipSide="RIGHT", nameMaxChars=9 if party else 7,
            fontStyle={k.encode(): True for k in ("nameFontSize", "nameShortenEnabled", "nameMaxChars", "nameNoEllipsis", "nameClipSide")},
            leaderIconAnchor="TOPRIGHT", leaderIconSize=12, leaderIconX=-2, leaderIconY=-2,
            assistIconAnchor="TOPRIGHT", assistIconSize=12, assistIconX=-2, assistIconY=-2,
            raidMarkerAnchor="TOPRIGHT", raidMarkerSize=12, raidMarkerX=-16, raidMarkerY=-2,
            roleIcon=True, roleIconStyle="MSUF_ROLES", roleIconAnchor="BOTTOMLEFT", roleIconX=3, roleIconY=7, roleIconSize=13,
            roleIconShowTank=True, roleIconShowHealer=True, roleIconShowDPS=False,
            groupNumberAnchor="BOTTOMRIGHT", groupNumberX=-3, groupNumberY=7, groupNumberSize=10,
            statusTextSize=10, statusOffsetY=2, statusGhostTextSize=10, statusGhostOffsetY=2,
            statusAFKTextSize=10, statusAFKOffsetY=2, statusDNDTextSize=10, statusDNDOffsetY=2,
            readyCheckAnchor="CENTER", readyCheckSize=12, readyCheckX=66 if party else 51, readyCheckY=2,
            resurrectAnchor="CENTER", resurrectIconSize=12, resurrectX=-66 if party else -51, resurrectY=2,
            summonAnchor="CENTER", summonIconSize=12, summonX=52 if party else 37, summonY=2,
            phaseAnchor="LEFT", phaseIconSize=12, phaseX=17, phaseY=2,
            pvpIconAnchor="BOTTOMLEFT", pvpIconSize=10, pvpIconX=66, pvpIconY=7,
            borderEnabled=True, borderSize=1, borderR=.12, borderG=.12, borderB=.12, borderA=1)
        # Keep the name, status and aura rows separate on both clients.
        auras = row[b"auras"]
        put(auras, blizzardIconSize=14)
        for i, lane in enumerate((b"externals", b"debuff", b"buff")):
            put(auras[lane], anchor="BOTTOMLEFT", growth="RIGHTUP", x=18 + i * 16, y=7,
                size=14, max=1, perRow=1, cooldownSize=8, stackSize=8)


def frames():
    envelope = source("ModernDark", "Frames", "MSUF3:")
    put(envelope, profile="Nexus")
    db = envelope[b"payload"]
    general = db[b"general"]
    put(general, anchorToCooldown=False, anchorName="UIParent", barMode="class", useClassColors=True,
        darkMode=False, enableHealthGradient=False, enableGradient=False, powerColorMode="power",
        barBgColorMode="custom", barBgMatchHPColor=False, classBarBgR=.07, classBarBgG=.07, classBarBgB=.07,
        npcClassColorBar=True, nameClassColor=True, nameNpcClassColor=True, npcTypeColorText=True,
        barOutlineColorR=.11, barOutlineColorG=.11, barOutlineColorB=.11, barOutlineColorA=1,
        fontSize=12, nameFontSize=12, hpFontSize=12, powerFontSize=12, noOutline=False, fontShadowOpacity=1,
        castbarArtworkEnabled=False, castbarTexture="Solid", castbarBackgroundTexture="Solid",
        enablePlayerCastbar=True, castbarPlayerDetached=True, castbarPlayerAnchorToUtility=False,
        castbarPlayerOffsetX=0, castbarPlayerOffsetY=-457, castbarPlayerBarWidth=350, castbarPlayerBarHeight=30,
        castbarPlayerMatchWidth=False, castbarPlayerShowIcon=True, castbarPlayerSpellNamePosition="LEFT",
        castbarPlayerSpellNameAlign="LEFT", castbarPlayerTimePosition="RIGHT", castbarPlayerTimeFormat="CURRENT",
        castbarPlayerSpellNameFontSize=14, castbarPlayerTimeFontSize=14, castbarPlayerTimeOffsetX=-4,
        castbarPlayerTextOffsetX=4, castbarPlayerTextOffsetY=0, castbarPlayerTimeOffsetY=0,
        playerCastbarOverrideEnabled=True, playerCastbarOverrideMode="CUSTOM",
        playerCastbarOverrideR=.898, playerCastbarOverrideG=.729, playerCastbarOverrideB=.267,
        enableTargetCastbar=True, castbarTargetDetached=False, castbarTargetMatchWidth=False,
        castbarTargetOffsetX=0, castbarTargetOffsetY=21, castbarTargetBarWidth=247, castbarTargetBarHeight=20,
        castbarTargetShowIcon=True, castbarTargetSpellNameFontSize=12, castbarTargetTimeFontSize=12,
        castbarFocusDetached=False, castbarFocusBarWidth=200, castbarFocusBarHeight=17,
        castbarFocusOffsetX=0, castbarFocusOffsetY=-61)
    # Virtual canvas at 0.64 scale is 1200 units tall. MSUF's width excludes the outer portrait.
    unit(db[b"player"], -259, -285, 201, 46, "LEFT")
    unit(db[b"target"], 259, -285, 201, 46, "RIGHT", 7)
    unit(db[b"pet"], -52, 0, 101, 31, power=6)
    unit(db[b"targettarget"], 52, 0, 101, 31)
    for name, owner, point, relative in (("pet", "player", "BOTTOMRIGHT", "BOTTOMLEFT"),
                                         ("targettarget", "target", "BOTTOMLEFT", "BOTTOMRIGHT")):
        put(db[name.encode()], anchorFrameName="", anchorToUnitframe=owner, point=point, relativePoint=relative,
            hpFontSize=10, hpTextCenterFontSize=10, nameFontSize=10, directNameWidth=101)
    unit(db[b"focus"], 509, -157, 160, 40, "RIGHT", 6)
    unit(db[b"boss"], 608, 385, 160, 41, "RIGHT", 7)
    put(db[b"boss"], bossLayoutMode="VERTICAL_DOWN", spacing=-100)
    put(db[b"player"], powerBarDetached=True, detachedPowerBarAnchorToClassPower=False,
        detachedPowerBarSyncClassPower=False, detachedPowerBarAnchorMode="CENTER", detachedPowerBarHeight=20,
        detachedPowerBarWidth=300, detachedPowerBarOffsetX=259, detachedPowerBarOffsetY=26,
        detachedPowerBarTextOnBar=True, showPowerText=True, showPowerBar=True, powerTextCenter="CURRENT",
        powerFontSize=12, powerTextCenterFontSize=12, powerTextCenterOffsetX=0, powerTextCenterOffsetY=0)
    put(db[b"bars"], showClassPower=True, classPowerAnchorToCooldown=False, classPowerCooldownTopAnchor=False,
        classPowerWidthMode="custom", classPowerWidth=300, classPowerHeight=13, classPowerGap=3,
        classPowerOffsetX=208, classPowerOffsetY=-1, detachedPowerBarWidthMode="manual",
        classPowerTexture="Solid", powerBarTexture="Solid", barOutlineThickness=1, showBarBorder=True,
        roundedFramesEnabled=True, roundedUnitFrames=True, roundedGroupFrames=True, roundedCornerStrength=3,
        roundedPowerBars=True, roundedCastbars=True, roundedClassResources=True)
    for key in (b"player", b"target", b"focus", b"boss1", b"boss2", b"boss3", b"boss4", b"boss5"):
        lane = db[b"auras3"][b"perUnit"][key]
        row = db[b"boss" if key.startswith(b"boss") else key]
        size = (row[b"width"] - 20) // 8
        offset = -row[b"height"] - (20 if key.startswith(b"boss") else 4)
        put(lane[b"layout"], buffGroupIconSize=size, debuffGroupIconSize=size, buffSpacing=3, debuffSpacing=3,
            buffCooldownTextSize=9, debuffCooldownTextSize=9, buffStackTextSize=9, debuffStackTextSize=9,
            buffAnchor="TOPRIGHT", buffGroupOffsetX=0, buffGroupOffsetY=offset,
            debuffAnchor="TOPLEFT", debuffGroupOffsetX=0, debuffGroupOffsetY=offset)
        put(lane[b"layoutShared"], buffGrowthX="LEFT", debuffGrowthX="RIGHT", maxBuffs=4, maxDebuffs=4)
    groups(db)
    return encode(inherit_frame_fonts(envelope), "MSUF3:")


def bars(config):
    put(config, enabled=True, look=4, buttonShape=3, borderArt=1, iconSkin="CUSTOM",
        borderSize=1, borderColor="272729", borderClassColor=False, mediaBorder="",
        slotColor="121214", slotAlpha=86, iconZoom=7, masque=False,
        keybindColor="ffffff", macroColor="dedede", countColor="ffffff", cooldownColor="ffffff")
    # Two permanent rows plus the optional side bars, stance and pet controls.
    for index in range(1, 13):
        put(config, **{f"bar{index}Visibility": 6})
    for index, visibility, x, y, size, count in (
            (1, 1, 0, 5, 40, 12), (2, 1, 0, 51, 40, 12),
            (4, 4, 414, 5, 40, 12), (5, 4, -414, 5, 40, 12),
            (11, 1, -131, 97, 24, 10), (12, 1, 131, 97, 24, 10)):
        side = index in (4, 5)
        values = dict(Visibility=visibility, Point=8, X=x, Y=y, Size=size, Spacing=2 if index >= 11 else 6,
                      Rows=2 if side else 1,
                      Buttons=count, Vertical=False, HeightPercent=100, Alpha=100, Keybind=index != 11,
                      KeybindSize=12, Macro=False, MacroSize=10, CountSize=12, CooldownSize=18,
                      ShowEmpty=index in (1, 2), Background=False, LeftEndcap=1, RightEndcap=1)
        put(config, **{f"bar{index}{k}": v for k, v in values.items()})


def cooldowns(config):
    # The free Essential anchor is the upper edge. Keep it independent of the number of learned spells.
    put(config, enabled=True, captured=True, defaultsVersion=3, essOnViewer=False, raidEssentials=True,
        listsData="", spellsData="", positionsData="", specPositions=False,
        ess_on=True, ess_x=0, ess_y=-308, ess_anchor=1, ess_grow=1, ess_size=45, ess_perRow=6,
        ess_maxIcons=6, ess_spacing=6, ess_align=1, ess_height=100, ess_cdSize=18, ess_stackSize=18,
        uti_on=True, uti_anchor=2, uti_side=1, uti_align=1, uti_x=0, uti_y=0, uti_gap=6,
        uti_size=36, uti_height=100, uti_spacing=6, uti_perRow=7, uti_maxIcons=14,
        uti_laterSize=0, uti_laterPerRow=0, uti_cdSize=14, uti_stackSize=14,
        buf_on=True, buf_anchor=2, buf_side=2, buf_align=1, buf_gap=48, buf_x=0, buf_y=0,
        buf_size=32, buf_height=100, buf_perRow=8, buf_maxIcons=8, buf_spacing=6,
        ext_on=False, def_on=False, bar_on=False)


def modules():
    envelope = source("Blizzard", "Module", "MSUFM1:MSUF3:")
    m = envelope[b"profile"][b"suite"][b"modules"]
    bars(m[b"actionbars"])
    cooldowns(m[b"cooldownManager"])
    # Match the aura tiles. Reserve the full twelve-entry row even on a raid pull.
    put(m[b"buffReminders"], enabled=True, classBuff=True, classReminders=True, groupBuff=True,
        onlyInRange=True, personalBuffWarningSeconds=30, remindBeforeMinutes=3, consumable_showWorld=False,
        foreverWellFed=True, foreverWeaponImbues=True, healthstoneFromWarlock=False, readyCheckMana=False,
        point=3, x=12, y=-36, size=32, spacing=6, columns=12, countSize=12,
        iconSkin="CUSTOM", iconShape=1, borderColor="272729", class_glow=3, class_glowColor="8bb8df",
        consumable_glow=3, consumable_glowColor="f6d66b")
    put(m[b"minimap"], enabled=True, shape=1, point=3, x=-10, y=-10, size=200,
        styleTexture=1, styleGlow=False, styleBackdrop=False, borderSize=1, borderColor="202024",
        borderClassColor=False, outerBorderSize=0, shadowSize=0, infoCoordinates=True,
        infoCoordinatesMode=1, infoCoordinatesAnchor=2, infoCoordinatesX=0, infoCoordinatesY=-25,
        infoLocation=True, infoLocationAnchor=2, infoLocationY=-1, infoLocationSize=12,
        infoLocationWidth=186, infoLocationColor="f4d45a", infoLocationZoneColor=False,
        infoClock=True, infoClockAnchor=8, infoClockY=1, infoClockSize=13, infoClockWidth=90, infoClock24Hour=False,
        infoFPS=True, infoFPSAnchor=11, infoFPSWidth=56, infoFPSX=-30, infoFPSY=0, infoFPSSize=10,
        infoLatency=True, infoLatencyAnchor=11, infoLatencyWidth=56, infoLatencyX=30, infoLatencyY=0, infoLatencySize=10,
        infoWeather=False, infoStatusColors=False, drawerMouseover=True, elementSize=16, elementSpacing=2,
        elementDistance=4, queueStatusX=-6, queueStatusY=-22)
    m[b"objectives"].pop(b"nativeOutsideRaids", None)
    put(m[b"objectives"], enabled=True, dockBelowMinimap=False, width=300, height=600,
        x=-10, y=-273, scale=100, showHeader=False, quickViews=False, showQuestLevel=True,
        compactQuestRows=True, backgroundOpacity=0,
        groupUnderlines=False, titleSize=16, sectionSize=16, entrySize=13, objectiveSize=12,
        titleColor="f6d66b", questsColor="f6d66b", textColor="ffffff", showQuestItems=True)
    put(m[b"chat"], enabled=True, lockWindowPosition=True, lockWindowSize=True,
        windowX=16, windowY=11, windowWidth=479, windowHeight=193, padding=4, fontSize=12,
        panelColor="121215", panelAlpha=65, borderColor="29292c", headerToolbar=False,
        headerClock=False, tabActiveColor="c4daf4", tabInactiveColor="a2a3a9", accentColor="8bb8df")
    put(m[b"damageMeter"], enabled=True, windowCount=1, w1X=-5, w1Y=5, w1Width=375, w1Height=150,
        bgColor="111114", bgAlpha=75, headerColor="18181a", headerAlpha=95, borderColor="212123",
        titleColor="efefef", barHeight=19, headerHeight=20, barSpacing=1, barTexture="Solid",
        leftSize=11, rightSize=11, titleSize=11, classColors=True)
    put(m[b"dataTexts"], enabled=True, bar1Visibility=4, bar1Point=9, bar1X=-5, bar1Y=152,
        bar1Width=379, bar1Height=30, bar1Slot1=2, bar1Slot2=4, bar1Slot3=3, bar1Slot4=1,
        bar1Slot5=1, bar1Slot6=1, bar1MinimapDock=False, bar1BackgroundColor="111114",
        bar1BackgroundOpacity=80, bar1AccentColor="87b5dc", bar1ValueColor="ffffff")
    put(m[b"xpBar"], enabled=True, point=2, width=500, height=20, x=0, y=-9, scale=100,
        look=4, displayStyle=4, track=1, borderSize=2, customFill="0769bc", customRested="398d15",
        customBorder="121117", customPanel="17131e", separateTextColor=True, customText="ffffff",
        hideBlizzard=True, hideBlizzardTracking=False, showSegments=False, showRested=True, showSession=False,
        showRate=False, showETA=False, showLevelTime=False, levelTextSize=11, xpTextSize=11, percentTextSize=11,
        xpTextNumbers=3, barTexture="Solid", backgroundTexture="Solid")
    put(m[b"playerAuras"], enabled=True, x=-38, y=0, iconWidth=32, iconHeight=32, spacing=6,
        debuffIconWidth=32, debuffIconHeight=32,
        perRow=10, rowSpacing=6, buffSkin="CUSTOM", debuffSkin="CUSTOM", fontSize=11, borderColor="19191a")
    put(m.setdefault(b"questProgress", {}), enabled=True)
    put(m[b"battleRes"], enabled=False)
    return encode(inherit_module_fonts(envelope), "MSUFM1:MSUF3:")


def skin():
    envelope = source("ModernDark", "Skin", "MSKIN1:")
    put(envelope, name="Nexus")
    db = envelope[b"payload"]
    put(db, enabled=True)
    put(db[b"geometry"], family="continuous", radius=4, border=1, controlShape="continuous")
    put(db[b"theme"], preset="midnightDark", look="custom", gradient=False, materialDepth=0)
    for key in (b"accent", b"accentAlt", b"checkmark", b"microIconPressed"):
        db[b"theme"][b"colors"][key] = [.44, .68, .90, 1]
    put(db[b"icons"][b"microMenu"], visibility="mouseover", layoutPoint="TOPRIGHT",
        layoutRelativePoint="TOPRIGHT", layoutX=-10, layoutY=-230, buttonSize=21, iconSize=19, spacing=0)
    put(db[b"skins"], objectiveTracker=False, objectiveTrackerAccents=False, chatFrames=False)
    return encode(inherit_skin_fonts(envelope), "MSKIN1:")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    text = "local _, Suite = ...\n-- Nexus. Generated by tools/build_nexus_factory.py.\n"
    for part, build in (("Frames", frames), ("Module", modules), ("Skin", skin)):
        text += assignment("Suite.Nexus" + part + "Compact", build())
    write(PRESETS / "NexusFactory.lua", text, args.check)


if __name__ == "__main__":
    main()
