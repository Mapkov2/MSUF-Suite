-- The sidebar's "Newest messages" button scrolls the docked window that is shown, where the sidebar stands, however
-- that window came to the front: by its tab, because the tab before it was closed, or from the dock's overflow list.
-- The whole Chat runtime runs with its default settings; the dock below acts as Blizzard's does.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end

local function Run(client)
    arg = { root, client, nil, "geometry" }
    local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
    local M, dock = F.module, GENERAL_CHAT_DOCK
    F.NS.Client = { isForever = client == "Forever" }
    for key, value in pairs((Support.CatalogDefaults(root, "chat", nil, F.NS.Client))) do M.config[key] = value end

    local function Window(id, title)
        local frame, tab = F.Frame("ChatFrame" .. id), F.Frame("ChatFrame" .. id .. "Tab")
        _G["ChatFrame" .. id], _G["ChatFrame" .. id .. "Tab"] = frame, tab
        frame.isDocked, frame.editBox, frame.shown = 1, F.Frame("ChatFrame" .. id .. "EditBox"), false
        tab.Left, tab.Text = tab:CreateTexture(), tab:CreateFontString()
        tab.Text:SetText(title)
        CHAT_FRAMES[#CHAT_FRAMES + 1] = "ChatFrame" .. id
        dock.DOCKED_CHAT_FRAMES[#dock.DOCKED_CHAT_FRAMES + 1] = frame
        return frame
    end
    local general, whisper, trade = ChatFrame1, Window(4, "Friend"), Window(5, "Trade")
    -- Detached and clicked last: Blizzard's selected chat window, never the dock's.
    local detached = Window(6, "Detached")
    table.remove(dock.DOCKED_CHAT_FRAMES)
    detached.isDocked, detached.shown = nil, true

    -- Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua, the same on both clients. FCFDock_SelectWindow changes the
    -- dock's selection alone; the global SELECTED_DOCK_FRAME is written at login and by FCF_SelectDockFrame, which
    -- FCF_Tab_OnClick runs for a tab that is not selected yet.
    local function SelectWindow(frame)
        dock.selected = frame
        for _, other in ipairs(dock.DOCKED_CHAT_FRAMES) do other:SetShown(other == frame) end
        F.state.Report("selection")
        F.state.Report("layout")
        F.flush()
    end
    local function ClickTab(frame)
        SELECTED_CHAT_FRAME = frame
        if frame.isDocked and dock.selected ~= frame then
            SELECTED_DOCK_FRAME = frame
            SelectWindow(frame)
        end
    end
    -- FCF_Close > FCF_UnDockFrame > FCFDock_RemoveChatFrame: the first window follows the closed selection.
    local function CloseTab(frame)
        for i, other in ipairs(dock.DOCKED_CHAT_FRAMES) do
            if other == frame then table.remove(dock.DOCKED_CHAT_FRAMES, i) break end
        end
        frame.isDocked, frame.shown = nil, false
        if dock.selected == frame then SelectWindow(dock.DOCKED_CHAT_FRAMES[1]) end
        F.state.Report("windows")
        F.flush()
    end

    SELECTED_CHAT_FRAME, SELECTED_DOCK_FRAME = general, general
    M:Enable()
    F.flush()
    local visual, button = M.visuals[general]
    for _, entry in ipairs(visual.buttons) do
        if entry.definition.scroll then button = entry.button end
    end
    Check(M.config.sidebarPanel and button:IsShown(), client .. ": the default look has no Newest messages button")

    local function Expect(shown, where)
        local chat, docked = SELECTED_CHAT_FRAME, SELECTED_DOCK_FRAME
        for _, frame in ipairs({ general, whisper, trade, detached }) do frame.scrolled = 0 end
        button:Click("LeftButton")
        Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
        Check(dock.selected == shown and shown:IsShown(), client .. ", " .. where .. ": the fixture shows another window")
        Check(select(2, visual.sidebarFrame:GetPoint(1)) == shown, client .. ", " .. where .. ": the sidebar stands elsewhere")
        for _, frame in ipairs({ general, whisper, trade, detached }) do
            Check(frame.scrolled == (frame == shown and 1 or 0), ("%s, %s: %s scrolled %d times while %s is shown"):format(
                client, where, frame:GetName(), frame.scrolled, shown:GetName()))
        end
        Check(SELECTED_CHAT_FRAME == chat and SELECTED_DOCK_FRAME == docked, client .. ", " .. where .. ": the button wrote Blizzard's selection")
    end

    Expect(general, "after login")
    ClickTab(whisper)
    Expect(whisper, "whisper tab clicked")
    CloseTab(whisper)
    Expect(general, "whisper tab closed")
    ClickTab(general)
    Expect(general, "the selected tab clicked again")
    SelectWindow(trade)
    Expect(trade, "chosen in the overflow list")
    ClickTab(detached)
    Expect(trade, "a detached window clicked")
    -- Before the chat UI selected a window (PrimaryChatFrameMixin:OnLoad) the primary one is shown.
    SelectWindow(general)
    dock.selected, SELECTED_CHAT_FRAME, SELECTED_DOCK_FRAME = nil, nil, nil
    general.scrolled = 0
    button:Click("LeftButton")
    Check(general.scrolled == 1 and #F.reports == 0, client .. ": without a selection the button did not scroll the primary window")

    -- However low the chat window is, every icon keeps its own place inside the sidebar.
    SelectWindow(general)
    local c, sidebar = M.config, visual.sidebarFrame
    local function Apart(where)
        local top, bottom = select(5, sidebar:GetPoint(1)), select(5, sidebar:GetPoint(2))
        local height, spans = general:GetHeight() + top - bottom, {}
        for _, entry in ipairs(visual.buttons) do
            if entry.button:IsShown() then
                local point, _, _, _, y = entry.button:GetPoint(1)
                spans[#spans + 1] = { point == "TOP" and -y or height - y - 24, entry.definition.title }
            end
        end
        table.sort(spans, function(a, b) return a[1] < b[1] end)
        Check(#spans >= 5 and spans[1][1] >= 0 and spans[#spans][1] + 24 <= height,
            ("%s, %s: %s hangs out of the sidebar"):format(client, where, spans[#spans][2]))
        for i = 2, #spans do
            Check(spans[i][1] >= spans[i - 1][1] + 24,
                ("%s, %s: %s covers %s"):format(client, where, spans[i][2], spans[i - 1][2]))
        end
        return top
    end
    general:SetHeight(170)
    M:Refresh()
    F.flush()
    Check(Apart("Blizzard's height") == 24, client .. ": a sidebar with room grew")
    c.compactChat = true
    M:Refresh()
    F.flush()
    F.Chat.HoverEnded(general)
    Check(general:GetHeight() == 85, client .. ": the compact chat did not shrink")
    Apart("compact chat at rest")
    -- The engine then holds the strip and every icon on it on the screen, wherever the window goes, also in combat.
    Check(sidebar:IsClampedToScreen(), client .. ": beside a window at the top of the screen the icons leave it")
    for _, entry in ipairs(visual.buttons) do
        Check(select(2, entry.button:GetPoint(1)) == sidebar, client .. ": an icon does not move with the sidebar")
    end
    F.Chat.HoverStarted(general)
    Check(general:GetHeight() == 170 and Apart("compact chat hovered") == 24, client .. ": the sidebar did not follow the chat back")
    -- Only at the top: sideways and at the bottom the engine watches the chat window's own edge, however wide the strip
    -- is and on either side, so it never moves the strip over the text. Its watched rect is each edge plus its inset.
    local side, width = c.sidebarSide, c.sidebarWidth
    for _, case in ipairs({ { 1, 28 }, { 1, 48 }, { 2, 48 }, { 2, 28 }, { side, width } }) do
        c.sidebarSide, c.sidebarWidth = case[1], case[2]
        M:Refresh()
        F.flush()
        local insets, edge = sidebar.clampInsets or { 0, 0, 0, 0 }, select(4, sidebar:GetPoint(1))
        local left = case[1] == 2 and edge or edge - case[2]
        Check(sidebar:GetWidth() == case[2] and left + insets[1] == 0 and left + case[2] + insets[2] == 0,
            ("%s, side %d, %d px wide: at the screen edge the sidebar moves over the text"):format(client, case[1], case[2]))
        Check(insets[3] == 0 and select(5, sidebar:GetPoint(2)) + insets[4] == 0, client .. ": the clamp misses the top or lifts the sidebar")
    end
    c.lockWindowSize, c.windowHeight = true, 170
    M:Refresh()
    F.flush()
    F.Chat.HoverEnded(general)
    local place, placed = sidebar.SetPoint, 0
    sidebar.SetPoint = function(...) placed = placed + 1 return place(...) end
    F.Chat.UpdateCompactHeight(visual, true)
    F.Chat.UpdateCompactHeight(visual, false)
    Check(general:GetHeight() == 85 and placed == 4, client .. ": the sidebar did not follow a locked compact window")
    for _ = 1, 3 do F.Chat.UpdateCompactHeight(visual, false) end
    Check(placed == 4, client .. ": an unchanged compact height placed the sidebar again")
    sidebar.SetPoint, c.lockWindowSize = place, false
    c.compactChat, c.sidebarTravel, c.sidebarGear = false, true, true
    M:Refresh()
    F.flush()
    general:SetHeight(120)
    F.state.Report("resized", general)
    Apart("a resized low window")
    c.sidebarTravel, c.sidebarGear, c.lockWindowSize, c.windowHeight = false, false, true, 80
    M:Refresh()
    F.flush()
    Check(general:GetHeight() == 80, client .. ": the locked height was not applied")
    local top = Apart("the lowest locked window")
    -- MSUF Edit Mode holds the mover on the screen: it frames the sidebar, also after the height changes there.
    local function Framed(where)
        F.Chat.UpdateWindowMoverBounds(M)
        Check(select(5, F.Chat.GetWindowMoverFrame():GetPoint(1)) == select(5, sidebar:GetPoint(1)),
            client .. ", " .. where .. ": the Edit Mode mover does not reach the sidebar's top")
    end
    local editMode = F.Suite.editMode
    M.positionFrame, F.Suite.editMode = general, true
    Check(top > 24, client .. ": the lowest locked window's sidebar did not grow")
    Framed("the lowest locked window")
    general:SetHeight(100)
    F.state.Report("resized", general)
    local mover = select(5, F.Chat.GetWindowMoverFrame():GetPoint(1))
    Check(mover < top and mover == select(5, sidebar:GetPoint(1)), client .. ": the open mover kept the old height's top")
    F.Suite.editMode = editMode
    F.combat(true)
    general:SetHeight(80)
    F.state.Report("resized", general)
    Check(Apart("a window resized in combat") == top and sidebar:IsClampedToScreen(), client .. ": the sidebar waited in combat")
    F.combat(false)
    Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_newest_messages_contract: " .. checks .. " checks ok")
