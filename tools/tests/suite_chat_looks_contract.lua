-- The Chat page's Looks tab (Pages/Chat/ChatLooks.lua on Menu/LookPage.lua) on the real Suite controller:
--   1. the cards: Current look, then the ten presets (the last two under More), every one painted
--      as a small chat window by the runtime's own preview painter;
--   2. a card writes exactly what choosing it in the old "Style preset" list wrote (the look choice and its
--      preset's look settings, nothing outside the look's visualKeys), as one undo step "Chat, Look: <name>",
--      is marked, and undoes; Current look brings back the first values;
--   3. every "Handy extras" chip switches its setting on and off (a Chat behavior or messenger chip turns its
--      module on with it) and is ticked while on.
-- usage: lua suite_chat_looks_contract.lua <suite root> <Mainline|Forever> <host root>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))({ nativeButtonLifecycle = true })
arg[4] = mode
local env, M, P = F.env, F.M, F.P
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
    return ok
end
-- The Chat runtime's surface providers and painters (as suite_chat_preview_contract loads them); native Chat stays off.
local function File(path, addon, ns) assert(F.world:LoadFile(root .. "/" .. path, addon, ns)) end
File("MSUF_Suite_Modules/Runtime.lua", "MSUF_Suite_Modules", {})
File("MSUF_Suite_Modules/Surfaces.lua", "MSUF_Suite_Modules", {})
local runtime = { NS = env.MSUFSuite, Suite = env.MSUFSuite.Suite }
for _, file in ipairs({ "Shared", "HeaderClock", "InputAnimation", "Appearance", "MinimalChrome", "Unread", "Sidebar",
    "Positions", "Floating", "ToolbarGeometry", "Toolbar", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    File("MSUF_Suite_Chat/" .. file .. ".lua", "MSUF_Suite_Chat", runtime)
end
assert(P.LoadEditors(), "the editor content did not load")
-- The homes (ChatHomesData.lua) on the running client, through the shared homes check; red without a rule.
local Homes = dofile(root .. "/tools/tests/suite_homes_support.lua")
local failures = Homes.Check(P, "chat")
Check(#failures == 0, "the chat homes do not hold: " .. table.concat(failures, "; "))
local rules = P.ChatHomesData.rules.history
local saved = rules["How much"]
rules["How much"] = nil
Homes.Reset(P, "chat")
Check(#Homes.Check(P, "chat") > 0, "the homes check stayed green without the History rule")
rules["How much"] = saved
Homes.Reset(P, "chat")
Check(#Homes.Check(P, "chat") == 0, "the homes check did not recover")
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Page, Looks, Tr = assert(P.LookPage, "LookPage.lua is not loaded"), assert(P.ChatLooks, "ChatLooks.lua is not loaded"), P.Tr
local methods = F.world.widgets.Methods
-- Older menu fixtures model button clicks but omit the disabled-hover state.
if not methods.SetMotionScriptsWhileDisabled and not methods.GetMotionScriptsWhileDisabled then
    methods.SetMotionScriptsWhileDisabled = function(self, on) self.motionWhileDisabled = on == true end
    methods.GetMotionScriptsWhileDisabled = function(self) return self.motionWhileDisabled == true end
end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
local setColor = methods.SetColorTexture
methods.SetColorTexture = function(self, r, g, b, a, ...)
    self.testColor = { r, g, b, a }
    if setColor then return setColor(self, r, g, b, a, ...) end
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local ID = "chat"
local look = P.catalog[ID].look

-- The values choosing a look in the old list wrote (Bridge.lua LookEdit through P.Set).
local function OldValues(choice)
    local values = { look = choice }
    for key, value in pairs(look.presets[choice]) do values[key] = value end
    return values
end

local spec = Looks.Spec()
local keys = {}
for _, key in ipairs(spec.keys()) do
    Check(key == "look" or look.visualKeys[key], "a look writes a setting outside the look's visual keys: " .. key)
    keys[key] = true
end
local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(900, 800)
local page = Page.New(parent, spec)
page.frame.clip:SetWidth(700)
page.frame:Show()
if not page.built then F.MenuWorld.FireScript(page.frame, "OnShow") end
page:Layout()
page:Refresh(true)
-- The pictures paint a few per frame (LookPage BATCH).
F.mw:RunTimers(100)

-- 1. cards and pictures.
local NAMES = { "Midnight Dark", "Midnight Blue", "Clean Modern", "Class Style", "Immersive", "Compact", "Modern RPG",
    "Blizzard Classic", "MSUF Forever", "ModernUI2010" }
Check(#page.cards == #NAMES + 1 and page.cards[1].card.key == Page.CURRENT, "the cards are not Current look and all Chat looks")
for index, name in ipairs(NAMES) do
    Check(page.cards[index + 1].card.name == name, "card " .. index + 1 .. " is not " .. name)
end
for _, frame in ipairs(page.cards) do
    local mini = frame.picture.chatMini
    Check(mini and mini.parts.visual and mini.parts.tabs[3].Text:GetText() == Tr("Trade"),
        "card " .. frame.card.name .. " has no chat picture")
end
local clean, compact = page.cards[4].picture.chatMini.parts, page.cards[7].picture.chatMini.parts
Check(clean.sidebar:IsShown() and not compact.sidebar:IsShown(), "the Clean Modern and Compact sidebars look identical")
Check(compact.toolbar and compact.toolbar:IsShown() and not (clean.toolbar and clean.toolbar:IsShown()),
    "Compact does not show its toolbar")
Check(compact.previewOwner.config.tabGap > clean.previewOwner.config.tabGap, "Compact lost the gap between its tabs")
Check(compact.sample:GetHeight() >= 3 * (compact.previewOwner.config.fontSize + 4)
    and not compact.messageLines[4]:IsShown(), "the Compact messages do not fit below the toolbar")
page.frame.clip:SetWidth(656)
page:Layout()
F.mw:RunTimers(100)
local lastChip = page.rows[1].items[9]
local bottom = -select(5, lastChip:GetPoint(1)) + lastChip:GetHeight()
Check(bottom <= 730 and -select(5, page.cards[10]:GetPoint(1)) > bottom, "Handy extras fell below the default page")
Check(page.cards[1].note:GetText() == Tr("Before"), "missing Before caption")
Check(spec.boldCards, "missing strong titles")
Check(not page.cards[10]:IsShown() and not page.cards[11]:IsShown(), "extra look cut below chips")
Check(lastChip:GetHeight() >= 32, "small extras chip")
local blue = page.cards[3].picture.chatMini.parts
local card = page.cards[3].picture
card:SetSize(page.cardWidth - 12, page.cardHeight - 40)
Looks.Paint(page.cards[3].card, card, Page.CardValues(page, 1))
Check(blue.sample:GetHeight() * card.chatMini:GetScale() >= card:GetHeight() * .45
    and blue.messageLines[4]:GetText() ~= "" and blue.previewOwner.config.fontSize * card.chatMini:GetScale() >= 9,
    "the four chat messages are too small for the picture")
local config = blue.previewOwner.config
Check(blue.sample:GetHeight() >= 4 * (config.fontSize + 4) + 3 * config.messageSpacing,
    "the first sample line runs through the tab underline")
local r, g, b = P.Suite.RGB(look.presets[1].panelColor)
local color = blue.visual.panel.testColor or {}
Check(color[1] and math.abs(color[1] - r) + math.abs(color[2] - g) + math.abs(color[3] - b) < 0.02,
    "the Midnight Blue picture is not painted in its own background color")

-- 2. every card: what the old list wrote, one named undo step, marked, undone.
local before = {}
for key in pairs(keys) do before[key] = P.Get(ID, key) end
local function Same(values)
    for key, value in pairs(values) do
        if P.Get(ID, key) ~= value then return false, key end
    end
    return true
end
for index = 2, #page.cards do
    local frame = page.cards[index]
    local key, steps = frame.card.key, #M.historyUndo
    local values = OldValues(key)
    local picture = frame.picture.chatMini.parts.previewOwner.config
    for _, field in ipairs({ "tabPanel", "tabIndividualPanels", "tabBorderSize", "tabActiveBorder",
        "tabInactiveBorder", "tabActiveBackground", "tabInactiveBackground" }) do
        local expected = values[field]
        if expected == nil then expected = P.Get(ID, field) end
        Check(picture[field] == expected, frame.card.name .. " picture differs from its look for " .. field)
    end
    for setting in pairs(values) do Check(keys[setting], "a card writes a key Current look does not keep: " .. setting) end
    local already = Same(values)
    Click(frame)
    local same, wrong = Same(values)
    Check(same, "card " .. frame.card.name .. " did not write " .. tostring(wrong))
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == Tr("%s, Look: %s"):format(Tr("Chat"), Tr(frame.card.name)), "card " .. frame.card.name .. " is not one named undo step")
    if M.historyControls.label and not already then
        Check(M.historyControls.label:GetText():find(Tr(frame.card.name), 1, true), "Last change lost " .. frame.card.name)
    end
    Check(Page.Selected(page) == key and frame.selected and frame.note:GetText() == Tr("Selected"),
        "card " .. frame.card.name .. " is not marked")
    Check(already or M.Undo(), "card " .. frame.card.name .. " did not undo")
    local back, wrongBack = Same(before)
    Check(back, "card " .. frame.card.name .. " did not undo " .. tostring(wrongBack))
end
Click(page.cards[4])
Click(page.cards[1])
Check(Same(before) and Page.Selected(page) == Page.CURRENT, "Current look did not bring back the first values")

-- Tabs > Boxes after any look draws boxes (MSUF_Suite_Chat/Window.lua needs tabIndividualPanels and tabPanel).
local boxes
for _, tile in ipairs(P.ChatHomesData.tiles["tabs/Style"]) do if tile.label == "Boxes" then boxes = tile.set end end
local checked = 0
for choice, preset in pairs(look.presets) do
    checked = checked + 1
    local function After(key)
        if boxes[key] ~= nil then return boxes[key] end
        if preset[key] ~= nil then return preset[key] end
        return P.Get(ID, key)
    end
    Check(After("tabIndividualPanels") == true and After("tabPanel") == true,
        "Tabs > Boxes after the look " .. choice .. " draws no boxes")
end
Check(checked == #NAMES, "Boxes was not checked after all looks")

-- 3. the chips.
local chips = page.rows[1].items
Check(#chips == 9, "Handy extras has not nine chips")
local MODULES = { "chatComfort", false, false, false, false, false, false, "chatComfort", "chatMessenger" }
local SETTINGS = { "chatClassColors", "shortenChannels", "allTimestamps", "linkURLs", "copyMessages", "saveHistory",
    "spamFilter", "chatArrows", "enabled" }
Click(page.cards[4])
Check(P.Get(ID, "look") == 5, "expected Clean Modern before the chip checks")
for index, chip in ipairs(chips) do
    local media = M.Theme.media
    Check(chip.box.texture == media.checkBoxEdge and chip.box:GetWidth() == 23, "chip checkbox edge")
    Check(chip.checkFill.texture == media.checkBoxFill and chip.checkFill:GetWidth() == 21, "chip checkbox fill")
    Check(chip.tick.texture == media.checkTickMedium and chip.tick:GetWidth() == 15, "chip tick")
    local module, setting = MODULES[index] or ID, SETTINGS[index]
    local function On() return P.Get(module, setting) == true and P.Get(module, "enabled") ~= false end
    local start, steps = On(), #M.historyUndo
    Click(chip)
    Check(P.Get(ID, "look") == 5 and #M.historyUndo == steps + 1, chip.item.name .. " changed the look or step count")
    local label = M.historyControls.label and M.historyControls.label:GetText() or M.historyUndo[#M.historyUndo].label
    Check(label:find(Tr(chip.item.name), 1, true), chip.item.name .. " used " .. label)
    Check(On() == not start and chip.tick:IsShown() == not start, "chip " .. chip.item.name .. " did not switch " .. setting)
    Check(M.Undo() and On() == start and P.Get(ID, "look") == 5, chip.item.name .. " did not undo in one step")
    Check(M.Redo() and On() == not start, chip.item.name .. " did not redo")
    page:Refresh(true)
    Click(chip)
    Check(P.Get(ID, "look") == 5 and #M.historyUndo == steps + 2, chip.item.name .. " changed the look on return")
    Check(On() == start and chip.tick:IsShown() == start, "chip " .. chip.item.name .. " did not switch back")
    if not start then
        Click(chip)
        Check(P.Get(module, "enabled") == true and P.Get(module, setting) == true, "chip " .. chip.item.name
            .. " did not turn its module on")
        Click(chip)
    end
end
do
    local saved = { enabled = P.Get("chatComfort", "enabled"), whisperWindows = P.Get("chatComfort", "whisperWindows"),
        chatClassColors = P.Get("chatComfort", "chatClassColors"), chatArrows = P.Get("chatComfort", "chatArrows") }
    local original, accept = P.Confirm
    P.Confirm = function(_, _, callback) accept = callback end
    P.SetMany("chatComfort", { enabled = false, whisperWindows = 2, chatClassColors = false, chatArrows = false })
    page:Refresh(true)
    local steps = #M.historyUndo
    Click(chips[1])
    Check(accept and not P.Get("chatComfort", "enabled") and #M.historyUndo == steps, "class colors silently restored whisper windows")
    accept = nil
    Click(chips[8])
    Check(accept and not P.Get("chatComfort", "enabled") and #M.historyUndo == steps, "arrow keys silently restored whisper windows")
    local combat = P.Combat
    P.Combat = function() return true end
    accept()
    P.Combat = combat
    Check(not P.Get("chatComfort", "enabled") and #M.historyUndo == steps, "a stale answer enabled chat behavior during combat")
    accept = nil
    Click(chips[8])
    Check(accept, "retry after combat did not ask for a fresh confirmation")
    accept()
    Check(P.Get("chatComfort", "enabled") and P.Get("chatComfort", "chatArrows") and P.Get("chatComfort", "whisperWindows") == 2,
        "confirmed chat behavior did not restore the saved preferences")
    Check(#M.historyUndo == steps + 1 and M.Undo() and not P.Get("chatComfort", "enabled"), "chat behavior did not undo as one step")
    P.Confirm = original
    P.SetMany("chatComfort", saved)
end
do
    local arrows = chips[8]
    local saved = P.Get("chatComfort", "chatArrows")
    local enabled = P.Get("chatComfort", "enabled")
    P.SetMany("chatComfort", { enabled = true, chatArrows = true })
    P.Set(ID, "saveInputHistory", true)
    page:Refresh(true)
    Check(arrows.reason and not arrows.tick:IsShown(), "arrow scrolling stays active while history owns the keys")
    local steps = #M.historyUndo
    Click(arrows)
    Check(#M.historyUndo == steps and P.Get("chatComfort", "chatArrows"), "blocked arrow chip overwrote the preference")
    P.Set(ID, "saveInputHistory", false)
    page:Refresh(true)
    Check(not arrows.reason and arrows.tick:IsShown(), "arrow scrolling did not resume after disabling history")
    P.SetMany("chatComfort", { enabled = enabled, chatArrows = saved })
end
Click(page.cards[8])
Check(P.Get(ID, "look") == 9 and P.Get(ID, "allTimestamps"), "Modern RPG did not supply timestamps")
Click(chips[3])
Check(P.Get(ID, "look") == 9 and Page.Selected(page) == 9 and not P.Get(ID, "allTimestamps"),
    "turning off a preset's timestamp extra unselected its card")
Check(M.Undo() and P.Get(ID, "allTimestamps"), "could not undo the timestamp chip")
Check(P.Set(ID, "allTimestamps", false) and P.Get(ID, "look") == 9 and Page.Selected(page) == 9,
    "Chat Time unselected Modern RPG")
Check(P.SetMany(ID, { allTimestamps = true }) and P.Get(ID, "look") == 9, "timestamp batch unselected Modern RPG")
-- What only the look before it brought goes with that look; what the player changed since stays.
do
    local function Extras(stamps, format, art, message)
        Check(P.Get(ID, "allTimestamps") == stamps and P.Get(ID, "timestampFormat") == format
            and P.Get(ID, "hideTabArt") == art, message)
    end
    local default = P.catalog[ID].rules.timestampFormat.default
    Click(page.cards[4])
    Extras(false, default, false, "Clean Modern kept the timestamps or hidden tab art of Modern RPG")
    Check(M.Undo() and P.Get(ID, "look") == 9, "the pick after Modern RPG is not one undo step")
    Extras(true, "%H:%M", true, "undo did not bring back what Modern RPG supplied")
    Click(page.cards[9])
    Extras(false, default, true, "Blizzard Classic kept the timestamps of Modern RPG")
    P.Set(ID, "allTimestamps", true)
    P.Set(ID, "look", 2)
    Extras(true, default, false, "the style list lost the player's timestamps or kept the hidden tab art")
    Click(page.cards[3])
    Extras(true, default, false, "a look without timestamps turned the player's timestamps off")
    Click(page.cards[8])
    P.Set(ID, "allTimestamps", false)
    local config = {}
    for key in pairs(keys) do config[key] = P.Get(ID, key) end
    P.Suite.SuiteLooks.ApplyToConfig(ID, config, "cleanModern")
    Check(config.look == 5 and not config.allTimestamps and config.timestampFormat == default and not config.hideTabArt,
        "the shared look kept what Modern RPG supplied")
    P.Set(ID, "timestampFormat", "%I:%M")
    Click(page.cards[4])
    Extras(false, "%I:%M", true, "a look replaced settings of the player's Custom look")
end
Click(page.cards[1])
-- 4. the page: Looks is the first tab on the first visit, a tab shows its view, "Show me" drives the samples.
parent:Hide()
-- The chat window client API the page reads (as suite_chat_preview_contract stubs it).
methods.GetWrappedWidth = methods.GetWrappedWidth or function(self) return self:GetStringWidth() end
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function() end
methods.IsProtected = methods.IsProtected or function() return false end
env.GetCursorPosition = env.GetCursorPosition or function() return 100, 100 end
env.MOVING_CHATFRAME = false
env.GetCurrentKeyBoardFocus = env.GetCurrentKeyBoardFocus or function() return nil end
env.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
env.FCF_CanOpenNewWindow = env.FCF_CanOpenNewWindow or function() return true end
env.FCF_IsChatWindowIndexReserved = env.FCF_IsChatWindowIndexReserved or function(index) return index <= 3 end
env.FCF_IsChatWindowIndexActive = env.FCF_IsChatWindowIndexActive or function() return false end
env.IsBuiltinChatWindow = env.IsBuiltinChatWindow or function(frame) return frame == env.ChatFrame1 end
Check(M.SelectPage("suite_chat"), "the Chat page did not open")
-- The core's class power stub of this world cannot run the login timers: no timers are run here.
local mod = P.EditorRegistry.Modules().chat
local ui = assert(mod.nav.ui, "the Chat page has no editor")
local function ClickTab(tab)
    for _, button in ipairs(mod.nav.ui.selector.buttons) do
        if button._msuf2Value == tab then return Click(button) end
    end
    error("missing Chat tab " .. tab)
end
local chat = assert(P.ChatEditorPreview.Current(), "the Chat page has no preview")
ui.body:SetSize(1500, 700)
ui:Layout()
local adapter = mod.adapter
-- A typed format that differs only in its letter case is a change ("%m" is the month); a hex color is not.
do
    local rows, steps, key = mod.rows, #M.historyUndo, "timestampFormat"
    local default = rows.LookValue(key)
    P.SetMany(ID, { allTimestamps = true, [key] = (default:gsub("%%M", "%%m")) })
    Check(P.Get(ID, key) ~= default and rows.Changed(key), "a format changed by its letter case shows no reset")
    local part, held = mod.registry.PartOf(key), false
    for _, changed in ipairs(mod.inspector.ChangedKeys(part, nil, ui)) do held = held or changed == key end
    Check(held, "the Time reset leaves the changed format out")
    Check(rows.Reset({ key }) and P.Get(ID, key) == default and not rows.Changed(key), "the format did not reset")
    -- Twice: the first own color can leave the look.
    for _ = 1, 2 do
        local color = rows.LookValue("accentColor")
        P.Set(ID, "accentColor", color == color:upper() and color:lower() or color:upper())
    end
    Check(P.Edited(ID, "accentColor") and P.Get(ID, "accentColor") ~= rows.LookValue("accentColor")
        and not rows.Changed("accentColor"), "a color in another letter case counts as changed")
    while #M.historyUndo > steps do Check(M.Undo(), "the typed values did not undo") end
end
for _, width in ipairs({ 790, 650 }) do
    ui.head:SetWidth(width)
    F.MenuWorld.FireScript(ui.head, "OnSizeChanged", width, 56)
    local selector = assert(ui.selector)
    local last = selector.more:IsShown() and selector.more or selector.buttons[#selector.buttons]
    local _, _, _, x = last:GetPoint(1)
    local _, _, _, edge = (ui.layoutButton or ui.topActions.resetChat):GetPoint(1)
    Check(16 + x + last:GetWidth() < width + edge - (ui.layoutButton and ui.layoutButton:GetWidth() or ui.topActions.resetChat:GetWidth()),
        "chat tab overlaps the header controls")
    if width == 650 then Check(selector.more:IsShown(), "narrow chat has no overflow menu") end
end
local function Resize(width)
    M.scrollFrame:SetWidth(width)
    for _, resize in ipairs(ui.ctx.entry.resizeCallbacks) do resize(width, 720) end
end
local originalWidth = M.scrollFrame:GetWidth()
Resize(670)
Check(ui.selector.more:IsShown() and ui.head:GetHeight() == 56, "Chat reserved wrapped rows after moving tabs into More")
Resize(originalWidth)
ui.head:SetWidth(1500)
F.MenuWorld.FireScript(ui.head, "OnSizeChanged", 1500, 56)
Check(adapter.HomesTab() == "looks" and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(),
    "the first visit does not open the Looks tab")
local row = assert(chat.showMeRow, "the preview has no Show me chips")
Check(not row:IsShown(), "Show me shows on the Looks tab")
Check(ui.topActions.more and not ui.topActions.renameTab and not ui.topActions.resetChat:IsShown(), "Looks actions")
Check(ui.revealMore and not ui.topActions.createTab and not ui.topActions.deleteTabs, "tab action search cannot open More")
Check(chat.hint and chat.hint:GetText() == Tr("Click a part to change it"), "missing hint")
Check(chat.tags and #chat.tags == 4 and chat.tags[1]:IsShown(), "missing part tags")
Check(chat.animate and chat.animate:IsShown(), "missing animation")
Click(chat.animate)
Check(chat.showMe == "message", "animation did not start")
Click(chat.animate)
Check(chat.showMe == nil, "animation did not stop")
Check(chat.snapper and chat.kit.opts.snap and chat.snap:IsShown(), "snap unavailable")
local snapped = P.PreviewSnap.Enabled()
Click(chat.snap)
Check(P.PreviewSnap.Enabled() ~= snapped, "snap did not change")
Click(chat.snap)
Check(#chat.parts.messageLines >= 10 and select(2, chat.parts.text:gsub("\n", "")) >= 9, "empty preview")
Check(chat.previewToolbar.spec.quietViews, "view tooltip covers actions")
adapter.SetHomesTab(ui, "chat")
Check(adapter.HomesTab() == "chat" and ui.elementPanel:IsShown() and ui.inspector:IsShown() and row:IsShown()
    and chat.view == "chat", "the Chat tab does not show the list, the settings and the chat view")
-- A tab picked on the bar opens a home of that tab: the settings of the last part (another tab's home) do not stay.
Check(ui.topActions.resetChat:IsShown() and not chat.animate:IsShown() and chat.snap:IsShown(), "Chat tools")
local switches = { time = "timestamps", buttons = "sidebar", filters = "spam" }
for _, item in ipairs(ui.elementPanel.order) do
    local home = item.def.home
    if switches[home.key] then
        Check((home.switch or home.def.listSwitch) == switches[home.key], "wrong switch " .. home.key)
        local key = mod.registry.Part(switches[home.key]).presenceKey
        local before = P.Get("chat", key)
        Click(item.switch)
        Check(P.Get("chat", key) == not before, "inert " .. key)
        Click(item.switch)
        Check(P.Get("chat", key) == before, "switch did not restore " .. key)
    end
    if not home.switch and not home.def.listSwitch then Check(not item.switch and item.status:GetText() == "", "counter " .. home.key) end
    Check(item.def.quiet and home.sub, "missing Chat row description or quiet mode for " .. home.key)
    if M.Theme.editorType then
        local minimum = home.tab == "chat" and 40 or 52
        Check(item.baseHeight == minimum and item:GetHeight() >= minimum, "wrong Chat row height for " .. home.key)
        Check(not item.sub and item.detail == Tr(home.sub), "missing or duplicated tooltip for " .. home.key)
    else
        -- The older host keeps a visible subtitle and pads both edges of the row.
        Check(item:GetHeight() >= 52 and item.sub and item.subText == Tr(home.sub),
            "missing subtitle or small Chat row for " .. home.key)
    end
    Check(item:GetHeight() >= item.text:GetHeight() + 6, "clipped Chat label for " .. home.key)
end
local function Home()
    local current = mod.allSettings.Current(ui)
    return current and current.part.home
end
mod.nav.SelectPart("messages")
Check(Home() and Home().key == "messages", "Messages did not open its home")
ClickTab("bubbles")
Check(Home() and Home().tab == "bubbles", "the Speech bubbles tab kept the settings of " .. tostring(Home() and Home().key))
ClickTab("chat")
Check(Home() and Home().tab == "chat", "the Chat tab kept the settings of " .. tostring(Home() and Home().key))
do
    mod.nav.SelectPart("tabs")
    local panel = mod.allSettings.Current(ui)
    local tiles = assert(panel.rowByKey.tabIndividualPanels).widgets
    Check(#tiles == 3 and tiles[1]:GetHeight() >= 70, "missing tab pictures")
    local index = P.Get("chat", "tabIndividualPanels") and 3 or 2
    Click(tiles[index])
    Check(M.historyUndo[#M.historyUndo].label == Tr(index == 2 and "Chat, Tabs: Boxes" or "Chat, Tabs: Plain"), "tab style history")
    Check(M.Undo(), "tab style did not undo")
    local underline
    for _, group in ipairs(panel.order) do
        if group.registry.switchKey == "tabAccent" then underline = group end
        local header = group.header
        if header.homeSwitch and (group.registry.title == "Tab boxes" or group.registry.title == "Underline") then
            Click(header.homeSwitch)
            Check(M.historyUndo[#M.historyUndo].label:find(group.registry.title, 1, true), "switch history mismatch")
            Check(M.Undo(), "section switch undo")
        end
    end
    local switch = assert(underline.header.homeSwitch)
    local function TabStyle(available, selected)
        local row = panel.rowByKey.tabIndividualPanels
        mod.rows.Refresh(row)
        P.EditorHomesList.PaintHeader(mod, underline)
        Check(runtime.Chat.HasTabStyle(P.S.Config(ID)) == available, "unexpected tab renderer state")
        Check((tiles[1].fill.testColor[4] > 0) == selected and switch.on == selected, "misleading Underline selection")
        Check(tiles[1]:IsEnabled() == available and switch.enabled == available, "wrong Underline availability")
        local reason = P.W.DisabledReasonText(tiles[1])
        Check(reason == switch.reason and (available and not reason or not available and reason
            and reason:find(Tr("Hide Blizzard tab backgrounds"), 1, true)), "missing Underline prerequisite")
        Check(available and not row.linkHeight or not available and row.linkHeight and row.needsLink:IsShown()
            and row.needsLink.needKey == "hideTabArt", "the prerequisite must sit below the pictures and lead to tab art")
    end
    local steps = #M.historyUndo
    P.SetMany(ID, { enabled = true, tabPanel = true, hideTabArt = false, tabAccent = true,
        tabIndividualPanels = false, panelAlpha = 82, accentAlpha = 78, minimalChrome = false })
    TabStyle(true, true)
    P.Set(ID, "tabPanel", false)
    TabStyle(false, false)
    Check(P.Get(ID, "tabAccent"), "native tabs discarded the saved underline")
    local tip, owner, hint = env.GameTooltip
    env.GameTooltip = {
        SetOwner = function(_, button) owner, hint = button, nil end, SetText = tip.SetText, Show = tip.Show,
        AddLine = function(_, line) if line:find(switch.reason, 1, true) then hint = line end end,
        IsShown = function() return owner ~= nil end, GetOwner = function() return owner end,
        IsOwned = function(_, button) return owner == button end, Hide = function() owner = nil end,
    }
    for _, button in ipairs({ tiles[1], switch }) do
        Check(button:GetObjectType() == "Button" and button:GetMotionScriptsWhileDisabled(), "disabled tab control cannot hover")
        F.MenuWorld.FireScript(button, "OnEnter")
        Check(owner == button and hint, "disabled tab control did not explain its prerequisite")
        F.MenuWorld.FireScript(button, "OnHide")
        Check(not owner, "hidden tab control kept its tooltip")
        F.MenuWorld.FireScript(button, "OnLeave")
    end
    do
        local link = assert(panel.rowByKey.tabIndividualPanels.needsLink)
        Check(link:IsShown() and link.needKey == "hideTabArt", "missing prerequisite link")
        F.MenuWorld.FireScript(link, "OnEnter")
        Check(owner == link, "prerequisite tooltip not acquired")
        F.MenuWorld.FireScript(link, "OnHide")
        Check(not owner, "hidden prerequisite link kept its tooltip")
        env.GameTooltip:SetOwner(tiles[2], "ANCHOR_RIGHT")
        F.MenuWorld.FireScript(link, "OnHide")
        Check(owner == tiles[2], "hidden prerequisite link stole another tooltip")
        env.GameTooltip:Hide()
    end
    env.GameTooltip = tip
    do
        local row, read = panel.rowByKey.tabIndividualPanels, P.W.DisabledReasonText
        local original, flash, landed = rawget(P.W, "DisabledReasonText"), mod.rows.Flash
        mod.rows.Flash = function(target) landed = target return flash(target) end
        P.W.DisabledReasonText = function(widget, ...)
            if widget == tiles[1] then return "Other requirement" end
            return read(widget, ...)
        end
        mod.rows.Refresh(row)
        Click(row.needsLink)
        Check(not landed and not row.needsLink.needKey and row.needsLink.cached == "Other requirement",
            "another disabled reason inherited the tab art link")
        -- A text-only host drops the target even when the tile provided it.
        P.W.DisabledReasonText = function(...) return (read(...)) end
        mod.rows.Refresh(row)
        Check(row.needsLink.needKey == "hideTabArt", "text-only host lost the tab art link")
        Click(row.needsLink)
        Check(landed and landed == mod.allSettings.Current(ui).rowByKey.hideTabArt and landed.frame:IsShown(),
            "the tab art link did not reach its setting")
        P.W.DisabledReasonText, mod.rows.Flash = original, flash
    end
    Click(tiles[3])
    local plain = #M.historyUndo
    Click(tiles[1])
    Click(tiles[1])
    Click(switch)
    Check(not P.Get(ID, "tabAccent") and not P.Get(ID, "tabPanel") and not P.Get(ID, "hideTabArt")
        and #M.historyUndo == plain, "blocked Underline changed the profile")
    Click(tiles[2])
    TabStyle(true, false)
    local combat = P.Combat
    P.Combat = function() return true end
    Click(tiles[1])
    Click(switch)
    P.Combat = combat
    Check(not P.Get(ID, "tabAccent") and P.Get(ID, "tabIndividualPanels"), "combat changed tab style")
    Click(tiles[1])
    TabStyle(true, true)
    P.SetMany(ID, { tabPanel = false, hideTabArt = true })
    TabStyle(true, true)
    Click(switch)
    TabStyle(true, false)
    Click(tiles[1])
    Check(not P.Get(ID, "tabPanel"), "Underline moved the outside tabs")
    TabStyle(true, true)
    P.SetMany(ID, { tabPanel = true, hideTabArt = false, panelAlpha = 0 })
    TabStyle(false, false)
    P.Set(ID, "minimalChrome", true)
    TabStyle(true, true)
    while #M.historyUndo > steps do Check(M.Undo(), "tab style undo failed") end
    chat.width = 720
    P.ChatPreview.Select(chat, "tab")
    Check(chat.selection.inlineHeight and chat.fieldsHeight == 0 and select(2, chat.properties:GetPoint(1)) == chat.selection,
        "Tabs height is outside the selection strip")
    Check(select(5, chat.selection:GetPoint(1)) < select(5, row:GetPoint(1)), "Show me must precede the strip")
    chat.width = chat.viewport:GetWidth()
end
-- Highlighted words: the Notice and sound heading switch is the keyword alerts module's own switch.
mod.nav.SelectPart("keywordAlerts")
local notice
for _, group in ipairs(mod.allSettings.Current(ui).order) do
    if group.registry and group.registry.title == "Notice and sound" then notice = group end
end
local noticeSwitch = notice and notice.header.homeSwitch
if Check(noticeSwitch and noticeSwitch:IsShown(), "Notice and sound has no heading switch") then
    local before = P.Get("keywordAlerts", "enabled") == true
    Click(noticeSwitch)
    Check((P.Get("keywordAlerts", "enabled") == true) == not before, "the Notice and sound switch did not switch keyword alerts")
    Click(noticeSwitch)
    Check((P.Get("keywordAlerts", "enabled") == true) == before, "the Notice and sound switch did not switch back")
end
-- Show me: the chips at their measured widths, in lines inside a narrow preview.
local wide = chat.viewport:GetWidth()
chat.viewport:SetWidth(260)
F.MenuWorld.FireScript(chat.viewport, "OnSizeChanged")
local lines, inside, count = {}, true, 0
for _, button in pairs(row.buttons) do
    local _, _, _, x, y = button:GetPoint(1)
    if not lines[y] then lines[y], count = true, count + 1 end
    inside = inside and x >= 0 and x + button:GetWidth() <= 260 - 16 + 0.5
end
Check(inside and count > 1, "Show me does not wrap inside a narrow preview")
Check(row:GetPoint(1) == "TOPLEFT" and select(3, row:GetPoint(1)) == "BOTTOMLEFT",
    "Show me covers the chat window")
chat.viewport:SetWidth(wide)
F.MenuWorld.FireScript(chat.viewport, "OnSizeChanged")
local config = P.S.Config(ID)
config.idleSeconds, config.idleAlpha, config.messageFading = 10, 30, false
P.ChatPreviewMotion.Refresh(chat)
local function Pick(id)
    Click(row.buttons[id])
    return chat.liveState
end
local state = Pick("faded")
Check(chat.showMe == "faded" and row.buttons.faded.active ~= false and state and math.abs(state.idle - 0.3) < 0.01,
    "Show me: Faded does not show the idle fade's end")
state = Pick("typing")
Check(chat.showMe == "typing" and state.idle == 1 and state.chrome == 1, "Show me: While typing is not awake")
state = Pick("message")
Check(chat.showMe == "message" and state.arrived == false, "Show me: New message does not start before the line")
Pick("normal")
Check(chat.showMe == nil, "Show me: Normal does not return to the live samples")
-- While typing with "Move messages above the input": the sample's push ends when the sample is left, the menu
-- closes or combat comes (no animation driver keeps running).
local Moving = function() return runtime.Chat.MessageInputMoving(chat.parts.sample) and true or false end
config.animateInput, config.inputPushMessages, config.inputTop = true, true, false
Pick("typing")
Check(Moving(), "While typing does not push the messages")
Pick("normal")
Check(not Moving(), "the message push keeps running after While typing was left")
Pick("typing")
F.MenuWorld.FireScript(chat.header, "OnHide")
Check(not Moving(), "the message push keeps running after the menu closed")
Pick("typing")
F.MenuWorld.FireScript(chat.viewport, "OnEvent", "PLAYER_REGEN_DISABLED")
Check(not Moving(), "the message push keeps running in combat")
F.MenuWorld.FireScript(chat.viewport, "OnEvent", "PLAYER_REGEN_ENABLED")
Pick("normal")
config.idleSeconds = 0
P.Set("chatMessenger", "enabled", false)
Click(row.buttons.whisper)
Check(chat.view == "chat", "Show me: Whisper changed the view while the whisper window is off")
if P.Available("chatMessenger") then
    P.Set("chatMessenger", "enabled", true)
    Click(row.buttons.whisper)
    Check(chat.view == "messenger", "Show me: Whisper does not show the whisper window")
    adapter.SetHomesTab(ui, "chat")
    adapter.SetHomesTab(ui, "whispers")
    Check(chat.view == "messenger" and not row:IsShown(), "the Whisper windows tab does not show the whisper window")
    P.Set("chatMessenger", "enabled", false)
end
config.styleBubbles = false
adapter.SetHomesTab(ui, "bubbles")
chat.runtimeRefresh()
Check(chat.view == "bubbles" and not chat.stage:IsShown() and chat.views.bubbles.bubbles[1].box:IsShown()
    and not chat.views.bubbles.bubbles[1].handle:IsShown() and not config.styleBubbles, "no read-only bubble when styling is off")
adapter.SetHomesTab(ui, "whispers")
Check(chat.view == "chat" and chat.stage:IsShown(), "disabled whispers kept the bubble preview")
if P.Available("chatMessenger") then
    local switch = assert(ui.elementPanel.order[1].switch)
    Click(switch)
    chat.runtimeRefresh()
    Check(P.Get("chatMessenger", "enabled") and chat.view == "messenger" and chat.views.messenger.stage:IsShown()
        and not chat.stage:IsShown(), "enabling Whisper windows on its tab left the chat preview visible")
    Click(switch)
end
adapter.SetHomesTab(ui, "chat")
config.styleBubbles, config.bubbleStyleNearby = true, true
adapter.SetHomesTab(ui, "bubbles")
Check(adapter.HomesTab() == "bubbles" and chat.view == "bubbles", "the Speech bubbles tab does not show the bubbles")
adapter.SetHomesTab(ui, "looks")
Check(ui.elementPanel:IsShown() == false and chat.view == "chat", "the Looks tab does not show the chat beside the looks")
-- On Looks a click on an element opens its home on its tab; the element stays selected.
local input
for _, handle in ipairs(chat.handles) do
    local meta = P.ChatPreviewMeta.handles[P.ChatEditorPreview.HandleId(handle) or ""]
    if meta and meta.part == "input" and handle:IsVisible() and handle.hitVisible ~= false then input = handle end
end
if Check(input, "the preview has no input line to click") then
    -- The kit's plain click (no overlap picker: that one opens the settings itself).
    chat.kit.opts.click(input, "LeftButton", false)
    Check(adapter.HomesTab() == "chat" and ui.elementPanel:IsShown() and ui.inspector:IsShown() and Home()
        and Home().key == "input" and chat.viewport._selectedHandle == input,
        "a click on the input line on Looks did not open Input line: " .. tostring(Home() and Home().key))
end
-- Looks, Maximize, Chat in the maximized copy, Restore: the first copy shows Chat too (no Looks left over it, so a
-- search on the Chat tab, which changes no tab, still shows its settings).
ClickTab("looks")
Check(not ui.elementPanel:IsShown(), "fixture: Looks is not on before Maximize")
M.frame._msuf2WindowState = "maximized"
Check(M.SelectPage("home") and M.SelectPage("suite_chat"), "could not maximize the Chat page")
local big = mod.nav.ui
Check(big ~= ui, "fixture: maximize did not build its own copy of the page")
ClickTab("chat")
Check(big.elementPanel:IsShown(), "the maximized copy does not show the Chat tab")
M.frame._msuf2WindowState = "normal"
Check(M.SelectPage("home") and M.SelectPage("suite_chat"), "could not restore the Chat page")
-- The fixture does not dispatch OnShow to the shown copy's frames; the client does (the body, then the preview).
F.MenuWorld.FireScript(ui.body, "OnShow")
F.MenuWorld.FireScript(chat.viewport, "OnShow")
Check(mod.nav.ui == ui and P.ChatEditorPreview.Current() == chat, "fixture: Restore does not drive the first copy")
Check(ui.elementPanel:IsShown() and ui.inspector:IsShown() and chat.view == "chat",
    "after Restore the first copy keeps its Looks over the Chat tab")
mod.nav.Reveal("timestampFormat", { quiet = true })
Check(ui.inspector:IsShown() and Home() and Home().key == "time", "a search on the Chat tab after Restore shows no settings")
if M.ShowHistoryFeedback and M.historyControls.feedback then
    local long = "Chat, Open on a new whisper: Enabled"
    local state = M.GetHistoryState
    M.GetHistoryState = function() return { canUndo = true, undoLabel = long } end
    M.ShowHistoryFeedback(M.ShortenUtf8(long, 30))
    Check(M.historyControls.feedback:GetText() == long, "unused footer width")
    long = "All nameplates, Look: A custom profile with a long descriptive name"
    M.RefreshHistoryControls()
    if M.historyControls.label then
        Check(M.historyControls.label:GetText():find(long, 1, true), "last change cut before its width")
    else
        -- The older footer has only the temporary confirmation in this slot.
        M.ShowHistoryFeedback(M.ShortenUtf8(long, 30))
        Check(M.historyControls.feedback:GetText() == long, "long confirmation cut before its width")
    end
    M.GetHistoryState = state
end
print(("Chat looks %s: %d checks passed"):format(arg[2] or "Mainline", checks))
