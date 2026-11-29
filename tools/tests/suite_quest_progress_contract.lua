local root = assert(arg[1], "repository root required")
local secret = {}
local function Public(value) return value ~= secret end
local function Finite(value) return type(value) == "number" and value == value and math.abs(value) < math.huge end
local function Text(value) return type(value) == "string" and value ~= "" and value or nil end
canaccesstable = Public

LE_GAME_ERR_QUEST_ADD_KILL_SII, ERR_QUEST_ADD_KILL_SII = 41, "%s slain: %d/%d"
LE_GAME_ERR_QUEST_ADD_ITEM_SII, ERR_QUEST_ADD_ITEM_SII = 42, "%2$d/%3$d: %1$s"
LE_GAME_ERR_QUEST_ADD_FOUND_SII, ERR_QUEST_ADD_FOUND_SII = 43, "%s: %d/%d"
LE_GAME_ERR_QUEST_OBJECTIVE_COMPLETE_S, ERR_QUEST_OBJECTIVE_COMPLETE_S = 44, "%s (Complete)"
LE_GAME_ERR_QUEST_COMPLETE_S = 45

local writes = {}
local native = { [41] = true, [42] = true, [43] = false, [44] = true, [45] = true, [80] = true }
UIErrorsFrame = {
    ShouldDisplayMessageType = function(_, id) return native[id] end,
    SetMessageTypeEnabled = function(_, id, enabled)
        native[id] = enabled
        writes[#writes + 1] = id
    end,
}
local objectives = {
    [71] = { { text = "Wolf slain: 3/6", numFulfilled = 3, numRequired = 6, finished = false } },
    [72] = { { text = "3/6: Reed", numFulfilled = 3, numRequired = 6, finished = false } },
    [73] = { { text = secret, numFulfilled = secret, numRequired = secret, finished = secret } },
    [74] = { { text = "Wolf slain: 3/6", numFulfilled = 3, numRequired = 6, finished = false } },
}
local scans = 0
C_QuestLog = {
    GetNumQuestLogEntries = function() scans = scans + 1 return 2 end,
    GetInfo = function(index) return { questID = 70 + index, title = "Quest " .. (70 + index) } end,
    GetQuestObjectives = function(id) return objectives[id] end,
    GetTitleForQuestID = function(id) return "Quest " .. id end,
}

local frameMethods = {}
local function Noop() end
for _, name in ipairs({
    "SetAllPoints", "SetPoint", "ClearAllPoints", "SetFrameStrata", "SetScale", "SetClampedToScreen",
    "SetStatusBarTexture", "SetStatusBarColor", "SetMinMaxValues", "SetColorTexture", "SetTextColor",
    "SetValue", "SetJustifyH", "SetWordWrap", "RegisterForClicks", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetToFinalAlpha",
}) do frameMethods[name] = Noop end
local function Frame()
    return setmetatable({ scripts = {}, attributes = {} }, { __index = frameMethods })
end
function frameMethods:SetWidth(width) self.width = width end
function frameMethods:SetHeight(height) self.height = height end
function frameMethods:GetHeight() return assert(self.height) end
function frameMethods:SetSize(width, height) self.width, self.height = width, height end
function frameMethods:Show() self.shown = true end
function frameMethods:Hide() self.shown = false end
function frameMethods:SetShown(shown) self.shown = shown end
function frameMethods:EnableMouse(enabled) self.mouse = enabled end
function frameMethods:SetText(text) self.text = text end
function frameMethods:SetAlpha(alpha) self.alpha = alpha end
function frameMethods:GetStringWidth() return #(self.text or "") * 7 end
function frameMethods:IsShown() return self.shown end
function frameMethods:SetAttribute(key, value) self.attributes[key] = value end
function frameMethods:SetScript(name, fn) self.scripts[name] = fn end
frameMethods.HookScript = frameMethods.SetScript
frameMethods.CreateAnimationGroup, frameMethods.CreateAnimation = Frame, Frame
function frameMethods:Play() self.playing = true end
function frameMethods:Stop() self.playing = false end

local module, now, combat, sound = nil, 10, false, nil
local watchModifier = false
GetTime = function() return now end
IsModifiedClick = function() return watchModifier end
IsShiftKeyDown = function() return watchModifier end
UIParent = Frame()
Enum = { StatusBarInterpolation = { ExponentialEaseOut = 1 } }
SOUNDKIT = { UI_WORLDQUEST_COMPLETE = 11, IG_MAINMENU_OPTION_CHECKBOX_ON = 12 }
PlaySound = function(kit) sound = kit end
local S = {
    Finite = Finite, Public = Public, PublicText = Text,
    ReadText = function(fn, ...) return Text(fn(...)) end,
    Text = function(value) return value end,
    CreateFrame = Frame, CreateTexture = Frame, CreateFontString = Frame,
    RGB = function() return 1, 1, 1 end, ResolveFont = Noop, SetFont = Noop, PanelButton = Noop,
    SetStyledFont = function(text, _, size) text.fontSize = size end,
    Install = function(id, instance) assert(id == "questProgress") module = instance end,
}
local ns = { Safety = { IsForbidden = function() return false end }, InCombat = function() return combat end,
    IsCombatLocked = function() return combat end, Client = {}, Suite = S,
    RGB = S.RGB, ResolveFont = S.ResolveFont, Text = S.Text, HUDTextArgs = Noop, Finite = S.Finite }
assert(loadfile(root .. "/MSUF_Suite/Core/QuestProgressArt.lua"))("MSUF_Suite", ns)
local P = { NS = ns, Suite = S }
local function Load(file)
    assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file) .. ".lua"))("MSUF_Suite_Modules", P)
end
Load("QuestObjectiveLabel")
Load("ObjectivesData")
local function True() return true end
QuestLogMicroButton = { IsShown = True, IsEnabled = True }
local buttons = { [71] = { IsShown = True }, [72] = { IsShown = True } }
QuestObjectiveTracker = { GetExistingBlock = function(_, id)
    if buttons[id] then return { used = true, HeaderButton = buttons[id] } end
end }
Load("ObjectivesActions")
Load("QuestProgressData")
Load("QuestProgress")

local context = { events = {} }
function context:Event(event, handler) self.events[event] = handler end
function context:RemoveEvent(event) self.events[event] = nil end
function context:Coalesce(_, fn)
    return { Request = function() self.flush = fn end,
        Cancel = function() if self.flush == fn then self.flush = nil end end }
end
function context:After(delay, fn)
    if delay == .8 then self.previewStep = fn else self.expiry = fn end
end
function context:Cancel() self.expiry = nil end
local function Event(name, ...)
    context.events[name](module, name, ...)
end
local function Flush()
    local flush = assert(context.flush)
    context.flush = nil
    flush(module)
end
local function Click(row, button)
    row.scripts.PreClick(row, button)
    row.scripts.OnClick(row, button)
end

module.context = context
module.config = { replaceBlizzard = true, showCompleted = true, showQuestTitle = true, showBar = true,
    animate = true, clickable = true, sound = 3, maxNotices = 2, duration = 4, width = 320,
    scale = 100, x = 0, y = -238, textSize = 15, backgroundOpacity = 88, spacing = 5,
    cardStyle = 1, showAccent = true, showCount = true, countSize = 15, questTitleSize = 12,
    barHeight = 3, borderSize = 1, borderOpacity = 75 }
module:Enable()
assert(not native[41] and not native[42] and not native[43] and not native[44])
assert(native[45] and native[80] and #writes == 3, "suppressed a non-progress message or took an existing filter")
Event("UI_INFO_MESSAGE", 80, "An unrelated message.")
Event("UI_INFO_MESSAGE", secret, "Opaque identifier.")
Event("UI_INFO_MESSAGE", 41, secret)
assert(not context.flush and scans == 0)
Event("QUEST_WATCH_UPDATE", 73)
Event("UI_INFO_MESSAGE", 41, "Wolf slain: 2/6")
Event("UI_INFO_MESSAGE", 42, "3/6: Reed")
Flush()
assert(scans == 1 and #module.visible == 2 and sound == 12)
local wolf, reed = module.visible[1], module.visible[2]
assert(wolf.enter.playing and reed.enter.playing, "fresh notices must fade in")
assert(wolf.label.text == "Wolf" and wolf.count.text == "2 / 6" and wolf.quest.text == "Quest 71")
assert(reed.label.text == "Reed" and reed.count.text == "3 / 6" and reed.quest.text == "Quest 72")
module.config.cardStyle, module.config.showBorder, module.config.countSize = 2, true, 21
module.config.barHeight, module.config.spacing = 7, 10
module:Refresh()
assert(wolf.background.shown and wolf.border[1].shown and wolf.count.fontSize == 21)
assert(wolf.bar.height == 7 and module.host.height == wolf.height + reed.height + 10)
module.config.cardStyle = 3
module:Refresh()
assert(not wolf.background.shown and not wolf.border[1].shown and not wolf.bar.shown and wolf.count.shown)
module.config.cardStyle = 1
module:Refresh()
Click(wolf, "LeftButton")
assert(wolf.attributes.clickbutton == buttons[71])
watchModifier = true
Click(wolf, "LeftButton")
assert(wolf.attributes.clickbutton == QuestLogMicroButton, "modified click could untrack the quest")
watchModifier = false
combat = true
Click(wolf, "LeftButton")
assert(wolf.attributes.clickbutton == nil)
combat = false
Click(reed, "RightButton")
assert(#module.visible == 2 and reed.shown and reed.leave.playing and not reed.mouse)
reed.leave.scripts.OnFinished()
assert(#module.visible == 1 and not reed.shown and not reed.attributes.clickbutton)

local data = P.QuestProgressData
local ambiguous = data.Notice(module.types[41], "Wolf slain: 3/6")
local candidates = data.Quests({ [74] = true })
data.Associate(ambiguous, candidates, {})
assert(ambiguous.questID == nil)
data.Associate(ambiguous, candidates, { [74] = true })
assert(ambiguous.questID == 74, "ignored the matching watch update for a collapsed quest")

objectives[71][1] = { text = "Wolf slain: 6/6", numFulfilled = 6, numRequired = 6, finished = true }
Event("UI_INFO_MESSAGE", 41, "Wolf slain: 6/6")
Event("UI_INFO_MESSAGE", 44, "Wolf (Complete)")
Flush()
assert(#module.visible == 1 and wolf.item.complete and wolf.count.text == "6 / 6" and sound == 11)
now = 14
context.expiry(module)
assert(wolf.shown and wolf.leave.playing and not context.expiry, "expiry must start one fade while the notice stays visible")
Event("UI_INFO_MESSAGE", 41, "Wolf slain: 6/6")
Flush()
assert(wolf.shown and not wolf.fading and not wolf.leave.playing and wolf.alpha == 1)
wolf.leave.scripts.OnFinished()
assert(wolf.shown and #module.visible == 1, "a cancelled fade removed a refreshed notice")
now = 18
context.expiry(module)
wolf.leave.scripts.OnFinished()
assert(not module.host.shown and not context.expiry, "the final fade must release its notice")
Event("UI_INFO_MESSAGE", 41, "Wolf slain: 6/6")
Flush()
module.config.animate = false
module.config.showBar = false
module:Refresh()
assert(not wolf.enter.playing and not wolf.pulse.playing and not wolf.bar.shown)
module.config.clickable = false
module:Refresh()
assert(not wolf.mouse)
now = 22
context.expiry(module)
assert(not module.host.shown and not context.expiry, "expired notice stayed on screen")

Event("UI_INFO_MESSAGE", 43, "A locally formatted objective")
Flush()
assert(module.visible[1].label.text == "A locally formatted objective")
module.config.replaceBlizzard = false
module:Refresh()
assert(native[41] and native[42] and not native[43] and native[44] and #writes == 6)
module.config.replaceBlizzard = true
module:Refresh()
native[42] = true
module:Disable()
assert(native[41] and native[42] and not native[43] and native[44] and #writes == 11 and not module.host.shown)

module.config.clickable = true
module:Enable()
module:Preview()
local preview = module.visible[1]
assert(preview.item.preview and preview.count.text == "4 / 6")
Click(preview, "LeftButton")
assert(not preview.attributes.clickbutton, "the preview opened a real quest panel")
context.previewStep(module)
assert(preview.count.text == "6 / 6" and preview.item.complete)
S.editMode = true
module:Refresh()
assert(native[41] and preview.count.text == "4 / 6" and not preview.mouse)
S.editMode = false
module:HideEditPreview()
assert(not module.host.shown, "the placement preview remained after leaving Edit Mode")
module:Refresh()
assert(not native[41], "leaving Edit Mode did not restore the active filter")
SOUNDKIT.READY_CHECK = 13
local ready = { [71] = false, [72] = true }
C_QuestLog.ReadyForTurnIn = function(id) return ready[id] end
module.config.showReady = true
module.config.showCompleted = false
module:Refresh()
local scanner = assert(context.events.QUEST_LOG_UPDATE)
scanner:Request()
Flush()
assert(not module.host.shown and not context.flush, "already-ready quest fired a notice on enable")
ready[71] = true
scanner:Request()
Flush()
Flush()
assert(#module.visible == 1 and module.visible[1].label.text == "Ready to turn in: Quest 71" and sound == 13)
scanner:Request()
Flush()
assert(not context.flush, "repeated quest log event announced the same ready quest")
module.config.showReady = false
module:Refresh()
assert(not module.host.shown and not context.events.QUEST_LOG_UPDATE)
module:Disable()
print("Suite quest progress notice and native filter lifecycle passed")
