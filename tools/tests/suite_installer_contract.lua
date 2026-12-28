local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local Suite = {
    Skin = { RegisterMenu = function() end, AnimateContent = function() end,
        EnsureEngine = function() return true end, LoadedEngine = function() end, SetEnabled = function() end },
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
Suite.Suite = {
    StyleProfile = function(profile, look)
        profile.suite.globalLook = look
        return true
    end,
    Availability = function() return true end,
}
Suite.IsSecret = function() return false end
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
    MAX_PROFILE_NAME_BYTES = 80,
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

-- Work the client runs on a later screen frame; RunTimers() is those frames.
local timers = {}
C_Timer = {
    After = function(_, run) timers[#timers + 1] = { run = run } end,
    NewTimer = function(_, run)
        local timer = { run = run }
        function timer:Cancel() self.run = nil end
        timers[#timers + 1] = timer
        return timer
    end,
}
local function RunTimers()
    while timers[1] do
        local timer = table.remove(timers, 1)
        if timer.run then timer.run() end
    end
end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
IsMacClient = function() return false end

local function Nothing() end
local function FakeFrame(parent)
    local frame = { scripts = {}, shown = true, parent = parent }
    local methods = {
        GetFrameLevel = function(self) return self.frameLevel or 1 end,
        SetFrameLevel = function(self, level) self.frameLevel = level end,
        GetScale = function(self) return self.scale or 1 end,
        SetScale = function(self, scale) self.scale = scale end,
        SetScript = function(self, name, callback) self.scripts[name] = callback end,
        GetScript = function(self, name) return self.scripts[name] end,
        HookScript = function(self, name, hook)
            local previous = self.scripts[name]
            self.scripts[name] = function(...)
                if previous then previous(...) end
                hook(...)
            end
        end,
        CreateFontString = function(self) return FakeFrame(self) end,
        CreateTexture = function(self) return FakeFrame(self) end,
        SetSize = function(self, width, height) self.width, self.height = width, height end,
        SetHeight = function(self, height) self.height = height end,
        SetWidth = function(self, width) self.width = width end,
        SetPoint = function(self, anchor, _, _, x, y)
            if type(x) == "number" then self.x, self.y = x, y end
            self.anchor = anchor
        end,
        SetValue = function(self, value)
            local old = self.value
            self.value = value
            if old ~= value and self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, value) end
        end,
        GetValue = function(self) return self.value end,
        SetTexture = function(self, texture) self.texture = texture end,
        SetThumbTexture = function(self, thumb) self.thumb = thumb end,
        SetTextColor = function(self, ...) self.textColor = { ... } end,
        SetEnabled = function(self, enabled) self.enabled = enabled end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
        GetParent = function(self) return self.parent end,
        SetParent = function(self, owner) self.parent = owner end,
        SetClipsChildren = function(self, value) self.clipped = value end,
        SetScrollChild = function(self, child) self.child = child end,
        GetScrollChild = function(self) return self.child end,
        GetVerticalScrollRange = function(self) return math.max(0, self.child.height - self.height) end,
        GetVerticalScroll = function(self) return self.offset or 0 end,
        SetVerticalScroll = function(self, offset) self.offset = offset end,
        SetText = function(self, value) self.text = value end,
        GetText = function(self) return self.text end,
        IsShown = function(self) return self.shown == true end,
        IsVisible = function(self)
            return self.shown == true and (self.parent == nil or self.parent:IsVisible())
        end,
        Show = function(self)
            local was = self.shown
            self.shown = true
            if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
        end,
        Hide = function(self)
            local was = self.shown
            self.shown = false
            if was and self.scripts.OnHide then self.scripts.OnHide(self) end
        end,
        SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
    }
    -- Widget methods start with a capital letter; an unknown field is nil, as in the client.
    return setmetatable(frame, { __index = function(_, key)
        return methods[key] or type(key) == "string" and key:find("^%u") and Nothing or nil
    end })
end
local createdFrames = {}
CreateFrame = function(kind, name, parent, template)
    local frame = FakeFrame(parent)
    frame.kind, frame.template = kind, template
    createdFrames[#createdFrames + 1] = frame
    if name then _G[name] = frame end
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
-- Every look at the clock is a second later, so no two clicks of the test are a double-click.
local clock = 0
GetTime = function() clock = clock + 1 return clock end
GetTimePreciseSec = GetTime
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
local function LoadCore(...)
    for _, name in ipairs({ ... }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. name .. ".lua"))("MSUF_Suite", Suite)
    end
end
local function LoadBridge() LoadCore("HostBridge", "HostBridgeScale", "HostBridgeRuntime", "HostBridgeMenu") end
-- The setup's own files in TOC order.
local function LoadSetup()
    LoadCore("PreviewKit", "InstallerLayout", "InstallerProfiles", "InstallerAppearance", "InstallerModules",
        "InstallerFrameColors", "InstallerPreviewModel", "InstallerGallery", "InstallerPreview", "InstallerStart",
        "InstallerSkin", "InstallerPages", "Installer")
end
LoadCore("ExperienceBarLayout", "IndicatorLayout", "Presets")
Suite.Presets.Publish({})
-- The scale goes through the Suite's host bridge; this MSUF has no host API v1.
LoadBridge()
LoadSetup()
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
assert(MSUF_DB.general.UIScale.Enabled and MSUF_DB.general.UIScale.Scale == 0.53 and MSUF_DB.general.msufUiScale == 0.9
    and #scaleChanges == 0, "kept frames lost their own scale although the setup leaves the UI scale off")
assert(Suite.RootDB.installation.status == "complete"
    and Suite.RootDB.installation.profile == "suite"
    and Suite.RootDB.installation.uiScaleEnabled == false)

-- A chosen UI scale goes through MSUF's own scale controls.
local choice = Suite.Installer.state
choice.useScale, choice.scale, choice.scalePreset = true, 1, "custom"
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
    LoadBridge()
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
choice.useScale = false

local openedInCombat, openReason = Support.CombatStart(SetCombatFlag, function() return Suite.Installer.Open() end)
assert(not openedInCombat and openReason == "combat", "setup opened at the combat edge before native lockdown")
-- MSUF owns the setup's sounds; the Suite only names the moment.
PlaySound = function() error("the setup played a sound by itself") end
local cues, reloads = {}, 0
MSUF_NS.HostAPI = { PlaySetupSound = function(cue) cues[#cues + 1] = cue or "greeting" end }
local function Cues()
    local heard = table.concat(cues, " ")
    cues = {}
    return heard
end
ReloadUI = function() reloads = reloads + 1 end
assert(Suite.Installer.Open())
local window = assert(MSUFSuiteInstallFrame)
assert(not window.sha and #window.layoutCards == 10, "private preset card in installer")
copies = 0
-- The place of a region in the window: everything hangs from the top left of its parent.
local function Place(region)
    local x, y = 0, 0
    while region ~= window do
        assert(region.anchor == "TOPLEFT", "a setup control has no place of its own")
        x, y, region = x + region.x, y - region.y, assert(region.parent, "a setup control hangs outside the window")
    end
    return x, y
end
local function Inside(region, owner)
    while region do
        if region == owner then return true end
        region = region.parent
    end
    return false
end
-- Every control the open page shows, and the texts that change with the choices. The scene and the
-- scrolled rows are one control each.
local function ShownParts()
    local parts = { { "preview", window.layoutPreview }, { "paste field", window.import.area }, { "profile name", window.import.name.box } }
    for _, frame in ipairs(createdFrames) do
        local control = frame.kind == "Button" or frame.kind == "Slider" or frame.kind == "ScrollFrame"
        if control and Inside(frame, window) and not Inside(frame, window.layoutPreview)
            and not Inside(frame, window.moduleScroll.child) and not Inside(frame, window.existing.scroll.child) then
            parts[#parts + 1] = { frame.caption and frame.caption.text or frame.title and frame.title.text or frame.kind, frame }
        end
    end
    for _, key in ipairs({ "title", "body", "status", "dockTitle", "dockText", "presetTitle", "presetText", "paletteName",
        "keepHint", "cooldownHint", "scaleName", "scaleLabel", "moduleChanged", "moduleHint", "quickHint" }) do
        if (window[key].text or "") ~= "" then parts[#parts + 1] = { key, window[key] } end
    end
    return parts
end
local function CheckLayout()
    local placed = {}
    for _, part in ipairs(ShownParts()) do
        local name, region = part[1], part[2]
        if region:IsVisible() then
            local x, y = Place(region)
            local right, bottom = x + region.width, y + region.height
            assert(x >= 0 and y >= 0 and right <= window.width and bottom <= window.height,
                "installer control outside frame: " .. name)
            for _, other in ipairs(placed) do
                assert(right <= other.x or other.right <= x or bottom <= other.y or other.bottom <= y,
                    "installer controls overlap: " .. name .. " and " .. other.name)
            end
            placed[#placed + 1] = { name = name, x = x, y = y, right = right, bottom = bottom }
        end
    end
    assert(#placed > 3, "the layout check saw no controls")
end
-- A click only the player can make: on a control that is visible and enabled.
local function Click(control)
    assert(control:IsVisible() and control.enabled ~= false, "the player cannot use this control now")
    control.scripts.OnClick(control)
    RunTimers()
end
local function Advance(n)
    for _ = 1, n do Click(window.next) end
end
-- Opens the setup and takes its full way to the presets.
local function OpenPresets()
    assert(Suite.Installer.Open())
    window = assert(MSUFSuiteInstallFrame)
    assert(window.ways[1].way == "full", "a plain start does not lead to the presets first")
    Click(window.ways[1])
end
assert(window.night:IsVisible() and window.ways[1]:IsVisible() and window.ways[2].way == "import"
    and not window.next:IsVisible() and not window.back:IsVisible() and window.close:IsVisible())
assert(not window.colors[1]:IsVisible() and not window.preMidnight:IsVisible() and not window.layoutPreview:IsVisible())
assert(not window.layoutPreview.frameColors[1].buttons[1]:IsVisible(), "the first page shows the frame color options")
CheckLayout()
Click(window.ways[2])
assert(window.import.page:IsVisible() and window.next.enabled == false, "the import is offered before a profile was pasted")
CheckLayout()
Click(window.back)
assert(window.ways[1]:IsVisible() and not window.import.page:IsVisible(), "Back does not leave the import")
assert(window.close.x + window.close.width < window.next.x)
assert(Cues() == "greeting choose", "the first page missed its sounds or Back played one")
Click(window.ways[1])
assert(not window.colors[1]:IsVisible() and window.preMidnight:IsVisible() and window.blizzard:IsVisible()
    and window.cooldowns:IsVisible() and window.cooldowns.on == true)
assert(window.preMidnight.chosen and window.colorChoice == "authored",
    "Retail must default to Pre-Midnight with its authored colors")
for index, tile in ipairs(window.layoutCards) do
    local first = window.preMidnight
    assert(index == 1 and tile == first or tile.y < first.y or tile.y == first.y and tile.x > first.x,
        "Modern Raid UI must be the first profile card")
    assert(tile.chosen == (tile == first), "more than one preset is marked as chosen")
end
assert(not window.darkRaid and not window.classic and not window.forever, "retired layouts still appear in setup")
assert(window.cooldownHint:IsVisible() and window.keepHint:IsVisible(), "a preset option lost its explanation")
CheckLayout()
Cues()
do
    local preview, scene, before = window.layoutPreview, window.layoutPreview.layoutScene, decodes
    assert(scene.layout == "preMidnight" and not preview.still:IsVisible())
    window.blizzard.scripts.OnEnter(window.blizzard)
    assert(preview.layoutScene == scene and not timers[1] and decodes == before, "pointing at a preset loads it")
    window.blizzard.scripts.OnLeave(window.blizzard)
    window.blizzard.scripts.OnClick(window.blizzard)
    assert(preview.still:IsVisible() and decodes == before, "a preset is read inside the click instead of on later frames")
    RunTimers()
    assert(preview.layoutScene.layout == "blizzard" and not preview.still:IsVisible() and decodes == before + 1,
        "the chosen preset did not replace its picture")
    Click(window.preMidnight)
    assert(preview.layoutScene.layout == "preMidnight" and decodes == before + 1, "a known preset was read again")
end
assert(Cues() == "choose choose", "choosing presets must play only the soft sound")
Advance(1)
assert(window.layoutPreview.frameColors[1].buttons[1]:IsVisible() and not window.moduleRows[2]:IsVisible(),
    "frame colors must follow the layout before modules")
CheckLayout()
Click(window.back)
assert(Cues() == "step", "Back played a success sound")
Advance(2)
assert(window.skins[1]:IsVisible() and window.skins[1].skin == false and not window.fullScreen:IsVisible()
    and window.dockTitle.text == "Skinning is off", "a missing skin engine must leave the window styles in view and explain them")
for _, tile in ipairs(window.skins) do assert(tile.enabled == false, "a window style can be chosen without its engine") end
CheckLayout()
Advance(1)
assert(window.moduleRows[2]:IsVisible())
for _, row in ipairs(window.moduleRows) do assert(row.id ~= "contractModule86", "setup offers a module this client cannot run") end
CheckLayout()
local viewport = assert(window.moduleScroll, "large module catalogs need a bounded scroll viewport")
assert(viewport.kind == "ScrollFrame" and viewport.template == "ScrollFrameTemplate" and viewport.clipped ~= true
    and viewport.parent == window.pages[4] and viewport.child, "native scroll content must clip without hiding its external scrollbar")
for _, row in ipairs(window.moduleRows) do
    if row:IsVisible() then assert(row.parent == viewport.child and row.x >= 0 and row.y <= 0
        and row.x + row.width <= viewport.child.width and row.height - row.y <= viewport.child.height,
        "a module row is outside the scroll content") end
end
assert(window.moduleTab == "modules" and window.moduleRows[2]:IsVisible()
    and not window.moduleRows[#window.moduleRows]:IsVisible(), "optional QoL helpers clutter the main module choice")
Click(window.moduleTabs[2])
assert(not window.moduleRows[2]:IsVisible() and window.moduleRows[#window.moduleRows]:IsVisible(),
    "QoL helpers are not reachable in their own group")
CheckLayout()
assert(viewport:GetVerticalScrollRange() > 0 and viewport:GetVerticalScroll() == 0)
viewport.scripts.OnMouseWheel(viewport, -1)
assert(viewport:GetVerticalScroll() > 0, "mouse wheel cannot reach more modules")
viewport.ScrollBar:SetScrollPercentage(1)
local last = window.moduleRows[#window.moduleRows]
local lastTop = -last.y - viewport:GetVerticalScroll()
assert(lastTop >= 0 and lastTop + last.height <= viewport.height, "the scrollbar cannot reach the last module")
assert(last.on == true and not last.dot:IsShown() and window.moduleReset.enabled == false)
Click(last)
assert(last.on == false and viewport:GetVerticalScroll() == viewport:GetVerticalScrollRange(),
    "the last module cannot be toggled without losing scroll position")
assert(last.dot:IsVisible() and not window.moduleRows[1].dot:IsShown() and window.moduleReset.enabled == true
    and window.moduleChanged:IsVisible() and window.moduleChanged.text == "1 changed from the preset",
    "a changed module is not marked and counted")
Click(window.moduleTabs[1])
assert(viewport:GetVerticalScroll() == 0 and window.moduleRows[2]:IsVisible() and not last:IsVisible(),
    "switching back to the primary modules did not reset the viewport")
Click(window.moduleRows[2]) -- enable Bags, which the preset leaves off
assert(Cues() == "step step step", "module choices played a success sound")
Advance(1) -- modules -> scaling
local function ScaleEnabled()
    for _, tile in ipairs(window.presets) do
        assert(tile:IsVisible() and tile.enabled == window.scaleSlider.enabled, "the scale choices disagree about being usable")
    end
    return window.scaleSlider:IsVisible() and window.scaleSlider.enabled
end
assert(window.scaleToggle:IsVisible() and window.scaleToggle.on == false and ScaleEnabled() == false
    and not viewport:IsVisible() and not window.moduleTabs[2]:IsVisible())
CheckLayout()
Click(window.scaleToggle)
CheckLayout()
assert(window.scaleToggle.on == true and ScaleEnabled() == true and window.scaleLabel:IsVisible())
assert(window.scaleLabel.parent == window.scaleSlider.parent, "the scale value and its slider are on different panels")
assert(window.scaleSlider.template == nil and window.scaleSlider.thumb.texture:find("msuf_slider_thumb.tga", 1, true),
    "installer slider is missing the MSUF thumb")
Click(window.presets[3])
assert(window.scaleSlider.value == 0.7 and window.scaleLabel.text == "70%")
window.scaleSlider:SetValue(0.75)
assert(window.scaleSlider.value == 0.75 and window.scaleLabel.text == "75%")
Advance(1) -- scaling -> review
assert(window.review[1]:IsVisible() and window.next.caption.text == "Install")
CheckLayout()
Advance(1) -- install
assert(factoryCalls == 1 and Suite.RootDB.installation.profile == "preMidnight")
-- Module clicks and repeated page paints reuse the decoded factories: one per preset looked at.
assert(decodes == 2, "the installer decoded a factory profile " .. decodes .. " times")
-- The install copies the cached factory; nameplates are already bundled.
assert(copies == 1, "the installer copied the factory profile " .. copies .. " times")
assert(Suite.RootDB.installation.raidEssentials == true, "Retail setup did not save its CDM choice")
assert(Suite.RootDB.installation.moduleOverrides.bags == true)
assert(Suite.RootDB.installation.uiScaleEnabled and Suite.RootDB.installation.uiScale == 0.75)
assert(scaleChanges[#scaleChanges][1] == "global" and scaleChanges[#scaleChanges][2] == 0.75)
assert(window.done[1]:IsVisible() and window.next.caption.text == "Reload UI")
assert(Cues() == "step choose step done" and reloads == 0, "an accepted step missed its cue or installation reloaded too early")
local installed = Suite.RootDB.installation
CheckLayout()
Advance(1)
assert(reloads == 1 and Suite.RootDB.installation == installed, "finish did not reload the applied profile")
assert(window.openModules == nil and window.modulesHint == nil,
    "the completed installer still points to the removed Suite Modules page")
Suite.Client.isForever = true
OpenPresets()
assert(window.preMidnight.chosen and window.colorChoice == "authored" and not window.cooldowns:IsVisible()
    and not window.cooldownHint:IsVisible(), "Forever must default to Pre-Midnight")
assert(Suite.Presets.Layout("preMidnight", "Frames") == Suite.PreMidnightForeverFramesCompact,
    "Forever Modern Raid UI did not select its own frames")
assert(viewport:GetVerticalScroll() == 0, "reopening setup must reset the module scroll position")
CheckLayout()
Suite.Client.isForever = false
MSUF_ActiveProfile = "Default"
for _, pixelCase in ipairs({ { 2160, "35.56%" }, { 640, "120.00%" } }) do
    local expected = 768 / pixelCase[1]
    MSUF_GetPixelPerfectScale = function() return expected end
    OpenPresets()
    Click(window.keepFrames)
    Advance(4)
    Click(window.scaleToggle)
    Click(window.presets[1])
    assert(window.scaleLabel.text == pixelCase[2], "pixel-perfect label lost its exact value: " .. window.scaleLabel.text)
    assert(window.layoutPreview.viewport.scale == expected, "preview rounded to the slider maximum")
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
    OpenPresets()
    Advance(4) -- colors, skin, modules, scaling
    Click(window.scaleToggle)
    Click(window.presets[1])
    Advance(1) -- review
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
    OpenPresets()
    Advance(4) -- colors, skin, modules, scaling
    Click(window.scaleToggle)
    Click(window.presets[1])
    Advance(1) -- review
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
OpenPresets()
Click(window.cooldowns)
assert(window.cooldowns.on == false, "Retail onboarding must allow Blizzard CDM")
Click(window.keepFrames) -- explicitly retain current frames and personal CDM lists
assert(window.keepFrames.on == true)
Advance(5) -- colors, skin, modules, scaling, review
assert(window.review[4].detail.text:find("Blizzard cooldowns", 1, true), "review names the CDM choice")
Suite.Installer.state.overrides.cooldownManager = false
Suite.Installer.Refresh()
assert(window.review[4].detail.text == "Off" and window.review[4].target == 4, "the review promises cooldowns of a module that is off")
Suite.Installer.state.overrides.cooldownManager = nil
Suite.Installer.Refresh()
Advance(1) -- install
assert(Suite.RootDB.installation.raidEssentials == false
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.raidEssentials == false
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.listsData == "MSUF3:rogue"
    and Suite.RootDB.profiles.Default.suite.modules.cooldownManager.spellsData == "MSUF3:spells",
    "Modern onboarding must retain personal CDM lists while applying the chosen default")
do
    local profiles, cooldowns = Suite.RootDB.profiles, { listsData = "", spellsData = "" }
    profiles.Behind = Suite.CopyValue(profiles.Default)
    profiles.Behind.suite.modules.cooldownManager.listsData = "MSUF3:behind"
    local frames = Suite.HostBridge.ActiveFrameProfileName
    Suite.HostBridge.ActiveFrameProfileName = function() return "Behind" end
    Suite.InstallerProfiles.PrepareCooldowns(cooldowns, "modernDark", true, false)
    Suite.HostBridge.ActiveFrameProfileName, profiles.Behind = frames, nil
    assert(cooldowns.listsData == "MSUF3:behind", "the setup took the cooldown lists of another profile: " .. cooldowns.listsData)
    local long = ("\195\164"):rep(40) -- 80 bytes, the most a profile name can have
    profiles[long] = profiles.Default
    local name = Suite.InstallerProfiles.NextFactoryName(long, true)
    profiles[long] = nil
    assert(name == ("\195\164"):rep(39) .. " 2", "the name offered beside a long one cannot be used: " .. name)
end

-- Palette selection applies only to the compatible layout and reuses the factory.
OpenPresets()
Click(window.modernDark)
CheckLayout()
for _, choice in ipairs(window.colors) do
    Click(choice)
    assert(window.modernDark.chosen and window.colorChoice == choice.look, "a Modern Dark palette was removed")
end
Click(window.colors[5])
assert(Suite.Installer.Apply() and Suite.RootDB.installation.profile == "modernDark"
    and Suite.RootDB.installation.look == "cleanModern"
    and Suite.RootDB.profiles[MSUF_ActiveProfile].suite.globalLook == "cleanModern",
    "explicit Clean Modern did not restyle Modern Dark")
OpenPresets()
assert(window.preMidnight.chosen and window.colorChoice == "authored" and not window.colors[1]:IsVisible())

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
OpenPresets()
Click(window.blizzard)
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
    LoadCore("HostBridgeMenu")
    LoadSetup()
    Suite.Installer.Open()
    return assert(MSUFSuiteInstallFrame)
end
local de = PackTable("deDE", { Continue = "Fortfahren" })
local welcome, combat = rawget(de, "Welcome to MSUF Suite"), rawget(de, "Finish combat first.")
assert(welcome and welcome ~= "Welcome to MSUF Suite" and combat, "the German Suite pack lacks the installer texts")
window = OpenLocalized("deDE", de)
assert(window.night.title.text == welcome
    and window.close.caption.text == assert(rawget(de, "Close without installing")),
    "the German installer does not read the Suite pack")
Click(window.ways[1])
assert(window.next.caption.text == "Fortfahren", "the German installer replaced MSUF's own wording")
Advance(5)
-- A refusal stays English until the status line shows it, translated once.
Suite.IsCombatLocked = function() return true end
local refused, refusal = Suite.Installer.Apply()
assert(not refused and refusal == "Finish combat first.", "the installer translated a refusal before showing it")
Cues()
Click(window.next)
assert(Cues() == "", "a failed install played a success cue")
assert(window.status:IsVisible() and window.status.text == combat, "the installer status line did not translate the refusal")
local danger = { Suite.InstallerAppearance.RGB("danger") }
assert(window.status.textColor[1] == danger[1] and window.status.textColor[2] == danger[2]
    and window.status.textColor[3] == danger[3], "a refusal does not stand out in the status line")
Suite.IsCombatLocked = function() return false end
-- The combat start, before the lockdown: Apply refuses there too.
local started, startRefusal = Support.CombatStart(SetCombatFlag, function() return Suite.Installer.Apply() end)
assert(not started and startRefusal == "Finish combat first.", "the installer applied at the combat start")
local fr = PackTable("frFR", { Continue = "Continuer" })
window = OpenLocalized("frFR", fr)
Click(window.ways[1])
assert(window.next.caption.text == "Continuer" and rawget(fr, "Welcome to MSUF Suite")
    and window.night.title.text == rawget(fr, "Welcome to MSUF Suite"),
    "the installer ignored the Suite localization in another language")
-- Module rows, their descriptions and the review read the Suite localization too:
-- the catalog title and description, and one format for the enabled count.
do
    local chat = Suite.SuiteCatalog.chat
    chat.title, chat.description = "Chat", "Contract chat description"
    local L = setmetatable({ Chat = "Discussion", ["Contract chat description"] = "Description du chat",
        ["%d / %d enabled"] = "%d sur %d activés" }, { __index = function(_, key) return key end })
    window = OpenLocalized("frFR", L)
    Click(window.ways[1])
    Advance(3)
    local row = window.moduleRows[1]
    assert(row.id == "chat" and row.caption.text == "Discussion", "a module row shows its English catalog title")
    -- The dock describes the module under the mouse; another owner's tooltip is none of its business.
    GameTooltip:SetOwner(window)
    GameTooltip:Show()
    row.scripts.OnEnter(row)
    assert(window.dockTitle:IsVisible() and window.dockTitle.text == "Discussion" and window.dockText.text == "Description du chat",
        "a module description shows its English catalog title or description")
    row.scripts.OnLeave(row)
    assert(GameTooltip:IsShown() and GameTooltip:IsOwned(window), "leaving a module closed another tooltip")
    assert(window.dockText.text ~= "Description du chat", "the dock still describes a module the mouse left")
    Advance(2)
    assert(window.review[5].detail.text:find("^%d+ sur %d+ activés"),
        "the module count is not one translated format: " .. tostring(window.review[5].detail.text))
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
    Click(window.close)
    assert(Suite.RootDB.installation == receipt and receipt.status == "complete"
        and receipt.frameProfileName == "Modern MSUF Suite" and receipt.newCharacterProfileOwned == true,
        "Not now on a reopened setup replaced the completed installation receipt")
    for _, pending in ipairs({ { status = "pending" }, false }) do
        Suite.RootDB.installation = pending or nil
        Suite.RootDB.characterInstallations = nil
        Suite.Installer.Open()
        Click(window.close)
        assert(Suite.RootDB.installation and Suite.RootDB.installation.status == "skipped",
            "Not now did not skip a pending first run")
    end
end
Suite.Installer.Open()
local previous = window.previewProfile("preMidnight")
assert(previous and previous == window.previewProfile("preMidnight"), "open preview lost its cached profile")
window:Hide()
Suite.Installer.Open()
local reopened = window.previewProfile("preMidnight")
assert(reopened and reopened ~= previous, "closed installer retained its decoded profiles")

-- INST-COMBAT-1 (Retail 12.2 + Forever): Zero Combat Overhead even without
-- setupPreview (an older MSUF). Manual opens in combat are
-- refused without queuing; combat entry closes windows, sub-dialogs, timers
-- and appearance/ADDON_LOADED watches immediately while keeping firstRun onBack.
do
    local oldCreate, oldTimer, oldHook, oldIsLoaded = CreateFrame, C_Timer, hooksecurefunc, Suite.Client.IsAddOnLoaded
    local oldIsForever, oldCombatLocked = Suite.Client.isForever, Suite.IsCombatLocked
    local trackedFrames, activeTimers, appearanceHooks = {}, {}, 0
    local function TrackedFrame(kind, name, parent, template)
        local frame = oldCreate(kind, name, parent, template)
        frame.events = {}
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:UnregisterAllEvents() self.events = {} end
        function frame:Hide()
            local was = self.shown == true
            self.shown = false
            if was and self.scripts.OnHide then self.scripts.OnHide(self) end
        end
        function frame:Show()
            local was = self.shown == true
            self.shown = true
            if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
        end
        function frame:SetShown(value) if value then self:Show() else self:Hide() end end
        trackedFrames[#trackedFrames + 1] = frame
        return frame
    end
    CreateFrame = TrackedFrame
    C_Timer = {
        NewTimer = function(delay, fn)
            local state = { delay = delay, fn = fn, cancelled = false }
            local handle = newproxy(true)
            getmetatable(handle).__index = { Cancel = function() state.cancelled = true end }
            activeTimers[#activeTimers + 1] = state
            return handle
        end,
        After = function(delay, fn)
            activeTimers[#activeTimers + 1] = { delay = delay, fn = fn, cancelled = false, frame = true }
        end,
    }
    local function LiveTimers()
        local count = 0
        for _, t in ipairs(activeTimers) do if not t.cancelled then count = count + 1 end end
        return count
    end
    -- The next screen frames; a cancelable timer waits longer than that.
    local function RunFrames()
        while true do
            local found
            for index, t in ipairs(activeTimers) do
                if t.frame then found = table.remove(activeTimers, index) break end
            end
            if not found then return end
            found.fn()
        end
    end
    local function ListeningFrames(event)
        local count = 0
        for _, f in ipairs(trackedFrames) do if f.events[event] then count = count + 1 end end
        return count
    end
    local function EmitEvent(event, ...)
        for _, f in ipairs(trackedFrames) do
            if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    local oldMapkoSkin = MapkoSkin
    local appearanceAPI = { OnAppearanceChanged = function() end }
    MapkoSkin = { GetAPI = function() return appearanceAPI end }
    hooksecurefunc = function(target, name, fn)
        if target == appearanceAPI and name == "OnAppearanceChanged" then
            appearanceHooks = appearanceHooks + 1
            local prev = target[name]
            target[name] = function(...) prev(...); fn(...) end
        end
    end
    Suite.Client.IsAddOnLoaded = function(name) return name == "MidnightSimpleUnitFrames_Options" end
    for _, isForever in ipairs({ false, true }) do
        local label = isForever and "Forever" or "Mainline"
        Suite.Client.isForever = isForever
        trackedFrames, activeTimers, appearanceHooks = {}, {}, 0
        appearanceAPI = { OnAppearanceChanged = function() end }
        MSUFSuiteInstallFrame, Suite.HostBridge = nil, nil
        LoadBridge()
        LoadSetup()
        -- (a) Manual open in combat refused and never queued.
        SetCombatFlag(true)
        assert(Suite.Installer.Open() == false and MSUFSuiteInstallFrame == nil,
            label .. ": combat open created the installer frame")
        assert(ListeningFrames("PLAYER_REGEN_DISABLED") == 0 and ListeningFrames("ADDON_LOADED") == 0
            and LiveTimers() == 0, label .. ": refused combat open left listeners or timers")
        SetCombatFlag(false)
        EmitEvent("PLAYER_REGEN_ENABLED")
        assert(MSUFSuiteInstallFrame == nil, label .. ": refused manual open queued itself after combat")
        -- (b) Open WITHOUT setupPreview (the first page); verify combat entry tears everything down.
        assert(Suite.Installer.Open() == true)
        local installWin = assert(MSUFSuiteInstallFrame)
        assert(installWin:IsShown() and ListeningFrames("PLAYER_REGEN_DISABLED") == 1,
            label .. ": visible installer did not register PLAYER_REGEN_DISABLED")
        assert(appearanceHooks == 1, label .. ": appearance hook was not registered once")
        -- Schedule a pending FinishRepaint userdata timer via appearance update while shown.
        appearanceAPI.OnAppearanceChanged()
        assert(LiveTimers() == 1, label .. ": appearance update while shown did not queue FinishRepaint")
        -- Also open zoom preview on profile step so zoom:OnHide combat path is verified (0 writes in combat).
        installWin.ways[1].scripts.OnClick(installWin.ways[1])
        RunFrames()
        installWin.fullScreen.scripts.OnClick(installWin.fullScreen)
        local zoom = assert(installWin.layoutPreview.zoom)
        assert(zoom:IsShown(), label .. ": zoom did not open before combat")
        local combatCanvasWrites = 0
        local origSetParent, origSetText = installWin.layoutPreview.canvas.SetParent, installWin.layoutPreview.info.SetText
        installWin.layoutPreview.canvas.SetParent = function(s, ...) if combatFlag then combatCanvasWrites = combatCanvasWrites + 1 end return origSetParent(s, ...) end
        installWin.layoutPreview.info.SetText = function(s, ...) if combatFlag then combatCanvasWrites = combatCanvasWrites + 1 end return origSetText(s, ...) end
        -- Simulate combat entry on pre-lockdown edge (UnitAffectingCombat=true, InCombatLockdown=false).
        SetCombatFlag(true)
        EmitEvent("PLAYER_REGEN_DISABLED")
        installWin.layoutPreview.canvas.SetParent, installWin.layoutPreview.info.SetText = origSetParent, origSetText
        assert(not installWin:IsShown() and not zoom:IsShown(),
            label .. ": combat entry did not close installer and zoom")
        assert(combatCanvasWrites == 0, label .. ": zoom OnHide touched canvas parent or info text in combat")
        assert(ListeningFrames("PLAYER_REGEN_DISABLED") == 0 and ListeningFrames("ADDON_LOADED") == 0,
            label .. ": hidden installer retained combat or ADDON_LOADED listeners")
        assert(LiveTimers() == 0, label .. ": combat entry left userdata FinishRepaint timer active")
        -- (c) Refresh / appearance refresh / appearance callback during combat must schedule zero work.
        Suite.Installer.Refresh()
        Suite.InstallerAppearance.Refresh(installWin)
        appearanceAPI.OnAppearanceChanged()
        assert(LiveTimers() == 0 and not installWin:IsShown(),
            label .. ": installer or appearance scheduled work during combat")
        -- (d) Re-open out of combat restores clean operation with single hook reuse,
        -- and combat does not answer a first run: its session.onBack, which ends it, is not called.
        SetCombatFlag(false)
        local backCalls = 0
        assert(Suite.Installer.Open(nil, true, "preMidnight", {
            quick = true,
            frames = { player = {} },
            onBack = function() backCalls = backCalls + 1 end,
        }) == true and installWin:IsShown()
            and ListeningFrames("PLAYER_REGEN_DISABLED") == 1 and appearanceHooks == 1,
            label .. ": reopening after combat did not cleanly rearm listeners without re-hooking")
        -- Combat while the preset is still being read: the frame already asked for reads nothing more.
        assert(LiveTimers() == 1 and not installWin.layoutPreview.layoutScene, label .. ": the preset is not read on a later frame")
        local decodesBefore = decodes
        SetCombatFlag(true)
        EmitEvent("PLAYER_REGEN_DISABLED")
        assert(not installWin:IsShown() and backCalls == 0
            and ListeningFrames("PLAYER_REGEN_DISABLED") == 0 and ListeningFrames("ADDON_LOADED") == 0
            and LiveTimers() == 1,
            label .. ": combat ended the first run or left listeners")
        RunFrames()
        assert(LiveTimers() == 0 and decodes == decodesBefore and not installWin.layoutPreview.layoutScene,
            label .. ": reading a preset went on in combat")
        SetCombatFlag(false)
    end
    MapkoSkin = oldMapkoSkin
    CreateFrame, C_Timer, hooksecurefunc = oldCreate, oldTimer, oldHook
    Suite.Client.IsAddOnLoaded, Suite.Client.isForever, Suite.IsCombatLocked = oldIsLoaded, oldIsForever, oldCombatLocked
    SetCombatFlag(false)
end
print("Suite installer: profiles, module selection, optional scaling, layout, localization and completion passed")
