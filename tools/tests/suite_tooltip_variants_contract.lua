-- Profile variants keep what their old tooltip switches did, against the real MSUF core.
--
--   lua tools/tests/suite_tooltip_variants_contract.lua <Suite root> <MSUF root>
--
-- "Hide item/spell/unit tooltips" with one reveal key became one choice per kind. A variant holds only the fields that
-- differ from its base, so its result depends on the OLD base. An oracle of the old rules checks every base with every
-- patch on every way a variant enters: login (active, inactive), second login, copy, a first login without MSUF's
-- variants, shared bundles, shared variants without a Suite part, and restore points. A profile sync group keeps leaving
-- alone what it left alone before.
local root = assert(arg[1], "Suite root required"):gsub("\\", "/"):gsub("/$", "")
local host = assert(arg[2], "MSUF root required"):gsub("\\", "/"):gsub("/$", "")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local STEP = Support.MigrationStep(root, "NS.MigrateTooltipVisibility")
local KINDS = { hideItems = "showItems", hideSpells = "showSpells", hideUnits = "showUnits" }
local NONE, SHIFT, CTRL, ALT = 1, 2, 3, 4

local function Check(value, why) if not value then error(why, 2) end return value end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end

------------------------------------------------------------------ old profiles and what they did
local BASES = {
    { hideItems = false, hideSpells = false, hideUnits = false, revealModifier = NONE },
    { hideItems = false, hideSpells = false, hideUnits = false, revealModifier = SHIFT },
    { hideItems = false, hideSpells = false, hideUnits = false, revealModifier = ALT },
    { hideItems = true, hideSpells = false, hideUnits = false, revealModifier = NONE },
    { hideItems = true, hideSpells = false, hideUnits = true, revealModifier = SHIFT },
    { hideItems = true, hideSpells = true, hideUnits = false, revealModifier = ALT },
    {},
}
local REMOVE = {}
local PATCHES = {
    { hideItems = true }, { hideSpells = true }, { hideItems = false }, { hideItems = REMOVE },
    { hideItems = true, revealModifier = NONE }, { hideItems = true, revealModifier = CTRL },
    { hideItems = true, revealModifier = ALT }, { hideItems = true, hideUnits = true, scale = 80 },
    { revealModifier = NONE }, { revealModifier = SHIFT }, { revealModifier = ALT }, { revealModifier = REMOVE },
    { hideItems = false, revealModifier = CTRL }, { hideItems = REMOVE, hideSpells = true, revealModifier = REMOVE },
}
local cases = {}
for b, base in ipairs(BASES) do
    for p, patch in ipairs(PATCHES) do cases[#cases + 1] = { name = ("Base %d patch %d"):format(b, p), base = base, patch = patch } end
end

local function Variants(patch)
    local fields = {}
    for key, value in pairs(patch) do
        fields[#fields + 1] = { path = { "suiteModules", "tooltipVisibility", key }, remove = value == REMOVE }
        if value ~= REMOVE then fields[#fields].value = value end
    end
    return { version = 1, entries = { { name = "Raid", enabled = true, conditions = { context = "raid" }, patch = fields } } }
end
local function OldSuite(base)
    local config = Copy(base)
    config.enabled = true
    return { suite = { schema = 1, revision = STEP - 1, modules = { tooltipVisibility = config } } }
end
local KEY_NAMES = { [SHIFT] = "Shift", [CTRL] = "Ctrl", [ALT] = "Alt" }
local function OldEffect(base, patch)
    local rules = {}
    for _, name in ipairs({ "hideItems", "hideSpells", "hideUnits", "revealModifier" }) do
        rules[name] = base[name]
        if patch and patch[name] ~= nil then rules[name] = patch[name] end
        if rules[name] == REMOVE then rules[name] = nil end
    end
    local out = {}
    for old, new in pairs(KINDS) do
        out[new] = rules[old] ~= true and "always" or KEY_NAMES[rules.revealModifier] or "never"
    end
    return out
end
local NEW_KEYS = { "Alt", "Shift", "Ctrl" }
local function Verify(config, expected, label)
    for _, new in pairs(KINDS) do
        local choice = config[new]
        local effect = choice == 1 and "always" or choice == 4 and NEW_KEYS[config.revealModifier] or choice == 5 and "never"
        Check(effect == expected[new], ("%s: %s is %s, expected %s"):format(label, new, tostring(effect or choice), expected[new]))
    end
    for old in pairs(KINDS) do Check(config[old] == nil, label .. ": " .. old .. " is still there") end
end

------------------------------------------------------------------ one login
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local files = Support.TocFiles(root, "MSUF_Suite", "Mainline")
local function MenuWorld()
    local Open = assert(loadfile(host .. "/tools/tests/menu_l4_world.lua"))()
    return Open(host, "Mainline", { page = "home", clientScriptBindings = true, tocMetadata = true,
        beforeCore = function(world)
            assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
        end }).world
end
local function Login(saved, active, withoutVariants, menu)
    local world = menu and MenuWorld() or World.New(host, "Mainline")
    if not menu then
        world:Boot()
        local failure = world:FirstFailure()
        Check(failure == nil, "MSUF did not boot: " .. tostring(failure and failure.message))
    end
    local env, core = world.env, world.core
    local Emulator = assert(loadfile(host .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = Emulator.New()
    env.Enum = setmetatable({ CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel },
        { __index = env.Enum })
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = function() return false end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.IsInInstance = function() return false, "none" end
    env.IsInGroup = function() return false end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name) return name == "MidnightSimpleUnitFrames", name == "MidnightSimpleUnitFrames" end,
        DoesAddOnExist = function() return false end,
        GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    saved = Copy(saved)
    env.MSUF_GlobalDB = { profiles = saved.frames, global = { profileSyncGroups = saved.groups } }
    env.MSUF_DB, env.MSUF_ActiveProfile = saved.frames[active], active
    local Suite = {}
    for _, file in ipairs(files) do
        if file:match("%.lua$") then
            local ok, why = world:LoadFile(root .. "/MSUF_Suite/" .. file, "MSUF_Suite", Suite)
            Check(ok, file .. ": " .. tostring(why))
        end
    end
    local services = core.ProfileVariants
    if withoutVariants then core.ProfileVariants = nil end
    Check(Suite.Database.Initialize(saved.suite), "the Suite profiles did not load")
    core.ProfileRuntime.Apply = function(reason)
        if core.ProfileVariants then services.ResolveCurrent() end
        core.ProfileFields.ApplyExternal(reason)
    end
    local self = { env = env, core = core, Suite = Suite, V = services, frames = env.MSUF_GlobalDB.profiles }
    -- MSUF has applied the login profile already. Then the order of Startup.lua PrepareProfiles and Start.
    if core.ProfileVariants then services.Resolve(env.MSUF_DB, { location = "raid" }) end
    Suite.ProfileVariants.Register()
    function self.Activate(name)
        services.Restore()
        env.MSUF_DB, env.MSUF_ActiveProfile = self.frames[name], name
        -- MSUF binds and applies the variants before it tells the Suite (State/MSUF_Profiles.lua BindProfile).
        if core.ProfileVariants then services.Resolve(env.MSUF_DB, { location = "raid" }) end
        Check(Suite.SuiteProfiles.SyncActive(name), "the profile switch failed: " .. name)
        services.Restore()
        Suite.Suite.Normalize(Suite.DB)
        return Suite.DB.suite.modules.tooltipVisibility
    end
    Check(Suite.SuiteProfiles.SyncActive(active, true), "the login profile did not bind")
    Suite.ProfileVariants.Start(false)
    if not Suite.ProfileVariants.HasOverlay() then Suite.Suite.Normalize(Suite.DB) end
    Suite.ProfileVariants.Start(true)
    function self.Logout()
        services.Restore()
        return { frames = Copy(self.frames), suite = Copy(Suite.RootDB) }
    end
    function self.VerifyAll(moment, prefix)
        for _, case in ipairs(cases) do
            local label = moment .. ", " .. case.name
            local name = (prefix or "") .. case.name
            local config = self.Activate(name)
            Verify(config, OldEffect(case.base), label .. " outside the raid")
            local applied, why = services.Resolve(self.frames[name], { location = "raid" })
            Check(why == nil, label .. ": the variants were refused: " .. tostring(why))
            Check(applied or next(self.frames[name].profileVariants.entries[1].patch) == nil, label .. ": nothing applied")
            Verify(config, OldEffect(case.base, case.patch), label .. " in the raid")
            Check(config.scale == (case.patch.scale or 100), label .. ": another field of the variant is lost")
            services.Restore()
            Verify(config, OldEffect(case.base), label .. " after the raid")
            local states = Suite.DB.suite.moduleState or {}
            Check((states.tooltipVisibility or {}).oldRules == nil, label .. ": the old rules stayed")
        end
    end
    return self
end

local function Stored(active)
    local saved = { frames = {}, suite = { schema = 1, activeProfile = active, profiles = {} } }
    for _, case in ipairs(cases) do
        saved.frames[case.name] = { general = {}, profileVariants = Variants(case.patch) }
        saved.suite.profiles[case.name] = OldSuite(case.base)
    end
    return saved
end

local mode = arg[3]
-- Record separate differences and let Core choose the last matching owner of each field.
local function CheckOverlap(session, name, enabled)
    local config = session.Activate(name)
    local db, variants = session.frames[name], session.V
    local function Resolve(location, spec, patch)
        local _, why = variants.Resolve(db, { location = location, spec = spec })
        Check(why == nil, why)
        Verify(config, OldEffect(BASES[1], patch), name .. " " .. location .. " " .. spec)
    end
    local hidden = { hideItems = true, hideSpells = true, hideUnits = true }
    Resolve("solo", 63, {})
    Check(config.enabled == enabled, name .. ": wrong base activation")
    Resolve("raid", 63, { revealModifier = SHIFT })
    Check(config.enabled == enabled, "key alone changed visibility activation")
    Resolve("solo", 62, hidden)
    hidden.revealModifier = SHIFT
    Resolve("raid", 62, hidden)
    Check(config.enabled == true, "the spec did not enable tooltip visibility")
    local base = Check(session.Suite.ProfileVariants.BaseProfile(name))
    Check(base.suite.modules.tooltipVisibility.enabled == enabled, "the spec changed the base switch")
    Verify(base.suite.modules.tooltipVisibility, OldEffect(BASES[1]), "base during overlap")
    Check(variants.SetManual("Override"))
    hidden.revealModifier, hidden.hideUnits = NONE, false
    Resolve("raid", 62, hidden)
    if host:find("7%.0$") then
        -- Outside a raid only the equipment choice can supply Shift, replacing the manual override.
        local bridge = session.Suite.HostBridge
        Check(bridge.ManualProfileVariant() == "Override", "manual override was not active")
        Check(bridge.ApplyEquipmentVariant("Raid"))
        Check(bridge.ManualProfileVariant() == nil, "equipment kept the manual override")
        hidden.revealModifier, hidden.hideUnits = SHIFT, true
        Resolve("solo", 62, hidden)
        Check(bridge.ApplyEquipmentVariant(nil))
        hidden.revealModifier = NONE
        Resolve("solo", 62, hidden)
    else
        variants.ExchangeSelection("Override", "Raid")
        hidden.revealModifier = SHIFT
        Resolve("raid", 62, hidden)
        variants.ExchangeSelection(nil)
    end
    local current = Variants({ showItems = 5, showSpells = 3 }).entries[1]
    current.name = "Current"
    table.insert(db.profileVariants.entries, 1, current)
    Check(variants.Resolve(db, { location = "raid", spec = 63 }))
    Check(config.showItems == 5 and config.showSpells == 3, "a current choice was treated as a legacy switch")
    table.remove(db.profileVariants.entries, 1)
    Resolve("solo", 63, {})
    variants.Restore()
end

if not mode or mode == "login" or mode == "edit" then
    local name = "Edited"
    local patch = { hideItems = true, hideSpells = true, hideUnits = true, revealModifier = SHIFT }
    local saved = { frames = { [name] = { general = {}, profileVariants = Variants(patch) } },
        suite = { schema = 1, activeProfile = name, profiles = { [name] = OldSuite(BASES[1]) } } }
    local session = Login(saved, name)
    local config, db = session.Activate(name), session.frames[name]
    local variants, settings = session.V, session.Suite.Suite
    Check(variants.BeginRecording("Raid"))
    Check(settings.Set("tooltipVisibility", "revealModifier", CTRL))
    Check(variants.SaveRecording())
    Check(variants.Resolve(db, { location = "raid" }))
    patch.revealModifier = CTRL
    Verify(config, OldEffect(BASES[1], patch), "recorded Ctrl")
    Check(settings.Set("tooltipVisibility", "revealModifier", 1))
    Check(settings.Set("tooltipVisibility", "showUnits", 5))
    Check(variants.BaseSnapshot(db, true))
    variants.Restore()
    Verify(config, OldEffect(BASES[1]), "base after key edit")
    session = Login(session.Logout(), name)
    config = session.Activate(name)
    Check(session.V.Resolve(session.frames[name], { location = "raid" }))
    Verify(config, { showItems = "Alt", showSpells = "Alt", showUnits = "never" }, "active edit after login")
    session.V.Restore()
end

if not mode or mode == "login" or mode == "partial" then
    for _, reverse in ipairs({ false, true }) do
        local first = cases[1].name
        local saved = Stored(first)
        local schema = Variants({ revealModifier = SHIFT })
        local other = Variants({ enabled = true, hideItems = true, hideUnits = true, hideSpells = true }).entries[1]
        other.name, other.conditions = "Spec", { specs = { ["62"] = true } }
        table.insert(schema.entries, reverse and 1 or 2, other)
        local manual = Variants({ revealModifier = NONE, hideUnits = false }).entries[1]
        manual.name, manual.conditions = "Override", { manual = true }
        schema.entries[3] = manual
        saved.frames[first].profileVariants = schema
        local names = { first, "Empty", "Missing", "Scalar", "Disabled" }
        for i = 2, #names do
            local name = names[i]
            saved.frames[name] = Copy(saved.frames[first])
            saved.suite.profiles[name] = OldSuite({})
        end
        saved.suite.profiles.Empty.suite.modules.tooltipVisibility = {}
        saved.suite.profiles.Missing.suite.modules.tooltipVisibility = nil
        saved.suite.profiles.Scalar.suite.modules.tooltipVisibility = false
        saved.suite.profiles.Disabled.suite.modules.tooltipVisibility.enabled = false
        local active = reverse and "Missing" or first
        local session = Login(saved, active)
        for _, name in ipairs(names) do CheckOverlap(session, name, name == first) end
        session = Login(session.Logout(), active)
        for _, name in ipairs(names) do CheckOverlap(session, name, name == first) end
        -- Core captures live edits at snapshot boundaries, including an edit back to the original display.
        local config, db = session.Activate(first), session.frames[first]
        Check(session.V.Resolve(db, { location = "solo", spec = 62 }))
        config.showItems = 1
        Check(session.V.BaseSnapshot(db, true))
        config.showItems = 5
        Check(session.V.BaseSnapshot(db, true))
        Check(session.V.Resolve(db, { location = "raid", spec = 62 }))
        Check(config.showItems == 5 and config.showSpells == 4, "a deliberate Never was recaptured as an old hide switch")
        Check(session.Suite.Suite.Set("tooltipVisibility", "revealModifier", CTRL))
        Check(session.V.Resolve(db, { location = "raid", spec = 62 }))
        Verify(config, { showItems = "never", showSpells = "Ctrl", showUnits = "Ctrl" }, "split key edit")
        Check(session.V.Resolve(db, { location = "solo", spec = 62 }))
        Check(config.revealModifier == 1 and config.showSpells == 5, "the spec took ownership of the raid key")
        session.V.Restore()
    end
end

------------------------------------------------------------------ login, inactive profiles, second login
if not mode or mode == "login" then
    local first = cases[1].name
    local session = Login(Stored(first), first)
    session.VerifyAll("login")
    session = Login(Stored(first), first)
    -- The menu, profile sync and exports can check an inactive profile's variants before its first switch.
    for _, case in ipairs(cases) do
        local db = session.frames[case.name]
        Check(session.V.ValidateForProfile(db, db.profileVariants), case.name .. ": the stored variants were refused")
    end
    -- Copies of inactive profiles carry the converted variants and base.
    for _, case in ipairs(cases) do
        local copy = Check(session.V.BaseSnapshot(session.frames[case.name], true), "the copy failed")
        session.core.ProfileFields.StripExternal(copy)
        session.frames["Copy " .. case.name] = copy
        Check(session.Suite.Database.CreateFromProfile("Copy " .. case.name,
            session.Suite.ProfileVariants.BaseProfile(case.name, true)), "the Suite copy failed")
    end
    session.VerifyAll("copy", "Copy ")
    session.VerifyAll("original of a copy")
    local saved = session.Logout()
    session = Login(saved, cases[#cases].name)
    session.VerifyAll("second login")
    for _, case in ipairs(cases) do
        local before = saved.frames[case.name].profileVariants
        Check(session.core.ProfileFields.Equal(before, session.frames[case.name].profileVariants),
            case.name .. ": the second login changed the variant again")
    end
    -- A key a variant sets in this version is no old key: 1 is Alt, not None.
    local db, config = session.frames[first], session.Activate(first)
    config.showItems, config.revealModifier = 4, 2
    db.profileVariants = Variants({ revealModifier = 1 })
    saved = session.Logout()
    session = Login(saved, first)
    config = session.Suite.DB.suite.modules.tooltipVisibility
    Check(session.V.Resolve(session.frames[first], { location = "raid" }) and config.showItems == 4 and config.revealModifier == 1
        and #session.frames[first].profileVariants.entries[1].patch == 1, "a new key variant was read as an old one")
    -- A profile without variants keeps no old rules a later variant could be read with.
    saved = Stored(first)
    saved.frames[first].profileVariants = nil
    saved.suite.profiles[first] = OldSuite(BASES[5])
    session = Login(saved, first)
    Check(session.Suite.DB.suite.moduleState.tooltipVisibility.oldRules == nil, "a profile without variants kept its old rules")
    -- Every profile once as the login profile, with the variant applying right away.
    for index = 1, #cases, 17 do
        local case = cases[index]
        session = Login(Stored(case.name), case.name)
        config = session.Suite.DB.suite.modules.tooltipVisibility
        session.V.Resolve(session.env.MSUF_DB, { location = "raid" })
        Verify(config, OldEffect(case.base, case.patch), "login profile, " .. case.name)
    end
end

------------------------------------------------------------------ the first login has no variant provider
if not mode or mode == "missing" then
    local first = cases[1].name
    local session = Login(Stored(first), first, true)
    for _, case in ipairs(cases) do session.Activate(case.name) end
    session = Login(session.Logout(), first)
    session.VerifyAll("provider missing at the first login")
end

------------------------------------------------------------------ shared strings
if not mode or mode == "import" then
    local first = cases[1].name
    local session = Login(Stored(first), first)
    local Suite, env = session.Suite, session.env
    local clients = Suite.ProfileClients
    for _, source in ipairs({ clients.Current(), clients.Other(clients.Current()) }) do
        for _, case in ipairs(cases) do
            local old = OldSuite(case.base)
            local carried = clients.Carried({ format = 1, profile = Copy(old), client = source })
            local profile = Check(Suite.ProfileIO.PrepareTable(old, true))
            local text = env.MSUF_EncodeCompactTable({ payload = { general = {}, profileVariants = Variants(case.patch) } }, "MSUF3")
            local offer, why, routed = clients.RouteProfile(profile, carried, text)
            Check(offer ~= nil, why)
            local payload = env.MSUF_TryDecodeCompactString(routed).payload
            payload.profileVariants = Check(session.V.ValidateForProfile(payload, payload.profileVariants))
            local name = "Import " .. source .. " " .. case.name
            session.frames[name] = payload
            Check(Suite.Database.CreateFromProfile(name, profile))
        end
        session.VerifyAll("bundle of " .. source, "Import " .. source .. " ")
    end
    -- MSUF's own strings bring variants without a base. Their own key counts, else the key of the profile they enter.
    local function Shared(base, patch, expected)
        local config = session.Activate(first)
        for _, new in pairs(KINDS) do config[new] = 1 end
        config.revealModifier = 1
        for key, value in pairs(base) do config[key] = value end
        local db = session.frames[first]
        db.profileVariants = Check(session.V.ValidateForProfile({ general = {} }, Variants(patch)))
        Check(session.V.Resolve(db, { location = "raid" }), "a shared variant did not apply")
        Verify(config, expected, "shared variant")
        session.V.Restore()
    end
    Shared({}, { hideItems = true }, { showItems = "never", showSpells = "always", showUnits = "always" })
    Shared({ revealModifier = 2 }, { hideItems = true }, { showItems = "Shift", showSpells = "always", showUnits = "always" })
    Shared({ showUnits = 4 }, { hideItems = true }, { showItems = "Alt", showSpells = "always", showUnits = "Alt" })
    Shared({ revealModifier = 2 }, { hideItems = true, revealModifier = NONE },
        { showItems = "never", showSpells = "always", showUnits = "always" })
    Shared({}, { hideItems = true, revealModifier = ALT }, { showItems = "Alt", showSpells = "always", showUnits = "always" })
    Shared({ showUnits = 4, revealModifier = 2 }, { revealModifier = ALT },
        { showItems = "always", showSpells = "always", showUnits = "Alt" })
    -- A variant at MSUF's field limit stays valid.
    local full = Variants({ revealModifier = SHIFT })
    for i = 2, 512 do full.entries[1].patch[i] = { path = { "player", "field" .. i }, value = 1 } end
    clients.MigrateTooltipVariants({ profileVariants = full }, { hideItems = true })
    Check(#full.entries[1].patch == 512 and session.V.Validate(full), "a full variant passed MSUF's field limit")
    -- Real catalog fields leave no room for derived fields, in either direction.
    local function Full(base, key, size)
        local schema = Variants({ revealModifier = key })
        local fields = schema.entries[1].patch
        for _, id in ipairs(Suite.SuiteOrder) do
            if id ~= "tooltipVisibility" then
                for setting, rule in pairs(Suite.SuiteCatalog[id].rules) do
                    if #fields == size then break end
                    if type(rule.default) == "boolean" and not rule.hidden and setting ~= "enabled" then
                        local value, ok = Suite.ProfileVariants.VariantFieldValue(id, setting, not rule.default)
                        if ok then fields[#fields + 1] = { path = { "suiteModules", id, setting }, value = value } end
                    end
                end
            end
        end
        Check(#fields == size, "not enough catalog fields")
        local saved = { frames = { [first] = { general = {}, profileVariants = schema } },
            suite = { schema = 1, activeProfile = first, profiles = { [first] = OldSuite(base) } } }
        local active = Login(saved, first)
        local config, db = active.Activate(first), active.frames[first]
        Check(active.V.ValidateForProfile(db, db.profileVariants))
        Check(active.V.Resolve(db, { location = "raid" }))
        Verify(config, OldEffect(base, { revealModifier = key }), "full " .. size)
        Check(#db.profileVariants.entries[1].patch == size, "a full variant changed size")
        for i = 2, size do
            local field = fields[i]
            Check(active.core.ProfileFields.Read(db, field.path) == field.value, "missing " .. table.concat(field.path, "."))
        end
        local copy = Check(active.Suite.ProfileVariants.BaseProfile(first))
        Verify(copy.suite.modules.tooltipVisibility, OldEffect(base), "base during full variant")
        active.V.Restore()
        Verify(config, OldEffect(base), "base after full variant")
        local before = Copy(db.profileVariants)
        Check(active.V.BeginRecording("Raid"))
        Check(active.V.SaveRecording())
        Check(active.core.ProfileFields.Equal(before, db.profileVariants), "re-recording changed a full variant")
        if size == 512 and key == SHIFT then
            Check(active.V.BeginRecording("Raid"))
            Check(active.Suite.Suite.Set("tooltipVisibility", "revealModifier", CTRL))
            Check(active.V.SaveRecording())
            Check(active.V.Resolve(db, { location = "raid" }))
            Verify(config, OldEffect(base, { revealModifier = CTRL }), "inherited hides after Ctrl")
            Check(#db.profileVariants.entries[1].patch == size, "a key edit added fields")
        end
        active.V.Restore()
    end
    for _, size in ipairs({ 511, 512 }) do
        for _, key in ipairs({ NONE, SHIFT }) do
            Full({ hideItems = true, hideSpells = true, hideUnits = true, revealModifier = key == NONE and SHIFT or NONE }, key, size)
        end
    end
end

------------------------------------------------------------------ restore points from before the update
if not mode or mode == "restore" then
    local first = cases[1].name
    local session = Login(Stored(first), first, false, true)
    local W, env = session.core.ProfileWorkbench, session.env
    local public = session.core.PublicGlobals
    -- MSUF 7.0 hands no staged variants to its providers.
    local staged = host:find("7%.0$") == nil
    for index = 1, staged and #cases or 0, 5 do
        local case = cases[index]
        for _, keepOwn in ipairs({ false, true }) do
            public.MSUF_Profiles_SetImportVariants(not keepOwn)
            local point = Check(W.Snapshot())
            point.core.profileVariants = Variants(case.patch)
            point.core.suiteModules = nil
            for _, value in pairs(point.providers) do
                if value.suite then value.suite = OldSuite(case.base).suite end
            end
            -- With "Import profile variants" off MSUF checks the variants before the provider sees them. A lone key
            -- then no longer says whether 1 was None or Alt.
            if not (keepOwn and case.patch.revealModifier and case.patch.hideItems == nil) then
                -- The profile it returns to has other rules by now.
                local now = session.Suite.DB.suite.modules.tooltipVisibility
                local held = OldEffect(case.base).showItems ~= "never" and case.base.revealModifier ~= NONE
                now.showItems, now.showSpells, now.showUnits, now.revealModifier = 1, 1, 1, held and 1 or 2
                Check(W.ApplySnapshot(point, "restore"))
                session.V.Restore()
                local config = session.Suite.DB.suite.modules.tooltipVisibility
                local label = "restore point, " .. case.name .. (keepOwn and ", variants off" or "")
                Verify(config, OldEffect(case.base), label .. " outside the raid")
                session.V.Resolve(env.MSUF_DB, { location = "raid" })
                Verify(config, OldEffect(case.base, case.patch), label .. " in the raid")
                session.V.Restore()
            end
        end
    end
end

------------------------------------------------------------------ settings a sync group leaves alone
if not mode or mode == "sync" then
    local function Path(key) return { "suiteModules", "tooltipVisibility", key } end
    local function Names(list)
        local out = {}
        for i, path in ipairs(list) do out[i] = path[2] == "tooltipVisibility" and path[3] or table.concat(path, ".") end
        return table.concat(out, " ")
    end
    -- No variant at all: the saved exclusions still follow the new names.
    local saved = { frames = { A = { general = {} }, B = { general = {} } },
        suite = { schema = 1, activeProfile = "A", profiles = { A = OldSuite(BASES[1]), B = OldSuite(BASES[6]) } },
        groups = { { name = "Tooltips", members = { A = true, B = true }, modules = { ["suite:tooltipVisibility"] = true },
            exclude = { Path("hideItems"), { "general", "hideItems" }, Path("showSpells"), Path("hideSpells"),
                Path("revealModifier") } } } }
    local session = Login(saved, "A")
    local group = session.env.MSUF_GlobalDB.global.profileSyncGroups[1]
    Check(Names(group.exclude) == "showItems general.hideItems showSpells revealModifier",
        "the saved sync exclusions are " .. Names(group.exclude))
    local sync = session.core.ProfileSync
    sync.Activate(true)
    local a = session.Suite.DB.suite.modules.tooltipVisibility
    a.showItems, a.showSpells, a.showUnits, a.revealModifier = 2, 2, 2, 3
    Check(sync.Flush())
    local b = session.Suite.Database.GetProfile("B").suite.modules.tooltipVisibility
    Check(b.showUnits == 2, "the shared setting did not reach the other profile")
    Check(b.showItems == 4 and b.showSpells == 4 and b.revealModifier == 1, "a sync overwrote a setting the group leaves alone")
    local after = session.Logout()
    after.groups = Copy(session.env.MSUF_GlobalDB.global.profileSyncGroups)
    session = Login(after, "B")
    Check(session.core.ProfileFields.Equal(after.groups, session.env.MSUF_GlobalDB.global.profileSyncGroups),
        "the second login changed the sync group again")
end
print("suite_tooltip_variants_contract: ok (" .. #cases .. " old variants, " .. (mode or "all ways") .. ")")
