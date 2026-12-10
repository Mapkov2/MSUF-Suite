local _, NS = ...
local Gear, GearActions, Routing, Travel = NS.Gear, NS.GearActions, NS.Routing, NS.Travel
local Module, PLAYER, INSPECT


local function Identity(unit)
    if unit then return NS.String(UnitGUID(unit)) end
end

local function HideTooltip()
    local owner = Module.tooltipOwner
    if owner and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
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

local function OnClose()
    if not Module.kind then return end
    if Module.view.currencyControls then NS.CurrencyControls.Hide(Module.view) end
    Module.currencies = nil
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

local function CancelInspect()
    Module.context:RemoveEvent("INSPECT_READY")
    Module.inspectUnit, Module.inspectGUID = nil, nil
end

function NS.BindPanelLifecycle(valueModule, valuePlayer, valueInspect)
    Module, PLAYER, INSPECT = valueModule, valuePlayer, valueInspect
    function Module:StatisticsVisible()
        return self.running and self.kind and self.view.frame:IsVisible()
            and (self.tab == "statistics" or self.custom and self.custom.data.statistics)
    end
    function Module:StatisticsReady()
        if self.custom then self.custom.data.statistics.stale = true end
        self.dirtyPage = true
        self.paintJob:Request()
    end
    return CancelInspect, ClearPendingPaint, Close, HideTooltip,
        Identity, OnClose, OnEnter, OnLeave,
        SuspendPaint, Unsubscribe
end
