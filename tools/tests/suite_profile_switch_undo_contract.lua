-- Undo after the profile changed while MSUF's menu is open.
--
--   lua tools/tests/suite_profile_switch_undo_contract.lua <Suite root>
--
-- A committed change starts history on the new profile. A refusal keeps the old steps.
-- An Undo takes back the one change it names, both addons stay on the same profile, and the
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
    -- The bar preview measures its sample text before setting a width.
    local methods = mw.world.widgets.Methods
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    -- The setup's paste field and its lists: Blizzard's ScrollFrameTemplate brings a scroll bar.
    methods.SetMultiLine = methods.SetMultiLine or noop
    methods.SetMaxBytes = methods.SetMaxBytes or noop
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template, ...)
        local frame = create(kind, name, parent, template, ...)
        if template == "ScrollFrameTemplate" then frame.ScrollBar = { SetHideIfUnscrollable = noop } end
        return frame
    end
    if not methods.IsMouseWheelEnabled then
        local enable = methods.EnableMouseWheel
        function methods:EnableMouseWheel(enabled)
            self.wheelEnabled = enabled
            if enable then enable(self, enabled) end
        end
        function methods:IsMouseWheelEnabled() return self.wheelEnabled == true end
    end
    -- The installer previews the current profile through the class-color API.
    -- Use the same class swatches as this menu world's unit frames.
    env.C_ClassColor = { GetClassColor = function(class)
        local swatch = env.RAID_CLASS_COLORS[class]
        if not swatch then return end
        return { r = swatch.r, g = swatch.g, b = swatch.b, GenerateHexColor = function(self)
            return ("ff%02x%02x%02x"):format(self.r * 255 + .5, self.g * 255 + .5, self.b * 255 + .5)
        end }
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


-- Exercise the real Core, Suite and Menu2 transactions on both clients.
local transactionValues = {
    Default = { width = 238, chat = 519, accent = 1, scale = "0.91", pad = "4" },
    Guarded = { width = 346, chat = 647, accent = 7, scale = "1.25", pad = "18" },
    Reserve = { width = 412, chat = 701, accent = 9, scale = "1.1", pad = "9" },
}
local function BindTransaction(w, name)
    assert(w.Host.MSUF_SwitchProfile(name))
    w.mw:RunTimers()
    assert(w.env.MSUF_ActiveProfile == name and w.Suite.Database.GetActiveProfileName() == name
        and w.skin.Database.GetActiveProfileName() == name, "accepted switch to " .. name)
end
local function SeedTransaction(w, name)
    local e, s, t = w.env, w.Suite, transactionValues[name]
    e.MSUF_DB.player.width = t.width
    s.DB.suite.modules.chat.windowWidth = t.chat
    w.skin.DB.accent = t.accent
    s.DB.nameplateCVars = { nameplateAuraScale = t.scale, nameplateDebuffPadding = t.pad }
    assert(w.mw.core.ProfileVariants.Replace(e.MSUF_DB, { version = 1, entries = { {
        name = "Manual-" .. name, enabled = true, conditions = { manual = true },
        patch = {
            { path = { "player", "width" }, value = t.width + 19 },
            { path = { "suiteModules", "chat", "windowWidth" }, value = t.chat + 21 },
        },
    } } }))
    w.mw:RunTimers()
end
local function TransactionWorld(root, flavor, scenario)
    local w = World(root, flavor)
    local e, s, h = w.env, w.Suite, w.Host
    w.char = assert(e.MSUF_GlobalDB.char[h.MSUF_GetCharKey()])
    w.live = { nameplateAuraScale = "0.91", nameplateDebuffPadding = "4" }
    w.denied, w.partial = 0, 0
    e.C_CVar = {
        GetCVar = function(key) return w.live[key] end,
        GetCVarDefault = function(key) return key == "nameplateAuraScale" and "0.91" or "4" end,
        SetCVar = function(key, value)
            if key == "nameplateDebuffPadding" and value == w.blocked then
                w.denied = w.denied + 1
                if w.live.nameplateAuraScale == transactionValues.Guarded.scale then w.partial = w.partial + 1 end
                return
            end
            w.live[key] = value
        end,
    }
    -- The skin store is real; only its text codec is substituted in this harness.
    w.skin.ProfileIO.ExportProfile = function() return "MSKIN1:test" end
    assert(s.ProfileVariants.Register())
    SeedTransaction(w, "Default")
    for _, name in ipairs({ "Guarded", "Reserve" }) do
        assert(h.MSUF_CopyProfile("Default", name))
        local t = transactionValues[name]
        s.Database.GetProfile(name).nameplateCVars = { nameplateAuraScale = t.scale, nameplateDebuffPadding = t.pad }
        BindTransaction(w, name)
        SeedTransaction(w, name)
        if name == "Guarded" then
            local ok, id = w.mw.core.ProfileWorkbench.Checkpoint("Existing guarded checkpoint")
            assert(ok, tostring(id))
            w.pointID = id
            if scenario == "ui-full" or scenario == "capacity" then w.bundle = assert(s.SuiteProfiles.Export()) end
            if scenario == "ui-module" or scenario == "broken-import" then w.bundle = assert(s.ProfileIO.ExportModule("nameplates")) end
        end
        BindTransaction(w, "Default")
    end
    return w
end
local function ManualTransaction(w, name)
    local v, t = w.mw.core.ProfileVariants, transactionValues[name]
    assert(not v.GetManual() and v.SetManual("Manual-" .. name))
    v.RequestApply("PROFILE_VARIANT_MANUAL", true)
    w.mw:RunTimers()
    assert(w.env.MSUF_DB.player.width == t.width + 19 and w.Suite.DB.suite.modules.chat.windowWidth == t.chat + 21,
        "manual overlay was not applied")
end
local function PendingTransaction(w)
    assert(w.env.MSUF_SetDefaultProfileForNewCharacters(nil))
    w.char.pendingFrameSetup = true
end
local function ProfileNames(w)
    local names = {}
    for _, store in ipairs({ w.env.MSUF_GlobalDB.profiles, w.Suite.RootDB.profiles, w.skin.RootDB.profiles }) do
        local keys = {}
        for name in pairs(store) do keys[#keys + 1] = name end
        table.sort(keys)
        names[#names + 1] = table.concat(keys, "|")
    end
    return table.concat(names, "/")
end
local function Points(w) return w.env.MSUF_GlobalDB.global.profileWorkbench.points end
local function ExistingPoint(w)
    for _, point in ipairs(Points(w)) do
        if point.id == w.pointID then return point end
    end
end
local function PreservedTransaction(w, name, pending)
    w.mw:RunTimers()
    local e, s, v, skin, t = w.env, w.Suite, w.mw.core.ProfileVariants, w.skin.Database, transactionValues[name]
    Check(e.MSUF_ActiveProfile == name and w.char.activeProfile == name
        and s.Database.GetActiveProfileName() == name and skin.GetActiveProfileName() == name, "active profiles diverged")
    Check(w.char.pendingFrameSetup == pending, "pending frame setup changed")
    Check(v.GetManual() == "Manual-" .. name, "manual selection was lost")
    Check(e.MSUF_DB.player.width == t.width + 19 and s.DB.suite.modules.chat.windowWidth == t.chat + 21,
        "manual overlay was not restored")
    Check(w.skin.DB.accent == t.accent and w.live.nameplateAuraScale == t.scale
        and w.live.nameplateDebuffPadding == t.pad, "skin or native values were not restored")
    for profile, expected in pairs(transactionValues) do
        local entry = assert(e.MSUF_GlobalDB.profiles[profile], "missing Core profile " .. profile)
        local core = w.mw.core.ProfileNormalize.ResolveStoredProfile(entry)
        if entry == e.MSUF_DB and v.IsMaterialized(entry) then core = assert(v.BaseSnapshot(core, true)) end
        local suite = assert(s.ProfileVariants.BaseProfile(profile))
        Check(core.player.width == expected.width and suite.suite.modules.chat.windowWidth == expected.chat
            and skin.GetProfile(profile).accent == expected.accent, "stored profile changed: " .. profile)
    end
    local point = ExistingPoint(w)
    Check(point and point.profile == "Guarded", "existing checkpoint owner changed")
end
local function ProfileControls(w, root)
    local M, mw = w.M, w.mw
    local function widget(suffix)
        for _, item in ipairs(M.cache.profiles.searchWidgets) do
            local record = item._msuf2RuntimeControlRecord
            if record and record.controlId:sub(-#suffix) == suffix then return item end
        end
        error("missing " .. suffix)
    end
    assert(mw:Select("profiles") ~= false)
    mw:RunTimers()
    return widget, assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
end
local function PickerTransaction(w, root, scenario)
    local e, s, h = w.env, w.Suite, w.mw.core.History
    local widget, widgets = ProfileControls(w, root)
    local prompts = 0
    w.M.ShowReloadPrompt = function() prompts = prompts + 1 end
    if scenario == "ui-picker" then
        local selectProfile = widget("active.profile.select")._msuf2OnValueChanged
        e.MSUF_DB.general._fontScopeKey = "focus"
        h.ClearHistory()
        assert(not h.GetHistoryState().canUndo)
        w.blocked = transactionValues.Guarded.pad
        selectProfile("Guarded")
        w.mw:RunTimers()
        Check(w.denied > 0 and e.MSUF_ActiveProfile == "Default" and prompts == 0, "picker accepted a refused profile")
        Check(not h.GetHistoryState().canUndo and not h.GetHistoryState().canResetAll, "picker recorded a rejected switch")
        Check(e.MSUF_DB.general._fontScopeKey == "focus", "a refused switch reset the font tab")
        w.blocked = nil
        selectProfile("Guarded")
        Check(e.MSUF_ActiveProfile == "Guarded" and prompts == 1, "picker did not report an accepted switch")
        return
    end
    local prior = s.DB.suite.modules.chat.windowWidth
    assert(w.Pages.Set("chat", "windowWidth", prior + 4))
    w.mw:RunTimers()
    local step = assert(h.historyUndo[1])
    local activate = s.ProfileIO.ActivateNameplateProfile
    s.ProfileIO.ActivateNameplateProfile = function(profile, ...)
        if profile == s.Database.GetProfile("Created") then return false, "refused" end
        return activate(profile, ...)
    end
    local input = widget("draft.create.copy.name")
    input:SetText("Created")
    widgets.FireScript(input, "OnTextChanged", true)
    widget(scenario == "ui-create" and "profile.create" or "profile.copy.current"):Click()
    s.ProfileIO.ActivateNameplateProfile = activate
    w.mw:RunTimers()
    Check(e.MSUF_GlobalDB.profiles.Created and e.MSUF_ActiveProfile == "Default"
        and s.Database.GetActiveProfileName() == "Default" and w.skin.Database.GetActiveProfileName() == "Default",
        "refused activation discarded the created profile or split the selection")
    Check(h.historyUndo[1] == step and w.M.Undo() and s.DB.suite.modules.chat.windowWidth == prior,
        "an unsuccessful activation cleared the source profile's undo")
    BindTransaction(w, "Created")
    -- A successful action opens the new profile on All frames without recording
    -- its saved font tab as an edit named after the Create or Copy button.
    e.MSUF_DB.general._fontScopeKey = "focus"
    input:SetText("Accepted")
    widgets.FireScript(input, "OnTextChanged", true)
    widget(scenario == "ui-create" and "profile.create" or "profile.copy.current"):Click()
    w.mw:RunTimers()
    Check(e.MSUF_ActiveProfile == "Accepted" and s.Database.GetActiveProfileName() == "Accepted"
        and w.skin.Database.GetActiveProfileName() == "Accepted", "created profile did not become active")
    Check(e.MSUF_DB.general._fontScopeKey == nil and not h.GetHistoryState().canUndo
        and not h.GetHistoryState().canResetAll, "resetting the font tab recorded a bogus edit")
end
local function ImportTransaction(w, root, names, count)
    local M, mw = w.M, w.mw
    local widget, widgets = ProfileControls(w, root)
    local section = M.cache.profiles.sections.profiles_io
    assert(M.Widgets.FocusCollapsibleSection(section) and M.Widgets.EnsureSectionContent(section))
    mw:RunTimers()
    if not widget("import.create.new.mode"):GetChecked() then widget("import.create.new.mode"):Click(); mw:RunTimers() end
    assert(M.profileImportCreateNew == true)
    local prompts = 0
    M.ShowReloadPrompt = function() prompts = prompts + 1 end
    M.ShowPrompt = function() prompts = prompts + 1 end
    local function put(id, text)
        local field = widget(id)
        field:SetText(text)
        widgets.FireScript(field, "OnTextChanged", true)
    end
    local function click()
        put("import.export.buffer", w.bundle)
        put("import.new.profile.name", "Imported")
        local button = widget("import.execute")
        assert(button:Click() == true, "import was not queued")
        for _ = 1, 20 do
            mw:RunTimers(500)
            if #mw.world.widgets.timers == 0 then break end
        end
        assert(button:IsEnabled(), "import did not settle")
    end
    click()
    Check(not w.env.MSUF_GlobalDB.profiles.Imported and w.denied > 0 and w.partial > 0,
        "CVar refusal after a partial write was not reported")
    PreservedTransaction(w, "Default", true)
    Check(ProfileNames(w) == names and #Points(w) == count and prompts == 0, "refusal left a profile, checkpoint or prompt")
    w.blocked = nil
    click()
    Check(w.env.MSUF_ActiveProfile == "Imported" and w.Suite.Database.GetActiveProfileName() == "Imported"
        and w.skin.Database.GetActiveProfileName() == "Imported" and w.live.nameplateDebuffPadding == "18"
        and prompts == 1, "accepted import did not publish the profile")
    local point = ExistingPoint(w)
    Check(point and point.profile == "Guarded", "accepted import changed an existing checkpoint")
end
local function RetainedHistory(w, action)
    local chat = w.Suite.DB.suite.modules.chat
    local old, accent = chat.windowWidth, w.skin.DB.accent
    assert(w.Pages.Set("chat", "windowWidth", old + 4))
    w.mw:RunTimers()
    assert(chat.windowWidth == old + 4 and w.mw.core.History.GetHistoryState().canUndo)
    assert(w.Pages.WithHistory("Accent", "suite:accent", function()
        w.skin.DB.accent = 0.875
        return true
    end))
    w.mw:RunTimers()
    assert(w.skin.DB.accent == 0.875 and accent ~= 0.875)
    action()
    w.mw:RunTimers()
    Check(w.M.Undo(), "the rejected operation dropped the skin undo step")
    w.mw:RunTimers()
    Check(w.skin.DB.accent == accent and w.Suite.DB.suite.modules.chat.windowWidth == old + 4,
        "skin undo after refusal expected " .. accent .. ", got " .. tostring(w.skin.DB.accent))
    action()
    w.mw:RunTimers()
    Check(w.M.Redo(), "the second refusal dropped the skin redo step")
    w.mw:RunTimers()
    Check(w.skin.DB.accent == 0.875, "redo failed to restore the skin after a second refusal")
    Check(w.M.Undo(), "the second refusal dropped the skin undo step")
    w.mw:RunTimers()
    Check(w.skin.DB.accent == accent, "the second skin undo left the edited accent")
    Check(w.M.Undo(), "the rejected operation dropped the previous undo step")
    w.mw:RunTimers()
    Check(w.Suite.DB.suite.modules.chat.windowWidth == old, "undo failed to restore the previous profile")
end
local function TransactionCase(root, flavor, scenario)
    local w = TransactionWorld(root, flavor, scenario)
    local names, count = ProfileNames(w), #Points(w)
    if scenario == "ui-picker" or scenario == "ui-create" or scenario == "ui-copy" then
        return PickerTransaction(w, root, scenario)
    elseif scenario == "broken-import" then
        local e, s, frames = w.env, w.Suite, w.mw.core.UF
        local text = assert(e.MSUF_Profiles_ExportSelectionToString("all"))
        local function direct() return e.MSUF_Profiles_ImportIntoNewProfile("RefusedPoint", text) end
        -- A new profile gets no restore point (MSUF's profile_import_job_smoke), so what can still stop the import
        -- after the switch is an error while it applies.
        local apply, raised = frames.DisableBlizzardFrames
        w.mw.core.RunEach = function(list, run, ...) for key, value in pairs(list) do pcall(run, key, value, ...) end end
        frames.DisableBlizzardFrames = function(...)
            if not raised and e.MSUF_ActiveProfile == "RefusedPoint" then
                raised = true
                error("broken")
            end
            return apply(...)
        end
        for _, import in ipairs({ direct, function() return s.SuiteProfiles.ImportModuleIntoNew("RefusedPoint", w.bundle) end }) do
            RetainedHistory(w, function()
                raised = false
                local ok, why = import()
                Check(raised and not ok and why, "the import did not fail")
            end)
            Check(e.MSUF_ActiveProfile == "Default" and ProfileNames(w) == names and #Points(w) == count,
                "the broken import leaked a new binding")
        end
        local notify = s.OnMSUFProfileChanged
        s.OnMSUFProfileChanged = function(name, reason)
            if name == "Default" and reason == "PROFILE_SWITCH" then return false, "return switch refused" end
            return notify(name, reason)
        end
        raised = false
        local ok, why, stage = direct()
        Check(not ok and stage == "rollback" and why:find("return switch refused", 1, true),
            "a rejected rollback was hidden behind the broken import")
        Check(e.MSUF_ActiveProfile == "RefusedPoint" and e.MSUF_GlobalDB.profiles.Default
            and s.Database.GetActiveProfileName() == "RefusedPoint" and w.skin.Database.GetActiveProfileName() == "RefusedPoint",
            "the incomplete rollback deleted a bound profile")
        s.OnMSUFProfileChanged = notify
        BindTransaction(w, "Default")
        Check(w.Host.MSUF_DeleteProfile("RefusedPoint") and ProfileNames(w) == names, "recovery failed")
        return
    elseif scenario == "capacity" then
        local workbench = w.mw.core.ProfileWorkbench
        -- Either the byte limit or the count limit can evict the oldest point.
        for i = 1, 12 do
            assert(workbench.Checkpoint("Existing " .. i))
            if not ExistingPoint(w) then break end
        end
        assert(not ExistingPoint(w), "the checkpoint budget was not reached")
        local original = {}
        for i, point in ipairs(Points(w)) do original[i] = point end
        assert(#original > 0)
        w.blocked = transactionValues.Guarded.pad
        RetainedHistory(w, function()
            Check(not w.Suite.SuiteProfiles.Import("Imported", w.bundle) and w.denied > 0, "missing import veto")
        end)
        Check(#Points(w) == #original and ProfileNames(w) == names, "rejected import displaced a checkpoint")
        for i, point in ipairs(original) do Check(Points(w)[i] == point, "checkpoint changed at " .. i) end
        return
    elseif scenario == "late-delete" or scenario == "late-double" then
        BindTransaction(w, "Guarded")
        local lifecycle = w.Suite.OnMSUFProfileLifecycle
        w.Suite.OnMSUFProfileLifecycle = function(kind, ...)
            if kind == "delete" then return false, "refused" end
            return lifecycle(kind, ...)
        end
        if scenario == "late-delete" then
            RetainedHistory(w, function()
                local deleted, why = w.Host.MSUF_DeleteProfile("Guarded")
                Check(not deleted and why == "refused", "lifecycle did not refuse deletion")
            end)
            Check(w.env.MSUF_ActiveProfile == "Guarded" and w.Suite.Database.GetActiveProfileName() == "Guarded"
                and w.skin.Database.GetActiveProfileName() == "Guarded" and ProfileNames(w) == names, "late veto lost profile")
            return
        end

        -- The fallback is already active when the lifecycle callback vetoes
        -- deletion. If its return switch also fails, all stores must keep the fallback.
        local old = transactionValues.Guarded
        assert(w.Pages.Set("chat", "windowWidth", old.chat + 4))
        w.mw:RunTimers()
        assert(w.mw.core.History.GetHistoryState().canUndo)
        w.char.specProfileMap = { [999] = "Guarded" }
        w.blocked = old.pad
        local deleted, why = w.Host.MSUF_DeleteProfile("Guarded")
        w.mw:RunTimers()
        Check(deleted == false and why and why ~= "refused" and w.denied > 0, "return veto was hidden")
        Check(w.env.MSUF_ActiveProfile == "Default" and w.char.activeProfile == "Default"
            and w.Suite.Database.GetActiveProfileName() == "Default" and w.skin.Database.GetActiveProfileName() == "Default",
            "return veto split the surviving selection")
        Check(ProfileNames(w) == names and w.char.specProfileMap[999] == "Guarded" and ExistingPoint(w),
            "return veto deleted data or changed a specialization")
        Check(not w.M.Undo() and w.Suite.DB.suite.modules.chat.windowWidth == transactionValues.Default.chat
            and w.live.nameplateDebuffPadding == transactionValues.Default.pad, "stale undo crossed into the fallback")
        w.blocked = nil
        BindTransaction(w, "Guarded")
        Check(w.env.MSUF_DB.player.width == old.width and w.Suite.DB.suite.modules.chat.windowWidth == old.chat + 4
            and w.skin.DB.accent == old.accent, "the failed deletion changed the original profile")
        return
    end
    PendingTransaction(w)
    ManualTransaction(w, "Default")
    w.blocked = transactionValues.Guarded.pad
    if scenario == "ui-full" or scenario == "ui-module" then
        ImportTransaction(w, root, names, count)
        return
    end
    if scenario == "direct" then
        local ok = w.Host.MSUF_SwitchProfile("Guarded")
        Check(ok == false and w.denied > 0 and w.partial > 0, "direct switch ignored the CVar refusal")
        PreservedTransaction(w, "Default", true)
    elseif scenario == "delete" then
        w.blocked = nil
        BindTransaction(w, "Guarded")
        ManualTransaction(w, "Guarded")
        PendingTransaction(w)
        w.blocked, w.denied, w.partial = transactionValues.Default.pad, 0, 0
        local deleted = w.Host.MSUF_DeleteProfile("Guarded")
        Check(deleted == false and w.denied > 0, "active deletion ignored the fallback refusal")
        PreservedTransaction(w, "Guarded", true)
    else
        w.client.locked = true
        assert(w.Host.MSUF_SwitchProfile("Reserve"))
        w.client.locked = false
        local ok
        if scenario == "legacy" then
            -- v1 Suites suppressed both host callbacks and rolled back to the intermediate name.
            w.Suite.suppressProfileSync = true
            assert(w.Host.MSUF_SwitchProfile("Guarded"))
            w.Suite.suppressProfileSync = nil
            ok = w.Suite.SuiteProfiles.SyncActive("Guarded")
            w.Suite.suppressProfileSync = true
            assert(w.Host.MSUF_SwitchProfile("Reserve"))
            w.Suite.suppressProfileSync = nil
        elseif scenario == "core" then ok = w.Host.MSUF_SwitchProfile("Guarded")
        elseif scenario == "installer" then ok = w.Suite.Installer.UseExistingProfile("Guarded")
        else ok = w.Suite.SuiteProfiles.Activate("Guarded") end
        Fire(w, "PLAYER_REGEN_ENABLED")
        Check(ok == false and w.denied > 0 and w.partial > 0, "race ignored the CVar refusal")
        PreservedTransaction(w, "Default", true)
        w.blocked = nil
        BindTransaction(w, "Guarded")
        ManualTransaction(w, "Guarded")
        w.blocked, w.denied = transactionValues.Default.pad, 0
        local deleted = w.Host.MSUF_DeleteProfile("Guarded")
        Check(deleted == false and w.denied > 0, "active deletion ignored the fallback refusal")
        PreservedTransaction(w, "Guarded", nil)
    end
    Check(ProfileNames(w) == names and #Points(w) == count, "refusal left a profile or checkpoint")
end

local root = suiteRoot .. "/../MidnightSimpleUnitFrames-8.0"
for _, flavor in ipairs({ "Mainline", "Forever" }) do
    label = flavor
    if not arg[2] then Case(root, flavor) end
    for _, scenario in ipairs({ "ui-full", "ui-module", "direct", "delete", "core", "suite", "installer",
        "legacy", "late-delete", "late-double", "capacity", "broken-import", "ui-picker", "ui-create", "ui-copy" }) do
        if not arg[2] or arg[2] == scenario then
            label = flavor .. " " .. scenario
            local ok, why = pcall(TransactionCase, root, flavor, scenario)
            if not ok then
                regressionFailures[#regressionFailures + 1] = label .. ": " .. tostring(why)
                print("REGRESSION: " .. regressionFailures[#regressionFailures])
            end
        end
    end
end
if #regressionFailures > 0 then error(table.concat(regressionFailures, "; "), 0) end
print("suite_profile_switch_undo_contract: " .. checks .. " checks passed")
