local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Lifecycle, the preview mode and the exports that use controller
-- state. The work itself is split along its seams, each file loading before
-- this one:
--  Flush.lua     one dirty mask with a prebuilt next-frame flush
--  Settings.lua  the settings reader and the first-run capture
--  Events.lua    the event map, spec detection, the assisted-combat source
--                and the combat edges
-- The movers and the exports for the options page and MSUF are in Exports.lua.
--
-- Refresh runs on every setting change (slider ticks included). It reads the
-- flat settings into per-bar views in place, bumps the generation of each
-- group that changed and marks only the work that setting needs; the flush
-- then runs it in dependency order.
local M = C.M
local ID = "cooldownManager"
local type = type
local wipe = C.wipe
local Dispatch = S.Dispatch
local Flush, Settings, Events = C.Flush, C.Settings, C.Events
local dirty = Flush.dirty
local Schedule, Pending, ResetDirty, ForgetPlans = Flush.Schedule, Flush.Pending, Flush.Reset, Flush.Forget
local ReadGlobals, ReadViews, DecodeData = Settings.ReadGlobals, Settings.ReadViews, Settings.DecodeData
local UpdateSpec = Events.UpdateSpec
local first, optionsPreview = true, false

-- An editor can inspect the module while it is off. Native catalog changes
-- then only invalidate the snapshot; its next read rebuilds once, outside
-- combat. No catalog queries, timers or runtime refreshes run in this watcher.
local coldFrame, coldWatching, coldDirty
local COLD_EVENTS = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "COOLDOWN_VIEWER_DATA_LOADED",
    "COOLDOWN_VIEWER_TABLE_HOTFIXED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED",
    "PLAYER_EQUIPMENT_CHANGED", "PLAYER_ENTERING_WORLD", "SPELL_UPDATE_ICON" }
local COLD_CALLBACKS = { "CooldownViewerSettings.OnPendingChanges", "CooldownViewerSettings.OnHide",
    "CooldownViewerSettings.OnDataChanged" }
local function InvalidateCold() coldDirty = true end
local function WatchCold()
    if coldWatching then return end
    coldWatching, coldDirty = true, true
    if not coldFrame then
        coldFrame = S.CreateFrame("Frame")
        coldFrame:SetScript("OnEvent", InvalidateCold)
    end
    for i = 1, #COLD_EVENTS do
        local event = COLD_EVENTS[i]
        if NS.Client.SupportsEvent(event) then coldFrame:RegisterEvent(event) end
    end
    for i = 1, #COLD_CALLBACKS do
        EventRegistry:RegisterCallback(COLD_CALLBACKS[i], InvalidateCold, coldFrame)
    end
end
local function ReleaseCold()
    if not coldWatching then return end
    coldWatching, coldDirty = false, true
    coldFrame:UnregisterAllEvents()
    for i = 1, #COLD_CALLBACKS do EventRegistry:UnregisterCallback(COLD_CALLBACKS[i], coldFrame) end
end

------------------------------------------------------------------ preview mode
local function PreviewChanged()
    dirty.resolve, dirty.cooldowns, dirty.effects, dirty.layout, dirty.visibility = true, true, true, true, true
    -- All glows only in combat leaves aura glows on in the preview: the aura
    -- buttons take that through a structural sync of every bar.
    if C.state.allGlowsCombat then
        local slots = NS.CDM.SLOTS
        for i = 1, #slots do Flush.sync[slots[i].key] = true end
    end
    Schedule()
end
-- MSUF Edit Mode wins over the options page; both suspend the bar rules.
local function ApplyPreview()
    local mode = (S.editMode == true and "edit") or (optionsPreview and "options") or nil
    local before = C.Preview.mode
    if C.Preview.SetMode(mode) then
        PreviewChanged()
    elseif mode and mode ~= before and C.Preview.editor then
        C.Preview.PaintLabels(true)
    end
end

------------------------------------------------------------------ lifecycle
function M:Enable()
    ReleaseCold()
    Events.EnterWorld()
    C.Layout.InvalidateScale()
    C.Resolve.SpellsChanged()
    first = true
    Settings.BeginCapture(self.config)
    C.Native.WatchApex(self.context)
    self.context:Callback("CooldownViewerSettings.OnDataChanged", Events.OnDataChanged)
    self.context:Callback("CooldownViewerSettings.OnPendingChanges", Events.OnLayoutChanged)
    self.context:Callback("CooldownViewerSettings.OnHide", Events.OnLayoutChanged)
    -- The suite action bars started, stopped or changed their form pages:
    -- the key texts they answered are stale.
    self.context:Callback("MSUFSuite.ActionBars.BindingsChanged", Events.OnActionBars)
    -- The suite action bars paged bar 1 themselves (target or modifier
    -- paging): glows on its buttons may describe the previous page.
    self.context:Callback("MSUFSuite.ActionBars.ActionsChanged", Events.OnActionPage)
    self.context:Callback("AssistedCombatManager.OnSetUseAssistedHighlight", Events.OnAssistPolicyChanged)
    -- MSUF's default icon skin changed: Refresh reads every bar's look again.
    NS.HostBridge.WatchIconSkins("cooldownManager", true)
    self:Refresh()
end

function M:Refresh()
    local config = self.config
    Settings.BeginCapture(config)
    local all = first
    first = false
    -- Values still waiting to be written (Settings.Source) stay on screen.
    local source = Settings.Source(config)
    local text = ReadGlobals(source, all)
    ReadViews(source, all, text)
    -- MSUF's Width mode bars measure the anchored bars with their skin.
    Events.WatchScale(C.Layout.FitAnchors())
    DecodeData(config)
    if source.multiDotEnabled or C.MultiDot.enabled or C.MultiDot.conditions then C.MultiDot.Refresh(source) end
    if all then dirty.catalog, dirty.resolve, dirty.layout, dirty.visibility, dirty.events, dirty.keybinds = true, true, true, true, true, true end
    C.PressBridge()
    ApplyPreview()
    C.Pulse.Edit()
    C.Effects.RecommendationWatchAnchor()
    C.Effects.RecommendationVisibility()
    C.Effects.Recommendation()
    C.KickMark.Rebuild()
    if C.Preview.mode then C.Preview.PaintLabels() end
    if not Settings.CaptureWaiting() then
        C.Native.Apply()
        Settings.SyncViewerOffset()
        -- An activation reads its specialization in the catalog pass
        -- (Events.lua CatalogUnit), which places the bars for it.
        if not all then Settings.SpecPositions() end
    end
    if S.editMode then
        C.Layout.ForgetAnchors()
        dirty.layout = true
    end
    Events.CoreEvents()
    if all and NS.startingBeforeLockdown and not NS.IsCombatLocked() then
        Flush.Now()
    elseif Pending() then
        Schedule()
    end
end

-- The next activation starts from a clean slate.
local function ForgetState()
    wipe(C.plans)
    wipe(C.entries)
    wipe(C.Layout.dirty)
    ForgetPlans()
    C.Index.Rebuild()
    ResetDirty()
end

function M:HideEditPreview()
    if C.MultiDot.enabled then C.MultiDot.HideEdit() end
    C.Pulse.Edit()
end

-- The options page's preview request outlives a disable: the page turns it
-- off when it closes, and a re-enable while it is open applies it again.
-- Each release step runs isolated (Dispatch), as Context:Release does: one
-- that raises is reported and every later step still runs.
function M:Disable()
    if C.MultiDot.enabled or C.MultiDot.conditions then Dispatch(C.MultiDot.Release) end
    Dispatch(C.DisplayRules.Release)
    Dispatch(C.PressBridge)
    Dispatch(C.Preview.SetMode, nil)
    Dispatch(C.Preview.ReleaseAll)
    Dispatch(Settings.ForgetCapture)
    Dispatch(C.Alerts.ReleaseAll)
    Dispatch(C.Auras.ReleaseAll)
    Dispatch(C.ActionGlows.Release)
    Dispatch(C.Effects.ReleaseAll)
    Dispatch(C.Icons.ReleaseAll)
    Dispatch(C.Layout.HideAll)
    Dispatch(C.Visibility.ReleaseAll)
    Dispatch(C.Native.Release)
    Dispatch(C.Keybinds.Clear)
    Dispatch(Events.Release, self.context)
    Dispatch(ForgetState)
    NS.HostBridge.WatchIconSkins("cooldownManager", false)
    Events.WatchScale(false)
    first = true
end

------------------------------------------------------------------ exports that use controller state
-- The spec export is in Events.lua, the other exports (options page, MSUF)
-- are in Exports.lua.

-- A loaded but inactive module answers from a cold snapshot of the saved
-- settings. Native changes mark it stale; repeated reads reuse it until an
-- input moves. A read in combat leaves the stale work for the next safe read.
function C.Cold()
    if M.active then return end
    WatchCold()
    local config = S.Config(ID)
    if type(config) ~= "table" then return end
    local text = ReadGlobals(config, false)
    ReadViews(config, false, text)
    DecodeData(config)
    UpdateSpec()
    local catalog = C.Catalog
    if not NS.IsCombatLocked() and (coldDirty or catalog.generation == 0 or catalog.specTag ~= C.state.specTag) then
        local generation = catalog.generation
        catalog.Rebuild()
        -- Not-ready data (or a raising read) must never become a clean cache.
        coldDirty = catalog.generation == generation
    end
    if dirty.resolve then C.state.entryGen = (C.state.entryGen or 0) + 1 end
    ResetDirty()
end

-- The options page keeps every bar visible while it is open. A request made
-- while the module is off is kept and applies once it is enabled; the
-- result says whether the preview runs now.
function S.CooldownManagerSetPreview(on, select, editor)
    on = on == true
    if on and NS.InCombat() then return false end
    C.Preview.LabelBars(on and select or nil, on and editor or nil)
    if optionsPreview ~= on then
        optionsPreview = on
        if M.active then
            ApplyPreview()
            C.Effects.Recommendation()
        end
    end
    return M.active == true or not on
end

S.Install(ID, M)
