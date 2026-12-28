local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Suite = {
    Skin = { RegisterMenu = function() end, AnimateContent = function() end,
        EnsureEngine = function() return true end, SetEnabled = function() end },
    MinimapShape = { WIDE = 3 },
    Safety = {
        IsForbidden = function() return false end,
        HideOwnedTooltip = function(owner) if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end end,
    },
    Client = { isForever = false, isMainline = true },
    Host = { build = "Classic" },
    RootDB = { profiles = { Default = {} } },
    RetailFactoryModuleCompact = "MSUFM1:MSUF3:retail",
    RetailProfileModuleCompact = "MSUFM1:MSUF3:modern-retail",
    ModernDarkModuleCompact = "MSUFM1:MSUF3:modern-dark",
    BlizzardModuleCompact = "MSUFM1:MSUF3:blizzard",
    PreMidnightModuleCompact = "MSUFM1:MSUF3:pre-midnight",
    PreMidnightForeverModuleCompact = "MSUFM1:MSUF3:pre-midnight-forever",
    CenteredModuleCompact = "MSUFM1:MSUF3:centered", DeckModuleCompact = "MSUFM1:MSUF3:deck",
    ShaModuleCompact = "MSUFM1:MSUF3:sha",
    YuluModuleCompact = "MSUFM1:MSUF3:yulu",
    CinematicModuleCompact = "MSUFM1:MSUF3:cinematic",
    GlowModuleCompact = "MSUFM1:MSUF3:glow",
    NexusModuleCompact = "MSUFM1:MSUF3:nexus",
    WayfarerModuleCompact = "MSUFM1:MSUF3:wayfarer",
    PreMidnightFramesCompact = "MSUF3:pre-midnight-frames",
    PreMidnightForeverFramesCompact = "MSUF3:pre-midnight-forever-frames",
    BlizzardFramesCompact = "MSUF3:blizzard-frames",
    ModernDarkFramesCompact = "MSUF3:modern-dark-frames",
    PreMidnightSkinCompact = "MSKIN1:pre-midnight",
    PreMidnightForeverSkinCompact = "MSKIN1:pre-midnight-forever",
    ModernDarkSkinCompact = "MSKIN1:modern-dark",
    RetailProfileSkinCompact = "MSKIN1:modern-retail",
    ForeverFactoryScreenHeight = 1440,
    RetailFactorySkinCompact = "MSKIN1:modern",
    ForeverFactoryModuleCompact = "MSUFM1:MSUF3:forever",
    Defaults = { suite = { modules = { nameplates = {
        enabled = false, look = 1, nativeStyle = 2, nativeSize = 3,
    } } } },
    ForeverFactorySkinCompact = "MSKIN1:forever",
    ForeverFactoryFramesCompact = "MSUF3:frames",
    ClassicFactoryFramesCompact = "MSUF3:bundled-classic-frames",
    CDM = { DEFAULTS_VERSION = 3, FRAME_ANCHORS = { [14] = "player" } },
    SuiteOrder = { "chat", "bags", "minimap", "damageMeter", "dataTexts",
        "buffReminders", "qol", "quests", "loot", "combatLog", "xpBar",
        "skyriding", "cooldownManager", "objectives", "announcements",
        "afkScreen", "actionbars" },
    SuiteCatalog = {},
}
-- The lightweight installer host omits the minimap catalog. The full
-- compact installer test checks the actual symbol pairs on both clients.
Suite.MinimapStylePresets = {}
for i=2,12 do Suite.MinimapStylePresets[i] = { trackingIcon = 2, calendarIcon = 2 } end
-- Use the real core action-bar enums and grid, without registering its catalog.
do
    local handle = assert(io.open(root .. "/MSUF_Suite/Core/Catalog/ActionBars.lua", "rb"))
    local source = handle:read("*a")
    handle:close()
    local first = assert(source:find("local VISIBILITY, HIGHLIGHT, LOOK", 1, true))
    Suite.CatalogBuild = { ForAddon = function() return {} end }
    assert(loadstring(source:sub(1, first - 1)))("MSUF_Suite", Suite)
    Suite.CatalogBuild = nil
end
-- Exercise a catalog larger than the installer viewport, including future modules.
for index = 18, 86 do Suite.SuiteOrder[index] = "contractModule" .. index end
for _, id in ipairs(Suite.SuiteOrder) do Suite.SuiteCatalog[id] = { title = id, addon = id:find("contractModule") and "MSUF_Suite_QualityOfLife" or "MSUF_Suite_Modules" } end
-- The catalog's client requirement: setup does not offer a module this client cannot run.
Suite.SuiteCatalog.contractModule86.available = function() return false, "Unavailable on this client" end
local factoryCalls, activations, scaleChanges, decodes = 0, 0, {}, 0
local resourceRepairs = 0

Suite.IsCombatLocked = function() return false end
-- Platform.lua's combat rule: the lockdown, or the player's combat flag,
-- which is already true at the combat start (Support.CombatStart).
local combatFlag = false
Suite.InCombat = Support.InCombat(root, function() return Suite.IsCombatLocked() end,
    function() return combatFlag or Suite.IsCombatLocked() end)
local function SetCombatFlag(value) combatFlag = value end
-- Platform.lua's error boundary: securecallfunction reports an error and
-- returns nothing.
local raisedErrors = {}
Suite.Dispatch = function(callback, ...)
    local results = { pcall(callback, ...) }
    if results[1] then return unpack(results, 2, table.maxn(results)) end
    raisedErrors[#raisedErrors + 1] = tostring(results[2])
end
Suite.Finish = function(callback, ...) return true, callback(...) end
Suite.SuiteLooks = { ApplyToConfig = function(id, config, look)
    assert(id == "damageMeter")
    local colors = { midnight = "57c7df", midnightDark = "b9ab86", foreverGlass = "d8b66a",
        cleanModern = "e6ecf2", classColor = "9482c9" }
    config.barColor = colors[look] or config.barColor
end }
Suite.Suite = { StyleProfile = function(profile, look)
    profile.suite.globalLook = look
    return true
end }
-- The core's translation lookup and status display (MSUF_Suite/Core/Platform.lua).
Suite.Text = function(english)
    local value = Suite.L and Suite.L[english]
    return type(value) == "string" and value ~= "" and value or english
end
Suite.StatusText = function(text, translate) return translate(text) end
-- The core's number reader (Platform.lua): readable, not NaN, not infinite.
Suite.Finite = function(value)
    return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end
Suite.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255,
        tonumber(hex:sub(3, 4), 16) / 255,
        tonumber(hex:sub(5, 6), 16) / 255
end
-- MSUF_Suite/Core/Database.lua's deep copy.
local function Copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = Copy(item) end
    return result
end
local copies = 0
Suite.CopyValue = function(value)
    copies = copies + 1
    return Copy(value)
end
Suite.Print = function() end
Suite.Client.AddOnEnabled = function() return true end
Suite.Client.IsAddOnLoaded = function() return false end
Suite.Client.AttachControllerWindow = function() end
Suite.Client.ResumeControllerWindow = function() end
Suite.Client.RaiseControllerCursor = function() end
Suite.Database = {
    GetCharacterInstallationStatus = function()
        return Suite.RootDB.characterInstallations and Suite.RootDB.characterInstallations.Tester, "Tester"
    end,
    SetCharacterInstallationStatus = function(status)
        Suite.RootDB.characterInstallations = { Tester = status }
        return true
    end,
    IsProfileName = function(name) return type(name) == "string" and name ~= "" end,
    GetActiveProfileName = function() return "Default" end,
    GetProfile = function(name) return Suite.RootDB.profiles[name] end,
    HasProfile = function(name) return Suite.RootDB.profiles[name] ~= nil end,
    Activate = function(name)
        assert(Suite.RootDB.profiles[name])
        activations = activations + 1
        Suite.DB = Suite.RootDB.profiles[name]
        return true
    end,
}
Suite.ProfileIO = {
    PrepareProfile = function(text, shared)
        decodes = decodes + 1
        assert(shared == false, "installer factory was sanitized as an external import")
        assert(text == Suite.PreMidnightModuleCompact or text == Suite.PreMidnightForeverModuleCompact
            or text == Suite.ModernDarkModuleCompact or text == Suite.BlizzardModuleCompact or text == Suite.WayfarerModuleCompact
            or text == Suite.NexusModuleCompact or text == Suite.CenteredModuleCompact or text == Suite.DeckModuleCompact
            or text == Suite.GlowModuleCompact or text == Suite.CinematicModuleCompact or text == Suite.YuluModuleCompact or text == Suite.ShaModuleCompact)
        local modules = {}
        for _, id in ipairs(Suite.SuiteOrder) do modules[id] = { enabled = true } end
        local forever = text == Suite.PreMidnightForeverModuleCompact
        modules.damageMeter = { enabled = true, bgColor = "101010", bgAlpha = 82,
            borderColor = "333333", leftColor = "f5f5f5", barColor = forever and "d8b66a" or "e6ecf2" }
        modules.bags.enabled = false
        modules.cooldownManager.listsData = "MSUF3:factoryRogue"
        modules.actionbars.bar1Point, modules.actionbars.bar1X, modules.actionbars.bar1Y = 8, 10, 0
        return { suite = { schema = 1, globalLook = forever and "foreverGlass" or "cleanModern", modules = modules } }
    end,
}
-- The installer's last step (finish: the UI scale) runs inside the profile
-- helpers' transaction; these stubs undo their install when it refuses, as
-- the real helpers do (suite_profiles_contract checks those).
local function FinishInstall(finish, undo, name)
    if finish then
        -- Through the error boundary, as Profiles.lua runs it.
        local done, ok, why = Suite.Dispatch(Suite.Finish, finish)
        if not (done and ok == true) then
            undo()
            return false, why
        end
    end
    return true, name
end
Suite.SuiteProfiles = {
    NewCharacterDefault = function() return nil end,
    Names = function() return {} end,
    -- The follow-up repairs belong to suite_profiles_contract.
    EnsureNewCharacterProfile = function() return false end,
    EnsureRetailResourceStack = function() resourceRepairs = resourceRepairs + 1; return false end,
    -- Stale skin profiles belong to suite_installer_session_contract.
    SkinProfileExists = function() return false end,
    InstallSuiteFactory = function(name, profile, skin, look, finish, options)
        assert(name == "Default")
        assert(options and options.preserveSkinLayout)
        assert(profile.suite.resetPreset and profile.suite.resetPreset.layout == "preMidnight", "Suite-only preset lost")
        assert(profile.suite.modules.actionbars.bar1X == 10, "keeping the frames must preserve the Suite layout")
        assert(skin == (Suite.Client.isForever and Suite.PreMidnightForeverSkinCompact or Suite.PreMidnightSkinCompact))
        assert(look == nil)
        local previous = Suite.RootDB.profiles[name]
        Suite.RootDB.profiles[name] = profile
        Suite.Database.Activate(name)
        return FinishInstall(finish, function()
            Suite.RootDB.profiles[name] = previous
            Suite.Database.Activate(name)
        end, name)
    end,
    InstallFactory = function(name, frames, profile, skin, look, finish, options)
        factoryCalls = factoryCalls + 1
        assert(options and options.preserveSkinLayout and options.screenHeight == false)
        if name == "Modern Raid UI" then
            assert(look == nil and skin == (Suite.Client.isForever and Suite.PreMidnightForeverSkinCompact or Suite.PreMidnightSkinCompact))
            assert(frames == (Suite.Client.isForever and Suite.PreMidnightForeverFramesCompact or Suite.PreMidnightFramesCompact),
                "default layout used the wrong unit frames for this client")
        elseif name == "Modern Dark" then
            assert(frames == Suite.ModernDarkFramesCompact and skin == Suite.ModernDarkSkinCompact)
            assert(profile.suite.resetPreset.layout == "modernDark" and profile.suite.resetPreset.look == look)
        end
        local previous = MSUF_ActiveProfile
        MSUF_GlobalDB.profiles[name] = {}
        Suite.RootDB.profiles[name] = profile
        MSUF_ActiveProfile = name
        Suite.Database.Activate(name)
        return FinishInstall(finish, function()
            MSUF_ActiveProfile = previous
            MSUF_GlobalDB.profiles[name], Suite.RootDB.profiles[name] = nil, nil
        end, name)
    end,
}

MSUF_NS = { MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT = "MSUF3:frames",
    MSUF_FACTORY_DEFAULT_PROFILE_COMPACT = "MSUF3:retail-classic-frames" }
MSUF_ActiveProfile = "Default"
MSUF_DB = { general = { UIScale = { Enabled = true, Scale = 0.53 }, msufUiScale = 0.9 } }
MSUF_GlobalDB = { profiles = { Default = {} } }
MSUF_ApplyMsufScale = function(value) scaleChanges[#scaleChanges + 1] = { "frame", value } end
MSUF_ResetGlobalUiScale = function()
    MSUF_DB.general.UIScale.Enabled = false
    scaleChanges[#scaleChanges + 1] = { "reset" }
    return true
end
MSUF_SetGlobalUiScale = function(value) scaleChanges[#scaleChanges + 1] = { "global", value } end
SlashCmdList = {}
UIParent = {}

local function FakeFrame()
    local frame = { scripts = {}, shown = true }
    local methods = {
        SetScript = function(self, name, callback) self.scripts[name] = callback end,
        HookScript = function(self, name, hook)
            local previous = self.scripts[name]
            self.scripts[name] = function(...)
                if previous then previous(...) end
                hook(...)
            end
        end,
        CreateFontString = function(self)
            local label = FakeFrame()
            label.parent = self
            return label
        end,
        CreateTexture = function() return FakeFrame() end,
        SetSize = function(self, width, height) self.width, self.height = width, height end,
        SetHeight = function(self, height) self.height = height end,
        SetWidth = function(self, width) self.width = width end,
        SetPoint = function(self, anchor, _, _, x, y)
            if type(x) == "number" then self.x, self.y = x, y end
            self.anchor = anchor
        end,
        SetValue = function(self, value)
            self.value = value
            if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
        end,
        GetValue = function(self) return self.value end,
        SetTexture = function(self, texture) self.texture = texture end,
        SetThumbTexture = function(self, thumb) self.thumb = thumb end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
        GetParent = function(self) return rawget(self, "parent") end,
        SetClipsChildren = function(self, value) self.clipped = value end,
        SetScrollChild = function(self, child) self.child = child end,
        GetScrollChild = function(self) return self.child end,
        GetVerticalScrollRange = function(self) return math.max(0, self.child.height - self.height) end,
        GetVerticalScroll = function(self) return self.offset or 0 end,
        SetVerticalScroll = function(self, offset) self.offset = offset end,
        SetText = function(self, value) self.text = value end,
        SetEnabled = function(self, value) self.enabled = value end,
        SetAlpha = function(self, value) self.alpha = value end,
        IsShown = function(self) return self.shown == true end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, shown) self.shown = shown end,
    }
    return setmetatable(frame, { __index = function(_, key) return methods[key] or function() end end })
end
CreateFrame = function(kind, name, parent, template)
    local frame = FakeFrame()
    frame.kind, frame.parent, frame.template = kind, parent, template
    if name then _G[name] = frame end
    if template == "OptionsSliderTemplate" then frame.Low, frame.High, frame.Text = FakeFrame(), FakeFrame(), FakeFrame() end
    if template == "ScrollFrameTemplate" then
        -- Native ScrollUtil owns wheel input and draggable scrollbar percentages.
        frame.ScrollBar = FakeFrame()
        frame.ScrollBar.SetScrollPercentage = function(_, value)
            frame:SetVerticalScroll(math.max(0, math.min(1, value)) * frame:GetVerticalScrollRange())
        end
        frame.scripts.OnMouseWheel = function(self, value)
            self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - value * 30)))
        end
    end
    return frame
end
UIParent = FakeFrame()
UIParent:SetSize(2560, 1440)
GetPhysicalScreenSize = function() return UIParent:GetWidth(), UIParent:GetHeight() end
GameTooltip = FakeFrame()
function GameTooltip:SetOwner(owner) self.owner = owner end
function GameTooltip:IsOwned(owner) return self.owner == owner end
IsLoggedIn = function() return true end
ReloadUI = function() end
GetLocale = function() return "enUS" end
UISpecialFrames = {}

-- The fake Suite carries its preset strings itself: the setup presets count as loaded.
assert(loadfile(root .. "/MSUF_Suite/Core/ExperienceBarLayout.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/IndicatorLayout.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/Presets.lua"))("MSUF_Suite", Suite)
Suite.Presets.Publish({})
-- The scale goes through the Suite's host bridge; this MSUF has no host API v1.
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeScale.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/InstallerLayout.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/InstallerProfiles.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/InstallerModules.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerAppearance.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerFrameColors.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerPreviewModel.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerScreenshot.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/PreviewKit.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerPreview.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/Installer.lua"))("MSUF_Suite", Suite)
local installerFinished = 0
EventRegistry = { TriggerEvent = function(_, event)
    if event == "MSUFSuite.Installer.Opened" then
        assert(Suite.Installer.IsOpen(), "setup opening was signalled before the window appeared")
        return
    end
    assert(event == "MSUFSuite.Installer.Finished", "unexpected installer signal")
    assert(not Suite.Installer.IsFirstRunPending(), "setup signalled before it finished")
    installerFinished = installerFinished + 1
end }
Suite.freshInstall = false
assert(Suite.Installer.IsFirstRunPending(), "a saved root without an installation receipt must recover setup")
Suite.RootDB.installation = { revision = 3, status = "pending" }
assert(Suite.Installer.IsFirstRunPending(), "new setup does not report pending")
assert(Suite.Installer.Apply())
assert(installerFinished == 1, "completed setup did not release CDM consent")
assert(factoryCalls == 0 and activations == 1)
assert(Suite.RootDB.profiles.Default.suite.modules.chat.enabled)
assert(not Suite.RootDB.profiles.Default.suite.modules.bags.enabled)
assert(Suite.RootDB.profiles.Default.suite.modules.cooldownManager.raidEssentials == true
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.listsData == "MSUF3:factoryRogue",
    "fresh Modern install should keep the bundled Rogue layout and use spec defaults elsewhere")
assert(MSUF_DB.general.UIScale.Enabled == true and MSUF_DB.general.msufUiScale == 0.9 and #scaleChanges == 0,
    "kept frames lost their own scale although UI scaling stayed off")
assert(Suite.RootDB.installation.status == "complete"
    and Suite.RootDB.installation.profile == "suite"
    and Suite.RootDB.installation.uiScaleEnabled == false)

-- The scale paths below: kept frames with UI scaling turned on.
Suite.Installer.Open()
MSUFSuiteInstallFrame.keepFrames.scripts.OnClick()
MSUFSuiteInstallFrame.scaleToggle.scripts.OnClick()
local resetScale = MSUF_ResetGlobalUiScale
MSUF_ResetGlobalUiScale = nil
local applied = Suite.Installer.Apply()
assert(applied == false and activations == 1 and factoryCalls == 0,
    "Missing scale controls changed a profile before failing")
MSUF_ResetGlobalUiScale = resetScale

-- With MSUF host API v1 the scale goes through MSUF_HostAPI (the Suite's
-- host bridge resolves it once per load). Both host paths refuse before the
-- profile install when MSUF's scale owner is missing; a refusal MSUF gives
-- only at apply rolls the install back and is not recorded as complete.
local hostRefusal, hostScales = nil, 0
local hostAPI = { version = 1, SetResourceStack = function() return false end }
function hostAPI.ApplyUIScaleProfile(spec)
    if not (MSUF_ApplyMsufScale and MSUF_ResetGlobalUiScale) then return false, "unavailable" end
    if hostRefusal then return false, hostRefusal end
    hostScales = hostScales + 1
    MSUF_DB.general.msufUiScale, MSUF_DB.general.uiScale = spec.msufScale or 1, nil
    MSUF_ApplyMsufScale(spec.msufScale or 1)
    MSUF_ResetGlobalUiScale(true)
    return true
end
local function UseHost(api)
    MSUF_HostAPI = api
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeScale.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", Suite)
end
for _, api in ipairs({ hostAPI, false }) do
    UseHost(api or nil)
    MSUF_ResetGlobalUiScale = nil
    Suite.RootDB.installation = nil
    local before = activations
    local refused, why = Suite.Installer.Apply()
    assert(refused == false and activations == before and Suite.RootDB.installation == nil
        and why == "MSUF scale controls unavailable",
        (api and "v1" or "legacy") .. ": a missing MSUF scale owner did not refuse before the profile install")
    MSUF_ResetGlobalUiScale = resetScale
end
UseHost(hostAPI)
hostRefusal = "invalid"
local previousDefault = Suite.RootDB.profiles.Default
local refusedAtApply, applyWhy = Suite.Installer.Apply()
assert(refusedAtApply == false and applyWhy == "MSUF refused this UI scale" and Suite.RootDB.installation == nil,
    "the installer reported a scale MSUF refused as a complete install")
assert(Suite.RootDB.profiles.Default == previousDefault,
    "a scale MSUF refused at apply kept the Modern install")
hostRefusal = nil
assert(Suite.Installer.Apply() and hostScales == 1 and Suite.RootDB.installation.status == "complete"
    and MSUF_DB.general.msufUiScale == 0.9, "the v1 scale path did not install or changed the kept frames' own scale")
UseHost(nil)
-- An MSUF applier that raises partway through the legacy scale: the Modern
-- install is rolled back and MSUF keeps its own scale settings (it keeps its
-- profile on this path, so nothing else would undo them).
do
    local general = MSUF_DB.general
    general.msufUiScale, general.uiScale = 0.9, 0.8
    local before = { general.msufUiScale, general.uiScale, general.UIScale.Enabled, general.UIScale.Scale }
    local defaultBefore, installed = Suite.RootDB.profiles.Default, Suite.RootDB.installation
    MSUF_ResetGlobalUiScale = function() error("injected scale applier failure") end
    raisedErrors = {}
    local raisedApply, raisedWhy = Suite.Installer.Apply()
    MSUF_ResetGlobalUiScale = resetScale
    assert(raisedApply == false and raisedWhy == "MSUF refused this UI scale" and #raisedErrors >= 1
        and Suite.RootDB.profiles.Default == defaultBefore and Suite.RootDB.installation == installed,
        "a raising scale applier did not roll the Modern install back")
    assert(general.msufUiScale == before[1] and general.uiScale == before[2]
        and general.UIScale.Enabled == before[3] and general.UIScale.Scale == before[4],
        "a raising scale applier left MSUF's scale settings changed: msufUiScale " .. tostring(general.msufUiScale)
            .. ", uiScale " .. tostring(general.uiScale))
end
-- A frame color puts the kept frames into a new profile, and that starts without the manually chosen
-- variant: its frame scale must come from the new profile, not from the variant active before.
do
    local source, install = MSUF_DB, Suite.SuiteProfiles.InstallSuiteFactory
    source.general.msufUiScale = 0.7
    Suite.SuiteProfiles.InstallSuiteFactory = function(name, profile, skin, look, finish, options)
        assert(options.colorProfileName == "MSUF Suite Setup", "a frame color did not ask for a new profile")
        MSUF_DB = Copy(source)
        MSUF_DB.general.msufUiScale = 1.3
        return install(name, profile, skin, look, finish, options)
    end
    Suite.InstallerFrameColors.Reset({ unit = "class" })
    assert(Suite.Installer.Apply())
    assert(MSUF_DB.general.msufUiScale == 1.3 and MSUF_DB.general.UIScale.Enabled == true,
        "the new profile took the frame scale of the variant active before: " .. tostring(MSUF_DB.general.msufUiScale))
    assert(source.general.msufUiScale == 0.7, "setup changed the frame scale of the profile it copied")
    Suite.InstallerFrameColors.Reset()
    MSUF_DB, Suite.SuiteProfiles.InstallSuiteFactory = source, install
end

local openedInCombat, openReason = Support.CombatStart(SetCombatFlag, function() return Suite.Installer.Open() end)
assert(not openedInCombat and openReason == "combat", "setup opened at the combat edge before native lockdown")
Suite.Installer.Open()
local window = assert(MSUFSuiteInstallFrame)
assert(not rawget(window, "sha") and #window.layoutCards == 10, "private preset card in installer")
copies = 0
local function CheckLayout()
    local panels = { window.preMidnight, window.blizzard, window.modernDark, window.wayfarer, window.nexus,
        window.centered, window.deck, window.glow, window.cinematic, window.yulu,
        window.cooldowns, window.scaleToggle, window.keepFrames,
        window.back, window.close, window.next, window.scaleSlider, window.scaleLabel }
    for _, color in ipairs(window.colors) do panels[#panels + 1] = color end
    for _, row in ipairs(window.layoutPreview.frameColors) do
        for _, button in ipairs(row.buttons) do panels[#panels + 1] = button end
        panels[#panels + 1] = row.blizzard
    end
    if rawget(window, "moduleScroll") then
        panels[#panels + 1] = window.moduleScroll
        for _, tab in pairs(window.moduleTabs) do panels[#panels + 1] = tab end
    end
    local rows = rawget(window, "moduleScroll") and {} or window.moduleRows
    for _, group in ipairs({ window.intro, rows, window.presets, window.review, window.done }) do
        for _, panel in ipairs(group) do panels[#panels + 1] = panel end
    end
    local function Position(panel)
        local parent = panel.parent
        local y = panel.anchor == "TOPLEFT" and parent.height + panel.y - panel.height or panel.y
        if parent == window then return panel.x, y end
        assert(parent == window.scaleControls, "unexpected layout parent")
        assert(panel.x >= 0 and y >= 0 and panel.x + panel.width <= parent.width
            and y + panel.height <= parent.height, "scale control outside its panel")
        return parent.x + panel.x, parent.y + y
    end
    for i, a in ipairs(panels) do
        if a.shown then
            local ax, ay = Position(a)
            assert(ax >= 0 and ay >= 0 and ax + a.width <= window.width
                and ay + a.height <= window.height, "installer control outside frame")
            for j = i + 1, #panels do
                local b = panels[j]
                if b.shown then
                    local bx, by = Position(b)
                    assert(ax + a.width <= bx or bx + b.width <= ax
                        or ay + a.height <= by or by + b.height <= ay,
                        (a == window.scaleLabel or b == window.scaleLabel) and "scale value overlaps another control"
                            or "installer controls overlap")
                end
            end
        end
    end
end
local levelSounds, reloads = 0, 0
PlaySound = function(id)
    assert(id == 888, "setup used a sound other than the stock level-up cue")
    levelSounds = levelSounds + 1
end
ReloadUI = function() reloads = reloads + 1 end
local function Advance(n)
    for _ = 1, n do window.next.scripts.OnClick() end
end
assert(window.intro[1].shown and not window.colors[1].shown and not window.preMidnight.shown)
assert(not window.layoutPreview.frameColors[1].buttons[1].shown, "welcome shows the frame color options")
CheckLayout()
assert(window.close.x + window.close.width < window.next.x)
Advance(1)
assert(not window.colors[1].shown and window.preMidnight.shown and window.blizzard.shown and window.cooldowns.shown
    and window.cooldowns.mark.text == "On")
assert(window.preMidnight.mark.text == "Selected" and window.colorChoice == "authored",
    "Retail must default to Pre-Midnight with its authored colors")
assert(window.preMidnight.y > window.blizzard.y, "Modern Raid UI must be the first profile card")
assert(not rawget(window, "darkRaid") and not rawget(window, "classic") and not rawget(window, "forever"),
    "retired layouts still appear in setup")
assert(window.cooldowns.detail.height >= 30 and window.cooldowns.title.height >= 15,
    "cooldown choice must fit a title and two translated description lines")
CheckLayout()
window.blizzard.scripts.OnClick()
window.preMidnight.scripts.OnClick()
assert(levelSounds == 1, "previewing layouts played a success sound")
Advance(1)
assert(window.layoutPreview.frameColors[1].buttons[1].shown and not window.moduleRows[2].shown,
    "frame colors must follow the layout before modules")
CheckLayout()
window.back.scripts.OnClick()
assert(levelSounds == 2, "Back played a success sound")
Advance(2)
assert(window.moduleRows[2].shown)
local function ModuleRow(id)
    for _, row in ipairs(window.moduleRows) do
        if row.id == id then return row end
    end
    error("missing module row " .. id)
end
local function CheckModuleChanges()
    local bars, bags, reset = ModuleRow("actionbars"), ModuleRow("bags"), window.moduleReset
    assert(bars.shown and bags.shown and bars.state.text == "On" and bags.state.text == "Off")
    assert(reset.enabled == false and reset.alpha == 0.45)
    bars.scripts.OnClick()
    assert(bars.state.text == "* Off" and reset.enabled and reset.alpha == 1)
    bars.scripts.OnClick()
    assert(bars.state.text == "On" and not reset.enabled and reset.alpha == 0.45, "restored module still marked as changed")
    bags.scripts.OnClick()
    assert(bags.state.text == "* On")
    bars.scripts.OnClick()
    bags.scripts.OnClick()
    assert(bags.state.text == "Off" and bars.state.text == "* Off" and reset.enabled, "unrelated override lost")
    reset.scripts.OnClick()
    assert(bars.state.text == "On" and bags.state.text == "Off" and not reset.enabled)
end
CheckModuleChanges()
for _, row in ipairs(window.moduleRows) do assert(row.id ~= "contractModule86", "setup offers a module this client cannot run") end
CheckLayout()
local viewport = assert(rawget(window, "moduleScroll"), "large module catalogs need a bounded scroll viewport")
assert(viewport.kind == "ScrollFrame" and viewport.template == "ScrollFrameTemplate" and rawget(viewport, "clipped") ~= true
    and viewport.parent == window and viewport.child, "native scroll content must clip without hiding its external scrollbar")
for _, row in ipairs(window.moduleRows) do
    if row.shown then assert(row.parent == viewport.child and row.x >= 0 and row.y >= 0
        and row.x + row.width <= viewport.child.width and row.y + row.height <= viewport.child.height,
        "a module row is outside the scroll content") end
end
assert(window.moduleTab == "modules" and window.moduleRows[2].shown
    and not window.moduleRows[#window.moduleRows].shown, "optional QoL helpers clutter the main module choice")
window.moduleTabs.qol.scripts.OnClick()
assert(not window.moduleRows[2].shown and window.moduleRows[#window.moduleRows].shown,
    "QoL helpers are not reachable in their own group")
CheckLayout()
assert(viewport:GetVerticalScrollRange() > 0 and viewport:GetVerticalScroll() == 0)
viewport.scripts.OnMouseWheel(viewport, -1)
assert(viewport:GetVerticalScroll() > 0, "mouse wheel cannot reach more modules")
viewport.ScrollBar:SetScrollPercentage(1)
local last = window.moduleRows[#window.moduleRows]
local lastTop = viewport.child.height - last.y - last.height - viewport:GetVerticalScroll()
assert(lastTop >= 0 and lastTop + last.height <= viewport.height, "the scrollbar cannot reach the last module")
last.scripts.OnClick()
assert(last.state.text == "* Off" and viewport:GetVerticalScroll() == viewport:GetVerticalScrollRange(),
    "the last module cannot be toggled without losing scroll position")
assert(window.moduleLegend.shown and window.moduleLegend.text == "* = changed from the preset", "the * mark is not explained")
window.moduleTabs.modules.scripts.OnClick()
assert(viewport:GetVerticalScroll() == 0 and window.moduleRows[2].shown and not last.shown,
    "switching back to the primary modules did not reset the viewport")
window.moduleRows[2].scripts.OnClick() -- enable Bags in the Forever module profile
window.next.scripts.OnClick() -- modules -> scaling
assert(window.scaleToggle.shown and not window.scaleSlider.shown and not viewport.shown and not window.moduleTabs.qol.shown)
CheckLayout()
window.scaleToggle.scripts.OnClick()
CheckLayout()
assert(window.scaleControls.shown and window.scaleSlider.shown and window.scaleLabel.shown)
assert(window.scaleLabel.parent == window.scaleControls, "scale panel background covers the percentage")
assert(window.scaleLabel.x > window.scaleSlider.x + window.scaleSlider.width,
    "scale value does not have its own space beside the slider")
assert(rawget(window.scaleSlider, "template") == nil and window.scaleSlider.thumb.texture:find("msuf_slider_thumb.tga", 1, true),
    "installer slider is missing the MSUF thumb")
window.presets[3].scripts.OnClick()
assert(window.scaleSlider.value == 0.7 and window.scaleLabel.text == "70%")
window.scaleSlider.scripts.OnValueChanged(nil, 0.75)
window.next.scripts.OnClick() -- scaling -> review
assert(window.review[1].shown and window.next.caption.text == "Install")
CheckLayout()
window.next.scripts.OnClick() -- install
assert(factoryCalls == 1 and Suite.RootDB.installation.profile == "preMidnight")
-- Module clicks and repeated page paints reuse the decoded factories.
assert(decodes == #Suite.InstallerProfiles.Layouts, "the installer decoded a factory profile " .. decodes .. " times")
-- The install copies the cached factory; nameplates are already bundled.
assert(copies == 1, "the installer copied the factory profile " .. copies .. " times")
assert(Suite.RootDB.installation.raidEssentials == true, "Retail setup did not save its CDM choice")
assert(Suite.RootDB.installation.moduleOverrides.bags == true)
assert(Suite.RootDB.installation.moduleOverrides[last.id] == false, "an explicit opt-out was dropped")
assert(Suite.RootDB.installation.uiScaleEnabled and Suite.RootDB.installation.uiScale == 0.75)
assert(scaleChanges[#scaleChanges][1] == "global" and scaleChanges[#scaleChanges][2] == 0.75)
assert(window.done[1].shown and window.next.caption.text == "Reload UI")
assert(levelSounds == 7 and reloads == 0, "an accepted step missed its cue or installation reloaded too early")
local installed = Suite.RootDB.installation
Advance(1)
assert(reloads == 1 and Suite.RootDB.installation == installed, "finish did not reload the applied profile")
assert(rawget(window, "openModules") == nil and rawget(window, "modulesHint") == nil,
    "the completed installer still points to the removed Suite Modules page")
CheckLayout()
Suite.Client.isForever = true
Suite.Installer.Open()
window.next.scripts.OnClick()
assert(window.preMidnight.mark.text == "Selected" and window.colorChoice == "authored" and not window.cooldowns.shown,
    "Forever must default to Pre-Midnight")
assert(Suite.Presets.Layout("preMidnight", "Frames") == Suite.PreMidnightForeverFramesCompact,
    "Forever Modern Raid UI did not select its own frames")
assert(viewport:GetVerticalScroll() == 0, "reopening setup must reset the module scroll position")
CheckLayout()
Advance(2)
CheckModuleChanges()
-- Quick setup may stage false even for a module that is already off by default.
do
    local loaded = Suite.Client.IsAddOnLoaded
    Suite.SuiteCatalog.bags.conflicts = { "OtherBags" }
    Suite.Client.IsAddOnLoaded = function(name) return name == "OtherBags" end
    assert(Suite.Installer.Open(nil, false, nil, { quick = true, modeLabels = function() return "Quick", "Full" end }))
    assert(window.quickBlocked.bags and window.fullMode.shown)
    window.fullMode.scripts.OnClick()
    Advance(2)
    local bags = ModuleRow("bags")
    bags.scripts.OnClick()
    assert(bags.state.text == "* On", "full setup failed to enable a previously blocked module")
    bags.scripts.OnClick()
    assert(bags.state.text == "Off" and not window.moduleReset.enabled)
    Suite.Client.IsAddOnLoaded, Suite.SuiteCatalog.bags.conflicts = loaded, nil
end
Suite.Client.isForever = false
MSUF_ActiveProfile = "Default"
for _, pixelCase in ipairs({ { 2160, "35.56%", "36%" }, { 640, "120.00%", "120%" } }) do
    local expected = 768 / pixelCase[1]
    MSUF_GetPixelPerfectScale = function() return expected end
    Suite.Installer.Open()
    Advance(1)
    window.keepFrames.scripts.OnClick()
    Advance(3)
    window.scaleToggle.scripts.OnClick()
    window.presets[1].scripts.OnClick()
    assert(window.scaleLabel.text == pixelCase[2], "pixel-perfect label lost its exact value")
    assert(window.layoutPreview.viewport.text:find(pixelCase[3], 1, true), "preview rounded to the slider maximum")
    CheckLayout()
    Advance(2)
    assert(Suite.RootDB.installation.uiScalePreset == "pixel"
        and Suite.RootDB.installation.uiScale == expected
        and scaleChanges[#scaleChanges][2] == expected, "pixel-perfect selection lost its exact screen scale")
end
-- An unreadable pixel-perfect scale makes an invalid scale: both host paths
-- refuse before the profile install.
MSUF_GetPixelPerfectScale = function() return 0 / 0 end
for _, api in ipairs({ hostAPI, false }) do
    UseHost(api or nil)
    Suite.Installer.Open()
    window.next.scripts.OnClick() -- profile
    window.next.scripts.OnClick() -- colors
    window.next.scripts.OnClick() -- modules
    window.next.scripts.OnClick() -- scaling
    if not window.scaleSlider.shown then window.scaleToggle.scripts.OnClick() end
    window.presets[1].scripts.OnClick()
    window.next.scripts.OnClick() -- review
    local before, installed = activations + factoryCalls, Suite.RootDB.installation
    local refused, why = Suite.Installer.Apply()
    assert(refused == false and why == "MSUF refused this UI scale" and activations + factoryCalls == before
        and Suite.RootDB.installation == installed,
        (api and "v1" or "legacy") .. ": an invalid scale did not refuse before the profile install")
end
-- A 480 px tall screen makes a pixel-perfect scale of 1.6, above the 1.5
-- MSUF accepts: both host paths refuse before the profile install.
MSUF_GetPixelPerfectScale = function() return 768 / 480 end
for _, api in ipairs({ hostAPI, false }) do
    UseHost(api or nil)
    Suite.Installer.Open()
    window.next.scripts.OnClick() -- profile
    window.next.scripts.OnClick() -- colors
    window.next.scripts.OnClick() -- modules
    window.next.scripts.OnClick() -- scaling
    if not window.scaleSlider.shown then window.scaleToggle.scripts.OnClick() end
    window.presets[1].scripts.OnClick()
    window.next.scripts.OnClick() -- review
    local before, installed = activations + factoryCalls, Suite.RootDB.installation
    local refused, why = Suite.Installer.Apply()
    assert(refused == false and why == "MSUF refused this UI scale" and activations + factoryCalls == before
        and Suite.RootDB.installation == installed,
        (api and "v1" or "legacy") .. ": a 480 px pixel-perfect scale did not refuse before the profile install")
end
UseHost(nil)
MSUF_GetPixelPerfectScale = function() return 768 / 2160 end
Suite.RootDB.profiles.Default.suite.modules.cooldownManager.listsData = "MSUF3:rogue"
Suite.RootDB.profiles.Default.suite.modules.cooldownManager.spellsData = "MSUF3:spells"
Suite.Installer.Open()
window.next.scripts.OnClick() -- profile
window.cooldowns.scripts.OnClick()
assert(window.cooldowns.mark.text == "Off", "Retail onboarding must allow Blizzard CDM")
window.keepFrames.scripts.OnClick() -- explicitly retain current frames and personal CDM lists
window.next.scripts.OnClick() -- colors
window.next.scripts.OnClick() -- modules
window.next.scripts.OnClick() -- scaling
window.next.scripts.OnClick() -- review
assert(window.review[3].detail.text:find("Blizzard cooldowns",1,true), "review names the CDM choice")
window.next.scripts.OnClick() -- install
assert(Suite.RootDB.installation.raidEssentials == false
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.raidEssentials == false
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.listsData == "MSUF3:rogue"
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.spellsData == "MSUF3:spells",
    "Modern onboarding must retain personal CDM lists while applying the chosen default")

-- Palette selection applies only to the compatible layout and reuses the factory.
Suite.Installer.Open()
Advance(1)
window.modernDark.scripts.OnClick()
for _, choice in ipairs(window.colors) do
    assert(choice.shown, "a Modern Dark palette was removed")
    choice.scripts.OnClick()
    assert(window.modernDark.mark.text == "Selected" and window.colorChoice == choice.look)
end
window.colors[5].scripts.OnClick()
assert(Suite.Installer.Apply() and Suite.RootDB.installation.profile == "modernDark"
    and Suite.RootDB.installation.look == "cleanModern"
    and Suite.RootDB.profiles[MSUF_ActiveProfile].suite.globalLook == "cleanModern",
    "explicit Clean Modern did not restyle Modern Dark")
Suite.Installer.Open()
Advance(1)
assert(window.preMidnight.mark.text == "Selected" and window.colorChoice == "authored")

-- A refused scale rolls back a new profile so a retry can reuse its name.
local created, installFactory = {}, Suite.SuiteProfiles.InstallFactory
Suite.SuiteProfiles.InstallFactory = function(name, _, _, _, _, finish)
    created[#created + 1] = name
    MSUF_GlobalDB.profiles[name] = {}
    return FinishInstall(finish, function() MSUF_GlobalDB.profiles[name] = nil end, name)
end
UseHost(hostAPI)
hostRefusal = "invalid"
Suite.Client.isForever = true
Suite.Installer.Open()
window.next.scripts.OnClick()
window.blizzard.scripts.OnClick()
local installedBefore = Suite.RootDB.installation
local refusedForever, foreverWhy = Suite.Installer.Apply()
assert(refusedForever == false and foreverWhy == "MSUF refused this UI scale"
    and Suite.RootDB.installation == installedBefore and not MSUF_GlobalDB.profiles["MSUF Blizzard"],
    "a scale MSUF refused at apply left the Forever profile behind")
hostRefusal = nil
assert(Suite.Installer.Apply() and #created == 2 and created[2] == "MSUF Blizzard"
    and Suite.RootDB.installation.profile == "blizzard",
    "the retry after a refused scale installed a second Forever profile")
Suite.SuiteProfiles.InstallFactory = installFactory
UseHost(nil)
Suite.Client.isForever = false
MSUF_GlobalDB.profiles["MSUF Blizzard"] = nil

-- Texts use the Suite localization in every language: MSUF's table by English
-- key, where MSUF's own wording comes first and MSUF_Suite/Locales adds the
-- Suite's strings. The client language plays no part.
local function PackTable(locale, own)
    local L = setmetatable(own, { __index = function(_, key) return key end })
    local host = MSUF_NS
    MSUF_NS = { LOCALE = locale, RegisterLocale = function(requested) return requested == locale and L or {} end }
    assert(loadfile(root .. "/MSUF_Suite/Locales/" .. locale .. ".lua"))("MSUF_Suite", {})
    MSUF_NS = host
    return L
end
local function OpenLocalized(locale, L)
    GetLocale = function() return "enUS" end
    Suite.L = L
    MSUFSuiteInstallFrame = nil
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeMenu.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerLayout.lua"))("MSUF_Suite", Suite)
assert(loadfile(root .. "/MSUF_Suite/Core/InstallerProfiles.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerModules.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerAppearance.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerFrameColors.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerPreviewModel.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerScreenshot.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/PreviewKit.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/InstallerPreview.lua"))("MSUF_Suite", Suite)
    assert(loadfile(root .. "/MSUF_Suite/Core/Installer.lua"))("MSUF_Suite", Suite)
    Suite.Installer.Open()
    return assert(MSUFSuiteInstallFrame)
end
local de = PackTable("deDE", { Continue = "Fortfahren" })
local welcome, combat = rawget(de, "Welcome to MSUF Suite"), rawget(de, "Finish combat first.")
assert(welcome and welcome ~= "Welcome to MSUF Suite" and combat, "the German Suite pack lacks the installer texts")
window = OpenLocalized("deDE", de)
assert(window.title.text == welcome and window.next.caption.text == "Fortfahren"
    and window.close.caption.text == (rawget(de, "Skip Suite Setup") or "Skip Suite Setup"),
    "the German installer does not read the Suite pack, or it replaced MSUF's own wording")
-- A refusal stays English until the status line shows it, translated once.
Suite.IsCombatLocked = function() return true end
local refused, refusal = Suite.Installer.Apply()
assert(not refused and refusal == "Finish combat first.", "the installer translated a refusal before showing it")
local beforeRefusal = levelSounds
Advance(6)
assert(levelSounds == beforeRefusal + 5, "a failed install played a success cue")
assert(window.status.text == "|cffff6666" .. combat .. "|r",
    "the installer status line did not translate the refusal")
Suite.IsCombatLocked = function() return false end
-- The combat start, before the lockdown: Apply refuses there too.
local started, startRefusal = Support.CombatStart(SetCombatFlag, function() return Suite.Installer.Apply() end)
assert(not started and startRefusal == "Finish combat first.", "the installer applied at the combat start")
local fr = PackTable("frFR", { Continue = "Continuer" })
window = OpenLocalized("frFR", fr)
assert(window.next.caption.text == "Continuer" and rawget(fr, "Welcome to MSUF Suite")
    and window.title.text == rawget(fr, "Welcome to MSUF Suite"),
    "the installer ignored the Suite localization in another language")
-- Module rows, their tooltips and the review read the Suite localization too:
-- the catalog title and description, and one format for the enabled count.
do
    local chat = Suite.SuiteCatalog.chat
    chat.title, chat.description = "Chat", "Contract chat description"
    local L = setmetatable({ Chat = "Discussion", ["Contract chat description"] = "Description du chat",
        ["%d / %d enabled"] = "%d sur %d activÃƒÆ’Ã‚Â©s" }, { __index = function(_, key) return key end })
    window = OpenLocalized("frFR", L)
    local row = window.moduleRows[1]
    assert(row.id == "chat" and row.label.text == "Discussion", "a module row shows its English catalog title")
    local lines = {}
    GameTooltip.AddLine = function(_, text) lines[#lines + 1] = text end
    Suite.Suite.Availability = function() return true end
    row.scripts.OnEnter(row)
    row.scripts.OnHide(row)
    assert(not GameTooltip:IsShown(), "hidden module left a tooltip")
    GameTooltip:SetOwner(window)
    GameTooltip:Show()
    row.scripts.OnLeave(row)
    assert(GameTooltip:IsShown(), "leaving a module closed another tooltip")
    GameTooltip.AddLine, Suite.Suite.Availability = nil, nil
    assert(GameTooltip.text == "Discussion" and lines[1] == "Description du chat",
        "a module tooltip shows its English catalog title or description")
    Advance(5)
    assert(window.review[3].detail.text:find("^%d+ sur %d+ activÃƒÆ’Ã‚Â©s"),
        "the module count is not one translated format: " .. tostring(window.review[3].detail.text))
    chat.title, chat.description = "chat", nil
end
GetLocale, Suite.L = function() return "enUS" end, nil
-- "Not now" skips a pending first run only. Setup reopened through
-- /msufsuite after a completed install keeps that receipt: its frame profile,
-- the new-character ownership and the completion-gated repairs stay.
do
    local receipt = { revision = 4, status = "complete", profile = "suite", frameProfileName = "Modern MSUF Suite",
        newCharacterProfileRevision = 1, newCharacterProfileOwned = true, resourceStackRevision = 1 }
    Suite.RootDB.installation = receipt
    SlashCmdList.MSUFSUITEINSTALL("")
    window = assert(MSUFSuiteInstallFrame)
    window.close.scripts.OnClick()
    assert(Suite.RootDB.installation == receipt and receipt.status == "complete"
        and receipt.frameProfileName == "Modern MSUF Suite" and receipt.newCharacterProfileOwned == true,
        "Not now on a reopened setup replaced the completed installation receipt")
    for _, pending in ipairs({ { status = "pending" }, false }) do
        Suite.RootDB.installation = pending or nil
        Suite.RootDB.characterInstallations = nil
        Suite.Installer.Open()
        window.close.scripts.OnClick()
        assert(Suite.RootDB.installation and Suite.RootDB.installation.status == "skipped",
            "Not now did not skip a pending first run")
    end
end
Suite.Installer.Open()
local previous = window.previewProfile("preMidnight")
assert(previous and previous == window.previewProfile("preMidnight"), "open preview lost its cached profile")
window:Hide()
window.scripts.OnHide(window) -- This fixture's Hide only flips the visibility flag.
Suite.Installer.Open()
local reopened = window.previewProfile("preMidnight")
assert(reopened and reopened ~= previous, "closed installer retained its decoded profiles")
print("Suite installer: profiles, module selection, optional scaling, layout, localization and completion passed")
