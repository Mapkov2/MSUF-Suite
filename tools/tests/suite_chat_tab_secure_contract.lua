-- Creating and deleting chat tabs from the Suite. Blizzard's window code runs
-- only inside a secure click here, as its menu runs it: from Suite code it
-- leaves the last used edit box and the channel lists tainted, and replies and
-- channel lines then fail in dungeons and raids until a reload.
-- Real files: the Chat header, sidebar and detached windows, the Options
-- bridge, delete picker and tab actions. Retail and WoW Forever.
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")

local function Load(world, private, addon, files)
    for _, file in ipairs(files) do
        setfenv(assert(loadfile(root .. "/" .. addon .. "/" .. file .. ".lua")), world.G)(addon, private)
    end
end

-- Blizzard_ChatFrameBase (both clients): a right click on a tab opens the tab's
-- menu, a middle click closes a player's own tab. Windows 1 to 3 are built in.
local function BlizzardChat(W)
    local G, chat = W.G, { tainted = {}, open = {}, titles = {}, closed = 0 }
    local function Native(name, run)
        G[name] = function(...)
            if not W.secure then chat.tainted[#chat.tainted + 1] = name end
            return run(...)
        end
    end
    local function Window(index, title)
        chat.open[index], chat.titles[index] = title ~= nil, title
        G["ChatFrame" .. index]:SetShown(title ~= nil)
        G["ChatFrame" .. index .. "Tab"]:SetShown(title ~= nil)
    end
    chat.Window = Window
    for index = 1, 10 do
        W.New("ScrollingMessageFrame", "ChatFrame" .. index, W.UIParent).GetID = function() return index end
        local tab = W.New("Button", "ChatFrame" .. index .. "Tab", W.UIParent)
        tab:SetScript("OnClick", function(_, button)
            G.CURRENT_CHAT_FRAME_ID = button == "RightButton" and index or G.CURRENT_CHAT_FRAME_ID
            if button == "RightButton" then
                chat.menu = { index = index, secure = W.secure }
            elseif button == "MiddleButton" and index > 3 then
                G.FCF_PopInWindow(G["ChatFrame" .. index])
            end
        end)
        Window(index)
    end
    Window(1, "General")
    Window(2, "Combat Log")
    G.DEFAULT_CHAT_FRAME, G.CURRENT_CHAT_FRAME_ID, G.NAME_CHAT_WINDOW = G.ChatFrame1, 1, "Name chat window"
    G.GENERAL_CHAT_DOCK = W.New("Frame", "GeneralDockManager", W.UIParent)
    G.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
    G.GetChatWindowInfo = function(index) return chat.titles[index] end
    G.FCF_GetCurrentChatFrameID = function() return G.CURRENT_CHAT_FRAME_ID end
    G.FCF_IsChatWindowIndexReserved = function(index) return index <= 3 end
    G.FCF_IsChatWindowIndexActive = function(index) return chat.open[index] end
    G.IsBuiltinChatWindow = function(frame) return frame:GetID() <= 3 end
    G.FCF_CanOpenNewWindow = function() return true end
    Native("FCF_OpenNewWindow", function(name) Window(4, name) return G.ChatFrame4, 4 end)
    Native("FCF_CopyChatSettings", function() end)
    Native("FCF_DockUpdate", function() end)
    Native("FCF_PopInWindow", function(frame) chat.closed = chat.closed + 1 Window(frame:GetID()) end)
    -- The player's own click on a dialog button reaches the Suite's callback as Suite code.
    G.StaticPopup_Show = function(_, _, _, data) data.callback("Guild") end
    G.StaticPopup_ShowCustomGenericConfirmation = function(data) data.callback() end
    G.StaticPopup_Hide = function() end
    G.MenuResponse = { Open = 1, Refresh = 2, Close = 3, CloseAll = 4 }
    G.ChatConfigFrame = W.New("Frame", "ChatConfigFrame", W.UIParent)
    G.ChatConfigFrame:Hide()
    G.ChatConfigFrame.ChatTabManager = { UpdateTabDisplay = function() end,
        UpdateSelection = function(_, index) G.CURRENT_CHAT_FRAME_ID = index end }
    G.QuickJoinToastButton = W.New("Button", "QuickJoinToastButton", W.UIParent)
    G.QuickJoinToastButton:SetScript("OnClick", function() chat.friends = W.secure end)
    G.ChatFrameChannelButton = W.New("Button", "ChatFrameChannelButton", W.UIParent)
    G.TextToSpeechButton = W.New("Button", "TextToSpeechButton", W.UIParent)
    G.BNGetNumFriends = function() return 2, 1 end
    G.C_FriendList = { GetNumOnlineFriends = function() return 1 end }
    return chat
end

local function ChatRuntime(W)
    local P = { NS = W.Suite, Suite = W.S }
    Load(W, P, "MSUF_Suite_Chat", { "Shared" })
    P.Chat.HeaderTop = P.Chat.HeaderTop or function() return 0 end
    Load(W, P, "MSUF_Suite_Chat", { "Sidebar", "Floating", "ToolbarGeometry", "Toolbar" })
    local M = P.Chat.M
    M.config, M.active = W.S.Config("chat"), true
    M.context = { callbacks = {} }
    function M.context:RemoveEvent(event) self.callbacks[event] = nil end
    P.Chat.ListenInCombat = function(context, event, callback) context.callbacks[event] = callback end
    P.Chat.ChatActivity, P.Chat.UpdateMinimalChrome = function() end, function() end
    return P.Chat, M
end

local function Options(W)
    local G, P = W.G, {}
    local create = G.CreateFrame
    G.CreateFrame = function(...)
        local frame = create(...)
        frame.SetBackdrop, frame.SetBackdropBorderColor = function() end, function() end
        return frame
    end
    local theme = { colors = { text = {} }, ApplyMenuFont = function() end }
    function theme.Font(parent, _, text)
        local label = parent:CreateFontString()
        label:SetText(text)
        return label
    end
    function theme.Button(parent, text)
        local button = G.CreateFrame("Button", nil, parent)
        button:RegisterForClicks("LeftButtonUp")
        button._msuf2Label = theme.Font(button, nil, text)
        return button
    end
    theme.RoleButton, theme.CloseButton = theme.Button, theme.Button
    local function ToggleAt(parent)
        local toggle = theme.Button(parent, "")
        toggle._msuf2LabelHit = G.CreateFrame("Button", nil, parent)
        toggle.SetChecked = function(self, checked) self.checked = checked end
        return toggle
    end
    G.MSUF2 = { Theme = theme, Widgets = { ToggleAt = ToggleAt } }
    Load(W, W.Suite, "MSUF_Suite", { "Core/HostBridgeMenu" })
    Load(W, P, "MSUF_Suite_Options", { "Menu/Bridge", "Pages/DataTexts/DataTextsSourcePicker", "Menu/DeletePicker",
        "Pages/Chat/ChatPreviewWindows" })
    return P
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    local function Check(ok, message) if not ok then error(client .. ": " .. message, 2) end end
    local chat
    local W = H.New(root, client, { clientSecurity = true, modules = {},
        beforeModules = function(world) chat = BlizzardChat(world) end })
    local G, S = W.G, W.S
    local C, M = ChatRuntime(W)
    -- What the mouse meets: the secure button over a control, else the control.
    local function Top(control)
        for _, frame in ipairs(W.frames) do
            if frame.protected and frame.owner == control and frame:IsVisible() then return frame end
        end
        return control
    end
    local function Hover(control)
        control.mouseOver = true
        W.Fire(control, "OnEnter")
        local cover = Top(control)
        cover.mouseOver = true
        if cover ~= control then W.Fire(control, "OnLeave") end
        return cover
    end
    local function Leave(control)
        local cover = Top(control)
        control.mouseOver, cover.mouseOver = false, false
        W.Fire(cover, "OnLeave")
    end
    local function Clean(what)
        Check(#chat.tainted == 0, what .. " ran Blizzard's window code from Suite code: " .. table.concat(chat.tainted, ", "))
    end

    ------------------------------------------------------------------ New tab in the chat header
    local header = G.CreateFrame("Frame", nil, W.UIParent)
    M.config.separateHeader = false
    C.PaintToolbar(header, M.config, true)
    local plus = header.buttons[1]
    plus:RegisterForClicks("LeftButtonUp")
    Hover(plus)
    W.HardwareClick(Top(plus))
    Clean("New tab")
    Check(chat.menu and chat.menu.secure and chat.menu.index == 1, "New tab did not open the General tab's own menu securely")
    Check(plus.chatToolHovered and G.GameTooltip:IsOwned(plus), "the secure click took the button's hover look or tooltip")
    -- Blizzard's menu then creates the tab and asks for its name.
    W.Blizzard(function() G.FCF_OpenNewWindow("Guild") end)
    Clean("Blizzard's menu")
    Leave(plus)
    Check(Top(plus) == plus and not plus.chatToolHovered, "leaving New tab kept its secure click or its hover look")

    -- A profile or keybind can hide the header without moving the pointer.
    M.toolbar = header
    Hover(plus)
    Check(Top(plus) ~= plus, "fixture missing the secure overlay")
    C.ReleaseToolbar()
    Check(Top(plus) == plus and not plus.hovered and not G.GameTooltip:IsShown(),
        "hiding the toolbar left the New tab click active")
    header:Show()
    Leave(plus)
    local notices = 0
    S.Print = function() notices = notices + 1 end
    chat.menu = nil
    Hover(plus)
    M.context.callbacks.PLAYER_REGEN_DISABLED()
    W.SetCombat(true)
    Check(Top(plus) == plus, "the secure button stayed on the chat header in combat")
    W.HardwareClick(plus)
    Check(notices == 1 and not chat.menu, "New tab in combat did not only tell the player why")
    W.SetCombat(false)
    M.context.callbacks.PLAYER_REGEN_ENABLED()
    W.HardwareClick(Top(plus))
    Check(chat.menu and chat.menu.secure, "New tab under the pointer stayed dead after combat")
    Leave(plus)

    -- The header's Friends icon shares the secure button and still clicks Blizzard's.
    M.config.separateHeader = true
    C.PaintToolbar(header, M.config, true)
    local friends = header.social[1].button
    Hover(friends)
    chat.menu = nil
    W.HardwareClick(Top(friends))
    Check(chat.friends == true and not chat.menu, "the Friends icon lost its own click after New tab")
    Leave(friends)
    Hover(plus)
    W.HardwareClick(Top(plus))
    Check(chat.menu and chat.menu.secure, "New tab lost its click after the Friends icon")
    Leave(plus)

    ------------------------------------------------------------------ Create and delete on the Chat page
    local P = Options(W)
    local E = P.ChatPreviewWindows
    local row = G.CreateFrame("Button", nil, W.UIParent)
    row:RegisterForClicks("LeftButtonUp")
    local picked = 0
    row:SetScript("OnClick", function() picked = picked + 1 end)
    row:SetScript("OnEnter", function(self) E.SecureCreate(self) end)
    chat.menu = nil
    Hover(row)
    W.HardwareClick(Top(row))
    Check(chat.menu and chat.menu.secure and picked == 1, "Create new chat tab missed Blizzard's menu or left the Suite's menu open")
    Leave(row)

    chat.Window(4, "Guild")
    chat.Window(5, "Loot")
    chat.Window(6, "Trade")
    G.CURRENT_CHAT_FRAME_ID = 5
    G.ChatConfigFrame:Show()
    local anchor = G.CreateFrame("Button", nil, W.UIParent)
    local open, picker = P.OpenDeletePicker, nil
    P.OpenDeletePicker = function(...) picker = open(...) end
    local function Press(control) W.HardwareClick(Top(control)) end
    E.OpenDeleteMenu(nil, anchor)
    local label = P.HM.GetControlLabel(picker.apply)
    local action = label:GetText()
    Press(picker.rows[1].toggle)
    Press(picker.rows[2].toggle)
    Hover(picker.apply)
    Press(picker.apply)
    Clean("Delete chat tabs")
    Check(chat.closed == 0 and picker:IsVisible() and picker.title:GetText() == P.Tr("Delete these chat tabs?")
        and label:GetText() == P.Tr("Delete"), "the picker deleted without asking")
    Press(picker.apply)
    Check(chat.closed == 0 and picker:IsVisible(), "a double click answered the question it opened")
    W.Advance(1)
    Press(picker.rows[3].toggle)
    Check(picker.title:GetText() == P.Tr("Delete chat tabs") and label:GetText() == action, "a new selection kept the old question")
    Press(picker.rows[3].toggle)
    Press(picker.apply)
    W.Advance(1)
    -- A click that cannot be secure (the pad's) deletes nothing and leaves the question open.
    picker.apply:Click("LeftButton")
    Check(chat.closed == 0 and picker:IsVisible(), "an insecure click deleted a tab or closed the question")
    Press(picker.apply)
    Clean("Delete chat tabs")
    Check(chat.closed == 2 and not chat.open[4] and not chat.open[5] and chat.open[6], "the secure click missed the picked tabs")
    Check(not picker:IsVisible() and Top(picker.apply) == picker.apply, "the picker or its secure button stayed after deleting")
    Check(G.CURRENT_CHAT_FRAME_ID == 1, "Blizzard's chat settings still show the deleted tab")

    -- Every tab a player can have fits one macro.
    for index = 4, 10 do chat.Window(index, "Tab " .. index) end
    local rows = {}
    Check(S.ChatDeletableTabs(rows) == 7, "fixture: seven tabs of the player's own")
    local macro = S.ChatDeleteTabsMacro(rows)
    Check(#macro <= 255 and select(2, macro:gsub("/click ChatFrame%d+Tab MiddleButton", "")) == 7, "the macro lost a tab: " .. macro)
    chat.Window(4, "Renamed since")
    Check(not S.ChatDeleteTabsMacro({ rows[1] }), "a tab renamed since it was picked is deleted")
    print("Chat tab secure clicks: " .. client .. " PASS")
end
