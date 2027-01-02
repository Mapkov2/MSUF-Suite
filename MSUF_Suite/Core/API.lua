local _, Suite = ...

-- The Suite's documented entry points for MSUF (MSUFSuite.API, version 1):
-- everything an MSUF host calls on the Suite, in one versioned table, so a
-- refactor of the Suite's own modules cannot silently remove a host feature.
-- Hosts prefer this table and keep their by-path reads of MSUFSuite for
-- older Suites, which is why the namespace itself stays published (Startup).
-- Every function looks its owner up when it is called: the load-on-demand
-- options and the cooldown manager module attach later than this file.
--
--   version                                   1
--   StageFactoryReset() -> ok, reason         Menu2 dashboard: factory reset
--   GetOverview() -> table | nil              the dashboard card summary
--   GetChangelog() -> table | nil             the Suite's release history (loads with MSUF_Suite_Options)
--   OpenInstaller(presetKey) -> opened        Suite Setup after Core applied the frames.
--   PreviewSetup(presetKey, request) -> opened    Stage frames and colors until Install.
--     request.factory returns a fresh, private Core profile. Optional unit/group
--     colors are staged. onBack cancels and onInstall ends a successful handoff.
--   OpenAfterUnitFrameSetup(onBack, presetKey) -> opened   Suite Setup after MSUF's own unit frame setup
--   GetSetupFramePresets() -> { { key, name, compact, recommended }, ... }   presetKey is an entry's key
--                                             (presetKey added 2026-12-12, version 1; nil or unknown: the default)
--   GetSetupFramePresetKeys() -> { { key, name, available, recommended }, ... }   availability without decoding
--   GetSetupFramePreset(key) -> { key, name, compact, recommended } | nil         one cached layout on demand
--   MaybeShowInstaller(reason)                after MSUF's own first run
--   IsInstallerPending() -> bool              setup not finished yet
--   IsInstallerOpen() -> bool
--   OnMSUFProfileChanged(name, reason) -> ok, refusal   A skipped sync has no refusal.
--   OnMSUFProfileLifecycle(kind, source, target) -> allowed
--   ApplyFontsFromMSUF()                      MSUF's global font changed
--   ApplyNameplateHighlightsFromMSUF()        MSUF's shared Aggro border changed
--   HasCooldownAnchor() -> bool               the cooldown manager is loaded
--   GetCooldownAnchorFrame(viewerName) -> frame | nil
--   HasColorsCategory() -> bool               the Suite options are loaded
--   BuildColorsCategory(ctx, builder)         MSUF Colors: the Suite category
--   GetPlayerAuraSettingsOpener() -> function | nil   Player > Buffs and Debuffs
--   Profiles = { Available, Export, ExportModule, Import, ImportModule,
--                ImportModuleIntoNew }        MSUF's profile import/export
--   GetProfileModules() -> { { id, title }, ... }   in Suite order (new table)
--   IsSkinAddOnEnabled() -> bool
--   GetLossOfControlPreview() -> frame | nil   skinned sample for the host's Blizzard Edit Mode adapter
--   BindWindowGrip(button)                   track the host resize artwork
--   HasNameplateKickReady() -> bool          the nameplates draw MSUF's interrupt
--                                             indicator (added 2026-10-07, version 1)
--   GetStutterProbes() -> table              Suite slots for MSUF's stutter monitor,
--                                             used only while it runs (added 2026-11-28, version 1)
local API = { version = 1 }
Suite.API = API

------------------------------------------------------------------ dashboard
function API.StageFactoryReset() return Suite.Database.StageFactoryReset() end
function API.GetOverview() return Suite.GetOverview() end
-- Options replaces this reader until its history is first requested.
function Suite.ReadChangelog() return Suite.Changelog end
function API.GetChangelog() return Suite.ReadChangelog() end

------------------------------------------------------------------ setup
function API.PreviewSetup(presetKey, request)
    if type(request) ~= "table" or not Suite.PublicFunction(request.factory) then return false end
    if presetKey ~= "current" and presetKey ~= "default" and not Suite.InstallerProfiles.Find(presetKey) then return false end
    return Suite.Installer.Open(nil, presetKey == "current", presetKey, request)
end
function API.OpenInstaller(presetKey)
    -- Older hosts pass a key only after applying their frame changes.
    if presetKey then return Suite.Installer.OpenKeepingFramesInUse(presetKey) end
    return Suite.Installer.Open()
end
function API.OpenAfterUnitFrameSetup(onBack, presetKey) return Suite.Installer.Open(onBack, nil, presetKey) end
local setupPresetCache = {}
local function SetupPresetSource(id)
    local presets = Suite.Presets
    if id == "modernDark" then return presets.Get("ModernDarkUnitFramesCompact") end
    if presets.IsLayout(id) then return presets.Layout(id, "Frames") end
    return Suite.HostBridge.FactoryFrameCompact(id == "forever")
end
local function SetupPresetCompact(id)
    local source = SetupPresetSource(id)
    if type(source) ~= "string" or source == "" then return nil end
    local model = Suite.InstallerPreviewModel
    local view = model and model.Viewport and model.Viewport()
    local w, h = view and view.width, view and view.height
    local pw, ph, scale = view and view.physicalWidth, view and view.physicalHeight, view and view.scale
    local forever = Suite.Client.isForever == true
    local encode, decode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    local slot = setupPresetCache[id]
    if slot and slot.source == source and slot.forever == forever and slot.encode == encode and slot.decode == decode
        and slot.w == w and slot.h == h and slot.pw == pw and slot.ph == ph and slot.scale == scale then
        return slot.compact
    end
    local compact = Suite.HostBridge.LayoutFrameCompact(id, view, source)
    if type(compact) == "string" and compact ~= "" then
        setupPresetCache[id] = {
            source = source, forever = forever, encode = encode, decode = decode,
            w = w, h = h, pw = pw, ph = ph, scale = scale, compact = compact,
        }
    end
    return compact
end
function API.GetSetupFramePresetKeys()
    local profiles = {}
    local forever = Suite.Client.isForever == true
    local defaultLayout = forever and Suite.InstallerProfiles.DefaultLayout or nil
    local hasCodec = Suite.PublicFunction(MSUF_TryDecodeCompactString) and Suite.PublicFunction(MSUF_EncodeCompactTable)
    for _, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        local id = entry[1]
        local source = SetupPresetSource(id)
        local available = hasCodec ~= nil and type(source) == "string" and source ~= ""
        profiles[#profiles + 1] = {
            key = id, name = entry[2], available = available,
            recommended = id == defaultLayout,
        }
    end
    return profiles
end
function API.GetSetupFramePreset(key)
    if type(key) ~= "string" then return nil end
    local defaultLayout = Suite.Client.isForever and Suite.InstallerProfiles.DefaultLayout or nil
    for _, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        if entry[1] == key then
            return {
                key = key, name = entry[2], compact = SetupPresetCompact(key),
                recommended = key == defaultLayout,
            }
        end
    end
    return nil
end
function API.GetSetupFramePresets()
    local profiles = {}
    local defaultLayout = Suite.Client.isForever and Suite.InstallerProfiles.DefaultLayout or nil
    for _, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        local id = entry[1]
        profiles[#profiles + 1] = {
            key = id, name = entry[2], compact = SetupPresetCompact(id),
            samples = Suite.Presets.samples, recommended = id == defaultLayout,
        }
    end
    return profiles
end
function API.MaybeShowInstaller(reason) return Suite.Installer.MaybeShow(reason) end
function API.IsInstallerPending() return Suite.Installer.IsFirstRunPending() end
function API.IsInstallerOpen() return Suite.Installer.IsOpen() end

------------------------------------------------------------------ MSUF state
-- Whether a plate type follows MSUF's bar look (its own bar look switch is off).
local function SharesMSUFBars(config)
    local Kinds = Suite.NameplateKinds
    for _, kind in ipairs(Kinds.List) do
        if not config[Kinds.Key(kind, "barsOverride")] then return true end
    end
    return false
end
function API.OnMSUFProfileChanged(name, reason)
    local same = Suite.Database.GetActiveProfileName() == name
    local ok, refusal = Suite.OnMSUFProfileChanged(name, reason)
    if same and ok then
        local controller = Suite.Suite
        local instance = controller.instances.nameplates
        if instance and instance.active and SharesMSUFBars(instance.config) then controller.Apply("nameplates") end
    elseif ok then
        Suite.HostBridge.RestartHistory()
    end
    if ok == false then return false, refusal end
    return ok
end
function API.OnMSUFProfileLifecycle(kind, source, target, framesOnly)
    return Suite.OnMSUFProfileLifecycle(kind, source, target, framesOnly)
end
-- Core/NameplateText.lua is loaded before this public capability is published.
function API.HasNameplateFonts() return true end
function API.ApplyFontsFromMSUF(force) return Suite.Suite.ApplyGlobalFont(force) end

function API.ApplyNameplateHighlightsFromMSUF()
    local controller = Suite.Suite
    local instance = controller.instances.nameplates
    if instance and instance.active and instance.AggroHighlightSettingChanged
        and instance:AggroHighlightSettingChanged() then
        controller.Apply("nameplates")
    end
end

------------------------------------------------------------------ cooldown anchor
-- MSUF_Suite_CooldownManager publishes Suite.CooldownManager when it loads.
function API.HasCooldownAnchor() return Suite.CooldownManager ~= nil end
function API.GetCooldownAnchorFrame(viewerName)
    local manager = Suite.CooldownManager
    if manager then return manager.GetAnchorFrame(viewerName) end
    return nil
end

------------------------------------------------------------------ options
-- MSUF_Suite_Options (load-on-demand) publishes Suite.Options when it loads.
function API.HasColorsCategory() return Suite.Options ~= nil end
function API.BuildColorsCategory(ctx, builder, id) return Suite.Options.BuildColorsCategory(ctx, builder, id) end

------------------------------------------------------------------ profiles
API.Profiles = {
    CaptureBindings = function() return Suite.ProfileClients.ProfileBindings() end,
    OfferBindings = function(keys) return keys ~= nil and Suite.ProfileClients.ProfileBindings(keys) or false end,
    Available = function() return Suite.SuiteProfiles.Available() end,
    Export = function(options) return Suite.SuiteProfiles.Export(options) end,
    ExportModule = function(id, options) return Suite.SuiteProfiles.ExportModule(id, options) end,
    Import = function(name, text, bindings) return Suite.SuiteProfiles.Import(name, text, bindings) end,
    BeginImport = function(text, name, bindings) return Suite.SuiteProfiles.BeginImport(text, name, bindings) end,
    ImportModule = function(text, bindings) return Suite.SuiteProfiles.ImportModule(text, bindings) end,
    ImportModuleIntoNew = function(name, text, bindings) return Suite.SuiteProfiles.ImportModuleIntoNew(name, text, bindings) end,
}

function API.GetProfileModules()
    local modules, catalog = {}, Suite.SuiteCatalog
    for _, id in ipairs(Suite.SuiteOrder) do
        local spec = catalog[id]
        if spec then modules[#modules + 1] = { id = id, title = spec.title } end
    end
    return modules
end

function API.BindWindowGrip(button) Suite.WindowGrip.Bind(button) end

function API.IsSkinAddOnEnabled() return Suite.Client.AddOnEnabled("MSUF_Suite_Skin") == true end

function API.GetLossOfControlPreview()
    local skin = Suite.Skin.LoadedEngine()
    if skin then return skin.SemanticHUD.GetAlertEditPreview() end
end

function API.HasUnitFrameTooltipSettings()
    return Suite.Client.AddOnEnabled("MSUF_Suite_Options") and Suite.HostBridge.UnitFrameTooltipAPI() ~= nil
end

function API.OpenUnitFrameTooltipSettings()
    return Suite.HostBridge.OpenUnitFrameTooltipSettings()
end

local function OpenPlayerAuraSettings()
    return Suite.Menu.Open("suite_qualityOfLife", "playerAuras")
end

function API.GetPlayerAuraSettingsOpener()
    if Suite.Client.AddOnEnabled("MSUF_Suite_Options") and Suite.Suite.Availability("playerAuras") then
        return OpenPlayerAuraSettings
    end
end

------------------------------------------------------------------ nameplates
-- MSUF_Suite_Nameplates draws MSUF's interrupt-ready indicator (MSUF.KickReady)
-- while MSUF's "Show on enemy nameplates" switch is on.
function API.HasNameplateKickReady() return Suite.SuiteCatalog.nameplates ~= nil end
function API.GetStutterProbes() return Suite.DevMode.StutterProbes() end

return API
