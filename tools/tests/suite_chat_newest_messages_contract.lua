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
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_newest_messages_contract: " .. checks .. " checks ok")
