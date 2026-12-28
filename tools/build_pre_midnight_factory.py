"""Build Pre-Midnight and optionally update the shared factory Nameplates setup."""

import argparse
from copy import deepcopy
from pathlib import Path

from build_forever_factory_preview import decode, encode
from preset_fonts import inherit_frame_fonts, inherit_module_fonts, inherit_skin_fonts
from build_modern_dark_factory import CORE, PRESETS, assignment, literal, put, read_host_defaults, write
from build_wayfarer_factory import clear_ui_scale


NAME = "Pre-Midnight"
FRAME_PREFIX = "MSUF3:"
SUITE_PREFIX = "MSUFM1:MSUF3:"
MODULE_PREFIX = "MSUFM2:MSUF3:"
SKIN_PREFIX = "MSKIN1:"
DARK_RAID = PRESETS / "DarkRaidFactory.lua"
STANDARD_FACTORIES = ("RetailFactory", "ForeverFactory")
HOST = CORE.parents[2] / "MidnightSimpleUnitFrames-7.0"
GROUP_SCOPES = (b"gf_party", b"gf_raid", b"gf_mythicraid")
AURA_PRODUCTS = (b"buff", b"debuff", b"playerDefensives", b"targetDots", b"externals")
INDICATOR_DATA = """(function()
    local indicators = world.core.GF.SpellIndicators
    local result = {}
    for key, defaults in pairs(indicators.SpecDefaults) do
        local ordered = {}
        for _, aura in ipairs(indicators.TrackableAuras[key]) do
            local entry = defaults[aura.name]
            if entry then ordered[#ordered + 1] = { name = aura.name, entry = entry } end
        end
        result[key] = ordered
    end
    return result
end)()"""
# Claim the same viewer keys as GuideProfiles so a DoT has only one icon.
# A learned cast gates each Retail reminder. Forever shares a spellbook across
# builds, so class DoTs appear only while active (no off-role reminders).
TARGET_DOTS = {
    103: ((91905, 1822), (91924, 1079)),    # Rake, Rip
    258: ((108367, 589), (108366, 34914)),  # Shadow Word: Pain, Vampiric Touch
    259: ((91850, 703), (105314, 1943)),    # Garrote, Rupture
    262: ((142075, 470411),),               # Elemental Flame Shock
    263: ((113506, 470411),),               # Enhancement Flame Shock
    265: ((125986, 980),),                  # Agony
}
FOREVER_DOTS = {
    1484: (199455, 199450, 199495, 199499),  # Moonfire, Insect Swarm, Rake, Rip
    1485: (200418,),                         # Serpent Sting
    1487: (199988, 199936),                  # Shadow Word: Pain, Devouring Plague
    1488: (200242, 200247, 200554),          # Garrote, Rupture, Death Mark
    1489: (200329,),                         # Flame Shock
    1490: (199762, 199777, 199832, 199805, 200429),  # Corruption, Agony, Siphon Life, Immolate, Doom
    1491: (199656,),                         # Rend
}


def update_settings(parent, key, values):
    current = parent.get(key)
    if not isinstance(current, dict):
        current = {}
        parent[key] = current
    current.update(values)


def read_nameplates(source):
    setup = decode(source.read_text(encoding="utf-8-sig").strip(), MODULE_PREFIX)
    if (setup.get(b"addon"), setup.get(b"format"), setup.get(b"module")) != (b"MSUF_Suite", 2, b"nameplates"):
        raise ValueError("Expected a Suite Nameplates module export")
    settings = setup[b"settings"]
    for key in (b"protectImport", b"nativeProfileMode"):
        settings.pop(key, None)
    put(settings, enemyNameColorEnabled=True, enemyNameColor="ffffff",
        neutralNameColorEnabled=False, friendlyNameColorEnabled=False,
        friendlyNameClassColor=2, enemyPlateNameClassColor=False,
        enemyPlateNameTypeColor=False, neutralPlateNameTypeColor=False, friendlyNpcPlateNameTypeColor=False,
        threatNameColor=False)
    put(setup[b"nameplateCVars"], nameplateUseClassColorForFriendlyPlayerUnitNames="1")
    put(setup[b"nameplateShared"][b"nameplates"], nameColorMode="CLASS", nameClassColor=True,
        nameNpcClassColor=False, npcNameRed=True)
    return setup


def apply_nameplates(profile, setup):
    profile[b"suite"][b"modules"][b"nameplates"] = deepcopy(setup[b"settings"])
    for key in (b"nameplateCVars", b"nameplateShared"):
        profile[key] = deepcopy(setup[key])


def factory_nameplates(factory, update=None, check=False):
    file = CORE / (factory + ".lua")
    original = literal(file, "Suite." + factory + "ModuleCompact")
    envelope = decode(original, SUITE_PREFIX)
    profile = envelope[b"profile"]
    if update is not None:
        apply_nameplates(profile, update)
        compact = encode(inherit_module_fonts(envelope), SUITE_PREFIX)
        if compact != original:
            if check:
                raise SystemExit("Factory Nameplates differ: " + str(file))
            file.write_bytes(file.read_bytes().replace(original.encode(), compact.encode(), 1))
    return {b"settings": profile[b"suite"][b"modules"][b"nameplates"],
            b"nameplateCVars": profile[b"nameplateCVars"], b"nameplateShared": profile[b"nameplateShared"]}


def aura_borders(auras):
    styles = auras[b"shared"].setdefault(b"appearanceIconStyles", {})
    for product in AURA_PRODUCTS:
        put(styles.setdefault(product, {}), styleSkin="CUSTOM", styleBorderEnabled=True,
            styleBorderStyle="SOLID", styleBorderThickness=1, styleBorderColor=[0, 0, 0, 1])


def target_power_and_threat(target, forever=False):
    put(target, showPowerBar=True, embedPowerBarIntoHealth=True, powerBarDetached=False, powerBarHeight=4,
        showPowerText=True, powerTextRight="PERCENT", powerTextRightFontSize=10, powerTextMouseover=False,
        directPowerRightPoint="BOTTOMRIGHT", directPowerRightRelativePoint="BOTTOMRIGHT",
        directPowerRightOffsetX=-4, directPowerRightOffsetY=6, directHealthRightOffsetY=6)
    if forever:
        # Reserve the right side of the title row for the threat percentage.
        put(target, showThreatIndicator=True, threatIndicatorAnchor="TOPRIGHT", threatIndicatorSize=10,
            threatIndicatorOffsetX=-4, threatIndicatorOffsetY=-3, directNameWidth=target[b"width"] - 55)


def boss_placement(config):
    # Reserve 262 units for the quest tracker and 139 for the four boss buffs.
    # Keep a gap below the player debuff row and beside the tracker.
    put(config, anchorFrameName="UIParent", anchorToUnitframe="FREE",
        point="TOPRIGHT", relativePoint="TOPRIGHT", offsetX=-411, offsetY=-174)
    config.pop(b"screenPositionMode", None)
    config.pop(b"screenPositionHeight", None)


def frames(nameplates):
    envelope = decode(literal(DARK_RAID, "Suite.DarkRaidFramesCompact"), FRAME_PREFIX)
    put(envelope, profile=NAME)
    db = envelope[b"payload"]
    # Measured in UI units at 1920 x 1080 and the pixel-perfect scale.
    # The main HUD is centered. The compact party column has a left anchor.
    db.pop(b"profileVariants", None)
    put(db[b"general"], menuFontKey="GLOBAL", barTexture="Solid", castbarTargetBarWidth=209,
        castbarTargetBarHeight=17, castbarTargetOffsetY=-52, castbarTargetIconSize=17,
        castbarPlayerMatchWidth="utility", castbarPlayerAnchorToUtility=True, castbarPlayerBarWidth=144,
        castbarPlayerBarHeight=18, castbarPlayerIconSize=18, castbarPlayerOffsetX=0, castbarPlayerOffsetY=0,
        castbarInterruptibleR=.65, castbarInterruptibleG=.18, castbarInterruptibleB=.20,
        nameColorMode="CLASS", nameClassColor=True, npcNameRed=True,
        barOutlineColorR=0, barOutlineColorG=0, barOutlineColorB=0, barOutlineColorA=1,
        anchorToCooldown=True, anchorName="EssentialCooldownViewer",
        cooldownAnchorPosition="CENTER", cooldownAnchorLayoutY=-167.5)
    put(db[b"bars"], classPowerWidthMode="cooldown", classPowerWidth=290,
        classPowerShape="BAR", classPowerHeight=7, classPowerGap=0, classPowerTickWidth=1,
        classPowerOffsetY=-7, classPowerBgAlpha=1, classPowerFilledAlpha=1, classPowerEmptyAlpha=1,
        classPowerTexture="Solid", classPowerBgTexture="Solid", classPowerShowText=False,
        showChargedComboPoints=True,
        showBarBorder=True, barOutlineThickness=1, barOutlineTexture="", barOutlineClassColor=False,
        detachedPowerBarWidthMode="cooldown", powerBarTexture="Solid", powerBarBgTexture="Solid")
    general = db[b"general"]
    update_settings(general, b"classPowerColorOverrides", {
        b"COMBO_POINTS": [0.76, 0.72, 0.31], b"CHARGED": [0.46, 0.73, 0.45],
    })
    update_settings(general, b"classPowerBgColorOverrides", {b"COMBO_POINTS": [0.12, 0.12, 0.12]})
    update_settings(general, b"powerColorOverrides", {b"ENERGY": [0.76, 0.72, 0.31]})
    update_settings(db, b"nameplates", nameplates[b"nameplateShared"][b"nameplates"])
    db[b"gf_priority"].pop(b"fontKey", None)
    for unit, x in ((b"player", 0), (b"target", -1)):
        put(db[unit], width=209, height=33, offsetX=x, offsetY=-.5,
            anchorFrameName="EssentialCooldownViewer", anchorToUnitframe="GLOBAL", cooldownAnchorFrameTop=True,
            hpTextSeparator=" | ", nameFontSize=11, hpFontSize=11, hpTextRightFontSize=11,
            showLevelIndicator=False)
    put(db[b"player"], detachedPowerBarWidth=290, detachedPowerBarHeight=13,
        detachedPowerBarSyncClassPower=False, detachedPowerBarAnchorToClassPower=True,
        detachedPowerBarOffsetY=-1, powerFontSize=12, powerTextCenterFontSize=15, powerOffsetX=0, powerOffsetY=0,
        powerTextCenterOffsetX=0, powerTextCenterOffsetY=0,
        directPowerCenterPoint="CENTER", directPowerCenterRelativePoint="CENTER",
        directPowerCenterOffsetX=0, directPowerCenterOffsetY=0, hpBgAlpha=.83)
    player_status_icons(db[b"player"])
    put(db[b"target"], directNamePoint="TOPLEFT", directNameRelativePoint="TOPLEFT",
        nameTextAnchor="TOPLEFT", nameOffsetX=4,
        directNameOffsetX=4, directNameOffsetY=-2, directNameWidth=200, directHealthRightPoint="BOTTOMLEFT",
        directHealthRightRelativePoint="BOTTOMLEFT", directHealthRightOffsetX=4,
        nameColorMode="CLASS", nameClassColor=True, npcNameRed=True)
    target_power_and_threat(db[b"target"])
    for unit in (b"target", b"focus", b"boss"):
        db[unit].pop(b"threatIndicatorSize", None)
    put(db[b"focus"], width=156, height=28, anchorFrameName="", anchorToUnitframe="player",
        point="TOPLEFT", relativePoint="TOPLEFT", offsetX=-193.5, offsetY=241.5,
        directNameWidth=146, nameFontSize=12, directNameOffsetY=0,
        showHP=True, textRight="PERCENT", nameColorMode="CLASS", nameClassColor=True, npcNameRed=True)
    boss_placement(db[b"boss"])
    put(db[b"arena"], anchorFrameName="", anchorToUnitframe="target", offsetX=343, offsetY=-75)
    put(db[b"targettarget"], enabled=False, showToTInTargetName=True, totInlineColorMode="TOT_NAME",
        totInlineSeparator="__CUSTOM__", totInlineCustomSeparator="»",
        nameColorMode="CLASS", nameClassColor=True, npcNameRed=True)
    put(db[b"gameplay"], combatTimerAnchor="chat", combatOffsetX=3,
        combatOffsetY=24, combatFontSize=11, combatTimerBrackets=True)
    group_frames(db)
    put(db[b"gf_party"][b"auras"][b"buff"], anchor="TOPLEFT", x=-58, y=0,
        size=18, max=3, perRow=3)
    put(db[b"gf_party"][b"auras"][b"debuff"], anchor="BOTTOMLEFT", x=-39, y=0,
        size=18, max=2, perRow=2)
    defense = db[b"auras3"][b"customContainers"][b"perUnit"][b"player"][b"items"][4]
    put(db[b"auras3"][b"shared"], animateNewIcons=True)
    aura_borders(db[b"auras3"])
    put(defense, enabled=True, playerDefensives=True, sourceUnit="player", portraitIcon=False,
        autoBlacklistPlayerBuffs=True)
    # The first icon touches the Player Frame; active icons fill to its left.
    defensive_size, defensive_count, defensive_spacing = 31, 5, 1
    defensive_width = defensive_count * defensive_size + (defensive_count - 1) * defensive_spacing
    # Keep the icons flush with the 33-unit Player Frame as their width changes.
    put(defense[b"placed"], anchor="LEFT", x=-defensive_width, y=0, size=defensive_size, iconHeightPercent=106,
        spacing=defensive_spacing, max=defensive_count, perRow=defensive_count, growth="LEFTDOWN",
        animateAppearance=True, showCooldown=True, showStacks=True)
    for unit in (b"player", b"target"):
        fields = db[b"auras3"][b"perUnit"][unit]
        layout, flow = fields[b"layout"], fields[b"layoutShared"]
        buff_count, buff_size, buff_y = 4, 25, -34
        if unit == b"target":
            buff_count, buff_y, buff_spacing = 8, 26, 1
            # Fit the full row between both frame edges at the existing gap.
            buff_size = (db[unit][b"width"] - (buff_count - 1) * buff_spacing) / buff_count
            put(layout, buffAnchor="TOPLEFT", buffGroupOffsetX=0, buffSpacing=buff_spacing, buffStylePadding=0)
            put(flow, buffGrowthX="RIGHT")
        put(layout, buffGroupIconSize=buff_size, debuffGroupIconSize=24,
            buffGroupOffsetY=buff_y, debuffGroupOffsetY=26)
        put(flow, buffPerRow=buff_count, maxBuffs=buff_count)
    return encode(inherit_frame_fonts(envelope), FRAME_PREFIX)


def player_status_icons(player):
    put(player, showCombatStateIndicator=True, combatStateIndicatorSize=14,
        combatStateIndicatorAnchor="CENTER", combatStateIndicatorOffsetX=-13, combatStateIndicatorOffsetY=0,
        showRestingIndicator=True, restedStateIndicatorSize=14, restedStateIndicatorAnchor="CENTER",
        restedStateIndicatorOffsetX=10, restedStateIndicatorOffsetY=0,
        showIncomingResIndicator=True, incomingResIndicatorSize=14, incomingResIndicatorAnchor="CENTER",
        incomingResIndicatorOffsetX=32, incomingResIndicatorOffsetY=0,
        showLeaderIcon=True, leaderIconSize=11, leaderIconAnchor="TOPLEFT", leaderIconOffsetX=4, leaderIconOffsetY=-3,
        showRaidMarker=True, raidMarkerSize=14, raidMarkerAnchor="LEFT", raidMarkerOffsetX=18, raidMarkerOffsetY=0,
        showPvpIndicator=True, pvpIndicatorSize=12, pvpIndicatorAnchor="BOTTOMLEFT",
        pvpIndicatorOffsetX=4, pvpIndicatorOffsetY=3)


def group_frames(db):
    for key in (b"gf_party", b"gf_raid", b"gf_mythicraid"):
        group = db[key]
        group.pop(b"relativePoint", None)
        put(group, anchorToFrame="MSUF_player", anchorPoint="TOPLEFT", point="TOPLEFT",
            powerBarEnabled=False, nameFontSize=11, hpTextRightFontSize=11,
            hpOffsetX=0, hpOffsetY=0, hpTextRightOffsetX=0,
            fontOverride=True, nameFormat="FULL", nameMaxChars=0, nameClipSide="RIGHT",
            nameNoEllipsis=False, nameShortenEnabled=False, nameColorMode="CLASS",
            nameClassColor=True, nameNpcClassColor=True, npcNameRed=False,
            borderEnabled=True, borderSize=1, borderR=0, borderG=0, borderB=0, borderA=1,
            showHPText=True, textRight="PERCENT", healthTextDecimals=True,
            leaderIcon=True, leaderIconSize=8, leaderIconX=-38, assistIcon=False, roleIcon=False)
    put(db[b"gf_party"], width=156, height=38, spacing=1, offsetX=-193.5, offsetY=205.5,
        nameRightInset=36, hpTextRightOffsetY=11, leaderIconY=-4,
        targetsEnabled=False, petsEnabled=False, healerManaEnabled=False)
    # Put the percent below the name on narrower raid cells.
    for key in (b"gf_raid", b"gf_mythicraid"):
        put(db[key], offsetX=-579.5, offsetY=684.5, hpTextRightOffsetY=12, leaderIconY=-20)
    group_spell_indicators(db)


def group_spell_indicators(db):
    defaults = HOST / "MidnightSimpleUnitFrames/State/Defaults"
    retail = literal(defaults / "MSUF_Defaults_FactoryData.lua", "MSUF.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT")
    forever = literal(defaults / "MSUF_Defaults_ForeverFactory.lua", "MSUF.MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT")
    factory_scopes = [decode(value, FRAME_PREFIX)[b"msuf6"][b"payload"] for value in (retail, forever)]
    spec_sets = [read_host_defaults(HOST, INDICATOR_DATA, flavor) for flavor in ("Mainline", "Forever")]
    for scope in GROUP_SCOPES:
        group = db[scope]
        style = deepcopy(factory_scopes[0][scope][b"spellIndicators"])
        assert style == factory_scopes[1][scope][b"spellIndicators"], scope
        put(style[b"style"], cooldownSize=7, stackSize=7, cooldownDecimalSeconds=0)
        put(style, enabled=True, specs={}, _autoSeededSpecs={})
        cell_size = 13 if scope == b"gf_party" else 14
        max_rows = 1 if scope == b"gf_party" else 2
        for catalog in spec_sets:
            for spec, ordered in catalog.items():
                style[b"specs"][spec] = place_spell_icons(ordered, group[b"width"], cell_size, max_rows)
        group[b"spellIndicators"] = style


def place_spell_icons(ordered, width, cell_size, max_rows):
    inset, gap = 2, 2
    stride = cell_size + gap
    columns = (width - 2 * inset + gap) // stride
    entries = {}
    index = 0
    for record in ordered:
        entry = deepcopy(record[b"entry"])
        placed = entry.get(b"placed")
        if placed and placed.get(b"type") != b"none":
            assert placed[b"type"] in (b"icon", b"square"), placed
            row, col = divmod(index, columns)
            assert row < max_rows, "Spell icons exceed the reserved space above the lower edge"
            size = min(placed[b"size"], cell_size)
            centering = (cell_size - size) // 2
            put(placed, anchor="BOTTOMLEFT", x=inset + col * stride + centering,
                y=inset + row * stride + centering, size=size)
            index += 1
        entries[record[b"name"]] = entry
    return entries


def cooldowns(config):
    # Use MSUF's current learned spell lists for each specialization. Dark
    # Raid's authored Havoc lists and aura sequence do not belong to the Rogue.
    put(config, enabled=True, animateNewIcons=True, raidEssentials=True, potionStockIcon=True,
        listsData="", spellsData="", ess_x=0, ess_y=-152,
        ess_size=31, ess_perRow=9, ess_maxIcons=9,
        thresholdSeconds=5, thresholdColor="ff2222", tenthsSeconds=5,
        urgentSeconds=0, def_on=True, def_anchor=14, def_side=2, def_align=3,
        def_gap=0, def_x=0, def_y=0, def_vertical=False, def_grow=2,
        def_size=24, def_perRow=4, def_cdText=True,
        def_charges=True, def_readyAlpha=100, ext_on=True, ext_anchor=14,
        ext_side=1, ext_align=2, ext_gap=0, ext_size=25, ext_perRow=4,
        buf_on=True, buf_size=24)
    for index in range(1, 7):
        put(config, **{f"c{index}_on": False})


def rotation_rows(config, *, forever):
    # Keep the nine-icon footprint used by the unit frames and resource bars.
    # Utility also accepts excess essentials and trinkets. Twelve 23px icons
    # plus eleven 1px gaps span exactly the same 287px as nine 31px icons.
    put(config, raidEssentials=True, ess_maxIcons=9, ess_overflow=3,
        uti_on=True, uti_size=23, uti_perRow=12, uti_maxIcons=0, uti_overflow=1, uti_gap=4,
        def_maxIcons=0, buf_perRow=11, buf_maxIcons=0)
    rows = ({spec: [(viewer, None) for viewer in ids] for spec, ids in FOREVER_DOTS.items()}
            if forever else TARGET_DOTS)
    specs, dots = {}, {}
    for spec, entries in rows.items():
        keys = []
        for viewer, cast in entries:
            key = f"b{viewer}".encode()
            keys.append(key)
            dots[key] = {b"auraUnit": 3}
            if cast:
                dots[key].update({b"missingGlow": True, b"glowStyle": 4,
                                  b"glowColor": b"d9b454", b"requireSpell1": cast})
        specs[spec] = {b"c3": keys}
    lists = {b"v": 1, b"specs": specs, b"hidden": {}, b"replace": {}, b"shared": {}}
    spells = {b"v": 1, b"e": dots, b"s": {}}
    put(config, listsData=encode(lists, FRAME_PREFIX), spellsData=encode(spells, FRAME_PREFIX),
        c3_on=True, c3_name="Target DoTs", c3_kind=2, c3_shareContents=False,
        c3_anchor=6, c3_side=2, c3_align=1, c3_gap=2, c3_x=0, c3_y=0,
        c3_size=24, c3_perRow=6, c3_maxIcons=6, c3_keepSlots=not forever, c3_showMissing=False)


def steady_cooldown_icons(entries):
    cooldowns = entries[b"cooldownManager"]
    # Keep the spell texture bright when usability or range changes.
    for slot in ("ess", "uti", "def", "ext", "c1", "c2", "c3", "c4", "c5", "c6"):
        put(cooldowns, **{f"{slot}_usable": False, f"{slot}_range": False})


def hud_visibility(entries):
    put(entries.setdefault(b"hudVisibility", {}), cooldownManager=False, dataTexts=False)


def class_bars(config):
    # The menu ends at 75. At 720 UI height the player's cast starts at 130.
    put(config, bar11Visibility=1, bar11Point=8, bar11X=0, bar11Y=103, bar11Size=22, bar11Spacing=1,
        bar12Visibility=1, bar12Point=8, bar12X=0, bar12Y=78, bar12Size=22, bar12Spacing=1)


def action_bars(config):
    class_bars(config)
    put(config, enabled=True, look=4, buttonShape=1, borderArt=1, iconSkin="CUSTOM",
        borderSize=1, borderColor="0b0b0b", borderClassColor=False, mediaBorder="",
        slotColor="090909", slotAlpha=100, iconZoom=8, masque=False, castAnimations=False,
        keybindColor="ffffff", macroColor="dedede", countColor="ffffff", cooldownColor="ffffff")
    for slot, (x, y) in enumerate(((-138, 25), (138, 25), (-138, 2), (138, 2)), 1):
        put(config, **{f"bar{slot}{key}": value for key, value in dict(
            Visibility=1, Point=8, X=x, Y=y, Size=22, Spacing=1, Rows=1,
            Buttons=12, Keybind=True, KeybindSize=9, Macro=True, MacroSize=8,
            CooldownSize=11, CountSize=10, Background=False).items()})


def meters(config):
    # Damage spans the full panel. Healing and deaths share the other column.
    put(config, enabled=True, windowCount=3, w1Width=150, w2Width=150, w3Width=150,
        w1Height=160, w2Height=52, w3Height=107, w1X=-152, w2X=-2, w3X=-2,
        w1Y=2, w2Y=2, w3Y=55, w1Type=1, w2Type=10, w3Type=3,
        w1Session=1, w2Session=1, w3Session=1, w1AnchorWindow=1,
        w2AnchorWindow=2, w2AnchorSide=3, w2AnchorGap=0,
        w3AnchorWindow=3, w3AnchorSide=2, w3AnchorGap=1,
        headerHeight=15, headerOutside=False, headerMouseover=True, headerButtonStyle=2,
        headerSelectors=False, headerTimer=False, headerAlpha=100,
        overallTitlePrefix=False, titleOffsetX=2, barHeight=17, barSpacing=1,
        barTexture="Solid", bgAlpha=78,
        gradientEnabled=False, numberFormat=1, englishNumbers=True)


def meter_appearance(config):
    # Keep the shared font with a light shadow and leave the class colors visible behind it.
    put(config, font="", rendering=1, outline=1, shadowOpacity=50, shadowDistance=1,
        leftSize=12, rightSize=11, titleSize=12, headerFontSize=12, classColors=True, barAlpha=50)


def minimap_info_row(config):
    # Keep the bottom edge free for the existing minimap indicators.
    for field, anchor, x in (("Clock", 7, 6), ("FPS", 8, 0), ("Latency", 9, -6)):
        prefix = f"info{field}"
        put(config, **{prefix + key: value for key, value in
                       dict(Anchor=anchor, X=x, Y=26, Width=48, Size=10).items()})


def tooltip_appearance(entries):
    tooltip = entries.setdefault(b"tooltipAppearance", {})
    put(tooltip, enabled=True, configured=True, itemTooltipStyle="card")
    put(tooltip.setdefault(b"tooltipLayout", {}), preset="custom",
        itemStyle="custom", spellStyle="custom", unitStyle="custom",
        questStyle="custom", lootStyle="custom", lootSurface="match",
        cardSurface="unified", iconSize=24, height=40, x=8, rule=True,
        palette=True, paletteGradient=False,
        fillColor=[0.035, 0.039, 0.039, 0.98], endColor=[0.035, 0.039, 0.039, 0.98],
        titleColor=[0.945, 0.945, 0.929, 1], accentColor=[0.64, 0.65, 0.61, 0.85],
        borderMode="custom", borderWidth=1, borderColor=[0, 0, 0, 1],
        unitHealth="show", unitHealthTexture="Solid", unitHealthBackground="Solid")


def panels(entries):
    put(entries[b"chat"], enabled=True, windowWidth=294, windowHeight=157,
        windowX=5, windowY=5, lockWindowPosition=True, lockWindowSize=True,
        padding=3, panelAlpha=74, fontSize=11, tabFontSize=11,
        borderColor="000000", borderSize=1, borderAlpha=100, borderTexture="",
        tabPanel=True, tabHeight=18, tabPanelGap=0, tabAccent=False, tabClassColor=False,
        headerToolbar=False, tabIndividualPanels=False, hideTabArt=True, panelGradient=False,
        tabActiveColor="f1f1ed", tabInactiveColor="a9aba8",
        inputPushMessages=True, inputAnimationDuration=0.18, inputHeight=32, inputY=38)
    put(entries[b"announcements"], enabled=True, anchor=1, x=0, y=-132,
        scale=75, duration=3, titleSize=22, subtitleSize=14, subtitleOffsetY=32,
        showBoxArt=False, showFrame=False, backgroundOpacity=0, levelClean=False)
    put(entries.setdefault(b"buffReminders", {}), enabled=True, anchorTarget="", point=2, x=0, y=-208)
    put(entries.setdefault(b"bnetToast", {}), enabled=True, moved=True, point=7, x=22, y=212, look=3)
    put(entries.setdefault(b"mapLandingShortcuts", {}), enabled=True)
    tooltip_appearance(entries)
    put(entries[b"targetDistance"], enabled=False)
    put(entries[b"actionTracker"], enabled=True, displayPreset=2, growth=3,
        rows=5, rowHeight=26, rowGap=0, scale=100, anchorTarget=2, point=9, x=-173, y=162,
        hideAfter=15, pauseInCombat=True, glossEnabled=False)
    put(entries[b"battleRes"], enabled=True, textOnly=True, textFormat=2, visibility=2,
        fontSize=11, width=86, height=16, anchorTarget=2, point=7, x=5, y=181)
    put(entries[b"groupRaidShortcuts"], enabled=True, showPanel=True, panelCompact=True,
        panelPoint=2, panelX=-300, panelY=0, panelScale=100)
    put(entries[b"minimap"], enabled=True, size=168, x=-2, y=-2,
        borderColor="242424", buttonMailX=29, buttonMailY=-2,
        showLanding=1, landingX=2, landingY=34,
        queueStatusEnabled=True, queueStatusHidden=False, queueStatusSize=26,
        queueStatusX=147, queueStatusY=-50,
        infoLocation=False)
    minimap_info_row(entries[b"minimap"])
    put(entries[b"playerAuras"], enabled=True, iconWidth=24, iconHeight=24, perRow=12,
        spacing=1, rowSpacing=1, x=15, y=0, debuffX=-15, debuffOffset=138,
        debuffIconWidth=28, debuffIconHeight=28, timerAnchor=2, fontSize=10,
        buffSkin="CUSTOM", debuffSkin="CUSTOM", borderSize=1, borderColor="000000")


def quest_hud(entries):
    minimap = entries[b"minimap"]
    gap = 18
    put(entries[b"objectives"], enabled=True, pauseInRaidCombat=False, dockBelowMinimap=True, minimapDockGap=gap,
        x=minimap[b"x"], y=minimap[b"y"] - minimap[b"size"] - gap,
        width=260, height=330, scale=100, showHeader=False, compactQuestRows=True,
        font="", titleSize=14, sectionSize=12, entrySize=12, objectiveSize=11,
        fontRendering=1, fontOutline=2, fontShadow=True, fontShadowOpacity=70, fontShadowDistance=1,
        groupUnderlines=True, groupQuestsByHeader=True, groupQuestsByZone=False,
        questCurrentZoneFirst=True, questZoneSort=2,
        groupReadyQuests=True, questProgressColumn=False, focusedTitleColor=True,
        questIconStyle=3, showQuestItems=True, showTimers=True, hideCompletedObjectives=False,
        colorStyle=2, backgroundOpacity=68, backgroundColor="101010",
        titleColor="f1f1ed", questsColor="e3e1da", dividerColor="666762",
        textColor="e4c87a", focusedColor="ffda70", campaignColor="e9bc62",
        mutedColor="d8d9d5", completeColor="83c592", completeGroupColor="9cdaab")
    put(entries.setdefault(b"questProgress", {}), enabled=True, cardStyle=3, animate=True)


def modules(nameplates):
    envelope = decode(literal(DARK_RAID, "Suite.DarkRaidModuleCompact"), SUITE_PREFIX)
    profile = envelope[b"profile"]
    suite = profile[b"suite"]
    entries = suite[b"modules"]
    cooldowns(entries[b"cooldownManager"])
    rotation_rows(entries[b"cooldownManager"], forever=False)
    steady_cooldown_icons(entries)
    hud_visibility(entries)
    action_bars(entries[b"actionbars"])
    suite[b"moduleLooks"][b"actionbars"] = suite[b"globalLook"]
    meters(entries[b"damageMeter"])
    meter_appearance(entries[b"damageMeter"])
    panels(entries)
    quest_hud(entries)
    menu_data_text(entries)
    for role in ("keybind", "macro", "count", "cooldown"):
        put(entries[b"actionbars"], **{f"{role}FontOverride": False})
    for role in ("names", "values", "header", "details", "timer"):
        put(entries[b"damageMeter"], **{f"{role}FontCustom": False})
    apply_nameplates(profile, nameplates)
    return encode(inherit_module_fonts(envelope), SUITE_PREFIX)


def use_native_system_chat_color(profile):
    profile[b"payload"][b"theme"][b"nativeSystemChatColor"] = True
    return encode(inherit_skin_fonts(profile), SKIN_PREFIX)


def menu_data_text(entries):
    bars = entries[b"actionbars"]
    top = max(bars[b"bar1Y"] + bars[b"bar1Size"], bars[b"bar2Y"] + bars[b"bar2Size"])
    data = entries[b"dataTexts"]
    # The upper action row has one bar on each side of screen center.
    put(data, bar1Name="Micro menu", bar1Enabled=True, bar1Point=8,
        bar1X=0, bar1Y=top + 6,
        bar1Width=180, bar1Height=22, bar1FullScreen=False, bar1Dock=1,
        bar1MinimapDock=False, bar1Vertical=False, bar1Layout=1, bar1Visibility=1,
        bar1Slot1=24, bar1Slot1MenuLabel="",  # DataTextSourceIndex.microMenu
        bar1StyleOverride=True, bar1Look=5, bar1CustomColors=True,
        bar1BackgroundEnabled=True, bar1BackgroundColor="101010", bar1BackgroundOpacity=92,
        bar1BackgroundGradient=False, bar1BackgroundTexture="",
        bar1BorderEnabled=True, bar1BorderSize=1, bar1BorderColor="000000",
        bar1AccentEnabled=False, bar1SeparatorEnabled=False, bar1BagBadge=False,
        bar1TextAlign=2, bar1Font="", bar1FontSize=11, bar1ValueColor="f1f1ed")


def forever_profiles(source, nameplates):
    frames, modules, skin = source.read_text(encoding="utf-8-sig").strip().splitlines()
    if not frames.startswith("MSUFS3:MSUF3:"):
        raise ValueError("Expected a complete Pre-Midnight export")
    profile = decode(modules, SUITE_PREFIX)
    if profile[b"addon"] != b"MSUF_Suite" or profile[b"client"] != b"forever":
        raise ValueError("Expected a Suite profile exported on Forever")
    frame_profile = decode(frames.removeprefix("MSUFS3:"), FRAME_PREFIX)
    # The authored Forever string carries both a compatibility snapshot and
    # the MSUF 7 payload, which the normal importer prefers.
    aura_borders(frame_profile[b"payload"][b"auras2"])
    aura_borders(frame_profile[b"msuf6"][b"payload"][b"auras3"])
    for frames_data in (frame_profile[b"payload"], frame_profile[b"msuf6"][b"payload"]):
        clear_ui_scale(frames_data[b"general"])
        update_settings(frames_data, b"nameplates", nameplates[b"nameplateShared"][b"nameplates"])
        target_power_and_threat(frames_data[b"target"], forever=True)
        boss_placement(frames_data[b"boss"])
    entries = profile[b"profile"][b"suite"][b"modules"]
    rotation_rows(entries[b"cooldownManager"], forever=True)
    steady_cooldown_icons(entries)
    hud_visibility(entries)
    put(entries.setdefault(b"actionbars", {}), castAnimations=False)
    class_bars(entries[b"actionbars"])
    # Use the Modern timer bar with its blue fill and the authored free position.
    put(entries[b"flightTimer"], displayStyle=2, barLook=1, barColor="4a98f5", x=1, y=187)
    apply_nameplates(profile[b"profile"], nameplates)
    put(entries[b"playerAuras"], buffSkin="CUSTOM", debuffSkin="CUSTOM", borderSize=1, borderColor="000000")
    put(entries[b"navigation"], enabled=False)
    meter_appearance(entries[b"damageMeter"])
    minimap_info_row(entries[b"minimap"])
    tooltip_appearance(entries)
    quest_hud(entries)
    menu_data_text(entries)
    skin_profile = decode(skin, SKIN_PREFIX)
    forever_skin = decode(literal(CORE / "ForeverFactory.lua", "Suite.ForeverFactorySkinCompact"), SKIN_PREFIX)
    menu = forever_skin[b"payload"][b"icons"][b"microMenu"]
    # Leave the dark symbol style available when the player enables the bar again.
    put(menu, visibility="never", layoutX=-2, layoutY=206,
        preset="custom", barMaterial="theme", iconStyle="line", tint="monochrome",
        buttonSize=24, iconSize=18, scale=.85, padding=3, radius=4)
    skin_profile[b"payload"][b"icons"][b"microMenu"] = menu
    return (encode(inherit_frame_fonts(frame_profile), FRAME_PREFIX), encode(inherit_module_fonts(profile), SUITE_PREFIX),
            use_native_system_chat_color(skin_profile))


def write_defaults(modules_text, skin_text, forever, check):
    name = "PreMidnightForever" if forever else "PreMidnight"
    guard = "not Suite.Client.isForever" if forever else "Suite.Client.isForever"
    write(CORE / (name + "Defaults.lua"), "local _, Suite = ...\n"
          "-- Modern Raid UI modules and skin for new profiles. Frames are in MSUF_Suite_Presets.\n"
          f"if {guard} then return end\n"
          f"Suite.{name}ModuleCompact = [[{modules_text}]]\n"
          f"Suite.{name}SkinCompact = [[{skin_text}]]\n", check)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--export-dir", type=Path)
    parser.add_argument("--forever-source", type=Path, help="Build the Forever layout from an authored MSUFS3 bundle")
    parser.add_argument("--nameplate-source", type=Path, help="Update the shared factory Nameplates setup from an MSUFM2 export")
    args = parser.parse_args()
    if args.nameplate_source:
        setup = read_nameplates(args.nameplate_source)
        for factory in STANDARD_FACTORIES:
            factory_nameplates(factory, setup, args.check)
        if args.export_dir:
            args.export_dir.mkdir(parents=True, exist_ok=True)
            (args.export_dir / "Nameplates-Standard.txt").write_text(
                encode(setup, MODULE_PREFIX) + "\n", encoding="ascii")
    nameplates = factory_nameplates(STANDARD_FACTORIES[1 if args.forever_source else 0])
    if args.forever_source:
        frames_text, modules_text, skin_text = forever_profiles(args.forever_source, nameplates)
        write(PRESETS / "PreMidnightForeverFactory.lua", "local _, Suite = ...\n"
              "-- Pre-Midnight layout authored on WoW Forever.\n"
              "if not Suite.Client.isForever then return end\n"
              f"Suite.PreMidnightForeverFramesCompact = [[{frames_text}]]\n", args.check)
        write_defaults(modules_text, skin_text, True, args.check)
        if args.export_dir:
            args.export_dir.mkdir(parents=True, exist_ok=True)
            (args.export_dir / "Pre-Midnight-Forever.txt").write_text(
                "MSUFS3:" + "\n".join((frames_text, modules_text, skin_text)) + "\n", encoding="ascii")
        return
    frame_profile, suite_profile = frames(nameplates), modules(nameplates)
    skin = use_native_system_chat_color(decode(literal(DARK_RAID, "Suite.DarkRaidSkinCompact"), SKIN_PREFIX))
    write(PRESETS / "PreMidnightFactory.lua", "local _, Suite = ...\n"
          "-- Optional Pre-Midnight layout for the full Suite installer.\n"
          + assignment("Suite.PreMidnightFramesCompact", frame_profile), args.check)
    write_defaults(suite_profile, skin, False, args.check)
    if args.export_dir:
        args.export_dir.mkdir(parents=True, exist_ok=True)
        bundle = "MSUFS3:" + "\n".join((frame_profile, suite_profile, skin))
        (args.export_dir / "Pre-Midnight-Komplett.txt").write_text(bundle + "\n", encoding="utf-8")
        for label, profile in (("Core", frame_profile), ("Suite", suite_profile), ("Skin", skin)):
            (args.export_dir / f"Pre-Midnight-{label}.txt").write_text(profile + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
