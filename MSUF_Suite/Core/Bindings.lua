local _, NS = ...
-- Labels for the key binding commands in Bindings.xml (loaded by the client
-- from the addon root). Suite bars 9/10 and the friendly NPC toggle need their
-- own commands; bars 1-8, stance and pet keep Blizzard's commands. MSUF's
-- Miscellaneous page (Core/KeyBindings.lua) and the game's messages about a
-- replaced key read these globals, so plain strings from the always-loaded
-- core are enough. Core/Catalog/ActionBars.lua loads
-- right before this file.
local Text = NS.Text

-- Friendly visibility belongs to Blizzard. Suite switches make deliberate
-- native changes; a normal skin refresh must not turn nameplates back on.
local FRIENDLY_SCOPES = {
    friendly = { key = "friendlySkinEnabled", cvar = "nameplateShowFriendlyPlayers" },
    friendlyNpc = { key = "friendlyNpcSkinEnabled", cvar = "nameplateShowFriendlyNpcs" },
}
local FRIENDLY_CVARS = {
    nameplateshowfriendlyplayers = "friendly", nameplateshowfriendlynpcs = "friendlyNpc",
}
local NPC_NAMES_ONLY = 4

-- World names stand in for friendly NPC plates with NPC Names only, and with
-- Name only while the module shows them in an instance: friendly plates there
-- are forbidden to addons (MSUF_Suite_Nameplates/CVars.lua NpcLock).
local function WorldNames(config, module)
    if config.friendlyNPCs == NPC_NAMES_ONLY then return true end
    module = module or NS.Suite.instances.nameplates
    return module ~= nil and module.active == true and module.friendlyNpcNamesOnly == true
end

local function FriendlyNativeValue(key)
    local value = C_CVar.GetCVar(key)
    if not NS.Public(value) or type(value) ~= "string" then return nil end
    local number = tonumber(value)
    if number then return number > 0 and "1" or "0" end
end

function NS.FriendlyNameplateShown(scope, config)
    if not NS.Public(scope) then return false end
    local spec = FRIENDLY_SCOPES[scope]
    if not spec then return false end
    config = config or NS.Suite.Config("nameplates")
    if config.enabled ~= true or config[spec.key] == false then return false end
    local key = scope == "friendlyNpc" and WorldNames(config) and "UnitNameNPC" or spec.cvar
    return FriendlyNativeValue(key) == "1"
end

function NS.CaptureFriendlyNameplates(module)
    if not module then return end
    local seen = module.friendlyVisibility or {}
    module.friendlyVisibility = seen
    for scope, spec in pairs(FRIENDLY_SCOPES) do
        local value = FriendlyNativeValue(spec.cvar)
        if value then seen[scope] = value end
    end
end

function NS.SetFriendlyNameplates(scope, on, values)
    if NS.InCombat() or not NS.Public(scope) or not NS.Public(on) then return false end
    local spec = FRIENDLY_SCOPES[scope]
    if not spec or type(on) ~= "boolean" or not FriendlyNativeValue(spec.cvar) then return false end
    if not NS.Public(values) or (values ~= nil and type(values) ~= "table") then return false end
    local settings = {}
    for key, value in pairs(values or {}) do settings[key] = value end
    settings[spec.key] = on
    local suite = NS.Suite
    if not NS.Public(settings.enabled) then return false end
    if suite.Config("nameplates").enabled ~= true and settings.enabled ~= true then return false end
    -- The native write belongs to the same change: the controller confirms it
    -- before the menu repaints. A module that does not run afterwards (it
    -- could not start, is unavailable or stopped after an error) or a value
    -- Blizzard refused restores the whole batch, so the profile never keeps a
    -- visibility it did not apply.
    return suite.SetMany("nameplates", settings, function()
        local module = suite.instances.nameplates
        if not module or not module.active then return false, suite.Status("nameplates") end
        local namesOnly = scope == "friendlyNpc" and WorldNames(suite.Config("nameplates"), module)
        local value = on and not namesOnly and "1" or "0"
        module.friendlyVisibility = module.friendlyVisibility or {}
        module.friendlyVisibility[scope] = value
        -- Instance world names temporarily mask a deliberate On. Keep
        -- the native baseline without flashing the forbidden plates on.
        if on and namesOnly then
            if not module.context:CVar(spec.cvar, "0") or FriendlyNativeValue(spec.cvar) ~= "0" then return false end
            local records = suite.CVarRecords("nameplates")
            records[spec.cvar].before = "1"
            suite.SetCVarRecords("nameplates", records)
            NS.CaptureFriendlyNameplates(module)
            return true
        end
        local committed = suite.CommitCVar("nameplates", spec.cvar, value)
        NS.CaptureFriendlyNameplates(module)
        return committed
    end)
end

local function FriendlySettings(settings, scope, value, module)
    settings[FRIENDLY_SCOPES[scope].key] = value == "1"
    -- Blizzard's explicit NPC On requests health bars instead of world names.
    if scope == "friendlyNpc" and value == "1" and WorldNames(module.config, module) then
        settings.friendlyNPCs = 2
    end
end

function NS.SyncFriendlyNameplates(module, event, key)
    if not module.active or module.friendlyVisibilityWriting or not NS.Public(key) then return false end
    local seen = module.friendlyVisibility
    if not seen then
        NS.CaptureFriendlyNameplates(module)
        return false
    end
    local pending = module.friendlyVisibilityPending
    if key ~= nil then
        if type(key) ~= "string" then return false end
        local scope = FRIENDLY_CVARS[key:lower()]
        if not scope then return false end
        local value = FriendlyNativeValue(FRIENDLY_SCOPES[scope].cvar)
        if not value or value == seen[scope] then return false end
        seen[scope] = value
        pending = pending or {}
        module.friendlyVisibilityPending = pending
        pending[scope] = value
    end
    if not pending or NS.InCombat(event) then return false end
    local settings, remaining = {}, nil
    for scope in pairs(pending) do
        local value = FriendlyNativeValue(FRIENDLY_SCOPES[scope].cvar)
        if value then
            seen[scope] = value
            FriendlySettings(settings, scope, value, module)
        else
            remaining = remaining or {}
            remaining[scope] = pending[scope]
        end
    end
    module.friendlyVisibilityPending = remaining
    if not next(settings) then return false end
    return NS.Suite.SetMany("nameplates", settings)
end

_G.BINDING_NAME_MSUFSUITE_TOGGLE_FRIENDLY_NPCS = Text("Toggle friendly NPC nameplates")
function NS.ToggleFriendlyNPCNameplates()
    if NS.InCombat() then
        NS.Print(Text("Not available in combat."))
        return false
    end
    local config = NS.Suite.Config("nameplates")
    if not config.enabled then return false end
    return NS.SetFriendlyNameplates("friendlyNpc", not NS.FriendlyNameplateShown("friendlyNpc", config))
end

-- The action bar settings that switch bar `index` off or on (`on` nil flips
-- it); nil when the bar already is that way. Off keeps the bar's mode in its
-- hidden ResumeVisibility setting, on brings that mode back. Shared by the
-- toggle bindings (ActionBars/Visibility.lua) and the options page switches.
function NS.ActionBarSwitchValues(config, index, on)
    local key, resume = "bar" .. index .. "Visibility", "bar" .. index .. "ResumeVisibility"
    local shared = "bar" .. index .. "UseGlobalVisibility"
    local NEVER = NS.ActionBarEnum.VISIBILITY.NEVER
    local mode = config[key]
    -- A bar that follows a shared Never is off too: on takes it out of that rule.
    local follows = config[shared] and config.globalVisibility == NEVER
    if on == nil then on = mode == NEVER or follows end
    if on then
        local values = mode == NEVER and { [key] = config[resume] } or follows and {} or nil
        if follows then values[shared] = false end
        return values
    end
    return mode ~= NEVER and { [key] = NEVER, [resume] = mode } or nil
end

_G.BINDING_HEADER_MSUFSUITE = "MSUF Suite"
-- Bindings.xml declares no headers any more; the feature inventory
-- (tools/suite_inventory_baseline.json) still counts these labels.
_G.BINDING_HEADER_MSUFSUITE_TOGGLES = Text("Action bars")
_G.BINDING_HEADER_MSUFSUITE_DAMAGEMETER = Text("Damage meter")
local toggleFormat = Text("Toggle %s")
for bar = 1, 12 do
    _G["BINDING_NAME_MSUFSUITE_TOGGLE_BAR" .. bar] = toggleFormat:format(Text(NS.ActionBarTitles[bar]))
end
_G.BINDING_NAME_MSUFSUITE_TOGGLE_DAMAGE_METER = Text("Toggle damage meter")
_G.BINDING_NAME_MSUFSUITE_RESET_DAMAGE_METER = Text("Reset damage meter")
_G.BINDING_NAME_MSUFSUITE_TOGGLE_FPS = Text("Toggle FPS display")
_G.BINDING_NAME_MSUFSUITE_QUICK_ACTIONS = Text("Toggle quick actions")
_G.BINDING_NAME_MSUFSUITE_TOGGLE_MAP_OVERLAY = Text("Toggle map overlay")
_G.BINDING_HEADER_MSUFSUITE_MINIMAP = Text("Minimap")
_G.BINDING_NAME_MSUFSUITE_TOGGLE_MINIMAP = Text("Toggle minimap")
_G.BINDING_NAME_MSUFSUITE_TOGGLE_MINIMAP_DRAWER = Text("Toggle addon button drawer")
_G.BINDING_HEADER_MSUFSUITE_LOOT_ROLLS = Text("Loot roll window")
_G.BINDING_NAME_MSUFSUITE_LOOT_ROLL_HISTORY = Text("Toggle loot roll history")
_G.BINDING_NAME_MSUFSUITE_LOOT_ROLL_RECENT = Text("Toggle recent loot rolls")
_G.BINDING_NAME_MSUFSUITE_LOOT_ROLL_LIST = Text("Toggle automatic roll lists")
_G.BINDING_NAME_MSUFSUITE_LOOT_ROLL_OPTIONS = Text("Open loot roll settings")

function NS.ToggleLootRollHistory(recent)
    local module = NS.Suite.instances.lootRolls
    if module and module.active then module:ToggleRollHistory(recent) end
end

function NS.ToggleLootRollLists()
    local suite = NS.Suite
    local module = suite.instances.lootRolls
    if not module or not module.active then return end
    if NS.InCombat() then return NS.Print(Text("Not available in combat.")) end
    suite.Set("lootRolls", "showParticipants", not module.config.showParticipants)
end

function NS.OpenLootRollSettings()
    return NS.Menu.Open("suite_qualityOfLife", "lootRolls")
end

-- The minimap is protected: both shortcuts refuse in combat. Hiding lasts
-- for this session; the Minimap page keeps the saved visibility. Each refused
-- press says why once (a binding fires on key down only).
local function MinimapShortcut(method)
    local suite = NS.Suite
    local map = suite.instances.minimap
    if map and map.active and not NS.InCombat() then return map[method](map) end
    NS.Print(Text(map and map.active and "Not available in combat." or "Enable the Suite minimap to use this shortcut."))
    return false
end
function NS.ToggleMinimap() return MinimapShortcut("ToggleShown") end
function NS.ToggleMinimapDrawer() return MinimapShortcut("ToggleDrawer") end
function NS.ToggleMapOverlay()
    local suite = NS.Suite
    local hud = suite.instances.navigationHUD
    if hud and hud.active then return hud:ToggleMap() end
    NS.Print(Text("Enable Map overlay and compass in Suite to use this shortcut."))
    return false
end
_G["BINDING_NAME_CLICK MSUFSuiteQuestItem:LeftButton"] = Text("Use tracked quest item")
_G["BINDING_NAME_CLICK MSUFSuiteQuestContinue:LeftButton"] = Text("Advance NPC dialogue")
_G["BINDING_NAME_CLICK MSUFSuiteFishing:LeftButton"] = Text("Cast Fishing or reel in")
_G["BINDING_NAME_CLICK MSUFSuiteFishingLure:LeftButton"] = Text("Apply fishing lure")
_G["BINDING_NAME_CLICK MSUFSuiteSelfBuff:LeftButton"] = Text("Cast next missing self-buff")
local buttonFormat = Text("%s button %d")
for bar = 9, 10 do
    local title = Text(NS.ActionBarTitles[bar])
    _G["BINDING_HEADER_MSUFSUITE_BAR" .. bar] = title
    for button = 1, 12 do
        _G["BINDING_NAME_MSUFSUITE_BAR" .. bar .. "_BUTTON" .. button] = buttonFormat:format(title, button)
    end
end
