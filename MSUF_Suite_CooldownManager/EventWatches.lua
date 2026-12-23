local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Keep parked combat work and pixel-scale watches independent of the enabled event map.
local Events, Public = C.Events, S.Public
local RESTRICTION_OFF = Enum.AddOnRestrictionState.Inactive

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

