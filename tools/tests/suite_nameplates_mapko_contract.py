"""The supplied module export is the factory on both clients, including codec fallback."""
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import zlib

import cbor2

root = Path(sys.argv[1])


def text(value):
    if isinstance(value, bytes):
        return value.decode("utf-8")
    if isinstance(value, dict):
        return {text(k): text(v) for k, v in value.items()}
    return value


def decode(value):
    return text(cbor2.loads(zlib.decompress(base64.b64decode(value.rsplit(":", 1)[-1]), -15)))


export = decode((root / "tools/fixtures/nameplates_mapko_export.txt").read_text())
assert export["module"] == "nameplates" and export["revision"] == 17
expected = dict(export["settings"], look=4, barGeometry=2, levelAppearance=1)
# The owner's later Pre-Midnight preset replaced the release-17 default. Compare
# both packaged factories with that independently archived revision-32 settings table
# after the same import migrations used for saved profiles.
accepted = decode((root / "tools/fixtures/nameplates_pre_midnight_rev32.txt").read_text())
factories = {}
for flavor in ("Retail", "Forever"):
    source = (root / f"MSUF_Suite/Core/{flavor}Factory.lua").read_text(encoding="utf-8")
    compact = re.search(flavor + r"FactoryModuleCompact = \[\[(.*?)\]\]", source, re.S)[1]
    factories[flavor] = decode(compact)["profile"]["suite"]["modules"]["nameplates"]


def lua(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, dict):
        return "{" + ",".join(f"[{lua(k)}]={lua(v)}" for k, v in value.items()) + "}"
    return json.dumps(value)


script = """
local root, expected, accepted, factories = %s, %s, %s, %s
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
for _, forever in ipairs({ false, true }) do
    local ns = { Client = { isMainline = true, isForever = forever }, Text = function(v) return v end, AnchorPoints = {}, AnchorLabels = {} }
    for _, file in ipairs({ "SuiteCatalog", "NameplateStyle", "NameplateDecor", "NameplateExtensions", "Catalog/NameplateKindData", "NameplateKinds", "Catalog/Nameplates", "Catalog/NameplateDependencies" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", ns)
    end
    local spec = ns.SuiteCatalog.nameplates
    local flavor = forever and "Forever" or "Retail"
    local full = {}
    securecallfunction = function(fn, ...) return fn(...) end
    C_Timer, SlashCmdList = { After = function() end }, {}
    WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = forever and 2 or 1, 1
    MSUF_NS = { Client = { isForever = forever, isMainline = not forever } }
    support.Load(root, "MSUF_Suite", full, "Core/Suite.lua")
    local profile = { suite = { schema = 1, revision = accepted.revision, modules = { nameplates = full.CopyValue(accepted.settings) } } }
    full.Suite.Normalize(profile)
    local migrated = profile.suite.modules.nameplates
    -- Old exports still contain the retired per-type NPC lists. No other factory setting may disappear.
    local retired = {}
    for _, scope in ipairs({ "enemy", "neutral", "friendlyNpc" }) do
        for _, suffix in ipairs({ "NpcHideList", "NpcDimList", "NpcIconList", "NpcDimOpacity", "TotemIcons", "TotemIconOnly", "TotemList" }) do
            local key = scope .. "Nameplate" .. suffix
            retired[key] = true
            assert(migrated[key] == nil and not full.SuiteCatalog.nameplates.rules[key], flavor .. " kept " .. key)
        end
    end
    for key, value in pairs(factories[flavor]) do
        if not retired[key] then assert(migrated[key] == value, flavor .. " factory differs: " .. key) end
    end
    local bundled = { suite = { schema = 1, revision = full.Suite.MigrationRevision, modules = { nameplates = full.CopyValue(factories[flavor]) } } }
    full.Suite.Normalize(bundled)
    -- Normalization preserves unknown fields of current-revision imports. They are no longer active rules.
    for key in pairs(retired) do
        assert(bundled.suite.modules.nameplates[key] == factories[flavor][key], flavor .. " modified legacy data: " .. key)
    end
    for key in pairs(full.SuiteCatalog.nameplates.rules) do
        assert(migrated[key] == bundled.suite.modules.nameplates[key], flavor .. " factory lost: " .. key)
    end
    -- Settings added after export revision 17 keep Blizzard's behaviour by
    -- default (the other-tank color follows tank mode, which stays off).
    assert(full.SuiteCatalog.nameplates.rules.nameplatePersonalEnabled.default == true)
    local newer = { neutralNameColor = "ffffff", neutralNameColorEnabled = false, enemyCastHeight = 0, enemyCastIconSize = 0, enemyCastTimeFormat = 1,
        enemyMirrorHeader = false, plateShowAll = 1, plateStackEnemy = 1, plateStackFriendly = 1, plateEnemyMinions = 1,
        plateEnemyMinus = 1, plateFriendlyMinions = 1, plateOffscreen = 1, plateSimpleMinion = 1,
        plateSimpleMinus = 1, plateSimpleFriendlyPlayer = 1, plateSimpleFriendlyNpc = 1,
        selectionBorder = 1, selectionTargetColor = "ffffff", selectionFocusColor = "ff66ff",
        selectionDim = 1, selectionDimPercent = 50, enemyOtherTankEnabled = true, enemyOtherTankColor = "3fc77a",
        plateEnemies = 1, plateFriendlyPlayers = 1, plateEnemyPets = 1, plateEnemyGuardians = 1,
        plateEnemyTotems = 1, plateFriendlyPets = 1, plateFriendlyGuardians = 1, plateFriendlyTotems = 1,
        plateMaxDistanceMode = 1, plateMaxDistance = 60, plateOccludedMode = 1, plateOccludedPercent = 40,
        plateFadeDistance = 1, plateShrinkDistance = 1, plateSpacingMode = 1, plateOverlapV = 110, plateOverlapH = 80,
        plateMotionSpeed = 1, plateInsetMode = 1, plateTopInset = 8, plateBottomInset = 10, plateClampTarget = 1 }
    for key, default in pairs({ enemyPowerEnabled = false, enemyPowerSmooth = true, enemyPowerWidth = 0,
        enemyPowerHeight = 4, enemyPowerOffsetX = 0, enemyPowerOffsetY = 0, enemyPowerColor = "337be6",
        enemyPowerByType = true, enemyPowerBackgroundColor = "10151d", enemyPowerBackgroundAlpha = 80 }) do
        newer[key] = default
        for _, preset in pairs(spec.look.presets) do
            assert(preset[key] == nil, "a look overrides saved enemy power: " .. key)
        end
    end
    for _, text in ipairs({ "enemyName", "enemyHealthText", "friendlyName", "friendlyHealthText", "enemyPowerText" }) do
        newer[text .. "Visible"] = text ~= "enemyPowerText"
        newer[text .. "Mouseover"] = false
        newer[text .. "FadeIn"], newer[text .. "FadeOut"] = 0.35, 0.35
    end
    newer.enemyNameRelativeAnchor, newer.friendlyNameRelativeAnchor = 1, 1
    newer.friendlyHealthTextSize, newer.enemyPowerTextSize, newer.enemyPowerTextMode = 0, 10, 1
    newer.enemyPowerTextAnchor, newer.enemyPowerTextColor = 5, "ffffff"
    newer.enemyPowerTextOffsetX, newer.enemyPowerTextOffsetY = 0, 0
    newer.auraDebuffPadding = -1 -- Leave the imported game spacing intact.
    for _, key in ipairs({ "enemySkinEnabled", "neutralSkinEnabled", "friendlySkinEnabled", "friendlyNpcSkinEnabled" }) do
        newer[key] = true
        for _, preset in pairs(spec.look.presets) do
            assert(preset[key] == nil, "a look overrides the per-type skin switch: " .. key)
        end
    end
    newer.enemyPowerChunked, newer.enemyPowerEmbed, newer.enemyPowerDetached, newer.enemyPowerBorder = false, false, false, false
    newer.enemyPowerSource, newer.enemyPowerDetachedWidth, newer.enemyPowerDetachedHeight, newer.enemyPowerDetachedLayer = 1, 0, 6, 6
    newer.enemyPowerBorderSize, newer.enemyPowerBorderColor, newer.enemyPowerLossColor = 1, "000000", "ffffff"
    newer.targetScaleEnabled, newer.targetScalePercent = false, 120
    newer.enemyTargetPrimaryOffsetX, newer.enemyTargetPrimaryOffsetY = 0, 0
    newer.enemyTargetMirrorOffsetX, newer.enemyTargetMirrorOffsetY = 0, 0
    newer.hideHealthBarBorders = false
    newer.nameplateAbsorbMode, newer.nameplateHealAbsorbMode = 1, 1
    newer.nameFormattingEnabled, newer.nameTextUseCustomSettings = false, false
    newer.enemyHealthTextSizeOverride = 0
    -- The optional health rule is off even on an old import and never selects a different look.
    for suffix, default in pairs({ BaseFillEnabled = false, BaseFillColor = "ffff00", AggroFillEnabled = false,
        AggroFillColor = "ff0000", AggroPulse = false, HealthColorPriority = false, HealthColorOrder = "1234" }) do
        newer["enemy" .. suffix] = default
        for _, scope in ipairs({ "enemy", "neutral" }) do
            local key = scope .. suffix
            assert(migrated[key] == default and full.SuiteCatalog.nameplates.rules[key].default == default,
                flavor .. " changed health rule default: " .. key)
            assert(not full.SuiteCatalog.nameplates.look.visualKeys[key], "a health override changes the look: " .. key)
        end
    end
    for _, side in ipairs({ "enemy", "friendly" }) do
        newer[side .. "RaidIconSize"], newer[side .. "LevelAnchor"], newer[side .. "LevelElite"] = 22, 1, false
        if side == "friendly" then newer.friendlyRaidIcon = true end
        for _, item in ipairs(ns.NameplateStyle.Status) do
            if ns.NameplateStyle.StatusSupported(item, side) then
                local key = side .. item.key
                newer[key], newer[key .. "Size"], newer[key .. "Layer"] = false, item.sample and 11 or 16, 5
                newer[key .. "Anchor"], newer[key .. "OffsetX"], newer[key .. "OffsetY"] = item.anchor or 2, item.x or 0, item.y or 9
                if item.sample then newer[key .. "Color"] = "ffffff" end
            end
        end
        newer[side .. "CastWidthDelta"] = 0
        newer[side .. "CastWidthMode"], newer[side .. "CastManualWidth"], newer[side .. "CastTimeSize"] = 1, 160, 0
        newer[side .. "CastIconZoom"], newer[side .. "CastIconBorderSize"] = 100, 1
        newer[side .. "CastIconBorder"], newer[side .. "CastIconBorderColor"] = false, "000000"
        newer[side .. "NameSizeOverride"], newer[side .. "CastSizeOverride"] = 0, 0
        if forever then newer[side .. "NativeBorderEnabled"] = true end
        for suffix, default in pairs({ NameFormat = 2, NameMaxChars = 12, NameClipSide = 1,
            NameNoEllipsis = false, NameColorEnabled = false, NameColor = "ffffff" }) do
            newer[side .. suffix] = default
        end
    end
    -- Revision 17 predates these markers. Keep its proportions and opacity, and leave the extra symbols off.
    newer.enemyTargetLockRatio, newer.enemyTargetHeight, newer.enemyTargetGap = true, 16, 3
    newer.enemyTargetOutline, newer.enemyTargetOutlineColor, newer.enemyTargetOpacity = false, "000000", 100
    newer.healthChange, newer.enemyTargetLockPulse = 1, false
    newer.enemyFocusMarkerStyle, newer.enemyFocusMarkerDirection = 1, 1
    newer.mouseoverMarkerStyle, newer.mouseoverMarkerPosition, newer.mouseoverMarkerSize = 1, 1, 14
    newer.mouseoverMarkerColor, newer.mouseoverExcludeTarget = "ffffff", false
    -- Older profiles keep their shared border width, original wash and no extra texture or glow.
    for suffix, default in pairs({ BorderSize = 0, BorderHideTarget = false, HighlightAlpha = 25,
        MarkerEnabled = false, TextureEnabled = false, Texture = "", TextureColor = "ffffff", TextureAlpha = 35,
        Glow = false, GlowColor = "ffffff", GlowAlpha = 25, GlowSize = 4, GlowStyle = 1,
        GlowLines = 8, GlowThickness = 2, GlowSpeed = 100 }) do
        newer["mouseover" .. suffix] = default
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            local key = scope .. "Mouseover" .. suffix
            assert(migrated[key] == default and full.SuiteCatalog.nameplates.rules[key].default == default,
                flavor .. " changed mouseover default: " .. key)
        end
    end
    for suffix, default in pairs({ GlowStyle = 1, GlowLines = 8, GlowThickness = 2, GlowSpeed = 100 }) do
        for _, side in ipairs({ "enemy", "friendly" }) do newer[side .. suffix] = default end
        for _, scope in ipairs(full.NameplateKinds.List) do
            local key = scope .. suffix
            assert(migrated[key] == default and full.SuiteCatalog.nameplates.rules[key].default == default,
                flavor .. " changed frame glow default: " .. key)
        end
    end
    local prior = { enemyMouseoverTexture = "Smooth", neutralMouseoverTexture = "", friendlyMouseoverTexture = "Solid",
        friendlyMouseoverTextureEnabled = false, friendlyNpcMouseoverTextureEnabled = true,
        enemyMouseoverMarkerStyle = 4, neutralMouseoverMarkerStyle = 1, friendlyMouseoverMarkerStyle = 3,
        friendlyMouseoverMarkerEnabled = false, friendlyNpcMouseoverMarkerEnabled = true,
        enemyHoverPatternTexture = "Smooth", neutralHoverPatternTexture = "", friendlyHoverPatternTexture = "Solid",
        friendlyHoverPatternEnabled = false, friendlyNpcHoverPatternEnabled = true }
    local previous = { suite = { schema = 1, revision = full.Suite.MigrationRevision, modules = { nameplates = prior } } }
    full.Suite.Normalize(previous)
    full.Suite.Normalize(previous)
    assert(prior.enemyMouseoverTextureEnabled and not prior.neutralMouseoverTextureEnabled
        and not prior.friendlyMouseoverTextureEnabled and prior.friendlyMouseoverTexture == "Solid"
        and prior.friendlyNpcMouseoverTextureEnabled, flavor .. " failed to preserve independent mouseover texture choices")
    assert(prior.enemyMouseoverMarkerEnabled and not prior.neutralMouseoverMarkerEnabled
        and not prior.friendlyMouseoverMarkerEnabled and prior.friendlyMouseoverMarkerStyle == 3
        and prior.friendlyNpcMouseoverMarkerEnabled, flavor .. " changed the marker switches on reload")
    assert(prior.enemyHoverPatternEnabled and not prior.neutralHoverPatternEnabled and not prior.friendlyHoverPatternEnabled
        and prior.friendlyHoverPatternTexture == "Solid" and prior.friendlyNpcHoverPatternEnabled,
        flavor .. " changed the pattern switches on reload")
    newer.enemyCastImportantMarker, newer.enemyCastImportantMarkerColor = 1, "ffbc32"
    newer.enemyCastImportantMarkerSize, newer.enemyCastImportantMarkerPosition = 14, 1
    newer.enemyCastOnYouMarker, newer.enemyCastOnYouMarkerColor = 1, "ff4738"
    newer.enemyCastOnYouMarkerSize, newer.enemyCastOnYouMarkerPosition = 14, 2
    for key, value in pairs(newer) do
        assert(expected[key] == nil, "the export already holds " .. key)
        assert(spec.rules[key] and spec.rules[key].default == value, "newer setting default changed: " .. key)
    end
    for _, side in ipairs({ "enemy", "friendly" }) do
        for key, value in pairs({ BorderStyle = 1, ShadowEnabled = false, GlowMode = 1,
            GlowColor = "ffffff", GlowEnabled = false, TextureEnabled = false, EffectSize = 4, OuterFrame = false, OuterFrameSize = 1,
            OuterFrameColor = "000000", FillTexture = 1 }) do newer[side .. key] = value end
    end
    -- Text and castbar options introduced after the archived export.
    newer.castOutlineSize, newer.castOutlineColor = 1, ""
    for _, side in ipairs({ "enemy", "friendly" }) do
        for _, suffix in ipairs({ "NameStyleOverride", "NameShorteningOverride", "HealthTextStyleOverride", "CastStyleOverride" }) do
            newer[side .. suffix] = false
        end
        newer[side .. "HealthTextFont"] = ""
        for _, suffix in ipairs({ "Text", "CastText" }) do
            local key = side .. suffix
            newer[key .. "Rendering"], newer[key .. "ShadowOpacity"], newer[key .. "ShadowDistance"] = 4, 100, 1
        end
        for _, suffix in ipairs({ "HealthText", "LevelText", "CastText", "CastTime", "CastTarget" }) do
            local key = side .. suffix .. "Color"
            newer[key], newer[key .. "Enabled"] = "ffffff", false
        end
    end
    for _, key in ipairs({ "enemyHealthText", "friendlyHealthText", "enemyPowerText" }) do
        newer[key .. "Rendering"], newer[key .. "Outline"], newer[key .. "Shadow"] = 1, 2, false
        newer[key .. "ShadowOpacity"], newer[key .. "ShadowDistance"] = 100, 1
    end
    newer.enemyThresholdEnabled, newer.enemyThresholdPercent, newer.enemyThresholdColor = false, 20, "ffffff"
    newer.enemyFocusMarker, newer.enemyFocusMarkerSize, newer.enemyFocusMarkerColor = false, 12, "ff66ff"
    newer.enemyFocusMarkerX, newer.enemyFocusMarkerY = -56, 0
    -- Nameplate looks: the mouseover highlight, the level color, the threshold
    -- line width and the friendly cast sizes start on today's look.
    local looks = { plateSize = 1, friendlyCastHeight = 0, friendlyCastIconSize = 0, friendlyCastTimeFormat = 1,
        mouseoverHighlight = false, mouseoverHighlightColor = "ffffff", enemyLevelColor = false, enemyThresholdWidth = 1,
        enemyOutlineMode = 1, friendlyOutlineMode = 1, highlightTarget = false, hideTargetBorder = false, highlightFocus = false,
        highlightAggro = false, highlightAggroOverride = false, highlightMouseover = false, highlightBorderSize = 2,
        highlightPriority = false, highlightOrder = "1234", castTargetHighlightStyle = 1,
        highlightAggroColor = "ff5252", highlightMouseoverColor = "ffffff" }
    for key, value in pairs(looks) do
        assert(expected[key] == nil and spec.rules[key] and spec.rules[key].default == value, "look setting default changed: " .. key)
        newer[key] = value
    end
    for key, rule in pairs(spec.rules) do
        if key == "healthChange" then
            assert(rule.section == "nativeTextures" and rule.default == 1, "health trails must opt in")
        elseif rule.section == "nativeTextures" then
            assert(rule.default == "", "a native texture override must be opt-in")
        elseif key == "friendlyNPCs" then
            assert(expected[key] == 1 and rule.default == 5, "new profiles use names, imports retain Blizzard choice")
        elseif not key:match("^auraColors") and newer[key] == nil then
            assert(rule.default == expected[key], "Mapko catalog default differs from export: " .. key)
        end
        if key == "auraColorsEnabled" then assert(rule.default == false) end
    end
    assert(spec.rules.look.choices[1] == "Candies" and spec.rules.look.choices[4] == "Mapko")
    local old = spec.look.presets[1]
    assert(old.barGeometry == 2 and old.enemyHealthWidthDelta == -17 and old.enemyHealthHeightDelta == 1)
    assert(old.enemyNameFont:find("Expressway Regular.ttf", 1, true) and old.enemyNameFont == old.enemyCastFont
        and old.friendlyNameFont:find("Expressway Regular.ttf", 1, true))
    assert(old.enemyLevelEnabled == forever and spec.look.presets[4].enemyLevelEnabled == false)
    assert(old.enemyNameVisible and old.enemyHealthTextVisible and not old.enemyHealthTextMouseover,
        "Candies leaves the previous name and HP text visibility in place")
    assert(old.enemyCastWidthMode == 2 and old.enemyCastTimeSize == 0 and old.enemyCastHeight == 10 and not old.enemyCastIconBorder,
        "Candies leaves the previous castbar presentation in place")
    assert(old.nativeHealthFillTexture == "Solid" and old.nativeFocusHealthFillTexture == ""
        and old.nativeCastBackgroundTexture == "Solid" and old.enemyOutlineMode == 3 and not old.hideHealthBarBorders,
        "Candies leaves the previous textures and outline in place")
    assert(old.highlightTarget and old.highlightFocus and old.selectionTargetColor == "ffffff"
        and old.selectionFocusColor == "00fff5" and old.enemyBorderSize == 1 and old.enemyBackdropAlpha == 50)
    -- Send the original revision through the full import preparation before checking the per-type repair.
    local function ImportedPlate(settings)
        local profile = { suite = { schema = 1, revision = 17, modules = { nameplates = settings } } }
        full.Suite.Normalize(profile)
        return profile.suite.modules.nameplates
    end
    local incoming = full.CopyValue(expected)
    incoming.look, incoming.barGeometry, incoming.levelAppearance = 3, nil, nil
    local portable = ImportedPlate(full.CopyValue(incoming))
    for _, scope in ipairs(full.NameplateKinds.List) do
        local key = scope .. "HideTargetBorder"
        assert(portable[key] == false and migrated[key] == false, flavor .. " legacy import hid the target border: " .. key)
    end
    assert(portable.enemyBarGeometry == 2, "original Mapko string lost its portable dimensions")
    incoming.enemyCastTimeOffsetX = 52
    local changed = ImportedPlate(incoming)
    assert(changed.enemyBarGeometry == 1, "unrelated old custom profile changed its base")
    for _, choice in ipairs({ 1, 2, 3, 4 }) do
        local plates = ImportedPlate({ look = choice, enemyHealthWidthDelta = 51 })
        assert(plates.enemyBarGeometry == (choice == 4 and 2 or 1))
        assert(plates.enemyHealthWidthDelta == 51)
        plates.enemyBarGeometry = 2
        full.NameplateStyle.RepairGeometry({ nameplates = plates })
        assert(plates.enemyBarGeometry == 2, "saved portable basis lost on next normalization")
    end
    local fresh = { nameplates = {} }
    full.NameplateStyle.RepairGeometry(fresh)
    assert(not next(fresh.nameplates), "repair replaced new factory default")
end
""" % (lua(str(root)), lua(expected), lua(accepted), lua(factories))
runtime = os.environ.get("MSUF_LUA51", r"C:\Users\Marco\AppData\Local\Temp\msuf-lua51\portable\lua.exe")
with tempfile.TemporaryDirectory(prefix="suite-mapko-") as directory:
    path = Path(directory) / "test.lua"
    path.write_text(script, encoding="utf-8")
    subprocess.run([runtime, str(path)], check=True)
print("Mapko: supplied export, both bundled factories, catalog defaults and legacy sizing passed")
