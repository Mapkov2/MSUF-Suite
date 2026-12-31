-- Profile variants that set something this Suite does not have: a setting a later version retired, or one only the
-- other client offers.
--
--   lua tools/tests/suite_profile_variants_missing_settings_contract.lua <Suite root>
--
-- MSUF checks every variant of a profile before it stores one of them or imports the profile, and refuses the whole
-- list for one field the Suite calls invalid. Such a field leaves its variant instead, like a retired setting leaves
-- an imported profile; automation and values of a wrong kind stay refused. Runs MSUF 8.0's real variants, recorder,
-- codec and import with the real Suite core on Retail and WoW Forever, and sends a profile string each way.
local suiteRoot = assert(arg[1], "Suite root required")
local root = os.getenv("MSUF_SUITE_TEST_HOST") or suiteRoot .. "/../MidnightSimpleUnitFrames-8.0"
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
local checks, label = 0, ""
local function Check(value, reason)
    checks = checks + 1
    if not value then error(label .. ": " .. reason, 2) end
    return value
end

local function World(flavor, beforeSuite, stored)
    local mw = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()(root, flavor, {
        page = "home", clientScriptBindings = true, tocMetadata = true,
        beforeCore = function(world)
            assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
        end })
    local env, Suite = mw.env, {}
    -- MSUF's offline C_EncodingUtil: the real profile codec runs.
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    local function Loaded(name) return name == "MidnightSimpleUnitFrames", name == "MidnightSimpleUnitFrames" end
    env.C_AddOns = { GetAddOnMetadata = function() end, DoesAddOnExist = function() return false end, IsAddOnLoaded = Loaded,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end }
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or nil end
    if beforeSuite then beforeSuite(mw) end
    for _, file in ipairs(Support.TocFiles(suiteRoot, "MSUF_Suite", "Mainline")) do
        if file:match("%.lua$") then
            local ok, why = mw.world:LoadFile(suiteRoot .. "/MSUF_Suite/" .. file, "MSUF_Suite", Suite)
            assert(ok, file .. ": " .. tostring(why))
        end
        if file == "Core/API.lua" then break end
    end
    env.MSUFSuite = Suite
    assert(Suite.Database.Initialize(stored))
    env.MSUFSuiteDB = Suite.RootDB
    -- The module addons are not under test; settings, profiles and variants are.
    Suite.Suite.Apply = function() return true end
    Suite.Suite.ApplyAll = function() return true end
    Suite.Suite.Normalize(Suite.DB)
    Suite.Suite.started = true
    Suite.ProfileVariants.Start(true)
    return { env = env, Suite = Suite, Variants = mw.core.ProfileVariants, Fields = mw.core.ProfileFields, Host = mw.core.PublicGlobals }
end
local worlds = { Mainline = World("Mainline"), Forever = World("Forever") }
-- A setting each client has and the other one does not.
local OWN = { Mainline = { "objectives", "showForcesBar", false }, Forever = { "announcements", "showBiome", false } }
local OTHER = { Mainline = "Forever", Forever = "Mainline" }

local function Field(id, key, value) return { path = { "suiteModules", id, key }, value = value, remove = value == nil } end
local function Schema(dungeon, outside)
    return { version = 1, entries = {
        { name = "Dungeon", enabled = true, conditions = { context = "party" }, patch = dungeon },
        { name = "Outside", enabled = true, conditions = { context = "solo" }, patch = outside },
    } }
end
-- What the named variant sets, "module.setting=value" in a fixed order.
local function Sets(schema, name)
    for _, entry in ipairs(schema.entries) do
        if entry.name == name then
            local out = {}
            for _, field in ipairs(entry.patch) do
                out[#out + 1] = table.concat(field.path, ".", 2) .. "=" .. (field.remove and "default" or tostring(field.value))
            end
            table.sort(out)
            return table.concat(out, " ")
        end
    end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    label = flavor
    local w = worlds[flavor]
    local env, Suite, Variants = w.env, w.Suite, w.Variants
    local catalog, missing = Suite.SuiteCatalog, OWN[OTHER[flavor]]
    Check((Suite.Client.isForever == true) == (flavor == "Forever"), "the harness loaded the wrong client")
    Check(catalog.threatMeter == nil and catalog.actionbars.rules.pagingTarget == nil
        and catalog[missing[1]] and catalog[missing[1]].rules[missing[2]] == nil
        and worlds[OTHER[flavor]].Suite.SuiteCatalog[missing[1]].rules[missing[2]], "the settings of this contract exist here")
    -- A module and a setting that retired, one of them set back to its default, and a setting of the other client.
    local function Old()
        return Schema({ Field("actionbars", "pagingTarget", true), Field("chat", "windowWidth", 600), Field("threatMeter", "enabled", true),
            Field("threatMeter", "mainX") }, { Field(unpack(missing)), Field("chat", "windowWidth", 500), Field("chat", "windowHeight") })
    end
    local db = env.MSUF_DB
    local width = Suite.Suite.Config("chat").windowWidth

    -- Applying the variant uses what exists here.
    db.profileVariants = Old()
    Check(Variants.Resolve(db, { location = "party" }) and Suite.Suite.Config("chat").windowWidth == 600, "the variant did not apply")
    Variants.Restore()
    Check(Suite.Suite.Config("chat").windowWidth == width, "the variant did not end")

    -- MSUF's "Create variant": the list with one more entry.
    db.profileVariants = Old()
    local schema = w.Fields.Copy(db.profileVariants)
    schema.entries[3] = { name = "Raid", conditions = {}, patch = {} }
    local ok, why = Variants.Replace(db, schema)
    Check(ok, "a new variant was refused: " .. tostring(why))
    Check(#db.profileVariants.entries == 3 and Sets(db.profileVariants, "Dungeon") == "chat.windowWidth=600"
        and Sets(db.profileVariants, "Outside") == "chat.windowHeight=default chat.windowWidth=500",
        "the variants did not keep exactly the settings that exist here: " .. Sets(db.profileVariants, "Dungeon") .. " | "
        .. Sets(db.profileVariants, "Outside"))

    -- "Edit variant values" and "Save variant values" of a variant.
    db.profileVariants = Old()
    ok, why = Variants.BeginRecording("Dungeon")
    Check(ok, "editing a variant was refused: " .. tostring(why))
    assert(Suite.Suite.Set("chat", "windowWidth", 620))
    ok, why = Variants.SaveRecording()
    Check(ok, "saving an edited variant was refused: " .. tostring(why))
    Check(Sets(db.profileVariants, "Dungeon") == "chat.windowWidth=620", "the edit was not saved: " .. Sets(db.profileVariants, "Dungeon"))
    Variants.Restore()
    local modules = Suite.DB.suite.modules
    Check(modules.threatMeter == nil and modules.actionbars.pagingTarget == nil and modules[missing[1]][missing[2]] == nil
        and modules.chat.windowWidth == width, "editing a variant wrote its values into the profile")

    -- What never belongs in a variant is still refused, beside a missing setting, too.
    for _, field in ipairs({ Field("quests", "enabled", true), Field("loot", "quickLoot", true), Field("nameplates", "enabled", false),
        Field("chat", "windowWidth", "wide") }) do
        local clean, reason = Variants.ValidateForProfile(db, Schema({ field, Field("threatMeter", "enabled", true) }, {}))
        Check(clean == nil and reason == "invalid setting value", "a variant may hold " .. field.path[2] .. "." .. field.path[3])
    end
    -- A variant without such a field is not rebuilt.
    local patch = { Field("chat", "windowWidth", 600), { path = { "general", "fontSize" }, value = 14, remove = false } }
    Check(w.Fields.TranslatePatch(patch) == patch, "a variant that only sets what exists here was rebuilt")
end

------------------------------------------------------------------ profile strings between the clients
-- The variant is recorded on one client, with a setting both have and one only that client has.
local function Export(flavor, settings)
    local w = worlds[flavor]
    w.env.MSUF_DB.profileVariants = Schema({}, {})
    assert(w.Variants.BeginRecording("Dungeon"))
    for _, item in ipairs(settings) do assert(w.Suite.Suite.Set(unpack(item))) end
    assert(w.Variants.SaveRecording())
    return assert(w.Suite.SuiteProfiles.Export({})), assert(w.Host.MSUF_ExportSelectionToString("all"))
end
-- A Core-only session can edit a mixed variant without seeing the Suite settings.
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local sender = worlds[OTHER[flavor]]
    label = OTHER[flavor] .. " to " .. flavor .. " late Suite"
    local first, second = flavor == "Forever" and 1 or 62, flavor == "Forever" and 2 or 63
    local schema = Schema({ Field("cooldownManager", "specPositions", false),
        Field("chat", "windowWidth", 640), Field("chat", "windowHeight"), Field("chat", "lockWindowSize") }, {})
    schema.entries[1].conditions = { specs = { [tostring(first)] = true } }
    sender.env.MSUF_DB.profileVariants = schema
    local frames = assert(sender.Host.MSUF_ExportSelectionToString("all"))
    local baseWidth, width
    local receiver = World(flavor, function(mw)
        local host, variants = mw.core.PublicGlobals, mw.core.ProfileVariants
        assert(host.MSUF_ImportFromString(frames))
        local db = mw.env.MSUF_DB
        local before = Sets(db.profileVariants, "Dungeon")
        Check(before == "chat.lockWindowSize=default chat.windowHeight=default chat.windowWidth=640 cooldownManager.specPositions=false",
            "import lost the dormant patch")
        assert(variants.BeginRecording("Dungeon"))
        assert(variants.SaveRecording())
        Check(Sets(db.profileVariants, "Dungeon") == before, "saving without Suite dropped an untouched override")
        assert(variants.BeginRecording("Dungeon"))
        baseWidth = db.gf_party.width
        width = baseWidth + 3
        db.gf_party.width = width
        assert(variants.SaveRecording())
        Check(db.suiteModules == nil, "Core stored a copy of Suite settings")
        assert(host.MSUF_ImportFromString(assert(host.MSUF_ExportSelectionToString("all"))))
    end)
    local db, variants = receiver.env.MSUF_DB, receiver.Variants
    local cdm = receiver.Suite.Suite.Config("cooldownManager")
    local chat = receiver.Suite.Suite.Config("chat")
    Check(Sets(db.profileVariants, "Dungeon"):find("chat.windowHeight=default", 1, true), "lost an explicit default")
    local baseChat = chat.windowWidth
    for _, spec in ipairs({ first, second, first }) do
        variants.Resolve(db, { spec = spec })
        local active = spec == first
        Check(cdm.specPositions == (not active) and chat.windowWidth == (active and 640 or baseChat),
            "Suite did not recover its spec overrides")
        Check(db.gf_party.width == (active and width or baseWidth), "the Core edit changed the base")
    end
    variants.Restore()
    -- A preset's initial height need not equal the setting's reset value.
    local height = receiver.Suite.SuiteCatalog.chat.rules.windowHeight.default
    assert(receiver.Suite.Suite.Set("chat", "windowHeight", height))
    assert(variants.BeginRecording("Dungeon"))
    assert(receiver.Suite.Suite.Set("cooldownManager", "specPositions", true))
    assert(variants.SaveRecording())
    Check(not Sets(db.profileVariants, "Dungeon"):find("specPositions", 1, true), "returning to the base kept the override")
    Check(Sets(db.profileVariants, "Dungeon"):find("chat.windowHeight=default", 1, true),
        "saving with Suite lost an untouched default equal to the base")
    variants.Restore()
    assert(receiver.Suite.Suite.Set("chat", "windowHeight", height + 10))
    assert(receiver.Suite.Suite.Set("chat", "lockWindowSize", true))
    assert(variants.BeginRecording("Dungeon"))
    Check(chat.windowHeight == height, "the variant followed a later base edit instead of its default")
    Check(chat.lockWindowSize == false, "the variant did not resolve the false default")
    assert(variants.SaveRecording())
    Check(Sets(db.profileVariants, "Dungeon"):find("chat.windowHeight=default", 1, true),
        "saving with Suite replaced an untouched default with a fixed value")
    Check(Sets(db.profileVariants, "Dungeon"):find("chat.lockWindowSize=default", 1, true),
        "saving with Suite replaced a reset with a fixed false")
    assert(variants.BeginRecording("Dungeon"))
    assert(receiver.Suite.Suite.Set("chat", "windowHeight", height + 20))
    assert(variants.SaveRecording())
    Check(Sets(db.profileVariants, "Dungeon"):find("chat.windowHeight=" .. (height + 20), 1, true),
        "the old default displaced an explicit edit")
end

-- Startup repairs the stored layout after binding the profile, before its variant is applied.
do
    local sync
    local w = World("Mainline", function(mw)
        sync = mw.core.ProfileSync
        assert(mw.core.PublicGlobals.MSUF_CreateProfile("Member"))
        assert(sync.Replace({ { name = "CDM", members = { [mw.env.MSUF_ActiveProfile] = true, Member = true },
            modules = { ["suite:cooldownManager"] = true } } }))
    end)
    local suite, db, variants = w.Suite, w.env.MSUF_DB, w.Variants
    local profiles, store = suite.SuiteProfiles, suite.Database
    local owner = assert(profiles.Active())
    assert(store.Create("Other", true))
    assert(store.Create("Member", true))
    local function Member() return store.GetProfile("Member").suite.modules.cooldownManager end
    suite.Suite.started = false
    local function Login(baseY, overlayY, rebind)
        variants.Restore()
        local config = suite.Suite.Config("cooldownManager")
        config.enabled, config.ext_anchor, config.ext_y, config.def_x = true, 3, baseY, 137
        if rebind then
            local member = Member()
            member.ext_anchor, member.ext_y, member.def_x, member.def_y = 3, -150, 55, 29
            assert(store.Activate("Other", nil, true))
        end
        db.profileVariants = Schema({ Field("cooldownManager", "ext_y", overlayY) }, {})
        db.profileVariants.entries[1].conditions = {}
        local receipt = { status = "complete", profile = "forever", frameProfileName = owner }
        suite.RootDB.installation = receipt
        assert(profiles.SyncActive(owner, true))
        local repair = baseY == -380
        if rebind then
            assert(variants.HasExternalOverlay("suiteModules"), "binding did not apply the variant")
            if not repair then suite.Suite.Config("cooldownManager").def_y = -57 end
        end
        suite.ProfileVariants.Start(false, profiles.EnsureRetailForeverCooldownLayout)
        config = suite.Suite.Config("cooldownManager")
        assert(receipt.foreverAnchorRevision == 1 and config.ext_y == overlayY, "repair changed the live variant")
        if rebind then
            -- A profile switch can flush before the delayed Start(true).
            assert(w.Host.MSUF_SwitchProfile("Member"))
            local member = suite.Suite.Config("cooldownManager")
            assert(member.ext_anchor == 3 and member.ext_y == -150 and member.def_x == 55,
                "startup synced the repair to another profile")
            assert(member.def_y == (repair and 29 or -57), "startup synced the wrong vertical offset")
            assert(w.Host.MSUF_SwitchProfile(owner))
            config = suite.Suite.Config("cooldownManager")
            assert(config.ext_y == overlayY, "switching back lost the live variant")
            config.def_y = 61
            assert(sync.Flush())
            assert(Member().def_y == 61, "the first edit after startup did not sync")
        end
        variants.Restore()
        assert(config.ext_anchor == (repair and 14 or 3) and config.ext_y == (repair and 0 or baseY)
            and config.def_x == (repair and 0 or 137), "repair used the variant instead of the stored layout")
        assert(Sets(db.profileVariants, "Dungeon") == "cooldownManager.ext_y=" .. overlayY, "repair rewrote the variant")
        -- A fresh login must leave a personal layout alone, even at the old factory Y.
        config.ext_anchor, config.ext_y, config.def_x = 3, -380, 73
        local nextWorld = World("Mainline", function(mw)
            mw.env.MSUF_DB.profileVariants = w.Fields.Copy(db.profileVariants)
        end, suite.CopyValue(suite.RootDB))
        local nextSuite = nextWorld.Suite
        nextSuite.Suite.started = false
        assert(nextSuite.SuiteProfiles.SyncActive(owner, true))
        nextSuite.ProfileVariants.Start(false, nextSuite.SuiteProfiles.EnsureRetailForeverCooldownLayout)
        config = nextSuite.Suite.Config("cooldownManager")
        assert(config.ext_y == overlayY and nextSuite.RootDB.installation.foreverAnchorRevision == 1,
            "a second login lost the variant or the migration receipt")
        nextWorld.Variants.Restore()
        assert(config.ext_anchor == 3 and config.ext_y == -380 and config.def_x == 73,
            "a second login repaired the same layout twice")
    end
    for _, rebind in ipairs({ false, true }) do
        Login(-100, -380, rebind)
        Login(-380, -100, rebind)
    end
end

local strings = {}
for flavor, own in pairs(OWN) do
    strings[flavor] = { Export(flavor, { { "chat", "windowWidth", 640 }, own }) }
    label = flavor
    Check(Sets(worlds[flavor].env.MSUF_DB.profileVariants, "Dungeon"):find(own[2], 1, true), "the variant did not record " .. own[2])
end
for flavor, w in pairs(worlds) do
    label = "to " .. flavor
    local full, frames = unpack(strings[OTHER[flavor]])
    local job, reason = w.Suite.SuiteProfiles.BeginImport(full, "Shared")
    local done, imported = false, false
    while job and not done do done, imported, reason = job:Step() end
    Check(imported, "the full profile was refused: " .. tostring(reason))
    Check(Sets(w.env.MSUF_GlobalDB.profiles.Shared.profileVariants, "Dungeon") == "chat.windowWidth=640",
        "the full profile lost its variant: " .. tostring(Sets(w.env.MSUF_GlobalDB.profiles.Shared.profileVariants, "Dungeon")))
    w.env.MSUF_DB.profileVariants = nil
    local ok, why = w.Host.MSUF_ImportFromString(frames)
    Check(ok, "MSUF's own profile string was refused: " .. tostring(why))
    Check(Sets(w.env.MSUF_DB.profileVariants, "Dungeon") == "chat.windowWidth=640", "MSUF's own profile string lost its variant")
end

-- Threat, a meter only Forever has, is one past Retail's last. There the variant leaves the window its own meter instead
-- of picking that last one, Enemy damage taken.
do
    local id = "damageMeter"
    local function Last(w, key) return #w.Suite.SuiteCatalog[id].rules[key].choices end
    local window, combat = Last(worlds.Forever, "w2Type"), Last(worlds.Forever, "w1CombatType")
    local _, frames = Export("Forever", { { id, "w2Type", window }, { id, "w1CombatType", combat }, { "chat", "windowWidth", 660 } })
    for flavor, w in pairs(worlds) do
        label = "Threat to " .. flavor
        local forever, config = flavor == "Forever", w.Suite.Suite.Config(id)
        Check((Last(w, "w2Type") == window and Last(w, "w1CombatType") == combat) == forever, "Threat is not Forever's own meter")
        local own, fight = config.w2Type, config.w1CombatType
        local ok, why = w.Host.MSUF_ImportFromString(frames)
        Check(ok, "the string was refused: " .. tostring(why))
        w.Variants.Resolve(w.env.MSUF_DB, { location = "party" })
        config = w.Suite.Suite.Config(id)
        Check(w.Suite.Suite.Config("chat").windowWidth == 660, "the variant did not apply")
        Check(config.w2Type == (forever and window or own), "the window shows " .. w.Suite.DamageMeterTypeLabels[config.w2Type])
        Check(config.w1CombatType == (forever and combat or fight), "the window's meter in combat is choice " .. config.w1CombatType)
        w.Variants.Restore()
        Check(Sets(w.env.MSUF_DB.profileVariants, "Dungeon") == "chat.windowWidth=660"
            .. (forever and (" damageMeter.w1CombatType=%d damageMeter.w2Type=%d"):format(combat, window) or ""),
            "the variant holds " .. Sets(w.env.MSUF_DB.profileVariants, "Dungeon"))
        w.env.MSUF_DB.profileVariants = Schema({ Field("chat", "windowWidth", 640) }, {})
    end
end

-- A profile made from the one in use is no transfer: it keeps the variants whatever the profiles page's two switches say.
for flavor, w in pairs(worlds) do
    label = flavor .. " copies"
    local P, host, source = w.Suite.SuiteProfiles, w.Host, w.env.MSUF_ActiveProfile
    local minimap = assert(P.ExportModule("minimap"))
    local makes = {
        { "Save setup as", function(name) return P.SaveAs(name) end },
        { "Setup with a frame color", function(name)
            return P.InstallSuiteFactory(source, w.Suite.CopyValue(w.Suite.DB), nil, nil, nil,
                { frameColors = { unit = "dark" }, colorProfileName = name, screenHeight = false })
        end },
        { "Module into a new profile", function(name) return P.ImportModuleIntoNew(name, minimap) end },
        { "Module job into a new profile", function(name)
            local job, reason = P.BeginImport(minimap, name)
            local done, ok = false, false
            while job and not done do done, ok, reason = job:Step() end
            return ok, reason
        end },
    }
    for index, off in ipairs({ "MSUF_Profiles_SetExportVariants", "MSUF_Profiles_SetImportVariants" }) do
        host[off](false)
        for _, make in ipairs(makes) do
            local name = make[1] .. " " .. index
            local ok, why = make[2](name)
            Check(ok and w.env.MSUF_ActiveProfile == name, name .. " failed: " .. tostring(why))
            Check(w.env.MSUF_DB.profileVariants and Sets(w.env.MSUF_DB.profileVariants, "Dungeon") == "chat.windowWidth=640",
                name .. " lost the variants")
            Check(P.Activate(source), "the source profile did not come back")
        end
        -- The switches still hold for a text.
        local text = assert(P.Export({}))
        local job, reason = P.BeginImport(text, "Text " .. index)
        local done, ok = false, false
        while job and not done do done, ok, reason = job:Step() end
        Check(ok, "the text was refused: " .. tostring(reason))
        Check(not w.env.MSUF_DB.profileVariants or #w.env.MSUF_DB.profileVariants.entries == 0, "a text ignored the switch")
        Check(P.Activate(source), "the source profile did not come back")
        host[off](true)
    end
end

-- Unsupported overrides must be absent on the visiting client, yet come
-- back with the same variant on a full round trip. A module has no variants.
local function Envelope(w, bundle)
    local raw = bundle:match("MSUFM[12]:(MSUF3:[^\n]+)")
    return assert(w.env.MSUF_TryDecodeCompactString(assert(raw)))
end
local function WithOverrides(w, bundle, packed)
    local envelope = Envelope(w, bundle)
    envelope.clientVariants = packed
    local encoded = assert(w.env.MSUF_EncodeCompactTable(envelope, "MSUF3"))
    return (bundle:gsub("MSUFM1:MSUF3:[^\n]+", function() return "MSUFM1:" .. encoded end))
end
local function ExistingTarget(w, module, bundle, changed, forged)
    local suite, host = w.Suite, w.Host
    local profiles, name = suite.SuiteProfiles, suite.Database.GetActiveProfileName()
    local localText = assert(suite.DB.suite.clientVariants)
    host.MSUF_Profiles_SetImportVariants(false)
    local skipped = assert(profiles.WorkbenchPrepareBundle(forged))
    host.MSUF_Profiles_SetImportVariants(true)
    Check(skipped.profile.suite.clientVariants == localText, "turning off variant import lost the existing overrides")
    local partial = WithOverrides(w, changed, nil)
    local existing = assert(profiles.WorkbenchPrepareBundle(partial))
    local retained = w.env.MSUF_TryDecodeCompactString(existing.profile.suite.clientVariants)
    Check(retained and retained[module].Dungeon and not retained[module].Outside,
        "same-client replacement lost a matching variant or revived a removed one")
    Check(not retained.damageMeter or not retained.damageMeter.Dungeon.w1Type, "retained a superseded meter")
    suite.DB.suite.clientVariants = Envelope(w, forged).clientVariants
    local invalid = assert(profiles.WorkbenchPrepareBundle(partial))
    Check(not invalid.profile.suite.clientVariants, "retained malformed local settings")
    suite.DB.suite.clientVariants = localText
    assert(profiles.Import("Independent", WithOverrides(w, bundle, nil)))
    Check(not suite.DB.suite.clientVariants, "independent import took parked values from another profile")
    assert(profiles.Activate(name))
    local factory = suite.CopyValue(suite.DB)
    factory.suite.clientVariants = nil
    assert(profiles.InstallSuiteFactory(name, factory))
    Check(suite.DB.suite.clientVariants == localText, "setup kept the frames but lost their parked values")
    assert(profiles.InstallSuiteFactory(name, factory, nil, nil, nil,
        { frameColors = { unit = "dark" }, colorProfileName = "Recolored", screenHeight = false }))
    Check(suite.DB.suite.clientVariants == localText, "recoloring the existing frames lost their parked values")
end
local origin = { Mainline = worlds.Mainline.env.MSUF_ActiveProfile, Forever = worlds.Forever.env.MSUF_ActiveProfile }
local function RoundTrip(flavor)
    label = flavor .. " returning variants"
    local home, away = worlds[flavor], worlds[OTHER[flavor]]
    for client, world in pairs(worlds) do
        world.Variants.Restore()
        assert(world.Suite.SuiteProfiles.Activate(origin[client]))
    end
    local own = OWN[flavor]
    local entry = Schema({ Field("chat", "windowWidth", 660), Field(unpack(own)) },
        { Field("chat", "windowWidth", 620), Field(own[1], own[2]) })
    local patch = entry.entries[1].patch
    patch[#patch + 1] = { path = { "auras3", "shared", "iconSize" }, value = 46 }
    entry.entries[3] = { name = "Arena", enabled = true, conditions = { context = "arena" }, patch = {
        { path = { "auras3", "shared", "iconSize" }, value = 49 },
        Field("cooldownManager", "cdColor", "ff0000"), Field(unpack(own)),
    } }
    if flavor == "Forever" then
        local rules = home.Suite.SuiteCatalog.damageMeter.rules
        for key, rule in pairs(rules) do
            if rule.choices and rule.choices[#rule.choices] == "Threat" then
                patch[#patch + 1] = Field("damageMeter", key, #rule.choices)
            end
        end
        Check(#patch == 38, "Threat inventory changed")
    end
    home.Suite.DB.suite.clientVariants = nil
    home.env.MSUF_DB.profileVariants = entry
    local from, to = home.Suite.SuiteProfiles, away.Suite.SuiteProfiles
    assert(to.Import("Visit", assert(from.Export({}))))
    local visited = away.env.MSUF_DB.profileVariants
    Check(Sets(visited, "Dungeon") == "chat.windowWidth=660" and Sets(visited, "Outside") == "chat.windowWidth=620",
        "inactive settings reached live patches: " .. Sets(visited, "Dungeon"))
    local point = assert(to.CaptureWorkbenchSkin())
    local retained = point.suite.clientVariants
    away.Suite.DB.suite.clientVariants = nil
    assert(to.RestoreWorkbenchSkin(point, "undo"))
    Check(retained and away.Suite.DB.suite.clientVariants == retained, "undo lost dormant overrides")
    assert(to.SaveAs("Visit copy"))
    local bundle = assert(to.Export({}))
    assert(from.Import("Return", bundle))
    for _, name in ipairs({ "Dungeon", "Outside", "Arena" }) do
        Check(Sets(home.env.MSUF_DB.profileVariants, name) == Sets(entry, name), "round trip lost " .. name .. " overrides")
    end
    local packed = Envelope(away, bundle).clientVariants
    Check(type(packed) == "string" and #packed <= 65536, "bad size for stored overrides")
    Check(Envelope(away, assert(to.ExportModule(own[1]))).clientVariants == nil, "module leaked overrides")
    local invalid = away.env.MSUF_TryDecodeCompactString(packed)
    invalid[own[1]].Dungeon.enabled = true
    local forged = WithOverrides(away, bundle, away.env.MSUF_EncodeCompactTable(invalid, "MSUF3"))
    local result, reason = from.WorkbenchPrepareBundle(forged)
    Check(not result and reason == "Invalid settings of the other WoW version", "injected a module switch")
    local rawFrames = bundle:match("^MSUFS%d:([^\n]+)")
    local frame = away.env.MSUF_TryDecodeCompactString(rawFrames)
    local full = (frame.msuf6 or frame).payload.profileVariants.entries[1].patch
    for i = #full + 1, 512 do full[i] = Field("chat", "windowWidth", 620) end
    local large = away.env.MSUF_EncodeCompactTable(frame, "MSUF3")
    local crowded = bundle:gsub("^(MSUFS%d:)[^\n]+", function(prefix) return prefix .. large end)
    result, reason = from.WorkbenchPrepareBundle(crowded)
    Check(not result and reason == "Suite profile is too large", "silent loss at the 512-field limit")
    point = assert(to.CaptureWorkbenchSkin())
    point.suite.clientVariants = Envelope(away, forged).clientVariants
    Check(not to.RestoreWorkbenchSkin(point, nil, "profile-workbench") and away.Suite.DB.suite.clientVariants == retained,
        "an edited restore point bypassed validation")
    away.Host.MSUF_Profiles_SetExportVariants(false)
    Check(Envelope(away, assert(to.Export({}))).clientVariants == nil, "disabled export leaked overrides")
    away.Host.MSUF_Profiles_SetExportVariants(true)
    home.Host.MSUF_Profiles_SetImportVariants(false)
    assert(from.Import("No variants", forged))
    local inactive = home.env.MSUF_DB.profileVariants
    Check(not home.Suite.DB.suite.clientVariants and (not inactive or #inactive.entries == 0), "disabled import retained overrides")
    home.Host.MSUF_Profiles_SetImportVariants(true)
    visited = away.env.MSUF_DB.profileVariants
    visited.entries[2].name = "Renamed"
    if flavor == "Forever" then
        local fields = visited.entries[1].patch
        fields[#fields + 1] = Field("damageMeter", "w1Type", 3)
    end
    local changed = assert(to.Export({}))
    local filtered = away.env.MSUF_TryDecodeCompactString(Envelope(away, changed).clientVariants)
    Check(not filtered[own[1]].Outside and (not filtered.damageMeter or not filtered.damageMeter.Dungeon.w1Type),
        "export carried a removed name or replaced path")
    assert(from.Import("Changed", WithOverrides(away, changed, packed)))
    local after = home.env.MSUF_DB.profileVariants
    Check(Sets(after, "Renamed") == "chat.windowWidth=620" and not Sets(after, "Outside"), "revived a renamed variant")
    if flavor == "Forever" then
        Check(Sets(after, "Dungeon"):find("damageMeter.w1Type=3", 1, true), "Threat replaced an edited meter")
    end
    ExistingTarget(away, own[1], bundle, changed, forged)
end
RoundTrip("Mainline")
RoundTrip("Forever")

-- Exercise the host limits with the real compact codec, including the
-- longest supply list and every window's one-sided meter choices.
do
    local suite = worlds.Forever.Suite
    local storage, all = suite.ProfileStorage, {}
    for id, rules in pairs(suite.ClientProfileFields) do
        if id ~= "nameplates" and suite.SuiteCatalog[id].clientFieldsOwner == "forever" then
            all[id] = {}
            for i = 1, 16 do
                local name, fields = ("x"):rep(62) .. ("%02d"):format(i), {}
                for key, rule in pairs(rules) do
                    if key == "suppliesItems" then fields[key] = ("1234567,"):rep(49) .. "23456789"
                    elseif rule.color then fields[key] = "123456"
                    elseif rule.max then fields[key] = rule.max
                    else fields[key] = false end
                end
                all[id][name] = fields
            end
        end
    end
    local full = assert(storage.PackClientVariants(all))
    Check(#full <= 65536 and storage.ReadClientVariants(full, "forever"), "a legal full set exceeded the transfer limit")
    all.damageMeter.Extra = { w1Type = suite.ClientProfileFields.damageMeter.w1Type.max }
    Check(not storage.ReadClientVariants(assert(storage.PackClientVariants(all)), "forever"), "accepted 17 variants")
    all.damageMeter.Extra = nil
    Check(not storage.ReadClientVariants(full, "retail"), "accepted a payload belonging to another game")
end

print(("suite_profile_variants_missing_settings_contract: %d checks passed (create, edit, refusals, strings between the clients, copies)"):format(checks))
