local _, Suite = ...
local Storage = { LEGACY_SCHEMA = 2 }
Suite.ProfileStorage = Storage

local function Codec()
    local io = Suite.ProfileIO
    if io then return io.StorageCodec() end
end

function Storage.Available()
    return Codec() ~= nil
end

function Storage.IsPacked(value)
    return type(value) == "string" and value:sub(1, 6) == "MSUF3:"
end

function Storage.Decode(value)
    local _, decode = Codec()
    if not decode or not Storage.IsPacked(value) then return end
    local ok, profile = Suite.Dispatch(Suite.Finish, decode, value)
    if ok and type(profile) == "table" and type(profile.suite) == "table" then return profile end
end

-- Leave any value the host codec cannot preserve in its original table.
local function EqualTables(left, right, isSecret)
    for key, value in pairs(left) do
        if isSecret(key) then return false end
        local other = right[key]
        if isSecret(value) or isSecret(other) then return false end
        if value ~= other then
            if type(value) ~= "table" or type(other) ~= "table" or not EqualTables(value, other, isSecret) then
                return false
            end
        end
    end
    for key in pairs(right) do
        if isSecret(key) or left[key] == nil then return false end
    end
    return true
end

local function Equal(left, right)
    local isSecret = Suite.IsSecret
    if isSecret(left) or isSecret(right) then return false end
    if left == right then return true end
    if type(left) ~= "table" or type(right) ~= "table" then return false end
    return EqualTables(left, right, isSecret)
end

local function Pack(profile)
    local encode = Codec()
    if not encode then return end
    local modules = profile.suite.modules
    -- The old castbar migration still reads plain entries at startup.
    if type(modules) == "table" and modules.castbarArt ~= nil then return end
    local ok, value = Suite.Dispatch(Suite.Finish, encode, profile)
    if not ok or not Storage.IsPacked(value) then return end
    if Equal(profile, Storage.Decode(value)) then return value end
end

-- Pace legacy upgrades outside combat. A writable entry stays in
-- SavedVariables until its replacement has round-tripped.
local PACK_DELAY = 0.15
local queues = setmetatable({}, { __mode = "k" })
local writable = setmetatable({}, { __mode = "k" })

-- Once a caller receives a writable profile, that table remains the
-- canonical copy for the rest of the session, even after a switch or rename.
function Storage.Pin(profile)
    if type(profile) == "table" then writable[profile] = true end
end

local function Packable(root, name, profile)
    return name ~= root.activeProfile and type(profile) == "table" and not writable[profile]
end
local regenFrame, saveFrame, savingRoot
local PackNext

local function PreservePacked(root, name, value)
    local recovery = root.recoveryPackedProfiles
    if not recovery then
        recovery = {}
        root.recoveryPackedProfiles = recovery
    end
    if recovery[name] and recovery[name] ~= value then
        -- An older release may have reused this name while it could not see
        -- the parked entry. Keep both byte strings if neither is readable.
        local archive = type(root.quarantinedProfiles) == "table" and root.quarantinedProfiles or {}
        archive[#archive + 1] = { name = name, profile = value }
        root.quarantinedProfiles = archive
    else
        recovery[name] = value
    end
end

local function WritePlainProfiles()
    local root = Suite.RootDB
    if not root then return end
    savingRoot, queues[root] = root, nil
    for name, value in pairs(root.profiles) do
        if Storage.IsPacked(value) then
            local profile = Storage.Decode(value)
            if not profile then PreservePacked(root, name, value) end
            root.profiles[name] = profile
        end
    end
end

-- Cold profile compression saves memory only within this session. Persist ordinary
-- profile tables before the client saves the addon's SavedVariables, leaving
-- their schema readable to older Suite releases. Writes after this handler
-- (such as the nameplate baseline at logout) still use the same root/table.
function Storage.WatchSave()
    if saveFrame then return end
    saveFrame = CreateFrame("Frame")
    saveFrame:SetScript("OnEvent", WritePlainProfiles)
    saveFrame:RegisterEvent("PLAYER_LOGOUT")
    saveFrame:RegisterEvent("ADDONS_UNLOADING")
end

local function Schedule(root, queue)
    C_Timer.After(PACK_DELAY, function() PackNext(root, queue) end)
end

local function EncounterActive()
    local active = C_InstanceEncounter.IsEncounterInProgress()
    return not Suite.IsSecret(active) and active == true
end

local function WaitForCombat(queue, inCombat, inEncounter)
    queue.paused = true
    if not regenFrame then
        regenFrame = CreateFrame("Frame")
        regenFrame:SetScript("OnEvent", function(self, event)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self:UnregisterEvent("ENCOUNTER_END")
            self:UnregisterEvent("PLAYER_ENTERING_WORLD")
            local stillCombat = Suite.InCombat(event)
            local stillEncounter = event ~= "ENCOUNTER_END" and EncounterActive()
            if stillCombat or stillEncounter then
                if stillCombat then self:RegisterEvent("PLAYER_REGEN_ENABLED") end
                if stillEncounter then
                    self:RegisterEvent("ENCOUNTER_END")
                    self:RegisterEvent("PLAYER_ENTERING_WORLD")
                end
                return
            end
            local root = Suite.RootDB
            local waiting = queues[root]
            if waiting and waiting.paused then
                waiting.paused = nil
                Schedule(root, waiting)
            end
        end)
    end
    if inCombat then regenFrame:RegisterEvent("PLAYER_REGEN_ENABLED") end
    if inEncounter then
        regenFrame:RegisterEvent("ENCOUNTER_END")
        regenFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    end
end

PackNext = function(root, queue)
    if Suite.RootDB ~= root or savingRoot == root then
        queues[root] = nil
        return
    end
    local inCombat, inEncounter = Suite.InCombat(), EncounterActive()
    if inCombat or inEncounter then
        WaitForCombat(queue, inCombat, inEncounter)
        return
    end
    local name = next(queue.names)
    queue.names[name] = nil
    local entry = root.profiles[name]
    if Packable(root, name, entry) then
        local packed = Pack(entry)
        if packed then
            Storage.WatchSave()
            root.profiles[name] = packed
        end
    end
    if next(queue.names) then Schedule(root, queue)
    else queues[root] = nil end
end

function Storage.Queue(root, name)
    if savingRoot == root or not name or not Packable(root, name, root.profiles[name])
        or not Storage.Available() then return end
    local queue = queues[root]
    if queue then
        queue.names[name] = true
        return
    end
    queue = { names = { [name] = true } }
    queues[root] = queue
    Schedule(root, queue)
end
