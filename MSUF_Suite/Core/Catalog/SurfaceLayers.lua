local _, NS = ...
local B, catalog = NS.CatalogBuild, NS.SuiteCatalog

-- This list is the ownership boundary for the layer overview. Only name
-- actual Suite artwork, never a native window, edit handle or event driver.
-- A blank field denotes an owner that lays out multiple or lazy surfaces.
local function Add(id, key, label, field, child)
    local spec = catalog[id]
    local rule = B.Number(key, "MSUF layer", -1, -1, 30)
    B.Add(id, rule, nil, nil, { hidden = true })
    local rows = spec.hudLayers or {}
    spec.hudLayers = rows
    rows[#rows + 1] = { key = key, label = label, field = field, child = child }
end

-- Most modules have one persistent UIParent host. Its children retain
-- their internal order, even while the host is hidden between appearances.
for _, id in ipairs({
    "actionTracker", "announcements", "battlegroundTimers", "battleRes", "burningRushCue",
    "combatMovementCue", "combatPetStatus", "combatStatsHUD", "cursorEffects",
    "durabilityAlert", "enemyCastStack", "flightTimer", "glimmer", "groupBloodlust",
    "igniteTracker", "innervateCue", "loadoutReminder", "lootRolls", "lootToastFilter", "objectives",
    "powershiftPreview", "procAlerts", "questProgress", "reputationBar", "selfCombatText", "skyriding", "targetDistance",
}) do
    Add(id, "surfaceLayer", nil, "host")
end
Add("characterPanel", "inspectLayer", "Inspect", "inspectView", "frame")
Add("planningTools", "surfaceLayer", nil, "planningWindow")
Add("chat", "whisperLayer", "Whisper alert")
Add("chat", "sidebarLayer", "Button sidebar")
Add("chatMessenger", "surfaceLayer", "Window")
Add("chatMessenger", "launcherLayer", "Messenger button")
Add("hudVisibility", "alertLayer", nil, "anchor")
Add("innervateCue", "glowLayer", "Glow", "glow")
Add("buffReminders", "surfaceLayer", nil, "view", "host")
Add("groupDeathAlert", "surfaceLayer", nil, "screen")
Add("groupRaidShortcuts", "surfaceLayer", nil, "panel")
Add("floatingCombatText", "surfaceLayer", nil, "display", "parent")
Add("navigation", "surfaceLayer", nil, "view", "root")
Add("navigationHUD", "mapLayer", "Map overlay", "map", "frame")
Add("navigationHUD", "compassLayer", "Compass", "compass", "frame")
Add("lootWindow", "surfaceLayer", "Loot window", "window", "host")
Add("lootWindow", "feedLayer", "Loot feed", "feedView", "host")
Add("combatStatsHUD", "fpsLayer", "FPS", "fpsHost")
Add("cursorEffects", "trailLayer", "Smooth light trail", "trailHost")
Add("cursorEffects", "gcdLayer", "Global cooldown", "gcdHost")
Add("objectives", "questItemLayer", "Quest item", "questItemShortcut")
Add("damageMeter", "timerLayer", "Combat timer", "timerFrame")
Add("playerAuras", "buffBorderLayer", "Buff borders")
Add("playerAuras", "debuffBorderLayer", "Debuff borders")
Add("castEnhancements", "partyCastLayer", "Party castbars")
Add("cooldownManager", "assistIconLayer", "Assisted icon", "assistIconFrame")
Add("cooldownManager", "readyPulseLayer", "Ready pulse", "pulseFrame")

-- Runs once after Enable/Refresh, never from unit events or a paint loop.
-- A callback can have entered combat after the controller's initial check.
function NS.ApplyModuleLayers(id, instance, config, layers)
    if NS.IsCombatLocked() then NS.Suite.Queue(id) return end
    for i = 1, #layers do
        local row = layers[i]
        local frame = row.field and instance[row.field]
        if frame and row.child then frame = frame[row.child] end
        if frame then NS.ApplyHUDLayer(frame, config[row.key]) end
    end
end
