local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
-- Opt-in copy chooser: a Copy button on each chat window opens one shared
-- dialog over the window's readable lines. A snapshot lives only while the
-- dialog is open, so typing a search never walks the native message buffer.
-- Copy all takes the latest complete snapshot when clicked.
local M = C.M
local ROWS, WIDTH, INSET = 10, 500, 16
local ALL_BUTTON_WIDTH, ACTION_HEIGHT = 130, 27
local CHOOSER = { rows = ROWS, height = 457 }
local SEARCH_ROW_TOP, ROW_STEP = -112, 26
local COPY_HEIGHT = C.COPY_HEIGHT
-- InputScrollFrameTemplate keeps native scrolling and selection. Only the
-- inherited background pieces are replaced, on our own scroll frame.
local INPUT_ART = {
    "TopLeftTex", "TopTex", "TopRightTex", "LeftTex", "MiddleTex", "RightTex",
    "BottomLeftTex", "BottomTex", "BottomRightTex",
}
local TEXT = {
    copy = S.Text("Copy"),
    copyTooltip = S.Text("Copy a recent chat message"),
    copyHint = S.Text("Choose a line, then press Ctrl+C"),
    copyEmpty = S.Text("No recent messages to copy"),
    copyAll = S.Text("Copy all"),
    copyAllHint = S.Text("Every line is selected, press Ctrl+C"),
    copyURL = S.Text("Copy this URL with Ctrl+C"),
    search = S.Text("Search this chat tab"),
    noMatches = S.Text("No chat messages match this search."),
    range = S.Text("%d–%d of %d"),
    back = S.Text("Back to messages"),
}
local Fill, Tint, ShowTooltip, HideTooltip = C.Fill, C.Tint, C.ShowTooltip, C.HideTooltip

-- Chat windows follow the Suite skin independently of the optional Core menu
-- skin. Keep a single owner for each surface, including on a later skin toggle.
local SHELL = { role = "shell", radius = 8 }
local INPUT = { role = "input", useControlShape = true }
local CARD = { role = "card" }
local ACTION = { role = "button", useControlShape = true, ownedArt = true }
local CLOSE = { role = "buttonDanger", useControlShape = true, ownedArt = true }
local WHITE = "Interface\\Buttons\\WHITE8X8"
local BACKDROP = { bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 }
local FALLBACK = {
    title = { 1, 1, 1 }, text = { .92, .95, 1 }, muted = { .74, .81, .90 },
    surface = { .06, .08, .11 }, raised = { .09, .13, .18 }, hover = { .30, .58, .82, .25 },
    background = { .035, .049, .068, .99 }, border = { .25, .36, .49, .85 },
}
local MENU = { surface = "panel", raised = "panel2", hover = "pillHover", background = "bg" }

local function Color(skin, token)
    if skin then return skin:GetColor(token) end
    local bridge = NS.HostBridge
    local color = bridge and bridge.MenuColor and bridge.MenuColor(MENU[token] or token)
    return unpack(color or FALLBACK[token])
end

local function Surface(skin, frame, spec)
    -- An applied target belongs to the engine until release. In particular,
    -- reopening in combat must not cover an existing skin with a fallback.
    local status = skin and skin.GetTargetStatus and skin:GetTargetStatus(frame)
    if skin and status ~= "applied" then
        local paint = spec.ownedArt and skin.SkinButton or skin.SkinFrame
        local _, result = paint(skin, frame, spec)
        status = result
    end
    local themed = status == "applied"
    if themed then
        if frame.copyBackdrop then frame:SetBackdrop(nil) end
    else
        frame:SetBackdrop(BACKDROP)
        frame:SetBackdropColor(Color(skin, spec == SHELL and "background" or "surface"))
        frame:SetBackdropBorderColor(Color(skin, "border"))
    end
    frame.copyBackdrop = not themed
    if frame.copyHover then
        frame.copyHover:SetShown(not themed)
        frame.copyHover:SetColorTexture(Color(skin, "hover"))
    end
end

local function TextStyle(panel, label, size, token)
    S.SetFont(label, panel.copyFont, size, "")
    label:SetTextColor(Color(panel.copySkin, token or "text"))
end

local function StyleAllView(panel)
    local view = panel.allView
    if panel.ownedChrome then
        Surface(panel.copySkin, view, CARD)
    else
        S.QoLCopySurface(view, "card")
    end
    TextStyle(panel, view.EditBox, 12)
end

local function StyleAction(panel, button)
    if not button.copyLabel then return end
    if panel.ownedChrome then Surface(panel.copySkin, button, ACTION)
    else
        S.QoLCopySurface(button, "card")
        button.copyHover:SetColorTexture(Color(nil, "hover"))
    end
    TextStyle(panel, button.copyLabel, 12)
end

local function StyleDialog(panel, skin)
    if not panel or not panel:IsShown() then return end
    panel.copySkin, panel.copyFont = skin, skin and skin:GetFont()
    if panel.ownedChrome then
        Surface(skin, panel, SHELL)
        Surface(skin, panel.edit, INPUT)
        Surface(skin, panel.close, CLOSE)
        TextStyle(panel, panel.close.caption, 13)
    end
    if panel.copyTitle then TextStyle(panel, panel.copyTitle, 15, "title") end
    TextStyle(panel, panel.edit, 12)
    TextStyle(panel, panel.hint, 12, "muted")
    if not panel.search then return end
    if panel.ownedChrome then Surface(skin, panel.search, INPUT) end
    TextStyle(panel, panel.search, 12)
    TextStyle(panel, panel.search.Instructions, 12, "muted")
    TextStyle(panel, panel.counter, 11, "muted")
    StyleAction(panel, panel.copyAll)
    StyleAction(panel, panel.previous)
    StyleAction(panel, panel.next)
    for i, row in ipairs(panel.rows) do
        row.shade:SetColorTexture(Color(skin, i % 2 == 0 and "raised" or "surface"))
        row.copyHover:SetColorTexture(Color(skin, "hover"))
        TextStyle(panel, row.label, 12)
    end
    if panel.allView then StyleAllView(panel) end
end

-- Repaint only visible windows. Skin changes must not touch the message
-- snapshot, the query, focus or the selection in either edit box.
local watchedSkin
function C.RefreshCopyStyle()
    local main, saved = M.copyDialog, M.savedCopyDialog
    if not (main and main:IsShown() or saved and saved:IsShown()) then return end
    local skin = (main or saved).ownedChrome and NS.Skin.Acquire("chat") or nil
    if skin and watchedSkin ~= skin and skin.SetTargetNotifications and skin:SetTargetNotifications(true) then
        -- A first open in combat gets temporary art until the engine settles.
        hooksecurefunc(skin, "OnTargetsSettled", C.RefreshCopyStyle)
        watchedSkin = skin
    end
    NS.HostBridge.WatchMenuAppearance(M, C.RefreshCopyStyle)
    StyleDialog(main, skin)
    StyleDialog(saved, skin)
end

function C.NewChatCopyDialog(title, hint, width, options)
    options.owned = NS.Skin ~= nil
    local panel = S.QoLCopyDialog(title, hint, width, options)
    panel.ownedChrome = options.owned
    panel:SetScript("OnShow", C.RefreshCopyStyle)
    return panel
end

function C.PlainChatMessage(text)
    -- GetMessageInfo returns Blizzard's rendered line, including a timestamp
    -- if its native setting is enabled. Present readable text in the copy box.
    local plain = text:gsub("|H.-|h(.-)|h", "%1")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[%w_]+:", ""):gsub("|r", "")
        :gsub("|T.-|t", ""):gsub("|A.-|a", "")
    return plain
end

local function SetCopyOpen(open)
    if M.copyOpen == open then return end
    M.copyOpen = open
    if not M.historyOpen then C.RefreshChatCVars() end
end

-- Also clears the chosen text, so a closed dialog keeps no chat content. Under
-- a hidden UI (Alt+Z, a movie) Hide runs no OnHide, so the page is reset here.
local ResetCopyDialog
local function HideCopyDialog(panel)
    if not panel then return end
    S.QoLClearCopy(panel)
    if panel.chatFrame or panel.allView and panel.allView:IsShown() then ResetCopyDialog(panel) end
    if panel == M.copyDialog then SetCopyOpen(nil) end
end
C.HideCopyDialog = HideCopyDialog

local function ReadMessages(frame, first, last, step)
    local lines, kept = {}, 0
    for index = first, last, step do
        local message = S.PublicText(frame:GetMessageInfo(index))
        if message and message ~= "" then
            kept = kept + 1
            lines[kept] = C.PlainChatMessage(message)
        end
    end
    return lines
end

-- Blizzard's multi-line input with its scroll bar (InputScrollFrameTemplate
-- sizes its box from the frame's width when it loads, before this size).
local function CreateAllView(panel)
    local view = S.CreateFrame("ScrollFrame", nil, panel, "InputScrollFrameTemplate,BackdropTemplate")
    view:SetPoint("TOPLEFT", panel.rows[1], "TOPLEFT")
    view:SetPoint("BOTTOMRIGHT", panel.edit, "BOTTOMRIGHT")
    for _, key in ipairs(INPUT_ART) do view[key]:Hide() end
    view.CharCount:Hide()
    view.EditBox:SetWidth(WIDTH - 2 * INSET - 18)
    view.EditBox:SetTextInsets(10, 6, 6, 6)
    view.EditBox:SetScript("OnEscapePressed", function() HideCopyDialog(panel) end)
    view:Hide()
    panel.allView = view
    StyleAllView(panel)
    return view
end

-- Back to the chooser: the Copy all box gives up its text.
local function CloseAllView(panel)
    local view = panel.allView
    if not view then return end
    view.EditBox:ClearFocus()
    view.EditBox:SetText("")
    view:Hide()
    panel.edit:Show()
end

local function ShowRows(panel)
    local matches, offset = panel.matches, panel.offset
    for i, row in ipairs(panel.rows) do
        row.message = matches[offset + i]
        row.label:SetText(row.message or "")
        row:SetShown(row.message ~= nil)
    end
    local count = #matches
    local empty = panel.search:GetText() == "" and TEXT.copyEmpty or TEXT.noMatches
    panel.hint:SetText(count > 0 and TEXT.copyHint or empty)
    panel.counter:SetText(TEXT.range:format(count > 0 and offset + 1 or 0, math.min(count, offset + ROWS), count))
    panel.previous:SetEnabled(offset > 0)
    panel.next:SetEnabled(offset + ROWS < count)
end

local function SetActionText(button, text)
    if button.copyLabel then button.copyLabel:SetText(text) else button:SetText(text) end
end

local function ShowNavigation(panel, shown)
    panel.search:SetShown(shown)
    panel.previous:SetShown(shown)
    panel.next:SetShown(shown)
    panel.counter:SetShown(shown)
end

local function SearchChanged(search)
    local panel = search:GetParent()
    search.Instructions:SetShown(search:GetText() == "")
    if not panel.lines then return end
    local query, matches = NS.InventoryRules.Fold(search:GetText()), panel.matches
    local count = 0
    if query ~= "" and not panel.searchLines then
        panel.searchLines = {}
        for i, line in ipairs(panel.lines) do panel.searchLines[i] = NS.InventoryRules.Fold(line) end
    end
    for i, line in ipairs(panel.lines) do
        if query == "" or panel.searchLines[i]:find(query, 1, true) then
            count = count + 1
            matches[count] = line
        end
    end
    for i = #matches, count + 1, -1 do matches[i] = nil end
    panel.offset = 0
    panel.edit:SetText("")
    ShowRows(panel)
end

local function ShowAllText(panel, text)
    for _, row in ipairs(panel.rows) do row:Hide() end
    local view = panel.allView or CreateAllView(panel)
    panel.edit:Hide()
    view:Show()
    view.EditBox:SetText(text)
    panel.hint:SetText(TEXT.copyAllHint)
    view.EditBox:SetFocus()
    view.EditBox:HighlightText()
end

local function CopyAll(panel)
    if panel.allOpen then
        panel.allOpen = nil
        CloseAllView(panel)
        SetActionText(panel.copyAll, TEXT.copyAll)
        ShowNavigation(panel, true)
        ShowRows(panel)
        return
    end
    local frame = panel.chatFrame
    if not frame or NS.Safety.IsForbidden(frame) then return end
    local count = frame:GetNumMessages()
    if not S.Number(count) then return end
    local text = table.concat(ReadMessages(frame, 1, count, 1), "\n")
    if text == "" then
        panel.hint:SetText(TEXT.copyEmpty)
        return
    end
    panel.allOpen = true
    panel.search:ClearFocus()
    ShowNavigation(panel, false)
    SetActionText(panel.copyAll, TEXT.back)
    ShowAllText(panel, text)
end

local function CreateActionButton(panel, text, width, action)
    local bridge = NS.HostBridge
    local button = not panel.ownedChrome and bridge and bridge.MenuButton(panel, width, ACTION_HEIGHT)
    if not button then
        button = S.CreateFrame("Button", nil, panel, "BackdropTemplate")
        button:SetSize(width, ACTION_HEIGHT)
        local hover = S.CreateTexture(button, nil, "HIGHLIGHT")
        hover:SetAllPoints(button)
        button.copyHover = hover
        local label = S.CreateFontString(button, nil, "ARTWORK")
        S.SetFont(label, nil, 12, "")
        label:SetPoint("CENTER")
        button.copyLabel = label
        if not panel.ownedChrome then StyleAction(panel, button) end
    end
    SetActionText(button, text)
    button:SetScript("OnClick", action)
    return button
end

local function AddSearch(panel)
    local search = S.CreateFrame("EditBox", nil, panel, "InputBoxScriptTemplate,BackdropTemplate")
    search:SetTextInsets(10, 10, 0, 0)
    S.SetFont(search, nil, 12, "")
    search.Instructions = S.CreateFontString(search, nil, "ARTWORK")
    search.Instructions:SetPoint("LEFT", 10, 0)
    search.Instructions:SetPoint("RIGHT", -10, 0)
    search.Instructions:SetJustifyH("LEFT")
    search.Instructions:SetMaxLines(1)
    S.SetFont(search.Instructions, nil, 12, "")
    search:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, -76)
    search:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -INSET, -76)
    search:SetHeight(27)
    search:SetAutoFocus(false)
    search:SetMaxBytes(512)
    search.Instructions:SetText(TEXT.search)
    search:SetScript("OnTextChanged", SearchChanged)
    search:SetScript("OnEscapePressed", function(edit) edit:ClearFocus() end)
    if not panel.ownedChrome and not (NS.HostBridge and NS.HostBridge.MenuInput(search)) then
        S.QoLCopySurface(search, "card")
    end
    panel.search = search
    for i, row in ipairs(panel.rows) do
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", INSET, SEARCH_ROW_TOP - (i - 1) * ROW_STEP)
    end
end

local function AddNavigation(panel)
    panel.previous = CreateActionButton(panel, S.Text("Previous"), 96, function()
        panel.offset = math.max(0, panel.offset - ROWS)
        ShowRows(panel)
    end)
    panel.previous:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", INSET, 49)
    panel.next = CreateActionButton(panel, S.Text("Next"), 96, function()
        panel.offset = panel.offset + ROWS
        ShowRows(panel)
    end)
    panel.next:SetPoint("LEFT", panel.previous, "RIGHT", 8, 0)
    panel.counter = S.QoLLabel(panel, "", 11)
    panel.counter:SetPoint("LEFT", panel.next, "RIGHT", 12, 0)
end

function ResetCopyDialog(panel)
    panel.chatFrame, panel.lines, panel.matches, panel.searchLines, panel.allOpen = nil, nil, nil, nil, nil
    panel.search:ClearFocus()
    panel.search:SetText("")
    panel.edit:ClearFocus()
    panel.edit:SetText("")
    CloseAllView(panel)
    for _, row in ipairs(panel.rows) do
        row.message = nil
        row.label:SetText("")
        row:Hide()
    end
end

-- A hidden UI runs this too: the window itself stays shown then and keeps its page.
local function CopyDialogHidden(panel)
    if not panel:IsShown() then
        ResetCopyDialog(panel)
        return SetCopyOpen(nil)
    end
    panel.search:ClearFocus()
    panel.edit:ClearFocus()
    if panel.allView then panel.allView.EditBox:ClearFocus() end
end

local function CreateCopyDialog()
    local panel = C.NewChatCopyDialog("Copy chat message (drag to move)", "Choose a line, then press Ctrl+C", WIDTH, CHOOSER)
    panel.copyAll = CreateActionButton(panel, TEXT.copyAll, ALL_BUTTON_WIDTH, function() CopyAll(panel) end)
    panel.copyAll:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -INSET, -43)
    panel.hint:SetPoint("TOPRIGHT", panel.copyAll, "TOPLEFT", -12, 0)
    AddSearch(panel)
    AddNavigation(panel)
    panel:SetScript("OnHide", CopyDialogHidden)
    return panel
end

local function ShowCopyDialog(self, frame)
    if not (self.config.copyMessages or self.config.headerToolbar) or not frame or NS.Safety.IsForbidden(frame) then return end
    local count = frame:GetNumMessages()
    if not S.Number(count) then return end
    local panel = self.copyDialog or CreateCopyDialog()
    self.copyDialog = panel
    ResetCopyDialog(panel)
    panel.chatFrame, panel.lines, panel.matches = frame, ReadMessages(frame, count, 1, -1), {}
    SetActionText(panel.copyAll, TEXT.copyAll)
    panel.copyAll:Show()
    ShowNavigation(panel, true)
    SearchChanged(panel.search)
    panel:Show()
    SetCopyOpen(true)
end

C.OpenCopyDialog = ShowCopyDialog

local function CopyButtonClick(button) ShowCopyDialog(M, button.chatFrame) end

local function PrepareSingle()
    local panel = M.copyDialog or CreateCopyDialog()
    M.copyDialog = panel
    ResetCopyDialog(panel)
    ShowNavigation(panel, false)
    panel.copyAll:Hide()
    SetCopyOpen(true)
    return panel
end

-- Links already present in chat may outlive the enabled message options.
function C.ShowURL(url)
    local panel = PrepareSingle()
    panel.hint:SetText(TEXT.copyURL)
    S.QoLShowCopy(panel, url)
end

function C.ShowChatLine(text)
    local line = S.PublicText(text)
    if not line or line == "" then return end
    local panel = PrepareSingle()
    panel.hint:SetText(TEXT.copyHint)
    S.QoLShowCopy(panel, C.PlainChatMessage(line))
end

function C.ShowChatTranscript(text)
    local panel = PrepareSingle()
    panel:Show()
    ShowAllText(panel, text)
end

local function CopyButtonEnter(button) ShowTooltip(button, TEXT.copyTooltip) end

local function CreateCopyButton(frame)
    local button = S.CreateFrame("Button", nil, frame)
    button.chatFrame = frame
    button:SetSize(C.COPY_WIDTH, COPY_HEIGHT)
    button:SetFrameStrata("MEDIUM")
    local fill = Fill(button, "BACKGROUND")
    fill:SetAllPoints(button)
    button.fill = fill
    local label = S.CreateFontString(button, nil, "ARTWORK", "GameFontNormalSmall")
    label:SetPoint("CENTER", button, "CENTER")
    label:SetText(TEXT.copy)
    button:SetScript("OnClick", CopyButtonClick)
    button:SetScript("OnEnter", CopyButtonEnter)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("OnHide", HideTooltip)
    return button
end

-- The separate header uses its second slot for history search.
function C.HeaderHasCopy(config)
    return config.headerToolbar and not config.separateHeader
end

function C.ApplyCopyButton(self, visual, frame, top)
    if not self.config.copyMessages or C.HeaderHasCopy(self.config) and frame.isDocked then
        if visual.copyButton then visual.copyButton:Hide() end
        -- URLs, transcripts and individual lines also work without either chooser button.
        local panel = self.copyDialog
        if panel and panel.chatFrame and not self.config.copyMessages and not self.config.headerToolbar then
            HideCopyDialog(panel)
        end
        return
    end
    local button = visual.copyButton or CreateCopyButton(frame)
    visual.copyButton = button
    C.PlaceCopyButton(button, frame, self.config, top, frame.isDocked)
    button:SetFrameLevel(frame:GetFrameLevel() + 4)
    C.ShapeFill(button.fill, C.ControlShape(COPY_HEIGHT, self.config))
    Tint(button.fill, self.config.panelColor, 95)
    button:Show()
end
