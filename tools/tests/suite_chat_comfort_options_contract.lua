-- The real Chat page shows the comfort settings: the new sections come before
-- the keyword notices, the keyword settings follow their switch, and the
-- preview marks a word while the highlight is on.
local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, S = F.optionsNS, F.S
-- Use the runtime surface painters now shared by the interactive preview.
local runtime = { NS = P.Suite, Suite = S }
assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", {})
assert(loadfile(root .. "/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules", {})
for _, file in ipairs({ "Shared", "HeaderClock", "InputAnimation", "Appearance", "MinimalChrome", "Unread", "Sidebar",
    "Positions", "Floating", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file .. ".lua"))("MSUF_Suite_Chat", runtime)
end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
GENERAL_CHAT_DOCK = CreateFrame("Frame", nil, UIParent)
GENERAL_CHAT_DOCK:SetSize(400, 22)
GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES = {}
ChatFrame1.CombatLogQuickButtonFrame, ChatFrame1.visual, ChatFrame1.visibleLines = false, false, false
local menuHook = hooksecurefunc
hooksecurefunc = function(name, callback)
    if name == "FCF_SetChatWindowFontSize" or name == "FCFDock_SelectWindow" or name == "FCFDock_UpdateTabs"
        or name == "FCF_StopDragging" or name == "FCF_SetWindowName" or name == "FCF_Close" then return end
    return menuHook(name, callback)
end
BNGetNumFriends = function() return 0, 0 end
C_FriendList = { GetNumOnlineFriends = function() return 0 end }
-- Client globals the true preview sample reads (Pages/Chat/ChatPreviewText.lua).
ChatTypeInfo = ChatTypeInfo or { SYSTEM = { r = 1, g = 1, b = 0 }, GUILD = { r = .25, g = 1, b = .25 },
    PARTY = { r = .667, g = .667, b = 1 }, WHISPER = { r = 1, g = .5, b = 1 } }
RAID_CLASS_COLORS = RAID_CLASS_COLORS or {}
TimeUtil = TimeUtil or { BetterDate = function(format, stamp) return date(format, stamp) end }
C_Item = C_Item or {}
C_Item.GetItemNameByID = C_Item.GetItemNameByID or function() return nil end
C_CVar = C_CVar or {}
C_CVar.GetCVar = C_CVar.GetCVar or function() return nil end
GetClassAtlas = GetClassAtlas or function() return nil end
GetGameTime = GetGameTime or function() return 9, 28 end
UnitName = UnitName or function() return "Mapko" end
GetRealmName = GetRealmName or function() return "Realm" end
-- Font API behavior belongs to the real-host interactive preview contract.
S.ChatStylePreviewFonts = function() end
local create, textures = CreateFrame, {}
CreateFrame = function(...)
    local frame = create(...)
    frame.CombatLogQuickButtonFrame, frame.visual, frame.visibleLines, frame.entry = false, false, false, false
    local texture = frame.CreateTexture
    function frame:CreateTexture(...)
        local part = texture(self, ...)
        function part:SetGradient(direction, left, right)
            self.gradient = { direction, left, right }
        end
        textures[#textures + 1] = part
        return part
    end
    return frame
end

local function eq(a, b, label) assert(a == b, (label or "value") .. ": " .. tostring(a) .. " ~= " .. tostring(b)) end
local ctx = { key = "suite_chat", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
F.SetCurrent(ctx)
-- Pattern v2: the page is the editor shell; this fixture builds its preview
-- and the Chat editor's own rows (ChatEditor) without the shell.
P.W.PageBuilder(ctx)
local previewHost = CreateFrame("Frame")
previewHost:SetSize(700, 400)
P.ChatPreview.Build(ctx, previewHost)
local function Refresh() for _, fn in ipairs(ctx.refreshers) do fn() end end
Refresh()

-- Pattern v2: the comfort and general features are first-class parts under
-- General right below Whole chat; the highlight is a child part of Messages.
local registry = P.EditorRegistry.Get("chat")
local order = {}
for index, part in ipairs(registry.Parts()) do order[part.key] = index end
assert(order.behavior and order.history and order.sounds and order.keywordAlerts
    and order.spam and order.crafting and order.highlight and order.bubbles,
    "a general chat feature or comfort part is missing")
assert(not order.features, "the combined Other settings features bucket returned")
assert(order.behavior < order.history and order.history < order.sounds and order.sounds < order.keywordAlerts,
    "general chat features lost their order")
eq(registry.Part("behavior").listGroup, "general", "Chat behavior group")
eq(registry.Part("history").listGroup, "general", "History and scrollback group")
eq(registry.Part("sounds").listGroup, "general", "Channel sounds group")
eq(select(2, registry.PartOf("saveHistory")).id, "history", "history group")
eq(select(2, registry.PartOf("keywordAlerts:enabled")).id, "keywords", "keyword notices group")
eq(registry.Part("highlight").label, "Keyword highlight", "highlight title")
eq(registry.Part("highlight").parent, "messages", "highlight parent")
eq(#P.SectionRules("chat", "sounds"), 2 * (#P.Suite.ChatSoundChannels - 1), "a kit and a file for every channel but whisper")
eq(#P.SectionRules("chat", "highlight"), 4, "the highlight settings")

-- The word list, own-name switch and color follow the highlight switch.
local rules = P.catalog.chat.rules
local lines = ctx.chatPreview.lines
for _, key in ipairs({ "highlightWords", "highlightOwnName", "highlightColor" }) do
    assert(not P.RuleEnabled("chat", rules[key]), key .. " is on while the highlight is off")
end
assert(P.RuleEnabled("chat", rules.highlightKeywords), "the highlight switch is disabled")
assert(not lines:GetText():find("[Raid]", 1, true), "the preview shows a highlight line by default")

assert(P.Set("chat", "highlightKeywords", true))
Refresh()
for _, key in ipairs({ "highlightWords", "highlightOwnName", "highlightColor" }) do
    assert(P.RuleEnabled("chat", rules[key]), key .. " stays off with the highlight on")
end
assert(lines:GetText():find("|cffffd100keyword|r", 1, true), "the preview marks no stand-in word")
assert(P.Set("chat", "highlightWords", " LFM , tank"))
Refresh()
assert(lines:GetText():find("|cffffd100LFM|r", 1, true), "the preview does not mark the first word of the list")
assert(P.Set("chat", "highlightColor", "12ab34"))
Refresh()
assert(lines:GetText():find("|cff12ab34LFM|r", 1, true), "the preview ignores the highlight color")
assert(P.Set("chat", "highlightWords", ""))
assert(P.Set("chat", "highlightOwnName", true))
Refresh()
assert(lines:GetText():find("|cff12ab34" .. UnitName("player") .. "|r", 1, true), "the preview does not mark the player's name")
assert(P.Set("chat", "highlightKeywords", false))
Refresh()
assert(not lines:GetText():find("[Raid]", 1, true), "the preview keeps the highlight line after the switch went off")

-- The input home uses the Chat behavior arrow switch, even though typed history belongs to Chat.
do
    local function ComfortWidget(key)
        local record = registry.Setting(key)
        local part, group = registry.PartOf(key)
        local row = { frame = CreateFrame("Frame"), widgets = {} }
        P.ChatEditor.adapter.Editors[record.editor]({ ctx = ctx, sectionId = registry.SectionId(part, group),
            controlWidth = 400, width = 440 }, row, { keys = { key }, record = record })
        return assert(row.widgets[1])
    end
    local arrows, wheel = ComfortWidget("chatComfort:chatArrows"), ComfortWidget("chatComfort:chatWheel")
    local _, entries = P.RuleGrid(ctx, CreateFrame("Frame"), ctx.key, "chat", { rules.saveInputHistory }, 0, 400)
    local history = assert(entries[1].widget)
    local function CheckArrows(enabled, saved)
        eq(history.enabled, P.Get("chat", "enabled"), "typed history switch")
        eq(arrows.enabled, enabled, "arrow keys while remembering typed lines")
        eq(arrows.get(), saved, "saved arrow preference")
        local reason, key, turnOff = arrows.disabledReason()
        eq(reason, not enabled and P.Tr(P.catalog.chatComfort.rules.chatArrows.tooltip) or nil, "arrow reason")
        if not enabled then assert(key == "saveInputHistory" and turnOff, "wrong control for unlocking arrow keys") end
        assert(wheel.enabled, "typed history blocked independent mouse scrolling")
    end
    assert(P.SetMany("chatComfort", { enabled = true, chatArrows = true }))
    assert(P.SetMany("chat", { enabled = true, saveInputHistory = false }))
    CheckArrows(true, true)
    history.set(true)
    CheckArrows(false, true)
    assert(P.Set("chatComfort", "enabled", false))
    assert(not arrows.enabled and not wheel.enabled and history.enabled, "Chat behavior gates leaked across modules")
    assert(P.Set("chatComfort", "enabled", true))
    CheckArrows(false, true)
    assert(P.Set("chat", "enabled", false))
    CheckArrows(true, true)
    arrows.set(false)
    assert(P.Set("chat", "enabled", true))
    CheckArrows(false, false)
    history.set(false)
    CheckArrows(true, false)
end

-- The round corners say which choices let the Skin draw them, by the names the rows on the page show: every other
-- background choice and any border leave the corners as they are.
do
    local record, config = registry.Setting("panelGradient"), P.S.Config("chat")
    local part, group = registry.PartOf("panelGradient")
    local row = { frame = CreateFrame("Frame"), widgets = {} }
    P.ChatEditor.adapter.Editors[record.editor]({ ctx = ctx, sectionId = registry.SectionId(part, group),
        controlWidth = 400, width = 440 }, row, { keys = { "panelGradient", "panelTexture" }, record = record })
    local background = assert(row.widgets[1])
    local round = registry.Setting("panelRound")
    local text = P.Tr(round.hint and registry.Hint(round.hint) or registry.RequiresText(round.requires))
    local function Named(name) return text:find('"' .. P.Tr(name) .. '"', 1, true) ~= nil end
    assert(Named(record.label) and Named(rules.borderSize.label), "the round corners do not name their rows: " .. text)
    assert(P.SetMany("chat", { panelRound = true, borderSize = 0 }))
    local drawn = 0
    for _, entry in ipairs(background.row.values()) do
        background.set(entry.value)
        local works = runtime.Chat.RoundPanel(config) == true
        if works then drawn = drawn + 1 end
        eq(Named(entry.text), works, "the round corners' line about the background \"" .. entry.text .. "\"")
    end
    eq(drawn, 1, "backgrounds with round corners")
    background.set("")
    assert(P.Set("chat", "borderSize", 1))
    assert(not runtime.Chat.RoundPanel(config), "a border left the corners round")
    assert(P.SetMany("chat", { panelRound = rules.panelRound.default, borderSize = rules.borderSize.default }))
end
print("Chat comfort page: sections, gates and preview passed")
