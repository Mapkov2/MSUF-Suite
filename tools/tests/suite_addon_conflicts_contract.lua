-- The real catalog against other addons: a module steps aside for the addon that owns its job, and comes back when
-- that addon has the part switched off. The settings tables below are the ones those addons really publish.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local forever = arg[2] == "Forever"

local loaded, reported = {}, {}
securecallfunction = Support.Dispatcher(reported)
issecretvalue = function(value) return value == "secret" end
CreateFrame = function()
    return setmetatable({}, { __index = function() return function() end end })
end
MSUF_NS = { Client = { Family = "Mainline", Flavor = "Mainline", IsForever = forever, IsRetail = true,
    SupportsEvent = function() return true end }, L = {} }
MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = function() end, function() end
C_AddOns = {
    DoesAddOnExist = function() return true end,
    GetAddOnEnableState = function() return 2 end,
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
}
C_CVar = { GetCVar = function() return "1" end }
SlashCmdList = {}
UnitGUID = function() return "Player-1-00000001" end
local NS = Support.Load(root, "MSUF_Suite", {}, "Core/Suite.lua")

local function Owner(id) return NS.ModuleConflict(assert(NS.SuiteCatalog[id], id)) end
local function Expect(addon, ids, owned, why)
    loaded = { [addon] = true }
    for i = 1, #ids do
        local owner = Owner(ids[i])
        assert(owner == (owned and addon or nil),
            ("%s, %s: %s is owned by %s"):format(addon, why, ids[i], tostring(owner)))
    end
    loaded = {}
    for i = 1, #ids do assert(Owner(ids[i]) == nil, ids[i] .. " is owned without another addon") end
end

-- One job: loaded is the answer.
Expect("Bagnon", { "bags" }, true, "loaded")
Expect("Baggins", { "bags" }, true, "loaded")
Expect("TipTac", { "tooltipAppearance" }, true, "loaded")
Expect("TacoTip", { "tooltipAppearance" }, true, "loaded")
Expect("ElvUI", { "bags", "actionbars", "minimap", "chat", "nameplates" }, true, "loaded")

-- The module status names the owner, and is about the client again once the owner is gone.
loaded = { TipTac = true }
local ok, why = NS.Suite.Availability("tooltipAppearance")
assert(ok == false and why == "Managed by TipTac", "the module status does not name the owner: " .. tostring(why))
loaded = {}
ok, why = NS.Suite.Availability("tooltipAppearance")
assert(why ~= "Managed by TipTac", "the module stayed off without TipTac")

-- GW2 UI: a switch per part, read live.
local GW2 = { "bags", "actionbars", "minimap", "objectives", "chat", "lootRolls" }
Expect("GW2_UI", GW2, true, "settings not readable")
local settings = { skins = { lootRoll = { enabled = true } } }
for _, id in ipairs({ "bags", "actionbars", "minimap", "objectives", "chat" }) do settings[id] = { enabled = true } end
GW2_ADDON = { settings = settings }
Expect("GW2_UI", GW2, true, "every part on")
for _, id in ipairs(GW2) do
    local part = id == "lootRolls" and settings.skins.lootRoll or settings[id]
    part.enabled = false
    for _, other in ipairs(GW2) do Expect("GW2_UI", { other }, other ~= id, id .. " switched off") end
    part.enabled = "secret"
    Expect("GW2_UI", { id }, true, "a protected switch")
    part.enabled = true
end
settings.actionbars.barLayout = false
Expect("GW2_UI", { "actionbars" }, true, "without its bar layout it still skins the buttons")
Expect("GW2_UI", { "nameplates", "lootWindow", "floatingCombatText" }, false, "no such part")

-- SpartanUI: its own functions answer. One that raises is reported and keeps the plain meaning.
local system, enabled = "SpartanUI", { Minimap = true, Chatbox = true, Nameplates = true }
SUI = {
    GetModule = function(_, name) return assert(name == "Handler.BarSystem") and { GetEffectiveSystem = function() return system end } end,
    IsModuleEnabled = function(_, name) return enabled[name] == true end,
}
Expect("SpartanUI", { "actionbars", "minimap", "chat" }, true, "every part on")
Expect("SpartanUI", { "nameplates" }, forever, "plates on")
enabled.Nameplates = false
Expect("SpartanUI", { "nameplates" }, false, "plates off")
Expect("SpartanUI", { "objectives" }, false, "not listed")
system, enabled.Minimap = "WoW", false
Expect("SpartanUI", { "actionbars", "minimap" }, false, "switched off")
Expect("SpartanUI", { "chat" }, true, "still on")
assert(#reported == 0, "a readable switch raised")
SUI = {}
Expect("SpartanUI", { "actionbars", "minimap", "chat" }, true, "functions gone")
assert(#reported > 0, "a broken check stayed silent")

local LUIModules = { Bags = true, Chat = true, Minimap = true, Tooltip = true }
local LUI_PARTS = { bags = "Bags", chat = "Chat", minimap = "Minimap", tooltipAppearance = "Tooltip" }
LUI = { GetModule = function(_, name)
    assert(LUIModules[name] ~= nil, "LUI has no module " .. tostring(name))
    return { IsEnabled = function() return LUIModules[name] end }
end }
for id, name in pairs(LUI_PARTS) do
    Expect("LUI", { id }, true, "every part on")
    LUIModules[name] = false
    for other in pairs(LUI_PARTS) do Expect("LUI", { other }, other ~= id, name .. " switched off") end
    LUIModules[name] = true
end
Expect("LUI", { "actionbars" }, false, "no such part")

ElvUI = { { private = { general = { lootRoll = true } } } }
Expect("ElvUI", { "lootRolls" }, true, "rolls on")
ElvUI[1].private.general.lootRoll = false
Expect("ElvUI", { "lootRolls" }, false, "rolls off")
Expect("ElvUI", { "bags", "chat" }, true, "rolls off")

local running = false
NaowhForever = { Bags = { On = function() return running end } }
Expect("NaowhForever_Bags", { "bags" }, false, "bags off")
running = true
Expect("NaowhForever_Bags", { "bags" }, true, "bags on")

-- ArcUI arranges Blizzard's cooldown icons on Retail; on WoW Forever the folder is a bridge without icons.
local COOLDOWN = { "cooldownManager", "nativeCooldownVisibility" }
Expect("ArcUI", COOLDOWN, not forever, "loaded")
ArcUIDB = { global = { cdmStylingEnabled = true } }
Expect("ArcUI", COOLDOWN, not forever, "styling on")
ArcUIDB.global.cdmStylingEnabled = false
Expect("ArcUI", COOLDOWN, false, "styling off")
print("suite addon conflicts: whole owners, switched-off parts, unreadable settings passed")
