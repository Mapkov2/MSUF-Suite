local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Dynamic target subscriptions and independent listeners for parked work.
local Events, Public = C.Events, S.Public
local RESTRICTION_OFF = Enum.AddOnRestrictionState.Inactive

-- The target aura and Multi-DoT paths share one event map. Keep each
-- subscription on its narrowest unit filter when the tracker is off.
local Want, Index, K = Events.Want, C.Index, C.Const
local rangedEntries, ReadRange = Index.ranged, C.Effects.ReadRange
local function OnTarget()
    if Events.dotTarget then
        C.MultiDot.Target()
        if not Events.targetWatch then return end
    end
    if C.state.assistIcon and C.state.assistIconVis == K.VIS.COMBAT_OR_TARGET then C.Effects.RecommendationVisibility() end
    for i = 1, #rangedEntries do ReadRange(rangedEntries[i]) end
    C.Auras.TargetChanged()
    C.AuraButtons.TargetMissingChanged()
    if C.ActionGlows.targetWanted then C.ActionGlows.TargetChanged() end
end
-- The target's disposition can flip without a retarget (a duel, a charm):
-- target aura containers pause while it is friendly. Death only affects
-- a missing-DoT stand-in. Other units: one compare.
local function OnTargetUnitChanged(_, event, unit)
    if Public(unit) and unit == "target" then
        if event == "UNIT_FACTION" then C.Auras.TargetReaction() end
        C.AuraButtons.TargetMissingChanged()
    end
end

-- UNIT_FACTION already belongs to the target-aura path. The combined
-- subscription keeps that path intact, including when tracking is turned off.
local function MultiDotFaction(owner, event, unit)
    if not Public(unit) then return end
    if unit == "target" then
        if Events.targetFaction then OnTargetUnitChanged(owner, event, unit) end
    else
        C.MultiDot.Event(owner, event, unit)
    end
end
local function FactionWatch()
    if Events.dotWatch then
        Want("UNIT_FACTION", true, MultiDotFaction)
    else
        Want("UNIT_FACTION", Events.targetFaction, OnTargetUnitChanged, "target")
    end
end
function Events.MultiDotContext(on)
    if Events.dotContext == on then return end
    Events.dotContext = on
    Want("ENCOUNTER_START", on, C.MultiDot.Encounter)
    Want("ENCOUNTER_END", on, C.MultiDot.Encounter)
    if C.M.active then C.Flush.dirty.events = true C.Flush.Schedule() end
end
function Events.MultiDotWatch(on, outdoor)
    -- Filter public tokens at dispatch. A 150-token subscription would
    -- allocate 37 extra routing frames on the first pull.
    Events.dotWatch = on
    Events.dotTarget = on and outdoor
    Want("PLAYER_TARGET_CHANGED", Events.dotTarget or Events.targetWatch, OnTarget)
    Want("UNIT_FLAGS", on, C.MultiDot.Event)
    Want("UNIT_THREAT_LIST_UPDATE", on, C.MultiDot.Event)
    FactionWatch()
    Want("NAME_PLATE_UNIT_ADDED", on, C.MultiDot.Event)
    Want("NAME_PLATE_UNIT_REMOVED", on, C.MultiDot.Event)
end
local function TargetWatch()
    local list = Index.aura
    for i = 1, #list do
        if list[i].unit ~= "player" then
            return true
        end
    end
    list = Index.overlay
    for i = 1, #list do
        if list[i].unit ~= "player" then
            return true
        end
    end
    return false
end
function Events.WatchTargets()
    local target = TargetWatch() or C.ActionGlows.targetWanted
        or C.state.assistIcon and C.state.assistIconVis == K.VIS.COMBAT_OR_TARGET
    Events.targetWatch = #Index.ranged > 0 or target
    Want("PLAYER_TARGET_CHANGED", Events.targetWatch or Events.dotTarget, OnTarget)
    Events.targetFaction = target
    FactionWatch()
    local watchTargetHealth, auraEntries = false, Index.aura
    for i = 1, #auraEntries do
        if C.AuraButtons.WantsTargetMissing(auraEntries[i]) then
            watchTargetHealth = true
            break
        end
    end
    Want("UNIT_HEALTH", watchTargetHealth, OnTargetUnitChanged, "target")
end

-- A release under lockdown parks state driver work (visibility drivers,
-- glow combat gates); a glow gate also waits while its sealed aura button
-- refuses access (AuraGlows). The module's own combat and restriction
-- events may be gone by then (the module or its last aura bar was switched
-- off): this standalone listener applies the work once combat or the
-- restriction ends, and lets go when nothing is parked any more.
local parkedListener, watchingParked
local function ReleaseParked()
    if NS.IsCombatLocked() then return end
    C.Visibility.FlushPending()
    C.AuraGlows.FlushGates()
    if C.Visibility.HasPending() or C.AuraGlows.HasParkedGates() then return end
    watchingParked = false
    parkedListener:UnregisterEvent("PLAYER_REGEN_ENABLED")
    parkedListener:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end
local function OnParked(_, event, _, state)
    if event == "PLAYER_REGEN_ENABLED" then
        ReleaseParked()
    elseif Public(state) and state == RESTRICTION_OFF then
        C_Timer.After(0, ReleaseParked)
    end
end
function Events.WatchParked()
    if watchingParked then return end
    watchingParked = true
    if not parkedListener then
        parkedListener = S.CreateFrame("Frame")
        parkedListener:SetScript("OnEvent", OnParked)
    end
    parkedListener:RegisterEvent("PLAYER_REGEN_ENABLED")
    parkedListener:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

-- A skinned bar's MSUF anchor follows the pixel grid (Layout.FitAnchor):
-- while an anchored bar draws a skin (the settings read tells), a scale event
-- fits the anchors, in a fight at its end (Layout.SettleAnchors); without a
-- skin nothing listens here and OnScale runs alone.
local scaleListener, watchingScale
local function FitOnScale()
    C.Layout.InvalidateScale()
    C.Layout.FitAnchors()
end
function Events.WatchScale(on)
    on = on == true
    if watchingScale == on then return end
    watchingScale = on
    if not scaleListener then
        if not on then return end
        scaleListener = S.CreateFrame("Frame")
        scaleListener:SetScript("OnEvent", FitOnScale)
    end
    if on then
        scaleListener:RegisterEvent("UI_SCALE_CHANGED")
        scaleListener:RegisterEvent("DISPLAY_SIZE_CHANGED")
    else
        scaleListener:UnregisterEvent("UI_SCALE_CHANGED")
        scaleListener:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    end
end
function Events.WatchingScale() return watchingScale == true end

-- Item use spells may arrive after the icon. Re-resolve once on delivery.
local waiting, failed = {}, {}
local function Loaded(_, _, id, success)
    if not Public(id) or not waiting[id] then return end
    waiting[id] = nil
    if not next(waiting) then C.M.context:RemoveEvent("ITEM_DATA_LOAD_RESULT") end
    if not Public(success) or not success then
        failed[id] = true
        return
    end
    C.Flush.dirty.resolve = true
    C.Schedule()
end
function Events.RequestItem(id)
    if not C.M.active or waiting[id] or failed[id] then return end
    local cached = C_Item.IsItemDataCachedByID(id)
    if not Public(cached) or cached ~= false then return end
    if not next(waiting) then C.M.context:Event("ITEM_DATA_LOAD_RESULT", Loaded, { inCombat = true }) end
    waiting[id] = true
    C_Item.RequestLoadItemDataByID(id)
end
function Events.ReleaseItems(context)
    if next(waiting) then context:RemoveEvent("ITEM_DATA_LOAD_RESULT") end
    C.wipe(waiting)
    C.wipe(failed)
end

