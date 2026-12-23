local _, P = ...
local NS, S = P.NS, P.Suite
local Layout = {}
P.BagLayout = Layout

function Layout.Frame(frame)
    if not frame or NS.Safety.IsForbidden(frame) then return false end
    local protected = frame:IsProtected()
    if NS.IsSecret(protected) then return false end
    return protected == false
end

-- Stock containers and ItemButtons are unprotected. Check the actual pool
-- on every combat layout; another addon may have changed its protection.
-- Items is Blizzard's current slot array, including empty slots.
function Layout.CanRender(event)
    if not NS.InCombat(event) then return true end
    local frame = P.InventoryView.frame
    if not Layout.Frame(frame) then return false end
    local items = frame.Items
    for i = 1, #items do
        if not Layout.Frame(items[i]) then return false end
    end
    if P.ReagentInventory.active then
        if not Layout.Frame(ContainerFrame6) then return false end
        for _, button in ContainerFrame6:EnumerateValidItems() do
            if not Layout.Frame(button) then return false end
        end
    end
    return true
end

function Layout.Scale(context, frame, value)
    if NS.IsCombatLocked() then
        context:UnprotectedProperty(frame, "GetScale", "SetScale", value)
    else
        context:Scale(frame, value)
    end
end

function Layout.Alpha(context, frame, value)
    if NS.IsCombatLocked() then
        context:UnprotectedProperty(frame, "GetAlpha", "SetAlpha", value)
    else
        context:Alpha(frame, value)
    end
end

function Layout.Anchor(context, frame, point, relative, relativePoint, x, y)
    if NS.IsCombatLocked() then
        context:UnprotectedAnchor(frame, point, relative, relativePoint, x, y)
    else
        context:Anchor(frame, point, relative, relativePoint, x, y)
    end
end

function Layout.Size(context, frame, width, height)
    local set = NS.IsCombatLocked() and context.UnprotectedProperty or context.Property
    set(context, frame, "GetWidth", "SetWidth", width)
    set(context, frame, "GetHeight", "SetHeight", height)
end

function Layout.Position(context, frame, point, x, y)
    if NS.IsCombatLocked() then
        context:UnprotectedAnchor(frame, point, UIParent, point, x, y)
    else
        context:Position(frame, point, x, y)
    end
end

function Layout.RestoreProperty(context, frame, setter)
    if not NS.IsCombatLocked() or Layout.Frame(frame) then context:RestoreProperty(frame, setter) end
end

function Layout.RestorePoints(context, frame)
    if not NS.IsCombatLocked() or Layout.Frame(frame) then context:RestorePoints(frame) end
end

function Layout.HideControl(context, frame, hidden)
    if NS.IsCombatLocked() then
        context:HideUnprotected(frame, hidden)
    else
        context:HideControl(frame, hidden)
    end
end

-- WoW Forever's Gamepad UI walks Blizzard's bag as a strict grid of equal
-- columns, where every button of the window counts. A drag button would be a
-- column between the items there, and the pad cannot drag.
function Layout.MouseOnly(button)
    if SmartNavigation_MarkFrameIgnored then SmartNavigation_MarkFrameIgnored(button) end
end

-- Blizzard sets that grid with every opening (ContainerFrame.lua
-- SmartNavPanelInfoAdded). In a Suite layout the pad takes the nearest button
-- instead and passes over the bag buttons, which stay at their cells of
-- Blizzard's grid; the shoulder buttons still reach them. The client takes
-- these calls from an addon outside of combat only.
function Layout.FreePad(free)
    local view = P.InventoryView
    free = free and GamepadBagBar and SmartNavigation and S.GamepadUI() or false
    if not (free or view.padFree) or NS.InCombat() then return end
    view.padFree, view.padGrid = free, false
    local mark = free and SmartNavigation_MarkFrameIgnored or SmartNavigation_ClearIgnoreStatus
    mark(GamepadBagBar)
    if not view.frame:IsShown() then return end
    -- Alt+Z brings the bag back under another focused window without reading its
    -- buttons first. The client would set its grid after this call.
    if free and not SmartNavigation:GetPanelInfo(view.frame, true) then SmartNavigation:RefreshButtonGroups(view.frame) end
    SmartNavigation:SetUseGridNavigation(view.frame, not free)
end
