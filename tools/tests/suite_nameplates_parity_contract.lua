local root = assert(arg[1])
local NS = { Client = { isForever = false, isMainline = true }, Text = function(value) return value end }
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Nameplates.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateDependencies.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("MSUF_Suite", NS)
dofile(root .. "/tools/tests/suite_test_support.lua").NameplateKinds(root, NS)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateAuras.lua"))("MSUF_Suite", NS)
local spec = assert(NS.SuiteCatalog.nameplates)
local forever = { Client = { isForever = true, isMainline = true }, Text = NS.Text }
assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", forever)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateStyle.lua"))("MSUF_Suite", forever)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateDecor.lua"))("MSUF_Suite", forever)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/Nameplates.lua"))("MSUF_Suite", forever)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateDependencies.lua"))("MSUF_Suite", forever)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraDisplay.lua"))("MSUF_Suite", forever)
dofile(root .. "/tools/tests/suite_test_support.lua").NameplateKinds(root, forever)
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateAuras.lua"))("MSUF_Suite", forever)
assert(forever.SuiteCatalog.nameplates.look.presets[1].enemyLevelEnabled == true
    and forever.SuiteCatalog.nameplates.look.presets[1].friendlyLevelEnabled == false,
    "Forever Jundies should show enemy levels without forcing friendly levels")
NS.Public = function(value) return value ~= "secret" end
local nativeValue = "0.00"
C_CVar = { GetCVar = function() return nativeValue end }
assert(NS.NameplateStyle.NativeToggle("SoftTargetNameplateSize", false) == false)
nativeValue = "1.25"
assert(NS.NameplateStyle.NativeToggle("SoftTargetNameplateSize", false) == true)
nativeValue = "secret"
assert(NS.NameplateStyle.NativeToggle("SoftTargetNameplateSize", false) == false)
-- Removed on request: native cast appearance cannot be reenabled by a preset
-- or offered through the menu/import schema. Cast text and dragging remain.
-- 2026-10-29 (owner, again): no bar, backdrop or castbar textures and no
-- Suite cast colors under any key either; MSUF's interrupt-ready colors stay.
local RETIRED = { "enemyCastSkin", "enemyCastFollowMSUF", "enemyCastTexture", "enemyCastBorderSize",
    "enemyCastBackdropAlpha", "enemyCastFillAlpha", "enemyCastBorderColor", "enemyCastBackdropColor", "enemyCastFillColor",
    "enemyHealthTexture", "enemyFocusHealthTexture", "friendlyHealthTexture", "friendlyFocusHealthTexture",
    "enemyBarTexture", "friendlyBarTexture", "enemyBackdropTexture", "friendlyBackdropTexture",
    "enemyCastBarTexture", "friendlyCastBarTexture", "enemyCastColors", "enemyCastStandardColor",
    "enemyCastChannelColor", "enemyCastLockedColor", "enemyCastImportantColor", "enemyCastOnYouColor",
    "enemyCastInterruptedColor" }
local pages = {}
for _, name in ipairs({ "Nameplates", "NameplatesPreview", "NameplatesPreviewDecor" }) do
    local file = assert(io.open(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", name) .. ".lua", "rb"))
    pages[name] = file:read("*a")
    file:close()
end
for _, key in ipairs(RETIRED) do
    assert(not spec.rules[key], "retired cast appearance control remains: " .. key)
    for _, preset in pairs(spec.look.presets) do assert(preset[key] == nil, "preset restores retired cast appearance: " .. key) end
    for name, source in pairs(pages) do
        assert(not source:find('"' .. key .. '"', 1, true), name .. " still offers retired " .. key)
    end
end
-- Only the shared Bars/Castbar settings may replace the native textures.
local nativeTextures = { nativeHealthFillTexture = true, nativeHealthBackgroundTexture = true,
    nativeFocusHealthFillTexture = true,
    nativeCastFillTexture = true, nativeCastBackgroundTexture = true }
for key, rule in pairs(spec.rules) do
    if rule.texture then assert(nativeTextures[key] and rule.default == "", "unexpected nameplate texture: " .. key) end
end
assert(not NS.NameplateStyle.Decor.Media and not NS.NameplateStyle.Tint, "a nameplate texture path returned to the painter")
local fixture = dofile(root .. "/tools/fixtures/nameplates_eqol_features.lua")
local count = 0
for feature, keys in pairs(fixture) do
    count = count + 1
    for _, key in ipairs(keys) do
        assert(spec.rules[key], feature .. " has no Suite setting: " .. key)
        assert(spec.rules[key].section, key .. " has no options section")
        assert(forever.SuiteCatalog.nameplates.rules[key], feature .. " has no Forever setting: " .. key)
    end
end
assert(count == 49, "EQoL coverage must retain the requested controls except retired health textures")

-- Only the explicitly selected look gets the Plater palette.
local candiesColors = { enemyCasterColor = "00d1ff", enemyNeutralColor = "ffcb35", enemyTappedColor = "777777",
    enemyFocusColor = "0dd19e", enemyTankModeColor = "be301d", enemyOtherTankColor = "8080ff" }
local function Default(key, expected)
    assert(spec.rules[key].default == expected, key .. " diverged from the confirmed Platynator DEFAULT")
    for _, catalog in ipairs({ spec, forever.SuiteCatalog.nameplates }) do
        assert(catalog.look.presets[1][key] == (candiesColors[key] or expected), key .. " Candies reset diverged")
    end
end
for key, value in pairs({
    enemyMeleeColor = "be301d", enemyCasterColor = "00bfff", enemyMinibossColor = "9370db",
    enemyBossColor = "ff00ff", enemyTappedColor = "6e6e6e", enemyQuestColor = "ff7e00",
    enemyNeutralColor = "e5db00", enemyTrivialColor = "be301d",
    enemyThreatLostColor = "dd6f00", enemyThreatWarningColor = "ffe93a",
    enemyFocusColor = "ff00ff", enemyTankModeColor = "26d9ff", enemyOtherTankColor = "3fc77a",
    enemyNeutralEnabled = true, enemyTrivialEnabled = true, enemyBorderSize = 1,
    enemyBorderEnabled = true, enemyBackdropEnabled = true,
    friendlyBorderEnabled = true, friendlyBackdropEnabled = true,
    enemyBackdropAlpha = 50, enemyCastEnabled = 2, enemyTextMode = 4,
    enemyTextOutline = 4, enemyCastOutline = 4, enemyTextShadow = false, friendlyTextShadow = true,
    enemyQuestMarker = true, enemyQuestMarkerAnchor = 5, enemyQuestOffsetX = -14, enemyQuestOffsetY = 0,
    enemyNpcAuraMode = 1, enemyPlayerAuraMode = 1, friendlyPlayerAuraMode = 1,
    threatSignalMode = 1, softTargetIconGate = 1,
    threatFlashColorEnabled = false, threatFlashColor = "ffff00",
    threatHighlightColorEnabled = false, threatHighlightColor = "ffe93a",
}) do Default(key, value) end
assert(NS.NameplateStyle.FontFlags(4) == "OUTLINE,SLUG")
assert(#spec.rules.enemyTargetStyle.choices == 15 and #spec.rules.enemyEliteMarkerAnchor.choices == 10)
assert(#NS.NameplateStyle.TargetAtlases == 8)
assert(NS.NameplateStyle.TargetAtlases[8][1] == "pvptalents-selectedarrow")
assert(spec.rules.enemyEliteMarkerSize.max == 48 and spec.rules.enemyCastSize.max == 32)
assert(not spec.rules.levelAppearance and not spec.look.presets[1].levelAppearance,
    "Retail's working Jundies level controls changed")
assert(forever.SuiteCatalog.nameplates.rules.levelAppearance.default == 1
    and forever.SuiteCatalog.nameplates.look.presets[1].levelAppearance == 1
    and forever.SuiteCatalog.nameplates.look.presets[2].levelAppearance == 2,
    "Forever Jundies number and optional Blizzard badge lost their look defaults")
for _, side in ipairs({ "enemy", "friendly" }) do
    assert(spec.rules[side .. "LevelEnabled"].default == false,
        side .. " Retail level visibility changed")
    assert(spec.rules[side .. "LevelOffsetX"] and spec.rules[side .. "LevelOffsetY"],
        side .. " level needs the same movable position in preview and runtime")
end
for _, catalog in ipairs({ spec, forever.SuiteCatalog.nameplates }) do
    for _, key in ipairs({ "enemyHealthWidthDelta", "enemyHealthHeightDelta",
        "friendlyHealthWidthDelta", "friendlyHealthHeightDelta" }) do
        assert(catalog.rules[key].default == 0 and catalog.look.presets[2][key] == 0,
            key .. " must preserve the default and Blizzard dimensions")
    end
    local candies = catalog.look.presets[1]
    assert(206 + candies.enemyHealthWidthDelta == 189 and 20 + candies.enemyHealthHeightDelta == 21
        and candies.enemyCastHeight == 10 and candies.enemyCastWidthMode == 2,
        "Candies must use the scaled Plater health and castbar dimensions")
    assert(catalog.rules.enemyLevelSize.default == 0 and catalog.rules.friendlyLevelSize.default == 0,
        "Jundies level sizing changed the native default")
end
for _, key in ipairs({ "enemyBorderEnabled", "enemyBackdropEnabled",
    "friendlyBorderEnabled", "friendlyBackdropEnabled" }) do
    assert(spec.look.presets[2][key] == false,
        key .. " leaves an MSUF skin layer active in Blizzard look")
end
for key, rule in pairs(spec.rules) do
    if key:match("Offset[XY]$") then
        assert(rule.min == -2048 and rule.max == 2048,
            key .. " constrains preview drag before the element leaves the screen")
    end
end

-- The concrete runtime test covers behavior. Keep engine ownership and the
-- no-polling constraint visible here when adding new files to the addon.
for _, name in ipairs({ "Skin", "Layout", "Roles", "Text", "Power", "Threat" }) do
    local file = assert(io.open(root .. "/MSUF_Suite_Nameplates/" .. name .. ".lua", "rb"))
    local source = file:read("*a"); file:close()
    for _, forbidden in ipairs({ '"OnUpdate"', "NewTicker", '"UNIT_HEALTH"', '"COMBAT_LOG_EVENT_UNFILTERED"',
        "CompactUnitFrame_SetUpFrame(", "CompactUnitFrame_UpdateAll(", "CompactUnitFrame_SetUnit(",
        "UnitHealth(", "UnitHealthMax(", "UnitCastingInfo(" }) do
        assert(not source:find(forbidden, 1, true), name .. " bypasses Blizzard ownership: " .. forbidden)
    end
end
print("Suite nameplate coverage: 45 EQoL setting groups + 4 other controls, Jundies defaults and ownership passed")
