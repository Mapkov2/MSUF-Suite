local _, NS = ...
local B, X = NS.CatalogBuild.ForAddon("MSUF_Suite_Nameplates"), NS.NameplateExtensions
local id = "nameplates"

local function Enabled(rule, key)
    rule.enableKey = key
    return rule
end

local function AddBarFinishRules(key, enabled, strength, color, gloss, glossStrength)
    local rules = {
        enabled, strength, color,
        B.Bool(key .. "DirLeft", "Gradient left", false),
        B.Bool(key .. "DirRight", "Gradient right", true),
        B.Bool(key .. "DirUp", "Gradient up", false),
        B.Bool(key .. "DirDown", "Gradient down", false),
    }
    for i = 2, #rules do rules[i].enableKey = rules[1].key end
    rules[#rules + 1] = gloss
    rules[#rules + 1] = Enabled(glossStrength, gloss.key)
    for _, rule in ipairs(rules) do
        rule.requiresChoice = { key = "look", values = { [1] = true, [3] = true, [4] = true } }
    end
    B.Section(id, "barGradients", "Bar gradient", rules)
end
AddBarFinishRules("healthGradient", B.Bool("healthGradientEnabled", "Health gradient", false),
    B.Number("healthGradientStrength", "Health gradient strength (%)", 45, 0, 100, 5),
    B.Color("healthGradientColor", "Health gradient color", "000000"),
    B.Bool("healthGlossEnabled", "Health gloss", false),
    B.Number("healthGlossStrength", "Health gloss strength", 50, 0, 100, 5))
AddBarFinishRules("powerGradient", B.Bool("powerGradientEnabled", "Power gradient", false),
    B.Number("powerGradientStrength", "Power gradient strength (%)", 45, 0, 100, 5),
    B.Color("powerGradientColor", "Power gradient color", "000000"),
    B.Bool("powerGlossEnabled", "Power gloss", false),
    B.Number("powerGlossStrength", "Power gloss strength", 50, 0, 100, 5))

B.Section(id, "barGradients", "Textures and gradient", {
    B.Bool("barsOverride", "Use custom settings for this scope", false),
    B.Bool("barsOverrideSaved", "Custom", false),
    B.Texture("powerFillTexture", "Power bar texture"),
    B.Texture("powerBackgroundTexture", "Power background texture"),
})
local plateRules = NS.SuiteCatalog[id].rules
plateRules.barsOverrideSaved.hidden = true

local casting = {
    B.Bool("interruptFeedbackEnabled", "Customize interrupted-cast feedback", false),
    Enabled(B.Bool("interruptFeedbackShared", "Use shared interrupt color and duration", true), "interruptFeedbackEnabled"),
    Enabled(B.Number("interruptFeedbackDuration", "Interrupted feedback duration (seconds)", 1.2, .1, 5, .1), "interruptFeedbackEnabled"),
    Enabled(B.Color("interruptFeedbackColor", "Interrupted feedback color", "ff5050"), "interruptFeedbackEnabled"),
    Enabled(B.Color("interruptTextColor", "Interrupted text color", "ffffff"), "interruptFeedbackEnabled"),
    Enabled(B.Bool("interruptFeedbackFlash", "Flash interrupted-cast feedback", false), "interruptFeedbackEnabled"),
    Enabled(B.Bool("interruptFeedbackWho", "Show who interrupted the cast", true), "interruptFeedbackEnabled"),
}
casting[3].disabledBy, casting[4].disabledBy = "interruptFeedbackShared", "interruptFeedbackShared"
for _, prefix in ipairs({ "enemy", "friendly" }) do
    casting[#casting + 1] = B.Choice(prefix .. "NameDuringCast", prefix == "enemy" and "Enemy name while casting" or "Friendly name while casting",
        1, { "Keep name visible", "Dim name", "Hide name" })
    casting[#casting + 1] = B.Number(prefix .. "NameCastAlpha",
        prefix == "enemy" and "Enemy casting-name opacity (%)" or "Friendly casting-name opacity (%)", 35, 0, 100, 5)
    casting[#casting + 1] = B.Bool(prefix .. "CastForeground",
        prefix == "enemy" and "Draw enemy castbar in foreground" or "Draw friendly castbar in foreground", false)
    casting[#casting + 1] = B.Choice(prefix .. "CastIconRelativeAnchor",
        prefix == "enemy" and "Enemy spell-icon anchor" or "Friendly spell-icon anchor", 1, X.CastIconAnchors)
    casting[#casting + 1] = B.Choice(prefix .. "RaidRelativeAnchor",
        prefix == "enemy" and "Enemy raid-marker anchor" or "Friendly raid-marker anchor", 1, X.RaidAnchors)
    casting[#casting].enableKey = prefix .. "RaidIcon"
end
B.Section(id, "castExtensions", "Cast feedback and relative anchors", casting)

local identity = {}
for _, prefix in ipairs({ "enemy", "friendly" }) do
    identity[#identity + 1] = B.Choice(prefix .. "IdentityIcons",
        prefix == "enemy" and "Enemy player icons" or "Friendly player icons", 1, X.IdentityIcons)
    identity[#identity + 1] = B.Number(prefix .. "IdentityIconSize",
        prefix == "enemy" and "Enemy player icon size" or "Friendly player icon size", 14, 8, 40)
    identity[#identity + 1] = B.Bool(prefix .. "IdentityIconRight", "Right of name", false)
    identity[#identity + 1] = B.Number(prefix .. "IdentityIconX",
        prefix == "enemy" and "Enemy player icon X" or "Friendly player icon X", -3, -2048, 2048)
    identity[#identity + 1] = B.Number(prefix .. "IdentityIconY",
        prefix == "enemy" and "Enemy player icon Y" or "Friendly player icon Y", 0, -2048, 2048)
end
B.Section(id, "plateIdentity", "Player identity icons", identity)

local nameDisplay = {
    B.Tooltip(B.Number("enemyNameMaxWidth", "Enemy name maximum width", 0, 0, 400), "0 uses the current layout."),
    B.Tooltip(B.Number("friendlyNameMaxWidth", "Friendly name maximum width", 0, 0, 400), "0 uses the current layout."),
    B.Bool("nameplateNpcLastWord", "Show the last word of NPC names", false),
}
if NS.Client.isForever then
    nameDisplay[#nameDisplay + 1] = B.Bool("nameplateFirstNameOnly", "Show only player first names", false)
else
    nameDisplay[#nameDisplay + 1] = B.Bool("enemyHideRealm", "Hide realm names", false)
end
B.Section(id, "plateNameDisplay", "Name display", nameDisplay)

-- These labels normally keep their own native fonts. Only an explicit override restyles them.
local labels = { B.Bool("labelTextEnabled", "Use custom text style", false) }
B.AddTextStyle(function(rule)
    labels[#labels + 1] = Enabled(rule, "labelTextEnabled")
end, "labelText")
B.Section(id, "plateLabels", "Other text", labels)
-- Preserve imported keys while nameplates only offer shortening of protected names.
for _, rule in ipairs(nameDisplay) do rule.hidden = true end
B.Section(id, "plateHealthDisplay", "Health and level display", {
    B.Bool("nameplateHideMaxLevel", "Hide maximum-level numbers", false),
    B.Bool("nameplateHideIncomingHeals", "Hide incoming healing on nameplates", false),
})

B.Section(id, "platePvpMarkers", "PvP and group markers", {
    B.Bool("nameplateArenaNumbers", "Arena opponent numbers", false),
    B.Bool("nameplateArenaSpecs", "Arena specialization abbreviations", false),
    B.Bool("nameplateGroupPointer", "Arrow above group members", false),
    B.Tooltip(B.Bool("nameplateObjectives", "Show missing battleground objective icons", false),
        "Adds an icon for flag and orb carriers when Blizzard's own icon is hidden."),
    B.Number("nameplateMarkerSize", "Nameplate marker size", 18, 10, 44),
    B.Number("nameplateMarkerX", "Horizontal offset", 0, -2048, 2048),
    B.Number("nameplateMarkerY", "Nameplate marker Y", 4, -50, 80),
})

B.Section(id, "platePersonalDisplay", "Personal resource display", {
    B.Bool("nameplatePersonalEnabled", "Enable personal styling", true),
    Enabled(B.Choice("nameplatePersonalStyle", "Personal bar style", 1,
        { "Blizzard", "Suite texture", "Compact flat bars" }), "nameplatePersonalEnabled"),
    Enabled(B.Texture("nameplatePersonalTexture", "Personal status bar texture"), "nameplatePersonalEnabled"),
    Enabled(B.Choice("nameplatePersonalAuras", "Personal aura row", 1, { "Off", "Buffs", "Debuffs", "Buffs and debuffs" }), "nameplatePersonalEnabled"),
    Enabled(B.Number("nameplatePersonalAuraCount", "Personal auras per row", 6, 1, 12), "nameplatePersonalEnabled"),
    Enabled(B.Number("nameplatePersonalAuraSize", "Personal aura icon size", 20, 10, 40), "nameplatePersonalEnabled"),
})

do
    local rules = NS.SuiteCatalog[id].rules
    local auras = { key = "nameplatePersonalAuras", values = { [2] = true, [3] = true, [4] = true } }
    rules.nameplatePersonalTexture.requiresChoice = { key = "nameplatePersonalStyle", values = { [2] = true } }
    rules.nameplatePersonalAuraCount.requiresChoice = auras
    rules.nameplatePersonalAuraSize.requiresChoice = auras
end

B.Section(id, "combatExtensions", "Combat emphasis", {
    B.Bool("focusScaleEnabled", "Scale the focused nameplate", false),
    Enabled(B.Number("focusScalePercent", "Focus nameplate scale (%)", 110, 50, 200, 5), "focusScaleEnabled"),
    B.Bool("castingScaleEnabled", "Scale casting nameplates", false),
    Enabled(B.Number("castingScalePercent", "Casting nameplate scale (%)", 110, 50, 200, 5), "castingScaleEnabled"),
    B.Bool("focusReminderEnabled", "Remind me to focus casters and lieutenants", false),
    Enabled(B.Color("focusReminderColor", "Focus reminder color", "ffb833"), "focusReminderEnabled"),
    B.Bool("executePulseEnabled", "Pulse enemies below execute health", false),
    Enabled(B.Number("executePulsePercent", "Execute health threshold (%)", 20, 1, 99), "executePulseEnabled"),
    Enabled(B.Number("executePulseAlpha", "Execute pulse opacity (%)", 60, 0, 100, 5), "executePulseEnabled"),
    Enabled(B.Color("executePulseColor", "Execute pulse color", "ff3030"), "executePulseEnabled"),
})

local scopeLabels = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "Friendly NPC" }
for _, scope in ipairs(X.OpacityScopes) do
    local click, range = scope .. "ClickboxEnabled", scope .. "RangeEnabled"
    local rules = {
        B.Bool(click, "Customize the nameplate click area", false),
        Enabled(B.Number(scope .. "ClickboxWidth", "Click area width", 140, 20, 500), click),
        Enabled(B.Number(scope .. "ClickboxHeight", "Click area height", 40, 5, 200), click),
        B.Bool(range, "Fade nameplates by spell range", false),
        Enabled(B.Number(scope .. "RangeSpell", "Range-check spell ID", 0, 0, 10000000), range),
        Enabled(B.Number(scope .. "RangeAlpha", "Out-of-range opacity (%)", 40, 0, 100, 5), range),
        Enabled(B.Number(scope .. "RangeUnknownAlpha", "Unknown-range opacity (%)", 100, 0, 100, 5), range),
        Enabled(B.Bool(scope .. "RangeText", "Show in-range, out-of-range or unknown text", false), range),
        Enabled(B.Color(scope .. "RangeTextColor", "Range text color", "", X.RangeTextRGB), scope .. "RangeText"),
    }
    if scope == "friendly" or scope == "friendlyNpc" then
        rules[#rules + 1] = B.Bool(scope .. "PlateClickThrough", "Click through friendly nameplates", false)
    end
    B.Section(id, "plateInteraction", NS.Text("%s: %s"):format(NS.Text(scopeLabels[scope]), NS.Text("Click area and spell range")), rules)
end

B.Section(id, "threatDetail", "Threat warning detail", {
    Enabled(B.Bool("enemyThreatTransitionEnabled", "Separate orange threat warnings", false), "enemyRoleColors"),
    Enabled(B.Color("enemyThreatTransitionColor", "Orange threat warning", "ff9900"), "enemyThreatTransitionEnabled"),
})

local legacyContext = B.Bool("plateContextEnabled", "Customize nameplates by unit type and location", false)
local legacyNeutral = B.Bool("neutralNpcContextOverride", "Customize neutral visibility and opacity", false)
legacyContext.hidden, legacyNeutral.hidden = true, true
local context = { legacyContext, legacyNeutral, B.Bool("neutralNpcVisible", "Show neutral nameplates", true) }
for _, scope in ipairs(X.OpacityScopes) do
    context[#context + 1] = B.Bool(X.ContextKeys[scope], "Customize nameplates", false)
end
local nameOnly = { Enabled(B.Bool("enemyPlateNameClassColor", "Class color for player names", false), "enemyPlateNameOnly") }
for _, scope in ipairs({ "enemy", "neutral", "friendlyNpc" }) do
    local toggle = scope .. "PlateNameOnly"
    local color = B.Bool(scope .. "PlateNameTypeColor", "Color name by NPC type", false)
    if scope == "friendlyNpc" then
        color.requiresChoice = { key = "friendlyNPCs", values = { [X.NPC_PLATE_NAME_ONLY] = true } }
    else
        local choices = { "Health bars", "Name only" }
        if scope == "neutral" then
            choices[3], choices[4] = "Health bars for attackable units", "Name only for attackable units"
        end
        nameOnly[#nameOnly + 1] = B.Choice(toggle, "Display", false, choices)
        color.enableKey = toggle
    end
    nameOnly[#nameOnly + 1] = color
end
local neutralMode = B.Choice("neutralNameOnlyMode", "Display", 1,
    { "Name only", "Health bars for attackable units", "Name only for attackable units" })
neutralMode.hidden = true
nameOnly[#nameOnly + 1] = neutralMode
for _, scope in ipairs(X.OpacityScopes) do
    nameOnly[#nameOnly + 1] = B.Tooltip(B.Bool(scope .. "CenterName", "Auto center above unit", false),
        "Center the name above the unit in Health bars and Name only modes.")
end
B.Section(id, "plateNameOnly", "Name only", nameOnly)
for _, kind in ipairs(X.Kinds) do
    local key, label = kind.key, NS.Text(kind.label)
    local enabled = X.ContextKeys[X.OpacityScope(key)]
    context[#context + 1] = Enabled(B.Number(key .. "Opacity", NS.Text("%s opacity (%%)"):format(label), 100, 0, 100, 5), enabled)
    context[#context + 1] = Enabled(B.Number(key .. "Scale", NS.Text("%s scale (%%)"):format(label), 100, 50, 200, 5), enabled)
    context[#context + 1] = Enabled(B.Choice(key .. "CastVisibility", NS.Text("%s casting visibility"):format(label), 1,
        { "Always visible", "Visible while casting", "Visible while not casting" }), enabled)
    for _, location in ipairs(X.Contexts) do
        context[#context + 1] = Enabled(B.Bool(key .. location.key .. "Visible",
            NS.Text("Show %s in %s"):format(label, NS.Text(location.label)), true), enabled)
    end
end
B.Section(id, "plateContext", "Unit types and locations", context)

local enemyVisibility = {}
for _, condition in ipairs(X.EnemyConditions) do
    local rule = B.Bool(condition.key, condition.label, false)
    rule.client = condition.client
    if condition.replacedByHealth then
        rule.disabledBy = "enemyShowWhenInjured"
    end
    enemyVisibility[#enemyVisibility + 1] = rule
end
B.Section(id, "enemyLoadConditions", "Load Conditions", enemyVisibility)

for _, scope in ipairs(X.OpacityScopes) do
    local key = scope .. "Fade"
    local rules = {
        B.Number(key .. "Health", "Health foreground opacity (%)", 100, 0, 100, 5),
        B.Number(key .. "HealthBackground", "Health background opacity (%)", 100, 0, 100, 5),
        B.Bool(key .. "KeepText", "Keep text visible", false),
        B.Bool(key .. "KeepPrediction", "Keep absorbs and prediction visible", false),
        B.Bool(key .. "OutOfCombat", "Fade nameplates out of combat", false),
        Enabled(B.Number(key .. "OutOfCombatAlpha", "Out of combat opacity (%)", 50, 0, 100, 5), key .. "OutOfCombat"),
    }
    if scope == "enemy" or scope == "neutral" then
        rules[#rules + 1] = B.Tooltip(B.Bool(key .. "NotInPull", "Fade enemies outside the pull", false),
            "While in combat, dim idle NPCs except your target and focus.")
        rules[#rules + 1] = Enabled(B.Number(key .. "NotInPullAlpha", "Not in pull opacity (%)", 35, 10, 100, 5), key .. "NotInPull")
        rules[#rules + 1] = Enabled(B.Number(key .. "Power", "Resource foreground opacity (%)", 100, 0, 100, 5), "enemyPowerEnabled")
        rules[#rules + 1] = Enabled(B.Number(key .. "PowerBackground", "Resource background opacity (%)", 100, 0, 100, 5), "enemyPowerEnabled")
    end
    B.Section(id, "plateOpacity", "Opacity", rules)
end

for _, scope in ipairs(X.OpacityScopes) do
    local sectionTitle = NS.Text("%s: %s"):format(NS.Text(scopeLabels[scope]), NS.Text("Status icons"))
    for source = X.FirstTextSource, X.LastTextSource do
        local key = X.TextKey(scope, source)
        local item = X.TextIndicators[source]
        local label = NS.Text(item.label)
        local rules = {
            B.Bool(key, NS.Text("Show %s"):format(label), false),
            B.Choice(key .. "Anchor", NS.Text("%s anchor"):format(label), item.anchor, X.TextAnchors),
            B.Number(key .. "X", NS.Text("%s X"):format(label), 0, -2048, 2048),
            B.Number(key .. "Y", NS.Text("%s Y"):format(label), item.y, -2048, 2048),
            B.Number(key .. "Size", NS.Text("%s size"):format(label), 10, 6, 48),
            B.Color(key .. "Color", NS.Text("%s color"):format(label), "ffffff"),
            B.Bool(key .. "Unknown", "Show a question mark when data is unavailable", false),
        }
        if item.layer then rules[#rules + 1] = B.Number(key .. "Layer", NS.Text("%s layer"):format(label), item.layer, 0, 30) end
        local format = X.TextFormat(scope, source)
        if format then rules[#rules + 1] = B.Choice(key .. "Format", format.label, 1, format.choices) end
        B.Section(id, "plateExtraText", sectionTitle, rules)
    end
end

-- Older profiles used the texture or marker style as the switch. Partial imports
-- carry the inferred switch only when they carry its source setting.
local mouseoverSources = {}
for _, scope in ipairs(X.OpacityScopes) do
    mouseoverSources[scope .. "MouseoverTextureEnabled"] = scope .. "MouseoverTexture"
    mouseoverSources[scope .. "HoverPatternEnabled"] = scope .. "HoverPatternTexture"
    mouseoverSources[scope .. "MouseoverMarkerEnabled"] = scope .. "MouseoverMarkerStyle"
end
X.MouseoverSwitchSources = mouseoverSources
local spec = NS.SuiteCatalog[id]
local prepare = spec.prepareConfig
spec.prepareConfig = function(config, carried, currentPartial)
    if prepare then prepare(config) end
    X.SeparateContexts(config, carried, currentPartial)
    for enabled, source in pairs(mouseoverSources) do
        local value = config[source]
        if config[enabled] == nil and value ~= nil then
            if source:sub(-5) == "Style" then
                config[enabled] = type(value) == "number" and value > 1
            else
                config[enabled] = type(value) == "string" and value ~= ""
            end
            if carried and carried[source] then carried[enabled] = true end
        end
    end
end
-- Added after the legacy looks were captured. Every look must include the
-- neutral defaults so switching back to a preset also clears extensions.
local look = spec.look
for _, rule in ipairs(spec.controls) do
    if rule.section == "barGradients" then
        local key, value = rule.key, rule.default
        local override = key == "barsOverride" or key == "barsOverrideSaved"
        if override then value = true else look.visualKeys[key] = true end
        look.presets[1][key], look.presets[4][key] = value, value
    elseif rule.section == "castExtensions" or rule.section == "combatExtensions" or rule.section == "plateInteraction"
        or rule.section == "plateContext" or rule.section == "threatDetail" or rule.section == "plateIdentity"
        or rule.section == "plateExtraText" then
        look.visualKeys[rule.key] = true
        for _, preset in pairs(look.presets) do preset[rule.key] = rule.default end
    end
end
