local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_Nameplates")
local id = "nameplates"
local spec = NS.SuiteCatalog[id]
local rules = {
    B.Bool("questReactionColors", "Separate neutral and hostile quest colors", false),
    B.Color("questNeutralColor", "Neutral quest enemy", "ffa633"),
    B.Color("questHostileColor", "Hostile quest enemy", "ff4da6"),
    B.Bool("targetClassResource", "Show class resource on the target nameplate", false),
    B.Number("targetClassResourceWidth", "Class resource width", 100, 30, 300),
    B.Number("targetClassResourceHeight", "Class resource height", 5, 2, 30),
    B.Number("targetClassResourceY", "Class resource Y", -6, -200, 200),
    B.Bool("castHealthColors", "Color health while casting", false),
    B.Color("castHealthInterruptible", "Interruptible caster health", "4fb3ff"),
    B.Color("castHealthLocked", "Uninterruptible caster health", "f39200"),
    B.Bool("threatNameColor", "Use threat colors on the name", false),
    B.Bool("threatFrameColor", "Use threat colors on the health frame outline", false),
    B.Bool("castIconCombinedHeight", "Spell icon spans health and cast bars", false),
    B.Bool("castSeamLine", "Show a line between health and cast bars", false),
    B.Bool("targetUnitFrameResource", "Show class resource on the MSUF target frame", false),
    B.Number("targetUnitFrameResourceWidth", "Target frame resource width", 114, 30, 300),
    B.Number("targetUnitFrameResourceHeight", "Target frame resource height", 5, 2, 30),
    B.Number("targetUnitFrameResourceY", "Target frame resource Y", -8, -200, 200),
    B.Bool("enemySlantedHealth", "Slanted health bars", false),
    B.Choice("slantedDirection", "Cut direction", 1, { "Same as MSUF unit frames", "Right edge: lower corner",
        "Right edge: upper corner", "Left edge: lower corner", "Left edge: upper corner",
        "Both edges: lower corners", "Both edges: upper corners" }),
}
rules[#rules].hidden = true
rules[#rules + 1] = B.Bool("roundedHealth", "Rounded frame texture", false)
rules[1].enableKey = "enemyQuestColors"
for _, index in ipairs({ 2, 3 }) do rules[index].enableKey = "questReactionColors" end
for _, index in ipairs({ 5, 6, 7 }) do rules[index].enableKey = "targetClassResource" end
for _, index in ipairs({ 9, 10 }) do rules[index].enableKey = "castHealthColors" end
for _, index in ipairs({ 11, 12 }) do rules[index].enableKey = "enemyRoleColors" end
for _, index in ipairs({ 16, 17, 18 }) do rules[index].enableKey = "targetUnitFrameResource" end
-- Forever only: an opt-in dot row for the target frame's combo points.
local frameStyle = B.Tooltip(B.Choice("targetUnitFrameResourceStyle", "Target frame combo point style", 1,
    { "Segmented bars", "Illustrated dots" }),
    "Dots flash as points change and light up while all points are full.")
frameStyle.enableKey, frameStyle.hidden = "targetUnitFrameResource", not NS.Client.isForever or nil
rules[#rules + 1] = frameStyle
-- Read only for profile migration and for older hosts that still own this row here.
for index = 15, 18 do rules[index].hidden = true end
frameStyle.hidden = true
-- The type colors from MSUF's unit frames (HostBridge.UnitNPCKind): one NPC
-- palette for frames and plates. Focus, quest and threat colors stay.
local unitFrameColors = B.Tooltip(B.Bool("enemyUnitFrameColors", "Use MSUF unit frame NPC colors", true),
    "Focus, quest and threat colors still take priority.")
unitFrameColors.enableKey = "enemyRoleColors"
rules[#rules + 1] = unitFrameColors
-- While it is on, the plates' own type colors give way (HealthAppearance.lua).
for _, role in ipairs({ "Melee", "Caster", "Miniboss", "Boss", "Trivial", "Neutral", "Tapped" }) do
    spec.rules["enemy" .. role .. "Color"].disabledBy = "enemyUnitFrameColors"
end
local scopes = { enemy = "Enemy", neutral = "Neutral", friendly = "Friendly", friendlyNpc = "Friendly NPC" }
for _, scope in ipairs(NS.NameplateExtensions.OpacityScopes) do
    local label = NS.Text("%s: automatic class range spell"):format(NS.Text(scopes[scope]))
    local auto = B.Bool(scope .. "RangeAuto", label, false)
    auto.enableKey = scope .. "RangeEnabled"
    rules[#rules + 1] = auto
    spec.rules[scope .. "RangeSpell"].disabledBy = scope .. "RangeAuto"
end
B.Section(id, "plateExtras", "Extra nameplate features", rules)
local function AddToLooks(rule)
    spec.look.visualKeys[rule.key] = true
    for _, preset in pairs(spec.look.presets) do preset[rule.key] = rule.default end
end
for _, rule in ipairs(rules) do AddToLooks(rule) end
-- Candies has its own NPC palette. Set this before the enemy and neutral copies split.
spec.look.presets[1].enemyUnitFrameColors = false

-- The old keys remain readable while importing pre-category profiles.
local function PatternRules(prefix, label)
    return {
        B.Texture(prefix .. "Texture", NS.Text("%s pattern texture"):format(label)),
        B.Number(prefix .. "Alpha", NS.Text("%s pattern opacity (%%)"):format(label), 35, 0, 100, 5),
    }
end
for _, pattern in ipairs(NS.NameplateExtensions.Patterns) do
    local label = NS.Text(pattern.label)
    B.Section(id, "plateExtras", "Extra nameplate features", PatternRules(pattern.kind .. "Pattern", label), { hidden = true })
    for _, scope in ipairs(NS.NameplateExtensions.OpacityScopes) do
        local scoped = PatternRules(scope .. pattern.field, label)
        if pattern.kind == "hover" then
            local key = scope .. "HoverPatternEnabled"
            for _, rule in ipairs(scoped) do rule.enableKey = key end
            table.insert(scoped, 1, B.Bool(key, "Pattern", false))
        end
        B.Section(id, "plateHighlightPatterns", "Frame and highlights", scoped)
        for _, rule in ipairs(scoped) do AddToLooks(rule) end
    end
end

-- The previous editor offered the row on Enemy only. Seed a previously
-- untouched Neutral row once, without linking the two sets of controls.
function NS.MigrateNeutralClassResource(modules, db)
    local plates = modules.nameplates
    local states = db.moduleState
    local state = type(states) == "table" and states.nameplates
    local edited = type(state) == "table" and state.edited
    if type(plates) ~= "table" or type(edited) ~= "table" or not edited.enemyTargetClassResource
        or plates.enemyTargetClassResource ~= true or edited.neutralTargetClassResource
        or plates.neutralTargetClassResource == true then return end
    plates.neutralTargetClassResource = true
    for _, suffix in ipairs({ "Width", "Height", "Y" }) do
        local key = "neutralTargetClassResource" .. suffix
        local value = plates["enemyTargetClassResource" .. suffix]
        if value ~= nil and not edited[key] and (plates[key] == nil or plates[key] == spec.rules[key].default) then
            plates[key] = value
        end
    end
end
