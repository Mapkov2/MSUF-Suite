"""Cinematic, an adaptive MSUF layout inspired by SPARQ's Daylight composition."""
import argparse

from build_forever_factory_preview import decode, encode
from build_glow_factory import base_frames, base_modules
from build_modern_dark_factory import PRESETS, assignment, put, write
from build_nexus_factory import source

NAME = "Cinematic"


def frames():
    data = decode(base_frames(), "MSUF3:")
    put(data, profile=NAME)
    f = data[b"payload"]
    put(f[b"general"], castbarPlayerBarWidth=164, castbarPlayerBarHeight=14,
        castbarPlayerOffsetY=-345, castbarPlayerSpellNameFontSize=11,
        castbarTargetBarWidth=172, castbarTargetBarHeight=13, castbarTargetOffsetY=-35,
        showRestingIndicator=False, showCombatStateIndicator=False)
    for key in (b"player", b"pet"):
        # The injured-only condition suppresses the combat/target driver in Core.
        put(f[key], loadCondHideOutOfCombatNoTarget=True, loadCondShowWhenInjured=False,
            oocFadeEnabled=False, fadeInOnShow=True)
    for key, x in ((b"player", -196), (b"target", 196)):
        target = x > 0
        side = "RIGHT" if target else "LEFT"
        put(f[key], offsetX=x, offsetY=-345, width=172, height=18, fadeInOnShow=True,
            frameBarShape="SQUARE", portraitMode="OFF", texLayerEnabled=False,
            showRestingIndicator=False, showCombatStateIndicator=False,
            powerBarDetached=False, showPowerBar=True, powerBarHeight=3,
            showPowerText=False, powerTextCenter="NONE", showName=True, directNameWidth=108,
            nameTextAnchor=side, directNamePoint=side, directNameRelativePoint=side,
            directNameOffsetX=-6 if target else 6, directNameOffsetY=2,
            nameFontSize=11, showLevelIndicator=False, textCenter="NONE",
            textLeft="PERCENT" if target else "NONE", textRight="NONE" if target else "PERCENT",
            directHealthRightPoint="RIGHT", directHealthRightRelativePoint="RIGHT",
            directHealthLeftPoint="LEFT", directHealthLeftRelativePoint="LEFT",
            directHealthLeftOffsetX=6, directHealthLeftOffsetY=2,
            directHealthRightOffsetX=-6, directHealthRightOffsetY=2,
            hpTextRightFontSize=11, hpTextLeftFontSize=11)
        put(f[b"auras3"][b"perUnit"][key][b"layout"], buffIconHeightPercent=100, debuffIconHeightPercent=100,
            buffGroupIconSize=16, debuffGroupIconSize=16, buffGroupOffsetY=20, debuffGroupOffsetY=20)
    put(f[b"bars"], slantedBarsEnabled=False, slantedUnitFrames=False, slantedGroupFrames=False,
        slantedCastbars=False, slantedPowerBars=False, slantedMouseover=False,
        roundedFramesEnabled=False, roundedUnitFrames=False, roundedGroupFrames=False,
        roundedCastbars=False, roundedPowerBars=False, classPowerWidth=148,
        classPowerHeight=4, classPowerOffsetX=10, classPowerOffsetY=-20, classPowerHideOOC=True)
    put(f[b"pet"], offsetX=-196, offsetY=-375, width=96, height=14, directNameWidth=90)
    put(f[b"targettarget"], offsetX=0, offsetY=-22, width=112, height=14, directNameWidth=106)
    for key in (b"pet", b"targettarget", b"focus", b"boss"):
        put(f[key], frameBarShape="SQUARE", powerBarHeight=2, nameFontSize=10, hpTextCenterFontSize=10)
    for unit in (b"focus", b"boss1", b"boss2", b"boss3", b"boss4", b"boss5"):
        put(f[b"auras3"][b"perUnit"][unit][b"layout"], buffIconHeightPercent=100, debuffIconHeightPercent=100)
    put(f[b"gf_party"], frameBarShape="SQUARE", portraitMode="OFF", width=98,
        height=22, spacing=6, offsetX=12, powerHeight=2, nameFontSize=10, roleIcon=True)
    return encode(data, "MSUF3:")


def modules():
    data = decode(base_modules(), "MSUFM1:MSUF3:")
    m = data[b"profile"][b"suite"][b"modules"]
    # Each owner handles its own fades. Keep secure buttons hoverable and
    # never multiply an active combat bar by a second, delayed HUD fade.
    a = m[b"actionbars"]
    put(a, mouseoverShowAll=True, borderColor="100f13", slotColor="17141c")
    for i in (1, 2, 3, 11, 12):
        settings = dict(Visibility=7, UseGlobalVisibility=False, CondCombine=1, CondCombat=2,
                        CondTarget=2, CondMouseover=True, FadeAlpha=0, FadeDuration=.35,
                        Point=8, ShowEmpty=False, Rows=1, Spacing=2, Vertical=False)
        if i <= 3:
            settings.update(Buttons=12, X=0, Y=18+(i-1)*28, Size=26, KeybindSize=10)
        if i in (2, 3):
            settings.update(Visibility=4, ResumeVisibility=4)
        put(a, **{f"bar{i}{k}": v for k, v in settings.items()})
    put(a, bar4Visibility=4, bar4FadeDuration=.4, bar4FadeAlpha=0)
    cd = m[b"cooldownManager"]
    for row in ("ess", "uti"):
        for suffix, value in dict(vis=3, fadeTime=.3, hoverShow=True, hiddenAlpha=0,
                                  oocAlpha=100, size=24, spacing=2).items():
            put(cd, **{row+"_"+suffix: value})
    put(cd, ess_y=-252, uti_gap=3)
    put(m.setdefault(b"hudVisibility", {}), enabled=True, mode=3, worldOnly=True,
        hover=True, onTaxi=False, delay=2, dimMounted=True, mountedOpacity=5,
        idleMotion=10, opacity=5, actionBars=False, cooldownManager=False, damageMeter=False,
        procAlerts=True, dataTexts=True, healthAlert=True, healthThreshold=35, priorityDebuffs=True,
        compactRaid=True, alertSize=24, alertX=0, alertY=-96)
    # Warm charcoal surfaces, brass trim and ivory labels. Preserve gameplay colors.
    put(a, slotColor="211c18", borderColor="100e0c", interactionColor="f5dfb7",
        keybindColor="f5ead6", macroColor="dfd3bf", assistColor="e3ba73")
    put(m[b"damageMeter"], visibility=2, w1LoadVisibility=3, timerKeep=False, windowEntrance=3,
        bgAlpha=68, bgColor="14110f", borderColor="59472f", headerColor="211c18",
        titleColor="f5dfb7", leftColor="f5ead6", rightColor="f5ead6", trackColor="100e0c",
        timerBackground="14110f", timerBorderColor="59472f", rowBorderColor="34291e")
    # Reserve 32px for the editor, 4px panel padding, a 2px gap and 8px bottom margin.
    # Otherwise Blizzard clamps the input up over the last two lines of chat.
    put(m[b"chat"], windowY=46, padding=4, inputHeight=32, inputY=0, inputTop=False,
        inputPushMessages=False, idleSeconds=8, idleAlpha=0, idleFadeDuration=.65, idleFadeIn=.3, idleIgnoreProgress=True,
        messageFading=False, messageTimeVisible=12, messageFadeDuration=2,
        toolbarHoverOnly=True, panelGradient=True, panelAlpha=18,
        accentColor="e3ba73", tabActiveColor="f5dfb7", tabInactiveColor="c1b6a4",
        panelColor="14110f", sidebarColor="14110f", borderColor="34291e", inputColor="14110f",
        tabActiveBorder="705838", tabInactiveBorder="34291e", tabActiveBackground="211c18",
        tabInactiveBackground="14110f")
    put(m[b"minimap"], styleGlow=False, infoFPS=False, infoLatency=False,
        infoWeather=False, infoLocationColor="f5dfb7", drawerMouseover=True)
    put(m[b"bags"], bagBarVisibility=4)
    put(m[b"nameplates"], nativeSize=2, friendlyNPCs=5, enemyHealthTextOffsetY=0, enemyHealthTextSize=10)
    put(m[b"minimap"], trackingIcon=3, calendarIcon=4, size=196, x=-22, infoLocationSize=11, infoClockSize=10, infoClockY=5,
        infoLocationWidth=180, infoLocationY=-4, styleBackdrop=False, shadowSize=2,
        borderColor="705838", infoClockColor="f5ead6", styleGlowColor="e3ba73")
    put(m[b"xpBar"], width=220, height=10, y=-218, displayStyle=2, levelTextVisibility=3,
        xpTextVisibility=3, percentTextVisibility=2, percentTextFormat=2, percentTextSize=9,
        customFill="c9a466", customRested="77603f", customPanel="211c18", customBorder="100e0c",
        customText="f5ead6")
    put(m[b"objectives"], width=220, height=300, y=-310, titleSize=12, sectionSize=12,
        entrySize=12, objectiveSize=11, compactQuestRows=True,
        backgroundOpacity=12, backgroundColor="14110f", titleColor="f5dfb7", textColor="f5ead6",
        mutedColor="c1b6a4", focusedColor="ffda87", dividerColor="705838", questsColor="e3ba73",
        campaignColor="f5dfb7")
    put(m[b"announcements"], animateBanner=True, backgroundOpacity=25, duration=3, backgroundColor="14110f",
        zoneColor="f5dfb7", subtitleColor="f5ead6", questColor="e3ba73")
    put(m[b"questProgress"], animate=True, maxNotices=1, duration=3)
    return encode(data, "MSUFM1:MSUF3:")


def skin():
    data = source("Glow", "Skin", "MSKIN1:")
    put(data, name=NAME)
    theme = data[b"payload"][b"theme"]
    put(theme, look="custom")
    palette = {
        "100e0c": "background ink microBarFill",
        "14110f": "input popup microBarFillAlt",
        "211c18": "surface buttonFillAlt microButtonFillAlt",
        "2c241d": "raised card buttonFill microButtonFill",
        "34291e": "borderSoft pressed blue",
        "493822": "active",
        "59472f": "border rim buttonBorder microButtonBorder",
        "705838": "microBarBorder iconBorder",
        "c1b6a4": "muted dim blizzardArrow blizzardExpand",
        "e3ba73": "accent accentAlt checkmark microIconPressed blizzardExpandPressed blizzardClosePressed",
        "f5dfb7": "accentBright title microIconHover blizzardCloseHover blizzardExpandHover",
        "f5ead6": "text microIcon blizzardClose blizzardYellow",
    }
    for value, keys in palette.items():
        for key in keys.split():
            theme[b"colors"][key.encode()] = [channel / 255 for channel in bytes.fromhex(value)] + [1]
    put(data[b"payload"][b"icons"][b"microMenu"], preset="custom", layoutMode="owned",
        layoutPoint="TOPRIGHT", layoutRelativePoint="TOPRIGHT", layoutX=-10, layoutY=-236,
        layoutWidth=220, buttonsPerLine=7, orientation="horizontal", growth="LEFT_UP",
        visibility="mouseover", shape="continuous", padding=4, radius=6, scale=.75, spacing=0,
        barBackground=True, barBorder=1, barMaterial="theme", buttonSize=30, iconSize=22,
        iconStyle="blizzardIcons", hoverStyle="softFill", tint="native", normalOpacity=1, hoverOpacity=1)
    return encode(data, "MSKIN1:")


def build():
    text = "local _, Suite = ...\n-- Generated by tools/build_cinematic_factory.py.\n"
    for part, fn in (("Frames", frames), ("Module", modules), ("Skin", skin)):
        text += assignment("Suite.Cinematic" + part + "Compact", fn())
    return text


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    write(PRESETS / "CinematicFactory.lua", build(), parser.parse_args().check)
