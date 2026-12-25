local root = assert(arg[1])
local installed, notices = {}, {}
local combat, locked, tool, question
local secret, slash = {}, {}
canaccesstable = function(value) return value ~= secret end
local function Noop() end
local function Context()
    local ctx = { events = {}, timers = {} }
    function ctx:Event(event, callback) self.events[event] = callback end
    function ctx:RemoveEvent(event) self.events[event] = nil end
    function ctx:After(_, callback) self.timers[callback] = true end
    function ctx:Cancel(callback) self.timers[callback] = nil end
    function ctx:Coalesce(_, callback)
        return { Request = function() self.job = callback end, Cancel = function() self.job = nil end }
    end
    return ctx
end
local S = { Public = function(value) return value ~= secret end, Finite = function(v) return type(v) == "number" end,
    PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
    Text = function(text) return text end,
    Install = function(key, module)
        module.active, module.context = true, Context()
        installed[key] = module
    end,
    Print = function(text) notices[#notices + 1] = text end,
    AskText = function(_, spec) question = spec end, HideQuestion = Noop,
    -- As SlashCommands.lua: unregistering clears only what that same handler still owns.
    RegisterSlash = function(key, handler) slash[key] = handler end,
    UnregisterSlash = function(key, handler) if slash[key] == handler then slash[key] = nil end end,
    ToolListWindow = { Open = function(_, spec) tool = spec end, Refresh = Noop, Close = Noop },
}
-- The combat and chat lock rules are the core's; the controller above has neither, as in the client.
local NS = dofile(root .. "/tools/tests/suite_test_support.lua").Platform(root, {
    InCombatLockdown = function() return combat end, C_ChatInfo = { InChatMessagingLockdown = function() return locked end } })
local function Load(name)
    assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", name) .. ".lua"))(
        "MSUF_Suite_QualityOfLife", { Suite = S, NS = NS })
end

RANDOM_ROLL_RESULT = "(%3$d-%4$d) %1$s rolls %2$d"
strtrim = function(text) return text:match("^%s*(.-)%s*$") end
GetNormalizedRealmName = function() return "Azeroth" end
NS.Client = { isForever = false }
GetNumGroupMembers = function() return 3 end
IsInRaid = function() return false end
UnitFullName = function(unit)
    if unit == "player" then return "Marco", "" end
    if unit == "party1" then return "Roller", "Azeroth" end
    return "Roller", "Kalimdor"
end
Load("ManualRolls")
local rolls = installed.manualRolls
rolls:Enable()
slash.MSUFSUITEMANUALROLLS("")
local function Ask()
    tool.actions[1].run(rolls)
    question.callback("|Hitem:12|h[Item]|h")
end
locked = true
Ask()
assert(notices[1]:find("cannot start while system chat is restricted", 1, true), "a refused round does not say why")
assert(not rolls.running and not rolls.context.events.CHAT_MSG_SYSTEM and not next(rolls.context.timers),
    "a round started while the client locks chat")
locked = false
Ask()
assert(rolls.running and notices[2]:find("Roll now for", 1, true), "a round did not start after the chat lock")
local function Chat(text) rolls.context.events.CHAT_MSG_SYSTEM(rolls, "CHAT_MSG_SYSTEM", text) end
Chat(secret)
Chat("(1-100) Outside rolls 100")
Chat("(1-100) Roller rolls 100")
Chat("(1-200) Marco rolls 200")
locked = true
Chat("(1-100) Marco rolls 100")
locked = false
assert(#tool.rows(rolls) == 0)
Chat("(1-100) Marco rolls 72")
Chat("(1-100) Roller-Azeroth rolls 46")
Chat("(1-100) |Hplayer:Roller-Kalimdor:1|h[Roller]|h rolls 72")
Chat("(1-100) Roller-Azeroth rolls 99")
local results = tool.rows(rolls)
assert(#results == 3 and results[1].checked and results[2].checked and results[3].value == 46)
tool.actions[2].run(rolls)
assert(not rolls.context.events.CHAT_MSG_SYSTEM and notices[3]:find("Marco, Roller%-Kalimdor"))
rolls:Disable()
assert(slash.MSUFSUITEMANUALROLLS == nil, "switching Manual rolls off left /msufrolls bound")

local labels, entries, objective = {}, { 701, 702 }, { type = "item", finished = false,
    text = "A Cloth: 2/6", numFulfilled = 2, numRequired = 6 }
local itemCounts = { [701] = 2, [702] = 0 }
MERCHANT_ITEMS_PER_PAGE = 1
MerchantFrame = { page = 1, selectedTab = 1, IsShown = function() return true end }
MerchantItem1ItemButton = {}
GetMerchantNumItems = function() return #entries end
GetMerchantItemID = function(index) return entries[index] end
C_Item = { GetItemCount = function(id) return itemCounts[id] end }
C_MerchantFrame = { GetItemInfo = function(index)
    return { name = entries[index] == 702 and "Unrelated" or "A Cloth" }
end }
C_QuestLog = { GetNumQuestLogEntries = function() return 1 end,
    GetInfo = function() return { questID = 20 } end, GetQuestObjectives = function() return { objective } end }
S.QuestObjectiveLabel = function(text) return text:match("^(.-): %d+/%d$") end
S.CreateFontString = function()
    local frame = { SetPoint = Noop, SetTextColor = Noop }
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:SetText(text) self.text = text end
    labels[#labels + 1] = frame
    return frame
end
local paint
S.SetFont, S.RepaintMerchant, S.UnwatchMerchant = Noop, Noop, Noop
S.WatchMerchant = function(_, callback) paint = callback end
Load("MerchantQuestNeeds")
local merchant = installed.merchantQuestNeeds
merchant:Enable()
merchant.context.job(merchant)
assert(S.MerchantQuestNeed(701) == 4 and labels[1].shown and labels[1].text == "! 4")
MerchantFrame.page = 2
paint(merchant)
assert(not labels[1].shown)
MerchantFrame.page = 1
paint(merchant)
-- The player can turn the page or look at the Buyback tab in a fight too.
combat, MerchantFrame.page = true, 2
paint(merchant)
assert(not labels[1].shown, "a page turned in combat kept the mark of the page before")
MerchantFrame.page = 1
paint(merchant)
assert(labels[1].shown and labels[1].text == "! 4", "a page turned back in combat has no mark")
MerchantFrame.selectedTab = 2
paint(merchant)
assert(not labels[1].shown, "the Buyback tab opened in combat kept the mark of the offers")
combat, MerchantFrame.selectedTab = false, 1
entries[2] = 703
merchant.context.job(merchant)
assert(not S.MerchantQuestNeed(701), "duplicate offer names must not identify an item")
entries[2], itemCounts[701] = 702, 1
merchant.context.job(merchant)
assert(not S.MerchantQuestNeed(701), "mismatched quest and bag count must not mark an offer")
merchant.context.events.MERCHANT_CLOSED(merchant)
GetMerchantNumItems = function() error("Blizzard repaints the hidden window on every bag change: a closed merchant is not read") end
paint(merchant)
merchant:Disable()
assert(not labels[1].shown and not merchant.context.events.QUEST_LOG_UPDATE)
print("manual roll rounds and verified merchant quest items passed")
