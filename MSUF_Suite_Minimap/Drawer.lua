local _, P = ...
local NS, S = P.NS, P.Suite
local MM = P.Minimap
local M = MM.M
-- Addon buttons on the map (LibDBIcon icons and named buttons) collected into
-- one drawer. Owners keep controlling whether their button is shown; the
-- drawer only moves and scales buttons, and every button returns to its
-- recorded place when collection ends.
local weak = { __mode = "k" }
local collected, hooked, labels = setmetatable({}, weak), setmetatable({}, weak), setmetatable({}, weak)
local list, visible, rowItem = {}, {}, {}
local toggle, panel, single, library
-- Blizzard's addon compartment while it sits in the drawer (Elements.lua
-- keeps its record and returns it to Blizzard).
local compartment
local libraryToken = {}
local detached = setmetatable({}, weak)
local GAP, MARGIN, RESCAN_DELAY, HOVER_CLOSE = 4, 8, 0.1, 0.4
local Kept = NS.MinimapKeptButtons
-- A dedicated collector (NS.MinimapButtonCollectors) takes permanent ownership
-- of the buttons it collects. Keep the map active, but never compete with its
-- button container. The loaded one is looked up when the module starts and when
-- an addon loads, not on every query.
local collector
local function LoadedCollector()
    if collector == nil then collector = NS.MinimapButtonCollector() or false end
    return collector
end
function MM.ForgetButtonCollector()
    collector = nil
end
function MM.CollectsButtons()
    return M.config and M.config.collectButtons and not LoadedCollector() or false
end

-- The buttons the player keeps on the map, parsed again only when the setting changed.
local keptText, keptSet = "", {}
local function KeptButtons()
    local text = M.config.drawerKeep
    if text ~= keptText then
        local _, set = Kept.Names(text)
        keptText, keptSet = text, set
    end
    return keptSet
end
-- The collected buttons the player hides completely: they wait in the
-- hidden park frame (Host.lua) and return when the name leaves the list.
local hiddenText, hiddenSet = "", {}
local function HiddenButtons()
    local text = M.config.drawerHide or ""
    if text ~= hiddenText then
        local _, set = Kept.Names(text)
        hiddenText, hiddenSet = text, set
    end
    return hiddenSet
end

-- Blizzard frames, the suite's own and known replacements are never collected.
local BLOCKED = {
    MinimapBackdrop = true,
    GameTimeFrame = true,
    TimeManagerClockButton = true,
    ExpansionLandingPageMinimapButton = true,
    AddonCompartmentFrame = true,
    HybridMinimap = true,
    QueueStatusButton = true,
    PlumberLandingPageMinimapButton = true,
}
-- Map pins (HereBeDragons users and friends) are children of the map too.
local PINS = { "^HandyNotes", "^TomTom", "^HereBeDragons", "^HBD", "^Questie", "^GatherMate", "^Gatherer", "^[Pp]in" }
-- Opens away from the map, aligned with the toggle's corner.
local PANEL_ANCHORS = {
    { "TOPRIGHT", "TOPLEFT", -GAP, 0 }, { "BOTTOMLEFT", "TOPLEFT", 0, GAP }, { "TOPLEFT", "TOPRIGHT", GAP, 0 },
    { "BOTTOMRIGHT", "TOPRIGHT", 0, GAP }, { "BOTTOMRIGHT", "BOTTOMLEFT", -GAP, 0 }, { "TOPLEFT", "BOTTOMLEFT", 0, -GAP },
    { "BOTTOMLEFT", "BOTTOMRIGHT", GAP, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 0, -GAP },
}

local function CandidateName(frame)
    if not MM.Usable(frame) or collected[frame] then return end
    local name = frame:GetName()
    if not S.Public(name) or type(name) ~= "string" or name == "" or frame:IsProtected() then return end
    if name:find("^LibDBIcon10_") then return name end
    if BLOCKED[name] or name:find("^MSUFSuite") or name:find("%d$") then return end
    for i = 1, #PINS do if name:find(PINS[i]) then return end end
    if frame:GetObjectType() == "Button" then return name end
end
local function ByLabel(a, b) return labels[a] < labels[b] end
local function OwnerChanged(frame)
    if M.active and collected[frame] then MM.Queue("drawer") end
end
local function Library()
    local stub = _G.LibStub
    return type(stub) == "table" and type(stub.GetLibrary) == "function" and stub:GetLibrary("LibDBIcon-1.0", true) or
        nil
end
-- LibDBIcon can hide icons until the pointer is on the map (some interfaces switch that on for every icon). In the
-- drawer that leaves empty places, so a collected icon stays visible and gets the choice back when it leaves.
local unfaded = setmetatable({}, weak)
local function KeepVisible(button, keep)
    if keep and button.showOnMouseover ~= true or not keep and not unfaded[button] then return end
    local name, lib = button:GetName():match("^LibDBIcon10_(.+)"), Library()
    if not name or not lib or not lib.ShowOnEnter then return end
    unfaded[button] = keep or nil
    lib:ShowOnEnter(name, not keep)
end
local function ReleaseButton(button)
    if detached[button] then detached[button]:Hide() end
    MM.Release(button)
    KeepVisible(button, false)
    collected[button] = nil
end
-- Buttons the player now keeps on the map leave the drawer.
local function ReleaseKept(kept)
    for i = #list, 1, -1 do
        local button = list[i]
        if MM.Usable(button) and kept[button:GetName()] then
            ReleaseButton(button)
            table.remove(list, i)
        end
    end
end

-- The buttons that stay on the map: the kept ones, all of them without collection. A rectangular map is a square
-- canvas in a clipping frame (Host.lua ApplyMap) that cuts off what stands around the square, so there they move to
-- the host, each where its owner put it on the canvas, drawn in to the visible rectangle.
local onMap = setmetatable({}, weak)
local MAP_BUTTON_LEVEL = 8
-- The place in host units and the owner's anchor it follows; nil while the button hangs on something else.
local function RimPlace(button)
    local canvas, scale = Minimap:GetWidth(), button:GetScale()
    for i = 1, button:GetNumPoints() do
        local point, relative, relativePoint, x, y = button:GetPoint(i)
        if S.Public(point) and S.Public(relative) and relative == Minimap and S.Finite(x) and S.Finite(y) then
            local cx = MM.PointX(relativePoint, canvas) + (x - MM.PointX(point, button:GetWidth())) * scale
            local cy = MM.PointY(relativePoint, canvas) + (y - MM.PointY(point, button:GetHeight())) * scale
            return cx * MM.width / canvas, cy * MM.height / canvas, { point, relative, relativePoint, x, y }
        end
    end
end
local function FollowOwner(button, record)
    local x, y, point = RimPlace(button)
    if x then record.want.x, record.want.y, record.points = x, y, { point } end
end
local function PlaceOnRim(button)
    if button:GetParent() ~= Minimap then return end
    local x, y = RimPlace(button)
    if x and MM.Place(button, MM.host, "CENTER", MM.host, "CENTER", x, y, nil, nil, MM.mapLevel + MAP_BUTTON_LEVEL) then
        MM.owned[button].follow = FollowOwner
    end
end
local function ForgetMapButtons()
    for button in pairs(onMap) do
        MM.Release(button)
        onMap[button] = nil
    end
end

-- Returns true when a button that stays on the map is new.
local function Scan()
    local map = _G.Minimap
    if not MM.Usable(map) then return end
    -- Without collection every button stays on the map.
    local kept = MM.CollectsButtons() and KeptButtons()
    if kept then ReleaseKept(kept) end
    local children, added, stays = { map:GetChildren() }, false, false
    for i = 1, #children do
        local frame = children[i]
        local name = CandidateName(frame)
        if name and (not kept or kept[name]) then
            -- Buttons on the map never go through the normal placement hover hooks.
            MM.HookHover(frame, true)
            stays = stays or not onMap[frame]
            onMap[frame] = true
        elseif name then
            collected[frame], added = true, true
            labels[frame] = Kept.Label(name):lower()
            list[#list + 1] = frame
            if not hooked[frame] then
                hooked[frame] = true
                hooksecurefunc(frame, "Show", OwnerChanged)
                hooksecurefunc(frame, "Hide", OwnerChanged)
                hooksecurefunc(frame, "SetShown", OwnerChanged)
            end
        end
    end
    if added then table.sort(list, ByLabel) end
    return stays
end

local function Positions()
    local state = S.ModuleState("minimap")
    if not state then return nil end
    if type(state.detachedButtons) ~= "table" then state.detachedButtons = {} end
    local positions = state.detachedButtons
    -- A button with a damaged entry counts as collected.
    for name, position in pairs(positions) do
        if type(position) ~= "table" or not S.Finite(position.x or 0) or not S.Finite(position.y or 0) then
            positions[name] = nil
        end
    end
    return positions
end

-- A detached button keeps the minimap's roleset (UI modes hide it with the
-- map) and shows its drag grip only in MSUF Edit Mode.
local function ShowGrips()
    for _, holder in pairs(detached) do holder.grip:SetShown(S.editMode == true) end
end
-- Drop the grip on another detached icon to exchange the two saved slots.
local function SwapSlot(button, holder, positions)
    local x, y = holder:GetCenter()
    if not S.Finite(x) or not S.Finite(y) then return end
    for other, target in pairs(detached) do
        if other ~= button and target:IsShown() then
            local tx, ty = target:GetCenter()
            if S.Finite(tx) and S.Finite(ty) and math.abs(tx - x) <= 16 and math.abs(ty - y) <= 20 then
                local a, b = button:GetName(), other:GetName()
                if positions[a] and positions[b] then
                    positions[a], positions[b] = positions[b], positions[a]
                    MM.Queue("drawer")
                    return true
                end
            end
        end
    end
end

local function StoreDrop(button, holder)
    local positions = Positions()
    if not positions or not NS.InCombat() and SwapSlot(button, holder, positions) then return end
    local x, y = holder:GetCenter()
    local cx, cy = UIParent:GetCenter()
    if S.Finite(x) and S.Finite(y) and S.Finite(cx) and S.Finite(cy) then
        positions[button:GetName()] = { x = x - cx, y = y - cy }
    end
end
-- The positions are layout that Undo covers (Database.PROFILE_LAYOUT_STATE): every change of them is a step.
local function Step(name, action, write)
    NS.HostBridge.EditModeStep(Kept.Label(name), action, write)
end

local function PlaceDetached(button, position)
    local holder = detached[button]
    if not holder then
        holder = S.CreateFrame("Frame", nil, UIParent)
        holder:SetSize(32, 32)
        holder:SetMovable(true)
        holder:SetClampedToScreen(true)
        holder:AddRoleset("minimap")
        local grip = S.CreateFrame("Button", nil, holder)
        holder.grip = grip
        grip:SetPoint("BOTTOMLEFT", holder, "TOPLEFT", 0, 0)
        grip:SetPoint("BOTTOMRIGHT", holder, "TOPRIGHT", 0, 0)
        grip:SetHeight(8)
        local texture = S.CreateTexture(grip, nil, "BACKGROUND")
        texture:SetAllPoints(grip)
        texture:SetColorTexture(.3, .65, .8, .7)
        grip:RegisterForDrag("LeftButton")
        grip:SetScript("OnDragStart", function()
            if M.active and not NS.IsCombatLocked() then holder:StartMoving() end
        end)
        grip:SetScript("OnDragStop", function()
            holder:StopMovingOrSizing()
            Step(button:GetName(), "Move", function() StoreDrop(button, holder) end)
        end)
        detached[button] = holder
    end
    holder:ClearAllPoints()
    holder:SetPoint("CENTER", UIParent, "CENTER", position.x or 0, position.y or 0)
    holder:SetShown(button:IsShown())
    holder.grip:SetShown(S.editMode == true)
    MM.Place(button, holder, "CENTER", holder, "CENTER", 0, 0, MM.Fit(button, 32), "MEDIUM", holder:GetFrameLevel() + 2)
end

-- The first grid place no detached button covers: collecting one leaves a gap.
local function FreePosition(positions)
    local n, x, y, taken = 0
    repeat
        x, y, taken = n % 8 * 35, -math.floor(n / 8) * 35, false
        for _, position in pairs(positions) do
            taken = taken or math.abs((position.x or 0) - x) < 32 and math.abs((position.y or 0) - y) < 32
        end
        n = n + 1
    until not taken
    return { x = x, y = y }
end

function S.MinimapButtonLayoutMenu(anchor)
    if not M.active or not MM.CollectsButtons() or NS.IsCombatLocked() then return false end
    local positions = Positions()
    if not positions then return false end
    -- Blizzard's context menu, or the Suite's list under WoW Forever's
    -- Gamepad UI (S.ContextMenu, MSUF_Suite_Modules/Dialogs.lua).
    S.ContextMenu(anchor or UIParent, function(_, root)
        root:CreateTitle(S.Text("Addon button positions"))
        for _, button in ipairs(list) do
            if MM.Usable(button) then
                local name = button:GetName()
                local title = (positions[name] and S.Text("Collect: %s") or S.Text("Detach: %s")):format(Kept.Label(name))
                root:CreateButton(title, function()
                    if NS.IsCombatLocked() then return end
                    Step(name, "Change", function()
                        if positions[name] then
                            positions[name] = nil
                            if detached[button] then detached[button]:Hide() end
                        else
                            positions[name] = FreePosition(positions)
                        end
                    end)
                    MM.Queue("drawer")
                end)
            end
        end
    end)
    return true
end

local CloseCheck
local openedByHover, pinned = false, false
local function ClosePanel()
    if M.context then M.context:Cancel(CloseCheck) end
    if pinned then
        pinned = false
        toggle.pin:Hide()
    end
    if panel then panel:Hide() end
end
local function PointerInside()
    local overPanel, overToggle = panel:IsMouseOver(), toggle:IsMouseOver()
    if S.Public(overPanel) and overPanel or S.Public(overToggle) and overToggle then return true end
    -- The compartment's own menu opens outside the panel: keep the drawer for its click.
    local open = compartment and compartment.IsMenuOpen and compartment:IsMenuOpen()
    if S.Public(open) and open == true then return true end
    -- An addon button may be the mouse target instead of its parent panel.
    for i = 1, #visible do
        local button = visible[i]
        local overButton = MM.Usable(button) and button:IsMouseOver()
        if S.Public(overButton) and overButton then return true end
    end
    return false
end
-- Keep the panel alive through the mouse-down so an addon button gets OnClick.
local function ClickAway()
    if not pinned and not PointerInside() then ClosePanel() end
end
-- An open drawer closes on its own after the pointer left it: shortly when it
-- opened on mouseover, after the chosen seconds otherwise (0: stays open).
local function CloseDelay(c)
    if openedByHover then return HOVER_CLOSE end
    return c.drawerAutoClose or 0
end
local function ArmClose()
    if not M.context then return end
    local delay = not pinned and M.active and CloseDelay(M.config) or 0
    if delay > 0 then M.context:After(delay, CloseCheck) else M.context:Cancel(CloseCheck) end
end
function CloseCheck()
    if pinned or not panel or not panel:IsShown() then return end
    if PointerInside() then ArmClose() else ClosePanel() end
end
local function TogglePanel(self, button)
    if button == "RightButton" then
        S.MinimapButtonLayoutMenu(self)
        return
    end
    if not M.active then return end
    if button == "LeftButton" and IsShiftKeyDown() then
        pinned, openedByHover = not pinned, false
        toggle.pin:SetShown(pinned)
        if panel:IsShown() then ArmClose() else panel:Show() end
        return
    end
    if panel:IsShown() then
        ClosePanel()
        return
    end
    openedByHover = false
    panel:Show()
end
-- The key binding opens and closes the drawer like a click on its button.
function MM.ToggleDrawer()
    if not M.active or not toggle or not MM.CollectsButtons() then return false end
    -- A single button sits on the row by itself; there is no drawer to open.
    if #visible == 0 or #visible == 1 and not M.config.drawerList then return false end
    TogglePanel(toggle, "Binding")
    return true
end
local function PointerEntered()
    if M.context then M.context:Cancel(CloseCheck) end
end
local function PointerLeft()
    if panel:IsShown() then ArmClose() end
end
local function ShowTip(self)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    MM.ScaleTooltip(self)
    GameTooltip:SetText(S.BlizzardText("ADDONS", "Addon buttons"))
    GameTooltip:AddLine(S.Text("Click to show or hide the collected buttons."), 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(S.Text("Shift-click to pin or unpin the drawer."), .85, .85, .85, true)
    GameTooltip:AddLine(S.Text("Right-click to detach single buttons or collect them again."), 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
end
local function ToggleEnter(self)
    ShowTip(self)
    PointerEntered()
    if M.active and M.config.drawerOpenOnHover and not panel:IsShown() then
        openedByHover = true
        panel:Show()
    end
end
local function ToggleLeave(self)
    MM.HideInfoTooltip(self)
    PointerLeft()
end
local function EnsureDrawer()
    if toggle then return end
    local host = MM.host
    toggle = S.CreateFrame("Button", nil, host)
    toggle.minimapOffsetKey = "drawer"
    toggle:SetFrameStrata("MEDIUM")
    toggle:SetFrameLevel(MM.mapLevel + 14)
    toggle:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    toggle.icon = S.CreateTexture(toggle, nil, "ARTWORK")
    toggle.icon:SetAllPoints(toggle)
    toggle.highlight = S.CreateTexture(toggle, nil, "HIGHLIGHT")
    toggle.highlight:SetAllPoints(toggle)
    toggle.highlight:SetBlendMode("ADD")
    toggle.highlight:SetAlpha(0.2)
    toggle.pin = S.CreateTexture(toggle, nil, "OVERLAY")
    toggle.pin:SetSize(12, 12)
    toggle.pin:SetPoint("TOPRIGHT", 3, 3)
    toggle.pin:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    toggle.pin:Hide()
    toggle:SetScript("OnClick", TogglePanel)
    toggle:SetScript("OnEnter", ToggleEnter)
    toggle:SetScript("OnLeave", ToggleLeave)
    toggle:SetScript("OnHide", MM.HideInfoTooltip)
    MM.HookHover(toggle)
    toggle:Hide()
    panel = S.CreateFrame("Frame", nil, host)
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel.back = S.CreateTexture(panel, nil, "BACKGROUND")
    panel.back:SetAllPoints(panel)
    panel.back:SetColorTexture(0.05, 0.05, 0.05, 0.92)
    panel.edges = {}
    for i = 1, 4 do panel.edges[i] = S.CreateTexture(panel, nil, "BORDER") end
    panel:SetScript("OnEnter", function()
        MM.HoverEnter()
        PointerEntered()
    end)
    panel:SetScript("OnLeave", function()
        MM.HoverLeave()
        PointerLeft()
    end)
    -- An open drawer also leaves and returns with the map or the whole UI: it listens and counts down only on screen.
    panel:SetScript("OnShow", function()
        MM.Listen("GLOBAL_MOUSE_DOWN", "drawer", ClickAway)
        ArmClose()
    end)
    panel:SetScript("OnHide", function()
        if pinned and not panel:IsShown() then
            pinned = false
            toggle.pin:Hide()
        end
        if M.context then
            MM.Unlisten("GLOBAL_MOUSE_DOWN", "drawer")
            M.context:Cancel(CloseCheck)
        end
        if M.active then MM.NotifyHover() end
    end)
    panel:Hide()
    single = S.CreateFrame("Frame", nil, host)
    single.minimapOffsetKey = "drawer"
    single:SetFrameStrata("MEDIUM")
    single:SetFrameLevel(MM.mapLevel + 14)
    single:Hide()
    MM.panel = panel
end

local function StyleDrawer(c, size)
    toggle:SetSize(size, size)
    NS.MinimapStyle.PaintDrawerToggle(toggle.icon, c, toggle.highlight)
    MM.PaintPanel(panel, MM.BorderRGB())
end

-- A dark panel with an opaque one-pixel outline inside it in the border color: four edges, or the edge of its
-- Shapes plate (MinimapStyle.PlateShape).
function MM.PaintPanel(frame, r, g, b)
    local style = NS.MinimapStyle
    local shape = style.PlateShape()
    style.PaintPlate(frame.back, shape, 0.05, 0.05, 0.05, 0.92)
    frame.ring = style.PaintRing(frame, frame.ring, shape, r, g, b)
    S.PlaceEdges(frame.edges, frame, shape and 0 or 1, r, g, b, 1)
end
local function ToggleShown(c)
    return not c.drawerMouseover or MM.Revealed() or panel:IsShown()
end

local function DrawerList()
    if panel.listScroll then return panel.listScroll, panel.listContent end
    local scroll = S.CreateFrame("ScrollFrame", nil, panel)
    scroll:SetAllPoints(panel)
    scroll:EnableMouseWheel(true)
    scroll:SetFrameLevel(panel:GetFrameLevel() + 1)
    scroll:SetScript("OnMouseWheel", function(frame, delta)
        local offset = frame:GetVerticalScroll() - delta * (M.config.drawerButtonSize + GAP)
        frame:SetVerticalScroll(math.max(0, math.min(frame:GetVerticalScrollRange(), offset)))
    end)
    local content = S.CreateFrame("Frame", nil, scroll)
    scroll:SetScrollChild(content)
    panel.listScroll, panel.listContent, panel.listLabels = scroll, content, {}
    return scroll, content
end

local function PlaceDrawerList(count, cell, level)
    local scroll, content = DrawerList()
    local width = math.max(160, cell + 112)
    local height = MARGIN * 2 + count * (cell + GAP) - GAP
    local screenHeight = UIParent:GetHeight()
    panel:SetSize(width, math.min(height, math.max(cell + 2 * MARGIN, screenHeight * .55)))
    content:SetSize(width, height)
    local labels = panel.listLabels
    for i = 1, count do
        local button = visible[i]
        local y = -(MARGIN + (i - 1) * (cell + GAP) + cell / 2)
        MM.Place(button, content, "CENTER", content, "TOPLEFT", MARGIN + cell / 2, y, MM.Fit(button, cell), "DIALOG", level)
        local label = labels[i]
        if not label then
            label = S.CreateFontString(content, nil, "ARTWORK")
            label:SetJustifyH("LEFT")
            label:SetWordWrap(false)
            labels[i] = label
        end
        S.SetFont(label, nil, 12, "")
        label:ClearAllPoints()
        label:SetPoint("LEFT", content, "TOPLEFT", MARGIN + cell + 8, y)
        label:SetWidth(width - 2 * MARGIN - cell - 8)
        label:SetText(button == compartment and S.Text("Addon compartment") or Kept.Label(button:GetName()))
        label:Show()
    end
    for i = count + 1, #labels do labels[i]:Hide() end
    scroll:UpdateScrollChildRect()
    scroll:SetVerticalScroll(math.min(scroll:GetVerticalScroll(), scroll:GetVerticalScrollRange()))
    scroll:Show()
end

-- Blizzard shows its compartment while addons are registered there; it
-- comes first in the drawer. Returns how many visible slots it takes.
local function AddCompartment(c, level)
    compartment = c.showCompartment and NS.MinimapElements.Compartment() or nil
    if not compartment then return 0 end
    local shown = compartment:IsShown()
    if not S.Public(shown) or shown then
        visible[1] = compartment
        return 1
    end
    MM.Place(compartment, panel, "CENTER", panel, "CENTER", 0, 0, nil, "DIALOG", level)
    return 0
end

-- The drawer's shown buttons in order (visible); returns their number.
local function CollectVisible(c, level)
    local count = AddCompartment(c, level)
    local positions, hidden = Positions(), HiddenButtons()
    for i = 1, #list do
        local button = list[i]
        if collected[button] and MM.Usable(button) then
            KeepVisible(button, true)
            local shown = button:IsShown()
            local name = button:GetName()
            local position = not hidden[name] and positions and positions[name]
            -- A button collected again (also by undo or Edit Mode Cancel)
            -- leaves its empty holder.
            if not position and detached[button] then detached[button]:Hide() end
            if hidden[name] then
                MM.Place(button, MM.park, "CENTER", MM.park, "CENTER", 0, 0)
            elseif position then
                PlaceDetached(button, position)
            elseif not S.Public(shown) or shown then
                count = count + 1
                visible[count] = button
            else
                -- Hidden by its owner: waits in the (closed) panel until shown.
                MM.Place(button, panel, "CENTER", panel, "CENTER", 0, 0, nil, "DIALOG", level)
            end
        end
    end
    for i = count + 1, #visible do visible[i] = nil end
    return count
end

local function PlaceDrawerGrid(c, count, cell, level)
    if panel.listScroll then panel.listScroll:Hide() end
    local columns = math.min(c.drawerColumns, count)
    local rows = math.ceil(count / columns)
    panel:SetSize(MARGIN * 2 + columns * cell + (columns - 1) * GAP, MARGIN * 2 + rows * cell + (rows - 1) * GAP)
    for i = 1, count do
        local button = visible[i]
        local column, row = (i - 1) % columns, math.floor((i - 1) / columns)
        local x = MARGIN + column * (cell + GAP) + cell / 2
        local y = -(MARGIN + row * (cell + GAP) + cell / 2)
        MM.Place(button, panel, "CENTER", panel, "TOPLEFT", x, y, MM.Fit(button, cell), "DIALOG", level)
    end
end

function MM.LayoutDrawer()
    local c = M.config
    if not MM.CollectsButtons() or not toggle then return end
    local level = panel:GetFrameLevel() + 2
    local count = CollectVisible(c, level)
    local start = c.drawerRow == c.elementRow and (MM.rowCount or 0) or 0
    local size = c.elementSize * NS.MinimapElements.ButtonFactor(c, "drawer")
    StyleDrawer(c, size)
    if count == 1 and not c.drawerList then
        -- A single button goes straight onto the row; no toggle.
        toggle:Hide()
        ClosePanel()
        single:SetSize(size, size)
        single:Show()
        MM.Place(visible[1], single, "CENTER", single, "CENTER", 0, 0, MM.Fit(visible[1], size), nil,
            single:GetFrameLevel() + 1)
        rowItem[1] = single
        MM.LayoutRow(c.drawerRow, rowItem, 1, size, c.elementSpacing, c.elementDistance, start, "drawer")
        return
    end
    single:Hide()
    if count == 0 then
        toggle:Hide()
        ClosePanel()
        MM.SetExtent("drawer", 0, 0, 0, 0)
        return
    end
    toggle:SetShown(ToggleShown(c))
    rowItem[1] = toggle
    MM.LayoutRow(c.drawerRow, rowItem, 1, size, c.elementSpacing, c.elementDistance, start, "drawer")
    local anchor = PANEL_ANCHORS[c.drawerRow] or PANEL_ANCHORS[1]
    panel:ClearAllPoints()
    panel:SetPoint(anchor[1], toggle, anchor[2], anchor[3], anchor[4])
    if c.drawerList then
        PlaceDrawerList(count, c.drawerButtonSize, level)
    else
        PlaceDrawerGrid(c, count, c.drawerButtonSize, level)
    end
end

MM.flushers.drawer = MM.LayoutDrawer

-- Hover listeners also run after every refresh, MSUF Edit Mode switches
-- included.
MM.OnHover(function()
    if toggle and M.active and MM.CollectsButtons() and M.config.drawerMouseover
        and (#visible > 1 or M.config.drawerList and #visible == 1) then
        toggle:SetShown(ToggleShown(M.config))
    end
    ShowGrips()
end)

local function Rescan()
    if not M.active or LoadedCollector() then return end
    -- Late ADDON_LOADED icons are placed right away: rescan, then relayout.
    if Scan() then MM.RefreshIcons() end
    MM.Queue("drawer")
end
-- Each request restarts the wait (ctx:After moves the deadline).
local function ScheduleRescan()
    M.context:After(RESCAN_DELAY, Rescan)
end
-- LibDBIcon lays its icons around the map's shape and size of that moment, so
-- every change of the map asks again: for all icons without collection (or once
-- the minimap stopped), only for the ones the player keeps on the map with it.
local function RefreshLibrary()
    local kept = M.active and MM.CollectsButtons() and KeptButtons()
    if kept and next(kept) == nil then return end
    local lib = Library()
    if not lib or type(lib.GetButtonList) ~= "function" or type(lib.Refresh) ~= "function" then return end
    local names = lib:GetButtonList()
    if type(names) ~= "table" then return end
    for i = 1, #names do
        if not kept or kept[Kept.IconFrame(names[i])] then lib:Refresh(names[i]) end
    end
end
function MM.RefreshIcons()
    -- Before the claim (Host.lua) the map still has Blizzard's size.
    if LoadedCollector() or M.active and not M.mapOwned then return end
    -- FarmHud answers for the map meanwhile; the mask flusher asks again when it closes.
    if MM.HeldByFarmHud(Minimap) then return end
    for button in pairs(onMap) do MM.Release(button) end
    RefreshLibrary()
    if not M.active or not MM.clip:DoesClipChildren() then return end
    for button in pairs(onMap) do PlaceOnRim(button) end
end

function MM.ApplyDrawer()
    if MM.CollectsButtons() then
        EnsureDrawer()
        ForgetMapButtons()
    else
        MM.ReleaseDrawer()
    end
    if LoadedCollector() then return end
    MM.Listen("ADDON_LOADED", "drawer", ScheduleRescan)
    MM.Listen("PLAYER_ENTERING_WORLD", "drawer", ScheduleRescan)
    local lib = Library()
    if lib and not library and type(lib.RegisterCallback) == "function" then
        library = lib
        lib.RegisterCallback(libraryToken, "LibDBIcon_IconCreated", ScheduleRescan)
    end
    Scan()
    MM.LayoutDrawer()
    MM.RefreshIcons()
end

function S.MinimapRescanButtons()
    if not M.active or not MM.CollectsButtons() or not toggle or NS.IsCombatLocked() then return false end
    if Scan() then MM.RefreshIcons() end
    MM.LayoutDrawer()
    return true
end

-- A closed drawer can have a toggle, a single addon button, or no row item.
-- Mouseover changes the toggle's visibility without releasing its row position.
function S.MinimapDrawerPreviewSource()
    if not M.active then return end
    if not MM.CollectsButtons() or #visible == 0 then return false end
    if not M.config.drawerList and #visible == 1 then return true, visible[1], single:IsShown() end
    return true, nil, toggle:IsShown()
end

-- The frame names of the buttons in the drawer: what the options page offers
-- to keep on the map.
function S.MinimapButtonNames()
    local names = {}
    for i = 1, #list do
        if MM.Usable(list[i]) then names[#names + 1] = list[i]:GetName() end
    end
    return names
end

function MM.ReleaseDrawer()
    M.context:Cancel(Rescan)
    if library and type(library.UnregisterCallback) == "function" then
        library.UnregisterCallback(libraryToken,
            "LibDBIcon_IconCreated")
    end
    library = nil
    ClosePanel()
    compartment = nil
    ForgetMapButtons()
    for i = #list, 1, -1 do
        ReleaseButton(list[i])
        list[i] = nil
    end
    for i = #visible, 1, -1 do visible[i] = nil end
    if toggle then
        toggle:Hide()
        single:Hide()
    end
    if M.context then
        MM.Unlisten("ADDON_LOADED", "drawer")
        MM.Unlisten("PLAYER_ENTERING_WORLD", "drawer")
    end
    MM.SetExtent("drawer", 0, 0, 0, 0)
end
