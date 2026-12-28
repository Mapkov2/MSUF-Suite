local _, Suite = ...
local HostBridge = Suite.HostBridge

-- Bindings.xml hides every Suite command from the game's key binding page; MSUF's Miscellaneous page sets the keys,
-- one section per group. A host before MSUF.AddKeyBindings leaves saved keys working but cannot change them.
local host, Text = HostBridge.Namespace(), Suite.Text
local groups = {}
local function Add(id, title, commands)
    local group = { id = "suite_keys_" .. id, title = Text("Key bindings") .. ": " .. title, commands = commands }
    groups[#groups + 1] = group
    if host.AddKeyBindings then host.AddKeyBindings(group.id, group.title, commands) end
end
local function Numbered(command)
    local commands = {}
    for i = 1, 12 do commands[i] = command .. i end
    return commands
end
Add("suite", "MSUF Suite", {
    "MSUFSUITE_QUICK_ACTIONS",
    "MSUFSUITE_TOGGLE_FRIENDLY_NPCS",
    "MSUFSUITE_TOGGLE_MAP_OVERLAY",
    "MSUFSUITE_TOGGLE_MINIMAP",
    "MSUFSUITE_TOGGLE_MINIMAP_DRAWER",
    "MSUFSUITE_LOOT_ROLL_HISTORY",
    "MSUFSUITE_LOOT_ROLL_RECENT",
    "MSUFSUITE_LOOT_ROLL_LIST",
    "MSUFSUITE_LOOT_ROLL_OPTIONS",
    "MSUFSUITE_TOGGLE_DAMAGE_METER",
    "MSUFSUITE_RESET_DAMAGE_METER",
    "MSUFSUITE_TOGGLE_FPS",
    "CLICK MSUFSuiteQuestItem:LeftButton",
    "CLICK MSUFSuiteQuestContinue:LeftButton",
    "CLICK MSUFSuiteFishing:LeftButton",
    "CLICK MSUFSuiteFishingLure:LeftButton",
    "CLICK MSUFSuiteSelfBuff:LeftButton",
})
Add("bars", Text("Action bars"), Numbered("MSUFSUITE_TOGGLE_BAR"))
for bar = 9, 10 do
    Add("bar" .. bar, Text(Suite.ActionBarTitles[bar]), Numbered("MSUFSUITE_BAR" .. bar .. "_BUTTON"))
end
local character = {}
for _, list in ipairs({ Suite.CharacterBindings.Direct, Suite.CharacterBindings.Slots }) do
    for _, binding in ipairs(list) do character[#character + 1] = binding.command end
end
Add("character", Text("Character Panel"), character)

-- Every hidden command, MSUF's own included: { { id, title, commands }, ... }. An older host hides none.
function HostBridge.KeyBindingGroups() return host.KeyBindingGroups or groups end

function HostBridge.OpenKeyBindings(menu, group)
    if not host.AddKeyBindings then
        return Suite.Print(Suite.Text("Update MSUF to set this key."))
    end
    local section = "suite_keys_" .. group
    menu.SearchBridge.OpenSearchTarget("opt_misc", "", nil, nil, { accordion = { ["opt_misc:" .. section] = true } },
        { pageKey = "opt_misc", sectionId = section })
end
