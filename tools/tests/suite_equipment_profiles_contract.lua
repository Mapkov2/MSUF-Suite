local root = assert(arg[1])
local names = { [0] = "Healer gear", [1] = "Damage gear", [2] = "Other gear", [3] = "Tank gear" }
local available = { Shared = { "Healer", "Damage", "Tank" }, Alternate = {} }
local rootDB = { suiteCharacters = { Player = {}, Other = {} } }
local timers, active, selected, combat = {}, "Shared", nil, false
local wearing, manual
local switches, variants, failures = 0, 0, 0
local frames = {}
function CreateFrame()
    local frame = { events = {} }
    function frame:SetScript(_, handler) self.handle = handler end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:UnregisterEvent(event) self.events[event] = nil end
    frames[#frames + 1] = frame
    return frame
end
C_Timer = { After = function(_, job) timers[#timers + 1] = job end }
C_EquipmentSet = {
    GetEquipmentSetInfo = function(id) if names[id] then return names[id], nil, id, wearing == id end end,
    GetEquipmentSetIDs = function()
        local ids = {}
        for id in pairs(names) do ids[#ids + 1] = id end
        return ids
    end,
}
local suite = { RootDB = rootDB, Text = function(text) return text end }
function suite.CharacterData(key)
    local data = rootDB.suiteCharacters.Player
    data[key] = data[key] or {}
    return data[key]
end
function suite.Finite(value) return type(value) == "number" end
function suite.Public(value) return value ~= "secret" end
function suite.PublicText(value) return type(value) == "string" and value or nil end
local settling = false
function suite.InCombat() return combat or settling end
function suite.IsCombatLocked() return combat end
function suite.Dispatch(callback, ...) return callback(...) end
function suite.Print() failures = failures + 1 end
suite.Database = { IsProfileName = function(name) return type(name) == "string" end }
suite.HostBridge = {
    FrameProfile = function(name) return available[name] end,
    EquipmentVariantNames = function(name) return available[name] or {} end,
    ManualProfileVariant = function() return manual end,
    ApplyEquipmentVariant = function(name)
        variants, selected = variants + 1, name
        return true
    end,
}
suite.SuiteProfiles = {
    Active = function() return active end,
    Activate = function(name) switches, active = switches + 1, name return true end,
}
assert(loadfile(root .. "/MSUF_Suite/Appearance/Bootstrap.lua"))("MSUF_Suite", suite)
assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", suite)
assert(loadfile(root .. "/MSUF_Suite/Core/EquipmentProfiles.lua"))("MSUF_Suite", suite)
local profiles = suite.EquipmentProfiles
local function Event(event, ...)
    local frame = assert(frames[1])
    local result, id = ...
    if event == "EQUIPMENT_SWAP_FINISHED" and result == true and id ~= nil then wearing = id end
    if frame.events[event] then frame:handle(event, ...) end
end
local function Flush()
    local queued = timers
    timers = {}
    for _, job in ipairs(queued) do job() end
end

profiles.Start()
assert(#frames == 0, "an unconfigured character subscribed to equipment swaps")
profiles.Assign(0, "Healer gear", "Shared", "Healer")
profiles.Assign(1, "Damage gear", "Shared", "Damage")
profiles.Assign(3, "Tank gear", "Shared", "Tank")
assert(#frames == 1 and #timers == 0 and variants == 0, "assigning equipped gear changed the profile immediately")
Event("EQUIPMENT_SWAP_FINISHED", false, 0)
Event("EQUIPMENT_SWAP_FINISHED", "secret", 0)
Event("EQUIPMENT_SWAP_FINISHED", true, nil)
Flush()
assert(variants == 0, "an unconfirmed swap switched a variant")
Event("EQUIPMENT_SWAP_FINISHED", true, 0)
Flush()
assert(selected == "Healer" and switches == 0, "a variant of the active profile required a profile switch")
Event("EQUIPMENT_SWAP_FINISHED", true, 3)
Flush()
assert(selected == "Tank" and switches == 0, "a third equipment set could not activate its Tank variant")
Event("EQUIPMENT_SWAP_FINISHED", true, 1)
Flush()
assert(selected == "Damage" and switches == 0, "the second set could not choose another variant of the same profile")
Event("EQUIPMENT_SWAP_FINISHED", true, 0)
manual = "Manual choice"
Flush()
assert(selected == "Damage", "a queued gear change replaced a newer manual selection")
manual = nil
Event("EQUIPMENT_SWAP_FINISHED", true, 0)
wearing = nil
Flush()
assert(selected == "Damage", "a queued change applied a set the player no longer wore")
combat = true
Event("EQUIPMENT_SWAP_FINISHED", true, 0)
Flush()
assert(selected == "Damage" and frames[1].events.PLAYER_REGEN_ENABLED, "combat applied a protected profile change")
Event("EQUIPMENT_SWAP_FINISHED", true, 2)
Flush()
combat = false
Event("PLAYER_REGEN_ENABLED")
Flush()
assert(selected == "Damage" and not frames[1].events.PLAYER_REGEN_ENABLED, "an unbound newer swap left a stale request")

profiles.Assign(2, "Other gear", "Alternate")
Event("EQUIPMENT_SWAP_FINISHED", true, 2)
Flush()
assert(active == "Alternate" and selected == nil and switches == 1, "the ordinary profile assignment did not switch live")
names[0] = "Healing gear renamed"
profiles.RenameSet(0, "Healer gear", names[0])
assert(profiles.Get(0, names[0]).variant == "Healer", "renaming a set lost the assignment")
-- Blizzard's Equipment Manager and other addons rename the same set ID; only the event tells.
names[3] = "Bear gear"
Event("EQUIPMENT_SETS_CHANGED")
assert(profiles.Get(3, "Bear gear") and profiles.Get(1, names[1]).variant == "Damage", "a rename outside the Suite lost the assignment")
Event("EQUIPMENT_SWAP_FINISHED", true, 3)
Flush()
assert(active == "Shared" and selected == "Tank", "the renamed set no longer switches")
names[0] = nil
Event("EQUIPMENT_SETS_CHANGED")
names[0] = "Recreated"
assert(not profiles.Get(0, names[0]), "a reused equipment set ID retained a deleted binding")
assert(not rootDB.suiteCharacters.Other.equipmentProfiles, "equipment bindings leaked to another character")
profiles.ProfileChanged("rename", "Shared", "Renamed")
assert(profiles.Get(1, names[1]).profile == "Renamed", "renaming the profile lost its equipment assignment")
profiles.ProfileChanged("delete", "Renamed")
assert(not profiles.Get(1, names[1]) and not profiles.Get(3, names[3]) and failures == 0,
    "deleting a profile left a stale assignment")
profiles.Assign(2, "Other gear", nil)
assert(not next(frames[1].events), "removing the last assignment kept the equipment listeners active")
profiles.Assign(2, "Other gear", "Alternate")
assert(#frames == 1 and frames[1].events.EQUIPMENT_SWAP_FINISHED, "assigning again did not reuse the event frame")
-- The player flag can outlast lockdown and the regen event.
local resume, before = nil, variants
InCombatLockdown = suite.IsCombatLocked
suite.AppearancePrimitives.Safety = { Dispatch = suite.Dispatch }
function C_Timer.NewTimer(delay, run)
    assert(delay == 0 and not resume)
    resume = run
    return { Cancel = function() resume = nil end }
end
combat = true
Event("EQUIPMENT_SWAP_FINISHED", true, 2)
Flush()
assert(frames[1].events.PLAYER_REGEN_ENABLED and variants == before)
combat, settling = false, true
Event("PLAYER_REGEN_ENABLED")
Flush()
assert(variants == before and not frames[1].events.PLAYER_REGEN_ENABLED and suite.CombatGate.IsPending("suite:equipment-profiles"))
settling = false
resume()
assert(variants == before + 1 and suite.CombatGate.GetPendingCount() == 0 and not next(frames[2].events))
-- Sets deleted and made anew while the Suite was off can reuse an ID: a name never seen on it is another set.
names[2] = "Fishing gear"
rootDB.suiteCharacters.Player.equipmentProfiles = { [2] = { setName = "Other gear", profile = "Alternate" } }
assert(loadfile(root .. "/MSUF_Suite/Core/EquipmentProfiles.lua"))("MSUF_Suite", suite)
suite.EquipmentProfiles.Start()
frames[#frames]:handle("EQUIPMENT_SETS_CHANGED")
assert(not suite.EquipmentProfiles.Get(2, "Fishing gear"), "another set took over an assignment through its reused ID")
print("Equipment set profile bindings, swap results, combat deferral and profile lifecycle passed")
