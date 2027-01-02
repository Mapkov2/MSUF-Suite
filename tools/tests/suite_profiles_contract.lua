local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local defaultCVars = { GetCVar = function() return nil end }
DEFAULT_CHAT_FRAME = { AddMessage = function() end }
C_CVar = defaultCVars
local Suite, combat, encodings, frameImports = {}, false, {}, 0
-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; this harness models exactly that.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2)
end
-- Main MSUF (Retail-only) publishes no client model.
MSUF_NS = {}
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
SlashCmdList = {}
InCombatLockdown = function() return combat end
Minimap = { SetMaskTexture = function() end }
-- Neither MapkoSkin nor the Suite skin is installed.
C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end }
MapkoSkin = setmetatable({}, { __index = function() error("profiles read the skin owner") end })
Enum = { CompressionMethod = { Deflate = 1 } }
-- Deferred storage scheduling is exercised separately from this synchronous profile fixture.
C_Timer = { After = function() end }
C_EncodingUtil = {}
for _, name in ipairs({ "SerializeCBOR", "DeserializeCBOR", "EncodeBase64", "DecodeBase64", "CompressString", "DecompressString" }) do
    C_EncodingUtil[name] = function() error("native codec must be exercised by the MSUF codec owner") end
end
MSUF_EncodeCompactTable = function(value, prefix)
    assert(prefix == "MSUF3")
    encodings[#encodings + 1] = value
    return "MSUF3:" .. #encodings
end
MSUF_TryDecodeCompactString = function(text) return encodings[tonumber(text:match("^MSUF3:(%d+)$"))] end
MSUF_GlobalDB, MSUF_ActiveProfile = { profiles = { Default = {} } }, "Default"
MSUF_Profiles_ExportSelectionToString = function(kind) assert(kind == "all");return "MSUF3:frames" end
MSUF_Profiles_ImportIntoNewProfile = function(name, text)
    frameImports = frameImports + 1
    if text ~= "MSUF3:frames" then return false, "bad frames" end
    assert(MSUF_GlobalDB.profiles[name] == nil)
    MSUF_GlobalDB.profiles[name] = {}
    MSUF_ActiveProfile = name
    return true
end
MSUF_SwitchProfile = function(name)
    if not MSUF_GlobalDB.profiles[name] then return false end
    MSUF_ActiveProfile = name
    return true
end
MSUF_DeleteProfile = function(name) assert(name ~= MSUF_ActiveProfile);MSUF_GlobalDB.profiles[name] = nil;return true end
Support.Load(root, "MSUF_Suite", Suite, "Core/ProfileVariants.lua")
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
local P, DB, IO = Suite.SuiteProfiles, Suite.Database, Suite.ProfileIO
do
    local step = Support.MigrationStep(root, "Steps.ChatComfort")
    local settings = {
        enabled = true, muteMusic = true, chatWheel = true, chatClassColors = false, noChatFade = true, whisperWindows = 3,
    }
    local source = { suite = { schema = 1, revision = step - 1, modules = {
        dailyComfort = settings, chat = { enabled = false, padding = 9 },
    } } }
    local migrated = assert(IO.PrepareTable(source, false)).suite.modules
    local comfort = migrated.chatComfort
    assert(comfort.enabled and comfort.chatWheel and not comfort.chatClassColors and comfort.noChatFade
        and comfort.whisperWindows == 3, "older profile lost chat behavior")
    assert(migrated.dailyComfort.enabled and migrated.dailyComfort.muteMusic and migrated.dailyComfort.whisperWindows == nil
        and not migrated.chat.enabled and migrated.chat.padding == 9, "chat migration changed the map/audio helper or styling")
    assert(settings.whisperWindows == 3, "migration changed the import source")
    settings.enabled = false
    comfort = assert(IO.PrepareTable(source, false)).suite.modules.chatComfort
    assert(not comfort.enabled and comfort.noChatFade and comfort.whisperWindows == 3, "disabled chat preferences were lost")
    settings.enabled = true
    local encoded = MSUF_EncodeCompactTable({ addon = "MSUF_Suite", format = 2, module = "dailyComfort",
        revision = step - 1, settings = settings }, "MSUF3")
    local id, daily, _, companion = IO.PrepareModuleProfile("MSUFM2:" .. encoded)
    assert(id == "dailyComfort" and daily.muteMusic and daily.whisperWindows == nil
        and companion.id == "chatComfort" and companion.settings.whisperWindows == 3,
        "the old standalone Daily UI comforts export lost its chat settings")
end
do
    -- Saved before the minimap specialization step, whatever its place.
    local specializationStep, steps = Support.MigrationStep(root, "NS.MigrateMinimapSpecialization")
    assert(steps == Suite.Suite.MigrationRevision, "the MIGRATIONS table was not read completely")
    local beforeSpecialization = specializationStep - 1
    local old = { suite = { schema = 1, revision = beforeSpecialization, modules = {
        minimap = { enabled = false, size = 244 },
        mapQuickSwitch = { enabled = true, showSpec = false, showLoot = true, corner = 1, size = 32, x = 21, y = -12 },
    } } }
    local clean = assert(IO.PrepareTable(old, false))
    local config = clean.suite.modules.minimap
    assert(config.specButton and not config.specShowSpec and config.specShowLoot and config.specCorner == 2
        and config.specSize == 32 and config.specX == 21 and config.specY == -12,
        "legacy full-profile import must migrate every specialization setting")
    assert(not config.enabled and config.size == 244 and not clean.suite.modules.mapQuickSwitch,
        "migration must preserve the minimap's layout and enabled choice and retire QoL ownership")
    assert(old.suite.modules.mapQuickSwitch and not old.suite.modules.minimap.specButton,
        "import preparation must not mutate its source")
    Suite.Suite.Normalize(old)
    old.suite.modules.minimap.specX = 8
    Suite.Suite.Normalize(old)
    assert(old.suite.modules.minimap.specX == 8 and not old.suite.modules.mapQuickSwitch,
        "migration must run only once")
    local encoded = MSUF_EncodeCompactTable({ addon = "MSUF_Suite", format = 2, module = "mapQuickSwitch",
        revision = beforeSpecialization,
        settings = { enabled = true, showSpec = true, showLoot = false, corner = 4, size = 28, x = 5, y = 6 },
    }, "MSUF3")
    local id, settings = IO.PrepareModuleProfile("MSUFM2:" .. encoded)
    assert(id == "minimap" and settings.specButton and settings.specCorner == 3 and settings.specSize == 28
        and settings.specX == 5 and not settings.specShowLoot and settings.enabled == nil and settings.size == nil,
        "old helper-only imports must change only specialization, never reset the minimap")
end
do
    -- Open new containers shipped before its Warbound rule: a profile that
    -- already used it keeps opening Warbound containers; everyone else gets
    -- the rule on. The step runs once.
    local warboundStep = Support.MigrationStep(root, "NS.MigrateLootContainersWarbound")
    local revision = warboundStep - 1
    local used = { suite = { schema = 1, revision = revision, modules = { lootContainers = { enabled = true } } } }
    local unused = { suite = { schema = 1, revision = revision, modules = { lootContainers = { enabled = false } } } }
    local fresh = { suite = { schema = 1, revision = revision, modules = {} } }
    Suite.Suite.Normalize(used)
    Suite.Suite.Normalize(unused)
    Suite.Suite.Normalize(fresh)
    assert(used.suite.modules.lootContainers.skipWarbound == false
        and unused.suite.modules.lootContainers.skipWarbound == true
        and fresh.suite.modules.lootContainers.skipWarbound == true,
        "existing container users lost their Warbound behavior or new users missed the Warbound rule")
    local later = { suite = { schema = 1, revision = Suite.Suite.MigrationRevision,
        modules = { lootContainers = { enabled = true } } } }
    Suite.Suite.Normalize(later)
    assert(later.suite.modules.lootContainers.skipWarbound == true,
        "the Warbound migration ran again on a current profile")
    -- Modules that act for the player carry the automation marker that
    -- import sanitizing reads; modules that also do other things flag only
    -- the rules that act (SuiteCatalog.lua keeps the one policy list).
    for _, id in ipairs({ "qol", "quests", "lootContainers", "professionAppearance", "collectionNewMarkers" }) do
        assert(Suite.Suite.catalog[id].automation == true, id .. " lacks its automation marker")
    end
    for id, key in pairs({ loot = "quickLoot", dailyComfort = "autoSkipCinematic", tooltipDetails = "inspectHovered" }) do
        assert(Suite.Suite.catalog[id].rules[key].automation == true, id .. "." .. key .. " lacks its automation marker")
    end
end
Suite.DB.suite.modules.qol.repair = true
Suite.DB.suite.modules.combatLog.enabled = true
Suite.DB.suite.modules.minimap.enabled = true
Suite.DB.suite.modules.chat.look = 1
Suite.DB.suite.keptLooks = Suite.SuiteLooks.KeptStyles(Suite.DB.suite, { chat = true })
local sourceKept = Suite.DB.suite.keptLooks
do
    local fonts, capture = Suite.HostBridge.HasNameplateFontSettings, IO.CaptureNameplateShared
    Suite.HostBridge.HasNameplateFontSettings = function() return true end
    IO.CaptureNameplateShared = function() return { version = 1, nameplates = { fontOverride = true, fontSize = 31 } } end
    local map = Suite.Suite.ModuleState("minimap")
    map.quickOrder, map.detachedButtons, map.transient = "2,3,1,4,5", { A = { x = 17, y = -23, transient = true } }, true
    assert(IO.ExportProfile() and not encodings[#encodings].profile.nameplateShared, "full export froze inherited typography")
    assert(not encodings[#encodings].profile.suite.moduleState, "shared export included private minimap layout")
    assert(not P.CaptureWorkbenchSkin().layout.minimap.quickOrder, "undo captured the quick actions order")
    assert(P.SaveAs(" Raid "))
    local copy = Suite.Suite.ModuleState("minimap", false)
    assert(copy and copy.quickOrder == "2,3,1,4,5" and not copy.transient, "SaveAs lost the quick actions order or copied runtime data")
    copy.detachedButtons.A.x, copy.quickOrder = 20, "2,3,1,4"
    assert(map.detachedButtons.A.x == 17 and map.quickOrder == "2,3,1,4,5", "editing the copy changed the original")
    assert(not Suite.DB.nameplateShared, "SaveAs froze inherited typography")
    Suite.HostBridge.HasNameplateFontSettings, IO.CaptureNameplateShared = fonts, capture
end
assert(P.Active() == "Raid" and Suite.DB.suite.modules.qol.repair)
assert(Suite.DB ~= DB.GetProfile("Default"))
assert(Suite.DB.suite.keptLooks and Suite.DB.suite.keptLooks.chat
    and Suite.DB.suite.keptLooks ~= sourceKept and Suite.DB.suite.keptLooks.chat ~= sourceKept.chat,
    "SaveAs must copy saved module style exceptions independently")
Suite.DB.suite.modules.objectives.enabled = true
Suite.DB.suite.modules.objectives.titleSize = 21
Suite.DB.suite.modules.objectives.objectiveSize = 14
Suite.DB.suite.modules.objectives.focusedColor = "a1b2c3"
Suite.DB.suite.modules.announcements.enabled = true
Suite.DB.suite.modules.announcements.subtitleSize = 18
Suite.DB.suite.modules.announcements.zoneColor = "d4e5f6"
local bundle = assert(P.Export())
assert(bundle:match("^MSUFS2:MSUF3:frames\nMSUFM1:MSUF3:"))
do
    local enabled, engine, imports = Suite.Client.AddOnEnabled, Suite.Skin, frameImports
    local failures = {}
    local function Check(ok, label)
        if not ok then failures[#failures + 1] = label end
    end
    local map = Suite.Suite.ModuleState("minimap", false)
    map.quickOrder, map.detachedButtons.Corrupt, map.detachedButtons.Other = "", { x = "bad" }, false
    local text = P.Export()
    local saved = text and encodings[#encodings].minimapLayout
    Check(saved and not saved.quickOrder and saved.detachedButtons and saved.detachedButtons.A.x == 20
        and not saved.detachedButtons.Corrupt and saved.detachedButtons.Other == nil, "damaged local drawer stopped export")
    assert(map.quickOrder == "" and map.detachedButtons.Corrupt.x == "bad", "export changed local drawer data")
    map.quickOrder, map.detachedButtons.Corrupt, map.detachedButtons.Other = "2,3,1,4", nil, nil
    Suite.Client.AddOnEnabled = function(id) return id == "MSUF_Suite_Skin" or enabled(id) end
    Suite.Skin = { EnsureEngine = function() return false, "LOAD_FAILED" end }
    local partial, reason = P.Export()
    assert(not partial and reason == "Skin engine unavailable", "an enabled skin that failed to load silently became MSUFS2")
    assert(not P.SaveAs("Failed copy") and not P.OnLifecycle("copy", "Raid", "Failed twin"))
    assert(not P.Import("Failed import", bundle) and frameImports == imports and P.Active() == "Raid")
    assert(not DB.HasProfile("Failed copy") and not DB.HasProfile("Failed twin") and not DB.HasProfile("Failed import"))
    local function Refused(label, ok, why)
        Check(ok == false and why == "Skin engine unavailable", label .. " returned " .. tostring(why))
    end
    Refused("direct skin", P.ImportModule("MSKIN1:test"))
    Refused("new skin", P.ImportModuleIntoNew("Failed new", "MSKIN1:test"))
    local job = assert(P.BeginImport("MSKIN1:test"))
    assert(not job:Step())
    local done, ok, why = job:Step()
    assert(done)
    Refused("staged skin", ok, why)
    local source = DB.GetProfile("Default")
    Refused("reset", P.OnLifecycle("reset", "Default"))
    Refused("rename", P.OnLifecycle("rename", "Default", "Failed rename"))
    Check(DB.GetProfile("Default") == source and not DB.HasProfile("Failed rename"), "partial Suite lifecycle change")
    assert(P.SyncActive("Raid", true) and Suite.OnMSUFProfileChanged("Raid", "PROFILE_SWITCH"),
        "a skin failure blocked login or a frame-only switch")
    Refused("full activation", P.Activate("Default"))
    Check(P.Active() == "Raid" and DB.GetActiveProfileName() == "Raid", "full activation left the original profile")
    assert(#failures == 0, table.concat(failures, ", "))
    local old = MapkoSkin
    MapkoSkin = { addonName = "MSUF_Suite_Skin", Database = { GetRoot = function() return nil end }, ProfileIO = {} }
    assert(not P.Export(), "a loaded skin without a database silently became MSUFS2")
    MapkoSkin = old
    Suite.Client.AddOnEnabled = function() return false end
    assert(assert(P.Export()):match("^MSUFS2:"), "a disabled skin blocked the export")
    local ok, why = P.ImportModule("MSKIN1:test")
    assert(not ok and why:find("Turn on", 1, true), "a disabled skin lost its activation hint")
    Suite.Client.AddOnEnabled, Suite.Skin = enabled, engine
end
do
    local encoded = assert(IO.ExportProfile())
    local envelope = encodings[#encodings]
    local layout = assert(envelope.minimapLayout, "full profile lost the minimap layout")
    assert(layout.quickOrder == "2,3,1,4" and layout.detachedButtons.A.x == 20 and layout.detachedButtons.A.y == -23)
    assert(not layout.transient and not layout.detachedButtons.A.transient and not envelope.profile.suite.moduleState)
    envelope.minimapLayout = nil
    assert(not assert(IO.PrepareProfile(encoded)).suite.moduleState, "a legacy export acquired a layout")
    for _, bad in ipairs({ { quickOrder = "" }, { quickOrder = "2,2" }, { quickOrder = "6" }, { detachedButtons = true },
        { detachedButtons = { ["Bad\nName"] = { x = 1 } } }, { detachedButtons = { A = { x = math.huge } } },
        { detachedButtons = { A = { x = -16385 } } },
        { detachedButtons = { A = { x = 2, y = {} } } } }) do
        envelope.minimapLayout = bad
        assert(not IO.PrepareProfile(encoded), "invalid minimap layout was accepted")
    end
    envelope.minimapLayout = layout
end
assert(P.Import("Shared", bundle))
assert(P.Active() == "Shared" and not Suite.DB.suite.modules.qol.repair
    and not Suite.DB.suite.modules.combatLog.enabled)
assert(Suite.DB.suite.modules.minimap.enabled)
do
    local layout = assert(Suite.Suite.ModuleState("minimap", false))
    assert(layout.quickOrder == "2,3,1,4" and layout.detachedButtons.A.x == 20 and layout.detachedButtons.A.y == -23)
    layout.detachedButtons.A.x = 42
    assert(DB.GetProfile("Raid").suite.moduleState.minimap.detachedButtons.A.x == 20, "import modified the source layout")
end
assert(Suite.DB.suite.modules.objectives.enabled
    and Suite.DB.suite.modules.objectives.titleSize == 21
    and Suite.DB.suite.modules.objectives.objectiveSize == 14
    and Suite.DB.suite.modules.objectives.focusedColor == "a1b2c3"
    and Suite.DB.suite.modules.announcements.enabled
    and Suite.DB.suite.modules.announcements.subtitleSize == 18
    and Suite.DB.suite.modules.announcements.zoneColor == "d4e5f6",
    "full profile export/import lost the new HUD settings")
assert(DB.GetProfile("Raid").suite.modules.qol.repair)
assert(P.InstallFactory("FactoryRetail", "MSUF3:frames", DB.GetProfile("Raid"), nil))
assert(P.Active() == "FactoryRetail" and Suite.DB.suite.modules.qol.repair
    and Suite.DB.suite.modules.combatLog.enabled,
    "trusted factory import lost its selected module values")
assert(P.Activate("Shared"))
do
    local oldDB, notify, onActivated = Suite.DB, Suite.OnProfileChanged, Suite.ProfileVariants.OnActivated
    local lastApplied = "Shared"
    Suite.OnProfileChanged = function(name) lastApplied = name end
    Suite.ProfileVariants.OnActivated = function(name)
        if name == "Default" then error("injected variant apply fault") end
        return onActivated(name)
    end
    local errors = #reported
    local ok, reason = DB.Activate("Default")
    assert(ok == false and reason and #reported == errors + 1 and DB.GetActiveProfileName() == "Shared"
        and Suite.DB == oldDB and lastApplied == "Shared", "direct activation fault mixed runtime and saved profile")
    errors = #reported
    ok, reason = P.Activate("Default")
    assert(ok == false and reason and #reported == errors + 1 and P.Active() == "Shared"
        and Suite.DB == oldDB and lastApplied == "Shared", "coordinated activation fault did not roll back both stores")
    Suite.ProfileVariants.OnActivated = onActivated
    local switch = MSUF_SwitchProfile
    MSUF_SwitchProfile = function(name)
        local switched = switch(name)
        if name == "Default" then error("injected host switch fault after publication") end
        return switched
    end
    errors = #reported
    ok, reason = P.Activate("Default")
    assert(ok == false and reason and #reported == errors + 1 and P.Active() == "Shared"
        and Suite.DB == oldDB and lastApplied == "Shared", "raising host switch did not restore both stores")
    local notifications = {}
    MSUF_SwitchProfile = function(name)
        local switched = switch(name)
        if switched then
            notifications[#notifications + 1] = Suite.suppressProfileSync == true
            P.SyncActive(name)
        end
        return switched
    end
    local attempts = 0
    Suite.ProfileVariants.OnActivated = function(name)
        if name == "Default" then
            attempts = attempts + 1
            error("injected failure in a notifying host")
        end
        return onActivated(name)
    end
    ok = P.Activate("Default")
    assert(ok == false and attempts == 1 and P.Active() == "Shared" and Suite.DB == oldDB
        and #notifications == 2 and notifications[1] and notifications[2] and not Suite.suppressProfileSync,
        "a host notification hid an activation failure or applied a second time")
    MSUF_SwitchProfile, Suite.ProfileVariants.OnActivated = switch, onActivated
    local remember, applyNative, activateNative = IO.RememberNameplateCVars, IO.ApplyNameplateCVars, IO.ActivateNameplateProfile
    local live = "before"
    IO.RememberNameplateCVars = function() return { live = live } end
    IO.ApplyNameplateCVars = function(values) live = values.live; return true end
    IO.ActivateNameplateProfile = function()
        live = "after"
        error("injected native activation fault after write")
    end
    assert(not DB.Activate("Default") and live == "before" and Suite.DB == oldDB and lastApplied == "Shared",
        "native activation fault was not restored from the captured baseline")
    IO.RememberNameplateCVars, IO.ApplyNameplateCVars, IO.ActivateNameplateProfile = remember, applyNative, activateNative
    Suite.OnProfileChanged = notify
end
local imports = frameImports
assert(not P.Import("Raid", bundle) and frameImports == imports)
assert(not P.Import("Broken", "MSUFS2:MSUF3:frames\nMSUFM1:MSUF3:missing"))
assert(frameImports == imports and not DB.GetProfile("Broken"))
combat = true
assert(not P.SaveAs("Combat") and not P.Activate("Default") and not P.Import("Combat", bundle))
assert(frameImports == imports and P.Active() == "Shared")
combat = false
-- The combat start (PLAYER_REGEN_DISABLED, the lockdown still off) refuses too.
do
    local flag, fighting = UnitAffectingCombat, false
    UnitAffectingCombat = function(unit) return unit == "player" and (fighting or combat) end
    local saved, activated, imported = Support.CombatStart(function(value) fighting = value end, function()
        return P.SaveAs("Combat"), P.Activate("Default"), P.Import("Combat", bundle)
    end)
    UnitAffectingCombat = flag
    assert(not saved and not activated and not imported and frameImports == imports and P.Active() == "Shared"
        and not DB.GetProfile("Combat"), "a profile change went through at the combat start")
end
local activate = DB.Activate
DB.Activate = function(name) if name == "Rollback" then return false, "injected activation failure" end;return activate(name) end
assert(not P.Import("Rollback", bundle))
assert(P.Active() == "Shared" and not DB.GetProfile("Rollback") and not MSUF_GlobalDB.profiles.Rollback)
-- Errors during an import or an installation are reported and rolled back
-- like a refusal, and profile sync always resumes.
local importFrames, errors = MSUF_Profiles_ImportIntoNewProfile, #reported
MSUF_Profiles_ImportIntoNewProfile = function(name)
    MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile = {}, name
    error("frame import failed")
end
assert(not P.Import("RaisedImport", bundle) and #reported == errors + 1 and Suite.suppressProfileSync == nil
    and P.Active() == "Shared" and not DB.GetProfile("RaisedImport") and not MSUF_GlobalDB.profiles.RaisedImport,
    "a raising frame import left profile sync suppressed or a partial profile behind")
MSUF_Profiles_ImportIntoNewProfile = importFrames
DB.Activate = function(name) if name == "RaisedActivation" then error("activation failed") end;return activate(name) end
assert(not P.Import("RaisedActivation", bundle) and #reported == errors + 2 and P.Active() == "Shared"
    and not DB.GetProfile("RaisedActivation") and not MSUF_GlobalDB.profiles.RaisedActivation,
    "a raising activation left a partial profile behind")
local raid = DB.GetProfile("Raid")
DB.Activate = function(name) if name == "Raid" then error("activation failed") end;return activate(name) end
assert(not P.InstallSuiteFactory("Raid", raid, nil) and #reported == errors + 3
    and DB.GetProfile("Raid") == raid and DB.GetActiveProfileName() == "Shared",
    "a raising installer activation skipped the rollback")
DB.Activate = activate
-- The installer's last step (finish: the UI scale) is part of the
-- transaction: a refusal or an error rolls the whole install back, the
-- previous profiles are active again and the new ones are gone, so a retry
-- under the same name installs cleanly.
do
    local calls = 0
    local function Refuse() calls = calls + 1;return false, "injected scale refusal" end
    local function Raise() calls = calls + 1;error("injected scale error") end
    local function Accept() calls = calls + 1;return true end
    local refused, why = P.InstallFactory("FactoryScale", "MSUF3:frames", raid, nil, nil, Refuse)
    assert(not refused and why == "injected scale refusal" and calls == 1
        and P.Active() == "Shared" and MSUF_ActiveProfile == "Shared"
        and not DB.GetProfile("FactoryScale") and not MSUF_GlobalDB.profiles.FactoryScale,
        "a refused scale left the new factory profiles behind")
    assert(not P.InstallFactory("FactoryScale", "MSUF3:frames", raid, nil, nil, Raise)
        and calls == 2 and #reported == errors + 4 and P.Active() == "Shared"
        and not DB.GetProfile("FactoryScale") and not MSUF_GlobalDB.profiles.FactoryScale,
        "a raising scale left the new factory profiles behind")
    assert(P.InstallFactory("FactoryScale", "MSUF3:frames", raid, nil, nil, Accept)
        and calls == 3 and P.Active() == "FactoryScale",
        "the retry after a refused scale did not install under the same name")
    assert(P.Activate("Shared"))
    local original = raid.suite.moduleState
    local data = { bags = { pinned = { 71 }, edited = { x = true } }, nameplates = { beforeClassic = {} },
        minimap = { detachedButtons = { "A" }, quickOrder = "2,1" } }
    raid.suite.moduleState = data
    refused, why = P.InstallSuiteFactory("Raid", raid, nil, nil, Refuse)
    assert(not refused and why == "injected scale refusal" and calls == 4
        and DB.GetProfile("Raid") == raid and DB.GetActiveProfileName() == "Shared",
        "a refused scale kept the Modern install")
    assert(P.InstallSuiteFactory("Raid", raid, nil, nil, Accept) and calls == 5
        and DB.GetActiveProfileName() == "Raid", "the Modern retry after a refused scale did not install")
    local kept = Suite.DB.suite.moduleState
    assert(kept and kept.bags.pinned[1] == 71 and kept.bags.pinned ~= data.bags.pinned, "setup lost or aliased bag data")
    -- Refused before anything is written: the modules stay on the profile they were on.
    assert(DB.Activate("Shared"))
    local bridge, sounded = Suite.ProfileWorkbenchBridge, nil
    local checkpoint = bridge.Checkpoint
    bridge.Checkpoint = function() sounded = DB.GetActiveProfileName() return false, "no space" end
    refused, why = P.InstallSuiteFactory("Raid", raid, nil, nil, Accept)
    bridge.Checkpoint = checkpoint
    assert(sounded == "Raid" and not refused and why == "no space" and DB.GetActiveProfileName() == "Shared",
        "a setup without room for its restore point left the modules on " .. tostring(DB.GetActiveProfileName()))
    assert(DB.Activate("Raid"))
    assert(not kept.bags.edited and not kept.nameplates.beforeClassic and not kept.minimap.detachedButtons)
    assert(kept.minimap.quickOrder == "2,1", "in-place setup cleared the existing quick actions order")
    assert(data.bags.edited.x and data.nameplates.beforeClassic and data.minimap.detachedButtons[1] == "A")
    raid.suite.moduleState = original
    Suite.RootDB.profiles.Raid = raid
    assert(P.Activate("Shared"))
end
assert(P.Activate("Default"))
local clean = assert(IO.PrepareTable({ suite = { schema = 1, modules = {
    minimap = { enabled = true, undocumented = "ignored" },
} }, theme = { arbitrary = true } }, false))
assert(clean.theme == nil and clean.suite.modules.minimap.undocumented == nil)
local looked = assert(IO.PrepareTable({ suite = { schema = 1, globalLook = "cleanModern", modules = {} } }, true))
local unknownLook = assert(IO.PrepareTable({ suite = { schema = 1, globalLook = string.rep("x", 4096), modules = {} } }, true))
assert(looked.suite.globalLook == "cleanModern" and unknownLook.suite.globalLook == nil,
    "an imported profile kept an unknown Skinning look name")
assert(not IO.PrepareTable({ suite = { schema = 2, modules = {} } }, true))
assert(not IO.PrepareTable({ suite = { schema = 1, modules = { minimap = { size = 0/0 } } } }, true))
encodings[#encodings + 1] = { addon = "MapkoSkin", format = 1, kind = "profile", payload = DB.GetProfile("Raid") }
assert(P.Import("Legacy", "MSUFS1:MSUF3:frames\nMSKIN1:" .. #encodings))
assert(Suite.DB.suite.modules.minimap.enabled and not Suite.DB.suite.modules.qol.repair)
-- Main MSUF has no transactional import. Its external import stores the new
-- profile without switching; a failed import or switch leaves nothing behind.
local classicImport = MSUF_Profiles_ImportIntoNewProfile
MSUF_Profiles_ImportIntoNewProfile = nil
assert(not P.Available(), "profiles claimed support without a frame import")
local external = 0
MSUF_Profiles_ImportExternal = function(text, name)
    external = external + 1
    assert(MSUF_ActiveProfile ~= name and MSUF_GlobalDB.profiles[name] == nil, "external import touched the active profile")
    if text ~= "MSUF3:frames" then return false, "bad frames" end
    MSUF_GlobalDB.profiles[name] = {}
    return true
end
assert(P.Available())
assert(P.Import("MainHost", bundle))
assert(external == 1 and P.Active() == "MainHost" and DB.GetProfile("MainHost"))
assert(P.InstallFactory("RetailForever", "MSUF3:frames", DB.GetProfile("Raid"), nil))
assert(external == 2 and P.Active() == "RetailForever"
    and Suite.DB.suite.modules.qol.repair,
    "Retail host did not install the complete trusted Forever factory")
assert(not P.Import("MainBroken", (bundle:gsub("^MSUFS2:MSUF3:frames", "MSUFS2:MSUF3:broken"))))
assert(external == 3 and P.Active() == "RetailForever" and not MSUF_GlobalDB.profiles.MainBroken and not DB.GetProfile("MainBroken"))
local switch = MSUF_SwitchProfile
MSUF_SwitchProfile = function(name) if name == "MainSwitch" then return false end;return switch(name) end
assert(not P.Import("MainSwitch", bundle))
assert(P.Active() == "RetailForever" and not MSUF_GlobalDB.profiles.MainSwitch and not DB.GetProfile("MainSwitch"))
MSUF_SwitchProfile, MSUF_Profiles_ImportIntoNewProfile, MSUF_Profiles_ImportExternal = switch, classicImport, nil
local minimap = assert(P.ExportModule("minimap"))
assert(minimap:match("^MSUFM2:MSUF3:"), "module export has no standalone prefix")
Suite.DB.suite.modules.minimap.enabled = false
assert(P.ImportModule(minimap) and Suite.DB.suite.modules.minimap.enabled,
    "single-module import failed to restore its setting")
Suite.DB.suite.modules.objectives.titleSize = 23
Suite.DB.suite.modules.objectives.focusedColor = "b2c3d4"
local hudModule = assert(P.ExportModule("objectives"))
Suite.DB.suite.modules.objectives.titleSize = 12
Suite.DB.suite.modules.objectives.focusedColor = "ffffff"
assert(P.ImportModule(hudModule)
    and Suite.DB.suite.modules.objectives.titleSize == 23
    and Suite.DB.suite.modules.objectives.focusedColor == "b2c3d4",
    "single-module HUD export/import lost typography or colors")
Suite.DB.suite.modules.dataTexts.bar1Slot4 = 11
Suite.DB.suite.modules.dataTexts.bar1StyleOverride = true
Suite.DB.suite.modules.dataTexts.bar1BackgroundTexture = "Flat"
Suite.DB.suite.modules.dataTexts.bar1TextOutline = 2
local dataTexts = assert(P.ExportModule("dataTexts"))
Suite.DB.suite.modules.dataTexts.bar1Slot4 = 1
Suite.DB.suite.modules.dataTexts.bar1StyleOverride = false
Suite.DB.suite.modules.dataTexts.bar1BackgroundTexture = ""
Suite.DB.suite.modules.dataTexts.bar1TextOutline = 1
assert(P.ImportModule(dataTexts) and Suite.DB.suite.modules.dataTexts.bar1Slot4 == 11
    and Suite.DB.suite.modules.dataTexts.bar1StyleOverride
    and Suite.DB.suite.modules.dataTexts.bar1BackgroundTexture == "Flat"
    and Suite.DB.suite.modules.dataTexts.bar1TextOutline == 2,
    "DataTexts places or own styling were not restored by module profile import")
assert(not P.ImportModule("MSUFM2:MSUF3:missing"), "invalid module import was accepted")
Suite.Suite.ModuleState("minimap").quickOrder = "2,3,1,4"
assert(P.ImportModuleIntoNew("ModuleCopy", minimap) and P.Active() == "ModuleCopy"
    and Suite.DB.suite.modules.minimap.enabled, "module import into a new unified profile failed")
assert(Suite.Suite.ModuleState("minimap").quickOrder == "2,3,1,4", "module copy reset the local quick actions order")

local skinProfiles, skinActive = { Default = { look = "gold" } }, "Default"
local skin = { addonName = "MSUF_Suite_Skin", Defaults = { look = "default" } }
skin.Database = {
    GetActiveProfileName = function() return skinActive end,
    GetHistoryEpoch = function() return 0 end,
    GetProfile = function(name) return skinProfiles[name] end,
    CreateProfile = function(name, copy)
        if skinProfiles[name] then return false, "exists" end
        skinProfiles[name] = copy and Suite.CopyValue(skinProfiles[skinActive]) or { look = "default" }
        return true, name
    end,
    SetProfile = function(name, profile)
        skinProfiles[name] = Suite.CopyValue(profile)
        return true, name
    end,
    SetActiveProfile = function(name)
        if not skinProfiles[name] then return false, "missing" end
        skinActive = name
        return true, name
    end,
    DeleteProfile = function(name) skinProfiles[name] = nil; return true end,
}
skin.ProfileIO = {
    ExportProfile = function()
        encodings[#encodings + 1] = { look = skinProfiles[skinActive].look }
        return "MSKIN1:" .. #encodings
    end,
    PrepareProfile = function(text)
        local profile = encodings[tonumber(type(text) == "string" and text:match("^MSKIN1:(%d+)$"))]
        if not profile or type(profile.look) ~= "string" then return nil, "bad skin" end
        return Suite.CopyValue(profile)
    end,
}
MapkoSkin = skin
local addonEnabled = Suite.Client.AddOnEnabled
Suite.Client.AddOnEnabled = function() return true end
encodings[#encodings + 1] = {
    look = "modern",
    icons = { microMenu = { layoutPoint = "BOTTOM", layoutX = 900, scale = 0.7,
        spacing = 5, padding = 5, buttonSize = 30, iconSize = 22 } },
    windowControls = { positions = { CharacterFrame = { x = 1000 } } },
}
local modernSkin = "MSKIN1:" .. #encodings
do
    local name = "Existing Frames Only"
    local previousFrames, previousModules, previousSkin = MSUF_ActiveProfile, DB.GetActiveProfileName(), skinActive
    local previousSuiteDB = Suite.DB
    MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile = {}, name
    skinProfiles[name] = { look = "kept" }
    assert(not DB.HasProfile(name))
    local ok, reason = P.InstallSuiteFactory(name, raid, modernSkin, nil, function()
        assert(DB.GetActiveProfileName() == name and skinActive == name and skinProfiles[name].look == "modern")
        return false, "injected frames-only rollback"
    end)
    assert(ok == false and reason == "injected frames-only rollback" and not DB.HasProfile(name)
        and DB.GetActiveProfileName() == previousModules and Suite.DB == previousSuiteDB
        and skinActive == previousSkin and skinProfiles[name].look == "kept" and MSUF_ActiveProfile == name,
        "failed install over frames without a Suite profile left partial Suite or Skin state")
    MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile, skinProfiles[name] = nil, previousFrames, nil
end
local beforeModernFrames = frameImports
assert(P.InstallSuiteFactory("Default", DB.GetProfile("Raid"), modernSkin))
assert(frameImports == beforeModernFrames and MSUF_ActiveProfile == "ModuleCopy"
    and skinProfiles.Default.look == "modern", "Modern import changed MSUF frames or missed Skin")
local meter = DB.GetProfile("Raid").suite.modules.damageMeter
local meterLeft = math.min(meter.w1X - meter.w1Width, meter.w2X - meter.w2Width)
local menuX = meterLeft - 2
assert(skinProfiles.Default.icons.microMenu.layoutPoint == "BOTTOMRIGHT"
    and skinProfiles.Default.icons.microMenu.layoutX == menuX
    and skinProfiles.Default.icons.microMenu.layoutY == 0
    and skinProfiles.Default.icons.microMenu.scale == 0.7
    and not next(skinProfiles.Default.windowControls.positions),
    "Modern Skin menu is not beside the Damage Meter")
Suite.RootDB.installation = { status = "complete", profile = "suite" }
skinProfiles.Default.icons.microMenu.layoutPoint = "BOTTOMLEFT"
skinProfiles.Default.icons.microMenu.layoutRelativePoint = "BOTTOMLEFT"
skinProfiles.Default.icons.microMenu.layoutX = 18
skinProfiles.Default.icons.microMenu.layoutY = 18
Suite.Client.AddOnEnabled = addonEnabled
assert(P.SyncActive("Default") and skinActive == "Default")
assert(skinProfiles.Default.icons.microMenu.layoutPoint == "BOTTOMRIGHT"
    and skinProfiles.Default.icons.microMenu.layoutX == menuX
    and skinProfiles.Default.icons.microMenu.layoutY == 0
    and Suite.RootDB.installation.frameProfileName == "Default"
    and Suite.RootDB.installation.modernMeterMenuRevision == 2,
    "previous Modern installs were not moved beside the Damage Meter")
Suite.RootDB.installation.modernMeterMenuRevision = 1
skinProfiles.Default.icons.microMenu.layoutX = meterLeft - 12
skinProfiles.Default.icons.microMenu.layoutY = 18
assert(P.SyncActive("Default")
    and skinProfiles.Default.icons.microMenu.layoutX == menuX
    and skinProfiles.Default.icons.microMenu.layoutY == 0
    and Suite.RootDB.installation.modernMeterMenuRevision == 2,
    "previous meter-gap correction was not updated to the supplied profile position")
assert(P.SyncActive("ModuleCopy") and skinActive == "ModuleCopy")
skinProfiles.ModuleCopy.icons = { microMenu = {
    positionPreset = "custom", layoutPoint = "BOTTOMLEFT", layoutRelativePoint = "BOTTOMLEFT",
    layoutX = 18, layoutY = 18,
} }
Suite.RootDB.installation.modernMeterMenuRevision = 1
assert(P.SyncActive("ModuleCopy") and skinActive == "ModuleCopy"
    and skinProfiles.ModuleCopy.icons.microMenu.layoutPoint == "BOTTOMLEFT",
    "unrelated MSUF profile had its micro menu moved by the Modern repair")
Suite.RootDB.installation.modernMeterMenuRevision = 2
skinProfiles.ModuleCopy.look = "silver"
local fullSkin = assert(P.Export())
assert(fullSkin:match("^MSUFS3:MSUF3:frames\nMSUFM1:MSUF3:%d+\nMSKIN1:%d+$"),
    "full Suite export omitted skinning")
local beforeSkinImport = frameImports
assert(not P.Import("BadSkin", fullSkin:gsub("MSKIN1:%d+$", "MSKIN1:99999"))
    and frameImports == beforeSkinImport and not DB.GetProfile("BadSkin")
    and not MSUF_GlobalDB.profiles.BadSkin, "invalid skin payload mutated profiles")
skinProfiles.SkinCollision = { look = "old" }
assert(not P.Import("SkinCollision", fullSkin)
    and not DB.GetProfile("SkinCollision") and not MSUF_GlobalDB.profiles.SkinCollision
    and skinProfiles.SkinCollision.look == "old", "skin name collision was not rejected before mutation")
local skinOnly = assert(P.ExportModule("skin"))
skinProfiles.ModuleCopy.look = "blue"
assert(P.ImportModule(skinOnly) and skinProfiles.ModuleCopy.look == "silver",
    "single skin import did not restore its profile")
assert(P.Import("SkinBundle", fullSkin) and P.Active() == "SkinBundle"
    and skinActive == "SkinBundle" and skinProfiles.SkinBundle.look == "silver",
    "full Suite import did not activate skinning with the unified profile")
assert(P.ImportModuleIntoNew("SkinOnly", skinOnly) and P.Active() == "SkinOnly"
    and skinActive == "SkinOnly" and skinProfiles.SkinOnly.look == "silver",
    "skin-only import into a new profile failed")
MSUF_GlobalDB.profiles.SwitchOnly = {}
MSUF_ActiveProfile = "SwitchOnly"
assert(P.SyncActive("SwitchOnly") and P.Active() == "SwitchOnly"
    and skinActive == "SwitchOnly", "MSUF profile selection did not sync both Suite databases")
assert(P.OnLifecycle("create", "Fresh") and DB.GetProfile("Fresh")
    and skinProfiles.Fresh and skinProfiles.Fresh.look == "default",
    "MSUF profile creation did not create fresh Suite settings")
Suite.Suite.Normalize(DB.GetProfile("Fresh"))
DB.GetProfile("Fresh").suite.modules.minimap.enabled = true
skinProfiles.Fresh.look = "red"
assert(P.OnLifecycle("reset", "Fresh") and DB.GetProfile("Fresh").suite.modules.minimap.enabled
    and skinProfiles.Fresh.look == "default", "MSUF profile reset did not reset Suite settings")
assert(P.OnLifecycle("copy", "SkinBundle", "Clone")
    and DB.GetProfile("Clone") ~= DB.GetProfile("SkinBundle")
    and skinProfiles.Clone.look == skinProfiles.SkinBundle.look,
    "MSUF profile copy did not copy the matching Suite and skin profiles")
-- An MSUF profile saved before the Suite was installed has no Suite twin.
-- Its copy must still succeed: the Suite part starts from the factory and the
-- skin profile is copied as for any other profile.
MSUF_GlobalDB.profiles.PreSuite = {}
skinProfiles.PreSuite = { look = "violet" }
assert(not DB.GetProfile("PreSuite"), "fixture: the old MSUF profile has no Suite profile")
local preSuiteOk, preSuiteWhy = P.OnLifecycle("copy", "PreSuite", "PreSuiteCopy")
assert(preSuiteOk and DB.GetProfile("PreSuiteCopy") and DB.GetProfile("PreSuiteCopy").suite.schema == 1
    and skinProfiles.PreSuiteCopy and skinProfiles.PreSuiteCopy.look == "violet",
    "copying an MSUF profile without a Suite profile aborted the copy: " .. tostring(preSuiteWhy))
MSUF_GlobalDB.profiles.PreSuite = nil
assert(DB.Activate("Clone") and skin.Database.SetActiveProfile("Clone"))
local receipt = Suite.RootDB.installation
Suite.RootDB.installation = { status = "complete", profile = "suite", frameProfileName = "Clone" }
do
    local original, look = DB.GetProfile("Clone"), skinProfiles.Clone.look
    for _, action in ipairs({ "reset", "rename" }) do
        local writes = action == "reset" and { "SetProfile", "SetActiveProfile" } or { "SetProfile", "SetActiveProfile", "DeleteProfile" }
        for _, key in ipairs(writes) do
            local method = skin.Database[key]
            skin.Database[key] = function(name, ...)
                if key == "DeleteProfile" and name == "Clone" or key ~= "DeleteProfile" and (action == "reset" or name == "Blocked") then
                    return false, "injected skin refusal"
                end
                return method(name, ...)
            end
            local ok, why = P.OnLifecycle(action, "Clone", "Blocked")
            skin.Database[key] = method
            assert(not ok and why == "injected skin refusal" and DB.GetProfile("Clone") == original
                and skinProfiles.Clone.look == look and not DB.HasProfile("Blocked") and not skinProfiles.Blocked
                and skinActive == "Clone" and DB.GetActiveProfileName() == "Clone"
                and Suite.RootDB.installation.frameProfileName == "Clone", action .. " committed after " .. key .. " failed")
        end
    end
    local activate = DB.Activate
    DB.Activate = function() return false, "refused reset" end
    local ok, why = P.OnLifecycle("reset", "Clone")
    DB.Activate = activate
    assert(not ok and why == "refused reset" and DB.GetProfile("Clone") == original and skinProfiles.Clone.look == look,
        "failed Suite activation left the skin or Suite at factory settings")
end
assert(P.OnLifecycle("rename", "Clone", "Renamed")
    and DB.GetProfile("Renamed") and not DB.GetProfile("Clone")
    and DB.GetActiveProfileName() == "Renamed"
    and skinProfiles.Renamed and not skinProfiles.Clone and skinActive == "Renamed",
    "MSUF profile rename left Suite settings under the old name")
-- The one-time repairs match the installation by profile name: the receipt follows the rename.
assert(Suite.RootDB.installation.frameProfileName == "Renamed", "a renamed profile lost its installation receipt")
Suite.RootDB.installation = receipt
do
    local before = MSUF_ActiveProfile
    MSUF_ActiveProfile, MSUF_GlobalDB.profiles.PreSuiteReset = "PreSuiteReset", {}
    assert(P.OnLifecycle("reset", "PreSuiteReset") and DB.HasProfile("PreSuiteReset")
        and skinProfiles.PreSuiteReset.look == "default", "reset left an active pre-Suite profile without a fresh Suite twin")
    MSUF_ActiveProfile, MSUF_GlobalDB.profiles.PreSuiteReset = before, nil
    assert(P.OnLifecycle("delete", "PreSuiteReset"))
    local parked = Suite.RootDB.recoveryPackedProfiles
    Suite.RootDB.recoveryPackedProfiles = { Parked = "opaque" }
    assert(P.OnLifecycle("rename", "Parked", "Moved") and not DB.HasProfile("Parked")
        and Suite.RootDB.recoveryPackedProfiles.Moved == "opaque", "rename left a parked profile behind")
    Suite.RootDB.recoveryPackedProfiles = parked
end
assert(P.SyncActive("SwitchOnly") and P.OnLifecycle("delete", "Renamed")
    and not DB.GetProfile("Renamed") and not skinProfiles.Renamed,
    "MSUF profile delete left orphan Suite settings")

-- One-time migrations never run again on a copy: export -> import -> export
-- is lossless, also for values that an older build would still migrate.
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Same(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local function Encoded(text) return encodings[tonumber(text:match("(%d+)$"))] end
local S = Suite.Suite
do
    for _, look in ipairs({ 1, 3 }) do
        local profile = { suite = { schema = 1, revision = 13, modules = { nameplates = {
            look = look, enemyTextOutline = 1, enemyNeutralColor = "e5bd45", enemyTrivialColor = "777777",
            enemyNeutralEnabled = false, enemyThreatWarningColor = "123456",
        } } } }
        S.Normalize(profile)
        local plates = profile.suite.modules.nameplates
        assert(plates.enemyTextOutline == (look == 1 and 4 or 1)
            and plates.enemyNeutralColor == (look == 1 and "e5db00" or "e5bd45")
            and plates.enemyTrivialColor == (look == 1 and "be301d" or "777777")
            and plates.enemyNeutralEnabled == (look == 1)
            and plates.enemyThreatWarningColor == "123456", "Jundies migration overwrote custom choices or missed old defaults")
        plates.enemyTextOutline = 1
        S.Normalize(profile)
        assert(plates.enemyTextOutline == 1, "Jundies palette migration was not one-time")
    end
end
for _, case in ipairs({
    { look = 3, mode = 1, expected = 2 },
    { look = 1, mode = 3, expected = 3 },
    { look = 2, mode = 1, expected = 1 },
}) do
    local profile = { suite = { schema = 1, revision = 12, modules = { nameplates = {
        look = case.look, enemyCastEnabled = case.mode, enemyCastSkin = true, enemyCastDisplay = 2,
    } } } }
    S.Normalize(profile)
    assert(profile.suite.modules.nameplates.enemyCastEnabled == case.expected,
        "legacy castbar visibility migration ignored Hide or Blizzard settings")
    profile.suite.modules.nameplates.enemyCastEnabled = 1
    S.Normalize(profile)
    assert(profile.suite.modules.nameplates.enemyCastEnabled == 1, "castbar repair repeated after later user choice")
end
for _, case in ipairs({ { 1, 35, 100 }, { 3, 35, 35 }, { 1, 80, 80 } }) do
    local profile = { suite = { schema = 1, revision = 14, modules = { nameplates = {
        look = case[1], enemyCastFillAlpha = case[2],
    } } } }
    S.Normalize(profile)
    assert(profile.suite.modules.nameplates.enemyCastFillAlpha == case[3], "native cast opacity migration lost custom values")
    profile.suite.modules.nameplates.enemyCastFillAlpha = 35
    S.Normalize(profile)
    assert(profile.suite.modules.nameplates.enemyCastFillAlpha == 35, "native cast opacity migration repeated")
end
for _, case in ipairs({
    { true, 3, 3 }, { false, 3, 4 }, { false, 2, 2 }, { false, 1, 1 },
}) do
    local profile = { suite = { schema = 1, revision = 15, modules = { nameplates = {
        friendlyGroupOnly = case[1], friendlyNamesOnly = case[2],
    } } } }
    S.Normalize(profile)
    local plates = profile.suite.modules.nameplates
    assert(plates.friendlyNamesOnly == case[3] and plates.friendlyGroupOnly == nil,
        "friendly player display migration changed the old visible mode")
    S.Normalize(profile)
    assert(plates.friendlyNamesOnly == case[3], "friendly player display migration repeated")
end
local oldJundies = { suite = { schema = 1, revision = 10,
    modules = { nameplates = { look = 1, nativeStyle = 2, nativeSize = 2,
        enemyEliteMarker = true, enemyQuestMarker = true } } } }
local customSmall = { suite = { schema = 1, revision = 10,
    modules = { nameplates = { look = 3, nativeStyle = 2, nativeSize = 2,
        enemyEliteMarker = true, enemyQuestMarker = true } } } }
S.Normalize(oldJundies)
S.Normalize(customSmall)
assert(oldJundies.suite.modules.nameplates.nativeSize == 3
    and customSmall.suite.modules.nameplates.nativeSize == 2
    and oldJundies.suite.revision == S.MigrationRevision,
    "Jundies size migration changed a custom Small plate or skipped the old preset")
assert(not oldJundies.suite.modules.nameplates.enemyEliteMarker
    and oldJundies.suite.modules.nameplates.enemyQuestMarker
    and customSmall.suite.modules.nameplates.enemyEliteMarker
    and customSmall.suite.modules.nameplates.enemyQuestMarker,
    "Jundies marker migration must remove old factory glyphs and preserve custom settings")
oldJundies.suite.modules.nameplates.enemyEliteMarker = true
S.Normalize(oldJundies)
assert(oldJundies.suite.modules.nameplates.enemyEliteMarker,
    "completed marker migration must not override later choices")
local live = Suite.DB.suite.modules
live.chat.look, live.damageMeter.look, live.dataTexts.look, live.xpBar.look = 2, 2, 2, 2
live.xpBar.point, live.xpBar.x, live.xpBar.y = 8, 0, 148
live.xpBar.width, live.xpBar.height, live.xpBar.scale = 450, 24, 125
live.durabilityAlert.x, live.durabilityAlert.width = -34, 320
live.durabilityAlert.height, live.durabilityAlert.scale = 72, 110
live.battleRes.y, live.battleRes.width = 96, 210
live.battleRes.height, live.battleRes.scale = 60, 120
live.skyriding.x, live.skyriding.width = 32, 390
live.skyriding.barHeight, live.skyriding.scale = 14, 115
live.objectives.titleSize, live.objectives.sectionSize = 16, 16
live.objectives.colorStyle, live.objectives.backgroundOpacity = 1, 82
live.announcements.subtitleSize = 15
-- Character-bound settings never leave the client.
live.loadoutReminder.expectedCharacterGUID, live.loadoutReminder.expectedConfigID = "Player-1-0001", 123
live.loadoutReminder.expectedLootSpecID, live.groupFinderDoubleClick.note = 62, "Alt of Mapko"
live.groupFinderDoubleClick.noteName1, live.groupFinderDoubleClick.noteName2 = "Tank", "Healer"
live.groupFinderDoubleClick.note2, live.groupFinderDoubleClick.note3, live.groupFinderDoubleClick.noteName3 = "Can heal", "Can DPS", "Damage"
local localEdge = [[Interface\AddOns\My Art\Textures\Borders\Blue Dragon Border 256x32.tga]]
live.playerAuras.borderTexture = localEdge
live.cooldownManager.globalBorderTexture, live.cooldownManager.assistIconBorderTexture = localEdge, localEdge
live.cooldownManager[Suite.CDM.KEYS.c1.borderTexture] = localEdge
local firstExport = assert(IO.ExportProfile())
do
    local exported = Encoded(firstExport).profile.suite.modules
    assert(exported.loadoutReminder.expectedCharacterGUID == "" and exported.loadoutReminder.expectedConfigID == 0
        and exported.loadoutReminder.expectedLootSpecID == 0 and exported.groupFinderDoubleClick.note == "",
        "a profile export carried character-bound settings")
    local module = Encoded(assert(IO.ExportModule("groupFinderDoubleClick"))).settings
    for _, key in ipairs({ "noteName1", "noteName2", "noteName3", "note2", "note3" }) do
        assert(module[key] == "" and exported.groupFinderDoubleClick[key] == "", "personal template leaked: " .. key)
    end
    assert(module.note == "" and live.groupFinderDoubleClick.note == "Alt of Mapko",
        "a module export carried the note or the export cleared the live profile")
    assert(live.loadoutReminder.expectedCharacterGUID == "Player-1-0001", "the export cleared the live profile")
    local shared = { suite = { schema = 1, modules = { loadoutReminder = { expectedCharacterGUID = "Player-2-0002",
        expectedConfigID = 7 }, groupFinderDoubleClick = { note = "someone else" } } } }
    local imported = assert(IO.PrepareTable(shared, true)).suite.modules
    assert(imported.loadoutReminder.expectedCharacterGUID == "" and imported.loadoutReminder.expectedConfigID == 0
        and imported.groupFinderDoubleClick.note == "", "a shared import took character-bound settings")
    -- The player may choose to put them into an export: each module's own
    -- choice (off by default) or the caller's explicit choice. The string then
    -- marks those modules, and a shared import keeps them only from a marked
    -- module. The choice itself never travels.
    assert(live.loadoutReminder.exportSavedSelection == false and live.groupFinderDoubleClick.exportNote == false,
        "character-bound settings are exported by default")
    live.loadoutReminder.exportSavedSelection = true
    local chosen = assert(IO.ExportProfile())
    local envelope = Encoded(chosen)
    exported = envelope.profile.suite.modules
    assert(exported.loadoutReminder.expectedCharacterGUID == "Player-1-0001"
        and exported.loadoutReminder.expectedConfigID == 123 and exported.loadoutReminder.expectedLootSpecID == 62
        and exported.loadoutReminder.exportSavedSelection == false and exported.groupFinderDoubleClick.note == ""
        and envelope.characterBound and envelope.characterBound.loadoutReminder == true
        and not envelope.characterBound.groupFinderDoubleClick,
        "the loadout reminder's export choice did not keep exactly its saved selection")
    imported = assert(IO.PrepareProfile(chosen)).suite.modules
    assert(imported.loadoutReminder.expectedCharacterGUID == "Player-1-0001"
        and imported.loadoutReminder.expectedConfigID == 123 and imported.loadoutReminder.exportSavedSelection == false
        and imported.groupFinderDoubleClick.note == "", "a deliberately exported selection did not arrive")
    live.loadoutReminder.exportSavedSelection = false
    local all = Encoded(assert(IO.ExportProfile(nil, { characterBound = true })))
    assert(all.profile.suite.modules.loadoutReminder.expectedConfigID == 123
        and all.profile.suite.modules.groupFinderDoubleClick.note == "Alt of Mapko"
        and all.characterBound.loadoutReminder and all.characterBound.groupFinderDoubleClick,
        "the caller's explicit export choice did not keep every character-bound setting")
    live.groupFinderDoubleClick.exportNote = true
    local noteText = assert(IO.ExportModule("groupFinderDoubleClick"))
    local note = Encoded(noteText)
    assert(note.settings.note == "Alt of Mapko" and note.settings.exportNote == false and note.characterBound == true,
        "the group finder's export choice did not keep its note in a module export")
    local id, settings = IO.PrepareModuleProfile(noteText)
    assert(id == "groupFinderDoubleClick" and settings.note == "Alt of Mapko" and settings.exportNote == false,
        "a deliberately exported note did not arrive")
    for _, key in ipairs({ "noteName1", "noteName2", "noteName3", "note2", "note3" }) do
        assert(settings[key] == live.groupFinderDoubleClick[key], "requested template lost: " .. key)
    end
    note.characterBound = nil
    id, settings = IO.PrepareModuleProfile(noteText)
    assert(settings.note == "", "an unmarked module string kept its note")
    assert(settings.note3 == "" and settings.noteName2 == "", "unmarked module kept another template")
    -- A marker for a module without an export choice changes nothing.
    envelope.characterBound = { loadoutReminder = false, chat = true }
    imported = assert(IO.PrepareProfile(chosen)).suite.modules
    assert(imported.loadoutReminder.expectedCharacterGUID == "", "an unmarked selection arrived")
    live.groupFinderDoubleClick.exportNote = false
end
assert(DB.CreateFromProfile("RoundTrip", assert(IO.PrepareProfile(firstExport, false))))
local secondExport = assert(IO.ExportProfile("RoundTrip"))
assert(Same(Encoded(firstExport), Encoded(secondExport)), "export -> import -> export changed the profile")
local copied = DB.GetProfile("RoundTrip").suite
assert(copied.modules.playerAuras.borderTexture == localEdge
    and copied.modules.cooldownManager.globalBorderTexture == localEdge
    and copied.modules.cooldownManager.assistIconBorderTexture == localEdge
    and copied.modules.cooldownManager[Suite.CDM.KEYS.c1.borderTexture] == localEdge, "local border lost on profile transfer")
assert(copied.revision == S.MigrationRevision
    and copied.modules.chat.look == 2 and copied.modules.damageMeter.look == 2
    and copied.modules.dataTexts.look == 2 and copied.modules.xpBar.look == 2
    and copied.modules.xpBar.point == 8 and copied.modules.xpBar.y == 148
    and copied.modules.xpBar.width == 450 and copied.modules.xpBar.height == 24
    and copied.modules.xpBar.scale == 125
    and copied.modules.durabilityAlert.x == -34 and copied.modules.durabilityAlert.width == 320
    and copied.modules.durabilityAlert.height == 72 and copied.modules.durabilityAlert.scale == 110
    and copied.modules.battleRes.y == 96 and copied.modules.battleRes.width == 210
    and copied.modules.battleRes.height == 60 and copied.modules.battleRes.scale == 120
    and copied.modules.skyriding.x == 32 and copied.modules.skyriding.width == 390
    and copied.modules.skyriding.barHeight == 14 and copied.modules.skyriding.scale == 115
    and copied.modules.objectives.titleSize == 16 and copied.modules.objectives.sectionSize == 16
    and copied.modules.objectives.backgroundOpacity == 82
    and copied.modules.announcements.subtitleSize == 15,
    "a copied profile ran one-time migrations again")
local saved = assert(IO.PrepareTable(Suite.DB, false))
assert(Same(saved.suite.modules, live), "Save As copy ran one-time migrations again")
local chatModule = assert(IO.ExportModule("chat"))
live.chat.look = 1
assert(P.ImportModule(chatModule) and live.chat.look == 2, "module import ran one-time migrations again")
-- Strings from older builds still migrate exactly once: without any state
-- (all steps) or with the per-step flags they were saved with.
encodings[#encodings + 1] = { addon = "MSUF_Suite", format = 1, profile = { suite = { schema = 1, modules = {
    chat = { look = 2, panelColor = "14181b" }, objectives = { titleSize = 16 },
} } } }
local legacyText = IO.prefix .. "MSUF3:" .. #encodings
local legacy = assert(IO.PrepareProfile(legacyText, false))
assert(legacy.suite.revision == S.MigrationRevision and legacy.suite.modules.chat.look == 3
    and legacy.suite.modules.objectives.titleSize == 18, "an old profile string was not migrated")
assert(DB.CreateFromProfile("LegacyOnce", legacy))
local legacyAgain = assert(IO.PrepareProfile(assert(IO.ExportProfile("LegacyOnce")), false))
assert(legacyAgain.suite.modules.chat.look == 3 and legacyAgain.suite.modules.objectives.titleSize == 18,
    "an imported old profile migrated twice")
encodings[#encodings + 1] = { addon = "MSUF_Suite", format = 1, profile = { suite = {
    schema = 1, lookPresetRevision = 1, modules = { chat = { look = 3 }, objectives = { titleSize = 16 } },
} } }
local flagged = assert(IO.PrepareProfile(IO.prefix .. "MSUF3:" .. #encodings, false))
assert(flagged.suite.modules.chat.look == 3 and flagged.suite.modules.objectives.titleSize == 18
    and flagged.suite.lookPresetRevision == nil and flagged.suite.revision == S.MigrationRevision,
    "per-step flags of an older string were not honored")
-- Forever-only steps do not re-enable modules on a copy either.
Suite.Client.isForever = true
live.actionbars.enabled, live.objectives.enabled, live.announcements.enabled = false, false, false
local foreverCopy = assert(IO.PrepareTable(Suite.DB, false)).suite.modules
Suite.Client.isForever = false
assert(not foreverCopy.actionbars.enabled and not foreverCopy.objectives.enabled
    and not foreverCopy.announcements.enabled, "a Forever copy switched modules back on")

-- A host without MSUF's codec exports nothing.
local encodeCompact = MSUF_EncodeCompactTable
MSUF_EncodeCompactTable = nil
assert(not P.Export())
MSUF_EncodeCompactTable = encodeCompact
assert(not DB.Delete("SwitchOnly") and DB.GetProfile("SwitchOnly"), "the active profile was deleted")
encodings[#encodings + 1] = {
    look = "forever",
    icons = { microMenu = {
        layoutPoint = "BOTTOMLEFT", layoutRelativePoint = "BOTTOMLEFT",
        layoutX = 1791, layoutY = 20, positionPreset = "custom",
    } },
    windowControls = { positions = { CharacterFrame = { x = 333 } } },
}
local foreverSkin = "MSKIN1:" .. #encodings
assert(P.InstallFactory("ForeverFactorySkin", "MSUF3:frames", DB.GetProfile("Raid"), foreverSkin))
local factoryMenu = skinProfiles.ForeverFactorySkin.icons.microMenu
assert(factoryMenu.layoutPoint == "BOTTOMLEFT" and factoryMenu.layoutRelativePoint == "BOTTOMLEFT"
    and factoryMenu.layoutX == 1791 and factoryMenu.layoutY == 20
    and not next(skinProfiles.ForeverFactorySkin.windowControls.positions),
    "Forever installer overwrote the supplied Skin menu position")
skin.Theme = { StyleProfile = function(profile, look)
    if look ~= "midnight" then return false end
    profile.look = look
    local menu = profile.icons and profile.icons.microMenu
    if menu then menu.spacing, menu.padding, menu.buttonSize, menu.iconSize = 1, 6, 24, 20 end
    return true
end }
local beforeClassicFrames = frameImports
assert(P.InstallFactory("ClassicFactorySkin", "MSUF3:frames", DB.GetProfile("Raid"),
    modernSkin, "midnight"))
local classicMenu = skinProfiles.ClassicFactorySkin.icons.microMenu
assert(frameImports == beforeClassicFrames + 1 and P.Active() == "ClassicFactorySkin"
    and skinProfiles.ClassicFactorySkin.look == "midnight"
    and classicMenu.layoutPoint == "BOTTOMRIGHT" and classicMenu.layoutX == menuX
    and classicMenu.layoutY == 0
    and not next(skinProfiles.ClassicFactorySkin.windowControls.positions),
    "Classic installer did not import MSUF frames and stage its blue Skin look")
-- Setup never assigns a shared profile to the next character. Only a
-- still-owned preference left by an older Suite is retired.
local newCharacterDefault, defaultWrites = nil, 0
MSUF_GetDefaultProfileForNewCharacters = function() return newCharacterDefault end
MSUF_SetDefaultProfileForNewCharacters = function(name)
    assert(name == nil, "Suite assigned another account-wide default")
    newCharacterDefault, defaultWrites = name, defaultWrites + 1
    return true
end
MSUF_ProfileWasUnboundAtLogin = true
MSUF_SwitchProfile("Default")
Suite.RootDB.installation = { status = "complete", profile = "suite", frameProfileName = "Raid" }
assert(not P.EnsureNewCharacterProfile() and newCharacterDefault == nil
    and MSUF_ActiveProfile == "Default" and defaultWrites == 0,
    "Suite imposed the installed profile on a new character")
newCharacterDefault = "Raid"
Suite.RootDB.installation.newCharacterProfileOwned = true
assert(P.EnsureNewCharacterProfile() and newCharacterDefault == nil
    and MSUF_ActiveProfile == "Default" and defaultWrites == 1,
    "Suite did not retire its old preference without switching the character")
assert(Suite.RootDB.installation.newCharacterProfileOwned == nil)
newCharacterDefault = "Shared"
Suite.RootDB.installation.newCharacterProfileOwned = true
assert(P.EnsureNewCharacterProfile() and newCharacterDefault == "Shared" and defaultWrites == 1,
    "a changed user preference was cleared")
assert(not P.EnsureNewCharacterProfile() and defaultWrites == 1, "migration repeated")
Suite.Client.isMainline = true
Suite.DB.suite.modules.cooldownManager = { enabled = true }
MSUF_DB = { bars = { classPowerAnchorToCooldown = false, classPowerOffsetY = 280 },
    player = { powerBarDetached = true, detachedPowerBarAnchorToClassPower = true } }
local resourceRefresh = 0
MSUF_ClassPower_Apply = function() resourceRefresh = resourceRefresh + 1 end
Suite.RootDB.installation = { status = "complete", profile = "suite" }
assert(P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerAnchorToCooldown
    and MSUF_DB.bars.classPowerCooldownTopAnchor and MSUF_DB.bars.classPowerOffsetY == 0
    and MSUF_DB.player.detachedPowerBarAnchorToClassPower
    and resourceRefresh == 1 and Suite.RootDB.installation.resourceStackRevision == 1,
    "old Modern setup did not attach the resource stack above Essential")
MSUF_DB.bars.classPowerOffsetY = 12
assert(not P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerOffsetY == 12,
    "a later personal resource offset was overwritten")
assert(P.EnsureRetailResourceStack(true) and MSUF_DB.bars.classPowerOffsetY == 0,
    "rerunning Modern did not restore its resource defaults")
MSUF_DB = { bars = { classPowerOffsetY = -41 }, player = {} }
Suite.RootDB.installation = { status = "complete", profile = "forever" }
assert(P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerAnchorToCooldown
    and MSUF_DB.player.powerBarDetached and MSUF_DB.player.detachedPowerBarAnchorToClassPower,
    "old Retail Forever did not receive the CDM resource stack")
Suite.Client.isForever = true
MSUF_DB = { bars = { classPowerOffsetY = -41 }, player = {} }
Suite.RootDB.installation = { status = "complete", profile = "forever" }
assert(not P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerAnchorToCooldown == nil,
    "actual Forever client received a Retail-only resource migration")
Suite.Client.isForever = false
-- A named receipt must not alter or spend the migration on another active profile.
do
    local prevActive = P.Active()
    MSUF_DB = { bars = { classPowerAnchorToCooldown = false, classPowerOffsetY = 137 },
        player = { powerBarDetached = true, detachedPowerBarAnchorToClassPower = true } }
    Suite.RootDB.installation = { status = "complete", profile = "suite", frameProfileName = "OtherProfile" }
    assert(not P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerOffsetY == 137
        and Suite.RootDB.installation.resourceStackRevision == nil,
        "a named receipt modified or consumed the resource stack repair on another active profile")
    Suite.RootDB.installation.frameProfileName = prevActive
    assert(P.EnsureRetailResourceStack(false) and MSUF_DB.bars.classPowerOffsetY == 0
        and Suite.RootDB.installation.resourceStackRevision == 1,
        "activating the receipt's own profile did not run the pending resource stack repair once")
end
-- The profile switch also prepares imported speech with the real codec.
Suite.CDM = { DEFAULTS_VERSION = 3, FRAME_ANCHORS = { [14] = "player" }, Codec = Suite.CDM.Codec }
do
    local previous = MSUF_ActiveProfile
    assert(MSUF_SwitchProfile(DB.GetActiveProfileName()))
    local name = assert(P.Active())
    local receipt = { status = "complete", profile = "forever", frameProfileName = "OtherProfile" }
    local config = { enabled = true, ext_anchor = 3, def_x = 137, specPositions = false, defaultsVersion = 0 }
    Suite.RootDB.installation = receipt
    Suite.DB.suite.modules.cooldownManager = config
    for _, y in ipairs({ -380, -100 }) do
        config.ext_y = y
        assert(not P.EnsureRetailForeverCooldownLayout() and receipt.foreverAnchorRevision == nil
            and config.ext_y == y and config.def_x == 137 and config.defaultsVersion == 0,
            "a different profile took or consumed the named Forever layout repair")
    end
    receipt.frameProfileName, config.ext_y = name, -380
    assert(P.EnsureRetailForeverCooldownLayout() and receipt.foreverAnchorRevision == 1
        and config.def_x == 0 and config.specPositions == false, "owner did not receive its repair")
    config.ext_anchor, config.ext_y = 3, -380
    assert(not P.EnsureRetailForeverCooldownLayout() and config.ext_y == -380, "repair ran twice")
    assert(MSUF_SwitchProfile(previous))
end
local foreverCooldowns = { enabled = true, ext_anchor = 3, ext_y = -380, defaultsVersion = 0 }
Suite.DB.suite.modules.cooldownManager = foreverCooldowns
Suite.RootDB.installation = { status = "complete", profile = "forever" }
assert(P.EnsureRetailForeverCooldownLayout() and foreverCooldowns.ext_anchor == 14
    and foreverCooldowns.ext_y == 0 and foreverCooldowns.def_anchor == 14
    and foreverCooldowns.captured == true and foreverCooldowns.defaultsVersion == 3,
    "old Retail Forever Potions did not move to Player")
foreverCooldowns.ext_anchor, foreverCooldowns.ext_y = 3, -100
Suite.RootDB.installation = { status = "complete", profile = "forever" }
assert(not P.EnsureRetailForeverCooldownLayout() and foreverCooldowns.ext_y == -100,
    "personal Forever Potions position was overwritten")
Suite.Client.isForever = true
foreverCooldowns.ext_y = -380
Suite.RootDB.installation = { status = "complete", profile = "forever" }
assert(not P.EnsureRetailForeverCooldownLayout() and foreverCooldowns.ext_anchor == 3,
    "actual Forever client received a Retail-only CDM anchor migration")
do
    local default = { suite = { schema = 1, revision = Suite.Suite.MigrationRevision,
        modules = { hudVisibility = { enabled = true } } } }
    Suite.Suite.Normalize(default)
    local newHUD = default.suite.modules.hudVisibility
    assert(not newHUD.cooldownManager and newHUD.actionBars and not newHUD.dataTexts,
        "enabling HUD visibility must leave the CDM and data texts at full opacity by default")
    newHUD.cooldownManager, newHUD.dataTexts = true, true
    Suite.Suite.Normalize(default)
    assert(newHUD.cooldownManager and newHUD.dataTexts, "normalization removed an explicit HUD dimming opt-in")
    local name = DB.GetActiveProfileName()
    local hud = Suite.DB.suite.modules.hudVisibility
    hud.enabled, hud.cooldownManager = true, true
    hud.mode, hud.opacity, hud.delay = 3, 25, 2
    hud.worldOnly, hud.onTaxi, hud.hover = true, false, true
    hud.actionBars, hud.dataTexts, hud.procAlerts = true, true, false
    local receipt = { status = "complete", profile = "preMidnight", frameProfileName = "other profile" }
    Suite.RootDB.installation = receipt
    assert(not P.EnsurePreMidnightCooldownVisibility() and hud.cooldownManager,
        "Pre-Midnight repair touched a different active profile")
    receipt.frameProfileName = name
    combat = true
    assert(not P.EnsurePreMidnightCooldownVisibility() and hud.cooldownManager
        and receipt.preMidnightCooldownVisibilityRevision == nil, "Pre-Midnight repair did not defer in combat")
    combat = false
    assert(P.EnsurePreMidnightCooldownVisibility() and not hud.cooldownManager,
        "old Pre-Midnight still dims the Cooldown Manager")
    assert(hud.enabled and hud.actionBars and hud.dataTexts and hud.opacity == 25 and hud.delay == 2,
        "Pre-Midnight repair changed other HUD behavior")
    hud.cooldownManager = true
    assert(not P.EnsurePreMidnightCooldownVisibility() and hud.cooldownManager,
        "a later CDM dimming opt-in was overwritten")
    receipt.preMidnightCooldownVisibilityRevision, hud.opacity = nil, 45
    assert(not P.EnsurePreMidnightCooldownVisibility() and hud.cooldownManager and hud.opacity == 45,
        "custom HUD dimming was overwritten")

    hud.opacity, hud.cooldownManager = 25, false
    receipt.frameProfileName = "other profile"
    assert(not P.EnsurePreMidnightDataTextVisibility() and hud.dataTexts,
        "data-text repair touched a different profile")
    receipt.frameProfileName = name
    combat = true
    assert(not P.EnsurePreMidnightDataTextVisibility() and hud.dataTexts
        and receipt.preMidnightDataTextVisibilityRevision == nil, "data-text repair did not defer in combat")
    combat = false
    assert(P.EnsurePreMidnightDataTextVisibility() and not hud.dataTexts,
        "Pre-Midnight still dims data texts after the CDM was already repaired")
    assert(hud.enabled and hud.actionBars and not hud.cooldownManager and hud.opacity == 25 and hud.delay == 2,
        "data-text repair changed another HUD scope")
    hud.dataTexts = true
    assert(not P.EnsurePreMidnightDataTextVisibility() and hud.dataTexts, "a later data-text dimming opt-in was overwritten")
    receipt.preMidnightDataTextVisibilityRevision, hud.opacity = nil, 45
    assert(not P.EnsurePreMidnightDataTextVisibility() and hud.dataTexts and hud.opacity == 45,
        "data-text repair overwrote custom HUD dimming")
end
do
    Suite.Client.isForever = false
    local source = Suite.DB.suite.modules.nameplates
    source.enemyLook, source.protectImport, source.enemyNameOffsetX = 3, false, 44
    source.neutralOutlineMode = 3
    source.friendlyNpcNativeHealthFillTexture = "Solid"
    local plateModule, plateBundle = assert(P.ExportModule("nameplates")), assert(P.Export())
    source.protectImport, source.enemyNameOffsetX = true, 17
    source.neutralOutlineMode, source.friendlyNpcNativeHealthFillTexture = 4, ""
    assert(P.Import("ProtectedNameplates", plateBundle))
    local copied = Suite.DB.suite.modules.nameplates
    assert(not copied.protectImport and copied.enemyNameOffsetX == 44 and copied ~= source,
        "legacy protection still replaced the incoming nameplate module")
    assert(copied.enemyLook == 3 and copied.neutralOutlineMode == 3 and copied.friendlyNpcNativeHealthFillTexture == "Solid",
        "full import lost the separate Nameplate Style settings")
    assert(P.ImportModule(plateModule) and Suite.DB.suite.modules.nameplates.enemyNameOffsetX == 44,
        "explicit nameplate import was blocked by full-profile protection")
    local incoming = Suite.DB.suite.modules.nameplates
    incoming.protectImport = true
    plateBundle = assert(P.Export())
    incoming.protectImport, incoming.enemyNameOffsetX = false, 5
    assert(P.Import("UnprotectedNameplates", plateBundle))
    assert(Suite.DB.suite.modules.nameplates.enemyNameOffsetX == 44,
        "incoming protection flag incorrectly preserved the old profile")
end
-- Authored installer layouts keep their Skin positions. Retail explicitly
-- disables the Forever screen reference; a palette override still applies.
do
    local referenceCalls = 0
    MSUF_SetCurrentProfileScreenReferenceHeight = function(height)
        referenceCalls = referenceCalls + 1
        assert(height == 1440)
        return true
    end
    Suite.ForeverFactoryScreenHeight = 1440
    local authored = { screenHeight = false, preserveSkinLayout = true }
    -- false must override the default even without a palette override.
    assert(P.InstallFactory("AuthoredRetailDefault", "MSUF3:frames", DB.GetProfile("Raid"),
        modernSkin, nil, nil, authored))
    assert(referenceCalls == 0 and skinProfiles.AuthoredRetailDefault.look == "modern"
        and skinProfiles.AuthoredRetailDefault.icons.microMenu.layoutX == 900
        and skinProfiles.AuthoredRetailDefault.windowControls.positions.CharacterFrame and skinProfiles.AuthoredRetailDefault.windowControls.positions.CharacterFrame.x == 1000,
        "default Retail inherited Forever scaling or lost its authored Skin")
    assert(P.InstallFactory("AuthoredRetail", "MSUF3:frames", DB.GetProfile("Raid"),
        modernSkin, "midnight", nil, authored))
    local installedSkin = skinProfiles.AuthoredRetail
    assert(referenceCalls == 0 and installedSkin.look == "midnight"
        and installedSkin.icons.microMenu.layoutPoint == "BOTTOM"
        and installedSkin.icons.microMenu.layoutX == 900
        and installedSkin.icons.microMenu.spacing == 5 and installedSkin.icons.microMenu.padding == 5
        and installedSkin.icons.microMenu.buttonSize == 30 and installedSkin.icons.microMenu.iconSize == 22
        and installedSkin.windowControls.positions.CharacterFrame and installedSkin.windowControls.positions.CharacterFrame.x == 1000,
        "authored Retail received the Forever screen reference or lost Skin positions")
    assert(P.InstallFactory("AuthoredForever", "MSUF3:frames", DB.GetProfile("Raid"),
        foreverSkin, "midnight", nil, { screenHeight = 1440, preserveSkinLayout = true }))
    assert(referenceCalls == 1 and skinProfiles.AuthoredForever.icons.microMenu.layoutX == 1791
        and skinProfiles.AuthoredForever.windowControls.positions.CharacterFrame and skinProfiles.AuthoredForever.windowControls.positions.CharacterFrame.x == 333,
        "recoloring Forever lost its screen reference or authored Skin positions")
    local enabled = Suite.Client.AddOnEnabled
    Suite.Client.AddOnEnabled = function() return true end
    local previousFrames, importsBefore = MSUF_ActiveProfile, frameImports
    assert(P.InstallSuiteFactory("AuthoredRetail", DB.GetProfile("Raid"), modernSkin,
        "midnight", nil, authored))
    assert(frameImports == importsBefore and MSUF_ActiveProfile == previousFrames
        and skinProfiles.AuthoredRetail.icons.microMenu.layoutX == 900
        and skinProfiles.AuthoredRetail.icons.microMenu.spacing == 5
        and skinProfiles.AuthoredRetail.icons.microMenu.padding == 5
        and skinProfiles.AuthoredRetail.icons.microMenu.buttonSize == 30
        and skinProfiles.AuthoredRetail.icons.microMenu.iconSize == 22
        and skinProfiles.AuthoredRetail.windowControls.positions.CharacterFrame and skinProfiles.AuthoredRetail.windowControls.positions.CharacterFrame.x == 1000,
        "keeping current frames repositioned the authored Skin or imported frames")
    local previous = DB.GetProfile("AuthoredRetail")
    assert(not P.InstallSuiteFactory("AuthoredRetail", DB.GetProfile("Raid"), foreverSkin,
        "midnight", function() return false, "refused" end, authored))
    assert(DB.GetProfile("AuthoredRetail") == previous
        and skinProfiles.AuthoredRetail.icons.microMenu.layoutX == 900
        and skinProfiles.AuthoredRetail.icons.microMenu.spacing == 5
        and skinProfiles.AuthoredRetail.icons.microMenu.padding == 5
        and skinProfiles.AuthoredRetail.icons.microMenu.buttonSize == 30
        and skinProfiles.AuthoredRetail.icons.microMenu.iconSize == 22
        and skinProfiles.AuthoredRetail.windowControls.positions.CharacterFrame and skinProfiles.AuthoredRetail.windowControls.positions.CharacterFrame.x == 1000,
        "a refused authored install did not restore Suite and Skin")
    Suite.Client.AddOnEnabled = enabled
    MSUF_SetCurrentProfileScreenReferenceHeight = nil
end
do
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local api = Suite.API.Profiles
    local beforeFrame, beforeSuite, beforeSkin = MSUF_ActiveProfile, Suite.DB, skinActive
    local full = assert(P.Export())
    local oldHostAPI = MSUF_HostAPI
    local beginCalls, prepareCalls, commitCalls = 0, 0, 0
    local oldFrameImports = frameImports
    local checkedProtection = { protectImport = true, enabled = false }
    local reentrant
    local function BeginHost(text, name)
        assert(text == "MSUF3:frames")
        beginCalls = beginCalls + 1
        return { completed = 0, total = 3, Step = function(job)
            if job.completed < 2 then
                assert(not Suite.suppressProfileSync and not MSUF_GlobalDB.profiles[name] and not DB.GetProfile(name))
                job.completed = job.completed + 1
                prepareCalls = prepareCalls + 1
                return false
            end
            assert(Suite.suppressProfileSync and not DB.GetProfile(name), "host published outside the Suite transaction")
            if reentrant then
                assert(reentrant:Step() == false, "a second job advanced during atomic publication")
                reentrant = nil
            end
            commitCalls = commitCalls + 1
            local ok, reason = MSUF_Profiles_ImportIntoNewProfile(name, text)
            if name == "Stepped Host Fault" then error("injected failure after Core publication") end
            return true, ok, reason
        end }
    end
    MSUF_HostAPI = { Profiles_BeginImport = BeginHost }
    local job = assert(api.BeginImport(full, "Stepped Bundle"))
    assert(job.completed == 0 and job.phase == "decode")
    local previousProgress, pendingSteps = 0, 0
    while job.completed < job.total - 1 do
        assert(job:Step() == false, "Suite job completed during preparation")
        pendingSteps = pendingSteps + 1
        assert(pendingSteps <= 5 and job.completed >= previousProgress)
        previousProgress = job.completed
        assert(MSUF_ActiveProfile == beforeFrame and Suite.DB == beforeSuite and skinActive == beforeSkin
            and not DB.GetProfile("Stepped Bundle") and not skinProfiles["Stepped Bundle"]
            and not MSUF_GlobalDB.profiles["Stepped Bundle"], "preparation wrote to a live profile")
    end
    assert(job.phase == "apply" and beginCalls == 1 and prepareCalls == 2 and commitCalls == 0)
    -- A legacy preference changed during preparation must not replace the imported module.
    beforeSuite.suite.modules.nameplates = checkedProtection
    reentrant = assert(api.BeginImport(assert(P.ExportModule("minimap"))))
    assert(not reentrant:Step())
    local done, ok, name = job:Step()
    assert(done and ok and name == "Stepped Bundle" and job.completed == job.total and commitCalls == 1)
    assert(Suite.DB.suite.modules.nameplates.protectImport ~= true)
    assert(MSUF_ActiveProfile == name and skinActive == name and frameImports == oldFrameImports + 1)
    assert(job:Step() and commitCalls == 1, "a completed job committed twice")

    local function StageJob(text, target)
        local pending = assert(api.BeginImport(text, target))
        for _ = 1, 6 do
            if pending.completed == pending.total - 1 then return pending end
            assert(not pending:Step())
        end
        error("job never reached commit")
    end

    local currentName, active = MSUF_ActiveProfile, Suite.DB
    job = StageJob(full, "Stepped Combat")
    Support.CombatStart(function(value) combat = value end, function()
        local ended, applied = job:Step()
        assert(ended and not applied)
    end)
    assert(not DB.GetProfile("Stepped Combat") and not MSUF_GlobalDB.profiles["Stepped Combat"] and Suite.DB == active)

    job = StageJob(full, "Stepped Name Conflict")
    local intruder = {}
    MSUF_GlobalDB.profiles["Stepped Name Conflict"] = intruder
    done, ok = job:Step()
    assert(done and not ok and MSUF_GlobalDB.profiles["Stepped Name Conflict"] == intruder
        and not DB.GetProfile("Stepped Name Conflict"), "a target that appeared during preparation was overwritten")

    job = StageJob(full, "Stepped Stale")
    assert(P.Activate(beforeFrame))
    done, ok = job:Step()
    assert(done and not ok and P.Active() == beforeFrame and not DB.GetProfile("Stepped Stale"))
    assert(P.Activate(currentName))

    local prior = DB.Activate
    job = StageJob(full, "Stepped Rollback")
    DB.Activate = function(target)
        if target == "Stepped Rollback" then return false, "injected activation refusal" end
        return prior(target)
    end
    done, ok = job:Step()
    DB.Activate = prior
    assert(done and not ok and P.Active() == currentName and skinActive == currentName and not Suite.suppressProfileSync
        and not DB.GetProfile("Stepped Rollback") and not skinProfiles["Stepped Rollback"]
        and not MSUF_GlobalDB.profiles["Stepped Rollback"], "stepped host commit was not rolled back")

    local reports = #reported
    job = StageJob(full, "Stepped Host Fault")
    done, ok = job:Step()
    assert(done and not ok and #reported == reports + 1 and not Suite.suppressProfileSync
        and not MSUF_GlobalDB.profiles["Stepped Host Fault"] and not DB.GetProfile("Stepped Host Fault")
        and P.Active() == currentName, "a raising host publication left the import or its suppression active")

    job = StageJob(full, "Stepped Provider Changed")
    local imports = frameImports
    MSUF_HostAPI.Profiles_BeginImport = nil
    done, ok = job:Step()
    assert(done and not ok and frameImports == imports and not DB.GetProfile("Stepped Provider Changed"),
        "a detached host provider could still publish")

    MSUF_HostAPI.Profiles_BeginImport = function() return nil, "injected host refusal" end
    job = assert(api.BeginImport(full, "Stepped Host Refused"))
    assert(not job:Step() and not job:Step())
    local why
    done, ok, why = job:Step()
    assert(done and not ok and why == "injected host refusal" and frameImports == imports,
        "a refusal from the optional host fell through to the old import")
    MSUF_HostAPI = oldHostAPI

    job = StageJob(full, "Stepped Legacy")
    assert(frameImports == imports)
    done, ok = job:Step()
    assert(done and ok and P.Active() == "Stepped Legacy" and frameImports == imports + 1)
    local moduleText = assert(P.ExportModule("minimap"))
    local current = Suite.DB.suite.modules.minimap
    local expected = current.enabled
    current.enabled = not expected
    job = assert(api.BeginImport(moduleText))
    assert(not job:Step() and current.enabled == not expected, "current module applied before the final step")
    done, ok = job:Step()
    assert(done and ok and Suite.DB.suite.modules.minimap.enabled == expected and frameImports == imports + 1)
    local exportFrames, importFrames = MSUF_Profiles_ExportSelectionToString, MSUF_Profiles_ImportIntoNewProfile
    local frameVersion, exports = "previous", 0
    MSUF_Profiles_ExportSelectionToString = function(kind)
        exports = exports + 1
        return exportFrames(kind) .. ":" .. frameVersion
    end
    MSUF_Profiles_ImportIntoNewProfile = function(target, text)
        assert(text == "MSUF3:frames:latest", "module-to-new kept an old frame snapshot")
        return importFrames(target, "MSUF3:frames")
    end
    job = StageJob(moduleText, "Stepped Module New")
    assert(exports == 0, "a module-to-new import exported its inherited frames before applying")
    Suite.Suite.ModuleState("minimap").quickOrder = "2,3,1"
    frameVersion = "latest"
    done, ok = job:Step()
    MSUF_Profiles_ExportSelectionToString, MSUF_Profiles_ImportIntoNewProfile = exportFrames, importFrames
    assert(done and ok and exports == 1 and P.Active() == "Stepped Module New" and frameImports == imports + 2)
    assert(Suite.Suite.ModuleState("minimap").quickOrder == "2,3,1", "staged import lost the latest partial quick actions order")

    local skinText = assert(P.ExportModule("skin"))
    local savedSkin = skinProfiles[skinActive]
    job = assert(api.BeginImport(skinText))
    assert(not job:Step() and skinProfiles[skinActive] == savedSkin)
    done, ok = job:Step()
    assert(done and ok and skinProfiles[skinActive] ~= savedSkin and frameImports == imports + 2)

    job = assert(api.BeginImport(skinText))
    assert(not job:Step())
    local replacement = Suite.CopyValue(skinProfiles[skinActive])
    skinProfiles[skinActive] = replacement
    done, ok = job:Step()
    assert(done and not ok and skinProfiles[skinActive] == replacement, "a stale Skin draft overwrote its replacement")

    local activeSkin = skinActive
    skinActive = beforeFrame
    job = assert(api.BeginImport(skinText))
    assert(not job:Step())
    replacement = Suite.CopyValue(skinProfiles[MSUF_ActiveProfile])
    skinProfiles[MSUF_ActiveProfile] = replacement
    done, ok = job:Step()
    assert(done and not ok and skinProfiles[MSUF_ActiveProfile] == replacement, "a stale draft replaced an inactive Skin target")
    skinActive = activeSkin

    local decoder = MSUF_TryDecodeCompactString
    local failures = #reported
    MSUF_TryDecodeCompactString = function() error("injected staged codec failure") end
    job = assert(api.BeginImport(moduleText))
    done, ok = job:Step()
    MSUF_TryDecodeCompactString = decoder
    assert(done == true and ok == false and #reported == failures + 1, "a raising phase did not return terminal false")
    local ended, success = job:Step()
    assert(ended == true and success == false and #reported == failures + 1, "a failed phase ran again")
end

print("Standalone profiles: synchronous and stepped unified profiles, nameplate protection, lifecycle and sanitization passed")

do
    local version = string.char(1)
    local live = {
        nameplateShowEnemies = "1", nameplateSize = "3", nameplateDebuffPadding = "5",
        nameplateStackingTypes = version .. "C", cameraDistanceMaxZoomFactor = "2.6",
    }
    local writes = 0
    C_CVar = {
        GetCVar = function(key) return live[key] end,
        SetCVar = function(key, value)
            assert(not combat and live[key] ~= nil, "invalid native write")
            live[key], writes = value, writes + 1
        end,
    }
    UnitName = function() return "Tester" end
    GetRealmName = function() return "Realm" end
    MSUFSuite = Suite
    assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", {})
    local S = Suite.Suite
    local private = { NS = Suite, Suite = S }
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/Roles.lua"))("MSUF_Suite_Nameplates", private)
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/CVars.lua"))("MSUF_Suite_Nameplates", private)
    local plates = S.Config("nameplates")
    plates.look, plates.nativeSize, plates.plateStackEnemy, plates.protectImport = 3, 3, 3, false
    plates.enemyNameOffsetX = 49
    local instance = { active = true, context = S.NewContext("nameplates") }
    function instance:ResetCVarBaseline()
        self.flagsBefore, self.infoTextApplied, self.rarityBefore = nil, nil, nil
    end
    S.instances.nameplates = instance
    -- Paint only the native part of the real module refresh in this fixture.
    S.Apply = function(id)
        if id ~= "nameplates" then return end
        instance.config = S.Config(id)
        private.CVars.Apply(instance)
    end
    Suite.Registry.AddListener(instance, function() S.Apply("nameplates") end)
    S.Apply("nameplates")
    assert(live.nameplateSize == "2" and live.nameplateStackingTypes == version .. "B")
    local module = assert(P.ExportModule("nameplates"))
    local bundle = assert(P.Export())
    local encoded = Encoded(module)
    local native = encoded.nameplateCVars
    assert(native and native.nameplateDebuffPadding == "5", "module export dropped Blizzard-only settings")
    assert(native.nameplateSize == "3" and native.nameplateStackingTypes == version .. "C",
        "export captured Suite overrides instead of the Blizzard baseline")
    assert(not native.cameraDistanceMaxZoomFactor, "module export leaked an unrelated CVar")
    assert(live.nameplateSize == "2", "export changed the active CVar")
    assert(not Encoded(assert(P.ExportModule("minimap"))).nameplateCVars, "other module exported nameplate CVars")
    native.cameraDistanceMaxZoomFactor = "1"
    native.nameplateShowAll = "1" -- registered on some clients only
    native.nameplateShowEnemies = "bad"
    live.nameplateShowEnemies = "0"
    S.RestoreSaved("nameplates")
    live.nameplateDebuffPadding, live.nameplateStackingTypes = "7", version .. "A"
    instance:ResetCVarBaseline()
    S.Apply("nameplates")
    plates.enemyNameOffsetX = 12
    assert(P.ImportModule(module))
    assert(S.Config("nameplates").enemyNameOffsetX == 49 and live.nameplateDebuffPadding == "5")
    assert(live.nameplateStackingTypes == version .. "B", "import reused old Keep flags when composing its new baseline")
    assert(live.nameplateShowEnemies == "0" and live.cameraDistanceMaxZoomFactor == "2.6" and not live.nameplateShowAll,
        "an invalid native visibility import changed the player choice or unrelated CVars")
    assert(S.CVarBaseline("nameplates", "nameplateShowEnemies", live.nameplateShowEnemies) == "0",
        "the invalid import replaced the native visibility baseline")
    S.RestoreSaved("nameplates")
    assert(live.nameplateSize == "3" and live.nameplateStackingTypes == version .. "C", "release restored a pre-import baseline")

    local function Complete(job)
        while true do
            local done, ok, reason = job:Step()
            if done then return ok, reason end
        end
    end
    live.nameplateDebuffPadding = "7"
    local job = assert(P.BeginImport(module))
    local before = writes
    assert(not job:Step() and writes == before, "decoding a staged import wrote Blizzard settings")
    combat = true
    assert(not Complete(job) and writes == before and live.nameplateDebuffPadding == "7")
    combat = false

    assert(Complete(assert(P.BeginImport(bundle, "Native Nameplate Bundle"))))
    assert(live.nameplateShowEnemies == "1" and live.nameplateDebuffPadding == "5", "staged full import lost native settings")
    assert(DB.GetProfile("Native Nameplate Bundle").nameplateCVars.nameplateDebuffPadding == "5", "native profile snapshot was discarded")
    live.nameplateDebuffPadding = "9"
    S.Config("nameplates").protectImport = true
    Suite.DB.nameplateCVars.nameplateMaxDistance = "48"
    assert(P.Import("Native Nameplates Protected", bundle))
    assert(live.nameplateDebuffPadding == "5", "legacy protection still blocked incoming Blizzard settings")
    assert(Suite.DB.nameplateCVars.nameplateMaxDistance ~= "48", "full import kept the outgoing native snapshot")
    assert(P.ImportModuleIntoNew("Native Nameplate Module", module))
    assert(live.nameplateDebuffPadding == "5", "module-to-new import lost native settings")
    native.nameplateDebuffPadding = nil
    native.nameplateStackingTypes = string.char(2) .. "A"
    live.nameplateDebuffPadding = "11"
    assert(Complete(assert(P.BeginImport(module))))
    assert(live.nameplateDebuffPadding == "11", "omitted native value was reset")
    assert(live.nameplateStackingTypes:byte(1) == 1, "import overwrote a different native bitfield version")
    encoded.nameplateCVars = nil
    before = writes
    assert(P.ImportModule(module) and writes == before, "legacy module import wrote native values")
    local transfer = assert(P.ExportModule("nameplates"))
    local payload = Encoded(transfer)
    local originalX = S.Config("nameplates").enemyAurasOffsetX
    local originalPadding = live.nameplateDebuffPadding
    payload.settings.enemyAurasOffsetX = 102
    payload.nameplateCVars.nameplateDebuffPadding = "23"
    local setter = C_CVar.SetCVar
    C_CVar.SetCVar = function(key, value)
        if key == "nameplateDebuffPadding" and value == "23" then return false end
        return setter(key, value)
    end
    local accepted, reason = P.ImportModule(transfer)
    assert(not accepted and reason, "a rejected native setting was reported as successful")
    assert(S.Config("nameplates").enemyAurasOffsetX == originalX
        and live.nameplateDebuffPadding == originalPadding, "a rejected native setting left a partial module import")
    accepted, reason = Complete(assert(P.BeginImport(transfer)))
    assert(not accepted and reason and S.Config("nameplates").enemyAurasOffsetX == originalX,
        "a staged rejected native setting left a partial module import")
    C_CVar.SetCVar = function(key, value)
        if key == "nameplateDebuffPadding" and value == "23" then error("injected native setter failure") end
        return setter(key, value)
    end
    accepted, reason = P.ImportModule(transfer)
    assert(not accepted and reason and S.Config("nameplates").enemyAurasOffsetX == originalX,
        "a raising native setting left a partial module import")
    local previousProfile = DB.GetActiveProfileName()
    accepted, reason = P.ImportModuleIntoNew("Rejected Native Profile", transfer)
    assert(not accepted and reason and DB.GetActiveProfileName() == previousProfile
        and not DB.GetProfile("Rejected Native Profile") and not MSUF_GlobalDB.profiles["Rejected Native Profile"],
        "a native failure published an incomplete new profile")
    C_CVar.SetCVar = setter
    assert(P.ImportModule(transfer))
    assert(DB.GetProfile(DB.GetActiveProfileName()).nameplateCVars.nameplateDebuffPadding == "23",
        "a successful module import did not store native settings")
    local stored = DB.GetProfile("Native Nameplate Bundle")
    local savedPadding = stored.nameplateCVars.nameplateDebuffPadding
    assert(Encoded(assert(IO.ExportProfile("Native Nameplate Bundle"))).profile.nameplateCVars.nameplateDebuffPadding == savedPadding,
        "an inactive profile export dropped its native snapshot")
    assert(DB.Activate("Native Nameplate Bundle"))
    assert(live.nameplateDebuffPadding == savedPadding, "profile switching did not restore the native snapshot")
    print("Native nameplate transfer: module, bundle, protection, release and legacy compatibility passed")
end

do
    local S = Suite.Suite
    local layout, skins = "playerAuras", "playerAuraSkins"
    -- A change made beside an open editor must not join either adjacent undo
    -- step: the menu, or MSUF Edit Mode while the menu is hidden. While
    -- capturing a widget gesture the host owns both ends.
    do
        local menu, session, busy, positions = MSUF2, true, false, {}
        MSUF2 = { frame = { IsShown = function() return false end },
            IsHistoryCapturing = function() return false end,
            SyncExternalHistoryState = function()
                if not session then return false end
                positions[#positions + 1] = S.Config(layout).x
                return not busy
            end }
        local start = S.Config(layout).x
        assert(S.Set(layout, "x", 41))
        assert(S.SetMany(layout, { x = 42 }))
        assert(S.CommitEditPosition(layout, { x = 43 }))
        assert(#positions == 6 and positions[1] == start and positions[2] == 41 and positions[3] == 41
            and positions[4] == 42 and positions[5] == 42 and positions[6] == 43, "history missed a write boundary")
        busy = true
        assert(S.Set(layout, "x", 44) and #positions == 7, "finished a refused history capture")
        session = false
        assert(S.Set(layout, "x", start) and #positions == 7, "a write without an undo session ran history")
        MSUF2 = menu
    end
    local exported = { buffSkin = "SHADOW1", debuffSkin = "DARK2", enabled = true,
        x = -43, y = 19, debuffX = 15, debuffOffset = -24, iconWidth = 47, iconZoom = 16, showDuration = false }
    assert(S.SetMany(layout, exported))
    assert(S.SetMany(skins, { enabled = true }))
    local moduleText, layoutText, bundle = assert(P.ExportModule(skins)), assert(P.ExportModule(layout)), assert(P.Export())

    local function ResetDestination()
        assert(S.SetMany(layout, { buffSkin = "CUSTOM", debuffSkin = "CUSTOM", enabled = false, x = 91, debuffOffset = 73 }))
        assert(S.SetMany(skins, { enabled = false }))
    end
    local function SkinsImported()
        local settings = S.Config(layout)
        assert(S.Config(skins).enabled and settings.buffSkin == "SHADOW1" and settings.debuffSkin == "DARK2",
            "skin-only import lost one or both selected aura skins")
        assert(not settings.enabled and settings.x == 91 and settings.debuffOffset == 73,
            "skin-only import changed aura geometry or enabled the layout")
    end

    ResetDestination()
    assert(P.ImportModule(moduleText))
    SkinsImported()
    ResetDestination()
    local job = assert(P.BeginImport(moduleText))
    local done, accepted, why
    repeat done, accepted, why = job:Step() until done
    assert(accepted, why)
    SkinsImported()
    ResetDestination()
    assert(P.ImportModuleIntoNew("Player Aura Skin Copy", moduleText))
    SkinsImported()

    local function LayoutImported()
        for key, value in pairs(exported) do
            assert(S.Config(layout)[key] == value, "aura layout import lost " .. key)
        end
    end
    ResetDestination()
    assert(P.ImportModule(layoutText))
    LayoutImported()
    assert(not S.Config(skins).enabled, "layout-only import should preserve the separate skin switch")
    assert(P.Import("Player Aura Full Copy", bundle))
    LayoutImported()
    assert(S.Config(skins).enabled, "full profiles must carry both module switches")

    ResetDestination()
    local savedSetMany = S.SetMany
    S.SetMany = function(id, values)
        if id == layout and values.buffSkin == "SHADOW1" then return false, "test refused skin choice" end
        return savedSetMany(id, values)
    end
    local ok = P.ImportModule(moduleText)
    S.SetMany = savedSetMany
    assert(not ok and not S.Config(skins).enabled and S.Config(layout).buffSkin == "CUSTOM",
        "a failed aura skin import left partial settings")

    local envelope = { addon = "MSUF_Suite", format = 2, module = skins,
        revision = S.MigrationRevision, settings = { enabled = true } }
    local function ImportEnvelope() return P.ImportModule("MSUFM2:" .. MSUF_EncodeCompactTable(envelope, "MSUF3")) end
    envelope.auraSkins = { buffSkin = 8 }
    assert(not ImportEnvelope() and not S.Config(skins).enabled, "invalid aura skin choice changed the active profile")
    envelope.auraSkins = nil
    assert(ImportEnvelope() and S.Config(skins).enabled and S.Config(layout).buffSkin == "CUSTOM",
        "old skin-only strings should preserve the current skin choices")
    print("Player aura profiles: layout and skin module transfers, full bundle, rollback and legacy strings passed")
end

-- Chat was off while the global look changed, so its next switch-on adopts that look. A Chat string brings its own
-- colors: they stay in a new profile, imported at once or in steps, as they do in the current one.
do
    local S = Suite.Suite
    assert(S.ApplyGlobalLook("midnight") and S.Set("chat", "enabled", true) and S.Set("chat", "panelColor", "12ab34"))
    local chat, objectives = assert(P.ExportModule("chat")), assert(P.ExportModule("objectives"))
    local function LookChangedWhileOff()
        assert(S.Set("chat", "enabled", false))
        Suite.DB.suite.globalLook, Suite.DB.suite.moduleLooks.chat = "midnightDark", "midnight"
    end
    local function ColorAfterSwitchOn()
        assert(S.Set("chat", "enabled", false) and S.Set("chat", "enabled", true))
        return S.Config("chat").panelColor
    end
    LookChangedWhileOff()
    assert(P.ImportModuleIntoNew("Chat Colors", chat) and ColorAfterSwitchOn() == "12ab34",
        "switching the module on replaced the colors imported into a new profile")
    LookChangedWhileOff()
    local job = assert(P.BeginImport(chat, "Chat Colors Stepped"))
    local done, accepted, why
    repeat done, accepted, why = job:Step() until done
    assert(accepted, why)
    assert(ColorAfterSwitchOn() == "12ab34", "switching the module on replaced the colors of a stepped import")
    LookChangedWhileOff()
    assert(P.ImportModuleIntoNew("Objectives Only", objectives) and ColorAfterSwitchOn() ~= "12ab34",
        "another module's string settled the look chat still has to adopt")
end

do
    local state = Suite.DB.suite.moduleState
    local function PreparedOrder()
        local copied = assert(P.ImportOperations.PrepareActive()).suite.moduleState
        return copied and copied.minimap and copied.minimap.quickOrder
    end
    Suite.DB.suite.moduleState = nil
    assert(PreparedOrder() == nil, "old profile gained a quick actions order")
    Suite.DB.suite.moduleState = { minimap = true }
    assert(PreparedOrder() == nil, "invalid minimap state was inherited")
    local map = Suite.Suite.ModuleState("minimap")
    for _, invalid in ipairs({ false, 1, {}, "", "bad", "1,,2", "1,1", "0,1", "1,99" }) do
        map.quickOrder = invalid
        assert(PreparedOrder() == nil and map.quickOrder == invalid, "invalid order was inherited or changed")
    end
    Suite.DB.suite.moduleState = state
end
