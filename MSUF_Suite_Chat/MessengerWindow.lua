local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
local D = P.Messenger
-- The whisper messenger's own window and launcher button. Every frame here
-- belongs to the Suite: no Blizzard chat frame, edit box, tab or table is
-- touched, so showing or hiding the window (also in combat) never runs
-- inside Blizzard's chat code. The reply line is a Suite edit box; its text
-- goes out through Messenger.lua's send path, never through Blizzard's chat
-- edit box, so its chatType and tell target stay untouched.
-- A delivery to another tab leaves the displayed transcript alone while
-- selection and wrapping width stay the same. Hiding clears the text.
-- Each open tab can keep its own unsent draft in session memory.
local W = {}
D.Window = W
local MODULE = "chatMessenger"
-- Twelve tabs (D.TABS_MAX) fit the list at the smallest window height (340).
local TAB_HEIGHT, TAB_GAP, LIST_WIDTH, HEADER, INPUT_HEIGHT, PAD = 20, 2, 140, 58, 24, 12
local LAUNCHER_X, LAUNCHER_Y = 14, 236
local RESTORE_TABS = 4
local Finite, PublicText = S.Finite, S.PublicText
local panel, launcher, config
local stateRef, stateEpoch = nil, 0
local handlers = {}
local hiddenForCombat, openAfterCombat = false, false
-- Every flat button and its height, for a chat shape change (W.Apply).
local flatButtons = {}
local FLAT = "1a222b"

-- Messenger.lua's actions: select, close, send, ask, closeAll.
function W.SetHandlers(actions)
    handlers = actions
end

------------------------------------------------------------------ positions
-- Window and launcher positions are per-profile module state, not settings.
local function SavedPoint(state, key)
    local point = state and state[key]
    if type(point) == "table" and Finite(point.x) and Finite(point.y) then return point end
end

local function SavePoint(frame, state, key)
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if not (state and Finite(left) and Finite(bottom)) then return end
    state[key] = { x = math.floor(left + 0.5), y = math.floor(bottom + 0.5) }
end

local function BeginDrag(frame)
    frame.dragState = S.ModuleState(MODULE) or false
    frame:StartMoving()
end

local function EndDrag(frame, key)
    local state = frame.dragState
    if state == nil then return end
    frame.dragState = nil
    frame:StopMovingOrSizing()
    if key and state and state == S.ModuleState(MODULE) then SavePoint(frame, state, key) end
end

local function Place(frame, state, key, point, x, y)
    if frame.placed and frame.placementState == state then return end
    EndDrag(frame)
    frame.placed, frame.placementState = true, state
    frame:ClearAllPoints()
    local saved = SavedPoint(state, key)
    if saved then
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
    else
        frame:SetPoint(point, UIParent, point, x, y)
    end
end

------------------------------------------------------------------ widgets
local function FlatButton(parent, width, height)
    local button = S.CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.fill = C.Fill(button, "BACKGROUND")
    button.fill:SetAllPoints(button)
    C.ShapeFill(button.fill, C.ControlShape(height, S.Config("chat")))
    C.Tint(button.fill, FLAT, 92)
    flatButtons[button] = height
    local hover = S.CreateTexture(button, nil, "HIGHLIGHT")
    hover:SetAllPoints(button)
    hover:SetColorTexture(0.30, 0.58, 0.82, 0.18)
    button.label = S.CreateFontString(button, nil, "ARTWORK")
    S.SetFont(button.label, nil, 12, "")
    button.label:SetPoint("LEFT", button, "LEFT", 7, 0)
    button.label:SetPoint("RIGHT", button, "RIGHT", -7, 0)
    button.label:SetJustifyH("CENTER")
    button.label:SetWordWrap(false)
    return button
end

local function TabClicked(button, mouseButton)
    local tab = button.tab
    if not tab then return end
    if mouseButton == "RightButton" then
        S.ContextMenu(button, function(_, menu)
            local action = menu:CreateButton(S.Text(tab.pinned and "Unpin conversation" or "Pin conversation"),
                function() D.TogglePin(tab) end)
            action:SetEnabled(D.CanPin(tab))
        end)
        return
    end
    handlers.select(tab)
end

local function TabClosed(close)
    local tab = close:GetParent().tab
    if tab then handlers.close(tab) end
end

local function TabButton(index)
    local button = FlatButton(panel.list, LIST_WIDTH, TAB_HEIGHT)
    button:SetPoint("TOPLEFT", panel.list, "TOPLEFT", 0, -(index - 1) * (TAB_HEIGHT + TAB_GAP))
    button.label:SetJustifyH("LEFT")
    button.label:SetPoint("RIGHT", button, "RIGHT", -24, 0)
    button.marker = C.Fill(button, "ARTWORK")
    button.marker:SetPoint("TOPLEFT")
    button.marker:SetPoint("BOTTOMLEFT")
    button.marker:SetWidth(2)
    local close = FlatButton(button, 18, 18)
    close:SetPoint("RIGHT", button, "RIGHT", -2, 0)
    close.label:SetText("x")
    close:SetScript("OnClick", TabClosed)
    button.close = close
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetScript("OnClick", TabClicked)
    panel.tabs[index] = button
    return button
end

------------------------------------------------------------------ painting
local function ArchiveStatus()
    local chat = S.Config("chat")
    if not C.M.active and type(chat) == "table" and (chat.enabled or S.states.chat.unavailable) then
        return NS.StatusText(S.Status("chat"))
    end
    if type(chat) ~= "table" or chat.enabled ~= true then return S.Text("Turn on %s"):format(S.Text("Chat")) end
    if chat.saveHistory ~= true then return S.Text("Turn on %s"):format(S.Text("Chat history after login")) end
    if chat.historyWhispers == false then return S.Text("Turn on %s"):format(S.Text("Save readable whispers")) end
    if chat.historyConversations ~= true then
        return S.Text("Turn on Archive whispers by character name under Chat > History to keep conversations.")
    end
    return ""
end

local function StatusText()
    if D.nativeOnly > 0 then
        return S.Text("Restricted whispers shown only in Blizzard chat: %d"):format(D.nativeOnly)
    end
    if NS.ChatLocked() then return S.Text("Chat is restricted here: replies wait until it is allowed again.") end
    local tab = D.selected
    if tab and tab.kind == "bnet" then return S.Text("Battle.net conversations last for this session.") end
    if config and config.showArchive ~= false then return ArchiveStatus() end
    return ""
end

-- A standalone Chat apply can change recording while the conversation stays open.
function C.M.RefreshMessengerStatus()
    if not config or config.showArchive == false or not W.IsShown() then return end
    local text = StatusText()
    local current = panel.status:GetText()
    if not S.Public(current) or (current or "") ~= text then panel.status:SetText(text) end
end

local function PaintTab(button, tab)
    button.tab = tab
    local label = tab.label or ""
    if tab.pinned then label = "|TInterface\\Minimap\\Tracking\\Target:12:12|t " .. label end
    if tab.unread > 0 then label = label .. " |cffffd100(" .. tab.unread .. ")|r" end
    button.label:SetText(label)
    local selected = tab == D.selected
    C.Tint(button.fill, selected and "2a3a4a" or FLAT, 92)
    if tab.unread > 0 then
        C.Tint(button.marker, "ffd100", 100)
    else
        C.Tint(button.marker, "57c7df", selected and 100 or 0)
    end
    button:Show()
end

local function RenderTabs()
    for index, tab in ipairs(D.tabs) do PaintTab(panel.tabs[index] or TabButton(index), tab) end
    for index = #D.tabs + 1, #panel.tabs do
        local button = panel.tabs[index]
        button.tab = nil
        button:Hide()
    end
end

local function EmptyText(tab)
    if tab then return "" end
    return S.Text("No conversation yet. Whispers you send or receive appear here; use New to write to a character.")
end

-- Follows the newest line unless the player scrolled up in the same tab.
local function RenderMessages(backgroundDelivery)
    local scroll, tab = panel.scroll, D.selected
    local width = scroll:GetWidth()
    local sized = Finite(width) and width > 40
    if backgroundDelivery == true and panel.renderedTab == tab and sized
        and panel.renderedWidth == width then return end
    local range, current = scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll()
    local follow = panel.renderedTab ~= tab or not (Finite(range) and Finite(current)) or current >= range - 4
    local parts = {}
    if tab then
        for index, entry in ipairs(tab.lines) do parts[index] = entry.text end
    end
    panel.text:SetText(#parts > 0 and table.concat(parts, "\n") or EmptyText(tab))
    if sized then
        panel.child:SetWidth(width)
        panel.text:SetWidth(width - 6)
    end
    local height = panel.text:GetStringHeight()
    panel.child:SetHeight(Finite(height) and math.max(1, height + 6) or 1)
    scroll:UpdateScrollChildRect()
    if follow then
        local newest = scroll:GetVerticalScrollRange()
        if Finite(newest) then scroll:SetVerticalScroll(newest) end
    end
    panel.renderedTab, panel.renderedWidth = tab, sized and width or nil
end

local function SetDraftTab(tab)
    local old, input = panel.inputTab, panel.input
    if old == tab then return end
    if old and D.byKey[old.key] == old then old.draft = PublicText(input:GetText()) end
    panel.inputTab = tab
    local draft = tab and tab.draft
    if tab then tab.draft = nil end
    input:SetText(draft or "")
end

local function RenderInput()
    local tab = D.selected
    SetDraftTab(tab)
    local hint = tab and S.Text("Reply to %s"):format(tab.label or "") or S.Text("Open a conversation first")
    panel.input.Instructions:SetText(hint)
end

local function LauncherCounts()
    return #D.tabs, D.TotalUnread() + D.nativeOnly
end

local function LauncherText()
    local open, unread = LauncherCounts()
    local countColor = open > 0 and "|cff57c7df" or "|cff8fa0b3"
    local text = S.Text("Whispers") .. " " .. countColor .. "(" .. open .. ")|r"
    if unread > 0 then text = text .. " |cffffd100+" .. unread .. "|r" end
    return text, open, unread
end

function W.UpdateLauncher()
    if not launcher or not launcher:IsShown() then return end
    local text, _, unread = LauncherText()
    launcher.label:SetText(text)
    local oldWidth = launcher:GetWidth()
    local width = launcher.label:GetStringWidth()
    if Finite(width) then
        local nextWidth = math.max(60, math.ceil(width) + 18)
        launcher:SetWidth(nextWidth)
        if S.editMode and oldWidth ~= nextWidth and not NS.InCombat() then
            S.RefreshOwnedMovers(MODULE)
        end
    end
    C.Tint(launcher.fill, unread > 0 and "3a2f12" or FLAT, 92)
end

function W.IsShown()
    return panel ~= nil and panel:IsShown()
end

function W.Refresh(backgroundDelivery)
    W.UpdateLauncher()
    if not W.IsShown() then return end
    local unread = D.TotalUnread()
    local title = S.Text("Whispers")
    panel.heading:SetText(unread > 0 and title .. " |cffffd100(" .. unread .. ")|r" or title)
    panel.status:SetText(StatusText())
    RenderTabs()
    RenderMessages(backgroundDelivery)
    RenderInput()
end
D.Changed = W.Refresh

------------------------------------------------------------------ window
local function Sent(box)
    local tab = panel.inputTab
    if not tab or not W.IsShown() then return end
    local text = PublicText(box:GetText())
    if not text or not handlers.send(text, tab) then return end
    if panel.inputTab == tab and PublicText(box:GetText()) == text then
        box:SetText("")
    elseif tab.draft == text then
        tab.draft = nil
    end
end

local function CreateInput()
    local input = S.CreateFrame("EditBox", nil, panel, "InputBoxInstructionsTemplate")
    input:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD + LIST_WIDTH + 16, PAD)
    input:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD - 4, PAD)
    input:SetHeight(INPUT_HEIGHT)
    input:SetAutoFocus(false)
    -- A whisper carries at most 255 bytes, as Blizzard's own chat line.
    input:SetMaxBytes(256)
    input:SetScript("OnEnterPressed", Sent)
    input:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
    local bridge = NS.HostBridge
    bridge.MenuEditBox(input)
    panel.input = input
end

local function CreateMessages()
    local scroll = S.CreateFrame("ScrollFrame", nil, panel, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel.list, "TOPRIGHT", 12, 0)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -32, PAD + INPUT_HEIGHT + 10)
    local child = S.CreateFrame("Frame", nil, scroll)
    child:SetSize(1, 1)
    local text = S.CreateFontString(child, nil, "ARTWORK")
    S.SetFont(text, nil, 12, "")
    text:SetPoint("TOPLEFT", child, "TOPLEFT", 2, -2)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    text:SetSpacing(2)
    scroll:SetScrollChild(child)
    panel.scroll, panel.child, panel.text = scroll, child, text
end

local function HeaderButton(label, x, width, action)
    local button = FlatButton(panel, width, 22)
    button:SetPoint("TOPRIGHT", panel, "TOPRIGHT", x, -11)
    button.label:SetText(S.Text(label))
    button:SetScript("OnClick", action)
    return button
end

-- The player's unsent draft stays; the shown conversations do not (a hidden window repaints on show).
local function WindowHidden()
    EndDrag(panel, "window")
    panel.input:ClearFocus()
    SetDraftTab(nil)
    panel.text:SetText("")
    panel.renderedTab, panel.renderedWidth = nil, nil
    for _, button in ipairs(panel.tabs) do button.tab = nil end
end

local function CreateWindow()
    panel = S.QoLWindow(480, 360, "", 14, true)
    panel:SetFrameStrata("HIGH")
    panel.tabs = {}
    panel.heading = S.QoLLabel(panel, "Whispers", 14)
    panel.heading:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -14)
    panel.status = S.QoLLabel(panel, "", 11)
    panel.status:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -32)
    panel.status:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -16, -32)
    panel.status:SetJustifyH("LEFT")
    panel.status:SetMaxLines(2)
    panel.status:SetTextColor(0.74, 0.81, 0.90)
    panel.list = S.CreateFrame("Frame", nil, panel)
    panel.list:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -HEADER - 6)
    panel.list:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD, PAD)
    panel.list:SetWidth(LIST_WIDTH)
    CreateMessages()
    CreateInput()
    HeaderButton("New", -46, 58, function() handlers.ask() end)
    HeaderButton("Close all", -110, 76, function() handlers.closeAll() end)
    panel.close:SetScript("OnClick", function() W.Hide() end)
    panel.dragHandle:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -194, 0)
    panel.dragHandle:SetScript("OnDragStart", function() BeginDrag(panel) end)
    panel.dragHandle:SetScript("OnDragStop", function() EndDrag(panel, "window") end)
    panel:SetScript("OnShow", W.Refresh)
    panel:SetScript("OnHide", WindowHidden)
    panel:Hide()
end

------------------------------------------------------------------ launcher
local function LauncherTip()
    local open, unread = LauncherCounts()
    local summary = unread > 0
        and S.Text("Open whispers: %d (%d unread)"):format(open, unread)
        or S.Text("Open whispers: %d"):format(open)
    local lines = {
        S.Text("Whisper messenger"),
        summary,
        S.Text("Click to open or close. Move in MSUF Edit Mode or Shift-drag."),
    }
    if D.nativeOnly > 0 then
        lines[4] = S.Text("Restricted whispers shown only in Blizzard chat: %d"):format(D.nativeOnly)
    end
    return table.concat(lines, "\n")
end

local function LauncherDrag(button)
    if S.editMode then return end
    local shift = IsShiftKeyDown()
    if S.Public(shift) and shift == true then BeginDrag(button) end
end

local function LauncherClick()
    if S.editMode then return end
    W.Toggle()
end

local function StateEpoch()
    local state = S.ModuleState(MODULE)
    if state ~= stateRef then
        stateRef = state
        stateEpoch = stateEpoch + 1
    end
    return state, stateEpoch
end

local function LauncherScale()
    local scale = launcher and launcher:GetScale()
    return Finite(scale) and scale > 0 and scale or 1
end

local function RoundPos(value)
    return math.floor(value * 10 + 0.5) / 10
end

local function PlaceLauncherAt(state, x, y)
    if not (launcher and Finite(x) and Finite(y)) then return false end
    EndDrag(launcher)
    launcher.placed, launcher.placementState = true, state
    launcher:ClearAllPoints()
    launcher:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    return true
end

function W.GetLauncherFrame()
    if config and config.launcher and launcher and launcher:IsShown() then return launcher end
end

local function CaptureLauncher()
    if not W.GetLauncherFrame() then return nil end
    local state, epoch = StateEpoch()
    if not state then return nil end
    local saved = SavedPoint(state, "launcher")
    local x = saved and saved.x or LAUNCHER_X
    local y = saved and saved.y or LAUNCHER_Y
    return { epoch = epoch, x = x, y = y, saved = saved ~= nil }
end

local function RestoreLauncher(snapshot)
    if NS.InCombat() or not W.GetLauncherFrame() or type(snapshot) ~= "table" then return false end
    local state, epoch = StateEpoch()
    if not state or snapshot.epoch ~= epoch then return false end
    if not (Finite(snapshot.x) and Finite(snapshot.y)) then return false end
    if snapshot.saved then
        state.launcher = { x = snapshot.x, y = snapshot.y }
        return PlaceLauncherAt(state, snapshot.x, snapshot.y)
    end
    state.launcher = nil
    return PlaceLauncherAt(state, LAUNCHER_X, LAUNCHER_Y)
end

local function MoveLauncher(request)
    if NS.InCombat() or not W.GetLauncherFrame() or type(request) ~= "table" then return false end
    local snapshot = request.state
    local state, epoch = StateEpoch()
    if type(snapshot) ~= "table" or not state or snapshot.epoch ~= epoch then return false end
    if not (Finite(snapshot.x) and Finite(snapshot.y)
        and Finite(request.deltaX) and Finite(request.deltaY)) then return false end
    local scale = LauncherScale()
    local x = snapshot.x + request.deltaX / scale
    local y = snapshot.y + request.deltaY / scale
    if not (Finite(x) and Finite(y)) then return false end
    if request.phase ~= "commit" then return PlaceLauncherAt(state, x, y) end
    x, y = RoundPos(x), RoundPos(y)
    state.launcher = { x = x, y = y }
    return PlaceLauncherAt(state, x, y)
end

local function ResetLauncher()
    if NS.InCombat() or not W.GetLauncherFrame() then return false end
    local state = StateEpoch()
    if not state then return false end
    state.launcher = nil
    return PlaceLauncherAt(state, LAUNCHER_X, LAUNCHER_Y)
end

local function LauncherAxisControl(axis)
    return {
        id = axis, label = axis:upper(), kind = "number", min = -5000, max = 5000, step = 1,
        get = function()
            local snapshot = CaptureLauncher()
            return snapshot and snapshot[axis] or 0
        end,
        set = function(value)
            if NS.InCombat() or not Finite(value) then return false end
            local snapshot, state = CaptureLauncher(), StateEpoch()
            if not (snapshot and state) then return false end
            local x, y = snapshot.x, snapshot.y
            if axis == "x" then x = RoundPos(value) else y = RoundPos(value) end
            state.launcher = { x = x, y = y }
            return PlaceLauncherAt(state, x, y)
        end,
    }
end

function W.LauncherMoverControls()
    return { LauncherAxisControl("x"), LauncherAxisControl("y") }
end

function W.LauncherNativePosition()
    return { capture = CaptureLauncher, restore = RestoreLauncher, move = MoveLauncher, reset = ResetLauncher }
end

local function CreateLauncher()
    launcher = FlatButton(UIParent, 80, 22)
    launcher:SetFrameStrata("MEDIUM")
    launcher:SetMovable(true)
    launcher:SetClampedToScreen(true)
    launcher:RegisterForDrag("LeftButton")
    launcher:SetScript("OnDragStart", LauncherDrag)
    launcher:SetScript("OnDragStop", function(button) EndDrag(button, "launcher") end)
    launcher:SetScript("OnClick", LauncherClick)
    launcher:SetScript("OnEnter", function(button) C.ShowTooltip(button, LauncherTip()) end)
    launcher:SetScript("OnLeave", C.HideTooltip)
    launcher:SetScript("OnHide", C.HideTooltip)
end

------------------------------------------------------------------ visibility
function W.Apply(settings)
    config = settings
    local state = StateEpoch()
    local wasShown = launcher ~= nil and launcher:IsShown() == true
    if settings.launcher and not launcher then CreateLauncher() end
    if launcher then
        if S.editMode then EndDrag(launcher, "launcher") end
        Place(launcher, state, "launcher", "BOTTOMLEFT", LAUNCHER_X, LAUNCHER_Y)
        S.ApplyHUDLayer(launcher, settings.launcherLayer)
        if settings.launcher then
            launcher:Show()
        else
            EndDrag(launcher, "launcher")
            launcher:Hide()
        end
    end
    local isShown = launcher ~= nil and launcher:IsShown() == true
    if wasShown ~= isShown and not NS.InCombat() then
        S.RefreshOwnedMovers(MODULE)
    end
    if panel then
        Place(panel, state, "window", "CENTER", 0, 0)
        S.ApplyHUDLayer(panel, settings.surfaceLayer)
        panel:SetSize(settings.width, settings.height)
        S.SetStyledFont(panel.text, S.ResolveFont(settings.font), settings.fontSize, NS.PrefixedTextArgs(settings, "font"))
        panel.text:SetTextColor(S.RGB(settings.textColor))
    end
    -- The chat's control shape; the refresh below repaints the tabs' and launcher's own colours.
    for button, height in pairs(flatButtons) do
        if button.fontRevision ~= S.FontRevision then
            button.fontRevision = S.FontRevision
            S.SetFont(button.label, nil, 12, "")
        end
        if C.ShapeFill(button.fill, C.ControlShape(height, S.Config("chat"))) then C.Tint(button.fill, FLAT, 92) end
    end
    W.Refresh()
end

function W.Show()
    if not config then return end
    if not panel then
        CreateWindow()
        W.Apply(config)
    end
    hiddenForCombat, openAfterCombat = false, false
    D.RestoreRecent(RESTORE_TABS)
    if not D.selected then D.selected = D.tabs[1] end
    D.Seed(D.selected)
    D.MarkRead(D.selected)
    D.nativeOnly = 0
    if W.IsShown() then W.Refresh() else panel:Show() end
end

-- The player's own close: nothing comes back after combat.
function W.Hide()
    hiddenForCombat, openAfterCombat = false, false
    if panel then panel:Hide() end
    W.UpdateLauncher()
end

function W.Toggle()
    if W.IsShown() then W.Hide() else W.Show() end
end

function W.FocusInput()
    if W.IsShown() and D.selected then panel.input:SetFocus() end
end

-- Combat start hides an open window; it returns when combat ends, as does
-- one a new whisper asked to open meanwhile. Unread lines keep counting on
-- the launcher.
function W.CombatStarted(hide)
    if hide and W.IsShown() then
        panel:Hide()
        hiddenForCombat = true
    end
end

-- Of several whispers the first one gets the window, as out of combat, where
-- the next ones find it open; another one only when its tab had to close.
function W.OpenAfterCombat(tab)
    local first = openAfterCombat
    if not first or D.byKey[first.key] ~= first then openAfterCombat = tab end
end

function W.CombatEnded()
    local returning, tab = hiddenForCombat, openAfterCombat
    hiddenForCombat, openAfterCombat = false, false
    if not returning and (not tab or D.byKey[tab.key] ~= tab) then return end
    if W.IsShown() then return end
    -- A window that was open before the fight keeps its conversation.
    if not returning then D.Select(tab) end
    W.Show()
end

function W.Release()
    hiddenForCombat, openAfterCombat = false, false
    if panel then
        panel:Hide()
        panel.input:SetText("")
        panel.placed, panel.placementState = nil, nil
    end
    if launcher then
        EndDrag(launcher)
        C.HideTooltip(launcher)
        launcher:Hide()
        launcher.placed, launcher.placementState = nil, nil
    end
    config = nil
end
