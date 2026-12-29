local _, Suite = ...
local Profiles = {}
Suite.EquipmentProfiles = Profiles

local dataKey = "equipmentProfiles"
local frame, watching, pending, scheduled, pendingManual
-- Bindings seen on their set in this session. Only those follow a rename: the client reuses the ID of a deleted set.
local confirmed = setmetatable({}, { __mode = "k" })

local function Data()
    return Suite.CharacterData(dataKey)
end

local function SetID(value)
    return Suite.Finite(value) and value >= 0 and value % 1 == 0 and value or nil
end

local function SetName(id)
    local name, _, actualID, equipped = C_EquipmentSet.GetEquipmentSetInfo(id)
    if SetID(actualID) == id then return Suite.PublicText(name), Suite.Public(equipped) and equipped == true end
end

local function VariantExists(profile, variant)
    if not variant then return true end
    for _, available in ipairs(Suite.HostBridge.EquipmentVariantNames(profile)) do
        if available == variant then return true end
    end
    return false
end

local function Assigned(data, id, name)
    local binding = data and data[id]
    if name and type(binding) == "table" and binding.setName == name then
        confirmed[binding] = true
        return binding
    end
end

function Profiles.Get(id, name)
    return Assigned(Data(), id, name)
end

local function Failed()
    Suite.Print(Suite.Text("Profile switch failed"))
end

local function Apply(id)
    local setName, equipped = SetName(id)
    local binding = Assigned(Data(), id, setName)
    if not equipped or not binding then return end
    local profiles = Suite.SuiteProfiles
    local name, variant = binding.profile, binding.variant
    if not Suite.Database.IsProfileName(name) or not Suite.HostBridge.FrameProfile(name)
        or not VariantExists(name, variant) then return Failed() end
    if profiles.Active() ~= name and not profiles.Activate(name) then return Failed() end
    if not Suite.HostBridge.ApplyEquipmentVariant(variant) then Failed() end
end

local function Flush()
    scheduled = nil
    if not pending then return end
    if Suite.InCombat() then
        if not Suite.IsCombatLocked() then
            frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
            Suite.CombatGate.RunOrDefer("suite:equipment-profiles", Flush)
        else
            frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
        return
    end
    frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    Suite.CombatGate.Cancel("suite:equipment-profiles")
    local id, previousManual = pending, pendingManual
    pending, pendingManual = nil, nil
    local manual = Suite.HostBridge.ManualProfileVariant()
    if manual and manual ~= previousManual then return end
    Suite.Dispatch(Apply, id)
end

local function Schedule()
    if scheduled then return end
    scheduled = true
    C_Timer.After(0, Flush)
end

-- Use the last completed swap in a burst, once the game's own swap and any
-- specialization callbacks have returned. Never move protected frames in combat.
function Profiles.Equipped(id)
    id = SetID(id)
    if not watching or not id then return end
    pending, pendingManual = id, Suite.HostBridge.ManualProfileVariant()
    Schedule()
end

local function StopIfEmpty(data)
    if not watching or not data or next(data) then return end
    watching, pending, pendingManual = nil, nil, nil
    Suite.CombatGate.Cancel("suite:equipment-profiles")
    frame:UnregisterEvent("EQUIPMENT_SWAP_FINISHED")
    frame:UnregisterEvent("EQUIPMENT_SETS_CHANGED")
    frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
end

-- A set keeps its ID when Blizzard's Equipment Manager or another addon renames it.
local function FollowName(data, id)
    local name = SetName(id)
    if name and not Assigned(data, id, name) and confirmed[data[id]] then data[id].setName = name end
end

local function Prune()
    local ids = C_EquipmentSet.GetEquipmentSetIDs()
    if not Suite.Public(ids) or type(ids) ~= "table" then return end
    local data = Data()
    if not data then return end
    local existing = {}
    for _, value in ipairs(ids) do
        local id = SetID(value)
        if id then existing[id] = true end
    end
    for id in pairs(data) do
        if existing[id] then FollowName(data, id) else data[id] = nil end
    end
    StopIfEmpty(data)
end

local function OnEvent(_, event, success, id)
    if event == "EQUIPMENT_SWAP_FINISHED" then
        if Suite.Public(success) and success == true then Profiles.Equipped(id) end
    elseif event == "EQUIPMENT_SETS_CHANGED" then
        Prune()
    else
        Schedule()
    end
end

function Profiles.Start()
    if watching then return end
    local data = Data()
    if not data or not next(data) then return end
    if not frame then
        frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", OnEvent)
    end
    watching = true
    for id in pairs(data) do FollowName(data, id) end
    frame:RegisterEvent("EQUIPMENT_SWAP_FINISHED")
    frame:RegisterEvent("EQUIPMENT_SETS_CHANGED")
end

function Profiles.Assign(id, setName, profile, variant)
    local data = Data()
    id = SetID(id)
    if not data or not id or not setName or SetName(id) ~= setName or Suite.InCombat() then return end
    if not profile then
        data[id] = nil
        StopIfEmpty(data)
    elseif Suite.Database.IsProfileName(profile) and Suite.HostBridge.FrameProfile(profile) and VariantExists(profile, variant) then
        data[id] = { setName = setName, profile = profile, variant = variant }
        confirmed[data[id]] = true
        Profiles.Start()
    end
end

function Profiles.RenameSet(id, oldName, newName)
    local binding = Assigned(Data(), id, oldName)
    if binding and SetName(id) == newName then binding.setName = newName end
end

function Profiles.ProfileChanged(kind, source, target)
    if kind ~= "rename" and kind ~= "delete" then return end
    local characters = Suite.RootDB.suiteCharacters
    for _, character in pairs(characters or {}) do
        local data = type(character) == "table" and character[dataKey]
        if type(data) == "table" then
            for id, binding in pairs(data) do
                if type(binding) == "table" and binding.profile == source then
                    if kind == "rename" then binding.profile = target else data[id] = nil end
                end
            end
        end
    end
    if watching then StopIfEmpty(Data()) end
end
