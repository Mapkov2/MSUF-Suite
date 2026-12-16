local _, P = ...
-- The Buff Reminders editor registry (Suite editor pattern v2): every setting of the module in exactly one part
-- and group (BuffRemindersRegistryData.lua has the rows, Menu/EditorRegistry.lua the row format). A tile of the
-- tab "Reminders" is a part whose switch is its presence setting; the homes (BuffRemindersHomesData.lua) put
-- every part into a tab. No scopes: every row applies to ALL. P.EditorShell.Register makes the editor parts
-- at load, so the menu search finds every setting before the page was opened.
local function GroupTitles() return {
    "options", "Settings", "sound", "Sound",
} end

-- BEGIN REGISTRY TABLES
-- Old section ids (suite_buffReminders_<id>; composer and the module card too) -> "part group".
local function LegacyTable() return {
    appearance = "icons look",
    buffReminders_module = "module shown",
    classReminders = "classReminders shown",
    classVisibility = "kindClass shown",
    composer = "ownReminders options",
    consumableVisibility = "kindConsumable shown",
    demons = "demonChoiceWarning options",
    foreverConsumables = "foreverWellFed shown",
    personalVisibility = "kindPersonal shown",
    position = "place size",
    readycheck = "readyCheckIssues shown",
    recommended = "autoFood shown",
    tracking = "classBuff shown",
    visibility = "areas shown",
} end
-- Dropped settings: none. Every rule the old page showed has a part.
local function DroppedTable() return {} end
-- Conditions a setting works under (its hint field holds the code): none.
local function HintTable() return {} end
-- END REGISTRY TABLES

P.EditorShell.Register("buffReminders", {
    page = "suite_buffReminders", prefix = "suite_buffReminders_", global = "module",
    listGroups = {
        { id = "global", title = "Buff Reminders" },
        { id = "buffs", title = "Buffs" },
        { id = "classes", title = "Class and specialization buffs" },
        { id = "consumables", title = "Food, flask and weapon" },
        { id = "helpers", title = "Pet and helpers" },
        { id = "ready", title = "At a ready check" },
        { id = "icons", title = "Icons and place" },
        { id = "shown", title = "When shown" },
    },
    groupTitles = GroupTitles(),
    data = P.BuffRemindersRegistryData,
    legacy = LegacyTable, dropped = DroppedTable, hints = HintTable,
    homes = function() return P.BuffRemindersHomes() end,
}, P.BuffRemindersAdapter)
