-- The real Suite import entry points preserve unrelated legacy chat choices and
-- restore the real skin database when a replacement cannot be activated.
local root, scenario, overlay = assert(arg[1]), arg[2] or "all", arg[3]
local originalLoad = loadfile
if overlay then
    local suffix = scenario == "chat" and "/MSUF_Suite/Core/ProfileIO.lua" or "/MSUF_Suite/Core/ProfileImports.lua"
    loadfile = function(path)
        if path:gsub("\\", "/"):sub(-#suffix) == suffix then return originalLoad(overlay) end
        return originalLoad(path)
    end
end
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Suite, encodings, reported = {}, {}, {}
local function Noop() end
securecallfunction = function(callback, ...)
    local result = { pcall(callback, ...) }
    if result[1] then return unpack(result, 2, table.maxn(result)) end
    reported[#reported + 1] = tostring(result[2])
end
MSUF_NS, WOW_PROJECT_ID, WOW_PROJECT_MAINLINE, SlashCmdList = {}, 1, 1, {}
InCombatLockdown = function() return false end
Minimap = { SetMaskTexture = Noop }
C_AddOns = { DoesAddOnExist = function() return false end, IsAddOnLoaded = function() return false end }
C_CVar = { GetCVar = function() return nil end }
Enum, C_EncodingUtil = { CompressionMethod = { Deflate = 1 } }, {}
for _, key in ipairs({ "SerializeCBOR", "DeserializeCBOR", "EncodeBase64", "DecodeBase64", "CompressString", "DecompressString" }) do
    C_EncodingUtil[key] = Noop
end
MSUF_EncodeCompactTable = function(value, prefix)
    assert(prefix == "MSUF3")
    encodings[#encodings + 1] = value
    return "MSUF3:" .. #encodings
end
MSUF_TryDecodeCompactString = function(text) return encodings[tonumber(text:match("^MSUF3:(%d+)$"))] end
MSUF_GlobalDB, MSUF_ActiveProfile = { profiles = { Default = {} } }, "Default"
MSUF_Profiles_ExportSelectionToString = function() return "MSUF3:frames" end
MSUF_Profiles_ImportIntoNewProfile = function(name)
    MSUF_GlobalDB.profiles[name], MSUF_ActiveProfile = {}, name
    return true
end
MSUF_SwitchProfile = function(name)
    if not MSUF_GlobalDB.profiles[name] then return false end
    MSUF_ActiveProfile = name
    return true
end
MSUF_DeleteProfile = function(name) MSUF_GlobalDB.profiles[name] = nil return true end
Support.Load(root, "MSUF_Suite", Suite, "Core/ProfileVariants.lua")
assert(Suite.Database.Initialize(nil))
Suite.Suite.Normalize(Suite.DB)
local Profiles, IO = Suite.SuiteProfiles, Suite.ProfileIO

if scenario == "all" then
    local S, DB = Suite.Suite, Suite.Database
    local revision = Support.MigrationStep(root, "NS.MigrateGlowBagBar") - 1
    local old = { suite = { schema = 1, revision = revision, resetPreset = { layout = "glow" },
        modules = { xpBar = { hideBlizzard = true, hideBlizzardTracking = false }, shapes = { size = 1 },
            bags = { enabled = true, bagBarVisibility = Suite.BagsBarVisibility.MOUSEOVER },
            actionbars = { enabled = true, bar1X = -50, bar2X = 50, bar1Point = 8, bar2Point = 8, bar1Y = 4, bar2Y = 4 } },
        moduleState = { xpBar = { edited = { hideBlizzardTracking = true } }, shapes = { edited = { size = true } } } } }
    local login = Suite.CopyValue(old)
    S.Normalize(login)
    local prepared = assert(IO.PrepareTable(old, false)).suite
    assert(not prepared.moduleState and not prepared.resetPreset, "local migration data leaked into the copy")
    assert(old.suite.moduleState.shapes.edited.size and not old.suite.moduleState.shapes.edited.slant
        and old.suite.revision == revision and old.suite.modules.shapes.size == 1, "migration mutated its source")
    assert(not login.suite.modules.xpBar.hideBlizzardTracking and prepared.modules.xpBar.hideBlizzardTracking == false,
        "an edited tracking switch changed while preparing the same profile that login preserved")
    assert(login.suite.modules.bags.bagBarVisibility == Suite.BagsBarVisibility.NEVER
        and prepared.modules.bags.bagBarVisibility == Suite.BagsBarVisibility.NEVER, "the local layout migration differed from login")
    assert(assert(IO.PrepareTable(old, true)).suite.modules.xpBar.hideBlizzardTracking, "shared input supplied local edit history")

    DB.StoreProfile("Inactive", old)
    local text = assert(IO.ExportProfile("Inactive"))
    local body = MSUF_TryDecodeCompactString(text:sub(#IO.prefix + 1)).profile.suite
    assert(body.revision == S.MigrationRevision and not body.moduleState and not body.resetPreset and old.suite.revision == revision)
    assert(assert(IO.PrepareProfile(text, true)).suite.modules.xpBar.hideBlizzardTracking == false,
        "exporting an inactive profile lost an explicit opt-out")
    local active = Suite.DB
    Suite.DB = old
    DB.StoreProfile(DB.GetActiveProfileName(), old)
    local module = assert(IO.ExportModule("xpBar"))
    DB.StoreProfile(DB.GetActiveProfileName(), active)
    Suite.DB = active
    local payload = MSUF_TryDecodeCompactString(module:sub(#IO.modulePrefix + 1))
    local id, settings = IO.PrepareModuleProfile(module)
    assert(id == "xpBar" and settings.hideBlizzardTracking == false and payload.revision == S.MigrationRevision
        and not payload.moduleState and not payload.resetPreset, "module export lost the switch or exposed edit history")
    print("legacy XP edits: local preparation, inactive export and module round trip passed")

    -- Before the independent switch, choosing a texture turned it on and clearing the picker turned it off.
    do
        local partial = IO.modulePrefix .. MSUF_EncodeCompactTable({ addon = "MSUF_Suite", format = 2, module = "nameplates",
            revision = S.MigrationRevision, nameplateSections = { colors = true, layout = true }, settings = {
                enemyMouseoverTexture = "Smooth", neutralMouseoverTexture = "",
                friendlyMouseoverTexture = "Solid", friendlyMouseoverTextureEnabled = false,
                friendlyNpcMouseoverTexture = "", friendlyNpcMouseoverTextureEnabled = true,
                enemyMouseoverMarkerStyle = 3, neutralMouseoverMarkerStyle = 1,
                friendlyHoverPatternTexture = "Solid", friendlyNpcHoverPatternTexture = "",
            } }, "MSUF3")
        local moduleId, plates = IO.PrepareModuleProfile(partial, true)
        assert(moduleId == "nameplates" and plates.enemyMouseoverTexture == "Smooth" and plates.neutralMouseoverTexture == "")
        assert(plates.enemyMouseoverTextureEnabled == true and plates.neutralMouseoverTextureEnabled == false,
            "partial nameplate import dropped the switch implied by a legacy texture")
        assert(plates.friendlyMouseoverTextureEnabled == false and plates.friendlyNpcMouseoverTextureEnabled == true,
            "partial nameplate import replaced an explicit texture switch")
        assert(plates.enemyMouseoverMarkerEnabled == true and plates.neutralMouseoverMarkerEnabled == false
            and plates.friendlyHoverPatternEnabled == true and plates.friendlyNpcHoverPatternEnabled == false,
            "partial nameplate import dropped the switches implied by older marker and pattern choices")
        assert(plates.friendlyMouseoverMarkerEnabled == nil and plates.enemyHoverPatternEnabled == nil,
            "partial nameplate import touched effects it did not include")
        assert(plates.enemyMouseoverGlow == nil and plates.enemyHighlightMouseover == nil, "partial texture import changed other effects")
    end

    -- Hide item/spell/unit tooltips with their reveal key (1 None, 2 Shift, 3 Ctrl, 4 Alt) are one choice per kind now
    -- (1 Always, 4 Only while holding a key, 5 Never) and the key (1 Alt, 2 Shift, 3 Ctrl).
    revision = Support.MigrationStep(root, "NS.MigrateTooltipVisibility") - 1
    local KINDS = { hideItems = "showItems", hideSpells = "showSpells", hideUnits = "showUnits" }
    for _, case in ipairs({ { true, nil, 5, 1 }, { true, 1, 5, 1 }, { true, 2, 4, 2 }, { true, 3, 4, 3 }, { true, 4, 4, 1 },
        { false, 1, 1, 1 }, { false, 2, 1, 2 }, { false, 4, 1, 1 }, { nil, nil, 1, 1 }, { nil, 3, 1, 3 } }) do
        local hide, key, shown, keyNow = case[1], case[2], case[3], case[4]
        for oldName, newName in pairs(KINDS) do
            for _, enabled in ipairs({ true, false }) do
                local label = ("%s=%s, key %s"):format(oldName, tostring(hide), tostring(key))
                local profile = { suite = { schema = 1, revision = revision,
                    modules = { tooltipVisibility = { enabled = enabled, [oldName] = hide, revealModifier = key,
                        scale = 80, itemHeaderIcon = true, inCombat = true } },
                    moduleState = { tooltipVisibility = { edited = { [oldName] = true, scale = true } } } } }
                local before = Suite.CopyValue(profile)
                local function Verify(suite, moment)
                    local config = suite.modules.tooltipVisibility
                    for _, name in pairs(KINDS) do
                        assert(config[name] == (name == newName and shown or 1), label .. ": wrong " .. name .. " " .. moment)
                    end
                    assert(config.revealModifier == keyNow and config[oldName] == nil, label .. ": wrong key " .. moment)
                    assert(config.enabled == enabled and config.scale == 80 and config.itemHeaderIcon == true,
                        label .. ": another setting changed " .. moment)
                end
                Verify(assert(IO.PrepareTable(profile, false)).suite, "in a copied profile")
                Verify(assert(IO.PrepareTable(profile, true)).suite, "in an imported profile")
                assert(profile.suite.modules.tooltipVisibility[oldName] == before.suite.modules.tooltipVisibility[oldName]
                    and profile.suite.modules.tooltipVisibility[newName] == nil, label .. ": the source changed")
                S.Normalize(profile)
                Verify(profile.suite, "at login")
                local edited = profile.suite.moduleState.tooltipVisibility.edited
                assert(edited[newName] and edited.scale and not edited[oldName], label .. ": the edit mark is lost")
                S.Normalize(profile)
                Verify(profile.suite, "at the second login")
                -- "Always" chosen afterwards stays, also with the key that showed a hidden tooltip before.
                profile.suite.modules.tooltipVisibility[newName] = 1
                S.Normalize(profile)
                assert(profile.suite.modules.tooltipVisibility[newName] == 1, label .. ": the old switch came back")
            end
        end
    end
    -- A shared module string of the older build.
    local shared = "MSUFM2:" .. MSUF_EncodeCompactTable({ addon = "MSUF_Suite", format = 2, module = "tooltipVisibility",
        revision = revision, settings = { hideSpells = true, revealModifier = 4 } }, "MSUF3")
    local _, visibility = IO.PrepareModuleProfile(shared, true)
    assert(visibility.showSpells == 4 and visibility.revealModifier == 1 and visibility.hideSpells == nil
        and visibility.showItems == 1 and visibility.showUnits == 1,
        "an older module string lost its spell rule or set another kind")
    -- A string of this build comes back unchanged.
    assert(S.SetMany("tooltipVisibility", { enabled = true, showItems = 3, showUnits = 2, revealModifier = 3 }))
    local _, own = IO.PrepareModuleProfile(assert(IO.ExportModule("tooltipVisibility")))
    assert(own.showItems == 3 and own.showUnits == 2 and own.showSpells == 1 and own.revealModifier == 3,
        "a new module string changed its choices")
    print("tooltip visibility: old hide switches and reveal keys became the choices with the same effect")
end

if scenario ~= "skin" then
    local revision = Support.MigrationStep(root, "Steps.ChatComfort") - 1
    local settings = { enabled = false, muteMusic = true, whisperWindows = 3 }
    local encoded = "MSUFM2:" .. MSUF_EncodeCompactTable({ addon = "MSUF_Suite", format = 2,
        module = "dailyComfort", revision = revision, settings = settings }, "MSUF3")
    local id, _, _, companion = IO.PrepareModuleProfile(encoded, true)
    local chat = companion.settings
    assert(id == "dailyComfort" and companion.id == "chatComfort" and chat.whisperWindows == 3,
        "legacy chat preference missing")
    assert(chat.enabled == nil and chat.chatWheel == nil and chat.noChatFade == nil
        and chat.chatClassColors == nil, "legacy daily import replaced unspecified chat settings")
    assert(Suite.Suite.SetMany("chatComfort", { enabled = true, chatWheel = true,
        noChatFade = true, chatClassColors = true, whisperWindows = 1 }))
    assert(Profiles.ImportModule(encoded))
    chat = Suite.Suite.Config("chatComfort")
    assert(chat.enabled and chat.chatWheel and chat.noChatFade and chat.chatClassColors and chat.whisperWindows == 3,
        "live legacy daily import reset unrelated chat settings")
    local rule = Suite.SuiteCatalog.chatComfort.rules.chatWheel
    rule.personal, settings.chatWheel = true, false
    local _, _, _, personalCompanion = IO.PrepareModuleProfile(encoded, true)
    rule.personal = nil
    assert(personalCompanion.settings.chatWheel == nil, "legacy module imported a character-bound chat preference")
    assert(settings.whisperWindows == 3 and settings.enabled == false, "legacy preparation changed the source")
    print("legacy daily import: sparse chat merge and personal exclusion passed")
end

if scenario ~= "chat" then
    local skin = { SuiteCore = function() return Suite end, addonName = "MSUF_Suite_Skin", Client = { isForever = false, isMainline = true },
        IsCombatLocked = function() return false end,
        FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" },
        Theme = { RefreshDynamicLook = Noop }, Typography = { Restore = Noop, ApplyConfigured = Noop },
        Adapters = { ApplyAll = Noop }, Registry = { RefreshAll = Noop, NotifyListeners = Noop, AddListener = Noop } }
    for _, file in ipairs({ "Defaults", "DefaultsLooks", "Database", "DatabaseProfiles", "Safety" }) do
        assert(loadfile(root .. (file == "Safety" and "/MSUF_Suite/Appearance/" or "/MSUF_Suite_Skin/Core/") .. file .. ".lua"))("MSUF_Suite_Skin", skin)
    end
    MSUFSuite = Suite
    local database = skin.Database
    MSUFSuiteSkinDB = nil
    database.Initialize()
    MapkoSkin = skin
    Suite.Client.AddOnEnabled = function() return true end
    local imported = skin.CopyValue(skin.DB)
    imported.theme.colors.accent[1] = 0.91
    skin.ProfileIO = { PrepareProfile = function() return skin.CopyValue(imported) end }
    local activate, replace = database.SetActiveProfile, database.SetProfile
    local function VerifyFailure(kind, target, existing)
        assert(activate("Default"))
        MSUF_ActiveProfile = target
        if existing then assert(replace(target, skin.CopyValue(skin.DB))) end
        local before = Suite.CopyValue(database.GetProfile(target))
        local previous = database.GetActiveProfileName()
        local failed = false
        database.SetActiveProfile = function(name)
            if name == target and not failed then
                failed = true
                if kind ~= "refuse" then assert(activate(name)) end
                if kind == "raise" then error("injected skin activation error") end
                return false, "injected skin activation refusal"
            end
            return activate(name)
        end
        local ok, reason = Profiles.ImportModule("MSKIN1:test")
        database.SetActiveProfile = activate
        assert(not ok and reason and failed, "skin import reported success after activation failed")
        assert(database.GetActiveProfileName() == previous, "skin import failed to restore the active profile")
        local after = database.GetProfile(target)
        if before then
            assert(after.theme.colors.accent[1] == before.theme.colors.accent[1], "failed skin import lost previous settings")
        else
            assert(after == nil, "failed skin import retained an unwanted new profile")
        end
    end
    VerifyFailure("refuse", "Default", true)
    VerifyFailure("partial", "Other", true)
    VerifyFailure("raise", "Other", true)
    VerifyFailure("partial", "New", false)
    VerifyFailure("raise", "Another New", false)
    MSUF_ActiveProfile = "Default"
    assert(Profiles.ImportModule("MSKIN1:test"))
    assert(skin.DB.theme.colors.accent[1] == 0.91, "successful skin import was reverted")
    print("skin module import: real database rollback for refusal, partial activation and raised errors passed")
end
loadfile = originalLoad
