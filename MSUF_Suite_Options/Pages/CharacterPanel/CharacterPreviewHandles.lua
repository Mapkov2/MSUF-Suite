local _, P = ...
local S, Interaction = P.S, P.PreviewInteraction
local Header, Model = S.CharacterHeader, P.Suite.CharacterTabs
local Handles = {}
Handles.__index = Handles
P.CharacterPreviewHandles = Handles

local ID, OWN = "characterPanel", "own"
local FIELD, TAB = "field", "tab"
local DRAG_RAISE = 8
-- The editor host (CharacterPanelEditor.Build) -> its preview's handles, for the list's hover (Handles.Of).
local BY_HOST = setmetatable({}, { __mode = "k" })

local function TabKind(handles)
    return handles.ui.mode == OWN and TAB or "inspectTab"
end

local function TabOrderKey(handles)
    return handles.ui.mode == OWN and "tabOrder" or "inspectTabOrder"
end

local function HiddenTabKey(handles)
    return handles.ui.mode == OWN and "hiddenTabs" or "hiddenInspectTabs"
end

local function PositionsTab(handles, button)
    return button.group == TAB and button.spec.custom and handles.ui.mode == OWN and handles.positionMode
end

local function SavedOffsets(handles, button, config)
    if button.group == FIELD then return config[button.xKey] or 0, config[button.yKey] or 0 end
    if PositionsTab(handles, button) then return Model.Position(Model.Find(config, button.spec.id)) end
    return 0, 0
end

local function DrawnOffsets(handles, button)
    if button.group == FIELD then return button.x - button.baseX, button.baseY - button.y end
    if PositionsTab(handles, button) then return Model.Position(button.spec) end
    return 0, 0
end

local function Geometry(button)
    if button.group == FIELD then return button.x, button.y, button.width, button.height end
    return button.panelX, button.panelY, button.panelWidth, button.panelHeight
end

local function CanUse(handles, button)
    if not button:IsVisible() then return false end
    if button.group == FIELD then return button.baseX ~= nil end
    return button.id == button.spec.id and handles.tabs[button.id] == button
end

local function IsCurrent(handles, button, config)
    local claim = handles.claim
    if not claim or not CanUse(handles, button) or not claim.profile() or claim.config ~= config
        or claim.mode ~= handles.ui.mode or claim.positionMode ~= handles.positionMode
        or claim.spec ~= button.spec or claim.scale ~= button:GetEffectiveScale() then return false end
    local x, y, width, height = Geometry(button)
    if x ~= claim.left or y ~= claim.top or width ~= claim.width or height ~= claim.height then return false end
    if button.group == TAB then
        local view = handles.view
        return view.tabs == claim.order and view.visibleTabs == claim.visibleTabs and view.promotedTab == claim.promotedTab
            and view.fontRevision == claim.fontRevision and config[TabOrderKey(handles)] == claim.savedOrder
            and config[HiddenTabKey(handles)] == claim.hiddenTabs
            and (claim.mode ~= OWN or (config.customTabs == claim.customTabs
                and config.showAttributesTab == claim.showAttributes))
    end
    local savedX, savedY = SavedOffsets(handles, button, config)
    local header = handles.view.header
    return savedX == claim.savedX and savedY == claim.savedY and button.baseX == claim.baseX
        and button.baseY == claim.baseY and header.width == claim.headerWidth and header.rightReserve == claim.rightReserve
end

local function Outline(handles, button)
    if not button then return end
    Interaction.Outline(button, CanUse(handles, button)
        and (button.previewHover == true or handles.kit:Selected() == button or handles.kit:Grouped(button) or handles.drop == button))
end

local function SetDrop(handles, target)
    if handles.drop == target then return end
    local previous = handles.drop
    handles.drop = target
    Outline(handles, previous)
    Outline(handles, target)
end

local function DropTarget(handles, button, dx, dy)
    local x = button.panelX + button.panelWidth / 2 + dx
    local y = button.panelY + button.panelHeight / 2 - dy
    for _, spec in ipairs(handles.order) do
        local target = handles.tabs[spec.id]
        if target and target ~= button and x >= target.panelX and x <= target.panelX + target.panelWidth
            and y >= target.panelY and y <= target.panelY + target.panelHeight then return target end
    end
end

local function Neighbor(handles, button, dx, dy)
    local delta = dx ~= 0 and dx or -dy
    if delta == 0 then return end
    for index, entry in ipairs(handles.order) do
        if entry.id == button.spec.id then return handles.order[index + (delta < 0 and -1 or 1)] end
    end
end

local function WriteTabPosition(button, config, x, y)
    x, y = Model.ClampPosition(TAB, x, y)
    local tabs = Model.Copy(config)
    for _, tab in ipairs(tabs) do
        if tab.id == button.spec.id then
            if tab.x == x and tab.y == y then return false end
            tab.x, tab.y = x, y
            local encoded = Model.Encode(tabs)
            return encoded ~= nil and P.Set(ID, "customTabs", encoded) ~= false
        end
    end
    return false
end

local function WriteOffsets(handles, button, x, y, dragged)
    local config = S.Config(ID)
    if P.Combat() or not CanUse(handles, button) or (dragged and not IsCurrent(handles, button, config)) then return false end
    if button.group == TAB then
        if PositionsTab(handles, button) then return WriteTabPosition(button, config, x, y) end
        local target
        if dragged then
            local drop = DropTarget(handles, button, x, y)
            target = drop and drop.spec
        else
            target = Neighbor(handles, button, x, y)
        end
        local order = target and Header.Move(config, TabKind(handles), button.spec.id, target.id)
        local key = TabOrderKey(handles)
        return order ~= nil and order ~= config[key] and P.Set(ID, key, order) ~= false
    end
    x, y = Header.DragOffsets(handles.view.header, button.spec.id, math.floor(x + .5), math.floor(y + .5))
    local oldX, oldY = SavedOffsets(handles, button, config)
    if x == oldX and y == oldY then return false end
    return P.SetMany(ID, { [button.xKey] = x, [button.yKey] = y }) ~= false
end

local function Place(button, left, top)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", left, -top)
end

local function Restore(handles, button)
    local claim = handles.claim
    if not claim then return end
    if claim.drawX ~= 0 or claim.drawY ~= 0 then
        local left, top = Geometry(button)
        Place(button, left, top)
        claim.drawX, claim.drawY = 0, 0
    end
    if claim.raised then
        button:SetFrameLevel(claim.level)
        claim.raised = nil
    end
    SetDrop(handles)
end

local function Follow(handles, button, dx, dy)
    local claim = handles.claim
    if not claim or not handles.kit.drag then return end
    if not IsCurrent(handles, button, S.Config(ID)) then
        handles.kit:Cancel()
        return
    end
    if button.group == FIELD then
        local x, y = Header.DragOffsets(handles.view.header, button.spec.id, claim.x + dx, claim.y + dy)
        dx, dy = x - claim.x, y - claim.y
    elseif PositionsTab(handles, button) then
        local x, y = Model.ClampPosition(TAB, claim.x + dx, claim.y + dy)
        dx, dy = x - claim.x, y - claim.y
    else
        SetDrop(handles, DropTarget(handles, button, dx, dy))
    end
    if claim.drawX == dx and claim.drawY == dy then return end
    claim.drawX, claim.drawY = dx, dy
    Place(button, claim.left + dx, claim.top - dy)
end

local function Claim(handles, button)
    local view, config = handles.view, S.Config(ID)
    local savedX, savedY = SavedOffsets(handles, button, config)
    local x, y = DrawnOffsets(handles, button)
    local left, top, width, height = Geometry(button)
    handles.claim = {
        profile = P.ProfileGuard(), config = config, mode = handles.ui.mode, positionMode = handles.positionMode,
        spec = button.spec, order = view.tabs, savedOrder = config[TabOrderKey(handles)], customTabs = config.customTabs,
        hiddenTabs = config[HiddenTabKey(handles)], showAttributes = config.showAttributesTab,
        visibleTabs = view.visibleTabs, promotedTab = view.promotedTab,
        fontRevision = view.fontRevision, scale = button:GetEffectiveScale(),
        left = left, top = top, width = width, height = height, baseX = button.baseX, baseY = button.baseY,
        headerWidth = view.header.width, rightReserve = view.header.rightReserve,
        x = x, y = y, savedX = savedX, savedY = savedY, drawX = 0, drawY = 0, level = button:GetFrameLevel(),
    }
    button.previewCancelled = nil
end

local function Drag(handles, button, phase, pending)
    if phase == "press" then
        if not pending then handles.kit:Select(button) end
        Claim(handles, button)
    elseif phase == "start" and handles.claim then
        if handles.kit:Selected() ~= button then handles.kit:Select(button) end
        handles.claim.raised = true
        button:SetFrameLevel(handles.claim.level + DRAG_RAISE)
    elseif phase == "stop" or phase == "cancel" then
        Restore(handles, button)
        if phase == "cancel" then
            handles.claim = nil
            button.previewCancelled = true
        end
    elseif phase == "done" then
        handles.claim = nil
    end
end

local function Bind(handles, button, group, spec)
    button.group, button.spec = group, spec
    if group == FIELD then button.xKey, button.yKey = spec.prefix .. "X", spec.prefix .. "Y" end
    handles.kit:Add(button, button, function() return DrawnOffsets(handles, button) end,
        function(x, y, dragged) return WriteOffsets(handles, button, x, y, dragged) end, {
            select = false,
            can = function() return CanUse(handles, button) end,
            follow = function(_, dx, dy) Follow(handles, button, dx, dy) end,
            clicks = { "LeftButtonUp" },
        })
    P.HM.SkipHistoryCheckpoint(button)
end

local function GroupOptions(handles)
    return P.PreviewGroup.Options(ID, {
        member = function(button)
            if button and CanUse(handles, button) and (button.group == FIELD or PositionsTab(handles, button)) then return button end
        end,
        limits = function(button)
            local rules = button.group == FIELD and P.catalog and P.catalog[ID] and P.catalog[ID].rules
            if rules then return rules[button.xKey], rules[button.yKey] end
            return nil, nil
        end,
    })
end

function Handles.Create(ui, preview, selectTab, openField, refresh, onSelection)
    local view = preview.view
    local handles = setmetatable({ ui = ui, view = view, tabs = {} }, Handles)
    local host = P.Suite.PreviewKit.NewHost(nil, {
        frame = view.frame,
        paint = function(_, reason) if reason == "commit" then refresh() end end,
    })
    handles.kit = Interaction.Handles(host, {
        overlap = { prepare = function(button) button.previewCancelled = nil end, interactive = function(button) return CanUse(handles, button) end },
        group = GroupOptions(handles),
        pixels = true, threshold = 4, manualDrag = true,
        pointerHeld = function() return IsMouseButtonDown("LeftButton") end,
        click = function(button, mouse, moved)
            if moved or button.previewCancelled or mouse ~= "LeftButton" or P.Combat() or not CanUse(handles, button) then return end
            handles.kit:Select(button)
            if button.group == FIELD then openField(button.spec) else selectTab(button.spec.id) end
        end,
        tip = function(button, entering)
            button.previewHover = entering
            Outline(handles, button)
        end,
        drag = function(button, phase, _, pending) Drag(handles, button, phase, pending) end,
        mark = function(button) Outline(handles, button) end,
        select = onSelection,
    })
    for _, field in ipairs(Header.Fields) do Bind(handles, view.header.buttons[field.id], FIELD, field) end
    handles.groupHint = P.PreviewGroup.Hint(ui.fullCanvas or view.frame, ui.fullCanvas ~= nil)
    if ui.host then BY_HOST[ui.host] = handles end
    return handles
end

function Handles.Of(host)
    return host and BY_HOST[host]
end

function Handles:Refresh(order, positionMode)
    self.order, self.positionMode = order, positionMode == true
    local kit, view = self.kit, self.view
    if kit.drag and (P.Combat() or not IsCurrent(self, kit.drag.entry.region, S.Config(ID))) then kit:Cancel() end
    local previous = kit:Selected()
    local tabID = previous and previous.group == TAB and previous.spec.id
    wipe(self.tabs)
    for index, spec in ipairs(order) do
        local button = view.tabButtons[index]
        if button:IsVisible() then
            if button.spec ~= spec then
                if not button.spec then Bind(self, button, TAB, spec) else button.spec = spec end
            end
            self.tabs[spec.id] = button
        end
    end
    local selected = tabID and self.tabs[tabID] or (not tabID and previous)
    if selected ~= previous or selected and not CanUse(self, selected) then
        kit:Select(selected and CanUse(self, selected) and selected or nil)
    end
end

function Handles:Cancel()
    self.kit:Cancel()
end

function Handles:Release()
    self.kit:Release()
end

function Handles:SelectField(id)
    local button = self.view.header.buttons[id]
    if button and CanUse(self, button) then self.kit:Select(button) end
end

function Handles:SelectTab(id)
    local button = self.tabs[id]
    if button and CanUse(self, button) then self.kit:Select(button) end
end

function Handles:Selected()
    return self.kit:Selected()
end

function Handles:Nudge(dx, dy)
    return self.kit:Nudge(dx, dy)
end

-- The shown tab's page selects that tab's part (the reputation page its bars while they show).
local function PagePart(ui)
    local tab = ui.selectedTabs[ui.mode]
    return tab and (Model.Find(S.Config(ID), tab) and "customTab" or tab)
end

local function ReputationTrack(view, underMouse)
    if not view.report.scroll:IsVisible() then return end
    for _, card in ipairs(view.report.cards) do
        if not card:IsShown() then break end
        for _, row in ipairs(card.rows) do
            if not row:IsShown() then break end
            local track = row.reputationTrack
            if track and track:IsVisible() and (not underMouse or row:IsMouseOver()) then return track end
        end
    end
end

local function ClickedPart(ui, view)
    local outline = view.roundedOutline and view.roundedOutline:IsShown() or view.outline and view.outline:IsShown()
    local frame = view.frame
    if outline and not frame:IsMouseOver(-3, 3, 3, -3) then return "outline" end
    if view.tabBar:IsShown() and view.tabBar:IsMouseOver() then return "tabs" end
    if view.header.frame:IsMouseOver() then return "header" end
    if not view.body:IsMouseOver() then return "panel" end
    if ui.selectedTabs[ui.mode] == "reputation" and ReputationTrack(view, true) then return "reputationBars" end
    return PagePart(ui)
end

-- Empty window space selects the whole window, the tab bar's free space the tab bar, the header's the header,
-- the page's the shown tab.
function Handles.BindWindowClick(ui, view, selectPart)
    ui.contentClick = function(_, button)
        if button ~= "LeftButton" or P.Combat() then return end
        local part = ClickedPart(ui, view)
        if not selectPart(part) then selectPart("panel") end
    end
    view.frame:HookScript("OnMouseUp", ui.contentClick)
    view.report.scroll:HookScript("OnMouseUp", ui.contentClick)
end

function Handles.BindContent(ui, view)
    local function Bind(button)
        if button and not button.suiteHUDClick then
            button:HookScript("OnMouseUp", ui.contentClick)
            button.suiteHUDClick = true
        end
    end
    if view.gear:IsShown() then
        for _, slots in ipairs({ view.left, view.right, view.weapons }) do
            for _, button in ipairs(slots) do Bind(button) end
        end
    elseif view.report.scroll:IsShown() then
        for _, card in ipairs(view.report.cards) do
            if not card:IsShown() then break end
            Bind(card.title)
            for _, row in ipairs(card.rows) do
                if not row:IsShown() then break end
                Bind(row)
            end
        end
    elseif view.currencyReport then Bind(view.currencyReport.scroll) end
end

function Handles.MarkRegion(ui, region)
    if not region or not region:IsVisible() then return false end
    if not ui.partMarker then
        ui.partMarker = CreateFrame("Frame", nil, ui.preview.view.frame)
        ui.partMarker:EnableMouse(false)
        ui.partMarker:SetFrameLevel(ui.preview.view.frame:GetFrameLevel() + 94)
        Interaction.Outline(ui.partMarker, true, 1)
    end
    ui.partMarker:ClearAllPoints()
    ui.partMarker:SetAllPoints(region)
    ui.partMarker:Show()
    return true
end

Handles.ReputationTrack = ReputationTrack

-- A part's element as Focus (CharacterPanelEditor.lua) selects it, without switching the shown page: a header field
-- or tab button, else a region (the window, its border, header, tab bar or the shown reputation bars).
local function PartElement(handles, part)
    local ui, view = handles.ui, handles.view
    if part == "panel" then return nil, view.frame end
    if part == "outline" then
        return nil, view.roundedOutline and view.roundedOutline:IsVisible() and view.roundedOutline or view.outline
    end
    if part == "header" then return nil, view.header.frame end
    if part == "tabs" then return nil, view.tabBar end
    if part == "reputationBars" then return nil, ReputationTrack(view) end
    if part == "customTab" then
        local first = ui.customDefinitions and ui.customDefinitions[1]
        part = ui.customSelected or first and first.id
    end
    local button = part and (view.header.buttons[part] or handles.tabs[part])
    return button and CanUse(handles, button) and button or nil
end

local function Unhover(handles)
    local button, marker = handles.hovered, handles.hoverMarker
    handles.hovered = nil
    if button then
        button.previewHover = false
        Outline(handles, button)
    end
    if marker then Interaction.HoverOutline(marker, false) end
end

-- A part row under the pointer (CharacterPanelEditors adapter.Hover): a field or tab takes the preview's own hover
-- outline (previewHover), a region a thin marker over it (built on first use); leaving clears it.
function Handles:GroupHandle(part)
    local button = PartElement(self, part)
    return self.kit, button
end

function Handles:Hover(part, entering)
    if entering ~= true then return Unhover(self) end
    local frame = self.view.frame
    if not frame:IsVisible() then return end
    local button, region = PartElement(self, part)
    if not (button or region and region:IsVisible()) then return end
    Unhover(self)
    if button then
        self.hovered, button.previewHover = button, true
        return Outline(self, button)
    end
    local marker = self.hoverMarker
    if not marker then
        marker = CreateFrame("Frame", nil, frame)
        marker:EnableMouse(false)
        marker:SetFrameLevel(frame:GetFrameLevel() + 94)
        self.hoverMarker = marker
    end
    marker:ClearAllPoints()
    marker:SetAllPoints(region)
    Interaction.HoverOutline(marker, true)
end

function Handles.Focus(ui, part, key, selectTab, tabKind)
    local direct = ui.direct
    if not (direct and part) or P.Combat() then return false end
    if ui.partMarker then ui.partMarker:Hide() end
    direct.kit:Select(nil)
    local view = ui.preview.view
    if part == "panel" then return Handles.MarkRegion(ui, view.frame) end
    if part == "outline" then
        local region = view.roundedOutline and view.roundedOutline:IsVisible() and view.roundedOutline or view.outline
        return Handles.MarkRegion(ui, region)
    end
    if part == "header" then return Handles.MarkRegion(ui, view.header.frame) end
    if part == "tabs" then return Handles.MarkRegion(ui, view.tabBar) end
    if part == "reputationBars" then
        selectTab(ui, "reputation")
        return Handles.MarkRegion(ui, Handles.ReputationTrack(view))
    end
    for _, field in ipairs(Header.Fields) do
        if field.id == part then
            direct:SelectField(part)
            if key and ui.grips then ui.grips.geo.values:FocusField(key) end
            return direct:Selected() ~= nil
        end
    end
    if part == "customTab" then
        part = ui.customSelected or (ui.customDefinitions[1] and ui.customDefinitions[1].id)
    end
    if part and Header.TabVisible(S.Config(ID), tabKind(ui), part) then
        selectTab(ui, part)
        direct:SelectTab(part)
        return direct:Selected() ~= nil
    end
    return false
end
