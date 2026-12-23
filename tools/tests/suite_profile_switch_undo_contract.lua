-- Undo after the profile changed while MSUF's menu is open.
--
--   lua tools/tests/suite_profile_switch_undo_contract.lua <Suite root>
--
-- MSUF starts its undo history over inside a profile change, before the Suite and its skin follow. The history must know
-- the Suite's new profile too: an Undo takes back the one change it names, both addons stay on the same profile, and the
-- profile from before is left alone. Runs MSUF's real profiles, menu and history with the real Suite core, its options and
-- the real skin profile store, on Retail and on WoW Forever.
local suiteRoot = assert(arg[1], "Suite root required")
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
local checks, label = 0, ""
local function Check(value, reason)
    checks = checks + 1
    if not value then error(label .. ": " .. reason, 2) end
end
local function noop() end

------------------------------------------------------------------ the client
local function World(root, flavor)
    local client = { locked = false, spec = 1 }
    local mw = assert(loadfile(root .. "/tools/tests/menu_l4_world.lua"))()(root, flavor, {
        page = "home", clientScriptBindings = true, tocMetadata = true,
        beforeCore = function(world)
            assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
            world.env.InCombatLockdown = function() return client.locked end
        end })
    local env, Suite, Pages, Load = mw.env, {}, {}, nil
    -- MSUF's offline C_EncodingUtil: the real profile codec runs.
    local codec = assert(loadfile(root .. "/tools/tests/encoding_util_emulator.lua"))()
    env.C_EncodingUtil = codec.New()
    env.Enum.CompressionMethod, env.Enum.CompressionLevel = codec.CompressionMethod, codec.CompressionLevel
    local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
    env.C_AddOns = { GetAddOnMetadata = noop, GetAddOnEnableState = function() return 2 end, GetNumAddOns = function() return 0 end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        LoadAddOn = function(name)
            if name == "MSUF_Suite_Presets" and not loaded[name] then Load(name, {})
            elseif Support.LoadLocaleAddon(suiteRoot, name, env) then loaded[name] = true end
            return loaded[name] == true, not loaded[name] and "MISSING" or nil
        end }
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or nil end
    env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
    mw.core.Specialization.GetSpecialization = function() return client.spec end
    mw.core.Specialization.GetSpecializationInfo = function(index) return 256 + index, "Spec " .. index end
    local function LoadFile(addon, file, ns)
        local ok, why = mw.world:LoadFile(suiteRoot .. "/" .. addon .. "/" .. file, addon, ns)
        assert(ok, file .. ": " .. tostring(why))
    end
    function Load(addon, ns)
        for _, file in ipairs(Support.TocFiles(suiteRoot, addon, "Mainline")) do
            if file:match("%.lua$") then LoadFile(addon, file, ns) end
        end
        loaded[addon] = true
    end
    Load("MSUF_Suite", Suite)
    assert(Suite.Database.Initialize(nil))
    env.MSUFSuiteDB = Suite.RootDB
    Suite.Suite.Normalize(Suite.DB)
    Support.InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", Pages)
    -- The skin's profile store; what it tells the skin's painters is not under test.
    local skin = { addonName = "MSUF_Suite_Skin", Client = Suite.Client, Database = {}, CopyValue = Suite.CopyValue,
        ProfileIO = { PrepareProfile = function() return { accent = 7 } end },
        Defaults = { accent = 0 }, GetAPI = noop, IsCombatLocked = Suite.IsCombatLocked, Safety = { Dispatch = Suite.Dispatch },
        Typography = { Restore = noop, ApplyConfigured = noop }, Theme = { RefreshDynamicLook = noop },
        Adapters = { ApplyAll = noop }, Registry = { RefreshAll = noop, NotifyListeners = noop } }
    skin.Database.Normalize = function(profile) return profile end
    skin.Database.SanitizeProfile = function(profile) return type(profile) == "table" and Suite.CopyValue(profile) or nil end
    LoadFile("MSUF_Suite_Skin", "Core/DatabaseProfiles.lua", skin)
    skin.RootDB = { activeProfile = "Default", profiles = { Default = { accent = 0 } } }
    skin.DB = skin.RootDB.profiles.Default
    env.MapkoSkin, loaded.MSUF_Suite_Skin = skin, true
    mw:RunTimers()
    -- The player opens the menu after login.
    mw.M.frame:Hide()
    assert(mw.M.Open("home"))
    mw:RunTimers()
    assert(mw.M.frame:IsShown(), "the menu is not open")
    return { mw = mw, env = env, client = client, M = mw.M, Host = mw.core.PublicGlobals,
        Suite = Suite, Pages = Pages, skin = skin }
end

local function Fire(w, event, ...)
    for _, frame in ipairs(w.mw.world.widgets.frames) do
        local handler = frame.events and frame.events[event] and frame:GetScript("OnEvent")
        if handler then handler(frame, event, ...) end
    end
    w.mw:RunTimers()
end

local regressionFailures = {}
local function Case(root, flavor)
    local w = World(root, flavor)
    local env, client, M, Host, Suite, Pages, skin = w.env, w.client, w.M, w.Host, w.Suite, w.Pages, w.skin
    local DB = Suite.Database
    local function Expect(value, reason)
        if not value then
            local failure = flavor .. ": " .. reason
            regressionFailures[#regressionFailures + 1] = failure
            print("REGRESSION: " .. failure)
        end
    end
    Check((Suite.Client.isForever == true) == (flavor == "Forever"), "the harness loaded the wrong client")
    local function Width(name) return DB.ReadProfile(name).suite.modules.chat.windowWidth end
    local function On(name)
        return env.MSUF_ActiveProfile == name and DB.GetActiveProfileName() == name and skin.Database.GetActiveProfileName() == name
    end
    local function Set(width)
        Check(Pages.Set("chat", "windowWidth", width), "the setting was refused")
        w.mw:RunTimers()
    end
    local function Accent() return skin.DB.accent or 0 end
    local function SetAccent(accent)
        local function Write() skin.DB.accent = accent return true end
        Check(Pages.WithHistory("Accent", "suite:accent", Write), "the skin setting was refused")
        w.mw:RunTimers()
    end
    local function Undo(how)
        Check(how() == true, "Undo refused")
        w.mw:RunTimers()
    end
    -- The first steps after a profile change: each Undo takes back its own change and nothing else.
    local function Verify(when, name, previous)
        w.mw:RunTimers()
        Check(On(name), when .. ": MSUF, the Suite and its skin are not on " .. name)
        local width, old, accent = Width(name), previous and Width(previous), Accent()
        Set(601)
        Undo(M.Undo)
        Check(On(name), when .. ": Undo put the Suite on another profile")
        Check(Width(name) == width, when .. ": Undo kept the change or brought back the settings from before")
        SetAccent(accent + 100)
        Undo(M.Undo)
        Check(Accent() == accent and On(name), when .. ": Undo kept a change of the skin")
        Undo(M.Redo)
        Check(Accent() == accent + 100, when .. ": Redo lost the change of the skin")
        Set(602)
        Undo(M.ResetHistorySession)
        Check(On(name) and Width(name) == width and Accent() == accent,
            when .. ": Undo all went back further than the profile change")
        Set(640)
        Check(Width(name) == 640 and (not previous or Width(previous) == old), when .. ": a later change went into another profile")
    end

    Set(500)
    SetAccent(5)
    -- The skinning page: "Save setup as...", the player types a name.
    Pages.AskText = function(_, _, accept) accept("Mine") end
    Check(Pages.SaveSetupAs(), "Save setup as was refused")
    Check(Width("Mine") == 500 and Accent() == 5, "the saved setup differs from the one on screen")
    Verify("save setup as", "Mine", "Default")

    -- /msuf load, also in combat: MSUF switches at once, the Suite follows when combat ends.
    Check(Host.MSUF_SwitchProfile("Default"), "the switch was refused")
    Verify("a switch", "Default", "Mine")
    client.locked = true
    Check(Host.MSUF_SwitchProfile("Mine") and DB.GetActiveProfileName() == "Default", "the Suite switched its profile in combat")
    client.locked = false
    Fire(w, "PLAYER_REGEN_ENABLED")
    Verify("a switch in combat", "Mine", "Default")

    -- Automatic equipment switches bypass the host callback used by /msuf load.
    env.C_EquipmentSet = { GetEquipmentSetInfo = function(id) return "TestSet", nil, id, true end }
    Suite.EquipmentProfiles.Assign(3, "TestSet", "Default")
    Check(Suite.EquipmentProfiles.Get(3, "TestSet"), "the equipment assignment was refused")
    Suite.EquipmentProfiles.Equipped(3)
    Verify("an equipment change", "Default", "Mine")
    Check(Host.MSUF_SwitchProfile("Mine"), "the switch after the equipment change was refused")
    w.mw:RunTimers()

    -- A specialization with its own profile.
    if flavor == "Mainline" then
        Host.MSUF_SetSpecProfile(257, "Mine")
        Host.MSUF_SetSpecProfile(258, "Default")
        Host.MSUF_SetSpecAutoSwitchEnabled(true)
        client.spec = 2
        Fire(w, "PLAYER_SPECIALIZATION_CHANGED", "player")
        Verify("another specialization", "Default", "Mine")
        Host.MSUF_SetSpecAutoSwitchEnabled(false)
        Check(Host.MSUF_SwitchProfile("Mine"), "the switch back was refused")
        w.mw:RunTimers()
    end

    -- /msuf default confirm: the Suite resets its part after MSUF's.
    Check(Host.MSUF_ResetProfile("Mine") and Width("Mine") ~= 640, "the reset did not reach the Suite")
    Verify("a reset", "Mine", "Default")

    -- Another profile's reset, copy and deletion leave the open history alone.
    Set(701)
    Check(Host.MSUF_CreateProfile("Spare") and Host.MSUF_ResetProfile("Spare") and Host.MSUF_CopyProfile("Mine", "Copy")
        and Host.MSUF_DeleteProfile("Copy"), "a change of another profile was refused")
    w.mw:RunTimers()
    Undo(M.Undo)
    Check(Width("Mine") == 640 and On("Mine"), "a change of another profile cost the player an Undo")

    -- Suite Setup beside the open menu: another existing profile, then a preset for the modules of the profile in use.
    local function OpenSetup(open)
        Check(open() == true and M.Open("home") and Suite.Installer.IsOpen() and M.frame:IsShown(), "the setup or the menu is not open")
        w.mw:RunTimers()
    end
    OpenSetup(Suite.Installer.Open)
    Check(Suite.Installer.UseExistingProfile("Default"), "the setup refused an existing profile")
    Verify("the setup's existing profile", "Default", "Mine")
    OpenSetup(Suite.Installer.OpenKeepingFramesInUse)
    Check(Suite.Installer.Apply() and Width("Default") ~= 640 and Accent() == 7, "the setup did not install its preset")
    Verify("the setup's preset", "Default", "Mine")
    Check(Host.MSUF_SwitchProfile("Mine"), "the switch back was refused")
    local defaultProfile, mineProfile = DB.GetProfile("Default"), DB.GetProfile("Mine")
    defaultProfile.nameplateCVars = { nameplateDebuffPadding = "4" }
    mineProfile.nameplateCVars = { nameplateDebuffPadding = "18" }
    local mineCore = env.MSUF_GlobalDB.profiles.Mine
    Check(type(mineCore.player) == "table", "the copied Core profile has no player settings")
    mineCore.player.width = 411
    mineProfile.suite.modules.chat.windowWidth = 733
    skin.RootDB.profiles.Mine.accent = 955
    skin.RootDB.profiles.Default.accent = 444
    Check(Host.MSUF_CopyProfile("Mine", "Guarded"), "the guarded profile copy was refused")
    local guardedCore = env.MSUF_GlobalDB.profiles.Guarded
    local guardedProfile = DB.GetProfile("Guarded")
    local guardedSkin = skin.RootDB.profiles.Guarded
    Check(guardedCore and guardedProfile and guardedSkin, "the guarded profile is not present in every store")
    guardedCore.player.width = 412
    guardedProfile.suite.modules.chat.windowWidth = 738
    guardedProfile.nameplateCVars = { nameplateDebuffPadding = "18" }
    guardedSkin.accent = 958
    local liveCVar, refusedValue, refusedWrites = "18", nil, 0
    env.C_CVar = {
        GetCVar = function(name)
            if name == "nameplateDebuffPadding" then return liveCVar end
        end,
        SetCVar = function(name, value)
            Check(name == "nameplateDebuffPadding", "the profile changed an unexpected CVar")
            if value == refusedValue then
                refusedWrites = refusedWrites + 1
            else
                liveCVar = value
            end
        end,
    }
    local char = env.MSUF_GlobalDB.char[Host.MSUF_GetCharKey()]
    Check(type(char) == "table", "the current character profile row is missing")
    char.specProfileMap = char.specProfileMap or {}
    char.specProfileMap[999] = "Guarded"
    env.MSUF_GlobalDB.global.defaultProfileForNewChars = "Guarded"

    Check(Host.MSUF_SwitchProfile("Default") == true and On("Default") and liveCVar == "4",
        "the accepted native CVar control did not switch all stores to Default")
    Check(Host.MSUF_SwitchProfile("Guarded") == true and On("Guarded") and liveCVar == "18",
        "the accepted native CVar control did not switch all stores to Guarded")
    Check(Host.MSUF_SwitchProfile("Default") == true and On("Default") and liveCVar == "4",
        "the accepted return switch did not restore Default")

    refusedValue, refusedWrites = "18", 0
    local suiteSwitch = Suite.SuiteProfiles.Activate("Guarded")
    Expect(suiteSwitch == false and On("Default") and liveCVar == "4" and refusedWrites > 0,
        "Suite activation did not report and preserve the CVar readback refusal")
    refusedValue = nil
    Check(Host.MSUF_SwitchProfile("Default") == true and On("Default") and liveCVar == "4",
        "the Suite refusal control did not leave a recoverable Default state")

    refusedValue, refusedWrites = "18", 0
    local coreSwitch = Host.MSUF_SwitchProfile("Guarded")
    Expect(coreSwitch == false and On("Default") and liveCVar == "4" and refusedWrites > 0,
        "Core reported success or changed an active store after Suite rejected the target CVar")
    refusedValue = nil
    Check(Host.MSUF_SwitchProfile("Default") == true and On("Default") and liveCVar == "4",
        "the refused Core switch did not recover to Default")
    Check(Host.MSUF_SwitchProfile("Guarded") == true and On("Guarded") and liveCVar == "18",
        "an accepted switch after the refusal did not activate all stores")

    refusedValue, refusedWrites = "4", 0
    local deleteResult = Host.MSUF_DeleteProfile("Guarded")
    Expect(deleteResult == false and On("Guarded") and liveCVar == "18" and refusedWrites > 0,
        "Core reported success or switched stores after the active-profile fallback CVar was rejected")
    Expect(env.MSUF_GlobalDB.profiles.Guarded == guardedCore and guardedCore.player.width == 412
        and DB.GetProfile("Guarded") == guardedProfile and guardedProfile.suite.modules.chat.windowWidth == 738
        and guardedProfile.nameplateCVars.nameplateDebuffPadding == "18"
        and skin.RootDB.profiles.Guarded == guardedSkin and guardedSkin.accent == 958,
        "a refused delete removed or changed guarded profile contents")
    Expect(char.activeProfile == "Guarded" and char.specProfileMap[999] == "Guarded"
        and env.MSUF_GlobalDB.global.defaultProfileForNewChars == "Guarded",
        "a refused delete changed character, specialization or new-character profile links")

    -- Recover from the pre-fix split so both supported clients record both refusals.
    refusedValue = nil
    Check(Host.MSUF_SwitchProfile("Mine") == true and On("Mine") and liveCVar == "18",
        "the test could not restore Mine after the guarded-delete case")
    char.specProfileMap[999] = "Mine"
    env.MSUF_GlobalDB.global.defaultProfileForNewChars = "Mine"

    -- Accepted active-profile deletion still moves every store to Default.
    local deleted = Host.MSUF_DeleteProfile("Mine")
    Check(deleted == true and On("Default") and liveCVar == "4", "the accepted deletion did not activate Default")
    w.mw:RunTimers()
    local width = Width("Default")
    Set(601)
    Undo(M.Undo)
    Check(On("Default") and not DB.HasProfile("Mine") and not skin.Database.GetProfile("Mine")
        and not env.MSUF_GlobalDB.profiles.Mine, "Undo brought a deleted profile back or a store kept it")
    Check(Width("Default") == width, "a deletion: Undo kept the change or brought back the settings from before")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    label = flavor
    Case(suiteRoot .. "/../MidnightSimpleUnitFrames-8.0", flavor)
end
if #regressionFailures > 0 then error(table.concat(regressionFailures, "; "), 0) end
print("suite_profile_switch_undo_contract: " .. checks .. " checks passed")
