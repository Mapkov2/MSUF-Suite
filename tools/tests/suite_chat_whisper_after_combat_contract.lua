-- "Open on a new whisper" with "Hide during combat": a whisper that arrives in combat opens the messenger when the
-- fight ends, on the conversation that whispered, as it does out of combat. An answer typed right away goes to that
-- person. The first whisper of the fight wins, unless its tab had to make room. A window that was open before the
-- fight comes back on the conversation it showed. The real messenger runs on the Chat fixture's frames.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end
local function Noop() end

local function Run(client)
    arg = { root, client, nil, "geometry" }
    local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
    local S, NS, M = F.Suite, F.NS, F.Suite.messenger
    NS.Client = { isForever = client == "Forever" }
    NS.ChatLocked, NS.HostBridge.MenuEditBox = function() return false end, Noop
    S.ModuleState, S.HideQuestion, S.SetFont = Noop, Noop, Noop
    S.Config = function() return F.module.config end
    date, ChatFrameUtil = os.date, {}
    GetNormalizedRealmName = function() return "Home" end
    local sent
    C_ChatInfo = { IsChatLineCensored = function() return false end,
        SendChatMessage = function(text, _, _, name) sent = name .. ": " .. text end }
    C_BattleNet = { SendWhisper = function(id, text) sent = id .. ": " .. text return true end }

    -- Native methods of a scroll frame and a font string that the fixture has no use for.
    local function Label(...)
        local label = F.Frame():CreateFontString(...)
        label.SetJustifyV, label.SetSpacing, label.GetStringHeight = Noop, Noop, function() return 12 end
        return label
    end
    local input
    S.CreateFontString, S.QoLLabel = Label, Label
    S.CreateFrame = function(kind, ...)
        local frame = CreateFrame(kind, ...)
        frame.SetScrollChild, frame.UpdateScrollChildRect, frame.SetVerticalScroll = Noop, Noop, Noop
        frame.GetVerticalScroll, frame.GetVerticalScrollRange = function() return 0 end, function() return 0 end
        if kind == "EditBox" then input = frame end
        return frame
    end
    local panel
    S.QoLWindow = function()
        panel = F.Frame("Messenger")
        panel.close, panel.dragHandle, panel.shown = F.Frame(), F.Frame(), false
        function panel:Show()
            local shown = self.shown
            self.shown = true
            if not shown and self.scripts.OnShow then self.scripts.OnShow(self) end
        end
        function panel:Hide()
            local shown = self.shown
            self.shown = false
            if shown and self.scripts.OnHide then self.scripts.OnHide(self) end
        end
        return panel
    end

    M.context, M.active = F.context, true
    M.config = Support.CatalogDefaults(root, "chatMessenger", "Chat", NS.Client)
    Check(M.config.hideInCombat and not M.config.openOnWhisper, "the messenger's defaults changed")
    M.config.openOnWhisper, M.config.launcher, M.config.showArchive, M.config.maxTabs = true, false, false, 2
    M:Enable()

    -- Who whispers: Battle.net friends by their account ID, and characters of Retail.
    local people, line = { Cat = 101, Bob = 102, Dan = 103, Eve = 104, Finn = 105 }, 0
    if client == "Mainline" then people.Bob, people.Eve = "Bob-Home", "Eve-Home" end
    local function Whisper(name, outgoing)
        line = line + 1
        local id = people[name]
        local account = type(id) == "number" and id or nil
        local event = account and "CHAT_MSG_BN_WHISPER" or "CHAT_MSG_WHISPER"
        if outgoing then event = event .. "_INFORM" end
        F.context.callbacks[event](M, event, "hello", account and name or id, "", "", "", "", 0, 0, "", 0, line, nil, account)
    end
    local function Combat(on)
        F.combat(on)
        local event = on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED"
        F.context.callbacks[event](M, event)
    end
    -- The window shows `name`, has read it, and sends the player's answer there.
    local function Expect(where, name)
        where = client .. ", " .. where
        Check(panel and panel:IsShown(), where .. ": the window is closed")
        local hint = input.Instructions:GetText()
        Check(hint == "Reply to " .. name, ("%s: the window says %q instead of %s"):format(where, hint, name))
        local shown = 0
        for _, button in ipairs(panel.tabs) do
            local label = button.tab and button:IsShown() and button.label:GetText()
            if label == name then shown = shown + 1 end
        end
        Check(shown == 1, where .. ": the open conversation is still unread")
        input:SetText("on my way")
        input.scripts.OnEnterPressed(input)
        Check(sent == people[name] .. ": on my way", ("%s: the answer went to %s"):format(where, tostring(sent)))
    end
    local function Close() panel.close.scripts.OnClick(panel.close) Check(not panel:IsShown(), client .. ": the window stayed open") end
    local function Unread(name)
        for _, button in ipairs(panel.tabs) do
            local label = button.tab and button:IsShown() and button.label:GetText() or ""
            if label:find(name, 1, true) then return label ~= name end
        end
        error(name .. " has no conversation")
    end

    Whisper("Cat")
    Expect("a whisper out of combat", "Cat")
    Close()

    -- An outgoing whisper displaces the pending tab, leaving Cat selected in the closed window.
    Combat(true)
    Whisper("Bob")
    Whisper("Dan", true)
    Combat(false)
    Check(not panel:IsShown(), client .. ": a displaced whisper opened the previous conversation")

    -- A new whisper can still open Bob once there is room again.
    M.config.maxTabs = 3
    M:Refresh()
    Combat(true)
    Whisper("Bob")
    Check(not panel:IsShown(), client .. ": the window opened in combat")
    Combat(false)
    Expect("one whisper in combat", "Bob")
    Close()

    -- As out of combat, where a later whisper finds the window open.
    Combat(true)
    Whisper("Cat")
    Whisper("Bob")
    Combat(false)
    Expect("two whispers in combat", "Cat")
    Check(Unread("Bob"), client .. ": the other whisper of the fight was marked read")

    -- Open before the fight: Cat's conversation comes back, Bob waits with his unread line.
    Combat(true)
    Check(not panel:IsShown(), client .. ": the window stayed open in combat")
    Whisper("Bob")
    Combat(false)
    Expect("the window was open before", "Cat")
    Check(Unread("Bob"), client .. ": a whisper behind the returning window was marked read")
    Close()

    -- Opened and closed by the player in the fight: only what whispers afterwards opens it.
    Combat(true)
    Whisper("Bob")
    M:Toggle()
    Expect("opened in combat", "Cat")
    Close()
    Combat(false)
    Check(not panel:IsShown(), client .. ": the window came back although the player closed it")

    -- More people than the messenger keeps conversations: Dan's tab closes for Finn's, who gets the window.
    Combat(true)
    for _, name in ipairs({ "Dan", "Eve", "Finn" }) do Whisper(name) end
    Combat(false)
    Check(#panel.tabs == 3, client .. ": the messenger kept every conversation")
    Expect("the first conversation made room", "Finn")
    Check(Unread("Eve"), client .. ": a whisper behind the opened conversation was marked read")
    Close()

    -- Nothing of a fight is left for the next one, or for a messenger switched off in it.
    Combat(true)
    Combat(false)
    Check(not panel:IsShown(), client .. ": a fight without a whisper opened the window")
    Combat(true)
    Whisper("Bob")
    M:Disable()
    M:Enable()
    Combat(false)
    Check(not panel:IsShown(), client .. ": a whisper from before the messenger was switched off opened it")
    Check(#F.reports == 0, client .. ": " .. tostring(F.reports[1]))
end

for _, client in ipairs({ "Mainline", "Forever" }) do Run(client) end
print("suite_chat_whisper_after_combat_contract: " .. checks .. " checks ok")
