-- The + of the chat's "Separate header" stands 14 px behind the last visible docked tab, whatever "Space between tabs"
-- says (0 is the default) and wherever the tab row was moved to, and follows the row as tabs come and go. Without
-- room it keeps the slot at the dock's edge. Without a gap the tabs themselves keep Blizzard's own anchors. The whole
-- Chat runtime runs on frames with real horizontal edges; the menu's sample goes through the same painter.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end

-- Horizontal edges from the first anchor, as the client resolves them.
local function Edges(frame, left)
    function frame:GetLeft()
        local point, relative, edge, x = self:GetPoint(1)
        if not point then return left or 0 end
        local at = (edge:find("RIGHT") and relative:GetRight() or relative:GetLeft()) + (x or 0)
        return point:find("RIGHT") and at - self:GetWidth() or at
    end
    function frame:GetRight() return self:GetLeft() + self:GetWidth() end
    return frame
end

local function Run(client)
    arg = { root, client, nil, "geometry" }
    local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
    local S, M, dock = F.Suite, F.module, GENERAL_CHAT_DOCK
    local c = M.config
    F.NS.Client = { isForever = client == "Forever" }
    for key, value in pairs((Support.CatalogDefaults(root, "chat", nil, F.NS.Client))) do c[key] = value end
    Check(c.tabGap == 0, "the tabs have room between them by default")
    c.headerToolbar, c.separateHeader = true, true
    local create = CreateFrame
    CreateFrame = function(...) return Edges(create(...)) end
    S.CreateFrame, S.WindowGrip = CreateFrame, { Bind = function() end }

    -- The dock lies on the window's top edge, the static tabs in it, the others in its scroll child.
    ChatFrame1:SetSize(420, 200)
    Edges(ChatFrame1, 32)
    Edges(dock):SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 3)
    dock:SetWidth(420)
    local scroll, child = Edges(F.Frame()), Edges(F.Frame())
    child:SetPoint("LEFT", scroll, "LEFT", 0, 0)
    dock.scrollFrame, scroll.GetScrollChild = scroll, function() return child end
    for _, region in ipairs({ dock, child }) do region.GetBottom = function() return 100 end end
    local function Window(id, title, width, static)
        local frame, tab = _G["ChatFrame" .. id] or F.Frame("ChatFrame" .. id), _G["ChatFrame" .. id .. "Tab"]
        tab = Edges(tab or F.Frame("ChatFrame" .. id .. "Tab"))
        _G["ChatFrame" .. id], _G["ChatFrame" .. id .. "Tab"] = frame, tab
        frame.isStaticDocked, frame.editBox = static, frame.editBox or F.Frame("ChatFrame" .. id .. "EditBox")
        tab.Left, tab.Text = tab:CreateTexture(), tab:CreateFontString()
        tab.Text:SetText(title)
        tab:SetWidth(width)
        if id > 1 then CHAT_FRAMES[#CHAT_FRAMES + 1] = "ChatFrame" .. id end
        return frame
    end
    local general, log = Window(1, "General", 64, true), Window(2, "Combat Log", 80, true)
    local trade, guild, long = Window(4, "Trade", 58), Window(5, "Guild", 70), Window(6, "A long name", 190)
    COMBATLOG = log

    -- FCFDock_UpdateTabs (Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua, both clients), then its report.
    local function Dock(...)
        local lastStatic, lastDynamic
        dock.DOCKED_CHAT_FRAMES, dock.selected = { ... }, general
        for _, frame in ipairs({ log, trade, guild, long }) do
            frame.isDocked = nil
            _G[frame:GetName() .. "Tab"]:Hide()
        end
        for _, frame in ipairs(dock.DOCKED_CHAT_FRAMES) do
            local tab, static = _G[frame:GetName() .. "Tab"], frame.isStaticDocked
            frame.isDocked = 1
            tab:Show()
            tab:ClearAllPoints()
            local last = static and lastStatic or not static and lastDynamic
            if last then tab:SetPoint("LEFT", last, "RIGHT", 1, 0)
            elseif static then tab:SetPoint("BOTTOMLEFT", dock, "BOTTOMLEFT", 0, 0)
            else tab:SetPoint("LEFT", child, "LEFT", 0, -1) end
            if static then lastStatic = tab else lastDynamic = tab end
        end
        scroll:ClearAllPoints()
        scroll:SetPoint("LEFT", lastStatic, "RIGHT", 0, 0)
    end
    local function Report()
        F.state.Report("layout")
        F.flush()
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
    end
    local function Refresh()
        M:Refresh()
        F.flush()
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
    end
    -- Center of the + in the window's own coordinates: `right` of the window's right edge, or behind the tab.
    local function Expect(where, tab, right)
        local point, relative, edge, x = M.toolbar.buttons[1]:GetPoint(1)
        Check(point == "CENTER" and relative == general and edge == "TOPLEFT", client .. ", " .. where .. ": the + left the window")
        local expected = tab and tab:GetRight() - general:GetLeft() + 14 or 420 + right
        Check(x == expected, ("%s, %s: the + stands at %s instead of %s"):format(client, where, x, expected))
    end

    Dock(general, trade, guild)
    M:Enable()
    F.flush()
    for _, gap in ipairs({ 0, 3, 0 }) do
        c.tabGap = gap
        Refresh()
        Expect("gap " .. gap, ChatFrame5Tab)
        local _, relative, _, x = ChatFrame5Tab:GetPoint(1)
        Check(relative == ChatFrame4Tab and x == 1 + gap, client .. ": the tabs do not stand " .. gap .. " apart")
    end
    Check(not F.context.anchors[ChatFrame5Tab], client .. ": a tab lost Blizzard's anchor without a gap")

    Dock(general, trade)
    Report()
    Expect("a tab closed", ChatFrame4Tab)
    Dock(general)
    Report()
    Expect("only General", ChatFrame1Tab)
    Dock(general, log)
    Report()
    Expect("the combat log last", ChatFrame2Tab)
    c.hideCombatLogTab = true
    Refresh()
    Check(not ChatFrame2Tab:IsShown(), client .. ": the combat log tab is still there")
    Expect("the combat log tab hidden", ChatFrame1Tab)
    c.hideCombatLogTab = false
    Dock(general, log, trade, guild, long)
    Refresh()
    Expect("no room", nil, -10)

    -- "Horizontal position" moves the whole row, its tabs and the slot at its edge.
    for _, offset in ipairs({ 30, -30 }) do
        c.tabX = offset
        Dock(general, trade)
        Refresh()
        Check(ChatFrame1Tab:GetLeft() == 32 + offset, client .. ": the tab row did not move")
        Expect("the row moved by " .. offset, ChatFrame4Tab)
        Dock(general, log, trade, guild, long)
        Refresh()
        Expect("no room in the row moved by " .. offset, nil, offset - 10)
    end

    -- The menu's sample regions (Pages/Chat/ChatPreview.lua).
    local sample = Edges(F.Frame("Sample"), 12)
    sample:SetSize(420, 160)
    local function Frame() return Edges(F.Frame()) end
    local function Text()
        local text = sample:CreateFontString()
        text.SetSpacing = function() end
        return text
    end
    local parts = { sample = sample, tabGroup = Frame(), sidebar = Frame(), copy = Frame(), input = Frame(), prompt = Text(),
        fonts = {}, tabs = { Frame(), Frame() }, icons = {}, messageLines = { Text() } }
    for i = 1, 7 do parts.icons[i] = Frame() end
    for _, tab in ipairs(parts.tabs) do tab.Text = Text() end
    for _, values in ipairs({ { 0, 0 }, { 0, 5 }, { 30, 0 }, { -30, 0 } }) do
        c.tabX, c.tabGap = values[1], values[2]
        S.ChatPaintMenuPreview(parts, c)
        local x = select(4, parts.toolbar.buttons[1]:GetPoint(1))
        Check(x == parts.tabs[2]:GetRight() - sample:GetLeft() + 14, ("%s: the preview's + stands at %s, its last tab ends at %s"):format(
            client, x, parts.tabs[2]:GetRight() - sample:GetLeft()))
    end
    -- The separate header searches saved history. Copy still needs its own slot for live messages.
    c.tabX, c.copyMessages = 0, true
    general.messages = { "only in General", "secret" }
    general:SetWidth(240)
    sample:SetWidth(240)
    parts.copy:SetSize(46, 19)
    Dock(general, trade, guild, long)
    Refresh()
    S.ChatPaintMenuPreview(parts, c)
    local copy, slot = M.visuals[general].copyButton, M.toolbar.buttons[2]
    Check(copy and copy:IsShown() and slot.action == "search", client .. ": missing Copy beside history search")
    Check(parts.copy:IsShown() and parts.toolbar.buttons[2].action == "search", client .. ": missing preview Copy")
    local plus = M.toolbar.buttons[1]
    local function CheckRow()
        local _, _, _, x, y = plus:GetPoint(1)
        local _, _, _, dx, dy = copy:GetPoint(1)
        local _, _, _, px, py = parts.copy:GetPoint(1)
        local _, _, _, _, previewY = parts.toolbar.buttons[1]:GetPoint(1)
        local half = plus:GetWidth() / 2
        Check(copy:IsShown() and plus:IsShown() and parts.copy:IsShown() and dx == c.copyButtonX - 4
            and dx == px and dy == py and y == previewY, client .. ": Copy or tab position differs in preview")
        Check(dock:GetWidth() == parts.tabGroup:GetWidth() and dock:GetWidth() == general:GetWidth() - 24,
            client .. ": Copy took space from native tabs")
        Check(x + half < general:GetWidth() + dx - copy:GetWidth() or y - half > dy or y + half < dy - copy:GetHeight(),
            client .. ": Copy overlaps the plus")
        Check(select(5, dock:GetPoint(1)) > dy and dy - copy:GetHeight() >= F.Chat.SeparateHeight(c),
            client .. ": Copy overlaps the dock or the header tools")
    end
    for _, offsets in ipairs({ { 0, 0, 0, 0 }, { 30, 0, 0, 0 }, { -30, 6, -40, 8 }, { 0, -8, -24, -10 } }) do
        c.tabX, c.tabY, c.copyButtonX, c.copyButtonY = unpack(offsets)
        Refresh()
        S.ChatPaintMenuPreview(parts, c)
        CheckRow()
        Check(dock:GetRight() <= general:GetLeft() + select(4, plus:GetPoint(1)) - plus:GetWidth() / 2,
            client .. ": the plus blocks overflow")
        Check(c.tabX == offsets[1] and c.tabY == offsets[2] and c.copyButtonX == offsets[3] and c.copyButtonY == offsets[4],
            client .. ": layout changed saved offsets")
    end
    -- No displacement when the saved row is already clear horizontally or vertically.
    for _, offsets in ipairs({ { -80, 0 }, { 0, 60 } }) do
        c.tabX, c.tabY, c.copyButtonX, c.copyButtonY = offsets[1], offsets[2], -12, 4
        Refresh()
        S.ChatPaintMenuPreview(parts, c)
        Check(select(5, dock:GetPoint(1)) == 3 + 56 + c.tabY and select(5, copy:GetPoint(1)) == 81
            and select(5, parts.copy:GetPoint(1)) == 81, client .. ": a clear saved position moved")
    end
    c.tabX, c.tabY, c.copyButtonX, c.copyButtonY = 0, 0, 0, 0
    general:SetWidth(200)
    sample:SetWidth(200)
    Dock(general, log)
    for _, enabled in ipairs({ false, true, false }) do
        c.copyMessages = enabled
        Refresh()
        S.ChatPaintMenuPreview(parts, c)
        Check(ChatFrame2Tab:IsShown() and plus:IsShown() and copy:IsShown() == enabled and parts.copy:IsShown() == enabled,
            client .. ": a static tab or control disappeared at minimum width")
        Expect("minimum width", ChatFrame2Tab)
        Check(ChatFrame2Tab:GetRight() <= general:GetLeft() + select(4, plus:GetPoint(1)) - plus:GetWidth() / 2,
            client .. ": the plus covers the combat log")
        if enabled then CheckRow() end
    end
    c.copyMessages = true
    Dock(general, trade, guild, long)
    general:SetWidth(240)
    sample:SetWidth(240)
    Refresh()
    local detached = M.visuals[log].copyButton
    Check(detached:IsShown() and select(5, detached:GetPoint(1)) == math.max(21, F.Chat.HeaderTop(c, log)) - 3,
        client .. ": detached Copy moved with the dock")
    -- The upper input follows the occupied header, then applies the user's own offset.
    local function UpperInput(gap, offset, enabled, inputY)
        c.tabPanelGap, c.copyButtonY, c.copyMessages, c.inputY = gap, offset, enabled, inputY
        Refresh()
        S.ChatPaintMenuPreview(parts, c)
        local _, _, _, x, y = general.editBox:GetPoint(1)
        local _, _, _, px, py = parts.input:GetPoint(1)
        Check(x == px and y == py and x == c.inputX - c.padding, client .. ": upper input differs in preview")
        Check(copy:IsShown() == enabled and parts.copy:IsShown() == enabled and slot.action == "search",
            client .. ": switching Copy changed the separate header actions")
        local base = 56 + 24 + gap
        if enabled then
            local _, _, _, dx, dy = copy:GetPoint(1)
            Check(dx == -4 and dy == base - 3 + offset and select(5, parts.copy:GetPoint(1)) == dy,
                client .. ": upper input displaced Copy")
            Check(y - inputY >= dy + 2, client .. ": automatic upper input overlaps Copy")
            if dy - copy:GetHeight() >= 93 then
                Check(select(5, dock:GetPoint(1)) == 59 and y == dy + 2 + inputY,
                    client .. ": free tabs moved or the user's input offset was clamped")
            end
        else
            Check(y == base + 2 + inputY, client .. ": hidden Copy still occupies the header")
        end
    end
    local oldTop, oldHeight = c.inputTop, c.inputHeight
    c.inputTop, c.inputHeight = true, 32
    for _, pair in ipairs({ { 0, 35 }, { 12, 24 } }) do
        local gap, offset = unpack(pair)
        UpperInput(gap, 34 - gap, true, 0)
        UpperInput(gap, offset, true, 0)
        UpperInput(gap, offset, false, 0)
        local sidebar = F.Chat.SidebarTop(c, general)
        UpperInput(gap, offset, true, 0)
        Check(F.Chat.SidebarTop(c, general) == sidebar, client .. ": a raised Copy moved the sidebar")
    end
    c.inputX = 12
    UpperInput(0, 35, true, -12)
    c.inputTop, c.inputHeight, c.inputX, c.inputY, c.copyButtonY, c.tabPanelGap = oldTop, oldHeight, 0, 0, 0, 0
    Refresh()
    local function CopyLine(button)
        button:Click("LeftButton")
        local dialog = M.copyDialog
        Check(dialog and dialog:IsShown() and dialog.chatFrame == general and dialog.rows[1].message == "only in General"
            and not dialog.rows[2]:IsShown(), client .. ": Copy did not show just the readable live line")
        F.Chat.HideCopyDialog(dialog)
    end
    F.combat(true)
    CopyLine(copy)
    F.combat(false)
    c.separateHeader = false
    Refresh()
    S.ChatPaintMenuPreview(parts, c)
    Check(not copy:IsShown() and not parts.copy:IsShown() and slot.action == "copy", client .. ": duplicate Copy")
    CopyLine(slot)
    c.separateHeader, c.copyMessages = true, false
    general:SetWidth(420)
    sample:SetWidth(420)
    Refresh()
    S.ChatPaintMenuPreview(parts, c)
    Check(not copy:IsShown() and not parts.copy:IsShown() and slot.action == "search", client .. ": Copy stayed on")
    Expect("Copy disabled", ChatFrame6Tab)
    Check(dock:GetWidth() == general:GetWidth() - 24 and parts.tabGroup:GetWidth() == dock:GetWidth(),
        client .. ": disabling Copy did not release its tab space")

    -- On the tab row itself the clock stands left of the four tools, wherever the row was moved to.
    c.separateHeader, c.headerClock, c.headerClock24Hour, c.tabGap = false, true, true, 0
    S.ReadInfoSource, S.NextMinute, S.ScheduleDataTick = function() return 9, 28 end, function() return 60 end, function() return { Cancel = function() end } end
    for _, offset in ipairs({ 0, -60, 60 }) do
        c.tabX = offset
        Refresh()
        S.ChatPaintMenuPreview(parts, c)
        for where, header in pairs({ window = { M.visuals[general].headerClock, M.toolbar },
            preview = { parts.visual.headerClock, parts.toolbar } }) do
            local clock, tools = select(4, header[1]:GetPoint(1)), select(4, header[2]:GetPoint(1)) - header[2]:GetWidth()
            Check(tools == offset + c.padding - 80 and clock == offset - 88,
                ("%s: with the row moved by %d the %s's clock ends at %d, its tools start at %d"):format(client, offset, where, clock, tools))
        end
    end
    CreateFrame, COMBATLOG = create, nil
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_header_plus_contract: " .. checks .. " checks ok")
