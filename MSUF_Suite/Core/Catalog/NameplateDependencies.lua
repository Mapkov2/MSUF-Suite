local _, NS = ...
local spec, roles = NS.SuiteCatalog.nameplates, NS.NameplateStyle.Roles

local rules, CUSTOM = spec.rules, { [2] = true }
NS.NameplateStyle.Decor.MarkerChoices(rules)
local function Requires(keys, choiceKey, values)
    local req = { key = choiceKey, values = values or CUSTOM }
    for _, key in ipairs(keys) do rules[key].requiresChoice = req end
end
local function EnabledBy(keys, enableKey)
    for _, key in ipairs(keys) do rules[key].enableKey = enableKey end
end
Requires({ "castOutlineSize", "castOutlineColor" }, "enemyCastEnabled", { [1] = true, [2] = true })
-- Per side: { switch suffix, dependent suffixes }. The keys are built here
-- and assigned directly (the locale tool's catalog enableKey rule).
local SIDE_SWITCHES = {
    { "TextEnabled", "CustomFont", "TextShadow", "NameSize", "TextOutline" },
    { "CustomFont", "NameFont" },
    { "LevelEnabled", "LevelSize", "LevelAnchor", "LevelElite" },
    { "RaidIcon", "RaidIconSize", "RaidIconOffsetX", "RaidIconOffsetY" },
    { "OuterFrame", "OuterFrameSize", "OuterFrameColor" },
    { "GlowEnabled", "GlowMode", "GlowColor" },
    { "BackdropEnabled", "BackdropColor", "BackdropAlpha" },
    { "EliteMarker", "EliteMarkerAnchor", "EliteMarkerSize" },
    { "QuestMarker", "QuestMarkerAnchor", "QuestMarkerSize" },
    { "CastTextEnabled", "CastCustomFont", "CastTextShadow", "CastSize", "CastOutline" },
    { "CastCustomFont", "CastFont" },
    { "CastTimeEnabled", "CastTimeFormat" },
}
for _, side in ipairs({ "enemy", "friendly" }) do
    for _, switch in ipairs(SIDE_SWITCHES) do
        for i = 2, #switch do rules[side .. switch[i]].enableKey = side .. switch[1] end
    end
    for _, prefix in ipairs({ side, side .. "Cast" }) do
        Requires({ prefix .. "TextShadow", prefix .. "TextShadowOpacity", prefix .. "TextShadowDistance" },
            prefix .. "TextRendering", { [1] = true, [2] = true, [4] = true })
    end
    if NS.Client.isForever then
        Requires({ side .. "LevelSize", side .. "LevelAnchor", side .. "LevelElite" }, "levelAppearance", { [1] = true })
    end
    -- Hidden castbars show no text or time (CastTime.Paint).
    Requires({ side .. "CastTextEnabled", side .. "CastTimeEnabled" }, "enemyCastEnabled", { [1] = true, [2] = true })
    local castDimensions = { side .. "CastWidthDelta", side .. "CastHeight", side .. "CastIconSize" }
    Requires(castDimensions, "enemyCastEnabled", { [1] = true, [2] = true })
    EnabledBy(castDimensions, side)
end
EnabledBy({ "enemyHealthTextSize" }, "enemyTextEnabled")
EnabledBy({ "enemyLevelColor" }, "enemyLevelEnabled")
if NS.Client.isForever then Requires({ "enemyLevelColor" }, "levelAppearance", { [1] = true }) end
EnabledBy({ "mouseoverHighlightColor", "mouseoverHighlightAlpha" }, "mouseoverHighlight")
EnabledBy({ "mouseoverTexture", "mouseoverTextureColor", "mouseoverTextureAlpha" }, "mouseoverTextureEnabled")
EnabledBy({ "mouseoverGlowColor", "mouseoverGlowSize", "mouseoverGlowAlpha" }, "mouseoverGlow")
-- Soft glow precedes the CDM styles. Only Pixel and Autocast draw moving lines.
for _, key in ipairs({ "enemyGlow", "friendlyGlow", "mouseoverGlow" }) do
    local toggle = key == "mouseoverGlow" and key or key .. "Enabled"
    rules[key .. "Style"].enableKey = toggle
    local lines = { key .. "Lines", key .. "Thickness", key .. "Speed" }
    EnabledBy(lines, toggle)
    Requires(lines, key .. "Style", { [6] = true, [7] = true })
end
EnabledBy({ "mouseoverMarkerStyle", "mouseoverMarkerPosition", "mouseoverMarkerSize", "mouseoverMarkerColor",
    "mouseoverExcludeTarget" }, "mouseoverMarkerEnabled")
EnabledBy({ "mouseoverBorderSize", "mouseoverBorderHideTarget" }, "highlightMouseover")
for _, key in ipairs({ "enemyCastImportantMarker", "enemyCastOnYouMarker" }) do
    Requires({ key .. "Color", key .. "Size", key .. "Position" }, key, { [2] = true, [3] = true, [4] = true })
end
EnabledBy({ "enemyTargetHideFriendly", "enemyTargetLockPulse", "enemyTargetStyle", "enemyTargetLayout", "enemyTargetAnchor",
    "enemyTargetDirection", "enemyTargetMarkerSize", "enemyTargetColor", "enemyTargetLockRatio",
    "enemyTargetHeight", "enemyTargetGap", "enemyTargetOutline", "enemyTargetOpacity" }, "enemyTargetMarker")
rules.enemyTargetHeight.disabledBy = "enemyTargetLockRatio"
EnabledBy({ "enemyTargetOutlineColor" }, "enemyTargetOutline")
EnabledBy({ "enemyColorsInDungeons", "enemyColorsOutside", "enemyQuestColors", "enemyTankMode" }, "enemyRoleColors")
for _, role in ipairs(roles) do
    local switch = role.key == "TankMode" and "enemyTankMode" or "enemy" .. role.key .. "Enabled"
    if role.key ~= "TankMode" then
        rules[switch].enableKey = role.key == "OtherTank" and "enemyTankMode" or "enemyRoleColors"
    end
    rules["enemy" .. role.key .. "Color"].enableKey = switch
end
Requires({ "auraScalePercent" }, "auraScaleMode")
Requires({ "enemyCastDisplay" }, "enemyCastEnabled", { [1] = true, [2] = true })
EnabledBy({ "threatFlashColor" }, "threatFlashColorEnabled")
EnabledBy({ "threatHighlightColor" }, "threatHighlightColorEnabled")
EnabledBy({ "highlightMouseoverColor" }, "highlightMouseover")
Requires({ "selectionDimPercent" }, "selectionDim")
Requires({ "plateMaxDistance" }, "plateMaxDistanceMode")
Requires({ "plateOccludedPercent" }, "plateOccludedMode")
Requires({ "plateOverlapV", "plateOverlapH" }, "plateSpacingMode")
Requires({ "plateTopInset", "plateBottomInset" }, "plateInsetMode")
local function GatePowerRules()
    local enemyPowerOptions = {}
    for key, rule in pairs(spec.rules) do
        if rule.section == "enemyPower" and key ~= "enemyPowerEnabled" then enemyPowerOptions[#enemyPowerOptions + 1] = key end
    end
    local skinLooks = { [1] = true, [3] = true, [4] = true }
    EnabledBy({ "enemyPowerEnabled" }, "enemy")
    EnabledBy(enemyPowerOptions, "enemyPowerEnabled")
    Requires({ "enemyPowerEnabled" }, "look", skinLooks)
    Requires(enemyPowerOptions, "look", skinLooks)
    EnabledBy({ "enemyPowerDetachedWidth", "enemyPowerDetachedHeight", "enemyPowerDetachedLayer" }, "enemyPowerDetached")
    EnabledBy({ "enemyPowerBorderSize", "enemyPowerBorderColor" }, "enemyPowerBorder")
    EnabledBy({ "enemyPowerLossColor" }, "enemyPowerChunked")
    spec.rules.enemyPowerEmbed.disabledBy = "enemyPowerDetached"
    spec.rules.enemyPowerHeight.disabledBy = "enemyPowerDetached"
    spec.rules.enemyPowerWidth.disabledBy = "enemyPowerDetached"
end
GatePowerRules()

EnabledBy({ "targetScalePercent" }, "targetScaleEnabled")
for _, prefix in ipairs({ "enemy", "friendly" }) do
    rules[prefix .. "NameFormat"].enableKey = "nameFormattingEnabled"
    for _, suffix in ipairs({ "NameMaxChars", "NameClipSide", "NameNoEllipsis" }) do
        local rule = rules[prefix .. suffix]
        rule.enableKey = prefix .. "NameFormat"
        rule.requiresChoice = { key = prefix .. "NameFormat", values = { [2] = true, [4] = true } }
        if suffix ~= "NameMaxChars" then rule.hidden = true end
    end
end
for _, scope in ipairs({ "enemy", "neutral", "friendly" }) do
    local color = rules[scope .. "NameColor"]
    color.enableKey = scope .. "NameColorEnabled"
    color.inlineColorPage = "opt_fonts"
    rules[color.enableKey].searchSection = color.label
end
EnabledBy({ "enemyThresholdPercent", "enemyThresholdWidth", "enemyThresholdColor" }, "enemyThresholdEnabled")
EnabledBy({ "enemyFocusMarkerStyle", "enemyFocusMarkerDirection", "enemyFocusMarkerSize",
    "enemyFocusMarkerColor", "enemyFocusMarkerX", "enemyFocusMarkerY" }, "enemyFocusMarker")

-- A rule that writes an engine CVar has no control, search entry or reset on a
-- client that does not register that CVar (most of these names are not in
-- Blizzard's UI source), or where a game rule switches the feature off. The
-- test is the one Context:CVar makes before a write and Blizzard's own
-- Settings make for the stacking option: a hidden control could not write.
spec.controlAvailable = function(rule)
    if rule.key == "nativeProfileMode" or rule.key == "protectImport" or rule.key == "enemy" or rule.key == "friendly"
        or rule.key == "enabled" or rule.key == "plateEnemies" or rule.key == "plateFriendlyPlayers"
        or rule.key == "neutralNpcVisible" or rule.key == "hideHealthBarBorders" then
        return false
    end
    if rule.client and rule.client ~= (NS.Client.isForever and "forever" or "retail") then return false end
    if rule.cvar == nil then return true end
    if C_CVar.GetCVar(rule.cvar) == nil then return false end
    return not (rule.gameRule and C_GameRules.IsGameRuleActive(Enum.GameRule[rule.gameRule]))
end
-- Registered CVars and game rules are stable for the session. Publish only the completed list.
local available
spec.getControls = function(_, checkpoint)
    if available then return available end
    local rows = {}
    for _, rule in ipairs(spec.controls) do
        if checkpoint then checkpoint() end
        if spec.controlAvailable(rule) then rows[#rows + 1] = rule end
    end
    available = rows
    return rows
end
