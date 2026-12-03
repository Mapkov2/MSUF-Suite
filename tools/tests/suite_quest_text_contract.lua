local root = arg and arg[1] or "."
local callbacks = {}

-- The client's securecallfunction reports an error to the error handler and
-- returns nothing; the caller goes on.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end
local listener
local theme = { text = { 0.93, 0.95, 0.97 }, title = { 0.98, 0.91, 0.77 } }
QuestTextContrast = { UseLightText = function() return false end }

hooksecurefunc = function(target, method, callback)
    if type(target) == "string" then
        assert(type(_G[target]) == "function", "hook target missing: " .. target)
        callbacks[target] = method
        return
    end
    assert(type(target[method]) == "function", "object hook target missing: " .. method)
    callbacks[target] = callbacks[target] or {}
    callbacks[target][method] = callback
end
QuestInfo_Display = function() end
QuestFrame_SetTextColor = function() end
QuestFrame_SetTitleTextColor = function() end
QuestFrameGreetingPanel_OnShow = function() end

local locked = false
local deferred = {}
-- Registry.QueueJob runs a job once on the next frame (Core/Registry.lua),
-- or after combat when the frame's flush finds combat.
local queuedJobs = {}
local registryHeld = {}
local function QueueJob(job)
    if locked then
        registryHeld[#registryHeld + 1] = job
        return
    end
    for _, pending in ipairs(queuedJobs) do if pending == job then return end end
    queuedJobs[#queuedJobs + 1] = job
end
-- C_Timer.After(0, callback) also runs on the next frame, once per call.
C_Timer = { After = function(delay, callback)
    assert(delay == 0, "quest text settles on the next frame")
    queuedJobs[#queuedJobs + 1] = callback
end }
local function NextFrame()
    local jobs = queuedJobs
    queuedJobs = {}
    for _, job in ipairs(jobs) do job() end
end
local NS = {
    Safety = assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", {}),
    IsCombatLocked = function() return locked end,
    CombatGate = { RunOrDefer = function(key, callback)
        if not locked then
            callback()
            return true
        end
        deferred[key] = callback
        return false, "combat"
    end },
    Theme = { GetColor = function(role)
        local color = assert(theme[role], role)
        return color[1], color[2], color[3], 1
    end },
    Registry = { AddListener = function(_, callback) listener = callback end, QueueJob = QueueJob },
}

local function Frame(parent)
    return { GetParent = function() return parent end }
end

local function Text(parent, r, g, b, a)
    local region = { parent = parent, color = { r, g, b, a or 1 } }
    function region:GetParent() return self.parent end
    function region:GetTextColor() return unpack(self.color) end
    function region:SetTextColor(red, green, blue, alpha)
        self.color = { red, green, blue, alpha or 1 }
    end
    function region:SetFixedColor(value) self.fixedColor = value end
    return region
end

local map = Frame()
local quest = Frame()
local other = Frame()
local gossip = Frame()
gossip.fontStrings = {}
function gossip:RegisterFontString(region)
    self.fontStrings[region] = true
    if callbacks[self] then callbacks[self].RegisterFontString(self, region) end
end
function gossip:UpdateTheme()
    for region in pairs(self.fontStrings) do
        region:SetFixedColor(false)
        region:SetTextColor(0.21, 0.17, 0.11)
    end
    if callbacks[self] then callbacks[self].UpdateTheme(self) end
end
GossipFrame = gossip
local details = Frame(map)
local objectiveFrame = Frame(details)
QuestInfoTitleHeader = Text(details, 0.33, 0.21, 0.10)
QuestInfoDescriptionText = Text(details, 0.36, 0.22, 0.11, 0.8)
QuestInfoObjectivesFrame = { Objectives = { Text(objectiveFrame, 0.34, 0.24, 0.12) } }
-- Blizzard_UIPanels_Game loads at startup on every client, so the reward and
-- seal frames always exist; the adapter reads them without a check.
QuestInfoRewardsFrame = { XPFrame = {} }
QuestInfoSealFrame = {}
QuestInfoRewardText = Text(other, 0.24, 0.22, 0.16)
local greeting = Text(quest, 0.25, 0.20, 0.10)
local greetingButtonText = Text(Frame(quest), 0.29, 0.24, 0.17)
QuestFrameGreetingPanel = { titleButtonPool = {
    EnumerateActive = function()
        local shown = false
        return function()
            if shown then return nil end
            shown = true
            return { GetFontString = function() return greetingButtonText end }
        end
    end,
} }
-- QuestFrame.xml binds the panel's OnShow as function=..., so only a script
-- hook on the panel sees it open.
function QuestFrameGreetingPanel:HookScript(script, callback)
    self.scriptHooks = self.scriptHooks or {}
    self.scriptHooks[script] = callback
end

local selectionEnabled = false
NS.QuestWindow = { Activate = function() end, Deactivate = function() end }
NS.QuestRewardSelection = {
    Enable = function() selectionEnabled = true end,
    Disable = function() selectionEnabled = false end,
}
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/QuestText.lua"))("MSUF_Suite_Skin", NS)
assert(NS.QuestText.Activate(map, "map"))
assert(callbacks.QuestInfo_Display, "native quest display hook missing")
assert(QuestInfoTitleHeader.color[1] == theme.title[1], "title stays dark")
assert(QuestInfoDescriptionText.color[1] == theme.text[1], "body stays dark")
assert(QuestInfoDescriptionText.color[4] == 0.8, "native text alpha changed")
assert(QuestInfoObjectivesFrame.Objectives[1].color[1] == theme.text[1], "objective stays dark")
assert(QuestInfoRewardText.color[1] == 0.24, "unskinned quest changed")

QuestInfoObjectivesText = Text(details, 0.37, 0.23, 0.12)
callbacks.QuestInfo_Display()
-- The hook runs inside Blizzard's page build: it only requests the paint.
assert(QuestInfoObjectivesText.color[1] == 0.37, "QuestInfo_Display hook wrote during the native build")
NextFrame()
assert(QuestInfoObjectivesText.color[1] == theme.text[1], "shared objective text stayed dark")
QuestInfoObjectivesText.parent = other
callbacks.QuestInfo_Display()
NextFrame()
assert(QuestInfoObjectivesText.color[1] == 0.37,
    "shared text stayed light after moving to unskinned parchment")

QuestInfoDescriptionText:SetTextColor(0.18, 0.17, 0.16, 0.8)
callbacks.QuestInfo_Display()
NextFrame()
assert(QuestInfoDescriptionText.color[1] == theme.text[1], "native quest refresh was not repaired")
theme.text = { 0.84, 0.86, 0.88 }
listener(nil, "theme", "look")
NextFrame()
assert(QuestInfoDescriptionText.color[1] == 0.84, "theme change did not refresh quest text")

NS.QuestText.Activate(quest, "quest")
assert(greetingButtonText.color[1] == 0.84, "existing NPC quest list stayed dark")
assert(greetingButtonText.fixedColor == true, "dark-skin quest title color must stay fixed")
greeting:SetTextColor(0.28, 0.25, 0.19)
callbacks.QuestFrame_SetTextColor(greeting)
assert(greeting.color[1] == 0.28, "QuestFrame_SetTextColor hook wrote inside the panel's OnShow")
NextFrame()
assert(greeting.color[1] == 0.84, "NPC greeting stayed dark")
callbacks.QuestFrame_SetTitleTextColor(greeting)
NextFrame()
assert(greeting.color[1] == theme.title[1], "NPC greeting title stayed dark")
greetingButtonText:SetTextColor(0.32, 0.26, 0.19)
local greetingShown = QuestFrameGreetingPanel.scriptHooks and QuestFrameGreetingPanel.scriptHooks.OnShow
assert(greetingShown, "opening the NPC greeting is not observed on the panel")
greetingShown(QuestFrameGreetingPanel)
NextFrame()
assert(greetingButtonText.color[1] == 0.84, "the NPC quest list shown on opening stayed dark")
greetingButtonText:SetTextColor(0.31, 0.25, 0.18)
callbacks.QuestFrameGreetingPanel_OnShow()
NextFrame()
assert(greetingButtonText.color[1] == 0.84, "refreshed NPC quest list stayed dark")

-- The hooks run inside Blizzard's display calls: a raising paint is
-- reported and Blizzard's display goes on.
local raisingText = Text(details, 0.3, 0.2, 0.1)
function raisingText:SetTextColor() error("contract: quest text raised") end
QuestInfoTimerText = raisingText
local before = #reported
assert(pcall(callbacks.QuestInfo_Display) and #reported == before,
    "a quest text paint ran inside QuestInfo_Display")
assert(pcall(NextFrame) and #reported == before + 1,
    "a raising quest text paint escaped its next-frame settlement")
QuestInfoTimerText = nil

-- A color Blizzard paints close to ours is Blizzard's own: it is neither
-- mistaken for our paint nor overwritten on restore.
QuestInfoGroupSize = Text(details, 0.30, 0.20, 0.10)
callbacks.QuestInfo_Display()
NextFrame()
assert(QuestInfoGroupSize.color[1] == 0.84, "group size text stays dark")
QuestInfoGroupSize:SetTextColor(0.85, 0.87, 0.89)

NS.QuestText.Deactivate(map, "map")
assert(QuestInfoGroupSize.color[1] == 0.85 and QuestInfoGroupSize.color[3] == 0.89,
    "restore overwrote a text color Blizzard painted close to ours")
assert(QuestInfoTitleHeader.color[1] == 0.33, "title was not restored")
assert(QuestInfoDescriptionText.color[1] == 0.18, "latest native body color was not restored")
assert(greeting.color[1] == theme.title[1], "other active quest root was restored")
NS.QuestText.Deactivate(quest, "quest")
assert(greeting.color[1] == 0.28, "NPC greeting was not restored")
assert(greetingButtonText.color[1] == 0.31, "NPC quest list was not restored")
assert(greetingButtonText.fixedColor == false, "native quest-title color mode was not restored")

local gossipGreeting = Text(Frame(gossip), 0.26, 0.20, 0.12)
local gossipOption = Text(Frame(gossip), 0.29, 0.22, 0.14)
gossip:RegisterFontString(gossipGreeting)
gossip:RegisterFontString(gossipOption)
assert(NS.QuestText.Activate(gossip, "gossip"))
assert(gossipGreeting.color[1] == 0.84, "existing gossip greeting stayed dark")
assert(gossipOption.color[1] == 0.84, "existing gossip option stayed dark")
assert(gossipOption.fixedColor == true, "gossip quest text must keep its dark-skin color")
gossip:UpdateTheme()
assert(gossipGreeting.color[1] == 0.84, "gossip theme refresh darkened greeting")
assert(gossipOption.color[1] == 0.84, "gossip theme refresh darkened option")
local newOption = Text(Frame(gossip), 0.30, 0.23, 0.15)
gossip:RegisterFontString(newOption)
assert(newOption.color[1] == 0.84, "new ScrollBox option stayed dark")
local raisingOption = Text(Frame(gossip), 0.30, 0.23, 0.15)
function raisingOption:SetTextColor() error("contract: gossip option raised") end
local reportedBefore = #reported
assert(pcall(callbacks[gossip].RegisterFontString, gossip, raisingOption) and #reported == reportedBefore + 1,
    "a raising gossip paint escaped into RegisterFontString")
gossip.fontStrings[raisingOption] = nil
NS.QuestText.Deactivate(gossip, "gossip")
assert(gossipGreeting.color[1] == 0.21, "native greeting color was not restored")
assert(gossipOption.color[1] == 0.21, "native option color was not restored")
assert(gossipOption.fixedColor == false, "native gossip color mode was not restored")
assert(newOption.color[1] == 0.30, "new option color was not restored")

-- Blizzard displays quest text in combat too (world map details, the quest
-- popup) and repaints it parchment-dark each time: the colours are paint and
-- follow at once. A region of a protected frame waits for one repaint after
-- combat.
assert(NS.QuestText.Activate(map, "map"))
locked = true
QuestInfoDescriptionText:SetTextColor(0.19, 0.16, 0.12, 0.8)
QuestInfoObjectivesFrame.Objectives[1]:SetTextColor(0.20, 0.17, 0.13)
local guarded = Text(details, 0.22, 0.18, 0.12)
function guarded:IsProtected() return true, false end
QuestInfoTimerText = guarded
callbacks.QuestInfo_Display()
assert(QuestInfoDescriptionText.color[1] == 0.19, "quest text was painted inside the native build in combat")
-- The settlement is the next frame, not the end of combat.
NextFrame()
assert(QuestInfoDescriptionText.color[1] == theme.text[1], "quest text shown in combat stayed dark")
assert(QuestInfoObjectivesFrame.Objectives[1].color[1] == theme.text[1], "an objective shown in combat stayed dark")
assert(guarded.color[1] == 0.22 and deferred["quest-text:repaint"],
    "a protected quest region was painted in combat or got no repaint after it")
gossip:UpdateTheme()
locked = false
deferred["quest-text:repaint"]()
assert(guarded.color[1] == theme.text[1], "the repaint after combat skipped the protected region")
QuestInfoTimerText = nil
NS.QuestText.Deactivate(map, "map")

-- Exercise the actual quest-window adapter path so a future root-list change
-- cannot silently leave GossipFrame unregistered again.
QuestFrame = quest
quest.TitleContainer = Frame(quest)
quest.TitleContainer.TitleText = Text(quest.TitleContainer, 0.93, 0.72, 0.10)
QuestLogPopupDetailFrame = Frame()
QuestFrameRewardPanel = { MaterialTopLeft = {} }
-- The real owner registry (AdapterKit.NewOwners) over this test's NS.
local kitScope = setmetatable({}, { __index = NS })
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterKit.lua"))("MSUF_Suite_Skin", kitScope)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/AdapterTextColors.lua"))("MSUF_Suite_Skin", kitScope)
NS.AdapterKit = {
    Isolate = function(callback, ...) return true, callback(...) end,
    Fade = function(_, region) return region ~= nil end,
    Path = function() return nil end,
    WeakSet = function() return setmetatable({}, { __mode = "k" }) end,
    CancelDeferred = function() end,
    NewOwners = kitScope.AdapterKit.NewOwners,
    ParentIs = kitScope.AdapterKit.ParentIs,
    SurfaceSpec = kitScope.AdapterKit.SurfaceSpec,
    HidePortraitBezels = kitScope.AdapterKit.HidePortraitBezels,
}
NS.GenericWindows = { IsCategoryEnabled = function(category) return category == "quest" end }
NS.Client = { IsAddOnLoaded = function(addon) return addon == "Blizzard_UIPanels_Game" end }
NS.ControlSkin = { DisableOwner = function() end }
NS.IconSkin = { DisableOwner = function() end }
NS.WindowActionSkin = { DisableOwner = function() end }
NS.Cosmetics = { RestoreOwner = function() end }
for _, file in ipairs({ "DeepWindows", "DeepWindowsProfessions" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/" .. file .. ".lua"))("MSUF_Suite_Skin", NS)
end
assert(NS.DeepWindows.Apply("quest-test"))
assert(selectionEnabled, "enabling the NPC quest skin did not activate reward selection")
assert(quest.TitleContainer.TitleText.color[1] == theme.title[1], "NPC name missed the active title color")
assert(gossipGreeting.color[1] == 0.84, "quest adapter did not activate GossipFrame text")
assert(NS.DeepWindows.Disable("quest-test"))
assert(not selectionEnabled, "disabling the NPC quest skin kept reward selection active")
assert(quest.TitleContainer.TitleText.color[2] == 0.72, "disabling the quest skin lost the NPC name color")
assert(gossipGreeting.color[1] == 0.21, "quest adapter did not restore GossipFrame text")
local parentQueries = 0
local getParent = QuestInfoDescriptionText.GetParent
function QuestInfoDescriptionText:GetParent()
    parentQueries = parentQueries + 1
    return getParent(self)
end
for _ = 1, 100 do callbacks.QuestInfo_Display() end
assert(parentQueries == 0, "disabled quest skin inspected native widget parents")
print("suite quest text contract: OK")
