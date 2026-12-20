local _, NS = ...
-- One shape for the whole UI (STYLE > Shapes): the global family, the strength of each family (Roundness, Slant
-- strength: five steps each) and the slant lean, and the Suite's shape targets; a target whose page shows the Shape
-- row has its own "Shape" setting (uiShape) on the module that owns it. NS.Shape (Core/Shape.lua) resolves them.
-- Saved profiles store the choice indexes, so these orders never change.
local B = NS.CatalogBuild.ForAddon("MSUF_Suite")
local ID = "shapes"
local OWN = { "Like everything", "Square", "Rounded", "Slanted" }

-- Settings only: no runtime, never enabled, kept out of the module count and list (Menu.lua, InstallerModules.lua).
local spec = B.Module(ID, {
    title = "Shapes", page = "suite_shapes",
    description = "One shape for windows, buttons, bars and icons of every module.",
    settingsOnly = true, optIn = true, defaultEnabled = false,
})
spec.rules.enabled.hidden = true
-- The module never turns on, so its settings are edited while it is off (STYLE > Shapes, Skinning's Shape rows).
B.Section(ID, "shapes", "Shapes", {
    B.Choice("family", "Shape", 1, { "Square", "Rounded", "Slanted" }),
    B.Choice("roundness", "Roundness", 3, { "Subtle", "Light", "Medium", "Bold", "Strong" }),
    B.Choice("slant", "Slant strength", 3, { "Gentle", "Light", "Medium", "Bold", "Steep" }),
    B.Choice("lean", "Slant lean", 1, { "Cut top left and bottom right", "Cut top right and bottom left" }),
    B.Choice("windowsShape", "Windows and menus", 1, OWN),
    B.Choice("controlsShape", "Buttons and switches", 1, OWN),
    -- MSUF's aura icons (Core/Shape.lua's aura row): their shape lives in MSUF; this choice steers it.
    B.Choice("aurasShape", "Aura icons (MSUF)", 1, OWN),
}, { editWhileOff = true })
spec.rules.roundness.requiresChoice = { key = "family", values = { [2] = true } }
spec.rules.slant.requiresChoice = { key = "family", values = { [3] = true } }
spec.rules.lean.requiresChoice = spec.rules.slant.requiresChoice

-- The old Corner size (Small, Medium, Large) as the two strengths, the same look: Rounded 8/16/24 px windows and
-- bar strength 2/3/5 are Roundness 2/3/5; Slanted keeps its window cut (8/16/24 px is Slant strength 1/3/5), its bars
-- and icons take that step (lead decision D-S1).
local ROUNDNESS, SLANT = { 2, 3, 5 }, { 1, 3, 5 }
function NS.MigrateShapeStrengths(modules, db)
    local config = modules.shapes
    local size = type(config) == "table" and config.size
    if not ROUNDNESS[size] then return end
    config.roundness, config.slant, config.size = ROUNDNESS[size], SLANT[size], nil
    local state = type(db.moduleState) == "table" and db.moduleState.shapes
    local edited = type(state) == "table" and type(state.edited) == "table" and state.edited
    if edited and edited.size then edited.roundness, edited.slant, edited.size = true, true, nil end
end

-- The targets in the Shapes page's order. owner: the module whose `key` holds the target's own choice (a target
-- without key follows the global shape); row: the owner's page shows the Shape row (Options Menu/ShapeRow.lua), so
-- the owner gets that choice as uiShape; consumers: the modules that draw the target and refresh when its shape
-- changes (the skin gets the windows' and controls' shapes from Core/Shape.lua first; the windows' and controls'
-- consumers paint Suite windows and controls with the skin's geometry); legacy: the shape settings it had before
-- Shapes, as Lua patterns over the setting keys of `module` (default: the owner), matched at the first read
-- (Core/Shape.lua). A non-default legacy value keeps its element's shape and shows as the target's own shape: a
-- switch shows `on`, a choice its choice label, on = false only steers another setting. skin: the key lives in the
-- skin's settings under that table, set: the skin Theme function that writes it, default: the skin Geometry
-- function that gives its default (a look's own value is no own shape). section and
-- sectionTitle: the owner's settings section the row joins (a Quality of Life feature shows its sections). window:
-- a window-type module (ShapeArt.WindowFor): while Like everything, the Skin's Round all windows shows as its own.
NS.ShapeTargets = {
    { id = "windows", label = "Windows and menus", owner = ID, key = "windowsShape", page = "suite_skin",
        consumers = { "actionbars", "chat", "groupFinderTools", "mailRecipients", "keystoneReadyCheck",
            "socketGemSuggestions" },
        legacy = { { "roundWindows", on = "Rounded", skin = "geometry", set = "SetWindowRounding" } } },
    { id = "controls", label = "Buttons and switches", owner = ID, key = "controlsShape", page = "suite_skin",
        consumers = { "keystoneReadyCheck" },
        legacy = { { "controlShape", on = "Rounded", skin = "geometry", set = "SetGeometry", default = "LookControlShape" } } },
    { id = "nameplates", label = "Nameplates", owner = "nameplates", consumers = { "nameplates" },
        legacy = { { "RoundedHealth$", on = "Rounded" }, { "SlantedHealth$", on = "Slanted" },
            { "SlantedDirection$", on = false } }, row = true },
    { id = "actionbars", label = "Action bars", owner = "actionbars", consumers = { "actionbars" },
        legacy = { { "^buttonShape$" }, { "^bar%d+RoundButtons$", on = "Circle" }, { "^bar%d+BackgroundShape$" } },
        row = true },
    { id = "cooldownManager", label = "Cooldown manager", owner = "cooldownManager", consumers = { "cooldownManager" },
        legacy = { { "_iconShape$" } }, row = true },
    { id = "buffReminders", label = "Buff reminders", owner = "buffReminders", consumers = { "buffReminders" },
        legacy = { { "^iconShape$" } }, row = true },
    { id = "damageMeter", label = "Damage meter", owner = "damageMeter", consumers = { "damageMeter" }, legacy = {},
        row = true },
    { id = "dataTexts", label = "Data bars", owner = "dataTexts", consumers = { "dataTexts" }, legacy = {}, row = true },
    { id = "bags", label = "Bags", owner = "bags", consumers = { "bags" }, legacy = {}, row = true, window = true },
    { id = "chat", label = "Chat", owner = "chat", consumers = { "chat", "chatMessenger" },
        legacy = { { "^panelRound$", on = "Rounded" } }, row = true, extra = "inputShape" },
    { id = "minimap", label = "Minimap", owner = "minimap", consumers = { "minimap" }, legacy = { { "^shape$" } },
        row = true },
    { id = "tooltips", label = "Tooltips", owner = "tooltipAppearance", consumers = { "tooltipAppearance" },
        legacy = {}, row = true },
    { id = "hud", label = "HUD (XP bar, objectives)", owner = "objectives", legacy = {}, row = true,
        consumers = { "xpBar", "reputationBar", "objectives", "announcements", "questProgress", "combatStatsHUD",
            "skyriding", "flightTimer", "navigationHUD", "durabilityAlert", "loadoutReminder",
            "dungeonPortals" } },
    { id = "loot", label = "Loot and toasts", owner = "lootWindow", legacy = {}, row = true,
        section = "loot_window", sectionTitle = "Loot window",
        consumers = { "lootWindow", "lootRolls", "lootToastFilter", "bnetToast" } },
    { id = "character", label = "Character panel", owner = "characterPanel", legacy = {}, row = true, window = true,
        consumers = { "characterPanel" } },
    { id = "groupFinder", label = "Group finder", owner = "groupFinderTools", consumers = { "groupFinderTools" },
        legacy = {}, row = true, window = true, section = "group_finder_tools", sectionTitle = "Search filters" },
    -- A battle res card the user sized, moved, thickened or textured keeps today's square art (BattleRes.lua).
    { id = "combat", label = "Combat helpers", owner = "castEnhancements", row = true,
        legacy = { { "^background[WHXY]", module = "battleRes", on = "Square" },
            { "^border[WHXY]", module = "battleRes", on = "Square" },
            { "^borderThickness$", module = "battleRes", on = "Square" },
            { "^borderTexture$", module = "battleRes", on = "Square" } },
        section = "cast_extras", sectionTitle = "Party castbars and spell colors",
        consumers = { "castEnhancements", "enemyCastStack", "procAlerts", "battleRes", "groupBloodlust", "innervateCue",
            "combatMovementCue", "combatPetStatus", "actionTracker" } },
}

for _, target in ipairs(NS.ShapeTargets) do
    local owner = assert(NS.SuiteCatalog[target.owner], "unknown shape owner " .. target.owner)
    target.page = target.page or owner.page or "suite_" .. target.owner
    if target.row then
        local rule = B.Add(target.owner, B.Choice("uiShape", "Shape", 1, OWN), target.section, target.sectionTitle)
        -- Other modules draw the target too, so the choice stays editable while its owner is off.
        rule.editWhileOff = #target.consumers > 1 or nil
        target.key = rule.key
    end
    for _, consumer in ipairs(target.consumers) do
        assert(NS.SuiteCatalog[consumer], "unknown shape consumer " .. consumer)
    end
    for _, entry in ipairs(target.legacy) do
        assert(entry.skin or NS.SuiteCatalog[entry.module or target.owner], "unknown legacy module " .. tostring(entry.module))
    end
end
