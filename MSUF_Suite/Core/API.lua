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
--   MaybeShowInstaller(reason)                after MSUF's own first run
--   IsInstallerPending() -> bool              setup not finished yet
--   IsInstallerOpen() -> bool
--   OnMSUFProfileChanged(name, reason)        MSUF switched its profile
--   OnMSUFProfileLifecycle(kind, source, target) -> allowed
--   ApplyFontsFromMSUF()                      MSUF's global font changed
--   ApplyNameplateHighlightsFromMSUF()        MSUF's shared Aggro border changed
--   HasCooldownAnchor() -> bool               the cooldown manager is loaded
--   GetCooldownAnchorFrame(viewerName) -> frame | nil
--   HasColorsCategory() -> bool               the Suite options are loaded
--   BuildColorsCategory(ctx, builder)         MSUF Colors: the Suite category
--   Profiles = { Available, Export, ExportModule, Import, ImportModule,
--                ImportModuleIntoNew }        MSUF's profile import/export
--   GetProfileModules() -> { { id, title }, ... }   in Suite order (new table)
--   IsSkinAddOnEnabled() -> bool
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
function API.GetSetupFramePresets()
    local host, presets = Suite.HostBridge, Suite.Presets
    local profiles = {}
    for _, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        local id = entry[1]
        local compact = id == "modernDark" and presets.Get("ModernDarkUnitFramesCompact") or host.LayoutFrameCompact(id)
        if compact and Suite.Client.isForever and (id == "blizzard" or id == "modernDark"
            or id == "preMidnight" or id == "wayfarer") then
            compact = host.TransformFrameFactory(compact, presets.CopyCombatText, id) or compact
        end
        profiles[#profiles + 1] = {
            key = id, name = entry[2], compact = compact, recommended = Suite.Client.isForever and id == Suite.InstallerProfiles.DefaultLayout,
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
    local ok = Suite.OnMSUFProfileChanged(name, reason)
    if same and ok then
        local controller = Suite.Suite
        local instance = controller.instances.nameplates
        if instance and instance.active and SharesMSUFBars(instance.config) then controller.Apply("nameplates") end
    end
    return ok
end
function API.OnMSUFProfileLifecycle(kind, source, target)
    return Suite.OnMSUFProfileLifecycle(kind, source, target)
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
    Available = function() return Suite.SuiteProfiles.Available() end,
    Export = function(options) return Suite.SuiteProfiles.Export(options) end,
    ExportModule = function(id, options) return Suite.SuiteProfiles.ExportModule(id, options) end,
    Import = function(name, text) return Suite.SuiteProfiles.Import(name, text) end,
    BeginImport = function(text, name) return Suite.SuiteProfiles.BeginImport(text, name) end,
    ImportModule = function(text) return Suite.SuiteProfiles.ImportModule(text) end,
    ImportModuleIntoNew = function(name, text) return Suite.SuiteProfiles.ImportModuleIntoNew(name, text) end,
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

function API.HasUnitFrameTooltipSettings()
    return Suite.Client.AddOnEnabled("MSUF_Suite_Options") and Suite.HostBridge.UnitFrameTooltipAPI() ~= nil
end

function API.OpenUnitFrameTooltipSettings()
    return Suite.HostBridge.OpenUnitFrameTooltipSettings()
end

------------------------------------------------------------------ nameplates
-- MSUF_Suite_Nameplates draws MSUF's interrupt-ready indicator (MSUF.KickReady)
-- while MSUF's "Show on enemy nameplates" switch is on.
function API.HasNameplateKickReady() return Suite.SuiteCatalog.nameplates ~= nil end
function API.GetStutterProbes() return Suite.DevMode.StutterProbes() end

return API
