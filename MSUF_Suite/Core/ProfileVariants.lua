-- A shared MSUF profile owns its variant metadata; Suite remains the sole owner
-- of module settings. Core sees a synthetic snapshot root, never a saved alias.
-- That root holds every catalog rule except the nameplates module and the
-- automation settings (SuiteCatalog.lua): variants, sync groups and shared
-- variant patches never change what acts on the player's behalf. Profile data
-- (Build.ProfileData: a module's whole lists, its layouts by specialization,
-- its bookkeeping) is in the root for copies, exports and undo, but a variant
-- never holds it: it would bring back the whole collection as it was when
-- the variant was recorded, as Dark Raid's dungeon variant did with every
-- cooldown bar. A variant fills single cooldown bars through variantLists.
local _, Suite = ...
local P = {}
Suite.ProfileVariants = P
local runtime, F, V, S
local Snapshot
local hadOverlay = false
local tooltipRoots

local function TooltipInputs(profile, modules)
    local root = tooltipRoots and tooltipRoots[profile]
    if root and modules.tooltipVisibility and root.tooltipVisibility.config == profile.suite.modules.tooltipVisibility then
        Suite.TooltipVariantInputs(root.tooltipVisibility, modules.tooltipVisibility)
    end
end

local function Allowed(id)
    local spec = Suite.SuiteCatalog[id]
    return id ~= "nameplates" and spec ~= nil and not spec.automation
end

-- The rule of a setting the synthetic root carries (copies, exports, undo,
-- sync), or nil.
local function SnapshotRule(id, key)
    local rule = Allowed(id) and Suite.SuiteCatalog[id].rules[key]
    if rule and not rule.automation then return rule end
end

local function ProfileData(id, key)
    local spec = Suite.SuiteCatalog[id]
    local rule = spec and spec.rules[key]
    return rule ~= nil and rule.profileData == true
end

-- The rule of a setting the variant layer may hold, or nil.
local function VariantRule(id, key)
    local rule = SnapshotRule(id, key)
    if rule and not rule.profileData then return rule end
end

local function FrameProfile(name)
    return Suite.HostBridge.FrameProfile(name)
end

-- Activation checks for any Suite patch. Only enabled variants can hold a module's settings.
local function SuitePatches(db, id, keys)
    local schema = type(db) == "table" and db.profileVariants
    local entries = type(schema) == "table" and schema.entries
    if type(entries) ~= "table" then return false end
    for _, entry in ipairs(entries) do
        if type(entry) == "table" and (not keys or entry.enabled ~= false) and type(entry.patch) == "table" then
            for _, field in ipairs(entry.patch) do
                local path = type(field) == "table" and field.path
                if type(path) == "table" and path[1] == "suiteModules" then
                    if not keys then return true end
                    local key = path[3]
                    if path[2] == id and type(key) == "string" and VariantRule(id, key) then keys[key] = true end
                end
            end
        end
    end
    return false
end

-- Only the Suite profile named like MSUF's active profile carries variants.
function P.VariantKeys(id, keys)
    if keys then wipe(keys) else keys = {} end
    local name = Suite.Database.GetActiveProfileName()
    if name == Suite.HostBridge.ActiveFrameProfileName() then SuitePatches(FrameProfile(name), id, keys) end
    return keys
end

-- The core journals the overlay of the active MSUF profile only, so only the
-- Suite profile of that name can hold variant values instead of its own.
local function Overlaid(name)
    local frames = FrameProfile(name)
    return V ~= nil and frames ~= nil and frames == Suite.HostBridge.CurrentFrameProfile() and V.HasExternalOverlay("suiteModules")
end

-- Puts the base values the core keeps for the overlaid settings into
-- `modules`, a copy of the stored module settings. Automation settings never
-- enter the overlay, so they keep their stored values.
local function UseBase(modules, name)
    local snapshot, why
    if V.ProjectBaseRoot then
        if tooltipRoots then TooltipInputs(Suite.Database.ReadProfile(name), modules) end
        if not V.ProjectBaseRoot(FrameProfile(name), "suiteModules", modules) then return false, "invalid setting value" end
        local projected, valid = Snapshot(modules)
        if not valid then return false, "invalid setting value" end
        snapshot = { suiteModules = projected }
    else
        snapshot, why = V.BaseSnapshot(FrameProfile(name), true)
        if not snapshot then return false, why end
    end
    for id, config in pairs(snapshot.suiteModules or {}) do
        local stored = modules[id]
        if type(stored) == "table" then
            local rules = Suite.SuiteCatalog[id].rules
            for key, value in pairs(stored) do
                local rule = rules[key]
                if rule and rule.automation then config[key] = value end
            end
        end
        modules[id] = config
    end
    return true
end

-- A copy of a stored Suite profile without the variant overlay. A failed core
-- snapshot never falls back to the overlaid values.
function P.BaseProfile(name, forCopy)
    local source = Suite.Database.ReadProfile(name)
    if not source then return nil, "Missing suite profile" end
    local out = Suite.CopyValue(source)
    if Overlaid(name) then
        local ok, why = UseBase(out.suite.modules, name)
        if not ok then return nil, why end
    end
    local io = Suite.ProfileIO
    if forCopy and source == Suite.DB and io and io.unappliedProfile ~= source then
        out.nameplateCVars = io.NameplateSnapshot(out.nameplateCVars)
    end
    return out
end

-- Only the settings of a stored Suite profile (Database.PROFILE_SETTINGS of
-- its suite table) without the variant overlay, for undo history.
function P.BaseSettings(name, view)
    local source = Suite.Database.ReadProfile(name)
    local db = source and source.suite
    if type(db) ~= "table" then return nil, "Missing suite profile" end
    local out = {}
    -- The immediate history reader consumes the modules synchronously.
    -- A variant projection mutates its copy and must never use live modules.
    local overlay = Overlaid(name)
    for _, key in ipairs(Suite.Database.PROFILE_SETTINGS) do
        if key == "modules" and view and not overlay then out.modules = db.modules
        else out[key] = Suite.CopyValue(db[key]) end
    end
    if overlay and type(out.modules) == "table" then
        local ok, why = UseBase(out.modules, name)
        if not ok then return nil, why end
    end
    return out
end

-- The settings of one module of the active profile without the variant overlay: config itself while nothing covers it.
function P.BaseConfig(id, config)
    local name = Suite.Database.GetActiveProfileName()
    if not Overlaid(name) then return config end
    local modules = { [id] = Suite.CopyValue(config) }
    return UseBase(modules, name) and modules[id] or config
end

-- The rules a migrated base left for its variants (Suite.MigrateTooltipVisibility): used once, then gone.
local function OldTooltipState(profile)
    local states = profile.suite.moduleState
    local state = type(states) == "table" and states.tooltipVisibility
    return type(state) == "table" and type(state.oldRules) == "table" and state or nil
end

local function SettleTooltips(name, profile)
    local state = OldTooltipState(profile)
    if not state then return end
    Suite.ProfileClients.MigrateTooltipVariants(FrameProfile(name), state.oldRules, F.Write)
    state.oldRules = nil
end

local function NormalizeBase(name, profile)
    local before = profile.suite.revision
    Suite.Suite.Normalize(profile)
    if F.Write and before ~= profile.suite.revision then
        Suite.ProfileClients.MigrateXPVariants(FrameProfile(name), before, profile.suite.revision, F.Write)
    end
    SettleTooltips(name, profile)
end

local normalized = setmetatable({}, { __mode = "k" })
local function Resolve(name, create)
    if not Suite.RootDB then return end
    local profile = Suite.Database.GetProfile(name)
    -- Existing stores remain readable while the core peels its old journal.
    -- Only the not-yet-published import target must stay unresolved.
    if Suite.suppressProfileSync and not profile then return end
    if not profile and create and not Suite.IsCombatLocked() then
        local source = P.BaseProfile(Suite.Database.GetActiveProfileName(), true)
        if source and Suite.Database.CreateFromProfile(name, source) then profile = Suite.Database.GetProfile(name) end
    end
    -- Sync resolves one field at a time. Retry an unfinished migration on
    -- the next login, never for every field in the same profile.
    if profile and profile ~= Suite.DB and profile.suite and not normalized[profile] then
        local suite = Suite.Suite
        normalized[profile] = true
        if suite.MigrationState and ((suite.MigrationState(profile.suite) or 0) < suite.MigrationRevision
            or OldTooltipState(profile)) then
            NormalizeBase(name, profile)
        end
    end
    local modules = profile and profile.suite and profile.suite.modules
    if not tooltipRoots or not modules or not modules.tooltipVisibility then return modules end
    local root = tooltipRoots[profile]
    if not root or getmetatable(root).__index ~= modules or root.tooltipVisibility.config ~= modules.tooltipVisibility then
        root = Suite.TooltipVariantRoot(modules, V.Source)
        tooltipRoots[profile] = root
    end
    return root
end

-- A patch outside the variant layer is invalid, so a shared variant that
-- names an automation setting is refused before it can be stored. Profile
-- data an older build recorded and settings this build does not have are not
-- refused: CleanPatch takes them out of the patch, and Allows keeps them from
-- applying where the core has no patch translators.
local function Check(path, value, remove)
    local rule = #path == 3 and SnapshotRule(path[2], path[3])
    if not rule then return nil, false end
    if remove then return rule.default, true end
    if path[2] == "tooltipVisibility" and Suite.LegacyTooltipValue(path[3], value) then
        tooltipRoots = tooltipRoots or setmetatable({}, { __mode = "k" })
        return value, true
    end
    local checked = Suite.Suite.CheckProfileValue(rule, value)
    return checked, checked ~= nil
end

-- The checked value of a field this client's variants may set (VariantRule)
-- and whether it is one: ProfileClients.lua puts only such fields back into
-- variants.
function P.VariantFieldValue(id, key, value, remove)
    local rule = type(key) == "string" and VariantRule(id, key)
    if not rule then return nil, false end
    if remove then return nil, true end
    local checked = Suite.Suite.CheckProfileValue(rule, value)
    return checked, checked ~= nil
end

-- A bundle may carry an override that its receiving game cannot use. The
-- inactive copy is restricted to that game's missing settings, not a second
-- arbitrary patch. The owning game also checks the actual variant rule.
local secret = Suite.IsSecret
function P.ClientOverride(owner, id, key, value, remove)
    if secret(id) or secret(key) or secret(value) or secret(remove) then return false end
    local fields = Suite.ClientProfileFields[id]
    local rule = fields and fields[key]
    if not rule or not Allowed(id) or Suite.SuiteCatalog[id].clientFieldsOwner ~= owner then return false end
    if remove == true then
        -- A meter reset is shared. Only a specific Threat choice is foreign.
        if id == "damageMeter" or value ~= nil then return false end
    elseif value == nil or Suite.Suite.CheckProfileValue(rule, value) ~= value then
        return false
    end
    if owner ~= Suite.ProfileClients.Current() then return true end
    local active = VariantRule(id, key)
    return active and not active.personal and (remove == true or Suite.Suite.CheckProfileValue(active, value) == value)
end

local function OverridePath(field)
    if secret(field) or type(field) ~= "table" then return end
    local path = field.path
    if secret(path) or type(path) ~= "table" or #path ~= 3 or secret(path[1]) or path[1] ~= "suiteModules"
        or secret(path[2]) or secret(path[3]) then return end
    return path[2], path[3]
end

local function OverrideName(entry)
    if secret(entry) or type(entry) ~= "table" then return end
    local name = entry.name
    if not secret(name) and type(name) == "string" and #name > 0 and #name <= 64 and not name:find("[%c]") then return name end
end

local function Remember(out, id, name, key, value)
    out[id] = out[id] or {}
    out[id][name] = out[id][name] or {}
    out[id][name][key] = value
end

-- Observe the original patch before the host translates it. The host still
-- owns all validation, including rejecting malformed paths and automation.
local function CaptureOverrides(profile, source, access)
    local out = {}
    for _, entry in ipairs(access.entries(profile)) do
        local name = OverrideName(entry)
        if name and not secret(entry.patch) and type(entry.patch) == "table" and #entry.patch <= 512 then
            for _, field in ipairs(entry.patch) do
                local id, key = OverridePath(field)
                if id and P.ClientOverride(source, id, key, field.value, field.remove) then
                    Remember(out, id, name, key, field.remove == true and { remove = true } or field.value)
                end
            end
        end
    end
    return out
end

-- A variant can live only in the host's parked aura section. AddWaiting
-- puts its own conditions and order back when it returns to this client.
local function Patches(profile, owner, access)
    local patches = {}
    for _, entry in ipairs(access.waiting(profile, owner)) do
        local name = OverrideName(entry)
        if name then patches[name] = false end
    end
    for _, entry in ipairs(access.entries(profile)) do
        local name = OverrideName(entry)
        if name and not secret(entry.patch) and type(entry.patch) == "table" and #entry.patch <= 512 then
            patches[name] = entry.patch
        end
    end
    return patches
end

local function AppendOverride(patch, waiting, id, name, key, stored)
    local value, remove = stored, type(stored) == "table"
    if remove then value = nil end
    if not patch then
        local list = waiting[name] or {}
        list[#list + 1] = { key = key, value = value, remove = remove }
        waiting[name] = list
    elseif #patch >= 512 then
        return false
    else
        patch[#patch + 1] = { path = { "suiteModules", id, key }, value = value, remove = remove }
    end
    return true
end

-- Keep only names still exported by the host. A live override, including a
-- deliberate reset, always supersedes the same path stored on the other game.
local function SelectOverrides(profile, fields, owner, access, apply)
    local selected = {}
    for id, variants in pairs(fields) do
        local patches, waiting = Patches(profile, owner, access), {}
        for name, keys in pairs(variants) do
            local patch, present = patches[name], {}
            if patch ~= nil then
                if patch then
                    for _, field in ipairs(patch) do
                        local module, key = OverridePath(field)
                        if module == id and type(key) == "string" then present[key] = true end
                    end
                end
                for key, stored in pairs(keys) do
                    if not present[key] then
                        if not apply then
                            Remember(selected, id, name, key, stored)
                        elseif not AppendOverride(patch, waiting, id, name, key, stored) then
                            return nil, "Suite profile is too large"
                        end
                    end
                end
            end
        end
        if next(waiting) then access.add(profile, id, waiting, {}) end
    end
    return selected
end

function P.ExportOverrides(frames, parked, access)
    local storage = Suite.ProfileStorage
    local owner = Suite.ProfileClients.Other(Suite.ProfileClients.Current())
    local _, decode = Suite.ProfileIO.StorageCodec()
    local decoded = Suite.Dispatch(decode, frames)
    if type(decoded) ~= "table" then return nil, "Invalid suite profile" end
    local profiles = access.profiles(decoded)
    local profile = profiles[#profiles]
    if #access.entries(profile) == 0 and #access.waiting(profile, owner) == 0 then return end
    local data = storage.ReadClientVariants(parked, owner)
    if not data then return nil, "Invalid settings of the other WoW version" end
    return storage.PackClientVariants(SelectOverrides(profile, data, owner, access))
end

function P.RouteOverrides(profiles, carried, suite, access)
    local storage, source = Suite.ProfileStorage, carried.source
    local owner, incoming = Suite.ProfileClients.Other(source), carried.clientVariants
    local imported, fields = profiles[#profiles], {}
    if secret(incoming) then return false, "Invalid settings of the other WoW version" end
    -- Only a replacement has a local fallback. SelectOverrides still checks
    -- the incoming variant names and gives the new patch priority.
    if incoming == nil and source == Suite.ProfileClients.Current() then incoming = suite.clientVariants end
    if incoming ~= nil then
        fields = storage.ReadClientVariants(incoming, owner)
        if not fields then return false, "Invalid settings of the other WoW version" end
    end
    local parked
    if source == Suite.ProfileClients.Current() then
        parked = SelectOverrides(imported, fields, owner, access)
    else
        parked = CaptureOverrides(imported, source, access)
        for _, profile in ipairs(profiles) do
            local selected, why = SelectOverrides(profile, fields, owner, access, true)
            if not selected then return false, why end
        end
    end
    local text, why = storage.PackClientVariants(parked)
    if why then return false, why end
    suite.clientVariants = text
    return true
end

Snapshot = function(source)
    local root = tooltipRoots and getmetatable(source)
    local view = root and root.tooltipView
    if view then source = root.__index end
    local out = {}
    -- Resolve once per snapshot; every value still uses the current validator.
    local CheckValue, getmt, rget = Suite.Suite.CheckProfileValue, getmetatable, rawget
    for id, config in pairs(source) do
        if Allowed(id) then
            if type(config) ~= "table" then return nil, false end
            local spec = Suite.SuiteCatalog[id]
            local rules = spec.rules
            local values = {}
            for key, value in pairs(config) do
                local rule = rules[key]
                if rule then
                    local mt = getmt(rule)
                    local schema = rule
                    if mt then
                        if mt.__clone then
                            local base = rget(rule, "_b")
                            mt = getmt(base)
                            schema = mt and mt.__proto or base
                        elseif mt.__proto then
                            schema = mt.__proto
                        end
                    end
                    -- Only a wrapper can override automation on a separate schema.
                    if not (rule ~= schema and rget(rule, "automation") or schema.automation) then
                        local checked = CheckValue(rule, value, schema)
                        if checked == nil then return nil, false end
                        values[key] = checked
                    end
                end
            end
            if spec.prepareConfig then spec.prepareConfig(values) end
            out[id] = values
        end
    end
    if view then Suite.TooltipVariantInputs(view, out.tooltipVisibility) end
    return out, true
end

function P.IsRecording() return V ~= nil and V.IsRecording() == true end

-- Automation settings are not part of the snapshot, so a restore leaves them
-- as they are. The end of a recording (saved or cancelled) restores the
-- profile from before it; profile data changed meanwhile stays a change of
-- the profile, as no variant can hold it.
local function Restore(target, source)
    local prepared, valid = Snapshot(source)
    if not valid then return false, "invalid setting value" end
    local root = tooltipRoots and getmetatable(target)
    if root and root.tooltipView then
        wipe(root.tooltipView.inputs)
        target = root.__index
    end
    local recording = P.IsRecording()
    if recording and prepared.damageMeter and Suite.DB and Suite.DB.suite and target == Suite.DB.suite.modules then
        local meter = Suite.Suite.instances and Suite.Suite.instances.damageMeter
        if meter then meter:BeforeSettingsWrite(target.damageMeter, prepared.damageMeter, true) end
    end
    for id, values in pairs(prepared) do
        local config = target[id]
        if type(config) ~= "table" then
            config = {}
            target[id] = config
        end
        for key in pairs(config) do
            if SnapshotRule(id, key) and values[key] == nil and not (recording and ProfileData(id, key)) then
                config[key] = nil
            end
        end
        for key, value in pairs(values) do
            if not (recording and ProfileData(id, key)) then config[key] = value end
        end
    end
    return true
end

-- Dark Raid's dungeon variant (up to 0.1.35) laid a whole listsData over the
-- profile for Havoc's seven dungeon utilities. Lists that hold every bar the
-- factory fills (Suite.DarkRaidDungeonLists, variantLists format) become
-- just those bars; any other recorded lists are dropped.
local function SameList(a, b)
    if type(a) ~= "table" or #a ~= #b then return false end
    for i = 1, #b do
        if a[i] ~= b[i] then return false end
    end
    return true
end
local function FactoryBars(value)
    local factory, codec = Suite.DarkRaidDungeonLists, Suite.CDM.Codec
    if type(value) ~= "string" or type(factory) ~= "string" then return nil end
    local old, bars = codec.DecodeLists(value).specs, codec.DecodeLists(factory).specs
    if next(bars) == nil then return nil end
    for spec, slots in pairs(bars) do
        for slot, list in pairs(slots) do
            if not SameList(old[spec] and old[spec][slot], list) then return nil end
        end
    end
    return factory
end

-- Whether a variant loses the field: profile data of an older build, or a
-- setting that retired or that only the other client has. MSUF would refuse
-- all variants of the profile, or its whole string, for one such field.
-- A choice only the other client has (Forever's Threat meter) goes as well:
-- Check would clamp it to the last, unrelated one.
-- Automation has a rule and stays, so Check refuses it.
local function Dropped(id, key, value)
    local spec = Suite.SuiteCatalog[id]
    local rule = spec and spec.rules[key]
    return not rule or rule.profileData == true or rule.choices and type(value) == "number" and value > #rule.choices
end

-- Whether a held key shows tooltips in the active profile, for a shared variant that hides some without naming a key.
local function KeyHolds()
    local config = P.BaseConfig("tooltipVisibility", Suite.Suite.Config("tooltipVisibility"))
    if config.revealModifier ~= 1 then return true end
    for _, key in ipairs({ "showItems", "showSpells", "showUnits" }) do
        if config[key] == 3 or config[key] == 4 then return true end
    end
    return false
end

-- Dropped fields leave the patch whenever the core validates it: when a
-- variant is applied, saved, imported or recorded. The applied schema
-- replaces the stored one, so stored variants lose them too.
local function CleanPatch(patch)
    patch = Suite.MigrateTooltipPatch(patch, nil, KeyHolds)
    local kept, bars, filled
    for i = 1, #patch do
        local path = patch[i].path
        local suite = #path == 3 and path[1] == "suiteModules"
        local drop = suite and Dropped(path[2], path[3], patch[i].value)
        if drop and path[2] == "cooldownManager" and path[3] == "listsData" then bars = FactoryBars(patch[i].value) end
        if suite and path[2] == "cooldownManager" and path[3] == "variantLists" then filled = true end
        if drop and not kept then
            kept = {}
            for j = 1, i - 1 do kept[j] = patch[j] end
        elseif kept and not drop then
            kept[#kept + 1] = patch[i]
        end
    end
    if bars and not filled then
        kept[#kept + 1] = { path = { "suiteModules", "cooldownManager", "variantLists" }, value = bars, remove = false }
    end
    return kept or patch
end

-- Query the selected patch only at application. Equal numbers alone cannot tell a zoom from a position.
local meterPath = { "suiteModules", "damageMeter" }
local function MeterSource(entry, x, y, scale)
    if entry then
        for _, field in ipairs(entry.patch) do
            local path = field.path
            if path[1] == "suiteModules" and path[2] == "damageMeter" and (path[3] == x or path[3] == y) then return true end
        end
    elseif V.Source then
        meterPath[3] = x
        if V.Source(meterPath) then return true end
        meterPath[3] = y
        if V.Source(meterPath) then return true end
        if scale then
            meterPath[3] = scale
            return nil, V.Source(meterPath)
        end
    end
end

-- The first placement has no frame scale to inherit. Read the base only for an
-- overlaid zoom, sharing Core's journal within this one window synchronization pass.
function P.InitialMeterScale(keys, scale, journal)
    if not journal then
        if not V or not V.BaseJournal or not V.Source or not V.HasExternalOverlay("suiteModules")
            or Suite.Database.GetActiveProfileName() ~= Suite.HostBridge.ActiveFrameProfileName() then
            return nil, nil, false
        end
        meterPath[3] = keys.Scale
        if not V.Source(meterPath) then
            if MeterSource(nil, keys.X, keys.Y) then return scale, true end
            return
        end
        journal = V.BaseJournal(Suite.HostBridge.CurrentFrameProfile())
        if not journal then return nil, nil, false end
    end
    local explicit, base
    for _, record in pairs(journal) do
        local path = record.path
        if path[1] == "suiteModules" and path[2] == "damageMeter" then
            local key = path[3]
            if key == keys.Scale then
                local rule = Suite.SuiteCatalog.damageMeter.rules[key]
                base = (Suite.Suite.CheckProfileValue(rule, record.base) or rule.default) / 100
            elseif key == keys.X or key == keys.Y then
                explicit = true
            end
            if explicit and base then break end
        end
    end
    return base or (explicit and scale), explicit, journal
end

local function Apply(reason)
    if Suite.suppressProfileSync or Suite.Database.GetActiveProfileName() ~= Suite.HostBridge.ActiveFrameProfileName() then return end
    local overlay = V.HasExternalOverlay("suiteModules")
    local previous = hadOverlay
    local relevant = overlay or previous or V.IsRecording()
        or (type(reason) == "string" and reason:match("^PROFILE_VARIANTS?_EDIT"))
    hadOverlay = overlay
    if reason == "SUITE_PROFILE_VARIANT_ACTIVATE" or not Suite.Suite.started then return end
    if not relevant then return end
    local meter = Suite.Suite.instances and Suite.Suite.instances.damageMeter
    if meter and meter.ApplyVariantOffsets and meter.config and meter.config == Suite.DB.suite.modules.damageMeter then
        if overlay then
            meter:ApplyVariantOffsets(MeterSource)
        elseif reason == "PROFILE_VARIANT_EDIT_BEGIN" and V.RecordingName and V.Find then
            local entry = V.Find(Suite.HostBridge.CurrentFrameProfile(), V.RecordingName())
            meter:ApplyVariantOffsets(entry and MeterSource, entry)
        elseif previous then
            meter:ApplyVariantOffsets()
        end
    end
    Suite.Suite.ApplyAll()
end

-- Every core export this adapter uses. A core without them (Main MSUF, an
-- older Classic build) leaves the adapter off and the Suite works without it.
local function CoreReady()
    return F and F.RegisterExternal and V and V.BaseSnapshot and V.HasExternalOverlay
        and V.IsRecording and V.IsMaterialized and V.Restore and V.ResolveCurrent
        and S and S.RegisterModule and S.RebaseExternal
        and runtime and runtime.Apply and Suite.Suite.CheckProfileValue
end

-- Before CleanPatch can see them, every stored profile converts its tooltip variants with its own old base.
local function SettleStoredTooltips()
    if not Suite.RootDB then return end
    local host = Suite.HostBridge
    for _, group in ipairs(host.ProfileSyncGroups()) do Suite.MigrateTooltipExclusions(group) end
    for _, name in ipairs(host.FrameProfileNames()) do
        if Suite.ProfileClients.HasTooltipVariants(FrameProfile(name)) then
            if name == Suite.Database.GetActiveProfileName() then NormalizeBase(name, Suite.DB) else Resolve(name) end
        end
    end
end

function P.Register()
    if V then return true end
    F, V, S, runtime = Suite.HostBridge.ProfileVariantServices()
    if not CoreReady() then
        V = nil
        return false
    end
    Suite.Dispatch(SettleStoredTooltips)
    F.RegisterExternal("suiteModules", {
        Resolve = Resolve,
        Allows = function(path) return #path == 3 and VariantRule(path[2], path[3]) ~= nil end,
        Owner = function(path) if Allowed(path[2]) then return "suite:" .. path[2] end end,
        Check = Check,
        Snapshot = Snapshot,
        Restore = Restore,
        Apply = Apply,
    })
    if F.RegisterPatchTranslator then F.RegisterPatchTranslator(CleanPatch) end
    for _, id in ipairs(Suite.SuiteOrder) do
        if Allowed(id) then
            local title = Suite.SuiteCatalog[id].title
            S.RegisterModule("suite:" .. id, Suite.Text("Suite: %s"):format(Suite.Text(title)))
        end
    end
    return true
end

function P.CanMutate()
    if P.Register() and V.IsRecording() then return false, "finish editing the variant first" end
    return true
end

function P.BeforeMutation(name, suiteOnly)
    local ok, why = P.CanMutate()
    if not ok then return false, why end
    -- Setup activates the stored profile next. Keep a Core-only journal visible to OnActivated.
    if V and name == Suite.HostBridge.ActiveFrameProfileName() and (not suiteOnly or V.HasExternalOverlay("suiteModules")) then
        V.Restore()
    end
    return true
end

function P.AfterMutation(name)
    if V and name == Suite.HostBridge.ActiveFrameProfileName() and not Suite.suppressProfileSync then
        runtime.Apply("SUITE_PROFILE_VARIANT_MUTATE", false)
    end
end

-- Undo writes stored settings. MSUF's own history restore has already
-- discarded live variant edits and laid the overlay again, so it is lifted
-- without capturing anything and laid once more after the write.
function P.LiftOverlay(name)
    if not Overlaid(name) then return false end
    V.Restore(false)
    return true
end

function P.LayOverlay()
    V.ResolveCurrent()
end

-- settled: the profile came in and is complete; the sync members get only the edits made from here on.
function P.HasOverlay()
    return V and V.HasExternalOverlay("suiteModules")
end

function P.OnActivated(name, settled, repair)
    local active = not Suite.suppressProfileSync and P.Register() and name == Suite.HostBridge.ActiveFrameProfileName()
    local refresh = active and not settled and (SuitePatches(FrameProfile(name)) or V.IsMaterialized(Suite.HostBridge.CurrentFrameProfile()))
    if refresh then
        -- Binding the login profile may already have applied a variant.
        V.Restore()
        NormalizeBase(name, Suite.Database.GetProfile(name))
    end
    if active then SettleTooltips(name, Suite.Database.GetProfile(name)) end
    -- Keep startup repairs on the stored profile, including on hosts without variants.
    local repaired = repair and Suite.Dispatch(repair)
    if refresh then runtime.Apply("SUITE_PROFILE_VARIANT_ACTIVATE", false) end
    -- Binding may already have seeded sync. Only a layout change makes that baseline stale.
    if active then S.RebaseExternal("suiteModules", settled or repaired == true) end
end

function P.Start(settled, repair)
    P.OnActivated(Suite.Database.GetActiveProfileName(), settled, repair)
end
