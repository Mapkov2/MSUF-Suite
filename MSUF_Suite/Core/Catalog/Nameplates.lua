local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_Nameplates")
local function Available()
    if not NS.Client.isMainline then return false, "Nameplate skinning needs Retail or WoW Forever" end
    return true
end
B.Module("nameplates", {
    title = "Nameplates",
    description = "The Mapko skin for Blizzard's nameplates.",
    page = "suite_nameplates", optIn = true, defaultEnabled = true, available = Available,
    conflicts = { "Plater", "Platynator", "ElvUI", "EllesmereUINameplates", "Kui_Nameplates",
        "TidyPlates_ThreatPlates", "TidyPlatesContinued", "BetterBlizzPlates", "SpartanUI" },
    cvars = {
        nameplateStyle = true,
        nameplateSelectedScale = true,
        nameplateSize = true,
        nameplateForceShowUnitName = true,
        nameplateSimplifiedTypes = true,
        nameplateInfoDisplay = true,
        nameplateShowCastBars = true,
        nameplateCastBarDisplay = true,
        nameplateShowOnlyNameForFriendlyPlayerUnits = true,
        ShowClassColorInNameplate = true,
        nameplateShowClassColor = true,
        nameplateShowFriendlyClassColor = true,
        nameplateUseClassColorForFriendlyPlayerUnitNames = true,
        nameplateShowFriendlyRealmName = true,
        nameplateShowAllPersonalAuras = true,
        nameplateEnemyNpcAuraDisplay = true,
        nameplateEnemyPlayerAuraDisplay = true,
        nameplateFriendlyPlayerAuraDisplay = true,
        nameplateShowDebuffsOnFriendly = true,
        nameplateAuraScale = true,
        nameplateDebuffPadding = true,
        nameplateThreatDisplay = true,
        SoftTargetIconEnemy = true,
        SoftTargetIconFriend = true,
        SoftTargetIconInteract = true,
        SoftTargetNameplateSize = true,
        nameplateShowFriendlyNpcs = true,
        UnitNameNPC = true,
        UnitNamePlayerGuild = true,
        UnitNamePlayerPVPTitle = true,
        nameplateShowAll = true,
        nameplateShowEnemyMinions = true,
        nameplateShowEnemyMinus = true,
        nameplateShowFriendlyPlayerMinions = true,
        nameplateShowOffscreen = true,
        nameplateStackingTypes = true,
    },
    summary = "enemyLook neutralLook friendlyLook friendlyNpcLook nativeStyle nativeSize enemyTextMode enemyNameSize friendlyNamesOnly friendlyNameSize",
})
local id = "nameplates"
-- Discard old visibility recovery; new NPC names-only overrides still restore.
NS.SuiteCatalog[id].cvarRecoveryVersions = { nameplateShowFriendlyPlayers = 1, nameplateShowFriendlyNpcs = 1 }
-- Native settings the Suite does not write; its other transferable CVars are declared by the module above.
NS.SuiteCatalog[id].nativeProfileCVars = {
    ShowQuestUnitCircles = true,
    UnitNameOwn = true,
    UnitSurnameOwn = true,
    UnitNameEnemyPlayerName = true,
    UnitNameEnemyMinionName = true,
    UnitNameFriendlyPlayerName = true,
    UnitNameFriendlyMinionName = true,
    UnitNameNonCombatCreatureName = true,
    UnitNameFriendlySpecialNPCName = true,
    UnitNameHostleNPC = true,
    UnitNameInteractiveNPC = true,
}
-- The original Jundies look keeps its saved index (1) under the name Candies.
local native = {
    nativeStyle = 1, nativeSize = 1, barGeometry = 1, enemyTextMode = 1,
    enemyRoleColors = false,
    enemyTargetMarker = false, enemyQuestColors = false,
    enemyTargetStyle = 1,
    enemyEliteMarker = false, enemyQuestMarker = false,
    enemyColorsInDungeons = false, enemyColorsOutside = false,
    enemyBorderSize = 0, friendlyBorderSize = 0,
    enemyHealthWidthDelta = 0, enemyHealthHeightDelta = 0,
    friendlyHealthWidthDelta = 0, friendlyHealthHeightDelta = 0,
    enemyBorderEnabled = false, friendlyBorderEnabled = false,
    enemyOutlineMode = 1, friendlyOutlineMode = 1,
    enemyBackdropEnabled = false, friendlyBackdropEnabled = false,
    enemyNameSize = 0, friendlyNameSize = 0,
    enemyLevelSize = 0, friendlyLevelSize = 0,
    enemyTextOutline = 1, friendlyTextOutline = 1, enemyCastOutline = 1,
    enemyCastSize = 0, enemyHealthTextSize = 0,
    enemyTextEnabled = false, friendlyTextEnabled = false, enemyCastTextEnabled = false,
    enemyCastEnabled = 1, enemyCastDisplay = 1,
    auraClickthrough = false,
    enemyNpcAuraMode = 1, enemyPlayerAuraMode = 1, friendlyPlayerAuraMode = 1,
    friendlyNpcDebuffs = 1, auraScaleMode = 1, threatSignalMode = 1,
    threatFlashColorEnabled = false, threatHighlightColorEnabled = false,
    softTargetEnemy = 1, softTargetFriend = 1, softTargetInteract = 1,
    softTargetIconGate = 1,
    enemyNameFont = "", friendlyNameFont = "", enemyCastFont = "",
}
local roles = NS.NameplateStyle.Roles
-- Preview drag, arrow nudges, profile imports and runtime all share these bounds.
-- Keep enough room for elements outside the compact sample at high UI scales.
local POSITION_LIMIT = 2048
local function AddOffsets(rules, prefix, element)
    -- Labels built here translate their format and the element name here.
    local label = NS.Text(element.label)
    for _, axis in ipairs({ "X", "Y" }) do
        rules[#rules + 1] = B.Number(prefix .. element.key .. "Offset" .. axis,
            NS.Text(axis == "X" and "%s X" or "%s Y"):format(label), 0, -POSITION_LIMIT, POSITION_LIMIT)
    end
end
for _, role in ipairs(roles) do
    if role.key ~= "TankMode" then native["enemy" .. role.key .. "Enabled"] = false end
end
local generalRules = {
    B.Bool("targetScaleEnabled", "Enlarge current target", false),
    B.Number("targetScalePercent", "Current target size (%)", 120, 100, 160, 5),
    B.Tooltip(B.Choice("look", "Look", 4, { "Candies", "Blizzard", "Custom", "Mapko" }), "Full preset, sizes included."),
    B.Choice("barGeometry", "Bar dimensions", 1, { "Client default", "Same on Retail and Forever" }),
    B.Choice("plateSize", "Nameplate size", 1,
        { "Keep Blizzard setting", "Small", "Medium", "Large", "Extra large", "Huge" }),
    B.Bool("hideHealthBarBorders", "Hide health bar borders", false),
    B.Bool("enemy", "Skin enemy nameplates", true),
    B.Bool("friendly", "Skin friendly nameplates", true),
    B.Bool("enemySkinEnabled", "Enable", true),
    B.Bool("neutralSkinEnabled", "Enable", true),
    B.Bool("friendlySkinEnabled", "Enable", true),
    B.Bool("friendlyNpcSkinEnabled", "Enable", true),
    B.Choice("nativeStyle", "Nameplate style", 2,
        { "Keep Blizzard setting", "Modern (text inside)", "Thin", "Block (text inside)",
          "Health focus", "Cast focus", "Legacy", "Classic" }),
    B.Choice("nativeSize", "Nameplate size", 3,
        { "Keep Blizzard setting", "Small", "Medium", "Large", "Extra large", "Huge" }),
    B.Choice("classColors", "Player class colors", 2, { "Keep Blizzard setting", "On", "Off" }),
    B.Choice("personalAuras", "Personal auras", 1, { "Keep Blizzard setting", "Show all", "Filtered" }),
    B.Tooltip(B.Choice("friendlyNPCs", "Friendly NPC nameplates", 5,
        { "Keep Blizzard setting", "Show", "Hide", "Names only (world names)", "Name only" }),
        "NPC world names also affect enemies and use Blizzard's font."),
    B.Choice("playerGuildNames", "Player guild names", 1, { "Keep Blizzard setting", "Show", "Hide" }),
    B.Choice("playerTitles", "Player titles", 1, { "Keep Blizzard setting", "Show", "Hide" }),
    B.Bool("protectImport", "Keep nameplates on full profile import", false),
}
if NS.Client.isForever then
    native.levelAppearance = 2
    table.insert(generalRules, 6, B.Choice("levelAppearance", "Level appearance", 1,
        { "Level number", "Blizzard badge" }))
end
B.Section(id, "general", "Basics", generalRules)
-- The previous setting remains the default for rows with no explicit choice.
B.Add(id, B.Bool("auraClickthrough", "Let clicks pass through all auras", false), "general", "Basics")

B.Section(id, "nativeTextures", "Nameplate textures", {
    B.Choice("healthChange", "Health change", 1, { "Instant", "Smooth light trail" }),
    B.Texture("nativeHealthFillTexture", "Nameplate health fill texture"),
    B.Texture("nativeFocusHealthFillTexture", "Focus nameplate health fill texture"),
    B.Texture("nativeHealthBackgroundTexture", "Nameplate health background texture"),
    B.Texture("nativeCastFillTexture", "Nameplate castbar fill texture"),
    B.Texture("nativeCastBackgroundTexture", "Nameplate castbar background texture"),
    B.Color("nativeCastFillColor", "Cast color", "", NS.NameplateStyle.SharedCastColor),
    B.Color("nativeCastLockedColor", "Uninterruptible cast color", "", NS.NameplateStyle.SharedLockedCastColor),
})
B.Section(id, "barAbsorbs", "Absorb display", {
    B.Choice("nameplateAbsorbMode", "Absorb (positive)", 1, { "Blizzard", "Shared", "Off" }),
    B.Choice("nameplateHealAbsorbMode", "Absorb (negative)", 1, { "Blizzard", "Shared", "Off" }),
})
local function AddEnemyNativeRules(appearance)
    appearance[#appearance + 1] = B.Choice("enemyTextMode", "Names and health text", 4,
        { "Keep Blizzard settings", "Always show name + percent", "Always show name + value",
          "Always show name + value and percent", "Name only" })
    appearance[#appearance + 1] = B.Tooltip(B.Bool("enemyMirrorHeader", "Show percent and name above the bar", false),
        "Percent on the left, name on the right.")
    appearance[#appearance + 1] = B.Choice("enemyRarityIcon", "Blizzard elite / rare icon (all nameplates)", 1,
        { "Keep Blizzard setting", "Show", "Hide" })
end
local function AddTargetArrowRules(appearance)
    appearance[#appearance + 1] = B.Bool("enemyTargetMarker", "Show target arrows", true)
    appearance[#appearance + 1] = B.Bool("enemyTargetLockPulse", "Animate arrows on target change", false)
    appearance[#appearance + 1] = B.Bool("enemyTargetHideFriendly", "Hide target arrows on friendly plates", true)
    appearance[#appearance + 1] = B.Choice("enemyTargetStyle", "Arrow style", 1, NS.NameplateStyle.TargetLabels)
    appearance[#appearance + 1] = B.Choice("enemyTargetLayout", "Arrow layout", 2,
        { "Single", "Both sides inward", "Both sides outward" })
    appearance[#appearance + 1] = B.Choice("enemyTargetAnchor", "Single arrow anchor", 4, NS.AnchorLabels)
    appearance[#appearance + 1] = B.Choice("enemyTargetDirection", "Single arrow direction", 1,
        { "Right", "Left", "Up", "Down" })
    appearance[#appearance + 1] = B.Number("enemyTargetMarkerSize", "Arrow width", 16, 8, 96)
    appearance[#appearance + 1] = B.Bool("enemyTargetLockRatio", "Lock arrow proportions", true)
    appearance[#appearance + 1] = B.Number("enemyTargetHeight", "Arrow height", 16, 4, 96)
    appearance[#appearance + 1] = B.Number("enemyTargetGap", "Arrow spacing", 3, 0, 40)
    appearance[#appearance + 1] = B.Bool("enemyTargetOutline", "Arrow outline", false)
    appearance[#appearance + 1] = B.Color("enemyTargetOutlineColor", "Arrow outline color", "000000")
    appearance[#appearance + 1] = B.Number("enemyTargetOpacity", "Arrow opacity (%)", 100, 10, 100, 5)
    appearance[#appearance + 1] = B.Tooltip(B.Number("enemyTargetOffsetX", "Arrow X", 0, -POSITION_LIMIT, POSITION_LIMIT), "0 = outside the left edge.")
    appearance[#appearance + 1] = B.Number("enemyTargetOffsetY", "Arrow Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
    appearance[#appearance + 1] = B.Number("enemyTargetPrimaryOffsetX", "Primary target arrow X", 0, -POSITION_LIMIT, POSITION_LIMIT)
    appearance[#appearance + 1] = B.Number("enemyTargetPrimaryOffsetY", "Primary target arrow Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
    appearance[#appearance + 1] = B.Number("enemyTargetMirrorOffsetX", "Right target arrow X", 0, -POSITION_LIMIT, POSITION_LIMIT)
    appearance[#appearance + 1] = B.Number("enemyTargetMirrorOffsetY", "Right target arrow Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
end

-- Enemy plates only: the threshold line's width (a decoration knob like the
-- outer frame's thickness) and the level number's difficulty color (Level.lua).
local function AddEnemyLookRules(appearance)
    appearance[#appearance + 1] = B.Number("enemyThresholdWidth", "Health threshold line width", 1, 1, 4)
    appearance[#appearance + 1] = B.Tooltip(B.Bool("enemyLevelColor", "Color the level by difficulty", false),
        "Units you cannot attack stay white.")
end

local function AddFriendlyRules(appearance)
    -- Put the outcome first; font and border controls refine that choice.
    table.insert(appearance, 1, B.Choice("friendlyNamesOnly", "Friendly player display", 2,
        { "Keep Blizzard setting", "Names only: all friendly players",
          "Names only: party / raid", "Health bars", "Health bars, names: party / raid" }))
    table.insert(appearance, 2, B.Choice("friendlyNameClassColor", "Class color for player names", 2,
        { "Keep Blizzard setting", "On", "Off" }))
    table.insert(appearance, 3, B.Choice("friendlyRealm", "Friendly player realm names", 1,
        { "Keep Blizzard setting", "Show", "Hide" }))
    for _, kind in ipairs({ "Elite", "Quest" }) do
        local label = kind == "Elite" and "Elite / rare / boss marker" or "Quest marker"
        local shown = NS.Text(label)
        appearance[#appearance + 1] = B.Bool("friendly" .. kind .. "Marker", label, false)
        appearance[#appearance + 1] = B.Choice("friendly" .. kind .. "MarkerAnchor", NS.Text("%s anchor"):format(shown), 1, NS.NameplateStyle.AnchorLabels)
        appearance[#appearance + 1] = B.Number("friendly" .. kind .. "MarkerSize", NS.Text("%s size"):format(shown), 14, 8, 48)
        appearance[#appearance + 1] = B.Number("friendly" .. kind .. "OffsetX", NS.Text("%s X"):format(shown), -14, -POSITION_LIMIT, POSITION_LIMIT)
        appearance[#appearance + 1] = B.Number("friendly" .. kind .. "OffsetY", NS.Text("%s Y"):format(shown), 0, -POSITION_LIMIT, POSITION_LIMIT)
    end
    local friendlyCastFont = B.Font("friendlyCastFont", "Friendly cast font")
    for _, rule in ipairs({
        B.Number("friendlyCastWidthDelta", "Width adjustment", 0, -30, 160),
        B.Tooltip(B.Number("friendlyCastHeight", "Friendly castbar height", 0, 0, 48), "0 = automatic."),
        B.Tooltip(B.Number("friendlyCastIconSize", "Friendly spell icon size", 0, 0, 72), "0 = automatic."),
        B.Bool("friendlyCastTextEnabled", "Customize friendly cast text", false),
        B.Bool("friendlyCastTimeEnabled", "Show friendly cast time", true),
        B.Choice("friendlyCastTimeFormat", "Friendly cast time format", 1, { "Remaining time", "Elapsed / total" }),
        B.Bool("friendlyCastCustomFont", "Override friendly cast font", true),
        B.Bool("friendlyCastTextShadow", "Friendly cast text shadow", false),
        B.Tooltip(B.Number("friendlyCastSize", "Friendly cast text size", 11, 0, 32), "0 = Blizzard's size."),
        B.Choice("friendlyCastOutline", "Friendly cast text outline", 4, NS.NameplateStyle.OutlineLabels),
        friendlyCastFont,
    }) do appearance[#appearance + 1] = rule end
end

local SHOW_HIDE = { "Keep Blizzard setting", "Show", "Hide" }
local glowStyles = { "Soft glow", unpack(B.GlowStyles) }
local function GlowOptions(key)
    return B.Choice(key .. "Style", "Glow style", 1, glowStyles),
        B.Number(key .. "Lines", "Glow lines", 8, 1, 16), B.Number(key .. "Thickness", "Glow thickness", 2, 1, 6),
        B.Number(key .. "Speed", "Glow speed (%)", 100, 25, 400, 5)
end
local function AddDecorRules(appearance, prefix)
    local extra = {
        B.Choice(prefix .. "BorderStyle", "Border style", 1, { "Single", "Double" }),
        B.Bool(prefix .. "ShadowEnabled", "Show frame shadow", false),
        B.Bool(prefix .. "GlowEnabled", "Show frame glow", false),
        B.Choice(prefix .. "GlowMode", "Frame glow", 1, { "Always", "Current target", "Focus" }),
        B.Color(prefix .. "GlowColor", "Frame glow color", "ffffff"),
        B.Number(prefix .. "EffectSize", "Shadow / glow spread", 4, 2, 8),
        B.Bool(prefix .. "OuterFrame", "Frame around health and cast bars", false),
        B.Number(prefix .. "OuterFrameSize", "Outer frame thickness", 1, 1, 6),
        B.Color(prefix .. "OuterFrameColor", "Outer frame color", "000000"),
        GlowOptions(prefix .. "Glow"),
    }
    for i = 1, #extra do appearance[#appearance + 1] = extra[i] end
    if NS.Client.isForever then
        appearance[#appearance + 1] = B.Bool(prefix .. "NativeBorderEnabled", "Show Blizzard health bar border", true)
    end
end

local function Side(prefix, title, size)
    local font = B.Font(prefix .. "NameFont", "Name font")
    local appearance = {
        B.Bool(prefix .. "RaidIcon", "Show raid marker", true),
        B.Number(prefix .. "RaidIconSize", "Raid marker size", 22, 8, 64),
        B.Bool(prefix .. "BackdropEnabled", "Show backdrop", true),
        B.Bool(prefix .. "BorderEnabled", "Show border", true),
        B.Number(prefix .. "BorderSize", "Border size", prefix == "enemy" and 1 or 0, 0, 6),
        B.Color(prefix .. "BorderColor", "Border color", "000000"),
        B.Color(prefix .. "BackdropColor", "Backdrop color", "000000"),
        B.Number(prefix .. "BackdropAlpha", "Backdrop opacity (%)", 50, 0, 100, 5),
        B.Bool(prefix .. "TextEnabled", "Customize nameplate text", true),
        B.Bool(prefix .. "LevelEnabled", "Show unit level",
            prefix == "enemy" and NS.Client.isForever),
        B.Tooltip(B.Number(prefix .. "LevelSize", "Level number size", 0, 0, 32), "0 = Blizzard's size."),
        B.Choice(prefix .. "LevelAnchor", "Level number anchor", 1, NS.NameplateStyle.AnchorLabels),
        B.Tooltip(B.Bool(prefix .. "LevelElite", "Elite frame around the level", false),
            "Elites and bosses get a gold dragon ring, rares a silver one."),
        B.Tooltip(B.Bool(prefix .. "CustomFont", "Override Blizzard font", true), "An empty font uses the MSUF font."),
        B.Bool(prefix .. "TextShadow", "Text shadow", prefix == "friendly"),
        B.Tooltip(B.Number(prefix .. "NameSize", "Name font size", size, 0, 32), "0 = Blizzard's size."),
        B.Choice(prefix .. "TextOutline", "Name and health text outline", 4,
            NS.NameplateStyle.OutlineLabels),
        font,
    }
    table.insert(appearance, 1, B.Number(prefix .. "HealthHeightDelta",
        "Health bar height change (0 = Blizzard)", 0, -4, 24))
    table.insert(appearance, 1, B.Number(prefix .. "HealthWidthDelta",
        "Health bar width change (0 = Blizzard)", 0, -30, 160))
    AddDecorRules(appearance, prefix)
    if prefix == "enemy" then
        AddEnemyNativeRules(appearance)
        AddEnemyLookRules(appearance)
        appearance[#appearance + 1] = B.Bool("enemyThresholdEnabled", "Show health threshold line", false)
        appearance[#appearance + 1] = B.Number("enemyThresholdPercent", "Health threshold (%)", 20, 1, 99)
        appearance[#appearance + 1] = B.Color("enemyThresholdColor", "Health threshold line color", "ffffff")
        appearance[#appearance + 1] = B.Bool("enemyFocusMarker", "Show focus marker", false)
        appearance[#appearance + 1] = B.Choice("enemyFocusMarkerStyle", "Focus marker style", 1, NS.NameplateStyle.MarkerLabels)
        appearance[#appearance + 1] = B.Choice("enemyFocusMarkerDirection", "Focus marker direction", 1, { "Right", "Left", "Up", "Down" })
        appearance[#appearance + 1] = B.Number("enemyFocusMarkerSize", "Focus marker size", 12, 8, 64)
        appearance[#appearance + 1] = B.Color("enemyFocusMarkerColor", "Focus marker color", "ff66ff")
        appearance[#appearance + 1] = B.Number("enemyFocusMarkerX", "Focus marker X", -56, -100, 100)
        appearance[#appearance + 1] = B.Number("enemyFocusMarkerY", "Focus marker Y", 0, -100, 100)
        appearance[#appearance + 1] = B.Bool("enemyRoleColors", "Color enemy health fill by type", true)
        appearance[#appearance + 1] = B.Bool("enemyColorsInDungeons", "Role colors in dungeons and raids", true)
        appearance[#appearance + 1] = B.Bool("enemyColorsOutside", "Role colors outdoors", true)
        appearance[#appearance + 1] = B.Bool("enemyQuestColors", "Quest objective colors", true)
        appearance[#appearance + 1] = B.Bool("enemyTankMode", "Tank mode: safe aggro color", false)
        AddTargetArrowRules(appearance)
        appearance[#appearance + 1] = B.Bool("enemyEliteMarker", "Boss and rare marker", false)
        appearance[#appearance + 1] = B.Choice("enemyEliteMarkerAnchor", "Boss and rare marker anchor", 1, NS.NameplateStyle.AnchorLabels)
        appearance[#appearance + 1] = B.Number("enemyEliteMarkerSize", "Boss and rare marker size", 14, 8, 48)
        appearance[#appearance + 1] = B.Number("enemyEliteOffsetX", "Boss and rare marker X", -13, -POSITION_LIMIT, POSITION_LIMIT)
        appearance[#appearance + 1] = B.Number("enemyEliteOffsetY", "Boss and rare marker Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
        appearance[#appearance + 1] = B.Bool("enemyQuestMarker", "Quest marker", true)
        appearance[#appearance + 1] = B.Choice("enemyQuestMarkerAnchor", "Quest marker anchor", 5, NS.NameplateStyle.AnchorLabels)
        appearance[#appearance + 1] = B.Number("enemyQuestMarkerSize", "Quest marker size", 15, 8, 48)
        appearance[#appearance + 1] = B.Number("enemyQuestOffsetX", "Quest marker X", -14, -POSITION_LIMIT, POSITION_LIMIT)
        appearance[#appearance + 1] = B.Number("enemyQuestOffsetY", "Quest marker Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
        appearance[#appearance + 1] = B.Tooltip(B.Number("enemyHealthTextSize", "Health text size", 11, 0, 32), "0 = Blizzard's size.")
        appearance[#appearance + 1] = B.Choice("enemyPreviewRole", "Enemy preview type", 1,
            NS.NameplateStyle.RoleLabels)
    end
    if prefix == "friendly" then AddFriendlyRules(appearance) end
    for _, element in ipairs(NS.NameplateStyle.Elements) do
        if prefix == "friendly" or element.section ~= "castbar" then AddOffsets(appearance, prefix, element) end
    end
    B.Section(id, prefix, title, appearance)
end
Side("enemy", "Enemy appearance", 12)
Side("friendly", "Friendly appearance", 12)

local function AddStatusRules()
    local status = {}
    for _, prefix in ipairs({ "enemy", "friendly" }) do
        for _, item in ipairs(NS.NameplateStyle.Status) do
            if NS.NameplateStyle.StatusSupported(item, prefix) then
                local key = prefix .. item.key
                local label = NS.Text(item.label)
                local function Add(rule)
                    rule.enableKey = key
                    status[#status + 1] = rule
                end
                status[#status + 1] = B.Bool(key, NS.Text("Show %s"):format(label), false)
                Add(B.Number(key .. "Size", NS.Text("%s size"):format(label), item.sample and 11 or 16, 7, 48))
                Add(B.Choice(key .. "Anchor", NS.Text("%s anchor"):format(label), item.anchor or 2, NS.AnchorLabels))
                Add(B.Number(key .. "OffsetX", NS.Text("%s X"):format(label), item.x or 0, -POSITION_LIMIT, POSITION_LIMIT))
                Add(B.Number(key .. "OffsetY", NS.Text("%s Y"):format(label), item.y or 9, -POSITION_LIMIT, POSITION_LIMIT))
                Add(B.Number(key .. "Layer", NS.Text("%s layer"):format(label), 5, 0, 30))
                if item.sample then Add(B.Color(key .. "Color", NS.Text("%s color"):format(label), "ffffff")) end
            end
        end
    end
    B.Section(id, "plateStatus", "Status icons", status)
end
AddStatusRules()

local auraRules = {}
for _, group in ipairs(NS.NameplateStyle.AuraGroups) do
    local prefix, label = group.key, NS.Text(group.label)
    auraRules[#auraRules + 1] = B.Choice(prefix .. "AuraMode", NS.Text("%s auras"):format(label), 1,
        { "Keep Blizzard setting", "Customize" })
    auraRules[#auraRules + 1] = B.Bool(prefix .. "Buffs", NS.Text("%s buffs"):format(label), true)
    auraRules[#auraRules + 1] = B.Bool(prefix .. "Debuffs", NS.Text("%s debuffs"):format(label), true)
    auraRules[#auraRules + 1] = B.Bool(prefix .. "Control", NS.Text(group.control), true)
end
auraRules[#auraRules + 1] = B.Choice("friendlyNpcDebuffs", "Friendly NPC debuffs", 1,
    { "Keep Blizzard setting", "Show", "Hide" })
auraRules[#auraRules + 1] = B.Choice("auraScaleMode", "Aura icon size", 1,
    { "Keep Blizzard setting", "Customize" })
auraRules[#auraRules + 1] = B.Number("auraScalePercent", "Aura icon size (%)", 100, 70, 140, 10)
auraRules[#auraRules + 1] = B.Tooltip(B.Number("auraDebuffPadding", "Space above debuffs", -1, -1, 50),
    "Distance above the name or health bar; -1 = game setting.")
B.Section(id, "auras", "Auras", auraRules)
for _, group in ipairs(NS.NameplateStyle.AuraGroups) do
    NS.SuiteCatalog[id].rules[group.key .. "AuraMode"].hidden = true
end

B.Section(id, "auraColors", "DoT health colors", {
    B.Bool("auraColorsEnabled", "Color health by your DoTs", false),
    B.Color("auraColorsAll", "All selected DoTs", "48af97"),
    B.Bool("auraColorsNoneEnabled", "Warn when no selected DoT is active", false),
    B.Color("auraColorsNone", "No selected DoT", "d9ab4b"),
    B.Bool("auraColorsIndividual", "Use individual DoT colors in list order", false),
    B.String("auraColorsData", "DoTs by specialization", "", 60000),
})
NS.SuiteCatalog[id].rules.auraColorsData.hidden = true

-- Optional overlays, independent of the look preset and NPC type palette.
B.Section(id, "aggroHealth", "Health bar", {
    B.Bool("enemyBaseFillEnabled", "Use one base color", false),
    B.Color("enemyBaseFillColor", "Base color", "ffff00"),
    B.Bool("enemyAggroFillEnabled", "Recolor when I have aggro", false),
    B.Color("enemyAggroFillColor", "My aggro color", "ff0000"),
    B.Bool("enemyAggroPulse", "Flash while I have aggro", false),
    B.Tooltip(B.Bool("enemyHealthColorPriority", "Custom health color priority", false),
        "Turn on to drag the health colors into your own order; the highest one that applies wins."),
    B.String("enemyHealthColorOrder", "Priority order", "1234", 4),
})
NS.SuiteCatalog[id].rules.enemyHealthColorOrder.hidden = true

B.Section(id, "signals", "Blizzard indicators", {
    B.Choice("threatSignalMode", "Aggro indicators", 1,
        { "Keep Blizzard setting", "Customize" }),
    B.Bool("threatFlash", "Flash when aggro changes", true),
    B.Bool("threatHighlight", "Aggro glow (grows with threat)", true),
    B.Bool("threatFlashColorEnabled", "Custom flash color", false),
    B.Color("threatFlashColor", "Flash color", "ffff00"),
    B.Bool("threatHighlightColorEnabled", "Custom aggro glow color", false),
    B.Color("threatHighlightColor", "Aggro glow color", "ffe93a"),
    B.Choice("softTargetEnemy", "Enemy soft target icon", 1, SHOW_HIDE),
    B.Choice("softTargetFriend", "Friendly soft target icon", 1, SHOW_HIDE),
    B.Choice("softTargetInteract", "Interact soft target icon", 1, SHOW_HIDE),
    B.Choice("softTargetIconGate", "Soft target icon on nameplates", 1, SHOW_HIDE),
    B.Choice("selectionBorder", "Target and focus border", 1, { "Keep Blizzard setting", "Custom colors", "Hide", "On" }),
    B.Color("selectionTargetColor", "Target border color", "ffffff"),
    B.Color("selectionFocusColor", "Focus border color", "ff66ff"),
    B.Choice("selectionDim", "Dim other nameplates", 1, { "Keep Blizzard setting", "Custom strength", "Off", "On" }),
    B.Number("selectionDimPercent", "Dim strength (%)", 50, 0, 100, 5),
    B.Bool("mouseoverHighlight", "Brighten the health bar under the mouse", false),
    B.Color("mouseoverHighlightColor", "Mouseover brightening color", "ffffff"),
    B.Number("mouseoverHighlightAlpha", "Mouseover brightness (%)", 25, 0, 100, 5),
    B.Bool("mouseoverTextureEnabled", "Mouseover texture", false),
    B.Texture("mouseoverTexture", "Mouseover texture"),
    B.Color("mouseoverTextureColor", "Mouseover texture color", "ffffff"),
    B.Number("mouseoverTextureAlpha", "Mouseover texture opacity (%)", 35, 0, 100, 5),
    B.Bool("mouseoverGlow", "Mouseover glow", false),
    B.Color("mouseoverGlowColor", "Mouseover glow color", "ffffff"),
    B.Number("mouseoverGlowSize", "Mouseover glow size", 4, 1, 16),
    B.Number("mouseoverGlowAlpha", "Mouseover glow opacity (%)", 25, 0, 100, 5),
    B.Number("mouseoverBorderSize", "Mouseover border thickness (0 = shared)", 0, 0, 30),
    B.Bool("mouseoverBorderHideTarget", "Hide mouseover border on target", false),
    B.Bool("mouseoverMarkerEnabled", "Mouseover marker", false),
    B.Choice("mouseoverMarkerStyle", "Mouseover marker style", 1, NS.NameplateStyle.HoverLabels),
    B.Choice("mouseoverMarkerPosition", "Mouseover marker position", 1, { "Left", "Right", "Above", "Below" }),
    B.Number("mouseoverMarkerSize", "Mouseover marker size", 14, 6, 64),
    B.Color("mouseoverMarkerColor", "Mouseover marker color", "ffffff"),
    B.Bool("mouseoverExcludeTarget", "Hide mouseover marker on target", false),
    GlowOptions("mouseoverGlow"),
})

B.Section(id, "frameOutline", "Frame outline", {
    B.Choice("enemyOutlineMode", "Frame outline", 1, { "Current appearance", "Blizzard", "Custom", "Off" }),
    B.Choice("friendlyOutlineMode", "Frame outline", 1, { "Current appearance", "Blizzard", "Custom", "Off" }),
})
B.Section(id, "highlightBorders", "Highlight borders", {
    B.Choice("castTargetHighlightStyle", "Cast target highlight style", 1, { "Suite", "Blizzard" }),
    B.Bool("highlightTarget", "Target", false),
    B.Bool("hideTargetBorder", "Target border", false),
    B.Bool("highlightFocus", "Focus", false),
    B.Bool("highlightAggro", "Aggro", false),
    B.Bool("highlightAggroOverride", "Custom", false),
    B.Bool("highlightMouseover", "Mouseover", false),
    B.Number("highlightBorderSize", "Highlight border thickness", 2, 1, 30),
    B.Bool("highlightPriority", "Custom highlight priority", false),
    B.String("highlightOrder", "Priority order", "1234", 4),
    B.Color("highlightAggroColor", "Aggro border color", "ff5252"),
    B.Color("highlightMouseoverColor", "Mouseover border color", "ffffff"),
})
NS.SuiteCatalog[id].rules.hideTargetBorder.hidden = true
NS.SuiteCatalog[id].rules.highlightOrder.hidden = true
NS.SuiteCatalog[id].rules.highlightAggroOverride.hidden = true

-- The engine CVar a rule writes (CVars.lua). The module's manifest declares
-- it, and the rule has no control on a client that does not register it (see
-- spec.controlAvailable below). gameRule names a game rule that switches the
-- feature off for the whole client.
local function Writes(cvar, rule, gameRule)
    rule.cvar, rule.gameRule = cvar, gameRule
    NS.SuiteCatalog[id].cvars[cvar] = true
    return rule
end

-- Which units get a plate and how plates share space: Blizzard's own
-- nameplate options (Settings > Nameplates). Not part of a look.
local SIMPLE = { "Keep Blizzard setting", "Simplified", "Full size" }
local PET_DISPLAY = { "Keep Blizzard setting", "Health bars", "Hide", "Names only (world names)" }
local function PetDisplay(key, label, plateCVar, nameCVar)
    local rule = Writes(plateCVar, B.Choice(key, label, 1, PET_DISPLAY))
    rule.petNameCVar = nameCVar
    NS.SuiteCatalog[id].cvars[nameCVar] = true
    return rule
end

local STACK = { "Keep Blizzard setting", "Stack", "Overlap" }
-- The combined minion choices predate the separate ones and keep applying.
local COMBINED_NOTE = "Blizzard's combined switch; the separate choices set each kind on its own."
-- Friendly NPC plates are the "Friendly NPC nameplates" choice (Friendly appearance, Display).
B.Section(id, "visibility", "Visibility", {
    Writes("nameplateShowEnemies", B.Choice("plateEnemies", "Show enemy nameplates", 1, SHOW_HIDE)),
    Writes("nameplateShowFriendlyPlayers", B.Choice("plateFriendlyPlayers", "Show friendly player nameplates", 1, SHOW_HIDE)),
    B.Choice("plateShowAll", "Always show nameplates", 1, { "Keep Blizzard setting", "On", "Off" }),
    B.Choice("plateStackEnemy", "Enemy nameplate stacking", 1, STACK),
    B.Choice("plateStackFriendly", "Friendly nameplate stacking", 1, STACK),
    B.Tooltip(B.Choice("plateEnemyMinions", "Enemy minions (pets, guardians, totems)", 1, SHOW_HIDE), COMBINED_NOTE),
    PetDisplay("plateEnemyPets", "Enemy pets", "nameplateShowEnemyPets", "UnitNameEnemyPetName"),
    Writes("nameplateShowEnemyGuardians", B.Choice("plateEnemyGuardians", "Enemy guardians", 1, SHOW_HIDE)),
    Writes("nameplateShowEnemyTotems", B.Choice("plateEnemyTotems", "Enemy totems", 1, SHOW_HIDE)),
    B.Choice("plateEnemyMinus", "Minor enemies", 1, SHOW_HIDE),
    B.Tooltip(B.Choice("plateFriendlyMinions", "Friendly player minions", 1, SHOW_HIDE), COMBINED_NOTE),
    PetDisplay("plateFriendlyPets", "Friendly player pets", "nameplateShowFriendlyPlayerPets", "UnitNameFriendlyPetName"),
    Writes("nameplateShowFriendlyPlayerGuardians", B.Choice("plateFriendlyGuardians", "Friendly player guardians", 1, SHOW_HIDE)),
    Writes("nameplateShowFriendlyPlayerTotems", B.Choice("plateFriendlyTotems", "Friendly player totems", 1, SHOW_HIDE)),
    B.Choice("plateOffscreen", "Off-screen nameplates", 1, SHOW_HIDE),
    B.Choice("plateSimpleMinion", "Enemy minion plates", 1, SIMPLE),
    B.Choice("plateSimpleMinus", "Minor enemy plates", 1, SIMPLE),
    B.Choice("plateSimpleFriendlyPlayer", "Friendly player plates", 1, SIMPLE),
    B.Choice("plateSimpleFriendlyNpc", "Friendly NPC plates", 1, SIMPLE),
})

-- How far plates show, how they fade and shrink with distance, and how
-- stacked plates and the screen edge treat them. Every choice starts on
-- Blizzard's value and writes nothing; "Customize" enables the numbers after
-- it (yards or percent). Fade and shrink are presets for the far end of the
-- range (Blizzard's far plates keep 60% opacity and 80% size; None keeps full
-- strength). They set the plate frame's own values (CVars.lua) and compose
-- with "Dim other nameplates" and the larger current target.
local CUSTOM_ONLY = { "Keep Blizzard setting", "Customize" }
local FAR_PRESETS = { "Keep Blizzard setting", "None", "Subtle", "Strong", "Normal" }
local FADE_NOTE = "Dim other nameplates (Blizzard indicators) adds to this."
local SHRINK_NOTE = "The larger current target (Blizzard plates) is a separate setting."
B.Section(id, "distance", "Distance and stacking", {
    Writes("nameplateMaxDistance", B.Choice("plateMaxDistanceMode", "Maximum distance", 1, CUSTOM_ONLY)),
    Writes("nameplateMaxDistance", B.Number("plateMaxDistance", "Maximum distance (yards)", 60, 10, 100, 5)),
    Writes("nameplateOccludedAlphaMult", B.Choice("plateOccludedMode", "Plates behind walls", 1, CUSTOM_ONLY)),
    Writes("nameplateOccludedAlphaMult", B.Number("plateOccludedPercent", "Opacity behind walls (%)", 40, 0, 100, 5)),
    Writes("nameplateMinAlpha", B.Tooltip(B.Choice("plateFadeDistance", "Fade with distance", 1, FAR_PRESETS), FADE_NOTE)),
    Writes("nameplateMinScale", B.Tooltip(B.Choice("plateShrinkDistance", "Shrink with distance", 1, FAR_PRESETS), SHRINK_NOTE)),
    Writes("nameplateOverlapV", B.Choice("plateSpacingMode", "Stacked plate overlap", 1, CUSTOM_ONLY)),
    Writes("nameplateOverlapV", B.Number("plateOverlapV", "Vertical overlap (%)", 110, 50, 300, 5)),
    Writes("nameplateOverlapH", B.Number("plateOverlapH", "Horizontal overlap (%)", 80, 20, 300, 5)),
    Writes("nameplateMotionSpeed", B.Choice("plateMotionSpeed", "Stacked plate motion speed", 1,
        { "Keep Blizzard setting", "Slow", "Fast", "Instant", "Normal" })),
    Writes("nameplateOtherTopInset", B.Choice("plateInsetMode", "Screen edge margins", 1, CUSTOM_ONLY)),
    Writes("nameplateOtherTopInset", B.Number("plateTopInset", "Top margin (% of screen height)", 8, 0, 40)),
    Writes("nameplateOtherBottomInset", B.Number("plateBottomInset", "Bottom margin (% of screen height)", 10, 0, 40)),
    Writes("clampTargetNameplateToScreen", B.Choice("plateClampTarget", "Target plate stays on screen", 1,
        { "Keep Blizzard setting", "On", "Off" })),
})

B.Section(id, "enemyPower", "Enemy power bar", {
    B.Bool("enemyPowerEnabled", "Show enemy power bar", false),
    B.Bool("enemyPowerSmooth", "Smooth fill", true),
    B.Bool("enemyPowerChunked", "Chunked power loss", false),
    B.Choice("enemyPowerSource", "Displayed resource", 1, { "Current resource", "Mana", "Rage", "Focus", "Energy", "Runic Power" }),
    B.Bool("enemyPowerEmbed", "Embed into health", false),
    B.Bool("enemyPowerDetached", "Detach from frame", false),
    B.Tooltip(B.Number("enemyPowerDetachedWidth", "Detached width", 0, 0, 800), "0 = same as the health bar."),
    B.Number("enemyPowerDetachedHeight", "Detached height", 6, 2, 80),
    B.Number("enemyPowerDetachedLayer", "Detached layer", 6, 0, 30),
    B.Bool("enemyPowerBorder", "Power bar border", false),
    B.Number("enemyPowerBorderSize", "Border thickness", 1, 0, 6),
    B.Color("enemyPowerBorderColor", "Power bar border color", "000000"),
    B.Color("enemyPowerLossColor", "Power loss color", "ffffff"),
    B.Number("enemyPowerWidth", "Enemy power bar width change", 0, -20, 120),
    B.Number("enemyPowerHeight", "Enemy power bar height", 4, 2, 18),
    B.Number("enemyPowerOffsetX", "Enemy power bar X", 0, -POSITION_LIMIT, POSITION_LIMIT),
    B.Number("enemyPowerOffsetY", "Enemy power bar Y", 0, -POSITION_LIMIT, POSITION_LIMIT),
    B.Bool("enemyPowerByType", "Color enemy power by resource type", true),
    B.Color("enemyPowerColor", "Enemy power fallback color", "337be6"),
    B.Color("enemyPowerBackgroundColor", "Enemy power background color", "10151d"),
    B.Number("enemyPowerBackgroundAlpha", "Enemy power background color opacity (%)", 80, 0, 100, 5),
})

local toggles = {}
for _, role in ipairs(roles) do
    if role.key ~= "TankMode" then
        toggles[#toggles + 1] = B.Bool("enemy" .. role.key .. "Enabled", NS.Text("%s color"):format(NS.Text(role.label)), true)
    end
end
B.Section(id, "roleColors", "Enemy color rules", toggles)

local castFont = B.Font("enemyCastFont", "Cast font")
local markerShapes = { "Off", "Diamond", "Arrow", "Double arrow" }
local markerPositions = { "Left", "Right", "Above", "Below" }
local castRules = {
    B.Choice("enemyCastEnabled", "Show nameplate castbars", 2,
        { "Keep Blizzard setting", "Show", "Hide" }),
    B.Choice("enemyCastDisplay", "Castbar details", 2,
        { "Keep Blizzard setting", "Custom" }),
    B.Tooltip(B.Choice("castOutlineSize", "Castbar outline", 1, { "Global setting", "Off", "1 px", "2 px", "3 px", "4 px", "5 px", "6 px" }),
        "Off also hides the Suite target warning and interrupt readiness borders on this plate type."),
    B.Color("castOutlineColor", "Castbar outline color", "", function() return NS.NameplateCastWarning.SharedColor() end),
    B.Bool("enemyCastSpellName", "Spell name", true),
    B.Bool("enemyCastSpellIcon", "Spell icon", false),
    B.Bool("enemyCastSpellTarget", "Spell target", false),
    B.Bool("enemyCastImportant", "Highlight important casts", true),
    B.Bool("enemyCastTargetHighlight", "Highlight casts targeting you", true),
    B.Tooltip(B.Choice("enemyCastImportantMarker", "Important cast marker", 1, markerShapes),
        "Requires Blizzard’s important cast highlight."),
    B.Color("enemyCastImportantMarkerColor", "Important cast marker color", "ffbc32"),
    B.Number("enemyCastImportantMarkerSize", "Important cast marker size", 14, 6, 48),
    B.Choice("enemyCastImportantMarkerPosition", "Important cast marker position", 1, markerPositions),
    B.Tooltip(B.Choice("enemyCastOnYouMarker", "Marker for casts on you", 1, markerShapes),
        "Requires Blizzard’s cast target highlight, which takes over for protected targets in 12.2."),
    B.Color("enemyCastOnYouMarkerColor", "Color for casts on you", "ff4738"),
    B.Number("enemyCastOnYouMarkerSize", "Size for casts on you", 14, 6, 48),
    B.Choice("enemyCastOnYouMarkerPosition", "Position for casts on you", 2, markerPositions),
    B.Bool("enemyCastTextEnabled", "Customize cast text", true),
    B.Bool("enemyCastTimeEnabled", "Show cast time", true),
    B.Choice("enemyCastTimeFormat", "Cast time format", 1, { "Remaining time", "Elapsed / total" }),
    B.Number("enemyCastWidthDelta", "Width adjustment", 0, -30, 160),
    B.Tooltip(B.Number("enemyCastHeight", "Castbar height", 0, 0, 48), "0 = automatic."),
    B.Tooltip(B.Number("enemyCastIconSize", "Spell icon size", 0, 0, 72), "0 = automatic."),
    B.Tooltip(B.Bool("enemyCastCustomFont", "Override Blizzard cast font", true), "An empty font uses the MSUF font."),
    B.Bool("enemyCastTextShadow", "Cast text shadow", false),
    B.Tooltip(B.Number("enemyCastSize", "Cast text size", 11, 0, 32), "0 = Blizzard's size."),
    B.Choice("enemyCastOutline", "Cast text outline", 4,
        NS.NameplateStyle.OutlineLabels),
    castFont,
}
for _, element in ipairs(NS.NameplateStyle.Elements) do
    if element.section == "castbar" then AddOffsets(castRules, "enemy", element) end
end
B.Section(id, "castbar", "Enemy castbar", castRules)

local colors = {}
for _, role in ipairs(roles) do colors[#colors + 1] = B.Color("enemy" .. role.key .. "Color", role.label, role.color) end
colors[#colors + 1] = B.Color("enemyTargetColor", "Target arrows", "ffffff")
B.Section(id, "enemyColors", "Enemy colors", colors)

local spec = NS.SuiteCatalog[id]
-- The shared font owns typography. Only an explicit preview edit supplies a
-- local size, so older profiles keep their current inherited appearance.
for _, key in ipairs({ "enemyNameSize", "friendlyNameSize", "enemyHealthTextSize", "enemyCastSize", "friendlyCastSize" }) do
    local base = spec.rules[key]
    base.previewFontSizeOverride = key .. "Override"
    B.Add(id, B.Number(base.previewFontSizeOverride, "Font size", 0, base.min, base.max),
        base.section, base.sectionTitle, { hidden = true, previewOnly = true })
end
-- The editor explains inactive controls through P.RuleEnabled and NameplateDependencies.
-- Existing plate outlines may already carry rendering flags. Preserve them until an explicit rendering is chosen.
local function AddPlateTextStyle(rows, prefix)
    local shadow, rendering = prefix .. "TextShadow", prefix .. "TextRendering"
    local function Add(rule, parent)
        rule.enableKey = parent
        rows[#rows + 1] = rule
    end
    Add(B.Choice(rendering, "Font rendering", 4, { "Smooth", "Sharp / pixel", "Slug", "From outline" }), prefix .. "TextEnabled")
    Add(B.Number(shadow .. "Opacity", "Shadow opacity (%)", 100, 20, 100, 5), shadow)
    Add(B.Choice(shadow .. "Distance", "Shadow distance", 1, { "1", "2" }), shadow)
end

local function AddTextTint(rows, prefix, label)
    local switch = B.Bool(prefix .. "ColorEnabled", label, false)
    local color = B.Color(prefix .. "Color", label, "ffffff")
    color.enableKey, color.inlineColorPage = switch.key, "opt_fonts"
    rows[#rows + 1], rows[#rows + 2] = switch, color
end

local function AddTextDisplayRules()
    local textDisplay = {}
    local function TextVisibility(prefix, title)
        local show = prefix .. "Visible"
        local hover = prefix .. "Mouseover"
        textDisplay[#textDisplay + 1] = B.Bool(show, title, prefix ~= "enemyPowerText")
        local mouse = B.Bool(hover, "Only show on mouseover", false)
        mouse.enableKey = show
        textDisplay[#textDisplay + 1] = mouse
        for _, pair in ipairs({ { "FadeIn", "Fade in (seconds)" }, { "FadeOut", "Fade out (seconds)" } }) do
            local rule = B.Number(prefix .. pair[1], pair[2], 0.35, 0, 2, 0.05)
            rule.enableKey = hover
            textDisplay[#textDisplay + 1] = rule
        end
    end
    for _, side in ipairs({ "enemy", "friendly" }) do
        TextVisibility(side .. "Name", "Show name")
        local anchors = { "Default position" }
        for _, label in ipairs(NS.AnchorLabels) do anchors[#anchors + 1] = label end
        textDisplay[#textDisplay + 1] = B.Choice(side .. "NameRelativeAnchor", "Anchor", 1, anchors)
        TextVisibility(side .. "HealthText", "Show health text")
        AddPlateTextStyle(textDisplay, side)
        AddPlateTextStyle(textDisplay, side .. "Cast")
        for _, suffix in ipairs({ "NameStyleOverride", "HealthTextStyleOverride", "CastStyleOverride" }) do
            textDisplay[#textDisplay + 1] = B.Bool(side .. suffix, "Use custom text style", false)
        end
        textDisplay[#textDisplay + 1] = B.Bool(side .. "NameShorteningOverride", "Use custom settings for this scope", false)
        local health = side .. "HealthText"
        local face = B.Font(health .. "Font", "Font")
        face.enableKey = health .. "StyleOverride"
        textDisplay[#textDisplay + 1] = face
        B.AddTextStyle(function(rule) textDisplay[#textDisplay + 1] = rule end, health)
        AddTextTint(textDisplay, side .. "HealthText", "Health text color")
        AddTextTint(textDisplay, side .. "LevelText", "Level text color")
        AddTextTint(textDisplay, side .. "CastText", "Cast text color")
        AddTextTint(textDisplay, side .. "CastTime", "Cast time color")
        AddTextTint(textDisplay, side .. "CastTarget", "Cast target color")
    end
    TextVisibility("enemyPowerText", "Show power text")
    textDisplay[#textDisplay + 1] = B.Number("friendlyHealthTextSize", "Font size", 0, 0, 32)
    textDisplay[#textDisplay + 1] = B.Choice("enemyPowerTextMode", "Power value", 1, { "Current value", "Current / maximum", "Percentage" })
    textDisplay[#textDisplay + 1] = B.Number("enemyPowerTextSize", "Font size", 10, 6, 32)
    textDisplay[#textDisplay + 1] = B.Choice("enemyPowerTextAnchor", "Anchor", 5, NS.AnchorLabels)
    textDisplay[#textDisplay + 1] = B.Number("enemyPowerTextOffsetX", "Power text X", 0, -POSITION_LIMIT, POSITION_LIMIT)
    textDisplay[#textDisplay + 1] = B.Number("enemyPowerTextOffsetY", "Power text Y", 0, -POSITION_LIMIT, POSITION_LIMIT)
    textDisplay[#textDisplay + 1] = B.Color("enemyPowerTextColor", "Power text color", "ffffff")
    B.AddTextStyle(function(rule) textDisplay[#textDisplay + 1] = rule end, "enemyPowerText")
    B.Section(id, "plateTextDisplay", "Text", textDisplay)
    local textLookReq = { key = "look", values = { [1] = true, [3] = true, [4] = true } }
    for _, rule in ipairs(textDisplay) do
        local key = rule.key
        rule.requiresChoice = rule.requiresChoice or textLookReq
        if key == "enemyPowerTextVisible" then rule.enableKey = "enemyPowerEnabled"
        elseif key:match("^enemyPowerText") and not rule.enableKey then rule.enableKey = "enemyPowerTextVisible" end
    end
end
AddTextDisplayRules()

local function AddCastPresentationRules()
    local cast = {}
    local castEnabledReq = { key = "enemyCastEnabled", values = { [1] = true, [2] = true } }
    for _, side in ipairs({ "enemy", "friendly" }) do
        local prefix = side .. "Cast"
        local function Add(rule, enable)
            rule.enableKey = enable or side
            rule.requiresChoice = castEnabledReq
            cast[#cast + 1] = rule
        end
        Add(B.Choice(prefix .. "WidthMode", "Width mode", 1, { "Nameplate width plus adjustment", "Same as health bar", "Manual width" }))
        local manual = B.Number(prefix .. "ManualWidth", "Manual width", 160, 30, 600)
        Add(manual)
        spec.rules[prefix .. "WidthDelta"].castWidthMode = 1
        manual.castWidthMode = 3
        Add(B.Number(prefix .. "IconZoom", "Icon zoom (%)", 100, 100, 200, 5))
        Add(B.Bool(prefix .. "IconBorder", "Show icon border", false))
        Add(B.Number(prefix .. "IconBorderSize", "Border thickness", 1, 1, 6), prefix .. "IconBorder")
        Add(B.Color(prefix .. "IconBorderColor", "Icon border color", "000000"), prefix .. "IconBorder")
        Add(B.Tooltip(B.Number(prefix .. "TimeSize", "Time text size", 0, 0, 48), "0 = same as the spell text."), prefix .. "TimeEnabled")
    end
    B.Section(id, "castPresentation", "Castbar", cast)
end
AddCastPresentationRules()

local nameTextRules = {
    B.Bool("nameFormattingEnabled", "Use name formats on nameplates", false),
    B.Bool("nameTextUseCustomSettings", "Use custom nameplate text settings", false),
}
for _, prefix in ipairs({ "enemy", "friendly" }) do
    -- Indices 3 and 4 are saved aliases. The menu shows the first two choices.
    nameTextRules[#nameTextRules + 1] = B.Choice(prefix .. "NameFormat", "Name format", 2,
        { "Full name", "Shorten protected names", "Full name", "Shorten protected names" })
    nameTextRules[#nameTextRules + 1] = B.Number(prefix .. "NameMaxChars", "Approx. name length", 12, 1, 40)
    nameTextRules[#nameTextRules + 1] = B.Choice(prefix .. "NameClipSide", "Keep characters from", 1,
        { "Beginning of name", "End of name" })
    nameTextRules[#nameTextRules + 1] = B.Bool(prefix .. "NameNoEllipsis", "Hide ellipsis", false)
    nameTextRules[#nameTextRules + 1] = B.Bool(prefix .. "NameColorEnabled", "Use custom name color", false)
    nameTextRules[#nameTextRules + 1] = B.Color(prefix .. "NameColor", prefix == "enemy" and "Enemy name color" or "Friendly name color", "ffffff")
end
nameTextRules[#nameTextRules + 1] = B.Bool("neutralNameColorEnabled", "Use custom name color", false)
nameTextRules[#nameTextRules + 1] = B.Color("neutralNameColor", "Neutral name color", "ffffff")
B.Section(id, "nameText", "Name formats and colors", nameTextRules)

local function BuildLooks()
    local appearance = { enemy = true, friendly = true, roleColors = true, castbar = true,
        enemyColors = true, auras = true, signals = true, nativeTextures = true, frameOutline = true,
        highlightBorders = true, plateStatus = true, plateTextDisplay = true, castPresentation = true, nameText = true }
    local candies, mapko = {}, {}
    local visual = { nativeStyle = true, nativeSize = true, barGeometry = true, auraClickthrough = true,
        hideHealthBarBorders = true, targetScaleEnabled = true, targetScalePercent = true }
    if NS.Client.isForever then visual.levelAppearance = true end
    for key, rule in pairs(spec.rules) do
        local sizeOverride = rule.previewOnly and key:match("SizeOverride$")
        if sizeOverride or visual[key] or appearance[rule.section] and not rule.cvar
            and key ~= "enemyPreviewRole" and not key:match("^enemyPowerText") then
            candies[key], mapko[key], visual[key] = rule.default, rule.default, true
        end
        if sizeOverride then native[key] = rule.default end
    end
    local fontRoot = "Interface\\AddOns\\MSUF_Suite_Skin\\Media\\Fonts\\"
    local overrides = {
        barGeometry = 2, auraClickthrough = true, enemyLevelEnabled = false,
        enemyNameFont = fontRoot .. "Expressway ExtraBold.ttf", enemyCastFont = fontRoot .. "Expressway ExtraBold.ttf",
        friendlyNameFont = fontRoot .. "Expressway Regular.ttf", friendlyCastFont = fontRoot .. "Expressway Regular.ttf",
        friendlyRealm = 3, enemyAurasOffsetX = 3, enemyAurasOffsetY = 1,
        enemyCastTextOffsetX = 7, enemyCastTextOffsetY = 13,
        enemyCastTimeOffsetX = -33, enemyCastTimeOffsetY = 1,
        enemyControlAuraOffsetX = -29, enemyControlAuraOffsetY = 22,
        enemyRaidIconOffsetX = -20, enemyTargetOffsetX = 1, enemyTargetOffsetY = 1,
    }
    for key, value in pairs(overrides) do mapko[key] = value end
    for key, value in pairs(mapko) do spec.rules[key].default = value end
    spec.rules.enemyPreviewRole.default = 4
    -- Shared is the factory default. Explicitly selecting a skin applies its own highlights.
    candies.highlightAggroOverride, mapko.highlightAggroOverride = true, true
    -- Jundies Plater 12.0.9-127 scales 135 x 15 health and 135 x 7 casts by 1.4.
    -- Modern / Medium starts at 206 x 20. Leave room for both the health value and percentage.
    local expressway = fontRoot .. "Expressway Regular.ttf"
    candies.enemyNameFont, candies.enemyCastFont, candies.friendlyNameFont = expressway, expressway, expressway
    candies.enemyNameSize, candies.enemyHealthTextSize, candies.enemyCastSize, candies.friendlyNameSize = 13, 10, 12, 13
    candies.barGeometry, candies.enemyHealthWidthDelta, candies.enemyHealthHeightDelta = 2, -17, 1
    candies.enemyOutlineMode, candies.friendlyOutlineMode = 3, 4
    candies.nativeHealthFillTexture, candies.nativeCastFillTexture, candies.nativeCastBackgroundTexture = "Solid", "Solid", "Solid"
    candies.highlightTarget, candies.highlightFocus, candies.highlightBorderSize, candies.selectionFocusColor = true, true, 4, "00fff5"
    candies.mouseoverHighlight, candies.selectionDim, candies.selectionDimPercent = true, 2, 25
    candies.enemyCastWidthMode, candies.enemyCastHeight, candies.enemyCastSpellTarget = 2, 10, true
    candies.nativeCastFillColor, candies.nativeCastLockedColor = "ffff00", "cc4d4d"
    candies.friendlyQuestMarker = true
    -- Jundies Plater 12.0.9-127 uses unit types, not an NPC ID list. Keep the
    -- teal focus from Twilight's layout distinct from the magenta boss fill.
    candies.enemyCasterColor, candies.enemyNeutralColor, candies.enemyTappedColor = "00d1ff", "ffcb35", "777777"
    candies.enemyFocusColor, candies.enemyTankModeColor, candies.enemyOtherTankColor = "0dd19e", "be301d", "8080ff"
    spec.look = { key = "look", presets = { [1] = candies, [2] = native, [4] = mapko }, visualKeys = visual, custom = 3 }
end
BuildLooks()
