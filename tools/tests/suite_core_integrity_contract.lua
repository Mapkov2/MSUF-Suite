-- Saved data integrity of the Suite core (MSUF_Suite/Core): normalization
-- never keeps the modules or the profile listener from starting, imports and
-- copies take what they should, and the controller never hands out a table a
-- setter could write into by mistake. Real core files in TOC order.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end
C_CVar = { GetCVar = function() end }

-- The client's securecallfunction reports an error and returns nothing.
local reported, timers = {}, {}
C_Timer = { After = function(_, callback) timers[#timers + 1] = callback end }
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end
local function Reported(text)
    for _, message in ipairs(reported) do
        if message:find(text, 1, true) then return true end
    end
    return false
end
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return false end
Minimap = { SetMaskTexture = Noop }
UnitGUID = function() return "Player-1" end
CreateFrame = function()
    return { SetScript = Noop, RegisterEvent = Noop, UnregisterEvent = Noop, UnregisterAllEvents = Noop }
end
-- No module addon is installed: every module reports itself unavailable.
C_AddOns = { IsAddOnLoaded = function() return false end, DoesAddOnExist = function() return false end,
    GetAddOnEnableState = function() return 0 end, LoadAddOn = Noop }

-- Loads the core in TOC order through ProfileVariants.lua; before(file, ns)
-- runs ahead of each file.
local function LoadCore(before)
    local ns = {}
    for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do
        if file:match("%.lua$") then
            if before then before(file, ns) end
            assert(loadfile(root .. "/MSUF_Suite/" .. file))("MSUF_Suite", ns)
        end
        if file == "Core/ProfileVariants.lua" then break end
    end
    return ns
end

------------------------------------------------------------------ S1.3
-- A raising migration step, repair or prepareConfig is reported; the rest of
-- the normalization, the profile listener and every module start still run.
do
    local Suite = LoadCore(function(file, ns)
        if file == "Core/Suite.lua" then
            -- MIGRATIONS and REPAIRS take their functions when Suite.lua loads.
            ns.MoveRunRecordsToCharacter = function() error("migration step failed") end
            ns.NameplateStyle.RepairGeometry = function() error("repair failed") end
        end
    end)
    local S = Suite.Suite
    local color = S.catalog.characterPanel.rules.reputationBarColor
    Check(S.CheckProfileValue(color, "") == "" and S.CheckProfileValue(color, "14a0ff") == "14a0ff",
        "Reputation bar color cannot be set and reset through the profile validator")
    S.catalog.dataTexts.prepareConfig = function() error("prepare failed") end
    local profile = { suite = { schema = 1, revision = 0, modules = {
        objectives = { backgroundOpacity = 82 }, minimap = { enabled = "yes" }, dataTexts = { enabled = 7 },
        characterPanel = {
            hiddenTabs = "gear,pvp", hiddenInspectTabs = "compare", homeTab = "reputation",
            reputationBindingTab = "skills", characterBindingSlot2 = "custom1", customTabs = "1|2\nT|custom1|Shortcut",
        },
    } } }
    S.Normalize(profile)
    local modules = profile.suite.modules
    local panel = modules.characterPanel
    -- Equipment now has its own switch. Normalize old visibility lists without dropping regular tabs.
    Check(not panel.showEquipmentTab and not Suite.CharacterHeader.TabVisible(panel, "tab", "gear"),
        "an old hidden equipment tab became visible")
    Check(panel.hiddenTabs == "pvp" and panel.hiddenInspectTabs == "compare" and panel.homeTab == "reputation",
        "character tab settings did not survive real profile normalization")
    local bindingModel = Suite.CharacterBindings
    local command = bindingModel.CommandForTab(panel, "custom1")
    Check(bindingModel.NativeTab(panel, "reputation") == "skills"
        and command == bindingModel.Slots[2].command and bindingModel.DirectTab(panel, command) == "custom1",
        "character shortcut destinations did not survive real profile normalization")
    Check(Reported("migration step failed") and Reported("repair failed") and Reported("prepare failed"),
        "a raising normalization step was not reported")
    Check(modules.objectives.backgroundOpacity == 0, "the steps before a raising one did not run")
    local raisingStep = Support.MigrationStep(root, "NS.MoveRunRecordsToCharacter")
    Check(profile.suite.revision == raisingStep - 1,
        "a raising step did not hold the revision before it: " .. tostring(profile.suite.revision))
    Check(modules.minimap.enabled == S.catalog.minimap.rules.enabled.default
        and modules.dataTexts.enabled == S.catalog.dataTexts.rules.enabled.default,
        "the catalog rules did not repair the settings after a raising step")

    Suite.RootDB = { schema = 1, activeProfile = "Main", profiles = { Main = profile } }
    Suite.DB = profile
    reported = {}
    S.Start()
    Check(S.started and Reported("migration step failed"), "the start did not normalize the active profile")
    Check(S.states.minimap.unavailable ~= nil and S.states.dataTexts.unavailable ~= nil,
        "a raising normalization kept the modules from starting")
    S.states.minimap.error = "Stopped after an error"
    Suite.Registry.NotifyListeners("profile", "Main")
    Check(S.states.minimap.error == nil, "a raising normalization kept the profile listener from starting")
end

------------------------------------------------------------------ legacy flags
-- A profile from before suite.revision carries one flag per migrated step.
-- When its migration stops at a raising step, the flags of the steps after
-- that one stay (copies keep them too): once the step finishes, the steps
-- the flags mark as applied do not run again.
do
    local runs, failing = {}, true
    local Suite = LoadCore(function(file, ns)
        if file ~= "Core/Suite.lua" then return end
        local steps = ns.SuiteMigrationSteps
        for _, name in ipairs({ "ExperienceBarTop", "ActionBarsCustomLook", "BagsCustomLook", "LookRenumbering" }) do
            local original = steps[name]
            steps[name] = function(...)
                runs[#runs + 1] = name
                return original(...)
            end
        end
        local hud = steps.HudTypography
        steps.HudTypography = function(...)
            if failing then error("legacy step failed") end
            return hud(...)
        end
    end)
    local S = Suite.Suite
    reported = {}
    local profile = { suite = { schema = 1, objectivesTransparentRevision = 1, xpTopRevision = 1,
        actionBarLookRevision = 1, bagsLookRevision = 1, lookPresetRevision = 1, modules = {} } }
    S.Normalize(profile)
    Check(Reported("legacy step failed") and profile.suite.revision == 1,
        "a raising legacy step did not hold the revision before it: " .. tostring(profile.suite.revision))
    Check(profile.suite.objectivesTransparentRevision == nil and profile.suite.xpTopRevision == 1
        and profile.suite.lookPresetRevision == 1, "the legacy flags after a raising step were cleared")
    local revision, flags = S.MigrationState(profile.suite)
    Check(revision == 1 and flags and flags.bagsLookRevision == 1 and flags.objectivesTransparentRevision == nil,
        "the migration state of a stopped legacy profile lost its flags")
    profile.suite.moduleState = { xpBar = { edited = { hideBlizzardTracking = true } } }
    profile.suite.resetPreset = { layout = "modernDark" }
    local copy = assert(Suite.ProfileIO.PrepareTable(profile, false))
    Check(copy.suite.moduleState == nil and copy.suite.resetPreset == nil, "a stopped step leaked local history")
    Check(copy.suite.revision == 1 and copy.suite.xpTopRevision == 1 and #runs == 0,
        "a copy of a stopped legacy profile lost its flags or ran its applied steps")
    failing = false
    S.Normalize(profile)
    Check(#runs == 0, "a step its legacy flag marks as applied ran again: " .. table.concat(runs, ", "))
    Check(profile.suite.revision == S.MigrationRevision and profile.suite.xpTopRevision == nil
        and profile.suite.lookPresetRevision == nil, "the finished legacy migration kept its flags")
end

------------------------------------------------------------------ shared core
local Suite = LoadCore()
local S, IO = Suite.Suite, Suite.ProfileIO

------------------------------------------------------------------ S1.4
-- An imported revision counts at most the migrations this build knows.
for _, claimed in ipairs({ 1e9, math.huge, S.MigrationRevision + 1 }) do
    local prepared = assert(IO.PrepareTable({ suite = { schema = 1, revision = claimed, modules = {} } }, true))
    Check(prepared.suite.revision == S.MigrationRevision,
        "an imported revision of " .. tostring(claimed) .. " stayed " .. tostring(prepared.suite.revision))
end
local older = assert(IO.PrepareTable({ suite = { schema = 1, revision = 3, modules = {} } }, true))
Check(older.suite.revision == S.MigrationRevision, "a valid older revision did not migrate on import")

------------------------------------------------------------------ S1.5
-- An import migrates before it drops undocumented keys: the friendly plate
-- step still sees the retired group-only switch of an older string.
do
    local step = Support.MigrationStep(root, "Steps.FriendlyPlayerDisplay")
    local function Imported(plates)
        local prepared = assert(IO.PrepareTable({ suite = { schema = 1, revision = step - 1,
            modules = { nameplates = plates } } }, true))
        return prepared.suite.modules.nameplates
    end
    local groupOnly = Imported({ friendlyGroupOnly = true, friendlyNamesOnly = 2 })
    Check(groupOnly.friendlyNamesOnly == 3 and groupOnly.friendlyGroupOnly == nil,
        "an imported group-only plate lost its choice: " .. tostring(groupOnly.friendlyNamesOnly))
    local former = Imported({ friendlyNamesOnly = 3 })
    Check(former.friendlyNamesOnly == 4, "an imported former third choice was not renumbered")
    local retired = Imported({ friendlyGroupOnly = true, oldTable = { 1 }, oldText = string.rep("x", 300) })
    for key in pairs(retired) do
        Check(S.catalog.nameplates.rules[key], "an undocumented key entered the imported profile: " .. key)
    end
    Check(not IO.PrepareTable({ suite = { schema = 1, modules = { nameplates = { friendlyNamesOnly = "3" } } } }, true),
        "a documented setting of the wrong type was imported")
end

------------------------------------------------------------------ profiles
-- MSUF's codec and frame profiles as addon code meets them: the codec
-- round-trips tables; a frame import creates and activates the profile.
local encodings = {}
MSUF_EncodeCompactTable = function(value)
    encodings[#encodings + 1] = Suite.CopyValue(value)
    return "MSUF3:" .. #encodings
end
MSUF_TryDecodeCompactString = function(text)
    return Suite.CopyValue(encodings[tonumber(text:match("^MSUF3:(%d+)$"))])
end
local frames = { general = {} }
MSUF_GlobalDB, MSUF_DB, MSUF_ActiveProfile = { profiles = { Default = frames } }, frames, "Default"
MSUF_Profiles_ExportSelectionToString = function() return "MSUF3:frames" end
MSUF_SwitchProfile = function(name)
    if not MSUF_GlobalDB.profiles[name] then return false end
    MSUF_ActiveProfile, MSUF_DB = name, MSUF_GlobalDB.profiles[name]
    return true
end
MSUF_Profiles_ImportIntoNewProfile = function(name)
    MSUF_GlobalDB.profiles[name] = { general = {} }
    return MSUF_SwitchProfile(name)
end
MSUF_DeleteProfile = function(name) MSUF_GlobalDB.profiles[name] = nil return true end
assert(Suite.Database.Initialize(nil))
S.Normalize(Suite.DB)
local P, DB = Suite.SuiteProfiles, Suite.Database

------------------------------------------------------------------ S1.6
-- A module imported into a new profile joins the stored settings of the
-- active profile, never the variant values MSUF laid over them.
do
    local stored = Suite.DB.suite.modules.objectives
    local base = stored.width
    local overlay = true
    MSUF_NS.ProfileFields = { RegisterExternal = Noop }
    MSUF_NS.ProfileVariants = {
        BaseSnapshot = function(profile)
            assert(profile == frames, "the base snapshot was not taken from the active frame profile")
            local copy = Suite.CopyValue(stored)
            copy.width = base
            return { suiteModules = { objectives = copy } }
        end,
        HasExternalOverlay = function(field) return overlay and field == "suiteModules" end,
        IsRecording = function() return false end, IsMaterialized = function() return false end,
        Restore = Noop, ResolveCurrent = Noop,
    }
    MSUF_NS.ProfileSync = { RegisterModule = Noop, RebaseExternal = Noop }
    MSUF_NS.ProfileRuntime = { Apply = Noop }
    Check(Suite.ProfileVariants.Register(), "the variant stand-in did not register")
    stored.width = base + 100
    local text = assert(P.ExportModule("minimap"))
    local ok, why = P.ImportModuleIntoNew("Fresh", text)
    Check(ok and DB.GetActiveProfileName() == "Fresh", "the module import into a new profile failed: " .. tostring(why))
    Check(DB.GetProfile("Fresh").suite.modules.objectives.width == base,
        "a module import into a new profile copied the variant overlay as stored settings")
    overlay = false
end

------------------------------------------------------------------ S1.10
-- Renaming the active profile while the switch is refused (MSUF is recording
-- a variant) still names a profile that exists.
do
    local recording = true
    MSUF_NS.ProfileVariants.IsRecording = function() return recording end
    local active = DB.GetActiveProfileName()
    local settings = Suite.DB
    Check(P.OnLifecycle("rename", active, "Renamed") and DB.GetProfile("Renamed") == settings
        and not DB.GetProfile(active), "the active profile was not renamed")
    Check(DB.GetActiveProfileName() == "Renamed" and Suite.DB == settings,
        "a refused switch left the renamed active profile pointing at its old name: "
        .. tostring(DB.GetActiveProfileName()))
    recording = false
end

------------------------------------------------------------------ S1.11
-- The controller never hands out the shared catalog defaults: a write into
-- the config it returns cannot change them.
do
    local defaults = Suite.Defaults.suite.modules.minimap
    local size, enabled = defaults.size, defaults.enabled
    local savedDB = Suite.DB
    Suite.DB = nil
    local config = S.Config("minimap")
    Check(config.size == size, "without an active profile the defaults were not readable")
    config.size, config.enabled = size + 7, not enabled
    Check(defaults.size == size and defaults.enabled == enabled,
        "a write without an active profile changed the shared defaults")
    Suite.DB = savedDB
    Suite.DB.suite.modules.minimap = nil
    Check(S.Set("minimap", "size", size + 3) and Suite.DB.suite.modules.minimap.size == size + 3,
        "a setting of a module the profile lacked was not stored in the profile")
    Check(defaults.size == size, "a setter wrote into the shared defaults")
    Check(S.Config("unknownModule") == nil, "an unknown module got settings")
end

------------------------------------------------------------------ the other client
-- A setting only one client offers survives a profile's way through the other one and back, in both directions:
-- the whole string, the string of the module, and that one into a new profile. The menu there does not show it.
do
    local PANEL, FIELD = "characterPanel", "headerSpecialization"
    local own = { Visible = false, Size = 17, X = 35, Y = -10, Color = "112233", Font = "Example" }
    MSUF_Profiles_ExportSelectionToString = function() return MSUF_EncodeCompactTable({ general = {} }) end
    local worlds, current = {}, nil
    local function Enter(client)
        if current then
            worlds[current].frames, worlds[current].active = MSUF_GlobalDB, MSUF_ActiveProfile
        end
        current = client
        local forever, world = client == "forever", worlds[client]
        MSUF_NS = { Client = { Flavor = "Mainline", Family = "Mainline", IsForever = forever, IsRetail = true,
            SupportsEvent = function() return true end } }
        if world then
            MSUF_GlobalDB, MSUF_ActiveProfile = world.frames, world.active
            return world.core
        end
        local core = LoadCore()
        worlds[client] = { core = core }
        MSUF_GlobalDB, MSUF_ActiveProfile = { profiles = { Default = { general = {} } } }, "Default"
        assert(core.Database.Initialize(nil))
        core.Suite.Normalize(core.DB)
        Check(core.Client.isForever == forever, "the core did not load for " .. client)
        return core
    end
    local function Panel(core) return core.DB.suite.modules[PANEL] end
    local function Verify(core, way)
        for suffix, value in pairs(own) do
            local got = Panel(core)[FIELD .. suffix]
            Check(got == value, way .. " lost " .. FIELD .. suffix .. ": " .. tostring(got))
        end
    end
    local function Give(core, way)
        if way == "whole" then return core.SuiteProfiles.Export() end
        return core.SuiteProfiles.ExportModule(PANEL)
    end
    local function Take(core, way, name, text)
        local P = core.SuiteProfiles
        if way == "whole" then return P.Import(name, text) end
        if way == "copy" then return P.ImportModuleIntoNew(name, text) end
        return P.ImportModule(text)
    end
    local other = { retail = "forever", forever = "retail" }
    for home, away in pairs(other) do
        for _, way in ipairs({ "whole", "module", "copy" }) do
            local title = home .. ", " .. way .. " string"
            local core = Enter(home)
            assert(core.SuiteProfiles.Activate("Default"))
            for suffix, value in pairs(own) do
                local rule = core.SuiteCatalog[PANEL].rules[FIELD .. suffix]
                Check(rule and rule.default ~= value, title .. ": no rule, or its default, for " .. FIELD .. suffix)
                Check((rule.hidden == true) == (home == "forever"), title .. ": wrong client shows " .. FIELD .. suffix)
                Panel(core)[FIELD .. suffix] = value
            end
            local text = assert(Give(core, way))
            core = Enter(away)
            assert(Take(core, way, title, text))
            Verify(core, title .. " on " .. away)
            text = assert(Give(core, way))
            core = Enter(home)
            for suffix in pairs(own) do Panel(core)[FIELD .. suffix] = nil end
            assert(Take(core, way, title, text))
            Verify(core, title .. " back on " .. home)
        end
    end
end

print("Suite core integrity: " .. checks .. " checks passed")
