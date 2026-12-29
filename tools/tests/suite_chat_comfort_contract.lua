-- Chat comfort: Copy all, the scrollback limit, the typed lines kept between
-- sessions, channel sounds and the in-line keyword highlight (Chat's Copy,
-- History, Messages and Window files, with the catalog that declares them).
-- Chat text can be a restricted value on 12.1: SECRET stands for one and
-- raises on any string operation, so a gate that comes late fails here.
local root = assert(arg[1])
ChatTypeInfo = { WHISPER = { id = 5 }, BN_WHISPER = { id = 7 } }
FCF_IsChatWindowIndexActive = function() return true end
ChatFrameUtil = {
    AddMessageEventFilter = function() end,
    RemoveMessageEventFilter = function() end,
}
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local function eq(a, b, label) assert(a == b, (label or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })

------------------------------------------------------------------ client model
-- A frame as the dialogs and the chat code use it: the calls that matter keep
-- their state, every other call does nothing.
local NO_OPS = { "SetSize", "SetPoint", "ClearAllPoints", "SetAllPoints", "SetFrameStrata", "SetFrameLevel",
    "EnableMouse", "SetClampedToScreen", "SetMovable", "StartMoving", "StopMovingOrSizing", "RegisterForDrag",
    "SetColorTexture", "SetHeight", "SetWidth", "SetFont", "SetTextColor", "SetJustifyH", "SetWordWrap",
    "SetMaxLines", "SetAutoFocus", "SetVertexColor", "SetTexture", "SetAlpha", "SetMultiLine",
    "SetBackdropColor", "SetBackdropBorderColor", "SetTextInsets", "SetMaxBytes", "SetEnabled" }
local function Widget(parent)
    local widget = { parent = parent, shown = true, scripts = {}, text = "" }
    for _, name in ipairs(NO_OPS) do widget[name] = function() end end
    function widget:SetBackdrop(value) self.backdrop = value end
    function widget:SetText(value) self.text = value end
    function widget:GetText() return self.text end
    function widget:GetParent() return self.parent end
    function widget:Show()
        local was = self.shown
        self.shown = true
        if not was and self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function widget:SetColorTexture(...) self.tint = { ... } end
    function widget:SetTextColor(...) self.tint = { ... } end
    function widget:Hide()
        local was = self.shown
        self.shown = false
        if was and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function widget:IsShown() return self.shown end
    function widget:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function widget:SetScript(name, callback) self.scripts[name] = callback end
    function widget:SetFocus() self.focused = true end
    function widget:ClearFocus() self.focused = false end
    function widget:HighlightText() self.highlighted = true end
    function widget:CreateTexture(_, layer)
        local texture = Widget(self)
        if layer == "HIGHLIGHT" then self.highlight = texture end
        return texture
    end
    function widget:CreateFontString() return Widget(self) end
    return widget
end
UIParent = Widget()
GameTooltip = {
    shown = false,
    owner = nil,
    SetOwner = function(self, owner) self.owner = owner end,
    SetText = function(self, text) self.text = text end,
    Show = function(self) self.shown = true end,
    Hide = function(self) self.shown, self.owner = false, nil end,
    IsOwned = function(self, owner) return self.shown and self.owner == owner end,
    IsForbidden = function() return false end,
}
local function CreateFrame(_, _, parent, template)
    local frame = Widget(parent)
    -- Blizzard's InputScrollFrameTemplate (InputBoxTemplates.xml).
    frame.template = template
    if template == "InputBoxInstructionsTemplate" then frame.Instructions = Widget(frame) end
    if template and template:find("InputScrollFrameTemplate", 1, true) then
        frame.CharCount, frame.EditBox = Widget(frame), Widget(frame)
        for _, key in ipairs({ "TopLeftTex", "TopTex", "TopRightTex", "LeftTex", "MiddleTex", "RightTex",
            "BottomLeftTex", "BottomTex", "BottomRightTex" }) do
            frame[key] = Widget(frame)
        end
    end
    return frame
end

local hooked = {}
-- A post-hook on a method of one object. AddMessage keeps the chat frame's own
-- list; any other method is wrapped. Only objects are hooked, never a global.
hooksecurefunc = function(target, method, callback)
    assert(type(target) == "table" and type(method) == "string", "hooked " .. tostring(target) .. ", not one object")
    hooked[target] = (hooked[target] or 0) + 1
    if method == "AddMessage" then
        target.securePostHooks[#target.securePostHooks + 1] = callback
        return
    end
    local native = target[method]
    assert(type(native) == "function", method .. " is not a method of the hooked object")
    target[method] = function(self, ...)
        native(self, ...)
        callback(self, ...)
    end
end

-- Blizzard's chat input: its own history is never written or hooked by the
-- Suite (AddHistoryLine would plant Suite text; a method hook runs inside
-- ParseText and SendText). Plain Up/Down reach OnKeyDown with the box's
-- alt-arrow mode off (ChatFrameEditBox.xml sets ignoreArrows).
local function EditBox(id)
    local box = { name = "ChatFrame" .. id .. "EditBox", text = "", altArrows = true, sets = 0 }
    function box:GetName() return self.name end
    function box:GetText() return self.text end
    function box:SetText(text)
        self.text = text
        self.sets = self.sets + 1
    end
    -- Everything here is typed in Say (suite_chat_input_destination_contract.lua covers the other chats).
    function box:GetAttribute(key) return key == "chatType" and "SAY" or nil end
    function box:SetAttribute() end
    function box:UpdateHeader() end
    function box:GetAltArrowKeyMode() return self.altArrows end
    function box:SetAltArrowKeyMode(value) self.altArrows = value end
    function box:AddHistoryLine() error("the Suite wrote Blizzard's own input history") end
    return box
end

-- A chat window: lines[1] is the oldest (ScrollingMessageFrame:GetMessageInfo)
-- and SetMaxLines keeps the newest lines it already holds
-- (CircularBufferMixin:SetMaxNumElements). BackFillMessage adds behind the
-- oldest line while there is room.
local function ChatFrame(id, maxLines)
    local frame = { id = id, lines = {}, payloads = {}, max = maxLines or 128, infoCalls = 0,
        securePostHooks = {}, editBox = EditBox(id) }
    function frame:GetName() return "ChatFrame" .. self.id end
    function frame:GetID() return self.id end
    function frame:GetFrameLevel() return 1 end
    function frame:GetMaxLines() return self.max end
    function frame:SetMaxLines(limit)
        self.limitCalls = (self.limitCalls or 0) + 1
        while #self.lines > limit do
            table.remove(self.lines, 1)
            table.remove(self.payloads, 1)
        end
        self.max = limit
    end
    function frame:GetNumMessages() return #self.lines end
    function frame:GetMessageInfo(index)
        self.infoCalls = self.infoCalls + 1
        return self.lines[index]
    end
    function frame:AddMessage(text, ...)
        if #self.lines >= self.max then
            table.remove(self.lines, 1)
            table.remove(self.payloads, 1)
        end
        self.lines[#self.lines + 1] = text
        self.payloads[#self.lines] = { n = select("#", ...), ... }
        for i = 1, #self.securePostHooks do self.securePostHooks[i](self, text, ...) end
    end
    function frame:BackFillMessage(text, ...)
        if #self.lines >= self.max then return end
        table.insert(self.lines, 1, text)
        table.insert(self.payloads, 1, { n = select("#", ...), ... })
    end
    function frame:TransformMessages(predicate, transform)
        self.transforms = (self.transforms or 0) + 1
        for index, text in ipairs(self.lines) do
            local payload = self.payloads[index]
            if predicate(text, unpack(payload, 1, payload.n)) then
                local values = { transform(text, unpack(payload, 1, payload.n)) }
                self.lines[index] = values[1]
            end
        end
    end
    frame.historyBuffer = { CalculateElementIndex = function(_, index) return #frame.lines - index + 1 end }
    return frame
end
ChatFrame2 = ChatFrame(2)

local plays, now = {}, 100
PlaySound = function(kit, channel) plays[#plays + 1] = { kit = kit, channel = channel } end
PlaySoundFile = function(path, channel) plays[#plays + 1] = { file = path, channel = channel } end
GetTime = function() return now end
UnitName = function(unit) return unit == "player" and "Mapko" or "Other" end
local guidReads = 0
UnitGUID = function()
    guidReads = guidReads + 1
    return "Player-1-OWN"
end
UnitClass = function() return "Mage", "MAGE" end
GetChatWindowInfo = function(id) return id == 1 and "General" or "Other" end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
IsInRaid = function() return false end
GetNumSubgroupMembers = function() return 0 end

------------------------------------------------------------------ addon model
local config, catalogNS = Support.CatalogDefaults(root, "chat")
local Suite = {
    Public = function(value) return value ~= SECRET end,
    Number = function(value) return type(value) == "number" and value == value end,
    Text = function(text) return text end,
    RGB = function() return 1, 1, 1 end,
    SetFont = function(label, font) label.path = font end,
    Dispatch = function(callback, ...) return callback(...) end,
    CreateFrame = CreateFrame,
    CreateTexture = function(parent, ...) return parent:CreateTexture(...) end,
    CreateFontString = function(parent) return parent:CreateFontString() end,
}
Suite.Finite = function(value) return Suite.Number(value) and value > -math.huge and value < math.huge end
Suite.PublicText = function(value)
    if value ~= SECRET and type(value) == "string" and value ~= "" then return value end
end
local chatLocked = false
local NS = { Safety = { IsForbidden = function() return false end,
    HideOwnedTooltip = function(owner)
        if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    end }, IsCombatLocked = function() return false end,
    ChatSoundChannels = catalogNS.ChatSoundChannels, ChatLineLimits = catalogNS.ChatLineLimits,
    ChatBubbleSources = catalogNS.ChatBubbleSources,
    ValidChatTimestampFormat = catalogNS.ValidChatTimestampFormat,
    ChatLocked = function() return chatLocked end, ChatState = Support.ChatStateMock(),
    -- The chat's Shapes family (MSUF_Suite/Core/Shape.lua) at Square: the copy button keeps its square fill.
    Shape = { Family = function() return "square" end } }
-- A temporary whisper box (its window's isTemporary) is never a permanent box.
NS.ChatState.IsPermanentBox = function(box) return box.temporary ~= true end
local themed, repaint, skin, tone
local function WatchAppearance(_, callback) repaint = callback end
NS.HostBridge = {
    WatchMenuAppearance = WatchAppearance,
    MenuEditBox = function() end,
    MenuMaterial = function(frame, material)
        if not themed then return false end
        frame.material = material
        return true
    end,
    MenuInput = function(edit)
        if not themed then return false end
        edit.material = "input"
        return true
    end,
    MenuCloseButton = function(parent)
        if not themed then return end
        parent.themedClose = Widget(parent)
        return parent.themedClose
    end,
    MenuButton = function(parent)
        if not themed then return end
        local button = Widget(parent)
        button.themedAction = true
        return button
    end,
}
assert(loadfile(root .. "/MSUF_Suite_Modules/Dialogs.lua"))("MSUF_Suite_Modules", { Suite = Suite, NS = NS })

local events, combatEvents, owned = {}, {}, {}
-- The context calls the chat code uses: events (also in combat) and owned
-- properties that go back when the setting returns to Blizzard's.
local context = {}
function context:Event(event, callback, options)
    events[event], combatEvents[event] = callback, Support.InCombatOption(options) or nil
end
function context:RemoveEvent(event) events[event], combatEvents[event] = nil, nil end
function context:Property(frame, getter, setter, value)
    local record = owned[frame] or {}
    owned[frame] = record
    record[setter] = record[setter] or { before = frame[getter](frame), getter = getter }
    if frame[getter](frame) ~= value then frame[setter](frame, value) end
    record[setter].applied = value
end
function context:RestoreProperty(frame, setter)
    local record = owned[frame] and owned[frame][setter]
    if not record then return end
    if frame[record.getter](frame) == record.applied then frame[setter](frame, record.before) end
    owned[frame][setter] = nil
end

local FILES = { "Shared.lua", "Unread.lua", "Copy.lua", "History.lua", "Fade.lua", "Messages.lua", "Bubbles.lua" }
-- A new session of the character: the files load again over the saved variable.
local function LoadChat(saved)
    MSUFSuiteChatHistory = saved
    local registered = {}
    LinkUtil = {
        RegisterLinkHandler = function(name, handler) registered[name] = handler end,
        IsLinkHandlerRegistered = function(name) return registered[name] ~= nil end,
    }
    assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
    local private = { NS = NS, Suite = Suite }
    for _, file in ipairs(FILES) do assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file))("MSUF_Suite_Chat", private) end
    local module = private.Chat.M
    module.config, module.context, module.active = config, context, true
    for event in pairs(events) do events[event], combatEvents[event] = nil, nil end
    return private.Chat, module
end
local C, M = LoadChat(nil)

local function Keys(set)
    local keys = {}
    for key in pairs(set) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

------------------------------------------------------------------ catalog
do
    local rules = catalogNS.SuiteCatalog.chat.rules
    eq(config.maxLines, 1, "the scrollback defaults to Blizzard's")
    eq(#rules.maxLines.choices, #catalogNS.ChatLineLimits + 1, "one limit per later choice")
    for _, key in ipairs({ "saveInputHistory", "highlightKeywords", "highlightOwnName" }) do
        eq(config[key], false, key .. " must default off")
    end
    eq(config.highlightWords, "", "the chat-owned keyword list starts empty")
    eq(rules.highlightWords.section, "highlight", "the keyword list belongs to the chat module")
    eq(catalogNS.ChatSoundChannels[1].kit, "whisperSoundKit", "the whisper sound kept its setting")
    eq(catalogNS.ChatSoundChannels[1].file, "whisperSound", "the whisper file kept its setting")
    local expected = { "CHAT_MSG_WHISPER", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY",
        "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT" }
    for index, channel in ipairs(catalogNS.ChatSoundChannels) do
        eq(channel.events[1], expected[index], "channel " .. index)
        eq(config[channel.kit], 0, channel.kit .. " must default to silence")
        eq(config[channel.file], "", channel.file .. " must default to silence")
        assert(rules[channel.kit] and rules[channel.file], channel.label .. " has no settings")
    end
    eq(#catalogNS.ChatSoundChannels, #expected, "the channel list")
end

------------------------------------------------------------------ copy all
do
    config.copyMessages = true
    local frame = ChatFrame(1)
    for _, line in ipairs({ "|cffff0000Alice|r: hello |Hplayer:Bob|h[Bob]|h", SECRET, 7, "", "second public",
        "|cffffffffBob|r: last", SECRET }) do
        frame.lines[#frame.lines + 1] = line
    end
    local visual = {}
    C.ApplyCopyButton(M, visual, frame, 24)
    C.ApplyCopyButton(M, visual, frame, 24)
    config.headerToolbar = true
    C.ApplyCopyButton(M, visual, frame, 24)
    assert(visual.copyButton:IsShown(), "floating window lost its copy action to the dock toolbar")
    frame.isDocked = 1
    C.ApplyCopyButton(M, visual, frame, 24)
    assert(not visual.copyButton:IsShown(), "docked window retained a duplicate copy action")
    frame.isDocked, config.headerToolbar = nil, false
    C.ApplyCopyButton(M, visual, frame, 24)
    eq(frame.infoCalls, 0, "the copy button read the buffer before any click")
    visual.copyButton.scripts.OnClick(visual.copyButton)
    local panel = M.copyDialog
    local chooserReads = frame.infoCalls
    assert(chooserReads <= 100, "the chooser reads at most the newest 100 lines")
    assert(panel.copyAll and panel.copyAll:IsShown(), "the dialog has no Copy all action")
    assert(panel.backdrop and panel.copyAll.backdrop, "copy shell and action must have the Suite fallback surface")
    assert(panel.edit.backdrop and not panel.edit.template:find("InputBoxTemplate", 1, true),
        "the single-line field still has the native gold surround")
    assert(panel.rows[1].highlight, "chat lines have no hover feedback")
    assert(not panel.allView, "the Copy all view exists before it is asked for")
    panel.copyAll.scripts.OnClick(panel.copyAll)
    eq(frame.infoCalls, chooserReads + #frame.lines, "Copy all reads the buffer once, on the click")
    local view = panel.allView
    assert(view.backdrop and not view.TopLeftTex:IsShown() and not view.MiddleTex:IsShown(),
        "the multiline view retained its native background")
    eq(view.EditBox.text, "Alice: hello [Bob]\nsecond public\nBob: last",
        "Copy all keeps the public lines, oldest first, as plain text")
    assert(view:IsShown() and view.EditBox.focused and view.EditBox.highlighted, "the text is not selected for Ctrl+C")
    assert(not panel.edit:IsShown(), "the one-line box stays over the Copy all view")
    for _, row in ipairs(panel.rows) do assert(not row:IsShown(), "a chooser row stays over the Copy all view") end
    eq(panel.hint.text, "Every line is selected, press Ctrl+C", "hint")
    -- Closing, however it happens, forgets the text and brings the chooser back.
    panel.close.scripts.OnClick(panel.close)
    eq(view.EditBox.text, "", "a closed dialog kept the chat text")
    assert(not view:IsShown() and panel.edit:IsShown(), "closing left the Copy all view open")
    visual.copyButton.scripts.OnClick(visual.copyButton)
    assert(panel.rows[3]:IsShown() and not panel.rows[4]:IsShown(), "reopening did not list the three public lines")
    panel.copyAll.scripts.OnClick(panel.copyAll)
    view.EditBox.scripts.OnEscapePressed(view.EditBox)
    eq(view.EditBox.text, "", "Escape in the Copy all box kept the chat text")
    assert(not panel:IsShown(), "Escape in the Copy all box left the dialog open")
    -- A URL replaces the Copy all view and offers no Copy all.
    visual.copyButton.scripts.OnClick(visual.copyButton)
    panel.copyAll.scripts.OnClick(panel.copyAll)
    C.ShowURL("https://example.org/x")
    assert(not view:IsShown() and panel.edit:IsShown() and not panel.copyAll:IsShown(), "the URL dialog kept Copy all")
    eq(panel.edit.text, "https://example.org/x", "URL")
    -- Only restricted lines: nothing to copy, nothing shown.
    local hidden = ChatFrame(3)
    hidden.lines = { SECRET, SECRET }
    visual.copyButton.chatFrame = hidden
    visual.copyButton.scripts.OnClick(visual.copyButton)
    panel.copyAll.scripts.OnClick(panel.copyAll)
    assert(not view:IsShown(), "Copy all opened for a window without a public line")
    eq(panel.hint.text, "No recent messages to copy", "empty hint")
end

-- A host with its menu painters available supplies the same chrome.
do
    C.HideCopyDialog(M.copyDialog)
    M.copyDialog = nil
    themed = true
    local frame = ChatFrame(1)
    frame.lines = { "Themed chat line" }
    C.OpenCopyDialog(M, frame)
    local panel = M.copyDialog
    eq(panel.material, "shell", "host shell")
    eq(panel.edit.material, "input", "host input")
    eq(panel.close, panel.themedClose, "host close button")
    assert(panel.copyAll.themedAction and panel.previous.themedAction and panel.next.themedAction, "host action buttons")
    eq(panel.copyAll.text, "Copy all", "host action label")
    panel.copyAll.scripts.OnClick(panel.copyAll)
    eq(panel.allView.material, "card", "host multiline surface")
    panel.close.scripts.OnClick(panel.close)
    themed = false
end

-- Chat follows the Suite window look even if the host menu uses another palette.
do
    M.copyDialog = nil
    local frame = ChatFrame(1)
    frame.lines = { "One", "Two" }
    local deferred, applied = true, {}
    local function Paint(_, target, spec)
        assert(not applied[target], "appearance change registered an applied target again")
        if deferred then return true, "deferred" end
        target.role, applied[target] = spec.role, true
        return true, "applied"
    end
    NS.Skin = { Acquire = function(id) assert(id == "chat") return skin end }
    tone = .22
    skin = { SkinFrame = Paint, SkinButton = Paint,
        GetTargetStatus = function(_, target) return applied[target] and "applied" or "unknown-target" end,
        SetTargetNotifications = function(_, on) return on end, OnTargetsSettled = function() end,
        GetColor = function(_, key) return tone, key == "muted" and .4 or .8, .5, 1 end,
        GetFont = function() return "Skin.ttf" end }
    C.OpenCopyDialog(M, frame)
    local p = M.copyDialog
    assert(p.backdrop and p.copyAll.backdrop, "deferred copy has no temporary art")
    deferred = false
    skin:OnTargetsSettled()
    assert(not p.backdrop and not p.copyAll.backdrop, "fallback covers settled skin")
    eq(p.role, "shell", "Suite shell")
    eq(p.search.role, "input", "search surface")
    eq(p.edit.role, "input", "copy field")
    eq(p.copyAll.role, "button", "action")
    assert(not p.search.template:find("InputBoxInstructionsTemplate", 1, true), "native gold search art")
    eq(p.rows[1].label.path, "Skin.ttf", "skin font")
    eq(p.rows[1].label.tint[1], tone, "initial chat palette")
    p.search:SetText("two")
    p.search.scripts.OnTextChanged(p.search)
    assert(not p.search.Instructions:IsShown(), "search placeholder covers typed query")
    p.rows[1].scripts.OnClick(p.rows[1])
    local reads = frame.infoCalls
    tone = .44
    repaint()
    eq(p.rows[1].shade.tint[1], tone, "live stripe")
    eq(p.rows[1].highlight.tint[1], tone, "live hover")
    eq(p.hint.tint[2], .4, "muted hint")
    eq(p.edit.text, "Two", "selection on appearance change")
    eq(p.search:GetText(), "two", "search on appearance change")
    eq(frame.infoCalls, reads, "paint must not reread messages")
    config.headerToolbar, frame.isDocked = true, 1
    C.ApplyCopyButton(M, {}, frame, 24)
    assert(p:IsShown() and p.edit.text == "Two", "toolbar refresh closed the chooser")
    config.headerToolbar, frame.isDocked = false, nil
    p.copyAll.scripts.OnClick(p.copyAll)
    eq(p.allView.role, "card", "lazy transcript")
    tone = .66
    repaint()
    eq(p.allView.EditBox.tint[1], tone, "live transcript")
    eq(p.allView.EditBox.text, "One\nTwo", "transcript on appearance change")
    p.close.scripts.OnClick(p.close)
    tone = .77
    repaint()
    eq(p.rows[1].label.tint[1], .66, "hidden chooser repainted")
    C.ShowURL("https://example.org")
    eq(p.edit.tint[1], tone, "URL reused stale palette")
    config.copyMessages = false
    C.ApplyCopyButton(M, {}, frame, 24)
    assert(p:IsShown() and p.edit.text == "https://example.org", "look refresh closed independent URL copy")
    config.copyMessages = true
    local controls
    Suite.ToolListWindow = { Open = function(_, spec) controls = spec end }
    assert(loadfile(root .. "/MSUF_Suite_Chat/HistoryBrowser.lua"))("MSUF_Suite_Chat", { Suite = Suite, Chat = C })
    M:OpenHistory(false)
    controls.actions[1].run(nil, { text = "Saved" })
    local saved = M.savedCopyDialog
    eq(saved.role, "shell", "saved chat shell")
    eq(saved.edit.role, "input", "saved chat field")
    tone = .88
    repaint()
    eq(saved.edit.tint[1], tone, "saved message palette")
    eq(saved.edit.text, "Saved", "saved message retained")
    controls.onHide()
    eq(saved.edit.text, "", "closed history retained message")
    eq(hooked[skin], 1, "duplicate skin notification hook")
    local provider = skin
    skin, applied = nil, {}
    NS.HostBridge.MenuColor = function(key) if key == "text" then return { .33, .77, 1 } end end
    C.RefreshCopyStyle()
    eq(p.edit.tint[1], .33, "disabled skin did not follow Core colors")
    assert(p.backdrop and p.edit.backdrop and p.search.backdrop, "missing unskinned fallback")
    skin = provider
    C.RefreshCopyStyle()
    assert(not p.backdrop and p.edit.tint[1] == tone, "re-enabled skin did not reclaim the dialog")
    eq(hooked[skin], 1, "duplicate skin hook after re-enable")
    C.HideCopyDialog(p)
    NS.Skin, NS.HostBridge.MenuColor = nil, nil
end

------------------------------------------------------------------ scrollback limit
do
    local window = ChatFrame(1)
    config.maxLines = 1
    C.ApplyLineLimit(M, window)
    eq(window.limitCalls, nil, "Keep Blizzard's setting touched the window")
    local choice = 3
    config.maxLines = choice
    C.ApplyLineLimit(M, window)
    eq(window.max, catalogNS.ChatLineLimits[choice - 1], "the chosen limit")
    C.ApplyLineLimit(M, ChatFrame2)
    eq(ChatFrame2.limitCalls, nil, "the combat log keeps Blizzard_CombatLog's limit")
    config.maxLines = 1
    C.ApplyLineLimit(M, window)
    eq(window.max, 128, "choosing Blizzard's setting again hands its limit back")

    -- A new session over a full saved ring: the limit comes first, so the
    -- replay fills the larger room and the session's own lines stay in front.
    config.saveHistory, config.historyLines = true, 200
    local saved = { tabs = {}, clock = 0 }
    C, M = LoadChat(saved)
    C.MessagesRefresh(M)
    local first = ChatFrame(1)
    C.ApplyMessages(M, first)
    for i = 1, 200 do first:AddMessage("old " .. i) end
    local function NewSession(limit)
        config.maxLines = limit
        C, M = LoadChat(saved)
        C.MessagesRefresh(M)
        local window = ChatFrame(1)
        for i = 1, 5 do window:AddMessage("new " .. i) end
        C.ApplyLineLimit(M, window)
        C.ApplyMessages(M, window)
        return window
    end
    local plain = NewSession(1)
    eq(#plain.lines, 128, "without a limit Blizzard's 128 lines hold only part of the ring")
    local roomy = NewSession(2)
    eq(#roomy.lines, 205, "the larger limit lost saved history")
    eq(roomy.lines[1], "old 1", "oldest saved line")
    eq(roomy.lines[200], "old 200", "newest saved line")
    eq(roomy.lines[201], "new 1", "the session's own lines sit in front of the saved ones")
    eq(roomy.lines[205], "new 5", "newest line")
    -- Raising the limit on a window that already shows lines drops none.
    config.maxLines = 4
    C.ApplyLineLimit(M, roomy)
    eq(#roomy.lines, 205, "a raised limit dropped lines")
    -- The limit is set before the ring replays (Window.lua is not loaded here).
    local handle = assert(io.open(root .. "/MSUF_Suite_Chat/Window.lua", "rb"))
    local window = handle:read("*a")
    handle:close()
    local controller = assert(io.open(root .. "/MSUF_Suite_Chat/Controller.lua", "r"))
    local source = controller:read("*a")
    controller:close()
    -- The deferred window reconcile (a full pass) runs the message observer.
    local reconcile = source:match("\nlocal function ReconcileWindow%(self, frame%)\n(.-)\nend\n") or ""
    assert(window:find("C.ApplyLineLimit(self, frame)", 1, true)
        and not window:find("C.ApplyMessages(self, frame)", 1, true)
        and reconcile:find("C.ApplyMessages(self, frame)", 1, true)
        and source:find("self.context:Coalesce(0, ReconcileWindows)", 1, true)
        and source:find('self.windowUpdates:Add("full")', 1, true),
        "apply the native line limit before the deferred message observer")
    config.saveHistory, config.maxLines = false, 1
end

------------------------------------------------------------------ typed lines
do
    local alt, forced, mythic = false, false, false
    IsAltKeyDown = function() return alt end
    GetCVarBool = function(name) return name == "addonChatRestrictionsForced" and forced end
    C_ChallengeMode = { IsChallengeModeActive = function() return mythic end }
    IsSecureCmd = function(command) return command:upper() == "/CAST" or command:upper() == "/PING" end
    AutoCompleteBox = { shown = false, IsShown = function(self) return self.shown end }
    config.saveInputHistory = true
    local saved = { tabs = {}, clock = 0, input = { "hello", 7, "/w Bob hi", "" } }
    C, M = LoadChat(saved)
    local first = ChatFrame(1)
    C.ApplyInputHistory(M, first)
    eq(first.editBox.altArrows, false, "plain Up/Down never reach the recall")
    C.ApplyInputHistory(M, first)
    eq(#saved.input, 4, "styling a window recorded or fed lines")
    saved.input = { "hello", "/w Bob hi" }

    local function Enter(box, text)
        box.text = text
        C.HistoryKey(box, "ENTER")
    end
    for _, line in ipairs({ "typed once", "typed once", "/script print(1)", "/RUN x()", "/dump y", "  /Script z",
        "/scripts", "/cast Fireball", "/PING" }) do
        Enter(first.editBox, line)
    end
    eq(table.concat(saved.input, "|"), "hello|/w Bob hi|/SAY\ntyped once|/scripts",
        "typed lines: code, dump and secure commands stay out, a repeat is one line")
    Enter(first.editBox, SECRET)
    Enter(first.editBox, string.rep("x", 1281))
    AutoCompleteBox.shown, AutoCompleteBox.parent = true, first.editBox
    Enter(first.editBox, "/w Bo")
    AutoCompleteBox.shown = false
    eq(#saved.input, 4, "a restricted, oversized or autocompleting line was kept")
    for i = 1, 60 do Enter(first.editBox, "line " .. i) end
    eq(#saved.input, 50, "at most 50 lines are kept")
    eq(saved.input[1], "/SAY\nline 11", "the oldest lines go first")
    eq(saved.input[50], "/SAY\nline 60", "the newest line is last")

    -- Up walks back from the draft, Down returns to it.
    local box = first.editBox
    box.text = "draft"
    C.HistoryKey(box, "UP")
    eq(box.text, "line 60", "Up did not bring the newest line")
    C.HistoryKey(box, "UP")
    eq(box.text, "line 59", "a second Up did not walk back")
    C.HistoryKey(box, "DOWN")
    eq(box.text, "line 60", "Down did not walk forward")
    C.HistoryKey(box, "DOWN")
    eq(box.text, "draft", "Down did not return to the draft")
    C.HistoryKey(box, "DOWN")
    eq(box.text, "draft", "Down past the draft changed the text")
    -- A secure-command draft is never swapped out and handed back by SetText (addon text, the command refuses it);
    -- a code draft is not secure and still recalls.
    box.text = "/cast Fireball"
    local draftSets = box.sets
    C.HistoryKey(box, "UP")
    C.HistoryKey(box, "DOWN")
    eq(box.sets, draftSets, "recall rewrote a secure-command draft")
    box.text = "/run x()"
    C.HistoryKey(box, "UP")
    eq(box.text, "line 60", "a code draft lost its recall")
    C.HistoryKey(box, "DOWN")
    eq(box.text, "/run x()", "a code draft did not come back")
    -- Alt+Up/Down stays Blizzard's own history; a locked chat refuses addon
    -- text, so recall stays off there (encounter, Mythic+, PvP, forced).
    local sets = box.sets
    alt = true
    C.HistoryKey(box, "UP")
    alt = false
    for _, lock in ipairs({ "chat", "mythic", "forced" }) do
        chatLocked, mythic, forced = lock == "chat", lock == "mythic", lock == "forced"
        C.HistoryKey(box, "UP")
    end
    chatLocked, mythic, forced = false, false, false
    eq(box.sets, sets, "recall wrote the box during Alt or chat lockdown")
    -- An old saved secure command is never offered; a release starts anew.
    saved.input[#saved.input + 1] = "/cast Fireball"
    C.HistoryKey(box, "UP")
    eq(box.text, "line 60", "recall offered a secure command")
    C.HistoryBox("release", box)
    box.text = "next"
    C.HistoryKey(box, "UP")
    C.HistoryKey(box, "DOWN")
    eq(box.text, "next", "a released box kept its previous walk")
    table.remove(saved.input)

    -- A temporary whisper box is left alone.
    local whisper = ChatFrame(11)
    whisper.editBox.temporary = true
    C.ApplyInputHistory(M, whisper)
    eq(whisper.editBox.altArrows, true, "a temporary whisper box was changed")

    -- Off or disabled: nothing is recorded and the native mode comes back.
    config.saveInputHistory = false
    Enter(box, "while off")
    C.ApplyInputHistory(M, first)
    eq(box.altArrows, true, "turning the setting off kept the alt-arrow mode")
    M.active = false
    config.saveInputHistory = true
    Enter(box, "while disabled")
    M.active = true
    eq(saved.input[50], "/SAY\nline 60", "a line was recorded while the module or the setting was off")
    Enter(box, "while on")
    eq(saved.input[50], "/SAY\nwhile on", "recording resumed")

    -- The next session, over the same saved variable.
    C, M = LoadChat(saved)
    local reloaded = ChatFrame(1)
    C.ApplyInputHistory(M, reloaded)
    reloaded.editBox.text = ""
    C.HistoryKey(reloaded.editBox, "UP")
    eq(reloaded.editBox.text, "while on", "the lines of the last session were not kept")
    -- Off by default: the box keeps Blizzard's mode.
    config.saveInputHistory = false
    C, M = LoadChat(saved)
    local plain = ChatFrame(1)
    C.ApplyInputHistory(M, plain)
    eq(plain.editBox.altArrows, true, "the default changed the alt-arrow mode")
    config.saveInputHistory = true
    C.ClearHistory()
    eq(saved.input, nil, "Clear saved chat history keeps the typed lines")
    config.saveInputHistory = false
end

------------------------------------------------------------------ channel sounds
do
    C, M = LoadChat(nil)
    C.MessagesRefresh(M)
    eq(#Keys(events), 0, "the default registered a chat event")
    local function Say(event, guid)
        events[event](M, event, "hello", "Bob", "", "", "", "", 0, 0, "", 0, 7, guid)
    end
    config.guildSoundKit, config.partySoundKit, config.raidSound = 3081, 3082, "Interface\\AddOns\\x\\raid.ogg"
    C.MessagesRefresh(M)
    eq(table.concat(Keys(events), " "), "CHAT_MSG_GUILD CHAT_MSG_PARTY CHAT_MSG_RAID", "only the chosen channels listen")
    for _, event in ipairs(Keys(events)) do assert(combatEvents[event] == true, event .. " must also arrive in combat") end
    -- A burst plays once; the next sound waits for the gap to pass.
    for _ = 1, 10 do Say("CHAT_MSG_GUILD", "Player-1-BOB") end
    eq(#plays, 1, "a burst of guild lines played more than once")
    eq(plays[1].kit, 3081, "guild kit")
    eq(plays[1].channel, "Master", "sound channel")
    now = now + 0.5
    Say("CHAT_MSG_GUILD", "Player-1-BOB")
    eq(#plays, 1, "the throttle let a second sound through")
    now = now + 0.5
    Say("CHAT_MSG_GUILD", "Player-1-BOB")
    eq(#plays, 2, "the throttle never ends")
    -- Each channel has its own throttle, and a custom file wins over the kit.
    Say("CHAT_MSG_PARTY", "Player-1-BOB")
    eq(plays[3].kit, 3082, "party kit")
    config.raidSoundKit = 99
    C.MessagesRefresh(M)
    Say("CHAT_MSG_RAID", "Player-1-BOB")
    eq(plays[4].file, "Interface\\AddOns\\x\\raid.ogg", "the file wins over the kit")
    -- The player's own line and a restricted guid.
    now = now + 5
    Say("CHAT_MSG_GUILD", "Player-1-OWN")
    eq(#plays, 4, "the player's own line played a sound")
    Say("CHAT_MSG_GUILD", "Player-1-BOB")
    eq(#plays, 5, "an own line used up the throttle")
    now = now + 5
    local reads = guidReads
    Say("CHAT_MSG_GUILD", SECRET)
    eq(#plays, 6, "a restricted guid silenced the channel")
    eq(guidReads, reads, "a restricted guid was compared")
    -- Whisper keeps its settings; a channel turned off stops listening.
    config.whisperSoundKit, config.bnWhisperSoundKit = 12867, 12868
    config.guildSoundKit = 0
    C.MessagesRefresh(M)
    assert(events.CHAT_MSG_WHISPER and events.CHAT_MSG_BN_WHISPER, "whisper channels did not listen")
    assert(not events.CHAT_MSG_GUILD and not events.CHAT_MSG_OFFICER and not events.CHAT_MSG_PARTY_LEADER,
        "a channel without a sound listened")
    Say("CHAT_MSG_WHISPER", "Player-1-BOB")
    eq(plays[#plays].kit, 12867, "whisper kit")
    -- Speech bubbles follow the party and raid events too; the controller refreshes them after the sounds.
    IsInInstance = function() return false end
    Suite.RestoreCVar, Suite.ResolveFont = function() end, function() end
    Suite.GlobalFontPath = function() return "Fonts\\x.ttf" end
    local fonts = Support.LoadPlatform(root)
    fonts.ResolveFont, fonts.GlobalFontPath = Suite.ResolveFont, Suite.GlobalFontPath
    NS.ResolveChatFont = fonts.ResolveChatFont
    for _, channel in ipairs(NS.ChatSoundChannels) do config[channel.kit] = 3081 end
    for _, bubbles in ipairs({ false, true }) do
        config.styleBubbles = bubbles
        C.MessagesRefresh(M)
        C.BubblesRefresh(M)
        for _, event in ipairs({ "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_GUILD" }) do
            now = now + 5
            local before = #plays
            if events[event] then Say(event, "Player-1-BOB") end
            eq(#plays, before + 1, event .. " sound with bubble styling " .. tostring(bubbles))
            assert(combatEvents[event] == true, event .. " must also arrive in combat")
        end
    end
    for key in pairs(config) do
        if key:find("Sound", 1, true) then config[key] = type(config[key]) == "number" and 0 or "" end
    end
    C.MessagesRefresh(M)
    C.BubblesRefresh(M)
    assert(events.CHAT_MSG_PARTY and events.CHAT_MSG_RAID, "silencing the channels stopped the bubbles")
    config.styleBubbles = false
    C.MessagesRefresh(M)
    C.BubblesRefresh(M)
    eq(#Keys(events), 0, "silencing every channel left an event registered")
end

-- The instance leader's lines are an event of their own (ChatTypeGroup in ChatTypeInfoConstants.lua, both clients), as
-- the party's and the raid's leader have theirs. They play the instance sound, and a burst of both kinds is one cue.
for _, forever in ipairs({ false, true }) do
    local label = forever and "Forever: " or "Mainline: "
    local _, catalog = Support.CatalogDefaults(root, "chat", nil, { isForever = forever })
    NS.ChatSoundChannels = catalog.ChatSoundChannels
    C, M = LoadChat(nil)
    now = now + 5
    local function Say(event)
        local before = #plays
        if events[event] then events[event](M, event, "pull now", "Bob", "", "", "", "", 0, 0, "", 0, 7, "Player-1-BOB") end
        return plays[before + 1]
    end
    config.instanceSoundKit = 3083
    C.MessagesRefresh(M)
    eq(table.concat(Keys(events), " "), "CHAT_MSG_INSTANCE_CHAT CHAT_MSG_INSTANCE_CHAT_LEADER", label .. "the instance sound listens")
    assert(combatEvents.CHAT_MSG_INSTANCE_CHAT_LEADER == true, label .. "the leader's lines must also arrive in combat")
    local leader = Say("CHAT_MSG_INSTANCE_CHAT_LEADER")
    eq(leader and leader.kit, 3083, label .. "the instance leader's line")
    eq(Say("CHAT_MSG_INSTANCE_CHAT"), nil, label .. "a member's line in the same burst played again")
    now = now + 1
    eq(Say("CHAT_MSG_INSTANCE_CHAT").kit, 3083, label .. "a member's line after the gap")
    C.MessagesRefresh(M)
    eq(Say("CHAT_MSG_INSTANCE_CHAT_LEADER"), nil, label .. "a settings change ended the gap")
    config.instanceSoundKit = 0
    C.MessagesRefresh(M)
    eq(#Keys(events), 0, label .. "silencing the instance channel left an event registered")
end

------------------------------------------------------------------ whisper alert
-- The client hides whispers in dungeons, raids and matches, and a Battle.net name is always a protected |K text. Both
-- show in the alert unread. Blizzard's streamer switches (12.x and WoW Forever 1.60.2) hold for the alert too.
do
    C, M = LoadChat(nil)
    local toast, shows, switches = nil, 0, {}
    GetCVarBool = function(name) return switches[name] end
    local create = Suite.CreateFrame
    Suite.CreateFrame = function(...)
        toast = create(...)
        local group = { CreateAnimation = Widget, SetScript = function() end, Stop = function() end, Play = function() end }
        function toast:CreateAnimationGroup() return group end
        function toast:SetSize(_, height) self.height = height end
        function toast:Show() shows = shows + 1 end
        return toast
    end
    for _, name in ipairs({ "SetFromAlpha", "SetToAlpha", "SetDuration", "SetStartDelay" }) do NO_OPS[#NO_OPS + 1] = name end
    assert(loadfile(root .. "/MSUF_Suite_Chat/Notices.lua"))("MSUF_Suite_Chat", { NS = NS, Suite = Suite, Chat = C })
    config.whisperToast, config.whisperBody = true, false
    C.MessagesRefresh(M)
    local function Whisper(event, text, sender)
        local before = shows
        events[event](M, event, text, sender, "", "", "", "", 0, 0, "", 0, 7, "Player-1-BOB")
        return shows > before
    end
    assert(Whisper("CHAT_MSG_WHISPER", "hi", "Bob") and toast.sender.text == "Bob" and toast.body.text == "" and toast.height == 36,
        "a readable whisper lost its alert or showed its hidden body")
    assert(Whisper("CHAT_MSG_BN_WHISPER", "hi", "|Kq1|k") and toast.sender.text == "|Kq1|k", "a Battle.net whisper showed no alert")
    assert(Whisper("CHAT_MSG_WHISPER", SECRET, SECRET) and toast.sender.text == SECRET and toast.body.text == "",
        "a whisper in a dungeon showed no alert")
    config.whisperBody = true
    assert(Whisper("CHAT_MSG_WHISPER", SECRET, SECRET) and toast.body.text == SECRET and toast.height == 72, "a hidden whisper text was dropped")
    assert(Whisper("CHAT_MSG_WHISPER", "", "Bob") and toast.body.text == "" and toast.height == 36, "the alert kept the former whisper")
    assert(not Whisper("CHAT_MSG_WHISPER", "hi", nil) and not Whisper("CHAT_MSG_WHISPER", "hi", ""), "an alert without a sender")
    ChatFrameUtil.IsMaskingEnabled = function() error("the alert filled Blizzard's switch cache") end
    local reads, writes, set = 0, 0, toast.body.SetText
    GetCVarBool = function(name) reads = reads + 1 return switches[name] end
    toast.body.SetText = function(self, value) writes = writes + 1 set(self, value) end
    for _, enabled in ipairs({ false, true }) do
        switches.streamerMode, switches.streamerNameMasking = enabled, enabled
        reads, writes = 0, 0
        assert(Whisper("CHAT_MSG_BN_WHISPER", SECRET, SECRET) and toast.body.text == SECRET)
        eq(reads, enabled and 5 or 1, "Battle.net alert checked the same streamer switch twice")
        eq(writes, 1, "Battle.net alert wrote the body twice")
    end
    switches.streamerMode = false
    switches.battleTagNameMasking, switches.whisperMessageMasking, switches.streamerNameMasking = true, true, true
    assert(Whisper("CHAT_MSG_BN_WHISPER", "hi", "|Kq1|k") and toast.sender.text == "|Kq1|k" and toast.body.text == "hi",
        "the alert masked a whisper outside Streamer Mode")
    switches.streamerMode = true
    for _, value in ipairs({ "|Kq1|k", SECRET }) do
        assert(Whisper("CHAT_MSG_BN_WHISPER", value, value) and toast.sender.text == "Battle.net whisper"
            and toast.body.text == "" and toast.height == 36, "the alert showed what the streamer switches hide")
    end
    assert(Whisper("CHAT_MSG_WHISPER", "hi", "Bob") and toast.sender.text == "Bob", "a character name was masked")
    ChatFrameUtil.IsMaskingEnabled, GetCVarBool = nil, nil
    config.whisperToast, config.whisperBody, Suite.CreateFrame = false, false, create
    C.MessagesRefresh(M)
    eq(#Keys(events), 0, "the alert kept its whisper events")
end

------------------------------------------------------------------ keyword highlight
do
    local COLOR = "|cffffd100"
    C, M = LoadChat(nil)
    config.highlightKeywords, config.highlightWords = false, "LFM, wts ; tank"
    C.MessagesRefresh(M)
    local window = ChatFrame(9, 5000)
    window.isTemporary = true; window.inUse = true
    local function Reconfigure()
        C.MessagesRefresh(M)
        C.ApplyMessages(M, window)
    end
    local function Rendered(text)
        window:AddMessage(text)
        return window.lines[#window.lines]
    end
    Reconfigure()
    eq(Rendered("LFM heroic tank"), "LFM heroic tank", "the default highlighted a word")

    config.highlightKeywords = true
    Reconfigure()
    eq(Rendered("LFM heroic tank"), COLOR .. "LFM|r heroic " .. COLOR .. "tank|r", "hit")
    eq(Rendered("WTS lfm"), COLOR .. "WTS|r " .. COLOR .. "lfm|r", "capital letters do not matter, the text keeps its own")
    eq(Rendered("lfm lfm"), COLOR .. "lfm|r " .. COLOR .. "lfm|r", "two hits of one word")
    eq(Rendered("(tank), lfm."), "(" .. COLOR .. "tank|r), " .. COLOR .. "lfm|r.", "punctuation is a boundary")
    eq(Rendered("tanking xlfm lfmx 1lfm"), "tanking xlfm lfmx 1lfm", "only whole words are marked")
    eq(Rendered("nothing to see here"), "nothing to see here", "miss")
    eq(Rendered("LFM:\227\130\185LFM"), COLOR .. "LFM|r:\227\130\185" .. COLOR .. "LFM|r", "other scripts are boundaries")
    -- Escapes, links and URLs are never cut.
    config.highlightWords = "r, cff, ff0000, red, rtext, wts"
    Reconfigure()
    eq(Rendered("|cffff0000red|r text"), "|cffff0000red|r text", "a color escape was cut")
    eq(Rendered("|rtext and |n wts"), "|rtext and |n " .. COLOR .. "wts|r", "an escape's letter was marked")
    eq(Rendered("a final r"), "a final " .. COLOR .. "r|r", "a lone letter that is a word")
    config.highlightWords = "LFM, a.b, 1+1"
    config.linkURLs = true
    Reconfigure()
    eq(Rendered("|Hitem:19019|h[LFM Sword]|h LFM"), "|Hitem:19019|h[LFM Sword]|h " .. COLOR .. "LFM|r", "link payload")
    local linked = Rendered("see https://lfm.example/a.b LFM")
    eq(linked, "see |Hmsufurl:https://lfm.example/a.b|h[https://lfm.example/a.b]|h " .. COLOR .. "LFM|r",
        "a URL was marked inside")
    eq(Rendered("a.b axb 1+1 1x1"), COLOR .. "a.b|r axb " .. COLOR .. "1+1|r 1x1", "pattern characters are literal")
    config.linkURLs = false
    -- The formatter must be stable: a second pass leaves the line as it is.
    config.highlightWords = "LFM, tank"
    Reconfigure()
    local once = Rendered("LFM tank")
    eq(Rendered(once), once, "marking an already marked line changed it")
    local transforms = window.transforms
    NS.PrintChatMessage(window, "LFM now")
    eq(window.lines[#window.lines], COLOR .. "LFM|r now", "the prepared print")
    eq(window.transforms, transforms, "the highlight made the formatter unstable, so a print rewrote the buffer")
    -- A restricted line passes untouched, without a string operation.
    window:AddMessage(SECRET)
    eq(window.lines[#window.lines], SECRET, "a restricted line was rewritten")
    eq(window.transforms, transforms, "a restricted line was transformed")
    -- The player's own name, once, even when the list holds it too.
    config.highlightWords, config.highlightOwnName = "", true
    Reconfigure()
    eq(Rendered("hi mapko, Mapko!"), "hi " .. COLOR .. "mapko|r, " .. COLOR .. "Mapko|r!", "own name")
    config.highlightWords = "MAPKO"
    Reconfigure()
    eq(Rendered("Mapko"), COLOR .. "Mapko|r", "the name and the list marked one word twice")
    config.highlightOwnName, config.highlightColor = false, "12ab34"
    Reconfigure()
    eq(Rendered("mapko"), "|cff12ab34mapko|r", "color")
    config.highlightColor = "bad"
    Reconfigure()
    eq(Rendered("mapko"), COLOR .. "mapko|r", "an invalid color must fall back to the default")
    config.highlightColor = "ffd100"
    -- At most 20 words.
    local words = {}
    for i = 1, 25 do words[i] = "k" .. i end
    config.highlightWords = table.concat(words, ",")
    Reconfigure()
    eq(Rendered("k20 k21"), COLOR .. "k20|r k21", "the word list is not capped at 20")

    -- A line without a hit allocates nothing, with or without capitals.
    config.highlightWords = "LFM, wts, tank, boost"
    Reconfigure()
    local probe = ChatFrame(8)
    probe.isTemporary = true; probe.inUse = true
    probe.AddMessage = function(self, text, ...)
        self.last = text
        for i = 1, #self.securePostHooks do self.securePostHooks[i](self, text, ...) end
    end
    C.ApplyMessages(M, probe)
    local misses = { "Hello World this is a Normal Line", "Mapko: Ready when you are, Everyone", "still no keyword here" }
    -- Memory taken while the collector is stopped, after a warm-up.
    local function Allocated(run)
        run()
        collectgarbage()
        collectgarbage("stop")
        local before = collectgarbage("count")
        run()
        local after = collectgarbage("count")
        collectgarbage("restart")
        return after - before
    end
    local function Miss()
        for i = 1, 2000 do probe:AddMessage(misses[i % #misses + 1]) end
    end
    local function Strings()
        for i = 1, 200 do local _ = tostring(i) .. "x" end
    end
    assert(Allocated(Strings) > 0, "the allocation probe measures nothing")
    eq(Allocated(Miss), 0, "a line without a keyword allocated")
end

print("Chat comfort: Copy all, scrollback limit, typed lines, channel sounds and keyword highlight passed")
