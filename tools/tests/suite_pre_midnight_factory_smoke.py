"""The video layout uses the regular installer and ships its authored geometry."""

import os
import re
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from factory_sources import default_factory_source
from suite_factory_profile_smoke import LUA, lua_literal

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_forever_factory_preview import decode, encode
from build_modern_dark_factory import literal
from build_pre_midnight_factory import factory_nameplates, forever_profiles
from run_suite_tests import MSUF_70


CHECK = r'''
local root = arg[1]
local fixtures = FIXTURES
local bundledSkin = BUNDLED_SKIN
local retailSkinProfile = RETAIL_SKIN_PROFILE
local H = assert(loadfile(root .. "/tools/tests/suite_installer_harness.lua"))()
local function CheckAuraBorders(profile, modules)
    for _, frames in ipairs({ profile.payload, profile.msuf6 and profile.msuf6.payload }) do
        local styles = (frames.auras3 or frames.auras2).shared.appearanceIconStyles
        for _, kind in ipairs({ "buff", "debuff", "playerDefensives", "targetDots", "externals" }) do
            local style = assert(styles[kind], kind .. " has no icon style")
            local color = style.styleBorderColor
            assert(style.styleSkin == "CUSTOM" and style.styleBorderEnabled and style.styleBorderStyle == "SOLID"
                and style.styleBorderThickness == 1 and color[1] == 0 and color[2] == 0 and color[3] == 0 and color[4] == 1,
                kind .. " has no thin black aura border")
        end
    end
    local auras = modules.playerAuras
    assert(auras.borderSize == 1 and auras.borderColor == "000000" and auras.buffSkin == "CUSTOM" and auras.debuffSkin == "CUSTOM")
end
local function CheckTargetPower(profile, forever)
    for _, frames in ipairs({ profile.payload, profile.msuf6 and profile.msuf6.payload }) do
        local target = frames.target
        assert(target.showPowerBar and target.embedPowerBarIntoHealth and not target.powerBarDetached
            and target.showPowerText and target.powerTextRight == "PERCENT" and not target.powerTextMouseover,
            "Modern Raid UI must show the embedded target power bar and text")
        assert(target.directHealthRightPoint == "BOTTOMLEFT" and target.directPowerRightPoint == "BOTTOMRIGHT"
            and target.directPowerRightOffsetY == target.directHealthRightOffsetY
            and target.directPowerRightOffsetY > target.powerBarHeight,
            "target HP and power text need separate ends of the row above the resource strip")
        if forever then
            assert(target.showThreatIndicator and target.threatIndicatorAnchor == "TOPRIGHT"
                and target.width + target.threatIndicatorOffsetX - target.directNameOffsetX - target.directNameWidth >= 45,
                "Forever target threat needs its own area at the right of the title")
        end
    end
end
local function CheckCooldownBorders(Suite, profile, source)
    local cdm = profile.suite.modules.cooldownManager
    for _, slot in ipairs(Suite.CDM.SLOTS) do
        local key = Suite.CDM.KEYS[slot.key].showIconBorder
        assert(cdm[key] == false, source .. " enables icon borders for " .. slot.key)
    end
end
local function CheckCooldownTint(modules)
    local cd = modules.cooldownManager
    for _, slot in ipairs({ "ess", "uti", "def", "ext", "c1", "c2", "c3", "c4", "c5", "c6" }) do
        assert(cd[slot .. "_usable"] == false and cd[slot .. "_range"] == false,
            slot .. " can still darken its spell textures as availability or range changes")
    end
    assert(modules.hudVisibility.cooldownManager == false, "HUD visibility still dims the Cooldown Manager")
    assert(cd.ess_maxIcons == 9 and cd.ess_overflow == 3 and cd.uti_on and cd.uti_overflow == 1
        and cd.uti_maxIcons == 0 and cd.def_maxIcons == 0, "missing cooldown overflow destination")
    assert(cd.uti_perRow == 12 and cd.buf_perRow == 11 and cd.buf_maxIcons == 0)
    assert(cd.c3_anchor == 6 and cd.c3_gap == 2, "DoTs must follow every row of buffs")
    assert(cd.animateNewIcons and cd.ess_desat and cd.showGCD == false, "CDM animation or cooldown feedback changed")
end
local function CheckMenuDataText(Suite, modules, skin)
    local data = modules.dataTexts
    assert(modules.hudVisibility.dataTexts == false, "Modern Raid UI must opt data texts out of HUD dimming")
    assert(data.enabled and data.bar1Enabled and data.bar1Slot1 == Suite.DataTextSourceIndex.microMenu
        and data.bar1Slot1MenuLabel == "", "Modern Raid UI must show the localized Micro Menu DataText")
    assert(skin.icons.microMenu.visibility == "never", "The standalone Micro Bar duplicates the DataText")
    for slot = 2, Suite.DataTextSlotLimit do
        local source = data["bar1Slot" .. slot] or Suite.DataTextSourceIndex.none
        assert(source == Suite.DataTextSourceIndex.none, "Only the menu belongs in the bar")
    end
    assert(data.bar1Point == 8 and data.bar1X == 0
        and data.bar1Dock == Suite.DataTextDock.FREE and not data.bar1MinimapDock,
        "The menu should be centered over the action bars")
    local style = Suite.DataTextEffectiveStyle(data, 1)
    assert(data.bar1Width == 180 and data.bar1Height == 22 and not data.bar1FullScreen
        and style.backgroundEnabled and style.backgroundColor == "101010"
        and style.borderEnabled and style.borderColor == "000000" and style.borderSize == 1)
end
local function CheckFlightTimer(modules)
    local flight = modules.flightTimer
    assert(flight.enabled and not flight.hideDisplay and flight.displayStyle == 2 and flight.barLook == 1,
        "Forever Pre-Midnight must show the Modern flight timer bar")
    assert(flight.width == 340 and flight.x == 1 and flight.y == 187 and flight.scale == 100
        and flight.fontSize == 12 and flight.fontOutline == 2 and flight.fontRendering == 1 and not flight.fontShadow,
        "the flight timer geometry and typography must match the preset")
    assert(flight.barColor == "4a98f5" and flight.barHeight == 4 and flight.barTexture == ""
        and not flight.classColor and flight.barSpark and flight.routePreview and flight.replaceXPBar,
        "the flight timer must use the blue bar and replace the experience bar during flights")
end
local function CheckMeterTypography(Suite, modules)
    local meter, tracker = modules.damageMeter, modules.objectives
    assert(not modules.navigation.enabled and tracker.enabled, "Modern Raid UI must turn off world navigation")
    assert(meter.font == "" and meter.rendering == Suite.FontRendering.SMOOTH
        and meter.outline == Suite.DamageMeterTextStyle.SHADOW
        and meter.shadowOpacity == 50 and meter.shadowDistance == 1,
        "the meter should use the shared smooth font with the lighter shadow")
    assert(meter.classColors and meter.barAlpha == 40 and meter.trackAlpha == 100, "the meter should use the tested class-colored fill")
    assert(meter.leftSize == 12 and meter.titleSize == 12 and meter.headerFontSize == 12 and meter.rightSize == 11,
        "the meter should keep names and titles readable without enlarging the value column")
    for _, role in ipairs({ "names", "values", "header", "details", "timer" }) do
        assert(not meter[role .. "FontCustom"], role .. " must inherit the shared meter font style")
    end
end
local function CheckMinimapInfoRow(Suite, map)
    local anchors = Suite.MinimapAnchorPoints
    assert(map.infoClock and map.infoFPS and map.infoLatency
        and anchors[map.infoClockAnchor] == "BOTTOMLEFT" and anchors[map.infoFPSAnchor] == "BOTTOM"
        and anchors[map.infoLatencyAnchor] == "BOTTOMRIGHT", "the minimap info row must use left, center and right anchors")
    assert(map.infoClockSize == map.infoFPSSize and map.infoFPSSize == map.infoLatencySize
        and map.infoClockY == 26 and map.infoFPSY == map.infoClockY and map.infoLatencyY == map.infoClockY,
        "the minimap info row needs a shared baseline above the bottom marker")
    local clockRight = map.infoClockX + map.infoClockWidth
    local fpsCenter = map.size / 2 + map.infoFPSX
    local latencyLeft = map.size + map.infoLatencyX - map.infoLatencyWidth
    local leftGap = fpsCenter - map.infoFPSWidth / 2 - clockRight
    local rightGap = latencyLeft - (fpsCenter + map.infoFPSWidth / 2)
    assert(map.infoClockX == -map.infoLatencyX and fpsCenter == map.size / 2
        and leftGap >= 4 and leftGap == rightGap, "minimap info columns must have matching insets and gaps")
end
local function CheckTooltip(modules)
    local tooltip = modules.tooltipAppearance
    local layout = tooltip.tooltipLayout
    assert(tooltip.enabled and tooltip.configured and tooltip.itemTooltipStyle == "card" and layout.palette)
    for _, field in ipairs({ "itemStyle", "spellStyle", "unitStyle", "questStyle", "lootStyle" }) do
        assert(layout[field] == "custom", field .. " falls back to default tooltips")
    end
    assert(layout.cardSurface == "unified" and layout.lootSurface == "match" and not layout.paletteGradient
        and layout.borderMode == "custom" and layout.borderWidth == 1)
    assert(layout.unitHealth == "show" and layout.unitHealthTexture == "Solid" and layout.unitHealthBackground == "Solid",
        "Modern Raid UI must use a solid custom health bar on unit tooltips")
end
local function CheckUpperRightLayout(Suite, profile, frames)
    assert(frames.boss.anchorFrameName == "UIParent" and frames.boss.point == "TOPRIGHT"
        and frames.boss.relativePoint == "TOPRIGHT" and not frames.boss.screenPositionHeight)
    for _, viewport in ipairs({ { width = 1024, height = 768 }, { width = 1280, height = 720 },
        { width = 1366, height = 768 }, { width = 1600, height = 900 },
        { width = 1920, height = 1080 }, { width = 2560, height = 1440 } }) do
        viewport.raid = 40
        local scene = Suite.InstallerPreviewModel.Build(profile, frames, "preMidnight", nil, viewport)
        local boss, menu, left, right = scene.boss, scene.data1, scene.bar1, scene.bar2
        assert(menu.x + menu.width / 2 == (left.x + right.x + right.width) / 2
            and menu.y + menu.height + 6 == math.min(left.y, right.y), "the menu must clear the centered top action row")
        local auras = profile.suite.modules.playerAuras
        local debuffBottom = scene.minimap.y - auras.y + auras.debuffOffset + auras.debuffIconHeight
        local clearance = 149
        assert(boss.y >= debuffBottom + 6 and boss.y < scene.quests.y and boss.x + boss.width + clearance == scene.quests.x,
            "the boss stack must clear player debuffs and reserve room for its buff row beside the quest tracker")
        assert(boss.y + boss.height + math.abs(frames.boss.spacing) * 4 < menu.y)
        -- The preview samples one row. Allow a full catalog of 33 buffs, the DoT row and 11 defensives.
        local cd, raid, last = scene.utilityCooldowns.config, scene.raid, scene.boss5Cast
        local half = (cd.buf_perRow * (cd.buf_size + cd.buf_spacing) - cd.buf_spacing) / 2
        local center = scene.cooldowns.x + scene.cooldowns.width / 2
        local top = scene.cooldowns.y - cd.buf_gap - math.ceil(33 / cd.buf_perRow) * (cd.buf_size + cd.buf_spacing)
            + cd.buf_spacing - cd.c3_gap - cd.c3_size
        assert(center - half >= raid.x + raid.width, "buffs intersect the 40-player grid")
        assert(center + half <= last.x or top >= last.y + last.height, "buffs or DoTs intersect boss casts")
        local later = cd.def_laterSize > 0 and cd.def_laterSize or cd.def_size
        local height = cd.def_size + (math.ceil(11 / cd.def_perRow) - 1) * (later + cd.def_spacing)
        assert(scene.player.y - height >= raid.y + raid.height, "defensives intersect the 40-player grid")
    end
end
local function CheckObjectiveTracker(modules)
    local tracker, map = modules.objectives, modules.minimap
    assert(tracker.enabled and not tracker.showHeader and tracker.compactQuestRows and tracker.focusedTitleColor,
        "Modern Raid UI must start with the quest sections instead of a separate tracker heading")
    assert(not tracker.pauseInRaidCombat, "Modern Raid UI should keep collecting objectives during raid combat")
    assert(tracker.dockBelowMinimap and tracker.minimapDockGap == 18 and tracker.width == 260 and tracker.height == 330
        and tracker.x == map.x and tracker.y == map.y - map.size - tracker.minimapDockGap)
    assert(tracker.font == "" and tracker.titleSize == 14 and tracker.entrySize == 13 and tracker.objectiveSize == 12)
    assert(tracker.colorStyle == 2 and tracker.backgroundColor == "0e0e10" and tracker.backgroundOpacity == 72
        and tracker.textColor == "f1f1ed" and tracker.focusedColor == "b6b0cc" and tracker.groupUnderlines)
    assert(tracker.groupReadyQuests and tracker.groupQuestsByHeader and tracker.questCurrentZoneFirst
        and tracker.questZoneSort == 2 and not tracker.groupQuestsByZone, "Modern Raid UI needs turn-ins and named zones")
    assert(tracker.questIconStyle == 3 and tracker.showQuestItems and tracker.showTimers and not tracker.questProgressColumn)
    local progress = modules.questProgress
    assert(progress.enabled and progress.cardStyle == 3 and progress.animate and progress.showCount and progress.showQuestTitle,
        "Modern Raid UI must show animated Quest Progress Notices in Text only mode")
end
local function CheckNameplates(profile)
    local settings = profile.suite.modules.nameplates
    local text = profile.nameplateShared.nameplates
    assert(text.fontOverride == false and text.fontSize == 10 and text.nameFontSize == 10
        and not text.fontKey and text.fontSlug and text.nameFormat == "ABBREV")
    assert(text.nameColorMode == "CLASS" and text.nameClassColor and text.npcNameRed and not text.nameNpcClassColor,
        "friendly names must use class and reaction colors")
    assert(settings.enemyNameColorEnabled and settings.enemyNameColor == "ffffff"
        and not settings.neutralNameColorEnabled and not settings.friendlyNameColorEnabled)
    assert(settings.friendlyNameClassColor == 2 and settings.enemyQuestMarker and not settings.enemyRoleColors)
    assert(profile.nameplateCVars.nameplateUseClassColorForFriendlyPlayerUnitNames == "1")
end
local function MockNameplateCVars()
    local values = { nameplateUseClassColorForFriendlyPlayerUnitNames = "0" }
    C_CVar.GetCVar = function(key) return values[key] or "0" end
    C_CVar.SetCVar = function(key, value) values[key] = tostring(value); return true end
end
local function CheckStandardNameplates(Suite)
    local profile = Suite.Database.CreateFactoryProfile()
    CheckNameplates(profile)
    assert(profile.nameplateSharedPending.nameplates and profile.nameplateSharedPending.general,
        "the factory must provision Nameplates on first activation")
end
local function CheckSpellIcons(scope, topLimit)
    local si = scope.spellIndicators
    assert(si.enabled and si.spec == "auto" and si.style.cooldownSize == 7 and si.style.cooldownDecimalSeconds == 0)
    for spec, entries in pairs(si.specs) do
        local rectangles = {}
        for aura, entry in pairs(entries) do
            local p = entry.placed
            assert(p.anchor == "BOTTOMLEFT" and p.x >= 2 and p.y >= 2
                and p.x + p.size <= scope.width - 2 and p.y + p.size <= topLimit,
                spec .. "." .. aura .. " leaves its reserved space")
            for _, other in ipairs(rectangles) do
                assert(p.x >= other.x + other.size or other.x >= p.x + p.size
                    or p.y >= other.y + other.size or other.y >= p.y + p.size,
                    spec .. "." .. aura .. " overlaps another spell icon")
            end
            rectangles[#rectangles + 1] = p
        end
    end
    local holy = si.specs.HolyPaladin
    assert(holy.BeaconOfLight.placed.type == "icon" and holy.BeaconOfFaith.placed.type == "icon"
        and holy.BeaconOfVirtue.placed.type == "icon" and holy.BeaconOfTheSavior.placed.type == "square")
    assert(holy.BlessingOfProtection.frame.type == "border")
    assert(si.specs.ClassicPaladin.BlessingOfProtection.frame.type == "border"
        and not si.specs.ClassicPaladin.BeaconOfLight and si.specs.ClassicPriest.WeakenedSoul.enabled == false)
end
local function CheckRetailLayouts(Suite, preset, frames)
    local common = { NS = Suite, CDM = { Const = { SPELL_CATEGORY = {
        COMBAT_POTION = 4, HEALTH_POTION = 30, HEALTHSTONE = 1711, DEMONIC_HEALTHSTONE = 2566,
    } }, EMPTY = {} } }
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/ForeverPresets.lua"))("MSUF_Suite_CooldownManager", common)
    assert(loadfile(root .. "/MSUF_Suite_CooldownManager/Presets.lua"))("MSUF_Suite_CooldownManager", common)
    local cdm = common.CDM
    assert(#cdm.Presets.PICKER_POTIONS == 6 and #cdm.Presets.PICKER_RACIALS == 3 and not cdm.FOREVER_PRESETS)
    assert(cdm.Presets.PICKER_RACIALS[2] == cdm.FOREVER_PICKER.racials)
    local variant = Suite.CopyValue(preset)
    local cd = variant.suite.modules.cooldownManager
    local count = 0
    for spec, spells in pairs(cdm.Presets.RAID_ESSENTIALS) do
        count = count + 1
        cd.ess_perRow = math.min(#spells, cd.ess_maxIcons)
        for _, width in ipairs({ 1280, 1366, 1440, 1536, 1920, 2560 }) do
            for _, utility in ipairs({ 1, 5, 12 }) do
                cd.uti_perRow = utility
                local scene = Suite.InstallerPreviewModel.Build(variant, frames, "preMidnight", nil,
                    { width = width, height = width * 9 / 16 })
                local ess, power, class = scene.cooldowns, scene.playerPower, scene.resource
                local p, t, ext = scene.player, scene.target, scene.externalCooldowns
                assert(p.x + p.width + 20 == ess.x and t.x == ess.x + ess.width + 19, "frame anchors: " .. spec)
                assert(power.x == ess.x and class.x == ess.x and power.width == ess.width and class.width == ess.width)
                assert(ext.x == p.x and ext.y == p.y + p.height, "potions detach from player: " .. spec)
                local u, cast = scene.utilityCooldowns, scene.playerCast
                -- Stress the factory configuration with 32 entries including overflow and trinkets.
                assert(u.y >= p.y + p.height, "Utility clips the player frame")
                local rows = utility == 12 and math.ceil(32 / u.columns) or 1
                if utility == 12 then
                    assert(u.width == 287 and u.columns == (scene.height < 812 and 16 or 12))
                end
                local bottom = u.y + rows * u.iconHeight + (rows - 1) * u.gap + cast.height
                assert(bottom <= scene.height - 130, "Utility or player cast overlaps the stance bar")
                assert(u.x + u.width / 2 == ess.x + ess.width / 2
                    and u.x == cast.x and u.width == cast.width and u.y + u.height == cast.y, "utility anchors: " .. spec)
            end
        end
    end
    assert(count == 40)
end
local function CheckFactory(forever)
    _G.MapkoSkin, MSUFSuiteSkinDB, MapkoSkinDB, MidnightSkinDB = nil, nil, nil, nil
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1920, uiHeight = 1080 })
    local db = Suite.Database
    local saved, fit, first = false
    MSUF_NS.SuiteLink = { RegisterFactoryLayout = function(fn, fresh) fit, first = fn, fresh end }
    Suite.DB, Suite.RootDB = nil, nil
    -- Asking an unsettled or older host for first-load detection can replace its saved profile root.
    MSUF_NS.FirstLoad6 = { GetDetection = function() error("unexpected first-load settlement") end }
    local link = MSUF_NS.SuiteLink
    MSUF_NS.SuiteLink, MSUF_NS.Lifecycle = {}, { Bound = true }
    assert(Suite.HostBridge.HadSavedSettings() == nil)
    MSUF_NS.SuiteLink, MSUF_NS.Lifecycle = link, { Bound = false }
    assert(Suite.HostBridge.HadSavedSettings() == nil)
    MSUF_NS.FirstLoad6 = { GetDetection = function() return { installKind = "fresh", hadSavedState = saved } end }
    MSUF_NS.Lifecycle.Phase = "waiting_for_identity"
    assert(Suite.HostBridge.HadSavedSettings() == false)
    MSUF_NS.Lifecycle.Bound, MSUF_NS.Lifecycle.Phase = true, "ready"
    MSUF_TryDecodeCompactString = function(text) return Suite.CopyValue((assert(fixtures[text], "unknown factory"))) end
    assert(db.Initialize(nil, nil))
    local function Check(profile)
        local preset = profile.suite.resetPreset
        assert(preset and preset.layout == "preMidnight", "new profile missed Recommended")
        assert(preset.width == 1920 and preset.height == 1080 and not preset.look)
        local modules = profile.suite.modules
        assert(modules.cooldownManager.ess_y == -232, "new profile missed lower HUD position")
        CheckTooltip(modules)
        CheckObjectiveTracker(modules)
        assert(not H.loaded.MSUF_Suite_Presets, "creating profiles loaded the optional gallery")
    end
    Check(Suite.DB)
    local base = db.CreateFactoryProfile().suite.modules.cooldownManager
    assert(base.ess_y == (forever and -332 or -302), "base factory ignored screen height or action bar clearance")
    local reset = assert(Suite.Presets.PageDefaults())
    assert(reset.cooldownManager.ess_y == -232, "page reset did not restore the lower HUD")
    assert(fit and first, "first login missed the Suite frame layout")
    local source = assert(fixtures[forever and FOREVER_FRAME_TEXT or RETAIL_FRAME_TEXT]).payload
    local standalone = Suite.CopyValue(source)
    standalone.boss.offsetX, standalone.player.offsetX, standalone.target.offsetX = -24, -269.5, 268.5
    standalone.general.barMode, standalone.general.darkMode = "class", false
    standalone.general.anchorName, standalone.bars.classPowerAnchorToCooldown = "UIParent", false
    standalone.general.castbarPlayerAnchorToUtility = false
    local fitted = fit(standalone)
    local expected = Suite.InstallerProfiles.FitFrames(source, Suite.DB.suite.resetPreset)
    assert(fitted.general.barMode == "class" and fitted.general.darkMode == false)
    assert(standalone.boss.offsetX == -24 and not H.loaded.MSUF_Suite_Presets)
    for _, key in ipairs({ "boss", "player", "target", "focus", "gf_raid", "gf_party" }) do
        for _, field in ipairs({ "offsetX", "offsetY", "width", "height", "spacing" }) do
            assert(fitted[key][field] == expected[key][field], key .. "." .. field .. " diverged from installer")
        end
    end
    assert(fitted.general.anchorName == "EssentialCooldownViewer" and fitted.general.castbarPlayerAnchorToUtility
        and fitted.bars.classPowerAnchorToCooldown)
    assert(not Suite.RootDB.installation and not next(Suite.RootDB.profileInstallations))
    MSUFSuiteDB = Suite.RootDB
    local skin = { addonName = "MSUF_Suite_Skin", Client = Suite.Client, CopyValue = Suite.CopyValue,
        IsCombatLocked = Suite.IsCombatLocked, ProfileIO = {}, Defaults = { theme = {} },
        Database = { rootSchema = 1, SanitizeProfile = Suite.CopyValue, Normalize = function(v) return v end } }
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DatabaseProfiles.lua"))(skin.addonName, skin)
    MapkoSkin = skin
    local installed = skin.Database.Initialize()
    assert(installed.theme.nativeSystemChatColor, "fresh skin did not use Recommended")
    CheckMenuDataText(Suite, Suite.DB.suite.modules, installed)
    local original = Suite.DB
    original.suite.modules.objectives.enabled, installed.theme.nativeSystemChatColor = false, false
    original.suite.modules.cooldownManager.ess_y = -183
    saved = true
    assert(db.Initialize(Suite.RootDB, nil))
    assert(Suite.DB.suite.modules.cooldownManager.ess_y == -183, "login moved a saved HUD")
    assert(Suite.DB.suite.modules.objectives.enabled == false and skin.Database.Initialize().theme.nativeSystemChatColor == false)
    assert(Suite.OnMSUFProfileLifecycle("create", "New"))
    Check(db.GetProfile("New"))
    assert(skin.Database.GetProfile("New").theme.nativeSystemChatColor)
    assert(Suite.OnMSUFProfileLifecycle("copy", "Default", "Copy"))
    assert(db.GetProfile("Copy").suite.modules.objectives.enabled == false)
    assert(skin.Database.GetProfile("Copy").theme.nativeSystemChatColor == false)
    assert(db.Initialize(nil, nil) and not Suite.DB.suite.resetPreset, "a host upgrade seeded Recommended")
    assert(fit and not first, "installing Suite refitted an upgraded host")
    local writes = 0
    Suite.HostBridge.HasNameplateSettings = function() return true end
    Suite.HostBridge.HasNameplateFontSettings = function() return true end
    Suite.HostBridge.ApplyNameplateSettings = function() writes = writes + 1; return true end
    assert(Suite.ProfileIO.ActivateNameplatePending(Suite.DB))
    assert(writes == 0, "installing Suite overwrote existing Core settings")
    saved = false
    assert(db.Initialize({ schema = 1, profiles = {} }, nil) and not Suite.DB.suite.resetPreset)
    assert(db.Initialize(nil, { profiles = { Default = original } }))
    assert(Suite.DB.suite.modules.objectives.enabled == false, "legacy opt-out was lost")
    local reset = db.Prepare(nil, nil).profiles.Default
    assert(not reset.suite.resetPreset and reset.nameplateSharedPending, "reset changed")
    MapkoSkin, MSUFSuiteSkinDB, MSUFSuiteDB = nil, nil, nil
end
CheckFactory(false)
CheckFactory(true)

local function CaptureFrameFit(Suite, text)
    local encode, serial = MSUF_EncodeCompactTable, 0
    MSUF_EncodeCompactTable = function(data, prefix)
        if data.kind ~= "all" then return encode(data, prefix) end
        assert(prefix == "MSUF3")
        serial = serial + 1
        local key = Suite.Client.isForever and (text .. serial) or text
        fixtures[key] = Suite.CopyValue(data)
        return key
    end
end
for _, forever in ipairs({ false }) do
    _G.MapkoSkin = nil
    local installedCompact
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1920, uiHeight = 1080,
        addons = { MSUF_Suite_Skin = false }, frameFactory = function() return {} end })
    CaptureFrameFit(Suite, "MSUF3:raid-fit")
    local import = MSUF_Profiles_ImportIntoNewProfile
    MSUF_Profiles_ImportIntoNewProfile = function(name, compact, ...)
        installedCompact = compact
        return import(name, compact, ...)
    end
    MSUF_TryDecodeCompactString = function(text)
        local fixture = assert(fixtures[text], "unexpected compact factory")
        return Suite.CopyValue(fixture)
    end
    local factories = 0
    for text, fixture in pairs(fixtures) do
        if fixture.addon == "MSUF_Suite" then
            local prepared = assert(Suite.ProfileIO.PrepareProfile("MSUFM1:" .. text, false))
            CheckCooldownBorders(Suite, prepared, "Bundled profile")
            Suite.Suite.StyleProfile(prepared, "classColor")
            CheckCooldownBorders(Suite, prepared, "Profile palette")
            factories = factories + 1
        end
    end
    assert(factories >= 8, "bundled profile coverage fell")
    local prior = Suite.DB
    MockNameplateCVars()
    CheckStandardNameplates(Suite)
    prior.suite.modules.cooldownManager.listsData = "personal-lists"
    local window = H.Open(Suite)
    H.Click(window.preMidnight)
    assert(window.preMidnight.chosen and window.layoutPreview.layoutScene.layout == "preMidnight")
    assert(MSUF_ActiveProfile == "Default" and Suite.DB == prior, "preview installed the layout")
    local frames = assert(Suite.HostBridge.FactoryFramePreview("preMidnight"))
    assert(frames.general.enablePlayerCastbar and frames.general.castbarPlayerMatchWidth == "utility"
        and frames.general.castbarPlayerAnchorToUtility,
        "Modern Raid UI Player Cast Bar must follow MSUF Utility")
    assert(frames.general.castbarPlayerBarWidth == 144, "Player Cast Bar fallback without the Utility row changed")
    assert(frames.general.castbarPlayerIconSize == frames.general.castbarPlayerBarHeight,
        "Cast Bar icon protrudes beyond the flush top or bottom edge")
    assert(frames.gameplay.combatTimerBrackets and frames.gameplay.combatTimerKeepLast)
    assert(frames.gameplay.combatTimerAnchor == "chat" and frames.gameplay.combatOffsetY == 24)
    assert(not frames.player.showLevelIndicator and not frames.target.showLevelIndicator)
    assert(frames.player.showCombatStateIndicator and frames.player.combatStateIndicatorAnchor == "CENTER")
    assert(frames.player.showRestingIndicator and frames.player.restedStateIndicatorAnchor == "CENTER"
        and frames.player.restedStateIndicatorOffsetX > frames.player.combatStateIndicatorOffsetX)
    assert(frames.player.showLeaderIcon and frames.player.showRaidMarker
        and frames.player.showIncomingResIndicator and frames.player.showPvpIndicator)
    assert(frames.general.fontKey and frames.general.menuFontKey == "GLOBAL")
    assert(not frames.nameplates.fontKey
        and frames.nameplates.nameColorMode == "CLASS" and not frames.gf_priority.fontKey)
    assert(frames.bars.showBarBorder and frames.bars.barOutlineThickness == 1
        and not frames.bars.barOutlineClassColor and frames.bars.barOutlineTexture == "")
    assert(frames.general.barOutlineColorR == 0 and frames.general.barOutlineColorG == 0
        and frames.general.barOutlineColorB == 0 and frames.general.barOutlineColorA == 1)
    assert(frames.target.directNameOffsetX == frames.target.directHealthRightOffsetX)
    local targetAuras = frames.auras3.perUnit.target
    local buffs, flow = targetAuras.layout, targetAuras.layoutShared
    assert(buffs.buffAnchor == "TOPLEFT" and buffs.buffGroupOffsetX == 0 and buffs.buffStylePadding == 0
        and flow.buffGrowthX == "RIGHT" and flow.buffPerRow == 8 and flow.maxBuffs == 8)
    local buffWidth = flow.buffPerRow * buffs.buffGroupIconSize + (flow.buffPerRow - 1) * buffs.buffSpacing
    assert(buffWidth == frames.target.width, "the full Target buff row must meet both frame edges")
    assert(not frames.gf_party.targetsEnabled and not frames.gf_party.petsEnabled and not frames.gf_party.healerManaEnabled)
    local party = frames.gf_party
    assert(party.hpOffsetY == 0 and party.hpTextRightOffsetY == 11 and party.hpTextRightOffsetX == 0)
    for _, scope in ipairs({party, frames.gf_raid, frames.gf_mythicraid}) do
        assert(scope.borderEnabled and scope.borderSize == 1 and scope.borderA == 1
            and scope.borderR == 0 and scope.borderG == 0 and scope.borderB == 0)
        assert(not scope.nameShortenEnabled and scope.nameFormat == "FULL" and scope.nameMaxChars == 0)
        assert(scope.nameClassColor and scope.nameNpcClassColor and not scope.npcNameRed)
        assert(scope.showHPText and scope.textRight == "PERCENT" and scope.healthTextDecimals)
        assert(scope.leaderIcon and scope.leaderIconX == -38 and not scope.assistIcon and not scope.roleIcon)
    end
    assert(party.nameRightInset == 36 and party.leaderIconY == -4)
    CheckSpellIcons(party, 15)
    for _, scope in ipairs({frames.gf_raid, frames.gf_mythicraid}) do
        assert(scope.width == 94 and scope.hpTextRightOffsetY == 12 and scope.leaderIconY == -20)
        CheckSpellIcons(scope, 32)
    end
    assert(frames.target.nameClassColor and frames.target.npcNameRed
        and frames.focus.nameClassColor and frames.focus.npcNameRed)
    assert(not frames.targettarget.enabled and frames.targettarget.showToTInTargetName
        and frames.targettarget.totInlineColorMode == "TOT_NAME")
    local preset = assert(Suite.ProfileIO.PrepareProfile(Suite.PreMidnightModuleCompact, false))
    local modules = preset.suite.modules
    assert(modules.buffReminders.enabled)
    local reminders = modules.buffReminders
    assert(reminders.point == 2 and reminders.x == 0 and reminders.y == -208 and reminders.anchorTarget == ""
        and reminders.showMythicPlus and reminders.showDungeonNormal and reminders.showRaidNormal,
        "buff reminders must open within the top edge, including dungeons and raids")
    local toast = modules.bnetToast
    assert(toast.enabled and toast.moved and toast.point == 7 and toast.x >= 20 and toast.y >= 212,
        "Battle.net must be inset from the bottom-left corner")
    local banner = modules.announcements
    assert(banner.enabled and banner.zone and banner.eventToasts and banner.quests and banner.achievements
        and banner.level and banner.scenario, "Modern Raid UI should keep the existing announcement types")
    assert(banner.anchor == 1 and banner.x == 0 and banner.y == -132 and banner.scale == 75,
        "announcement placement must be inset from the top edge at every viewport height")
    assert(not banner.showBoxArt and not banner.showFrame and not banner.levelClean
        and banner.backgroundOpacity == 0 and banner.titleSize == 22 and banner.subtitleSize == 14
        and banner.subtitleOffsetY == 32 and banner.font == "",
        "announcements should use compact text in the global font")
    local chat = modules.chat
    assert(chat.inputPushMessages and not chat.inputTop and chat.inputY == 38 and chat.inputHeight == 32)
    CheckTooltip(modules)
    local minimap = modules.minimap
    local shortcuts = modules.mapLandingShortcuts
    assert(shortcuts.enabled and shortcuts.showVault and shortcuts.showJournal and shortcuts.showMap
        and minimap.showLanding == 1 and minimap.landingY == 34,
        "the expansion shortcuts must stay on and the expansion button above the map readouts")
    assert(loadfile(root .. "/MSUF_Suite/Core/MinimapElements.lua"))("MSUF_Suite", Suite)
    local size, x, y = Suite.MinimapElements.QueueLayout(minimap)
    local radius = size / 2
    assert(Suite.MinimapElements.QueuePlacement(minimap) == "minimap"
        and x - radius >= 0 and x + radius <= minimap.size
        and -y - radius >= 0 and -y + radius <= minimap.size,
        "the centered queue eye sticks out of the top-left-relative map")
    local scene = Suite.InstallerPreviewModel.Build(preset, frames, "preMidnight", nil, {width = 1920, height = 1080})
    assert(scene.player.width == 209 and scene.player.x + scene.player.width + 20 == scene.cooldowns.x)
    assert(scene.target.x == scene.cooldowns.x + scene.cooldowns.width + 19)
    local raidScene = Suite.InstallerPreviewModel.Build(preset, frames, "preMidnight", nil, {width = 1920, height = 1080, raid = 40})
    assert(scene.player.y == 772.5 and scene.focus.x == scene.player.x - 193.5 and scene.focus.y == 378.5
        and scene.focus.y + scene.focus.height < scene.party1.y and scene.focus.y + scene.focus.height < raidScene.raid.y)
    CheckUpperRightLayout(Suite, preset, frames)
    assert(scene.cooldowns.count == 9 and scene.cooldowns.y == 772)
    assert(scene.utilityCooldowns.width == 287 and scene.utilityCooldowns.width == scene.cooldowns.width and scene.playerCast.x == scene.utilityCooldowns.x
        and scene.playerCast.width == scene.utilityCooldowns.width
        and scene.playerCast.y == scene.utilityCooldowns.y + scene.utilityCooldowns.height)
    assert(scene.resource.width == scene.cooldowns.width and scene.resource.y == 751 and scene.resource.height == 7)
    assert(scene.playerPower.x == scene.resource.x and scene.playerPower.width == scene.cooldowns.width
        and scene.playerPower.y + scene.playerPower.height == scene.cooldowns.y)
    assert(frames.bars.classPowerBgAlpha == 1 and frames.bars.classPowerTickWidth == 1)
    assert(frames.bars.classPowerWidthMode == "cooldown" and frames.bars.detachedPowerBarWidthMode == "cooldown")
    assert(frames.player.powerOffsetX == 0 and frames.player.powerOffsetY == 0
        and frames.player.directPowerCenterOffsetX == 0 and frames.player.directPowerCenterOffsetY == 0)
    local combo = frames.general.classPowerColorOverrides
    local emptyCombo = frames.general.classPowerBgColorOverrides.COMBO_POINTS
    assert(combo.COMBO_POINTS[1] == .76 and combo.COMBO_POINTS[2] == .72 and combo.COMBO_POINTS[3] == .31)
    assert(frames.bars.showChargedComboPoints and combo.CHARGED[1] == .46 and combo.CHARGED[2] == .73)
    assert(emptyCombo[1] == .12 and emptyCombo[2] == .12 and emptyCombo[3] == .12)
    assert(frames.general.powerColorOverrides.ENERGY)
    local defense = frames.auras3.customContainers.perUnit.player.items[4]
    assert(frames.auras3.shared.animateNewIcons == true)
    assert(defense.enabled and defense.playerDefensives and not defense.portraitIcon and defense.sourceUnit == "player")
    assert(defense.placed.anchor == "LEFT" and defense.placed.y == 0
        and defense.placed.size == 31 and defense.placed.growth == "LEFTDOWN"
        and defense.placed.iconHeightPercent == 106 and defense.placed.animateAppearance)
    assert(scene.actions.x + 1 == scene.w1.x and scene.actions.y + scene.actions.height == scene.w1.y)
    assert(scene.w3.x == scene.w2.x and scene.w3.y + scene.w3.height + 1 == scene.w2.y)
    assert(scene.raidControl.y == 0 and scene.party1.x == scene.player.x - 193.5 and scene.party1.y == 567)
    assert(scene.playerDefensives.x + scene.playerDefensives.width == scene.player.x
        and scene.playerDefensives.y == scene.player.y and scene.playerDefensives.height == scene.player.height)
    assert(scene.playerDefensives.iconWidth == 31 and scene.playerDefensives.iconHeight == 33)
    assert(scene.defensiveCooldowns.x + scene.defensiveCooldowns.width == scene.player.x + scene.player.width
        and scene.defensiveCooldowns.y + scene.defensiveCooldowns.height == scene.player.y)
    assert(scene.externalCooldowns.x == scene.player.x and scene.externalCooldowns.y == scene.player.y + scene.player.height)
    if not forever then CheckRetailLayouts(Suite, preset, frames) end
    assert(scene.chat.config.windowWidth == 294 and scene.chat.config.windowHeight == 123 and scene.chat.config.windowY == 39,
        "checking a narrow viewport changed the existing wide preview")
    assert(scene.chat.config.inputY == 0 and not scene.chat.config.inputPushMessages and scene.chat.config.inputHeight == 28)
    -- Chat/Preview.lua docks the tabs 3 units above the message window.
    -- BattleRes.lua adds a further 2 above the first tab, even without tab art.
    local tabs = scene.chat.config
    local tabTop = scene.height - tabs.windowY - tabs.windowHeight - 3 - tabs.tabY - tabs.tabHeight
    assert((forever and not scene.battleRes) or (not forever and scene.battleRes.x == scene.chat.x + tabs.padding + tabs.tabX
        and scene.battleRes.y + scene.battleRes.height + 2 == tabTop))
    assert(scene.combatTime.x + scene.combatTime.width == scene.chat.x + scene.chat.width)
    assert(scene.chat.height == scene.chat.config.windowHeight + scene.chat.config.padding + scene.chat.config.tabHeight
        and math.abs(scene.chat.y - (scene.combatTime.y + scene.combatTime.height)) <= 1)
    local wide = Suite.InstallerPreviewModel.Build(preset, frames, "preMidnight", nil, {width = 2560, height = 1440})
    assert(wide.cooldowns.y == 978 and wide.player.y == 978.5 and wide.target.y == wide.player.y,
        "1440p HUD should sit 106 pixels lower")
    assert(wide.actions.x + 1 == wide.w1.x and (forever or wide.battleRes.x == wide.chat.x + wide.chat.config.padding))
    assert(wide.combatTime.x + wide.combatTime.width == wide.chat.x + wide.chat.width)
    assert(wide.playerCast.x == wide.utilityCooldowns.x and wide.playerCast.width == wide.utilityCooldowns.width
        and wide.playerCast.y == wide.utilityCooldowns.y + wide.utilityCooldowns.height)
    assert(frames.general.anchorToCooldown and frames.general.anchorName == "EssentialCooldownViewer"
        and frames.player.anchorFrameName == frames.general.anchorName and frames.player.cooldownAnchorFrameTop
        and frames.target.anchorFrameName == frames.general.anchorName and frames.target.cooldownAnchorFrameTop)
    assert(frames.gf_raid.anchorToFrame == "MSUF_player" and frames.gf_mythicraid.anchorToFrame == "MSUF_player")
    local moved = Suite.CopyValue(preset)
    local movedCDM = moved.suite.modules.cooldownManager
    movedCDM.ess_x, movedCDM.ess_y, movedCDM.ess_perRow = 37, -176, 6
    movedCDM.uti_x, movedCDM.uti_y, movedCDM.uti_perRow = -17, -7, 1
    moved.suite.modules.damageMeter.w1X = -185
    moved.suite.modules.chat.windowX, moved.suite.modules.chat.windowY = 30, 40
    local movedScene = Suite.InstallerPreviewModel.Build(moved, frames, "preMidnight", nil, {width = 1920, height = 1080})
    local shrink = (scene.cooldowns.width - movedScene.cooldowns.width) / 2
    assert(movedScene.utilityCooldowns.width == 23 and movedScene.playerCast.width == movedScene.utilityCooldowns.width
        and movedScene.playerCast.x == movedScene.utilityCooldowns.x
        and movedScene.playerCast.y == movedScene.utilityCooldowns.y + movedScene.utilityCooldowns.height)
    for _, key in ipairs({"player", "focus", "party1", "playerDefensives", "defensiveCooldowns"}) do
        assert(movedScene[key].x == scene[key].x + 37 + shrink and movedScene[key].y == scene[key].y + 24, key)
    end
    assert(movedScene.target.x == scene.target.x + 37 - shrink and movedScene.target.y == scene.target.y + 24)
    assert(movedScene.boss.x == scene.boss.x and movedScene.boss.y == scene.boss.y,
        "moving the central HUD must leave the boss stack in its upper-right lane")
    for _, key in ipairs({"resource", "playerPower"}) do
        assert(movedScene[key].x == movedScene.cooldowns.x and movedScene[key].width == movedScene.cooldowns.width
            and movedScene[key].y == scene[key].y + 24, key)
    end
    assert(movedScene.actions.x == scene.actions.x - 33)
    assert(forever or (movedScene.battleRes.x == scene.battleRes.x + 25 and movedScene.battleRes.y == scene.battleRes.y - 35))
    H.combat = true
    assert(not Suite.Installer.Apply() and MSUF_ActiveProfile == "Default")
    H.combat = false
    H.addons.MSUF_Suite_Skin = true
    local skin = H.FakeSkin()
    skin.ProfileIO.PrepareProfile = function(text)
        assert(text == bundledSkin, "Retail installer must use its own Pre-Midnight skin")
        return Suite.CopyValue(retailSkinProfile)
    end
    local ok, why = Suite.Installer.Apply()
    assert(ok, tostring(why))
    assert(installedCompact == "MSUF3:raid-fit" and MSUF_ActiveProfile == "Modern Raid UI")
    local fitted = fixtures[installedCompact].payload
    assert(fitted.general.castbarFocusOffsetY == 8 and fitted.gf_party.anchorToFrame == "MSUF_player")
    assert(skin.Database.GetProfile("Modern Raid UI").theme.nativeSystemChatColor)
    assert(Suite.RootDB.installation.profile == "preMidnight")
    assert(Suite.RootDB.profiles.Default.suite.modules.cooldownManager.listsData == "personal-lists")
    local m = Suite.DB.suite.modules
    assert(m.cooldownManager.ess_y == -232, "installer placement differs from preview")
    CheckCooldownTint(m)
    CheckAuraBorders(fixtures[installedCompact], m)
    CheckTargetPower(fixtures[installedCompact], false)
    CheckMenuDataText(Suite, m, skin.Database.GetProfile("Modern Raid UI"))
    CheckObjectiveTracker(m)
    CheckMeterTypography(Suite, m)
    assert(not m.actionbars.castAnimations and m.actionbars.procGlow == Suite.ActionBarEnum.PROC_GLOW.BLIZZARD,
        "Modern Raid UI must turn off cast and channel animations while keeping spell alerts")
    for id, config in pairs(m) do
        for key, value in pairs(config) do
            if key == "font" or key:match("Font$") then
                assert(type(value) ~= "string" or value == "", id .. "." .. key .. " bypasses the global font")
            end
        end
    end
    CheckNameplates(preset)
    CheckNameplates(Suite.DB)
    assert(not m.targetDistance.enabled)
    assert(m.chat.tabPanel and m.chat.tabHeight == 18 and m.chat.tabPanelGap == 0 and m.chat.hideTabArt
        and not m.chat.headerToolbar and not m.chat.tabAccent and not m.chat.tabIndividualPanels
        and m.chat.tabActiveColor == "f1f1ed" and m.chat.tabInactiveColor == "c0bfc9")
    assert(m.chat.borderColor == "39393e" and m.chat.borderSize == 1 and m.chat.borderAlpha == 100
        and m.chat.borderTexture == "")
    local cd = m.cooldownManager
    assert(cd.ess_anchor == 1 and not cd.essOnViewer and cd.uti_anchor == 2 and cd.buf_anchor == 2
        and cd.c3_anchor == 6 and cd.ext_anchor == 14)
    assert(cd.raidEssentials and cd.potionStockIcon and cd.ext_on and cd.ext_gap == 0)
    assert(cd.animateNewIcons and cd.buf_on and cd.def_on and cd.def_anchor == 14 and cd.def_side == 2
        and cd.def_align == 3 and cd.def_gap == 0 and cd.def_maxIcons == 0)
    local placed = defense.placed
    local activeWidth = placed.perRow * placed.size + (placed.perRow - 1) * placed.spacing
    assert(placed.x == -activeWidth)
    assert(cd.thresholdSeconds == 5 and cd.tenthsSeconds == 5 and cd.thresholdColor == "ff2222")
    assert(not cd.c1_on and cd.c3_on and cd.c3_kind == 2 and not cd.c3_shareContents)
    local lists = Suite.CDM.Codec.DecodeLists(cd.listsData)
    local dots = Suite.CDM.Codec.DecodeSpells(cd.spellsData)
    assert(lists.specs[259].c3[1] == "b91850" and lists.specs[259].c3[2] == "b105314")
    assert(lists.specs[261] == nil and lists.specs[258].c3[1] == "b108367" and lists.specs[265].c3[1] == "b125986")
    assert(lists.specs[103].c3[1] == "b91905" and lists.specs[103].c3[2] == "b91924")
    assert(lists.specs[258].c3[2] == "b108366"
        and lists.specs[262].c3[1] == "b142075" and lists.specs[263].c3[1] == "b113506")
    local casts = { b91850=703, b105314=1943, b108367=589, b108366=34914, b125986=980,
        b91905=1822, b91924=1079, b142075=470411, b113506=470411 }
    for _, spec in pairs(lists.specs) do
        for _, key in ipairs(spec.c3) do
            local options = dots.e[key]
            assert(options.auraUnit == 3 and options.missingGlow and options.requireSpell1 == casts[key]
                and options.glowStyle == 4, "missing DoT marker needs a learned cast")
        end
    end
    assert(m.battleRes.textOnly and m.battleRes.textFormat == 2 and m.battleRes.visibility == 2
        and m.battleRes.anchorTarget == 2 and m.actionTracker.anchorTarget == 2)
    assert(m.groupRaidShortcuts.panelCompact and m.groupRaidShortcuts.panelPoint == 2)
    Suite.NameplateKinds.Resolve(m.nameplates)
    local plates = Suite.NameplateKinds.Views.enemy
    assert(plates.enemyTextMode == 4 and plates.nativeHealthFillTexture == "Solid")
    assert(plates.highlightTarget and not plates.highlightFocus and not plates.enemyTargetMarker
        and plates.selectionTargetColor == "ffffff")
    assert(plates.barGeometry == 2 and plates.enemyCastHeight == 16
        and plates.enemyCastIconSize == 16 and plates.enemyHealthWidthDelta == 0)
    assert(m.buffReminders.point == 2 and m.buffReminders.x == 0)
    assert(m.playerAuras.x == -m.minimap.elementSize - m.minimap.elementDistance - 8
        and m.playerAuras.debuffX == -15 and m.playerAuras.perRow == 12
        and m.playerAuras.timerAnchor == 2 and m.playerAuras.buffSkin == "CUSTOM")
    assert(m.actionbars.bar4Visibility == 1 and m.actionbars.bar4Size == 22
        and m.actionbars.look == 4 and m.actionbars.buttonShape == 1 and m.actionbars.borderArt == 1
        and m.actionbars.iconSkin == "CUSTOM"
        and m.actionbars.borderColor == "0b0b0b" and m.actionbars.slotAlpha == 100 and not m.actionbars.masque)
    local meter = m.damageMeter
    assert(meter.w2Type == 10 and meter.w3Type == 3 and meter.headerMouseover and meter.headerButtonStyle == 2
        and not meter.headerSelectors and not meter.headerTimer)
    local map = m.minimap
    assert(map.buttonMailX == 29 and map.buttonMailY == -2)
    CheckMinimapInfoRow(Suite, map)

    assert(Suite.Skin.EnsureEngine())
    local bundle = "MSUFS3:" .. Suite.PreMidnightFramesCompact .. "\n"
        .. Suite.PreMidnightModuleCompact .. "\n" .. bundledSkin
    local stagedBundle = assert(Suite.SuiteProfiles.WorkbenchPrepareBundle(bundle))
    assert(stagedBundle.coreText == Suite.PreMidnightFramesCompact
        and stagedBundle.modules.nameplates.enemyHighlightTarget and stagedBundle.modules.battleRes.visibility == 2
        and stagedBundle.modules.playerAuras.timerAnchor == 2)
    local border = Suite.CDM.KEYS.ess.showIconBorder
    local activeCDM = Suite.DB.suite.modules.cooldownManager
    activeCDM[border] = true
    Suite.Suite.Normalize(Suite.DB)
    assert(activeCDM[border] == true, "an explicit border choice must survive normalization")
    assert(Suite.Database.StageFactoryReset())
    CheckCooldownBorders(Suite, Suite.DB, "Factory reset")
    assert(Suite.DB.suite.modules.cooldownManager.ess_y == -302, "factory reset missed the lower cooldown row")
    CheckNameplates(Suite.DB)
    local applied
    Suite.HostBridge.HasNameplateSettings = function() return true end
    Suite.HostBridge.HasNameplateFontSettings = function() return true end
    Suite.HostBridge.ApplyNameplateSettings = function(shared) applied = shared.nameplates; return true, {} end
    assert(Suite.ProfileIO.ActivateNameplatePending(Suite.DB) and applied and applied.nameColorMode == "CLASS"
        and not Suite.DB.nameplateSharedPending, "Factory reset must apply the typography on first activation")
end

do
    _G.MapkoSkin = nil
    local Suite = H.Setup({ root = root, forever = true, uiWidth = 1920, uiHeight = 1080,
        addons = { MSUF_Suite_Skin = true }, frameFactory = function() return {} end })
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    MockNameplateCVars()
    local skin = H.FakeSkin()
    skin.ProfileIO.PrepareProfile = function(text)
        assert(text == Suite.PreMidnightForeverSkinCompact, "Forever installer must use its own Skin profile")
        return Suite.CopyValue(FOREVER_SKIN_PROFILE)
    end
    MSUF_TryDecodeCompactString = function(text)
        local fixture = assert(fixtures[text], "unexpected Forever compact factory")
        return Suite.CopyValue(fixture)
    end
    CheckStandardNameplates(Suite)
    CaptureFrameFit(Suite, "MSUF3:forever-fit")
    local Import, installed
    Import = MSUF_Profiles_ImportIntoNewProfile
    MSUF_Profiles_ImportIntoNewProfile = function(name, compact, ...)
        installed = compact
        return Import(name, compact, ...)
    end
    local setup
    for _, entry in ipairs(Suite.API.GetSetupFramePresets()) do
        if entry.name == "Modern Raid UI" then setup = entry.compact end
    end
    local quick = assert(fixtures[setup]).payload
    assert(quick.target.width == 209 and quick.target.threatIndicatorAnchor == "TOPRIGHT")
    assert(quick.focus.offsetY >= quick.gf_party.offsetY + quick.focus.height + 8, "focus covers the party column")
    assert(quick.focus.threatIndicatorAnchor == "RIGHT" and quick.boss.threatIndicatorAnchor == "RIGHT")
    assert(quick.focus.directNameWidth < 100 and not fixtures[Suite.PreMidnightForeverFramesCompact].payload.focus.threatIndicatorAnchor)
    local window = H.Open(Suite)
    H.Click(window.preMidnight)
    assert(MSUF_ActiveProfile == "Default", "preview changed the active profile")
    local ok, why = Suite.Installer.Apply()
    assert(ok, tostring(why))
    assert(installed ~= setup and MSUF_ActiveProfile == "Modern Raid UI")
    local fitted = assert(fixtures[installed]).payload
    assert(fitted.player.width == quick.player.width and fitted.player.portraitMode == "OFF"
        and fitted.target.width == quick.target.width and fitted.gf_party.anchorToFrame == "MSUF_player",
        "Forever installed a different frame layout than the Modern Raid UI setup card")
    assert(fitted.player.powerBarDetached and fitted.player.detachedPowerBarAnchorToClassPower
        and fitted.player.detachedPowerBarOffsetX == 0 and fitted.bars.detachedPowerBarWidthMode == "cooldown",
        "the player power bar must be centered on class resources, clear of the target")
    assert(fitted.focus.offsetY == quick.focus.offsetY and fitted.focus.threatIndicatorAnchor == "RIGHT"
        and fitted.boss.threatIndicatorAnchor == "RIGHT"
        and fitted.general.castbarFocusOffsetY == 8, "Forever combat text or castbar fit lost")
    local modules = Suite.DB.suite.modules
    CheckTargetPower(fixtures[installed], true)
    CheckAuraBorders(fixtures[installed], modules)
    -- The old offset put the player bar on the target. A preview must expose it too.
    local shifted = Suite.CopyValue(fitted)
    shifted.player.detachedPowerBarOffsetX = 246
    local scene = Suite.InstallerPreviewModel.Build(Suite.DB, shifted, "preMidnight", nil, {width = 1366, height = 768})
    assert(scene.playerPower.x == scene.resource.x + 246, "preview dropped the detached power offset")
    CheckNameplates(Suite.DB)
    CheckCooldownTint(modules)
    local cd = modules.cooldownManager
    local lists, dots = Suite.CDM.Codec.DecodeLists(cd.listsData), Suite.CDM.Codec.DecodeSpells(cd.spellsData)
    assert(not lists.specs[259] and lists.specs[1488].c3[3] == "b200554" and not cd.c3_keepSlots)
    for _, spec in pairs(lists.specs) do
        for _, key in ipairs(spec.c3) do
            assert(dots.e[key].auraUnit == 3 and not dots.e[key].missingGlow, "off-role Forever DoT reminder")
        end
    end
    CheckAuraBorders(fixtures[setup], modules)
    CheckTargetPower(fixtures[setup], true)
    assert(modules.nameplates.enabled and modules.nameplates.enemy and modules.nameplates.enemyQuestMarker,
        "Forever Pre-Midnight must enable the enemy quest marker on install")
    local config = modules.hudVisibility
    assert(config.enabled and config.actionBars and not config.dataTexts and not config.cooldownManager,
        "Forever should dim action bars and leave data texts and the Cooldown Manager at full opacity")
    local appliedSkin = skin.Database.GetProfile("Modern Raid UI")
    assert(appliedSkin.theme.nativeSystemChatColor)
    CheckMenuDataText(Suite, modules, appliedSkin)
    CheckFlightTimer(modules)
    CheckTooltip(modules)
    CheckUpperRightLayout(Suite, Suite.DB, fixtures[installed].payload)
    CheckObjectiveTracker(modules)
    CheckMeterTypography(Suite, modules)
    CheckMinimapInfoRow(Suite, modules.minimap)
    assert(not modules.actionbars.castAnimations and modules.actionbars.procGlow == Suite.ActionBarEnum.PROC_GLOW.BLIZZARD,
        "Forever Pre-Midnight must turn off cast and channel animations while keeping spell alerts")

    local hud, timer, events = nil, nil, {}
    local runtime = { Public = Suite.Public, Install = function(_, module) hud = module end }
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/HUDVisibility.lua"))("MSUF_Suite_QualityOfLife", { NS = Suite, Suite = runtime })
    IsInInstance = function() return false end
    UnitExists = function() return false end
    C_Timer.NewTimer = function(delay, callback)
        assert(delay == 2)
        timer = callback
        return { Cancel = function() timer = nil end }
    end
    hud.config, hud.active = config, true
    hud.context = { Event = function(_, event, callback) events[event] = callback end }
    hud:Enable()
    assert(timer, "the authored HUD delay is missing")
    timer()
    assert(Suite.HUDVisibility.Factor("cooldownManager", false) == 1
        and Suite.HUDVisibility.Factor("dataTexts", false) == 1
        and Suite.HUDVisibility.Factor("actionBars", false) == 0.25, "the idle fade reached an excluded HUD module")
    hud.config = Suite.CopyValue(config)
    hud.config.cooldownManager, hud.config.dataTexts = true, true
    hud:Refresh()
    assert(Suite.HUDVisibility.Factor("cooldownManager", false) == 0.25
        and Suite.HUDVisibility.Factor("dataTexts", false) == 0.25, "the original HUD setting must reproduce the fade")
    hud.config = config
    hud:Refresh()
    events.PLAYER_TARGET_CHANGED(hud, "PLAYER_TARGET_CHANGED")
    assert(Suite.HUDVisibility.Factor("cooldownManager", false) == 1)
    local bundle = "MSUFS3:" .. setup .. "\n" .. Suite.PreMidnightForeverModuleCompact .. "\n" .. Suite.PreMidnightForeverSkinCompact
    local staged = assert(Suite.SuiteProfiles.WorkbenchPrepareBundle(bundle), "the Forever export must go through normal bundle import")
    assert(staged.modules.nameplates.enemyQuestMarker, "Forever bundle import must keep the enemy quest marker enabled")
    CheckFlightTimer(staged.modules)
end
'''


def check_forever_build(root):
    """An authored export with its own UI scale builds into frames without one."""
    frames = literal(root / "MSUF_Suite_Presets/PreMidnightForeverFactory.lua", "Suite.PreMidnightForeverFramesCompact")
    defaults = root / "MSUF_Suite/Core/PreMidnightForeverDefaults.lua"
    module, skin = (literal(defaults, f"Suite.PreMidnightForever{part}Compact") for part in ("Module", "Skin"))
    authored = decode(frames, "MSUF3:")
    for payload in (authored[b"payload"], authored[b"msuf6"][b"payload"]):
        payload[b"general"].update({b"UIScale": {b"Enabled": True, b"Scale": 0.7}, b"globalUiScaleValue": 0.7})
    with TemporaryDirectory() as folder:
        source = Path(folder) / "export.txt"
        source.write_text("MSUFS3:" + "\n".join((encode(authored, "MSUF3:"), module, skin)), encoding="utf-8")
        built = decode(forever_profiles(source, factory_nameplates("ForeverFactory"))[0], "MSUF3:")
    for payload in (built[b"payload"], built[b"msuf6"][b"payload"]):
        general = payload[b"general"]
        assert general[b"UIScale"][b"Enabled"] is False and b"globalUiScaleValue" not in general, "the build kept its author's UI scale"


def main():
    root = Path(sys.argv[1]).resolve()
    check_forever_build(root)
    fixtures = {}
    bundled = [*(root / "MSUF_Suite/Core").glob("*.lua"), *(root / "MSUF_Suite_Presets").glob("*.lua")]
    for path in bundled:
        source = path.read_text(encoding="utf-8-sig")
        for name in re.findall(r"Suite\.(\w+Compact)\s*=", source):
            value = literal(path, "Suite." + name)
            if value.startswith("MSUFM1:MSUF3:"):
                fixtures[value[7:]] = decode(value, "MSUFM1:MSUF3:")
                if name in ("PreMidnightModuleCompact", "PreMidnightForeverModuleCompact"):
                    cd = fixtures[value[7:]][b"profile"][b"suite"][b"modules"][b"cooldownManager"]
                    for key in (b"listsData", b"spellsData"):
                        compact = cd[key].decode()
                        fixtures[compact] = decode(compact, "MSUF3:")
            elif value.startswith("MSKIN1:") and name.startswith("PreMidnight"):
                fixtures["MSUF3:" + value[7:]] = decode(value, "MSKIN1:")
            elif value.startswith("MSUF3:"):
                fixtures[value] = decode(value, "MSUF3:")
    host = Path(os.environ.get("MSUF_SUITE_TEST_HOST", MSUF_70))
    default = literal(default_factory_source(host), "MSUF.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT")
    fixtures[default] = decode(default, "MSUF3:")
    bundled_skin = literal(root / "MSUF_Suite/Core/PreMidnightDefaults.lua", "Suite.PreMidnightSkinCompact")
    profile = decode(bundled_skin, "MSKIN1:")[b"payload"]
    original = decode(literal(root / "MSUF_Suite_Presets/DarkRaidFactory.lua", "Suite.DarkRaidSkinCompact"), "MSKIN1:")[b"payload"]
    assert profile[b"theme"][b"nativeSystemChatColor"] is True
    original[b"theme"][b"nativeSystemChatColor"] = True
    assert profile == original
    forever_skin = literal(root / "MSUF_Suite/Core/PreMidnightForeverDefaults.lua", "Suite.PreMidnightForeverSkinCompact")
    forever_skin_profile = decode(forever_skin, "MSKIN1:")[b"payload"]
    retail_frames = literal(root / "MSUF_Suite_Presets/PreMidnightFactory.lua", "Suite.PreMidnightFramesCompact")
    forever_frames = literal(root / "MSUF_Suite_Presets/PreMidnightForeverFactory.lua", "Suite.PreMidnightForeverFramesCompact")
    source = (CHECK.replace("RETAIL_FRAME_TEXT", lua_literal(retail_frames.encode()), 1)
              .replace("FOREVER_FRAME_TEXT", lua_literal(forever_frames.encode()), 1)
              .replace("FIXTURES", lua_literal(fixtures), 1).replace("BUNDLED_SKIN", lua_literal(bundled_skin), 1)
              .replace("RETAIL_SKIN_PROFILE", lua_literal(profile), 1)
              .replace("FOREVER_SKIN_PROFILE", lua_literal(forever_skin_profile), 1))
    return subprocess.run([LUA, "-", str(root)], input=source, text=True, cwd=root).returncode


if __name__ == "__main__":
    sys.exit(main())
