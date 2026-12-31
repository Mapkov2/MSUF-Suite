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

-- Keep a foreign part inert until its own game can validate it again.
-- Only the client's catalogued subset is ever eligible, even if a string
-- claims to contain an entire module (including switches or personal data).
local function RestoreFields(part, version, spec, fields, source, target, restore)
    local secret, check = Suite.IsSecret, Suite.Suite.CheckProfileValue
    if secret(part) or type(part) ~= "table" or secret(part.v) or secret(part.module) or secret(part.client)
        or secret(part.settings) or part.v ~= version or part.module ~= spec.id
        or part.client ~= spec.clientFieldsOwner or type(part.settings) ~= "table" then return false end
    for key in pairs(part) do
        if secret(key) or key ~= "v" and key ~= "module" and key ~= "client" and key ~= "settings" then return false end
    end
    for key, value in pairs(part.settings) do
        if secret(key) or secret(value) or check(fields[key], value) ~= value then return false end
        if restore then
            local rule = spec.rules[key]
            if not rule or rule.personal or rule.automation or check(rule, value) ~= value then return false end
            -- A different meter selected on Retail supersedes the old Threat choice.
            if source[key] == nil or spec.id == "damageMeter" and source[key] == rule.default then target[key] = value end
        end
    end
    if restore then target.clientFields = "" end
    return true
end

-- Factory data never supplies the other game's settings. An import into
-- an existing module or profile may supply its own validated replacement.
function Storage.CarryClientFields(source, modules, decode, version, factory)
    local current, secret = Suite.ProfileClients.Current(), Suite.IsSecret
    for id, fields in pairs(Suite.ClientProfileFields) do
        local spec, from, target = Suite.SuiteCatalog[id], source[id], modules[id]
        if spec and (factory or target and (target.clientFields == nil or target.clientFields == "")) then
            local text = type(from) == "table" and from.clientFields
            local valid = spec.clientFieldsOwner ~= current and not secret(text) and Storage.IsPacked(text)
                and #text <= spec.rules.clientFields.maxLength and RestoreFields(decode(text), version, spec, fields)
            if target or valid then
                target = target or {}
                modules[id], target.clientFields = target, valid and text or ""
            end
        end
    end
end

-- Run before migrations discard an unknown key or replace an unsupported
-- meter. Older strings may contain obsolete values. Only park valid ones.
function Storage.PrepareClientFields(source, modules, encode, decode, version)
    local current, check = Suite.ProfileClients.Current(), Suite.Suite.CheckProfileValue
    for id, fields in pairs(Suite.ClientProfileFields) do
        local spec, raw, target = Suite.SuiteCatalog[id], source[id], modules[id]
        if spec and raw then
            local owner, text = spec.clientFieldsOwner, raw.clientFields
            if text ~= nil and text ~= "" then
                if not RestoreFields(decode(text), version, spec, fields, raw, target, owner == current) then
                    return "Invalid settings of the other WoW version"
                end
            elseif owner ~= current then
                local kept
                for key, rule in pairs(fields) do
                    local value = raw[key]
                    if value ~= nil and check(rule, value) == value then
                        kept = kept or {}
                        kept[key] = value
                    end
                end
                if kept then
                    local packed, why = encode({ v = version, module = id, client = owner, settings = kept }, id, "clientFields")
                    if not packed then return why end
                    target.clientFields = packed
                end
            end
        end
    end
end

-- One opaque profile value for undo and save-as. Only a full bundle can
-- supply the corresponding variant names and take the value back out.
local MAX_OVERRIDES = 65536
function Storage.PackClientVariants(fields)
    if not next(fields) then return nil end
    local encode = Codec()
    local text = encode and encode(fields)
    if not Storage.IsPacked(text) or #text > MAX_OVERRIDES then return nil, "Suite profile is too large" end
    return text
end

-- Module -> variant name -> key -> plain value or an explicit reset.
-- The per-client catalog limits the number of modules, keys and bytes per
-- value. The name budget is shared across modules, as it is in the host.
function Storage.ReadClientVariants(text, owner)
    local secret = Suite.IsSecret
    if secret(text) or not Storage.IsPacked(text) or #text > MAX_OVERRIDES then return end
    local _, decode = Codec()
    if not decode then return end
    local data = Suite.Dispatch(decode, text)
    if secret(data) or type(data) ~= "table" then return end
    local names, count = {}, 0
    for id, entries in pairs(data) do
        if secret(id) or not Suite.ClientProfileFields[id] or secret(entries) or type(entries) ~= "table" then return end
        local first = next(entries)
        if secret(first) or first == nil then return end
        for name, keys in pairs(entries) do
            if secret(name) or type(name) ~= "string" or #name < 1 or #name > 64 or name:find("[%c]")
                or secret(keys) or type(keys) ~= "table" then return end
            local key = next(keys)
            if secret(key) or key == nil then return end
            if not names[name] then
                count, names[name] = count + 1, true
                if count > 16 then return end
            end
            for key, value in pairs(keys) do
                if secret(key) or secret(value) then return end
                local remove = type(value) == "table"
                if remove then
                    if secret(value.remove) or value.remove ~= true then return end
                    for member in pairs(value) do if secret(member) or member ~= "remove" then return end end
                    value = nil
                end
                if not Suite.ProfileVariants.ClientOverride(owner, id, key, value, remove) then return end
            end
        end
    end
    return data
end

-- Restore only the local foreign part of the actual profile being kept.
-- Damaged or mismatched local data is never a fallback for an import.
function Storage.StoredClientVariants(profile)
    local text = profile and profile.suite and profile.suite.clientVariants
    if Suite.IsSecret(text) or text == nil then return end
    local clients = Suite.ProfileClients
    if Storage.ReadClientVariants(text, clients.Other(clients.Current())) then return text end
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
