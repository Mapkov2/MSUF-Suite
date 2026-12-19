local _, P = ...
local Action = P.EditorPageAction

local hudTargets = {}
-- The HUD tabs after "All HUD" (Pages/HUD/HUDOverview.lua) in top-bar order: the registry each tab attaches, its short
-- label (tab, title, reset) and its full name (search words). Each client lists only its own (client).
P.HUDRegistryTabs = {
    { id = "objectives", registry = "objectives", label = "Quest tracker", name = "Objective Tracker", preview = true },
    { id = "announcements", registry = "announcements", label = "Announcements", name = "Announcements", preview = true },
    { id = "questProgress", registry = "questProgress", label = "Quest progress", name = "Quest Progress Notices", preview = true },
    { id = "xpBar", registry = "xpBar", label = "Experience bar", name = "Experience Bar", preview = true },
    { id = "skyriding", registry = "skyriding", label = "Skyriding", name = "Skyriding HUD", preview = true, client = "retail" },
    { id = "afkScreen", registry = "afkScreen", label = "AFK screen", name = "AFK Screen", preview = true },
    { id = "lootToastFilter", registry = "lootToastFilter", label = "Loot notice", name = "Filtered Loot Notice", preview = true },
    { id = "hudVisibility", registry = "hudVisibility", label = "Fade out", name = "HUD Visibility", preview = true },
    { id = "planningTools", registry = "planningTools", label = "Planner", name = "Adventure Planner", preview = true },
    { id = "characterPanel", registry = "characterPanel", label = "Character", name = "Character Panel", preview = true },
    { id = "flightTimer", registry = "flightTimer", label = "Flight timer", name = "Flight Route Timer", preview = true, client = "forever" },
}
for _, tab in ipairs(P.HUDRegistryTabs) do
    local function Forward(method)
        return function(...)
            if not P.LoadEditors() then return end
            for _, target in ipairs(P.HUDMenu.ResetTargets) do
                if target.key == "suite_hud:" .. tab.id then return target[method](...) end
            end
        end
    end
    hudTargets[#hudTargets + 1] = { key = "suite_hud:" .. tab.id, title = tab.label, ownerPage = "suite_hud",
        canReset = Forward("canReset"), resetPage = Forward("resetPage"),
        prepareReset = tab.id == "characterPanel" and Forward("prepareReset") or nil }
end

P.DeclarePage({ key = "suite_actionbars", label = "Action Bars", title = "Action Bars", build = Action("suite_actionbars", "build"), icon = { 2, 2 },
    nav = "interface", navOrder = 1,
    aliases = { "actionbars", "action_bars", "bars_suite" } })

P.DeclarePage({ key = "suite_minimap", label = "Minimap", title = "Minimap", build = Action("suite_minimap", "build"), icon = { 2, 0 },
    nav = "interface", navOrder = 2,
    aliases = { "minimap", "map" } })

P.DeclarePage({ key = "suite_damageMeter", label = "Damage Meter", title = "Damage Meter", build = Action("suite_damageMeter", "build"), icon = { 7, 0 },
    nav = "interface", navOrder = 3,
    aliases = { "damage_meter", "damagemeter", "meter", "dps", "details", "skada", "recount" } })

P.DeclarePage({ key = "suite_bags", label = "Bags", title = "Bags", build = Action("suite_bags", "build"), icon = { 3, 2 },
    nav = "interface", navOrder = 4,
    aliases = { "bags", "bag", "inventory", "itemlevel", "item_level" } })

P.DeclarePage({ key = "suite_dataTexts", label = "Data Bars", title = "Data Bars", build = Action("suite_dataTexts", "build"), icon = { 5, 2 },
    nav = "interface", navOrder = 6,
    aliases = { "datatext", "datatexts", "data bars", "info bar", "system info" } })

P.DeclarePage({ key = "suite_devMode", label = "Dev Mode", title = "Dev Mode", build = Action("suite_devMode", "build"), reset = false,
    icon = { 4, 2 }, nav = "general", navOrder = 4,
    aliases = { "dev mode", "developer mode", "taint", "taintlog", "secret values", "entwicklermodus" } })

P.DeclarePage({ key = "suite_qualityOfLife", label = "Quality of Life", title = "Quality of Life",
    build = Action("suite_qualityOfLife", "build"), notice = Action("suite_qualityOfLife", "notice"), icon = { 7, 1 },
    nav = "general", navOrder = 1,
    aliases = { "qol", "qualityoflife", "quality_of_life", "actiontracker", "actions", "casts", "merchant",
        "itemlevel", "vault", "lootspec", "loot", "quests", "combatlog", "logging", "comfort",
        "innervate", "whisper", "durability", "repairwarning", "battleres", "brez",
        "combatres", "groupfinder", "keys", "keystone", "bloodlust" } })

P.HUDPageAliases = {
    "objectives", "objective tracker", "mythic plus", "announcements", "events", "afk", "hud",
    "quest progress", "quest notices",
    "suite_characterPanel", "character", "character panel", "inspect", "paperdoll", "reputation", "currency",
    "suite_planningTools", "planner", "adventure", "weekly", "preparation", "loadouts", "raid", "goals", "lfg", "notes",
    "experience bar", "exp bar", "erfahrungsleiste", "skyriding", "flight timer", "loot notice",
    "experience", "xpbar", "xp", "vigor", "secondwind",
}
P.DeclarePage({ key = "suite_hud", label = "HUD", title = "HUD", build = Action("suite_hud", "build"), icon = { 7, 1 },
    nav = "interface", navOrder = 7,
    resetTargets = hudTargets, resolveResetKey = Action("suite_hud", "resolveResetKey"),
    aliases = P.HUDPageAliases })

P.DeclarePage({ key = "suite_buffReminders", label = "Buff Reminders", title = "Buff Reminders",
    build = Action("suite_buffReminders", "build"), icon = { 7, 1 },
    nav = "combat", navOrder = 3,
    aliases = { "buffreminders", "buffs", "reminders", "consumables", "poisons", "deadly poison", "instant poison" } })

P.DeclarePage({ key = "suite_chat", label = "Chat", title = "Chat", build = Action("suite_chat", "build"), icon = { 4, 0 },
    nav = "interface", navOrder = 5,
    aliases = { "chat", "chatframes", "chatframe" } })

P.DeclarePage({ key = "suite_nameplates", label = "Nameplates", title = "Nameplates", build = Action("suite_nameplates", "build"), icon = { 7, 0 },
    nav = "combat", navOrder = 1,
    aliases = { "nameplate", "plates", "enemynameplates", "friendlynameplates" } })

P.DeclarePage({ key = "suite_cooldownManager", label = "Cooldown Manager", title = "Cooldown Manager",
    build = Action("suite_cooldownManager", "build"), icon = { 1, 1 },
    nav = "combat", navOrder = 2, resetPage = Action("suite_cooldownManager", "resetPage"),
    aliases = { "cdm", "cooldowns", "cooldown manager", "tracked buffs", "received buffs", "buffs", "buff bars", "timer bars", "ccm" } })

P.DeclarePage({ key = "suite_tooltips", label = "Tooltips", title = "Tooltips", build = Action("suite_tooltips", "build"),
    resetPage = Action("suite_tooltips", "resetPage"), icon = { 4, 0 }, nav = "style", navOrder = 2, aliases = { "suite_tooltips", "tooltipids" } })

P.DeclarePage({ key = "suite_shapes", label = "Shapes", title = "Shapes", build = Action("suite_shapes", "build"), reset = false,
    icon = { 6, 1 }, nav = "style", navOrder = 0,
    aliases = { "shapes", "shape", "rounded", "round", "slanted", "slant", "corners", "pill", "angled" } })

P.DeclarePage({ key = "suite_skin", label = "Skinning", title = "Skinning",
    build = Action("suite_skin", "build"), notice = Action("suite_skin", "notice"), icon = { 4, 1 },
    nav = "style", navOrder = 1,
    aliases = { "suite_skin", "mapkoskin", "skinning" } })

