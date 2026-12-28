-- Restore points of MSUF's profile workbench whose Suite part names another profile than the one MSUF offers them in.
--
--   lua tools/tests/suite_restore_point_rename_contract.lua <Suite root>
--
-- "Save setup as..." and an import as a new profile: MSUF saves "Before importing settings" in the new profile while the
-- Suite is still on the previous one. A rename through MSUF's API: MSUF moves the points along (State/MSUF_ProfileWorkbench.lua).
-- The Suite and skin settings must reach the profile MSUF offers the point in, and no other. Runs the real profile store and
-- workbench of MSUF 8.0 and 7.0 with the real Suite core and the real skin profile store.
local suiteRoot = assert(arg[1], "Suite root required")
local Support = assert(loadfile(suiteRoot .. "/tools/tests/suite_test_support.lua"))()
local checks, label = 0, ""
local function Check(value, reason)
    checks = checks + 1
    if not value then error(label .. ": " .. reason, 2) end
end
local function noop() end

local function World(root, flavor)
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
    local loaded = { MidnightSimpleUnitFrames = true, MSUF_Suite_Skin = true }
    env.C_AddOns = { GetAddOnMetadata = noop, GetAddOnEnableState = function() return 2 end, GetNumAddOns = function() return 0 end,
        DoesAddOnExist = function(name) return loaded[name] == true end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        LoadAddOn = function() return false, "MISSING" end }
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or nil end
    -- One Blizzard nameplate setting; the client can refuse to change it.
    local cvars = { value = "1" }
    env.C_CVar = { GetCVar = function(key) return key == "nameplateShowAll" and cvars.value or nil end,
        GetCVarDefault = function(key) return key == "nameplateShowAll" and "1" or nil end,
        SetCVar = function(key, value)
            if key ~= "nameplateShowAll" or cvars.refused then return false end
            cvars.value = tostring(value)
            return true
        end }
    local function Load(addon, file, ns)
        local ok, why = mw.world:LoadFile(suiteRoot .. "/" .. addon .. "/" .. file, addon, ns)
        assert(ok, file .. ": " .. tostring(why))
    end
    for _, file in ipairs(Support.TocFiles(suiteRoot, "MSUF_Suite", "Mainline")) do
        if file:match("%.lua$") then Load("MSUF_Suite", file, Suite) end
        if file == "Core/API.lua" then break end
    end
    env.MSUFSuite = Suite
    assert(Suite.Database.Initialize(nil))
    env.MSUFSuiteDB = Suite.RootDB
    Suite.Suite.Normalize(Suite.DB)
    -- The skin's profile store; what it tells the skin's painters is not under test.
    local skin = { addonName = "MSUF_Suite_Skin", Client = Suite.Client, ProfileIO = {}, Database = {}, CopyValue = Suite.CopyValue,
        IsCombatLocked = function() return false end, Safety = { Dispatch = Suite.Dispatch },
        Typography = { Restore = noop, ApplyConfigured = noop }, Theme = { RefreshDynamicLook = noop },
        Adapters = { ApplyAll = noop }, Registry = { RefreshAll = noop, NotifyListeners = noop } }
    skin.Defaults = { accent = 0 }
    skin.Database.Normalize = function(profile) return profile end
    skin.Database.SanitizeProfile = function(profile) return type(profile) == "table" and Suite.CopyValue(profile) or nil end
    Load("MSUF_Suite_Skin", "Core/DatabaseProfiles.lua", skin)
    skin.RootDB = { activeProfile = "Default", profiles = { Default = { accent = 0 } } }
    skin.DB = skin.RootDB.profiles.Default
    env.MapkoSkin = skin
    return { env = env, Host = mw.core.PublicGlobals, Workbench = mw.core.ProfileWorkbench, Suite = Suite, skin = skin,
        cvars = cvars }
end

local function Case(root, flavor)
    local w = World(root, flavor)
    local env, Host, Workbench, Suite, skin = w.env, w.Host, w.Workbench, w.Suite, w.skin
    Check((Suite.Client.isForever == true) == (flavor == "Forever"), "the harness loaded the wrong client")
    local function Change(width, accent) Suite.DB.suite.modules.chat.windowWidth, skin.DB.accent = width, accent end
    local function Has(name, width, accent)
        local modules, look = Suite.Database.ReadProfile(name), skin.Database.GetProfile(name)
        return modules ~= nil and look ~= nil and modules.suite.modules.chat.windowWidth == width and look.accent == accent
    end
    local function On(name)
        return env.MSUF_ActiveProfile == name and Suite.Database.GetActiveProfileName() == name
            and skin.Database.GetActiveProfileName() == name
    end
    local function Point(name, optional)
        for _, point in ipairs(Workbench.Points()) do if point.label == name then return point.id end end
        if not optional then error(label .. ": MSUF does not offer the restore point", 2) end
    end

    -- "Save setup as...": an older MSUF saves a point of its own in the new profile while the Suite is still on the old one.
    Change(444, 4)
    assert(Suite.SuiteProfiles.SaveAs("New"))
    Check(On("New") and Has("New", 444, 4), "the setup was not saved as a new profile")
    assert(Host.MSUF_SwitchProfile("Default"))
    Change(666, 6)
    assert(Host.MSUF_SwitchProfile("New"))
    Change(555, 5)
    local own = Point("Before importing settings", true)
    if own then
        Check(Workbench.Restore(own) and On("New"), "the point of a new profile was not restored in it")
        Check(Has("New", 444, 4), "the point of a new profile did not reach it")
    else
        Change(444, 4)
    end
    Check(Has("Default", 666, 6), "the point of a new profile overwrote the profile it was copied from")

    assert(Host.MSUF_CreateProfile("Raid") and Host.MSUF_SwitchProfile("Raid"))
    Change(444, 4)
    assert(Workbench.Checkpoint("Good setup"))
    local saved = Suite.SuiteProfiles.CaptureWorkbenchSkin()
    for _, key in ipairs({ "activeProfile", "skinProfileName" }) do
        local bad = Suite.CopyValue(saved)
        bad[key] = {}
        Check(not Suite.SuiteProfiles.RestoreWorkbenchSkin(bad), "invalid " .. key .. " was accepted")
        Check(On("Raid") and Has("Raid", 444, 4), "invalid restore changed the active profile")
    end
    Change(555, 5)
    Check(Workbench.Restore(Point("Good setup")) and Has("Raid", 444, 4) and On("Raid"), "a restore point did not bring its settings back")

    -- The profile gets a new name (no control of MSUF does that, its API can).
    Change(555, 5)
    assert(Host.MSUF_RenameProfile("Raid", "Main"))
    Check(On("Main") and Has("Main", 555, 5), "the rename did not reach the Suite and its skin")
    Check(Workbench.Restore(Point("Good setup")), "the restore point was refused after a rename")
    Check(Has("Main", 444, 4), "a restore point did not reach the renamed profile")
    Check(On("Main") and not Suite.Database.HasProfile("Raid") and not skin.Database.GetProfile("Raid"),
        "a restore point brought back a profile MSUF no longer has")

    -- Another profile gets the old name.
    Check(Host.MSUF_CreateProfile("Raid") and Host.MSUF_SwitchProfile("Raid"), "the old name could not be used again")
    Change(666, 6)
    assert(Host.MSUF_SwitchProfile("Main"))
    Change(555, 5)
    Check(Workbench.Restore(Point("Good setup")) and On("Main") and Has("Main", 444, 4), "a restore point missed its profile")
    Check(Has("Raid", 666, 6), "a restore point overwrote another profile that has the old name now")

    -- The skin can also be the only store left on a different profile.
    Change(555, 5)
    assert(skin.Database.SetActiveProfile("New"))
    w.cvars.value, w.cvars.refused = "0", true
    Check(not Suite.SuiteProfiles.RestoreWorkbenchSkin(saved), "a split skin restore was accepted")
    Check(Has("Main", 555, 5) and Has("New", 444, 4), "a refused restore overwrote an inactive skin")
    w.cvars.refused = nil
    assert(skin.Database.SetActiveProfile("Main"))

    -- Blizzard refuses the point's nameplate setting: everything goes back to where it was.
    Change(555, 5)
    w.cvars.value, w.cvars.refused = "0", true
    Check(not Workbench.Restore(Point("Good setup")), "a refused restore was reported as done")
    w.cvars.refused = nil
    Check(On("Main") and Has("Main", 555, 5) and Has("Raid", 666, 6), "a refused restore was not taken back")
    Check(Workbench.Restore(Point("Good setup")) and Has("Main", 444, 4) and w.cvars.value == "1", "the restore point was lost by the refusal")

    -- A refused CVar used to leave MSUF on Main while the Suite stayed on New.
    -- Existing split profiles still need safe restores and imports after an upgrade.
    -- Older points may already have rolled out of the shared 8 MiB history.
    assert(Workbench.Checkpoint("Before splitting stores"))
    local splitPoint = Point("Before splitting stores")
    Change(555, 5)
    w.cvars.value = "0"
    assert(Host.MSUF_SwitchProfile("New"))
    local text = assert(Suite.HostBridge.Profiles.Profiles_ExportSelectionToString("castbar"))
    w.cvars.refused = true
    local accepted = Host.MSUF_SwitchProfile("Main")
    w.cvars.refused = nil
    if root:match("MidnightSimpleUnitFrames%-8%.0$") then
        Check(accepted == false and On("New"), "the refused switch split the three stores")
        Check(Has("Main", 555, 5) and Has("New", 444, 4), "the refusal overwrote a profile")
        -- Recreate the legacy split with a frame-only switch.
        Suite.suppressProfileSync = true
        assert(Host.MSUF_SwitchProfile("Main"))
        Suite.suppressProfileSync = nil
    end
    Check(env.MSUF_ActiveProfile == "Main" and Suite.Database.GetActiveProfileName() == "New"
        and skin.Database.GetActiveProfileName() == "New", "the split restore fixture is not active")
    local live = w.cvars.value
    w.cvars.value, w.cvars.refused = "0", true
    Check(not Suite.SuiteProfiles.RestoreWorkbenchSkin(saved), "a split restore was accepted")
    Check(saved.activeProfile == "Raid" and saved.skinProfileName == "Raid", "restore rewrote the original point")
    Check(Has("Main", 555, 5) and Has("New", 444, 4) and Has("Raid", 666, 6), "a refused restore overwrote an inactive profile")
    Check(Suite.Database.GetActiveProfileName() == "New" and skin.Database.GetActiveProfileName() == "New",
        "a refused restore changed the Suite or skin selection")
    -- Core retries the selection on rollback. Keep its saved CVar different from the live one.
    w.cvars.value = live
    Check(Point("Before splitting stores") == splitPoint, "the refused switch lost the split restore point")
    Check(not Workbench.Restore(splitPoint), "a restore was accepted while the profiles differed")
    Check(Point("Before splitting stores") == splitPoint, "the refused restore lost the split restore point")
    w.cvars.refused = nil
    Check(Has("Main", 555, 5) and Has("New", 444, 4) and Has("Raid", 666, 6), "a split rollback changed either profile")
    Check(Suite.Database.GetActiveProfileName() == "New" and skin.Database.GetActiveProfileName() == "New",
        "a split rollback changed the Suite or skin selection")
    env.MSUF_DB.general.castbarFontSize = 23
    Check(Workbench.CommitReview(assert(Workbench.ReviewImport(text))), "the reviewed import was refused")
    Check(Has("Main", 555, 5) and Has("New", 444, 4), "an import of MSUF settings wrote the Suite settings of one profile over another")
end

for _, host in ipairs({ "MidnightSimpleUnitFrames-8.0", "MidnightSimpleUnitFrames-7.0" }) do
    for _, flavor in ipairs({ "Mainline", "Forever" }) do
        label = host .. " " .. flavor
        Case(suiteRoot .. "/../" .. host, flavor)
    end
end
print("suite_restore_point_rename_contract: " .. checks .. " checks passed")
