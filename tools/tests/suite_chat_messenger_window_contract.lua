-- Load the actual messenger, including its widgets. Only the native widgets
-- and the chat API are modeled here.
local root = arg and arg[1] or "."
local folder = root .. "/MSUF_Suite_Chat/"
ChatFrameUtil = {} -- Forever 1.60.1 loads the base table without the masking helpers.
local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end

local Frame = {}
Frame.__index = Frame
local function Noop() end
for _, method in ipairs({
    "SetAllPoints", "SetColorTexture", "SetJustifyH", "SetJustifyV",
    "SetFrameStrata", "SetMovable", "SetClampedToScreen", "RegisterForDrag",
    "SetAutoFocus", "SetMaxBytes", "SetSpacing", "SetScrollChild", "SetTextColor",
    "UpdateScrollChildRect", "SetVerticalScroll", "SetFocus", "ClearFocus", "RegisterForClicks",
}) do Frame[method] = Noop end
function Frame:SetSize(width, height) self.width, self.height = width, height end
function Frame:SetWidth(width) self.width = width end
function Frame:SetHeight(height) self.height = height end
function Frame:GetWidth() return self.width or 100 end
function Frame:GetStringWidth() return 60 end
function Frame:GetStringHeight() return 12 end
function Frame:GetVerticalScrollRange() return 0 end
function Frame:GetVerticalScroll() return 0 end
function Frame:GetParent() return self.parent end
function Frame:GetScale() return 1 end
function Frame:SetText(text) self.text = text end
function Frame:GetText() return self.text or "" end
function Frame:SetScript(event, callback) self.scripts[event] = callback end
function Frame:ClearAllPoints() self.placementWrites = self.placementWrites + 1 end
function Frame:SetPoint(point, _, _, x, y)
    self.left, self.bottom = x, y
    if point == "TOPLEFT" then self.top = y end
end
function Frame:SetWordWrap(wrap) self.wrap = wrap end
function Frame:SetMaxLines(count) self.maxLines = count end
function Frame:GetLeft() return self.left end
function Frame:GetBottom() return self.bottom end
function Frame:StartMoving() self.moving = true end
function Frame:StopMovingOrSizing() self.moving = false end
function Frame:IsShown() return self.shown end
function Frame:Show()
    local shown = self.shown
    self.shown = true
    if not shown and self.scripts.OnShow then self.scripts.OnShow(self) end
end
function Frame:Hide()
    local shown = self.shown
    self.shown = false
    if shown and self.scripts.OnHide then self.scripts.OnHide(self) end
end

local launcher, panel, input
local function Widget(parent)
    return setmetatable({ parent = parent, shown = true, scripts = {}, placementWrites = 0 }, Frame)
end
UIParent = Widget()
local function CreateFrame(kind, _, parent)
    local frame = Widget(parent)
    if kind == "EditBox" then
        input = frame
        frame.Instructions = Widget(frame)
    elseif kind == "Button" and parent == UIParent then
        launcher = frame
    end
    return frame
end
local function CreateWindow()
    panel = Widget(UIParent)
    panel.close, panel.dragHandle = Widget(panel), Widget(panel)
    panel.dragHandle:SetScript("OnDragStart", function() panel:StartMoving() end)
    return panel
end

GetNormalizedRealmName = function() return "Home" end
IsShiftKeyDown = function() return true end
date = os.date
local sent, tipText = {}, nil
C_ChatInfo = {
    IsChatLineCensored = function() return false end,
    SendChatMessage = function(text, _, _, recipient) sent[#sent + 1] = { text, recipient } end,
}
local bnetSent = {}
C_BattleNet = { SendWhisper = function(id, text)
    bnetSent[#bnetSent + 1] = { id, text }
    return false
end }
local locked = false
local NS = { Client = { isForever = false }, InCombat = function(event) return event == "PLAYER_REGEN_DISABLED" end,
    ChatLocked = function() return locked end, HostBridge = { MenuEditBox = Noop } }
local M, registeredMover, moverRefreshes = nil, nil, 0
local first = { window = { x = 15, y = 125 }, launcher = { x = 35, y = 225 } }
local second = { window = { x = 350, y = 375 }, launcher = { x = 250, y = 275 } }
local activeState = first
local S = {
    ModuleState = function() return activeState end, SetFont = Noop, QoLWindow = CreateWindow,
    QoLLabel = Widget, CreateFontString = Widget, CreateTexture = Widget, CreateFrame = CreateFrame,
    Text = function(value) return value end, Public = function() return true end,
    PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
    Finite = function(value) return type(value) == "number" end,
    Config = Noop, Print = Noop, HideQuestion = Noop,
    RegisterOwnedMover = function(id, elementID, spec) registeredMover = { id = id, elementID = elementID, spec = spec } end,
    RefreshOwnedMovers = function(id) if id == "chatMessenger" then moverRefreshes = moverRefreshes + 1 end end,
    Install = function(_, module) M = module end,
}
assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
local P = { NS = NS, Suite = S, Chat = { M = {},
    Fill = Widget, Tint = Noop, ShapeFill = Noop, ControlShape = Noop,
    ShowTooltip = function(_, text) tipText = text end, HideTooltip = Noop,
} }
for _, name in ipairs({ "History", "MessengerData", "MessengerWindow", "Messenger" }) do
    assert(loadfile(folder .. name .. ".lua"))("MSUF_Suite_Chat", P)
end
local events = {}
M.context = {
    Event = function(_, event, handler) events[event] = handler end,
    RemoveEvent = function(_, event) events[event] = nil end,
}
M.active = true
M.config = { launcher = true, character = true, battleNet = true, openOnWhisper = true, hideInCombat = true,
    showArchive = false, width = 480, height = 360, fontSize = 12, maxTabs = 3 }
M:Enable()
local D, W = P.Messenger, P.Messenger.Window
local function Incoming(name, line, body)
    local event = "CHAT_MSG_WHISPER"
    events[event](M, event, body or "Hello", name, nil, nil, nil, nil, nil, nil, nil, nil, line)
end
local function Select(index)
    local button = panel.tabs[index]
    button.scripts.OnClick(button)
end

Check(launcher.label:GetText():find("(0)", 1, true) ~= nil, "launcher did not show 0 open whispers initially")
Incoming("Alice", 1)
Check(launcher.label:GetText():find("(1)", 1, true) ~= nil, "launcher did not show 1 open whisper")
-- The status under the heading (11 px) names a setting: French and Russian need two lines of it at the default width.
Check(panel.status.wrap ~= false and panel.status.maxLines == 2, "the status line cuts its hint off")
Check(panel.status.top - panel.list.top >= 2 * 13, "the conversations cover the second status line")
Check(340 + panel.list.top - 12 >= 12 * 22 - 2, "twelve conversations do not fit the smallest window")
input:SetText("For Alice only")
W.Hide()
Incoming("Bob", 2)
Check(launcher.label:GetText():find("(2)", 1, true) ~= nil, "launcher did not show 2 open whispers")
Check(D.selected.name == "Bob-Home", "incoming whisper did not select Bob")
Check(input:GetText() == "", "Alice's text appeared in Bob's conversation")
input.scripts.OnEnterPressed(input)
Check(#sent == 0, "pressing Enter sent Alice's draft to Bob")
input:SetText("For Bob only")
Select(1)
Check(input:GetText() == "For Alice only", "switching back did not restore Alice's draft")
locked = true
input.scripts.OnEnterPressed(input)
Check(input:GetText() == "For Alice only", "chat lockdown discarded Alice's draft")
locked = false
input.scripts.OnEnterPressed(input)
Check(sent[#sent] and sent[#sent][1] == "For Alice only" and sent[#sent][2] == "Alice-Home",
    "Alice's restored draft was not sent to Alice")
Select(2)
Check(input:GetText() == "For Bob only", "sending to Alice discarded Bob's draft")
W.CombatStarted(true)
W.CombatEnded()
Check(input:GetText() == "For Bob only", "combat hide and show discarded Bob's draft")
local alreadySent = #sent
D.Select(D.tabs[1])
input.scripts.OnEnterPressed(input)
Check(#sent == alreadySent, "a selection change before repaint sent the previous tab's draft")
Select(2)
local close = panel.tabs[2].close
close.scripts.OnClick(close)
Incoming("Bob", 3)
Select(2)
Check(input:GetText() == "", "a reopened conversation recovered an explicitly closed draft")
local event = "CHAT_MSG_BN_WHISPER"
events[event](M, event, "Hi", "Friend", nil, nil, nil, nil, nil, nil, nil, nil, 4, nil, 42)
Select(3)
input:SetText("Battle.net refused reply")
input.scripts.OnEnterPressed(input)
Check(bnetSent[1] and bnetSent[1][1] == 42 and input:GetText() == "Battle.net refused reply",
    "a refused Battle.net send changed its recipient or discarded the draft")
Select(2)
Incoming("Carla", 5)
Incoming("David", 6)
Check(not D.byKey["b:42"], "the evicted Battle.net tab remained open")
W.Hide()
events[event](M, event, "Hi again", "Friend", nil, nil, nil, nil, nil, nil, nil, nil, 7, nil, 42)
Check(D.selected.key == "b:42" and input:GetText() == "",
    "a new tab for a recycled Battle.net ID recovered an evicted draft")

Check(panel.left == 15 and launcher.left == 35, "initial profile placement")
local count = panel.placementWrites + launcher.placementWrites
M:Refresh()
Check(panel.placementWrites + launcher.placementWrites == count, "unchanged settings rewrote frame placement")
panel.dragHandle.scripts.OnDragStart(panel.dragHandle)
launcher.scripts.OnDragStart(launcher)
Check(panel.moving and launcher.moving, "window or launcher lost its drag start")
activeState = second
M:Refresh()
Check(panel.left == 350 and panel.bottom == 375, "window position did not follow the active profile")
Check(launcher.left == 250 and launcher.bottom == 275, "launcher position did not follow the active profile")
Check(not panel.moving and not launcher.moving, "changing profile did not stop the prior profile's drag")
panel.left, launcher.left = 51, 61
panel.dragHandle.scripts.OnDragStop(panel.dragHandle)
launcher.scripts.OnDragStop(launcher)
Check(second.window.x == 350 and second.launcher.x == 250, "an earlier profile's drag overwrote saved placement")
activeState = first
M:Refresh()
Check(panel.left == 15 and launcher.left == 35, "switching back did not restore the first profile's placement")

-- Open whisper count, unread badge, tooltip, and Edit Mode mover behavior.
W.Hide()
M.config.openOnWhisper = false
D.CloseAll()
D.nativeOnly = 0
W.Refresh()
Check(launcher.label:GetText():find("(0)", 1, true) and not launcher.label:GetText():find("+", 1, true),
    "launcher did not return to 0 open whispers after closing all")
Incoming("Alice", 10)
Incoming("Bob", 11)
Check(launcher.label:GetText():find("(2)", 1, true) and launcher.label:GetText():find("+2", 1, true),
    "launcher did not show both open whisper count and unread count")
launcher.scripts.OnEnter(launcher)
Check(tipText and tipText:find("Open whispers: 2 (2 unread)", 1, true) and tipText:find("MSUF Edit Mode", 1, true),
    "launcher tooltip missed open count or Edit Mode hint")
D.MarkRead(D.tabs[1])
D.MarkRead(D.tabs[2])
W.Refresh()
Check(launcher.label:GetText():find("(2)", 1, true) and not launcher.label:GetText():find("+", 1, true),
    "launcher did not keep open whisper count once all messages were read")
launcher.scripts.OnEnter(launcher)
Check(tipText and tipText:find("Open whispers: 2", 1, true) and not tipText:find("unread", 1, true),
    "launcher tooltip kept unread text after all messages were read")
D.Close(D.tabs[1])
W.Refresh()
Check(launcher.label:GetText():find("(1)", 1, true), "launcher did not decrement open whisper count on close")
D.CloseAll()
W.Refresh()
Check(launcher.label:GetText():find("(0)", 1, true), "launcher did not reset open whisper count to 0")

M:RegisterMovers()
Check(registeredMover and registeredMover.id == "chatMessenger" and registeredMover.elementID == "launcher"
    and registeredMover.spec.label == "Whisper button", "whisper launcher mover was not registered")
local spec = registeredMover.spec
local np = spec.nativePosition
Check(spec.getFrame() == launcher, "launcher mover did not return the visible launcher frame")
S.editMode = true
launcher.scripts.OnClick(launcher)
Check(not W.IsShown(), "clicking launcher during Edit Mode opened the whisper window")
launcher.scripts.OnDragStart(launcher)
Check(not launcher.moving, "Shift-drag started on launcher during Edit Mode")

local snap = np.capture()
Check(snap and snap.x == 35 and snap.y == 225 and snap.saved == true, "mover capture missed saved launcher position")
Check(np.move({ state = snap, deltaX = 40, deltaY = -20, phase = "preview" }) == true, "mover preview failed")
Check(launcher.left == 75 and launcher.bottom == 205 and first.launcher.x == 35,
    "mover preview did not move frame without overwriting saved state")
Check(np.move({ state = snap, deltaX = 40, deltaY = -20, phase = "commit" }) == true, "mover commit failed")
Check(first.launcher.x == 75 and first.launcher.y == 205 and launcher.left == 75 and launcher.bottom == 205,
    "mover commit did not persist launcher position")
Check(np.reset() == true and first.launcher == nil and launcher.left == 14 and launcher.bottom == 236,
    "mover reset did not restore default launcher position")
Check(np.restore(snap) == true and first.launcher.x == 35 and first.launcher.y == 225
    and launcher.left == 35 and launcher.bottom == 225, "mover undo did not restore saved launcher position")
activeState = second
M:Refresh()
Check(np.move({ state = snap, deltaX = 10, deltaY = 10, phase = "commit" }) == false
    and second.launcher.x == 250, "stale profile mover snapshot overwrote another profile")

local refreshesBefore = moverRefreshes
M.config.launcher = false
M:Refresh()
Check(spec.getFrame() == nil and moverRefreshes > refreshesBefore,
    "hiding the launcher did not disable its Edit Mode mover")
M.config.launcher = true
M:Refresh()
Check(spec.getFrame() == launcher, "re-showing the launcher did not restore its Edit Mode mover")
S.editMode = false

-- Chat can keep saving while the messenger listener is off and its tab stays open.
do
    local C, original, masked = P.Chat, ChatFrameUtil, false
    assert(loadfile(folder .. "Copy.lua"))("MSUF_Suite_Chat", P)
    ChatTypeInfo = { WHISPER = { id = 5 } }
    C.M.config = { saveHistory = true, historyConversations = true, historyLines = 40 }
    C.CompileHistory(C.M.config)
    ChatFrameUtil = {
        IsMaskingEnabled = function(key) return masked and key == "whisperMessageMasking" end,
        GetMaskedMessageDisplayText = function(_, body) return masked and "*****" or body end,
    }
    local function Configure(listen, archive, lines)
        M.config.character, M.config.showArchive, M.config.maxLines = listen, archive, lines or 20
        M:Refresh()
    end
    local function Save(id)
        C.HistoryWhisper("|Hplayer:Old-Home:" .. id .. ":WHISPER:Old-Home|h[Old]|h: msg" .. id, 5)
    end
    local function Live(id)
        Incoming("Old-Home", id, "msg" .. id)
    end
    local function Rendered()
        local rendered = {}
        for id in panel.text:GetText():gmatch("msg(%d+)") do rendered[#rendered + 1] = id end
        return table.concat(rendered, ","), rendered
    end
    local function Expect(tab, expected)
        local count, actual, rendered = 0, Rendered()
        Check(actual == expected, "whisper order " .. actual .. " expected " .. expected)
        for _ in pairs(tab.ids) do count = count + 1 end
        Check(count == #tab.lines and count == #rendered, "stale or duplicate whisper ID")
        for id in pairs(tab.savedThrough or {}) do
            Check(tab.ids[id] and not tab.ids[id].archived, "stale whisper order after trim")
        end
        for i, entry in ipairs(tab.lines) do
            Check(entry.id == rendered[i] and tab.ids[entry.id] == entry, "wrong whisper entry at " .. i)
        end
    end
    local function Gap(id, last)
        Configure(false, false)
        assert(not events.CHAT_MSG_WHISPER)
        for i = id, last or id do Save(i) end
        Configure(true, true)
        W.Show()
    end

    Configure(true, false)
    for i = 1, 2 do Save(i) Live(i) end
    local tab = D.selected
    local first, second = tab.lines[1], tab.lines[2]
    Gap(3)
    Expect(tab, "1,2,3")
    Check(tab.lines[1] == first and tab.lines[2] == second and tab.lines[3].archived, "live rows replaced on seed")
    if C.HasWhisperMasks then
        assert(events.CVAR_UPDATE, "missing whisper privacy listener")
        masked = true
        events.CVAR_UPDATE(M, "CVAR_UPDATE", "streamerMode")
        Check(#tab.lines == 2 and not tab.ids["3"] and not panel.text:GetText():find("msg")
            and panel.text:GetText():find("*****", 1, true), "masking exposed a saved or live whisper")
        masked = false
        events.CVAR_UPDATE(M, "CVAR_UPDATE", "whisperMessageMasking")
        Expect(tab, "1,2,3")
    end
    -- The open conversation follows the archive option at once, also while character delivery is off.
    for _, listen in ipairs({ true, false }) do
        Configure(listen, false)
        Expect(tab, "1,2")
        Configure(listen, true)
        Expect(tab, "1,2,3")
    end
    W.Hide()
    Configure(true, false)
    Check(#tab.lines == 2 and not tab.ids["3"], "turning off the archive left saved text in the tab")
    Configure(true, true)
    Live(3)
    Live(3)
    Check(tab.unread == 1 and not tab.ids["3"].archived, "archive-first delivery counted twice or stayed archived")
    W.Show()
    Expect(tab, "1,2,3")

    W.Hide()
    Configure(true, false)
    D.CloseAll()
    for i = 1, 20 do
        if i > 3 then Save(i) end
        Live(i)
    end
    tab = D.selected
    second = tab.lines[2]
    Gap(21)
    Expect(tab, "2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21")
    Check(not tab.ids["1"] and tab.lines[1] == second and MSUFSuiteChatHistory.whispers.count == 21,
        "overflow evicted the wrong whisper or changed the archive")

    -- With history still visible, resuming character delivery must also refresh a seeded tab.
    W.Hide()
    Configure(false, true)
    Save(10022)
    Configure(true, true)
    W.Show()
    Expect(tab, "3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,10022")
    Configure(false, true)
    for i = 10023, 10042 do Save(i) end
    Configure(true, true)
    Expect(tab, "10023,10024,10025,10026,10027,10028,10029,10030,10031,10032,10033,10034,10035,10036,10037,10038,10039,10040,10041,10042")
    local resumed = tab.lines
    Configure(true, true)
    Check(tab.lines == resumed and MSUFSuiteChatHistory.whispers.count == 40,
        "an unchanged listener rebuilt the tab or modified the archive")
    -- More lines per conversation bring older saved whispers back.
    local shown = Rendered()
    Configure(true, true, 25)
    Expect(tab, "18,19,20,21,10022," .. shown)
    -- Another contact's whispers push this conversation out of the shared archive.
    for i = 501, 540 do C.HistoryWhisper("|Hplayer:Other-Home:" .. i .. ":WHISPER:Other-Home|h[Other]|h: msg" .. i, 5) end
    Configure(true, true, 30)
    Expect(tab, "18,19,20,21,10022," .. shown)
    -- Turning character whispers back on must keep rows no longer in the ring.
    Configure(false, true, 30)
    Configure(true, true, 30)
    Expect(tab, "18,19,20,21,10022," .. shown)
    Configure(true, true)
    Expect(tab, shown)

    -- Lose the last shared ID from the selected rows, then from the entire saved ring.
    for _, missed in ipairs({ 19, 20, 21, 40 }) do
        W.Hide()
        Configure(true, false)
        D.CloseAll()
        C.ClearHistory()
        local base, expected = missed * 100, {}
        for i = 1, 20 do
            Save(base + i)
            Live(base + i)
            expected[i] = base + missed + i
        end
        tab = D.selected
        Gap(base + 21, base + 20 + missed)
        Expect(tab, table.concat(expected, ","))
        Check(MSUFSuiteChatHistory.whispers.count == math.min(20 + missed, 40), "seeding changed the saved ring")
    end

    W.Hide()
    Configure(true, false)
    D.CloseAll()
    C.ClearHistory()
    Save(90)
    Save(40) Live(40)
    Live(75) Save(35) Live(26)
    Save(50) Live(50)
    Save(49)
    Save(41) Live(41)
    Live(22)
    Configure(true, true)
    W.Show()
    Expect(D.selected, "90,40,75,35,26,50,49,41,22")
    local lines = D.selected.lines
    W.Show()
    Check(D.selected.lines == lines, "showing a seeded tab merged the archive twice")
    W.Hide()
    D.CloseAll()

    -- Only the saved ring survives a restart. Either listener may see a reused ID first.
    C.ClearHistory()
    Save(88) Save(89)
    assert(loadfile(folder .. "History.lua"))("MSUF_Suite_Chat", P)
    C.CompileHistory(C.M.config)
    Save(88)
    Incoming("Old-Home", 88, "new first")
    Incoming("Old-Home", 89, "new second")
    Save(89)
    tab = D.selected
    W.Show()
    Check(#tab.lines == 4 and tab.lines[1].archived and tab.lines[2].archived
        and tab.ids["88"] == tab.lines[3] and tab.ids["89"] == tab.lines[4]
        and panel.text:GetText():find("msg88.*msg89.*new first.*new second"),
        "a reused ID replaced a previous session's whisper")
    local kept = table.concat({ tab.lines[1].text, tab.lines[2].text, tab.lines[3].text, tab.lines[4].text }, "\n")
    Configure(true, true, 25)
    Check(#tab.lines == 4 and tab.seeded and kept == table.concat({ tab.lines[1].text, tab.lines[2].text,
        tab.lines[3].text, tab.lines[4].text }, "\n"), "more lines doubled or moved a previous session's whisper")
    W.Hide()
    D.CloseAll()
    ChatFrameUtil = original
    Configure(true, false)
end

-- The pooled tab buttons hold a conversation only while the window shows it.
local function HeldTabs()
    local count = 0
    for _, button in ipairs(panel.tabs) do if button.tab then count = count + 1 end end
    return count
end
M.config.openOnWhisper = true
M:Refresh()
Incoming("Alice", 20)
Incoming("Bob", 21)
input:SetText("Unsent")
Check(W.IsShown() and HeldTabs() == 2, "two conversations did not paint two tabs")
W.CombatStarted(true)
Check(HeldTabs() == 0, "a hidden window kept conversations in its tab buttons")
W.CombatEnded()
Check(HeldTabs() == 2 and panel.tabs[2].tab == D.tabs[2] and input:GetText() == "Unsent",
    "the reopened window lost its tabs or the draft")

M:Disable()
Check(HeldTabs() == 0, "a disabled messenger kept conversations in its tab buttons")
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS messenger draft recipient, profile placement, drag ownership, open count, Edit Mode mover and whisper order")
