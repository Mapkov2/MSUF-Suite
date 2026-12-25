local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
local M = C.M
local SIZE = 20
local CONTROL_GAP = 2
-- No input tool: opening or closing Blizzard's edit box from a Suite click
-- runs ChatFrameUtil.OpenChat/DeactivateChat in the Suite's taint, which
-- writes the box's chatType attribute that every later send reads.
local TOOLS = {
    -- Blizzard's tab menu, through the sidebar's secure delegate.
    { title = S.Text("New tab"), action = "new", macro = S.ChatTabMenuMacro },
    { title = S.Text("Copy chat"), action = "copy" },
    { title = S.Text("Lock chat movement and resizing"), action = "lock" },
    { title = S.Text("Chat settings"), action = "settings" },
}
local WIDTH = #TOOLS * SIZE
C.TOOLBAR_WIDTH = WIDTH
local STROKES = {
    { {0, 0, 10, 1}, {0, 0, 1, 10} },
    { {-2, 3, 8, 1}, {-5, -1, 1, 8}, {-2, -5, 8, 1}, {2, -1, 1, 8},
      {1, 6, 8, 1}, {5, 2, 1, 8} },
    { {0, -2, 10, 7}, {-3, 4, 1, 6}, {0, 7, 7, 1}, {3, 4, 1, 6} },
    { {0, 4, 12, 1}, {0, 0, 12, 1}, {0, -4, 12, 1},
      {-3, 4, 2, 5}, {3, 0, 2, 5}, {-1, -4, 2, 5} },
}

local function Icon(button, index)
    button.strokes = {}
    for part, geometry in ipairs(STROKES[index]) do
        local stroke = C.Fill(button, "ARTWORK")
        stroke:SetPoint("CENTER", button, "CENTER", geometry[1], geometry[2])
        stroke:SetSize(geometry[3], geometry[4])
        button.strokes[part] = stroke
    end
end

local function Selected()
    local frame = C.DockSelection() or ChatFrame1
    if frame and not NS.Safety.IsForbidden(frame) then return frame end
end

-- Narrow headers extend above Blizzard's native hover rectangle. Keep their
-- owned controls awake from enter/leave events, including a tab change.
function C.UpdateToolbarHover()
    local previous = M.toolbarHoverVisual
    local frame = (M.toolbarHoverCount or 0) > 0 and Selected()
    local visual = frame and M.visuals[frame]
    if previous == visual then return end
    if previous then
        previous.toolbarHovered = nil
        if M.active then
            if not previous.hovered then C.MessageFadeFocus(previous) end
            C.ChatActivity(previous.frame)
        end
    end
    M.toolbarHoverVisual = visual
    if visual then
        visual.toolbarHovered = true
        if not visual.hovered then C.MessageFadeFocus(visual) end
        C.ChatActivity(visual.frame)
    end
    if visual or previous then C.UpdateMinimalChrome(visual or previous) end
end

function C.ToolbarHover(button, hovered)
    if (button.chatToolHovered == true) == hovered then return end
    button.chatToolHovered = hovered
    M.toolbarHoverCount = math.max(0, (M.toolbarHoverCount or 0) + (hovered and 1 or -1))
    C.UpdateToolbarHover()
end

local function Click(button)
    if not M.active then return end
    local frame = Selected()
    if not frame then return end
    local action = button.action
    if action == "copy" then
        C.OpenCopyDialog(M, frame)
        return
    end
    if NS.InCombat() then
        S.Print(NS.RestrictedNotice())
        return
    end
    if action == "search" then
        M:OpenHistory(false)
        return
    end
    if action == "new" then
        -- The delegate takes this click; when it was missing it takes the next one.
        C.AttachPanelDelegate(button)
    elseif action == "lock" then
        S.Set("chat", "toolbarLocked", not M.config.toolbarLocked)
    elseif action == "settings" then
        S.Open("chat")
    end
end

local function Enter(button)
    C.ToolbarHover(button, true)
    C.Tint(button.fill, button.config.accentColor, 25)
    C.ShowTooltip(button, button.title)
end

local function Leave(button)
    C.ToolbarHover(button, false)
    C.Tint(button.fill, button.config.panelColor, 0)
    C.HideTooltip(button)
end

local function EnterNewTab(button)
    button.hovered = true
    Enter(button)
    C.AttachPanelDelegate(button)
end

-- The pointer moving onto the delegate is no leave.
function C.LeaveNewTab(button)
    if C.DelegateCovers(button) then return end
    local delegate = M.panelDelegate
    if delegate and delegate.owner == button then C.ReleasePanelDelegate() end
    button.hovered = nil
    Leave(button)
end

local function HeaderGlyph(button, search, config)
    if not button.symbol then
        local symbol = S.CreateTexture(button, nil, "ARTWORK")
        if search then
            symbol:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
        else
            symbol:SetAtlas("GM-icon-settings")
        end
        symbol:SetPoint("CENTER")
        symbol:SetSize(15, 15)
        button.symbol = symbol
    end
    button.symbol:SetVertexColor(S.RGB(config.tabActiveColor))
    button.symbol:Show()
    for _, stroke in ipairs(button.strokes) do stroke:Hide() end
end

local function HeaderTools(owner, c, live)
    C.PaintHeaderIcons(owner, c, live)
    owner:SetSize(128, 24)
    local plus, search, lock, settings = unpack(owner.buttons)
    for _, button in ipairs(owner.buttons) do
        button.config = c
        button:ClearAllPoints()
        C.Tint(button.fill, c.panelColor, 0)
    end
    plus:SetPoint("BOTTOMRIGHT", owner, "TOPRIGHT", 0, 7)
    for _, stroke in ipairs(plus.strokes) do C.Tint(stroke, c.tabActiveColor, 100) end
    search.action, search.title = "search", S.Text("Search saved chat")
    search:SetPoint("RIGHT", owner, "RIGHT", -26, 0)
    settings:SetPoint("RIGHT", owner, "RIGHT")
    lock:Hide()
    HeaderGlyph(search, true, c)
    HeaderGlyph(settings, false, c)
    owner.separate = true
end

-- Reserve one slot at the dock edge for overflow. With room, follow the
-- last native tab. Keep the plus independent of the scrolling tab child.
function C.PlaceHeaderPlus(owner, frame, last, c)
    if not owner or not owner.separate then return end
    local plus = owner.buttons[1]
    local x = frame:GetWidth()
    if not S.Finite(x) then return end
    -- The slot moves with the row; a tab's own edge has moved already.
    x = x - 10 + (c.tabX or 0)
    if last and not NS.Safety.IsForbidden(last) and last:IsShown() then
        local right, left = last:GetRight(), frame:GetLeft()
        if S.Finite(right) and S.Finite(left) and right > left then x = math.min(x, right - left + 14) end
    end
    plus:ClearAllPoints()
    plus:SetPoint("CENTER", frame, "TOPLEFT", x, C.DockLift(c) + (c.tabY or 0) + (c.tabHeight or 24) / 2)
end

function C.PlaceToolbar(owner, frame, c, top)
    owner:ClearAllPoints()
    if c.separateHeader then
        owner:SetPoint("TOPRIGHT", frame, "TOPRIGHT", c.padding - 9, C.SeparateHeight(c) - 3)
        C.PlaceHeaderPlus(owner, frame, nil, c)
    else
        owner:SetPoint("TOPRIGHT", frame, "TOPRIGHT", c.padding + (c.tabX or 0),
            math.max(22, top) + (c.tabY or 0))
    end
end

-- Shared by the live header and its menu preview; samples have no actions.
function C.PaintToolbar(owner, config, live)
    if not owner.buttons then
        owner.buttons = {}
        for index, tool in ipairs(TOOLS) do
            local button = S.CreateFrame("Button", nil, owner)
            button:SetSize(SIZE, SIZE)
            button:SetPoint("LEFT", owner, "LEFT", (index - 1) * SIZE, 0)
            button.fill = C.Fill(button, "BACKGROUND")
            button.fill:SetAllPoints(button)
            Icon(button, index)
            button.action, button.title, button.macro = tool.action, tool.title, tool.macro
            if live then
                button:SetScript("OnClick", Click)
                button:SetScript("OnEnter", tool.macro and EnterNewTab or Enter)
                button:SetScript("OnLeave", tool.macro and C.LeaveNewTab or Leave)
                button:SetScript("OnHide", C.HideTooltip)
            else
                button:EnableMouse(false)
            end
            owner.buttons[index] = button
        end
    end
    for _, button in ipairs(owner.buttons) do C.ShapeFill(button.fill, C.ControlShape(SIZE, config)) end
    if config.separateHeader then return HeaderTools(owner, config, live) end
    if owner.separate then
        owner.separate = nil
        for _, entry in ipairs(owner.social) do
            C.ToolbarHover(entry.button, false)
            entry.button:Hide()
        end
        for index, button in ipairs(owner.buttons) do
            button:ClearAllPoints()
            button:SetPoint("LEFT", owner, "LEFT", (index - 1) * SIZE, 0)
            button.action, button.title = TOOLS[index].action, TOOLS[index].title
            if button.symbol then button.symbol:Hide() end
            for _, stroke in ipairs(button.strokes) do stroke:Show() end
            button:Show()
        end
    end
    owner:SetSize(WIDTH, SIZE)
    for index, button in ipairs(owner.buttons) do
        button.config = config
        local iconColor = index == 1 and not config.toolbarHoverOnly and "4fc27c" or config.tabActiveColor
        for _, stroke in ipairs(button.strokes) do C.Tint(stroke, iconColor, 100) end
        if button.action == "lock" then button.strokes[4]:SetShown(config.toolbarLocked == true) end
        C.Tint(button.fill, config.panelColor, 0)
    end
end

function C.ApplyToolbar()
    local c = M.config
    if not c.headerToolbar then
        if M.toolbar and M.toolbar:IsShown() then C.ReleaseToolbar() end
        return
    end
    local toolbar = M.toolbar
    if not toolbar then
        -- The dock stays visible when another tab hides ChatFrame1.
        toolbar = S.CreateFrame("Frame", nil, GENERAL_CHAT_DOCK)
        M.toolbar = toolbar
    end
    C.PaintToolbar(toolbar, c, true)
    C.PlaceToolbar(toolbar, ChatFrame1, c, C.HeaderTop(c, ChatFrame1))
    toolbar:SetFrameLevel(GENERAL_CHAT_DOCK:GetFrameLevel() + 8)
    toolbar:Show()
    C.ApplyToolbarGeometry()
    local visual = M.visuals[C.DockSelection() or ChatFrame1]
    if visual then
        C.ApplyInactivity(M, visual)
        C.UpdateMinimalChrome(visual)
    end
end

-- Reserve room before Blizzard computes tab overflow; no native title is read.
function C.ToolbarWrap(config, frame)
    if config.separateHeader then return false end
    local width = frame:GetWidth()
    local tabs = config.toolbarHoverOnly and 172 or 180
    return S.Finite(width) and width < tabs + WIDTH + 8 + (config.headerClock and 80 or 0)
end

local function IsWhisper(frame)
    local kind = frame.chatType
    return frame.isTemporary and S.Public(kind) and (kind == "WHISPER" or kind == "BN_WHISPER")
end

local function HasDockedWhisper(dock)
    if not (dock.DOCKED_CHAT_FRAMES and dock.scrollFrame and dock.overflowButton) then return false end
    for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES) do
        if not NS.Safety.IsForbidden(frame) and not frame.isStaticDocked and IsWhisper(frame) then
            local tab = _G[frame:GetName() .. "Tab"]
            if tab and not NS.Safety.IsForbidden(tab) and tab:IsShown() then return true end
        end
    end
    return false
end

local function BeforeControl(limit, left, bottom, top, control, scale)
    if not control or not control:IsShown() then return limit end
    local x, right, low, high = control:GetLeft(), control:GetRight(), control:GetBottom(), control:GetTop()
    if S.Finite(x) and S.Finite(right) and S.Finite(low) and S.Finite(high)
        and x * scale < limit and right * scale > left and high * scale > bottom and low * scale < top then
        return x * scale - CONTROL_GAP
    end
    return limit
end

local function NativeDockMinimum(dock, left)
    local scrollLeft, overflowWidth = dock.scrollFrame:GetLeft(), dock.overflowButton:GetWidth()
    if not S.Finite(scrollLeft) or not S.Finite(overflowWidth) then return end
    local minimum = math.max(0, scrollLeft - left) + overflowWidth + 6
    if dock.RightTabHint and S.GamepadUI() then
        local hintWidth = dock.RightTabHint:GetWidth()
        if not S.Finite(hintWidth) then return end
        -- Forever reserves three pixels to the left of the gamepad hint.
        minimum = minimum + hintWidth + 3
    end
    return minimum
end

local function WhisperDockWidth(dock, inset, previousX, previousY)
    local left, bottom, top = dock:GetLeft(), dock:GetBottom(), dock:GetTop()
    local right, chatTop = ChatFrame1:GetRight(), ChatFrame1:GetTop()
    local dockScale, chatScale = dock:GetEffectiveScale(), ChatFrame1:GetEffectiveScale()
    if not (S.Finite(left) and S.Finite(bottom) and S.Finite(top) and S.Finite(right) and S.Finite(chatTop)
        and S.Finite(dockScale) and dockScale > 0 and S.Finite(chatScale) and chatScale > 0) then return end
    local minimum = NativeDockMinimum(dock, left)
    if not minimum then return end
    local c, scale = M.config, chatScale / dockScale
    local x, y = c.tabX or 0, (c.tabY or 0) + C.DockLift(c)
    left = left + x - previousX
    bottom, top = bottom + y - previousY, top + y - previousY
    local limit = (right + math.min(0, (c.padding or 0) + x) - inset) * scale
    local rowBottom, rowHeight = (chatTop + y) * scale, (c.tabHeight or 24) * scale
    local frame = Selected() or ChatFrame1
    local visual = M.visuals[frame]
    if visual then
        local visualScale = frame:GetEffectiveScale()
        if not S.Finite(visualScale) or visualScale <= 0 then return end
        local low, high = math.min(bottom, rowBottom), math.max(top, rowBottom + rowHeight)
        limit = BeforeControl(limit, left, low, high, visual.copyButton, visualScale / dockScale)
        limit = BeforeControl(limit, left, low, high, visual.headerClock, visualScale / dockScale)
    end
    local width = limit - left
    if width < minimum then return end
    -- Blizzard's overflow menu lists all docked tabs, including whispers.
    return width
end

local function ReleaseDockWidth(dock)
    if not M.toolbarDockOwned then return end
    M.toolbarLayingOut = true
    M.context:RestoreProperty(dock, "SetWidth")
    M.context:RestorePoints(dock)
    M.toolbarDockAnchor, M.toolbarDockOwned = nil, nil
    M.toolbarDockX, M.toolbarDockY = nil, nil
    M.toolbarLayingOut = nil
end

local function RememberDockAnchor(point, relative, edge, x, y, xOffset, yOffset)
    local before = M.toolbarDockAnchor or {}
    before[1], before[2], before[3], before[4], before[5] = point, relative, edge, x, y
    M.toolbarDockAnchor, M.toolbarDockX, M.toolbarDockY = before, xOffset, yOffset
end

local function LayoutNativeDock(dock, xOffset, yOffset)
    ReleaseDockWidth(dock)
    C.OffsetNative(M, dock, xOffset, yOffset)
    if xOffset == 0 and yOffset == 0 then
        M.toolbarDockAnchor = nil
    else
        local point, relative, edge, x, y = dock:GetPoint(1)
        if S.Public(point) and S.Public(relative) and S.Public(edge) and S.Finite(x) and S.Finite(y) then
            RememberDockAnchor(point, relative, edge, x, y, xOffset, yOffset)
        else
            M.toolbarDockAnchor = nil
        end
    end
end

-- The dock keeps the owned anchor and width between Blizzard's layouts, so
-- each later FCFDock_UpdateTabs (tab select, docking, a resize) sizes the tabs
-- to it. The Suite never calls FCFDock_UpdateTabs itself: run from Suite
-- code it shows and hides chat frames, sets tab alphas and writes the dock's
-- fields in the Suite's taint, and every later tab click reads them.
function C.LayoutToolbarDock()
    if M.toolbarLayingOut or not M.active or C.LayoutLocked() then return end
    local dock, c = GENERAL_CHAT_DOCK, M.config
    local xOffset, yOffset = c.tabX or 0, (c.tabY or 0) + C.DockLift(c)
    local toolbar = c.headerToolbar and not C.ToolbarWrap(c, ChatFrame1)
    local whisper = HasDockedWhisper(dock)
    if not toolbar and not whisper then
        LayoutNativeDock(dock, xOffset, yOffset)
        return
    end
    local point, relative, edge, x, y = dock:GetPoint(1)
    local before = M.toolbarDockAnchor
    local sameAnchor = before and dock:GetNumPoints() == 1 and S.Public(point) and S.Public(relative) and S.Public(edge)
        and S.Finite(x) and S.Finite(y) and point == before[1] and relative == before[2]
        and edge == before[3] and x == before[4] and y == before[5]
    local inset = toolbar and (c.separateHeader and 24 or WIDTH + 8 + (c.headerClock and 80 or 0)) or 0
    local width
    if whisper then
        width = WhisperDockWidth(dock, inset, sameAnchor and M.toolbarDockX or 0, sameAnchor and M.toolbarDockY or 0)
    end
    if not width and not toolbar then
        LayoutNativeDock(dock, xOffset, yOffset)
        return
    end
    width = width or ChatFrame1:GetWidth() - inset
    if not S.Finite(width) then return end
    if M.toolbarDockOwned and sameAnchor and M.toolbarDockX == xOffset and M.toolbarDockY == yOffset
        and dock:GetWidth() == width then return end
    M.toolbarLayingOut = true
    M.context:RestorePoints(dock)
    point, relative, edge, x, y = dock:GetPoint(1)
    if S.Public(point) and S.Public(relative) and S.Public(edge) and S.Finite(x) and S.Finite(y) then
        x, y = x + xOffset, y + yOffset
        M.context:Anchor(dock, point, relative, edge, x, y)
        M.context:Property(dock, "GetWidth", "SetWidth", width)
        RememberDockAnchor(point, relative, edge, x, y, xOffset, yOffset)
        M.toolbarDockOwned = true
    end
    M.toolbarLayingOut = nil
end

function C.ReleaseToolbar()
    C.StopToolbarGesture(false)
    -- The secure button is parented to UIParent and would survive its hidden header.
    local owner = M.panelDelegate and M.panelDelegate.owner
    if owner and not owner.sidebarIndex then
        C.ReleasePanelDelegate()
        owner.hovered = nil
        C.HideTooltip(owner)
    end
    M.toolbarHoverCount = 0
    C.UpdateToolbarHover()
    if M.toolbar then
        for _, button in ipairs(M.toolbar.buttons) do button.chatToolHovered = nil end
        for _, entry in ipairs(M.toolbar.social or {}) do entry.button.chatToolHovered = nil end
    end
    if M.toolbarDrag then M.toolbarDrag.chatToolHovered = nil end
    if M.toolbarResize then M.toolbarResize.chatToolHovered = nil end
    if M.toolbar then M.toolbar:Hide() end
    if M.toolbarDrag then M.toolbarDrag:Hide() end
    if M.toolbarResize then M.toolbarResize:Hide() end
    ReleaseDockWidth(GENERAL_CHAT_DOCK)
end
