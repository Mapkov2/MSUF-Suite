local _, NS = ...
local Gear, GearActions, Routing, Travel = NS.Gear, NS.GearActions, NS.Routing, NS.Travel
local Module, PLAYER, INSPECT
local Inspect = {}
NS.Inspect = Inspect
local IN_COMBAT = { inCombat = true }
local ITEM_EVENTS = { "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }
local WAIT_EVENTS = { "UNIT_INVENTORY_CHANGED", "UNIT_FLAGS", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED", "ADDON_RESTRICTION_STATE_CHANGED" }
local pending, observer, covered
local CombatGate = NS.Host.AppearancePrimitives.CombatGate

local function ReleaseNative()
    if not covered then return end
    CombatGate.Cancel(Inspect)
    covered.PresentInspect(InspectFrame, nil)
    covered = nil
end

local function DismissNative()
    HideUIPanel(InspectFrame)
    ReleaseNative()
end

-- Closing the custom view in lockdown must not reveal a second window.
-- Native hide or a new request releases this cover and cancels the old close.
local function DismissCovered()
    if covered then DismissNative() end
end

local function StopWaiting()
    if not pending.waiting then return end
    pending.waiting = nil
    Module.context:Cancel(Inspect.Retry)
    for i = 1, #WAIT_EVENTS do observer:RemoveEvent(WAIT_EVENTS[i]) end
end

local function Identity(unit)
    if unit then return NS.String(UnitGUID(unit)) end
end

-- Only stable unit tokens have a change event that can invalidate a restricted snapshot.
local function ChangeEvent(unit)
    if unit == "target" then return "PLAYER_TARGET_CHANGED" end
    if unit:match("^party%d+$") or unit:match("^raid%d+$") then return "GROUP_ROSTER_UPDATE" end
end

function Inspect.Same(unit, identity, event)
    local current = UnitGUID(unit)
    if NS.Public(current) then
        local guid = NS.String(current)
        if not guid then return false end
        if type(identity) ~= "table" then return guid == identity end
        if not identity.guid then
            if event == ChangeEvent(unit) then return false end
            identity.guid = guid
        end
        return identity.guid == guid
    end
    local change = ChangeEvent(unit)
    return change ~= nil and change ~= event
end

local function HideTooltip()
    local owner = Module.tooltipOwner
    if owner then NS.Host.Safety.HideOwnedTooltip(owner) end
    Module.tooltipOwner = nil
end

local function OnLeave(button)
    if Module.tooltipOwner == button then HideTooltip() end
end

local function OnEnter(button, slot)
    local data = Module.gear and Module.gear.bySlot[slot]
    if not data or not data.link then return end
    Module.tooltipOwner = button
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if Module.kind == PLAYER then GameTooltip:SetInventoryItem("player", slot)
    else GameTooltip:SetHyperlink(data.link) end
    GameTooltip:Show()
end

local function Unsubscribe()
    for event in pairs(Module.subscriptions) do Module.context:RemoveEvent(event) end
    wipe(Module.subscriptions)
    wipe(Module.pageEvents)
end

local function ClearPendingPaint()
    Module.paintJob:Clear()
    Module.dirtyAll, Module.dirtySlot, Module.dirtyHeader = nil, nil, nil
    Module.dirtyDurability, Module.dirtyModel, Module.dirtyPage, Module.dirtySets = nil, nil, nil, nil
    wipe(Module.inspectItems)
end

local function SuspendPaint()
    Travel.Stop()
    Unsubscribe()
    HideTooltip()
    ClearPendingPaint()
end

-- Mounts, sprints and forms are auras, but most auras leave the speed as it is.
-- Hidden stats and combat end the subscription before a waiting check runs.
local function FollowSpeed()
    if not Module.subscriptions.UNIT_AURA or not NS.Stats.SpeedChanged() then return end
    NS.Pages.InvalidateCustom(Module.custom, "UNIT_AURA")
    Module.dirtyPage = true
    Module.paintJob:Request()
end

local function StopRecovery()
    if not Module.recoverIdentity then return end
    Module.recoverIdentity = nil
    observer:RemoveEvent("UNIT_NAME_UPDATE")
    observer:RemoveEvent("UNIT_FLAGS")
    observer:RemoveEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

local function OnClose()
    if not Module.kind then return end
    NS.Statistics.Detach(Module)
    if Module.kind == INSPECT then
        Inspect.Cancel()
        StopRecovery()
        Gear.Close(Module.reader, Module.ownGear)
        if covered then
            if not Module.running or NS.Suite.GamepadUI() then ReleaseNative()
            else CombatGate.RunOrDefer(Inspect, DismissCovered) end
        end
    end
    if Module.view.currencyControls then NS.CurrencyControls.Hide(Module.view) end
    NS.Currency.Detach(Module)
    if Module.view.reputationSearch then NS.ReputationSearch.Hide(Module.view) end
    Module.view.tabSearch, Module.searchState = nil, nil
    if Module.reputations then Module.reputations.query = "" end
    if Module.view.nativeLayout then Module.layoutGeometry.Present(Module.layoutRoot, nil) end
    local restoreCharacter = Module.kind == INSPECT and Module.running and not Module.replacing and Routing.Shown()
    Routing.ReleaseGearClick()
    Module.view:CancelWindowGestures()
    SuspendPaint()
    GearActions.CloseManager(Module)
    Module.appearanceJob:Clear()
    if Module.gear and Module.reader then Gear.Close(Module.reader, Module.gear) end
    Module.unit, Module.guid, Module.kind, Module.gear, Module.slot = nil, nil, nil, nil, nil
    Module.inspectGuild, Module.custom, Module.customDefinition, Module.nativeTab = nil, nil, nil, nil
    Module.gearStale, Module.durabilityStale, Module.setName = nil, nil, nil
    if restoreCharacter then Module.nativeJob:Request() end
    Module.view.frame:Hide() -- A parent hide (CharacterFrame, UIParent) keeps the shown flag; a close drops it.
end

local function Close(replacing)
    if Module.view and Module.view.frame:IsShown() then
        Module.replacing = replacing == true
        Module.view.frame:Hide()
        OnClose()
        Module.replacing = nil
    end
end

local function RecoverIdentity()
    if not Module.recoverIdentity or Module.view:IsMinimized() then return end
    if not Inspect.Same(Module.unit, Module.guid) then return Close() end
    if not Identity(Module.unit) or not NS.String(UnitName(Module.unit)) then return end
    StopRecovery()
    Module.dirtyHeader, Module.dirtyModel, Module.dirtyPage = true, true, true
    Module.paintJob:Request()
end

local function WatchIdentity(refresh)
    if not refresh and Identity(Module.unit) and NS.String(UnitName(Module.unit)) then return end
    Module.recoverIdentity = true
    observer:Event("UNIT_NAME_UPDATE", RecoverIdentity, IN_COMBAT, Module.unit)
    observer:Event("UNIT_FLAGS", RecoverIdentity, IN_COMBAT, Module.unit)
    observer:Event("ADDON_RESTRICTION_STATE_CHANGED", RecoverIdentity, IN_COMBAT)
    if refresh then RecoverIdentity() end
end

-- InspectFrame owns the request and its inventory cache. Until every occupied
-- slot has a link, watch just this request without replacing the player tab's events.
function Inspect.Cancel()
    if not pending then return end
    Module.context:RemoveEvent("INSPECT_READY")
    Module.context:Cancel(Inspect.Cancel)
    Module.inspectJob:Clear()
    if pending.change then observer:RemoveEvent(pending.change) end
    if pending.waiting and not pending.presented then Gear.Close(Module.reader, Module.inspectGear) end
    StopWaiting()
    pending = nil
end

function Inspect.Retry()
    if Module.recoverIdentity then return RecoverIdentity() end
    if not pending or not pending.ready or pending.presented and Module.view:IsMinimized() then return end
    Module.inspectJob:Request()
end

local function Changed(_, event, value)
    if not pending then return end
    if event == pending.change then
        if not Inspect.Same(pending.unit, pending.identity, event) then Inspect.Cancel() end
        return
    end
    if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        local id = NS.Number(value)
        if not id or not Module.inspectGear.pending[id] then return end
    elseif event ~= "ADDON_RESTRICTION_STATE_CHANGED" and NS.String(value) ~= pending.unit then
        return
    end
    Inspect.Retry()
end

local function Ready(_, _, value)
    if not pending then return end
    local guid = NS.String(value)
    if not guid and (NS.Public(value) or not pending.change or pending.alreadyShown) then return end
    local expected = pending.identity
    if type(expected) == "table" then expected = Identity(pending.unit) end
    if guid and expected and expected ~= guid then return end
    pending.ready = true
    Inspect.Retry()
end

function Inspect.Requested(unit)
    ReleaseNative()
    if not Module.running or Module.openingNativeInspect then return end
    Inspect.Cancel()
    if Module.kind == INSPECT then Close() end
    unit = NS.String(unit)
    if not unit or NS.Suite.GamepadUI() or not NS.CanOpenCharacter() or NS.String(InspectFrame.unit) ~= unit then return end
    local change, raw = ChangeEvent(unit), UnitGUID(unit)
    local identity = NS.String(raw)
    if not identity then
        if NS.Public(raw) or not change or InspectFrame:IsShown() then return end
        -- A fresh local cache key. Blizzard checks the GUID before showing its
        -- initially hidden frame. Never store or compare a restricted value.
        identity = {}
    end
    pending = { unit = unit, identity = identity, change = change, alreadyShown = InspectFrame:IsShown() }
    observer = observer or NS.Suite.NewContext("characterPanel")
    if change then observer:Event(change, Changed, IN_COMBAT) end
    Module.context:Event("INSPECT_READY", Ready, IN_COMBAT)
    Module.context:After(10, Inspect.Cancel)
end

function Inspect.Current()
    if not pending or not pending.ready then return end
    local unit, identity = pending.unit, pending.identity
    -- Other inspect replies can arrive in the same frame. Blizzard validates the
    -- token before showing the window. Only UnitGUID can later identify that token.
    if not InspectFrame:IsShown() then
        pending.ready = nil
        return
    end
    if not Module.running or NS.Suite.GamepadUI() or not NS.CanOpenCharacter()
        or NS.String(InspectFrame.unit) ~= unit or not Inspect.Same(unit, identity) then
        Inspect.Cancel()
        return
    end
    Module.context:RemoveEvent("INSPECT_READY")
    if NS.Host.InCombat() then
        Module.context:Cancel(Inspect.Cancel)
        -- The hosted player view owns protected model and equipment anchors.
        -- Keep both windows intact until Character closes or lockdown ends.
        if not pending.presented and Module.layoutRoot and Module.layoutRoot:IsVisible() then return end
    end
    return unit, identity, pending.presented
end

function Inspect.Waiting()
    return pending and pending.waiting
end

function Inspect.SyncItemEvents(setEvents)
    local needed = next(Module.gear.pending) ~= nil or Module.tab == "compare" and next(Module.ownGear.pending) ~= nil
    if needed ~= (Module.subscriptions[ITEM_EVENTS[1]] == true) then setEvents(ITEM_EVENTS, needed) end
end

function Inspect.ItemResult(id, success, setEvents)
    local player = Module.ownGear.pending[id] and Module.tab == "compare"
    -- While waiting for links, the native Inspect observer owns the target read.
    local target = Module.gear.pending[id] and not Inspect.Waiting()
    if not player and not target then return end
    if NS.Public(success) and success == false then
        if player then Gear.FailPendingLevel(Module.ownGear, id) end
        if target then Module.gear.pending[id] = nil end
        Inspect.SyncItemEvents(setEvents)
        return
    end
    if player then Module.dirtyOwn, Module.dirtyPage = true, true end
    if target then Module.inspectItems[id] = true end
    return true
end

local function WaitForGear()
    if pending.waiting then return end
    pending.waiting = true
    for i = 1, #WAIT_EVENTS do
        local event = WAIT_EVENTS[i]
        observer:Event(event, Changed, IN_COMBAT, event:sub(1, 5) == "UNIT_" and pending.unit or nil)
    end
    -- Some inventory links become readable just after INSPECT_READY without an item event.
    Module.context:After(.25, Inspect.Retry)
end

local function HasEquipment(gear)
    for i = 1, #gear.rows do
        if gear.rows[i].link then return true end
    end
    return false
end

function Inspect.Read(reader, unit, guid)
    local gear = Module.inspectGear or Gear.New()
    Module.inspectGear = gear
    if pending.presented and not pending.waiting then return gear end
    Gear.Read(reader, gear, unit, guid, NS.Number(UnitLevel(unit)))
    if gear.missingLinks or not gear.visibleAverage and not HasEquipment(gear) then
        local fighting = UnitAffectingCombat(unit)
        local combat = NS.Host.InCombat() or NS.Public(fighting) and fighting == true
        -- Blizzard confirmed the unit but the inventory may still be restricted.
        -- Show the selected panel immediately and fill it from this same request.
        if not gear.missingLinks and combat then
            gear.missingLinks = true
            local loading = NS.Text("Loading item…")
            for i = 1, #gear.rows do
                local row = gear.rows[i]
                row.missingLink, row.name = true, loading
            end
        end
        if gear.missingLinks then
            WaitForGear()
            if not pending.presented and not combat then return end
        end
    end
    return gear
end

function Inspect.Presented()
    if not pending then return end
    pending.presented = true
    Module.context:Cancel(Inspect.Cancel)
    if not Module.gear.missingLinks then StopWaiting() end
    -- OnHide clears Blizzard's inspect cache. Keep it until every link is
    -- captured and HideUIPanel is legal, with only the Suite view interactive.
    if pending.waiting or NS.Host.InCombat() then
        if covered then return end
        covered = NS.Host.Skin.CharacterGeometry
        covered.PresentInspect(InspectFrame, Module.view.frame)
        return
    end
    Inspect.Cancel()
    DismissNative()
    if InspectFrame:IsShown() then Close() else WatchIdentity() end
end

function Inspect.NativeHidden()
    -- UIParent also fires OnHide. The custom close still owns the deferred
    -- dismissal while the native window retains its own shown flag.
    if covered and InspectFrame:IsShown() then return end
    ReleaseNative()
    if not pending then return end
    local presented, incomplete = pending.presented, pending.waiting
    Inspect.Cancel()
    if not presented then return end
    if incomplete then Close() else WatchIdentity(true) end
end

function NS.BindPanelLifecycle(valueModule, valuePlayer, valueInspect)
    Module, PLAYER, INSPECT = valueModule, valuePlayer, valueInspect
    function Module:StatisticsVisible()
        return self.running and self.kind and not self.view:IsMinimized() and self.view.frame:IsVisible()
            and (self.tab == "statistics" or self.custom and self.custom.data.statistics)
    end
    function Module:StatisticsReady()
        if self.custom then self.custom.data.statistics.stale = true end
        self.dirtyPage = true
        self.paintJob:Request()
    end
    return Inspect.Cancel, ClearPendingPaint, Close, FollowSpeed, HideTooltip,
        Identity, OnClose, OnEnter, OnLeave,
        SuspendPaint, Unsubscribe
end
