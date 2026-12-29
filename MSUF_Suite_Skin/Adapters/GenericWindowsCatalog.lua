local _, NS = ...

-- GenericWindows catalog entries (see GenericWindows.lua): the reviewed
-- Blizzard catalog, load-on-demand waiting, per-entry status and disable.
local GenericWindows = NS.GenericWindows
-- GenericWindows.lua's private helpers. This is their last reader
-- (GenericWindowsFrames.lua loads before it), so they are taken off NS
-- again: nothing internal stays reachable through _G.MapkoSkin.
local Shared = NS.GenericWindowsShared
NS.GenericWindowsShared = nil

local Kit = NS.AdapterKit
local Safety = NS.Safety

local DEFAULT_OWNER = Shared.DEFAULT_OWNER
local OwnerState = Shared.OwnerState
local OwnerKey = Shared.OwnerKey
local CanSkin = Shared.CanSkin
local CatalogMode = Shared.CatalogMode
local ApplyFrameNow = Shared.ApplyFrameNow
local PaintParchmentLabels = Shared.PaintParchmentLabels
local frameStates, OwnedMode, RootSpec = Shared.frameStates, Shared.OwnedMode, Shared.RootSpec

-- A bag shell the running Bags module paints (SuiteOwnership). The skin keeps
-- it cold: no opening pass, show hook or item refresh. Fonts and Blizzard
-- gold text still reach it through their global FontObjects.
local function OwnedBagShell(frame)
    local ownership = NS.SuiteOwnership
    if not ownership.IsBagShell(frame) or not ownership.Owns("bagWindows") then return false end
    local state = frameStates[frame]
    if state and state.active and state.rootSurfaceAttached then
        NS.Surface.SetVisible(frame, false)
        state.bagPass, state.rootSurfaceAttached, state.preparedShell = nil, false, nil
    end
    return true
end

local DeactivateOwner = Shared.DeactivateOwner

local entryStatus = {}
local entryOwners = {}

-- LoD handling uses one dormant dispatcher. It is registered only while at
-- least one catalog addon is outstanding, then unregistered immediately.
local pendingAddons = {}
local pendingAddonCount = 0
local loadFrame = CreateFrame("Frame")

local function IsAddonLoaded(addon)
    return type(addon) ~= "string" or addon == "" or NS.Client.IsAddOnLoaded(addon)
end

local function ById(left, right)
    return left.id < right.id
end

-- The catalog is static after load, so its glass-ready generic entries are
-- collected and sorted once.
local catalogEntries
local noEntries = {}

local function CatalogEntries()
    if catalogEntries then return catalogEntries end
    local catalog = NS.BlizzardCatalog
    local entries = {}
    for _, entry in ipairs(catalog.entries) do
        if type(entry.id) == "string" and entry.skipGeneric ~= true
            and catalog.IsEntryGlassReady(entry) then
            entries[#entries + 1] = entry
        end
    end
    table.sort(entries, ById)
    catalogEntries = entries
    return entries
end

local function ResolveFrame(value)
    if type(value) == "string" then
        return _G[value]
    end
    if type(value) == "table" or type(value) == "userdata" then
        return value
    end
    return nil
end

local ApplyEntryIsolated

local function AddPending(entry, owner)
    local addon = entry.addon
    if type(addon) ~= "string" or addon == "" or IsAddonLoaded(addon)
        or NS.Client.HasAddOn(addon) == false then
        return false
    end
    local bucket = pendingAddons[addon]
    if not bucket then
        bucket = {}
        pendingAddons[addon] = bucket
        pendingAddonCount = pendingAddonCount + 1
    end
    bucket[entry.id .. ":" .. OwnerKey(owner)] = { entry = entry, owner = owner }
    loadFrame:RegisterEvent("ADDON_LOADED")
    return true
end

local function Enabled()
    if not NS.DB then
        return true
    end
    return NS.DB.enabled ~= false and NS.DB.blizzardWindowsEnabled ~= false
        and (not NS.DB.skins or NS.DB.skins.blizzardWindows ~= false)
end

local categoryOrder = {
    "character", "inventory", "npc", "quest", "social", "group",
    "profession", "economy", "journal", "map", "calendar", "utility",
    "item-service", "expansion", "housing", "hud", "tutorial",
}

local metricTotalKeys = { "nodes", "surfaces", "controls", "scrollBars", "protected", "errors" }
local countedMetricKeys = { "surfaces", "controls", "scrollBars", "nodes", "fullscreenGuarded", "errors" }

function GenericWindows.IsCategoryEnabled(category)
    local categories = NS.DB and NS.DB.skinCategories
    return type(category) ~= "string" or not categories or categories[category] ~= false
end

local function SetEntryStatus(entry, owner, state)
    entryStatus[entry.id] = { state = state, frames = 0, owner = owner }
end

-- A Suite module that replaces this entry's surface keeps it while it runs
-- (Core/SuiteOwnership.lua).
local function SuiteOwnsEntry(entry)
    local ownership = NS.SuiteOwnership
    local surface = ownership.EntrySurface(entry.id)
    return surface ~= nil and ownership.Owns(surface)
end

-- Why an entry cannot be applied now, or nil when it can.
local function EntryBlocker(entry, owner)
    if not Enabled() then
        SetEntryStatus(entry, owner, "disabled")
        return "disabled"
    end
    if not GenericWindows.IsCategoryEnabled(entry.category) or SuiteOwnsEntry(entry) then
        SetEntryStatus(entry, owner, "disabled")
        entryOwners[entry.id] = owner
        return "disabled"
    end
    if entry.addon and NS.Client.HasAddOn(entry.addon) == false then
        SetEntryStatus(entry, owner, "unavailable")
        return "unavailable"
    end
    if entry.addon and not IsAddonLoaded(entry.addon) then
        AddPending(entry, owner)
        SetEntryStatus(entry, owner, "waiting")
        entryOwners[entry.id] = owner
        return "waiting"
    end
    return nil
end

local function AddMetrics(totals, metrics)
    for index = 1, #metricTotalKeys do
        local key = metricTotalKeys[index]
        totals[key] = totals[key] + (metrics[key] or 0)
    end
    if metrics.fullscreenGuarded == true then
        totals.fullscreenGuarded = totals.fullscreenGuarded + 1
    end
    totals.truncated = totals.truncated or metrics.truncated == true
end

local DeferredEntryFrame, DeferEntryFrame, QueueEntryFrame

local function EntryRequest(entry, owner)
    local ownerState = OwnerState(owner)
    ownerState.active = true
    local requests = ownerState.catalogRequests
    if not requests then
        requests = {}
        ownerState.catalogRequests = requests
    end
    local request = requests[entry.id]
    if not request then
        request = { ownerState = ownerState, owner = owner, jobs = {} }
        requests[entry.id] = request
    end
    request.entry, request.frames, request.complete, request.error = entry, {}, false, false
    return request
end

local function CopyFrameMetrics(result, metrics)
    for index = 1, #metricTotalKeys do
        local key = metricTotalKeys[index]
        result[key] = metrics and metrics[key] or 0
    end
    result.fullscreenGuarded = metrics and metrics.fullscreenGuarded == true or false
    result.truncated = metrics and metrics.truncated == true or false
end

local function StoreFrameResult(request, index, applied, reason, metrics)
    local result = request.frames[index]
    if not result then
        result = {}
        request.frames[index] = result
    end
    result.applied, result.reason = applied, reason
    CopyFrameMetrics(result, metrics)
end

-- The catalog and ContainerFrame.OpenBag see the same native shell, in either
-- order. Keep only its public metric counts. Pooled slots and shared controls
-- are updated separately by CommonMenus after Blizzard generates the bag.
local bagMode = CatalogMode(nil)
function GenericWindows.ApplyBagShell(frame, owner)
    -- Bags paints this shell; the skin keeps no pass or state on it.
    if OwnedBagShell(frame) then return true, "owned", nil end
    if NS.IsCombatLocked() then return ApplyFrameNow(frame, owner, bagMode) end
    local generation = Kit.SkinGeneration()
    local state = frameStates[frame]
    local pass = state and state.bagPass
    if pass and pass.generation == generation and state.active and state.owner == owner
        and state.mode == OwnedMode(frame, bagMode) then return true, "applied", pass end
    local ok, reason, metrics = GenericWindows.ApplyFrame(frame, owner, bagMode)
    if ok then
        pass = pass or {}
        CopyFrameMetrics(pass, metrics)
        pass.generation = generation
        frameStates[frame].bagPass = pass
    end
    return ok, reason, metrics
end

local function ApplyCatalogFrame(entry, frameValue, frame, owner, mode)
    if entry.id == "inventory" and mode == bagMode and type(frameValue) == "string"
        and (frameValue == "ContainerFrameCombinedBags" or frameValue:match("^ContainerFrame%d+$")) then
        return GenericWindows.ApplyBagShell(frame, owner)
    end
    return ApplyFrameNow(frame, owner, mode)
end

-- Entries whose own adapters run after the generic pass and keep combat
-- rules of their own.
local ownCombatEntries = { ["macros"] = true, ["chat-configuration"] = true, ["catalog-shop"] = true }

-- True when a pass in combat left work that only the full pass after combat
-- does: an implicitly protected object refused (Safety.ImplicitRefusals; it
-- covers the traversal, named controls and every helper's protection check),
-- the window chrome and primary button (both skip combat), window controls
-- (metrics.windowControls), an entry adapter with its own combat rules, or a
-- pass that failed. Otherwise the combat pass already painted all the full
-- pass would paint.
local function LeftForCombat(entry, mode, ok, metrics, refusals)
    if not ok or Safety.ImplicitRefusals() ~= refusals or ownCombatEntries[entry.id] then return true end
    if mode.windowChrome or mode.primaryButton or mode.nativeListChrome or mode.flightMapChrome then return true end
    return metrics.windowControls == true
end

-- A shell of known size uses only its existing root. Its native fields, LoD
-- content, pooled rows and control geometry still resolve at first reveal.
local function PrepareHiddenShell(frame, owner, mode)
    if NS.IsCombatLocked() then return end
    mode = OwnedMode(frame, mode)
    if mode.rootSurface == false or mode.accentOnly or mode.preserveRootArt or mode.listItem
        or mode.role and mode.role ~= "shell" and mode.role ~= "panel" and mode.role ~= "popup" then return end
    if Kit.WindowShellFits(frame) ~= true then return end
    local state = frameStates[frame]
    if state and state.active and state.owner ~= owner then return end
    if not NS.Surface.Ensure(frame, RootSpec(mode, mode.allowImplicitProtected == true), true) then return end
    state = state or {}
    state.owner, state.active, state.rootSurfaceAttached, state.preparedShell = owner, true, true, true
    frameStates[frame] = state
    local ownerState = OwnerState(owner)
    ownerState.surfaces[frame], ownerState.frames[frame] = true, true
end

local function WindowSizeRecovered(request, index)
    local result = request.frames[index]
    if not result or not request.ownerState.active then return end
    result.pending = true
    DeferredEntryFrame(request, index)
end

local function FinishSpecificFrame(request, entry, owner, frame, ok)
    -- Preserve the Macro adapter's specific artwork after this root's pass.
    if entry.id == "macros" then NS.MacroWindow.Apply(frame, owner) end
    if entry.id == "chat-configuration" and ok and NS.ChatConfigSkin.Apply(frame, owner) then
        request.ownerState.chatConfig = true
    end
end

local function SkipEntryFrame(request, index, entry, frame, frameValue)
    -- Bags paints this shell (SuiteOwnership): no show hook, prepared surface
    -- or pass. Window focus keeps it as a plain root rectangle.
    if entry.id == "inventory" and OwnedBagShell(frame) then
        StoreFrameResult(request, index, true, "owned")
        return true
    end
    if NS.IsCombatLocked() and not CanSkin(frame) then
        StoreFrameResult(request, index, false, "waiting")
        DeferEntryFrame(request, index)
        return true
    end
    if frameValue == "ItemRefTooltip" and entry.id == "item-reference-tooltips"
        or frameValue == "LossOfControlFrame" and entry.id == "hud-core-alerts" then
        -- Keep catalog tracking, but leave the alert's text and art to SemanticHUD.
        StoreFrameResult(request, index, true)
        return true
    end
end

local function PaintEntryFrame(request, index, prepareHidden)
    local entry, owner = request.entry, request.owner
    local frameValue = entry.frames[index]
    local frame = ResolveFrame(frameValue)
    if not frame then
        StoreFrameResult(request, index, false, "missing")
        return
    end
    request.frames[index] = request.frames[index] or {}
    request.frames[index].pending = nil
    NS.WindowControls.TrackFocus(frame, owner)
    if SkipEntryFrame(request, index, entry, frame, frameValue) then return end
    local frameMode = type(entry.frameModes) == "table"
        and type(frameValue) == "string" and entry.frameModes[frameValue] or nil
    local mode = CatalogMode(frameMode or entry.mode)
    local refusals = NS.IsCombatLocked() and Safety.ImplicitRefusals()
    if entry.id == "catalog-shop" then
        NS.CatalogShopMotion.Apply(frame, owner)
    elseif not mode.nativeListChrome and entry.category ~= "hud" and mode.rootSurface ~= false
        and (mode.role == nil or mode.role == "shell" or mode.role == "panel") then
        GenericWindows.PrepareWindowMotion(frame, owner)
    end
    -- Only an unprotected window root waits for its OnShow. HUD and protected roots
    -- (EncounterTimeline, encounter warnings, ExtraActionBar, TargetFrame ...) show
    -- mostly in combat, where they cannot be painted: a deferral woke in combat and
    -- re-armed after every combat. They are decided now, as before deferral.
    local afterShow = entry.id == "mail" or (frameValue == "AuctionHouseFrame" and IsAddonLoaded("Auctionator"))
    if entry.category ~= "hud" and CanSkin(frame)
        and Kit.DeferHidden(frame, request, afterShow and QueueEntryFrame or DeferredEntryFrame, request, index) then
        if prepareHidden then PrepareHiddenShell(frame, owner, mode) end
        StoreFrameResult(request, index, false, "waiting")
        return
    end
    local previous = frameStates[frame]
    if previous and previous.preparedShell and previous.owner == owner and Kit.WindowShellFits(frame) ~= true then
        if NS.IsCombatLocked() then
            StoreFrameResult(request, index, false, "waiting")
            DeferEntryFrame(request, index)
            return
        end
        Kit.WaitForWindowSize(frame, request, WindowSizeRecovered, request, index)
    end
    local ok, reason, metrics = ApplyCatalogFrame(entry, frameValue, frame, owner, mode)
    StoreFrameResult(request, index, ok, reason, metrics)
    if ok and mode.nativeListChrome and NS.TrainerCollections.Apply(frame, owner, entry.id) then
        request.ownerState.nativeListChrome = true
    end
    if ok and mode.flightMapChrome and NS.FlightMapChrome.Apply(frame, owner) then
        request.ownerState.flightMapChrome = true
    end
    if ok and mode.parchmentLabels and not metrics.fullscreenGuarded then
        PaintParchmentLabels(frame, owner, mode.parchmentLabels)
    end
    -- Paint safe cosmetics now; finish protected descendants and window controls
    -- once after combat, or on the next show if the window has closed again.
    -- A pass that combat held nothing back from is complete: the end of
    -- combat by itself repeats no scan or paint.
    if NS.IsCombatLocked() and LeftForCombat(entry, mode, ok, metrics, refusals) then
        DeferEntryFrame(request, index)
    end
    FinishSpecificFrame(request, entry, owner, frame, ok)
end

local function SummarizeEntry(request)
    local applied, failed, protected, waiting = 0, 0, 0, 0
    local totals = {
        nodes = 0, surfaces = 0, controls = 0, scrollBars = 0,
        protected = 0, errors = 0, fullscreenGuarded = 0, truncated = false,
    }
    for _, result in ipairs(request.frames) do
        if result.applied then applied = applied + 1
        elseif result.reason == "waiting" then waiting = waiting + 1
        else failed = failed + 1 end
        if result.reason == "protected" then protected = protected + 1 end
        AddMetrics(totals, result)
    end
    local state
    if not request.complete or request.error then state = "error"
    elseif applied == 0 and waiting > 0 then state = "waiting"
    elseif applied > 0 and failed == 0 and waiting == 0 and totals.fullscreenGuarded == 0 then state = "applied"
    elseif applied > 0 then state = "partial"
    elseif protected > 0 then state = "protected"
    else state = "missing" end
    entryStatus[request.entry.id] = { state = state, frames = applied, failed = failed,
        owner = request.owner, metrics = totals }
    entryOwners[request.entry.id] = request.owner
    return applied > 0 or waiting > 0, state
end

local function FrameJob(request, index)
    local job = request.jobs[index]
    if not job then
        job = { key = "generic-entry-frame:" .. request.entry.id .. ":" .. OwnerKey(request.owner) .. ":" .. index }
        job.run = function()
            request.ownerState.deferred[job.key] = nil
            DeferredEntryFrame(request, index)
        end
        request.jobs[index] = job
    end
    return job
end

-- MailFrame_Show still has its protected reading emote to run after OnShow.
-- Auctionator adds its embedded pages later in the same auctioneer interaction.
QueueEntryFrame = function(request, index)
    local job = FrameJob(request, index)
    if job.scheduled then return end
    job.scheduled = true
    if not job.afterShow then
        job.afterShow = function()
            job.scheduled = nil
            DeferredEntryFrame(request, index)
        end
    end
    C_Timer.After(0, job.afterShow)
end

DeferEntryFrame = function(request, index)
    local job = FrameJob(request, index)
    request.frames[index].pending = true
    request.ownerState.deferred[job.key] = true
    NS.CombatGate.RunOrDefer(job.key, job.run)
end

local function RefreshEntryFrame(request, index)
    if not request.ownerState.active then return end
    local result, entry = request.frames[index], request.entry
    if not result or (result.reason ~= "waiting" and not result.pending) then return end
    if not Enabled() or not GenericWindows.IsCategoryEnabled(entry.category) or SuiteOwnsEntry(entry) then
        SetEntryStatus(entry, request.owner, "disabled")
        return
    end
    PaintEntryFrame(request, index)
    SummarizeEntry(request)
end

DeferredEntryFrame = function(request, index)
    if not Kit.Isolate(RefreshEntryFrame, request, index) then
        request.error = true
        SetEntryStatus(request.entry, request.owner, "error")
    end
end

function GenericWindows.ApplyEntry(entry, owner)
    owner = owner or DEFAULT_OWNER
    if type(entry) ~= "table" or type(entry.id) ~= "string" then return false, "invalid" end
    local blocker = EntryBlocker(entry, owner)
    if blocker then return false, blocker end
    local request = EntryRequest(entry, owner)
    local frames = type(entry.frames) == "table" and entry.frames or noEntries
    for index = 1, #frames do PaintEntryFrame(request, index, true) end
    request.complete = true
    return SummarizeEntry(request)
end

-- Each catalog entry is its own error boundary: an entry that raises is
-- reported, marked "error", and the remaining entries still apply.
ApplyEntryIsolated = function(entry, owner)
    if not Kit.Isolate(GenericWindows.ApplyEntry, entry, owner) then
        SetEntryStatus(entry, owner, "error")
        entryOwners[entry.id] = owner
    end
end

-- A combat login can precede the regular catalog pass. Arm the two enabled
-- interaction entries once; their normal show/LoD paths own the paint.
local interactionRoots = { "GossipFrame", "MailFrame" }
function GenericWindows.PrepareInteractionWindows(owner)
    if not Enabled() then return end
    for _, name in ipairs(interactionRoots) do
        local entry = NS.BlizzardCatalog.FindByFrame(name)
        if entry and GenericWindows.IsCategoryEnabled(entry.category) and not entryStatus[entry.id] then
            ApplyEntryIsolated(entry, owner)
            if name == "GossipFrame" and QuestFrame and NS.QuestWindow.Activate(QuestFrame, owner) then
                OwnerState(owner).questWindow = QuestFrame
            end
        end
    end
end

function GenericWindows.ScheduleLoadOnDemand(owner)
    owner = owner or DEFAULT_OWNER
    if not Enabled() then
        return 0
    end

    local scheduled = 0
    local entries = CatalogEntries()
    for index = 1, #entries do
        local entry = entries[index]
        if GenericWindows.IsCategoryEnabled(entry.category)
            and entry.addon and not IsAddonLoaded(entry.addon) and AddPending(entry, owner) then
            SetEntryStatus(entry, owner, "waiting")
            entryOwners[entry.id] = owner
            scheduled = scheduled + 1
        end
    end
    return scheduled
end

function GenericWindows.GetCategories()
    local counts = {}
    for index = 1, #categoryOrder do
        counts[categoryOrder[index]] = { id = categoryOrder[index], groups = 0, frames = 0 }
    end
    local entries = CatalogEntries()
    for index = 1, #entries do
        local entry = entries[index]
        local item = counts[entry.category]
        if item then
            item.groups = item.groups + 1
            item.frames = item.frames + #(entry.frames or noEntries)
        end
    end
    local result = {}
    for index = 1, #categoryOrder do
        result[#result + 1] = counts[categoryOrder[index]]
    end
    return result
end

function GenericWindows.SetCategoryEnabled(category, enabled)
    if NS.IsCombatLocked() or not NS.Defaults.skinCategories[category] then
        return false
    end
    NS.DB.skinCategories[category] = enabled == true
    local refreshed = NS.Adapters.Refresh("blizzardWindows")
    NS.Registry.NotifyListeners("category", category)
    return refreshed ~= nil
end

function GenericWindows.ApplyAll(owner)
    owner = owner or DEFAULT_OWNER
    if not Enabled() then
        GenericWindows.Disable(owner)
        return false, "disabled"
    end
    if NS.IsCombatLocked() then
        local ownerState = OwnerState(owner)
        local key = "generic-owner:" .. OwnerKey(owner)
        ownerState.deferred[key] = true
        NS.CombatGate.RunOrDefer(key, function()
            ownerState.deferred[key] = nil
            GenericWindows.ApplyAll(owner)
        end)
        return false, "combat"
    end

    local entries = CatalogEntries()
    for index = 1, #entries do
        ApplyEntryIsolated(entries[index], owner)
    end
    GenericWindows.ScheduleLoadOnDemand(owner)
    local counts = GenericWindows.GetCounts()
    local partial = counts.partial > 0 or counts.waiting > 0 or counts.queued > 0
        or counts.missing > 0 or counts.protected > 0 or counts.errors > 0
        or (counts.error or 0) > 0
    return true, partial and "partial" or "applied", counts
end

local function RemovePendingForOwner(owner)
    for addon, bucket in pairs(pendingAddons) do
        for key, request in pairs(bucket) do
            if request.owner == owner then
                bucket[key] = nil
            end
        end
        if next(bucket) == nil then
            pendingAddons[addon] = nil
            pendingAddonCount = math.max(0, pendingAddonCount - 1)
        end
    end
    if pendingAddonCount == 0 then
        loadFrame:UnregisterEvent("ADDON_LOADED")
    end
end

local function DisableNow(owner)
    NS.MacroWindow.Disable(owner)
    NS.CatalogShopMotion.Disable(owner)
    local ownerState = OwnerState(owner)
    if ownerState.questWindow then
        NS.QuestWindow.Deactivate(ownerState.questWindow, owner)
        ownerState.questWindow = nil
    end
    if ownerState.chatConfig then
        ownerState.chatConfig = nil
        NS.ChatConfigSkin.Disable(owner)
    end
    NS.WindowControls.DisableOwner(owner)
    if ownerState.nativeListChrome then
        NS.TrainerCollections.Disable(owner)
        ownerState.nativeListChrome = nil
    end
    if ownerState.flightMapChrome then
        NS.FlightMapChrome.Disable(owner)
        ownerState.flightMapChrome = nil
    end
    DeactivateOwner(owner)

    RemovePendingForOwner(owner)
    for id, appliedOwner in pairs(entryOwners) do
        if appliedOwner == owner then
            entryStatus[id] = { state = "disabled", frames = 0, owner = owner }
        end
    end
    return true
end

function GenericWindows.Disable(owner)
    owner = owner or DEFAULT_OWNER
    local ownerState = OwnerState(owner)
    Kit.CancelDeferred(ownerState)

    if NS.IsCombatLocked() then
        local key = "generic-owner:" .. OwnerKey(owner)
        ownerState.deferred[key] = true
        NS.CombatGate.RunOrDefer(key, function()
            ownerState.deferred[key] = nil
            DisableNow(owner)
        end)
        return false, "combat"
    end
    return DisableNow(owner)
end

function GenericWindows.GetStatus(id)
    local status = entryStatus[id]
    return status and status.state or "pending", status
end

function GenericWindows.GetCounts()
    local counts = {
        total = 0,
        applied = 0,
        partial = 0,
        waiting = 0,
        queued = 0,
        missing = 0,
        protected = 0,
        disabled = 0,
        pending = 0,
        frames = 0,
        surfaces = 0,
        controls = 0,
        scrollBars = 0,
        nodes = 0,
        fullscreenGuarded = 0,
        errors = 0,
        pendingAddons = pendingAddonCount,
    }

    local entries = CatalogEntries()
    counts.total = #entries
    for index = 1, #entries do
        local status = entryStatus[entries[index].id]
        local state = status and status.state or "pending"
        counts[state] = (counts[state] or 0) + 1
        if status then
            counts.frames = counts.frames + (status.frames or 0)
            local metrics = status.metrics
            if metrics then
                for keyIndex = 1, #countedMetricKeys do
                    local key = countedMetricKeys[keyIndex]
                    counts[key] = counts[key] + (metrics[key] or 0)
                end
            end
        end
    end
    return counts
end

loadFrame:SetScript("OnEvent", function(self, event, addon)
    local bucket = event == "ADDON_LOADED" and pendingAddons[addon]
    if bucket and (addon == "Blizzard_TutorialManager" or addon == "Blizzard_BoostTutorial") then
        NS.Safety.Dispatch(NS.TutorialPointers.AddonLoaded, addon)
    end
    if not bucket then
        return
    end

    -- The bucket leaves the queue first so an entry that loads further
    -- addons cannot see it again; every request is its own boundary.
    pendingAddons[addon] = nil
    pendingAddonCount = math.max(0, pendingAddonCount - 1)
    if pendingAddonCount == 0 then
        self:UnregisterEvent("ADDON_LOADED")
    end
    for _, request in pairs(bucket) do
        ApplyEntryIsolated(request.entry, request.owner)
    end
end)

return GenericWindows
