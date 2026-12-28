-- Retail 12.2.0.71509, Gethe/wow-ui-source f12160a6.
-- Blizzard_APIDocumentationGenerated/{Bank,TradeSkillUITypes}Documentation.lua,
-- Blizzard_ChatFrameBase/Shared/ChatFrameFilters.lua.
local root = assert(arg[1])
local locked, secret = false, {}
local S = {
    Public = function(v) return v ~= secret end,
    PublicText = function(v) if type(v) == "string" then return v end end,
    Finite = function(v) return type(v) == "number" and v == v end,
}
local NS = { Client = {}, InCombat = function() return locked end }
local P = { NS = NS, Suite = S, Chat = {}, ItemLoads = { New = function() return {} end, Reset = function() end } }
local function Load(name, target)
    assert(loadfile(root .. "/MSUF_Suite_" .. name .. ".lua"))("Suite", target or P)
end

local filter, instance
function IsInInstance() return true, instance end
ChatFrameUtil = {
    AddMessageEventFilter = function(name, f) assert(name == "CHAT_MSG_LOOT"); filter = f end,
    RemoveMessageEventFilter = function(_, f) assert(f == filter); filter = nil end,
}
LOOT_ROLL_NEED, LOOT_ROLL_WON = "%1$s rolls Need on %2$s.", "%s won %s."
LOOT_ROLL_STARTED = "Roll on %s."
Load("Chat/Notices")
local config = {rollResults = true, rollDrops = true}
P.Chat.ChatNotices(config)
assert(not filter(nil,nil,"Test rolls Need on Gem."))
instance = "party"
assert(filter(nil,nil,"Test rolls Need on Gem."))
assert(not filter(nil,nil,"Test won Gem.") and not filter(nil,nil,secret))
assert(not filter(nil,nil,"Roll on Gem."))
config.rollDrops = false
assert(filter(nil,nil,"Roll on Gem.") and not filter(nil,nil,"You receive loot."))
P.Chat.ChatNotices(nil)
assert(not filter)

Load("Bags/GridHold")
local function Cell(key, column)
    return {group = {key = 1}, row = {item = {key = key, itemID = key, link = tostring(key)}}, line = 1, column = column}
end
local model = {layout = {Cell(11,1),Cell(12,2),Cell(13,3)}, lineCount = 1}
P.HoldGrid(model, 3, false)
model.layout = {Cell(11,1),Cell(13,2)}
P.HoldGrid(model, 3, false)
assert(model.layout[2].column == 3, "removal must leave a hole")
model.layout = {Cell(11,1),Cell(14,2),Cell(13,3)}
P.HoldGrid(model, 3, false)
assert(model.layout[2].column == 2, "new item must repack")

local events, money, transfer = {}, 120000, 0
local module = { config = {balanceGold=true, keepGold=10}, pending={}, context={
    Event = function(_, key, fn) events[key] = fn end,
    RemoveEvent = function(_, key) events[key] = nil end,
} }
P.BagsModule = module
Enum = { BankType = {Account = 2}, TradeskillRelativeDifficulty = {Optimal=0, Medium=1, Trivial=3} }
C_Bank = { CanWithdrawMoney=function() return true end, CanDepositMoney=function() return true end,
    FetchDepositedMoney=function() return 5000 end,
    DepositMoney=function(_, n) transfer=n end, WithdrawMoney=function(_, n) transfer=-n end }
function GetMoney() return money end
Load("Bags/BankItemLevel")
module:ApplyBankLevels()
assert(transfer == 0, "config refresh must not transfer funds")
events.BANKFRAME_OPENED(module)
assert(transfer == 20000)
money = 30000
events.BANKFRAME_OPENED(module)
assert(transfer == -5000, "withdrawal must be capped by bank balance")
locked, transfer = true, 0
events.BANKFRAME_OPENED(module)
assert(transfer == 0)
locked, money = false, secret
events.BANKFRAME_OPENED(module)
assert(transfer == 0)
module.config.balanceGold = false
module:ApplyBankLevels()
assert(not events.BANKFRAME_OPENED)

Load("Skin/Adapters/SkillRanks", NS)
local chance = NS.ProfessionTools.Chance
local info = {skillLineAbilityID=60410, numSkillUps=1, relativeDifficulty=1, canSkillUp=true}
local profession = {skillLevel=80,maxSkillLevel=100}
assert(chance(info, profession)==50)
info.skillLineAbilityID=999999
assert(not chance(info, profession))
info.relativeDifficulty=0
assert(chance(info, profession)==100)
profession.skillLevel=100
assert(not chance(info, profession))
-- Exercise the real profession UI callbacks with two recipes. No prices or
-- recipes should be read until a user opens the browser or the profit tab.
local buttons, labels, frames = {}, {}, {}
local function Noop() end
local function Widget()
    local w = {shown=true, events={}}
    function w:RegisterEvent(event) self.events[event]=true end
    function w:UnregisterEvent(event) self.events[event]=nil end
    function w:SetTextColor(...) self.color={...} end
    function w:SetScript(key, fn) self[key]=fn end
    function w:SetText(value) self.value=value end
    function w:IsShown() return self.shown end
    function w:IsVisible() return self.shown end
    function w:SetShown(on) self.shown=on end
    function w:Show() self.shown=true end
    function w:Hide() self.shown=false; if self.OnHide then self:OnHide() end end
    for _, key in ipairs({"SetPoint","SetWidth","SetHeight","ClearAllPoints","SetSize","SetColorTexture","SetTexture",
        "SetAllPoints","SetFrameStrata","EnableMouse","EnableMouseWheel","SetClampedToScreen",
        "SetEnabled","SetAlpha","SetWordWrap","SetTexCoord","SetJustifyH"}) do w[key]=Noop end
    return w
end
S.CreateFrame = function(kind)
    local f = Widget()
    frames[#frames+1]=f
    if kind=="Button" then buttons[#buttons+1]=f end
    return f
end
local platform = {AppearancePrimitives={}}
local secretReader = issecretvalue
issecretvalue = function(value) return value == secret end
MSUF_NS = { Client = { Flavor = "Mainline" } }
assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))("MSUF_Suite", platform)
assert(loadfile(root .. "/MSUF_Suite/Appearance/Safety.lua"))("MSUF_Suite", platform)
issecretvalue = secretReader
S.PrepareIconTexture = platform.PrepareIconTexture
S.CreateTexture, S.SetFont = Widget, Noop
S.CreateFontString = function()
    local label=Widget()
    labels[#labels+1]=label
    return label
end
S.Text=function(value) return value end
NS.SuiteCore=function() return {Suite=S,Safety=platform.Safety,InCombat=NS.InCombat} end
NS.IsCombatLocked=NS.InCombat
NS.Safety = platform.AppearancePrimitives.Safety
NS.Safety.Dispatch = function(fn,...) return fn(...) end
local priceCount, scans, selection = 0,0,nil
Enum.ItemBind = {OnEquip=2,OnUse=3}
ITEM_QUALITY_COLORS={[3]={r=0,g=.5,b=1}}
C_Item={GetItemInfo=function() return "item",nil,3,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,2 end}
C_CurrencyInfo={GetCoinTextureString=function(n) return tostring(n) end}
C_TradeSkillUI={
    IsTradeSkillLinked=Noop,IsTradeSkillGuild=Noop,
    GetAllRecipeIDs=function() scans=scans+1; return {1,2} end,
    IsRecipeInSkillLine=function(id,line) return line==10 end,
    GetRecipeInfo=function(id) return {recipeID=id, learned=true,name="Recipe "..id,icon=12,canSkillUp=false} end,
    GetRecipeSchematic=function(id)
        return {outputItemID=100,quantityMin=2,reagentSlotSchematics={
            {required=true,quantityRequired=3,reagents={{itemID=id+10}}},
            {required=false,quantityRequired=1,reagents={{itemID=88}}}}}
    end,
}
function GetProfessions() return 1, nil, nil, 2 end
function GetProfessionInfo(index) return "Name",12,nil,nil,nil,nil,index end
GameTooltip={IsOwned=function() return false end}
local window=Widget()
function window:GetProfessionInfo() return {professionID=10} end
window.CraftingPage={SelectRecipe=function(_,data) selection=data.recipeID end}
Load("Skin/Adapters/RecipeBrowser",NS)
do
    local create, addons, loads = S.CreateFrame, C_AddOns, 0
    S.CreateFrame = nil
    C_AddOns = { LoadAddOn = function(name)
        assert(name == "MSUF_Suite_Modules")
        loads = loads + 1
        if loads == 2 then S.CreateFrame = create end
    end }
    NS.ProfessionTools.Attach(window)
    assert(not S.CreateFrame and loads == 1, "disabled runtime")
    NS.ProfessionTools.Attach(window)
    assert(S.CreateFrame and loads == 2, "cold profession tools")
    C_AddOns = addons
end
NS.ProfessionTools.Attach(window)
NS.ProfessionTools.Attach(window)
assert(scans==0 and #buttons==3, "skin refresh should not rescan or duplicate tabs")
local function Click(label)
    for _, button in ipairs(buttons) do
        if button.text and button.text.value==label then button:OnClick(); return end
    end
    error(label)
end
Click("Recipes")
assert(scans==1 and priceCount==0)
Click("Profitable recipes")
assert(scans==1, "an unavailable provider must not trigger a scan")
Auctionator={API={v1={GetAuctionPriceByItemID=function(_,id)
    priceCount=priceCount+1
    return ({[100]=1000,[11]=100})[id]
end}}}
Click("Profitable recipes")
assert(priceCount==3 and scans==2, "one lookup per unique item")
local visible, pick=0,nil
for _, button in ipairs(buttons) do
    if button.recipe then
        visible=visible+1
        assert(button.recipe.id==1 and button.recipe.margin==1600, "required cost, minimum output and fee")
        pick=button
    end
end
pick:OnClick()
assert(selection==1 and visible==1, "missing cost must not produce a profitable recipe")
-- A cold item cache: GetItemInfo answers nothing and requests the item, GET_ITEM_INFO_RECEIVED names it later.
do
    local trade = C_TradeSkillUI
    local inLine, schematic = trade.IsRecipeInSkillLine, trade.GetRecipeSchematic
    local itemInfo, price = C_Item.GetItemInfo, Auctionator.API.v1.GetAuctionPriceByItemID
    local cold, timers = {[101]=true,[102]=true,[121]=true}, {}
    C_Timer={After=function(_,fn) timers[#timers+1]=fn end}
    local function Flush()
        for _=1,20 do
            if not timers[1] then return end
            table.remove(timers,1)()
        end
        error("the recipe scan never ends")
    end
    local function Loaded(item, success)
        if success then cold[item]=nil end
        for _, frame in ipairs(frames) do
            if frame.events.GET_ITEM_INFO_RECEIVED then frame:OnEvent("GET_ITEM_INFO_RECEIVED", item, success) end
        end
    end
    local function Rows()
        local rows, count = {}, 0
        for _, button in ipairs(buttons) do
            if button.shown and button.recipe then rows[button.recipe.id], count = button, count+1 end
        end
        return rows, count
    end
    -- Two batches; recipe 4 makes a bound item.
    C_TradeSkillUI.GetAllRecipeIDs=function()
        local ids={}
        for id=1,21 do ids[id]=id end
        return ids
    end
    C_TradeSkillUI.IsRecipeInSkillLine=function(id) return id<=4 or id==21 end
    C_TradeSkillUI.GetRecipeSchematic=function(id)
        return {outputItemID=100+id,quantityMin=1,reagentSlotSchematics={{required=true,quantityRequired=1,reagents={{itemID=11}}}}}
    end
    local asked = 0
    C_Item.GetItemInfo=function(id)
        asked = asked+1
        if not cold[id] then return "item",nil,3,nil,nil,nil,nil,nil,nil,nil,nil,nil,nil,id==104 and 1 or 2 end
    end
    priceCount, Auctionator.API.v1.GetAuctionPriceByItemID = 0, function(_,id)
        priceCount=priceCount+1
        return id==11 and 100 or 1000
    end
    Click("Profitable recipes")
    Loaded(101, true) -- between the two batches
    Loaded(102, false)
    Flush()
    local rows, count = Rows()
    assert(count==2 and rows[1] and rows[3], "a recipe whose item loaded during the scan is missing")
    Loaded(121, true) -- after the scan
    Loaded(121, true)
    Flush()
    rows, count = Rows()
    assert(count==3 and rows[21], "a recipe whose item loaded after the scan is missing")
    assert(priceCount==4, "a late recipe asked for prices the scan already had")
    local create, lockdown, gateFrame = CreateFrame, InCombatLockdown, Widget()
    CreateFrame, InCombatLockdown = function() return gateFrame end, NS.InCombat
    assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", NS)
    CreateFrame = create
    local function Fire(event)
        if gateFrame.events[event] then gateFrame:OnEvent(event) end
    end
    local function CombatLoad()
        cold[121] = true
        Click("Profitable recipes")
        Flush()
        locked = true
        Loaded(121, true)
        Loaded(121, true)
        Flush()
        rows, count = Rows()
        assert(count==2 and rows[1] and rows[3], "a late item in combat changed the list")
    end
    CombatLoad()
    local before = priceCount
    locked = false
    Fire("PLAYER_REGEN_ENABLED")
    NS.ProfessionTools.Attach(window)
    Flush()
    rows, count = Rows()
    assert(count==3 and rows[21] and priceCount==before+1, "combat lost the last recipe or restarted the scan")
    -- A new fight can interrupt the gate before the player's combat flag settles.
    local settle
    C_Timer.NewTimer = function(_, fn)
        settle = fn
        return {Cancel=function() settle=nil end}
    end
    CombatLoad()
    Loaded(102, true)
    assert(NS.CombatGate.GetPendingCount()==1, "item burst queued multiple continuations")
    Fire("PLAYER_REGEN_ENABLED")
    assert(settle and select(2, Rows())==2)
    Fire("PLAYER_REGEN_DISABLED")
    assert(not settle and select(2, Rows())==2)
    locked = false
    Fire("PLAYER_REGEN_ENABLED")
    Fire("PLAYER_REGEN_ENABLED")
    Flush()
    rows, count = Rows()
    assert(count==4 and rows[2] and rows[21] and NS.CombatGate.GetPendingCount()==0, "combat replay lost or duplicated recipes")
    cold[102] = true
    CombatLoad()
    locked, cold[121] = false, true
    Click("Profitable recipes")
    assert(NS.CombatGate.GetPendingCount()==0, "new scan kept an old continuation")
    Fire("PLAYER_REGEN_ENABLED")
    Flush()
    assert(select(2, Rows())==2, "old scan changed the new results")
    CombatLoad()
    NS.ProfessionTools.Hide()
    assert(NS.CombatGate.GetPendingCount()==0, "closed list kept the pending scan")
    locked = false
    Fire("PLAYER_REGEN_ENABLED")
    Flush()
    assert(select(2, Rows())==0, "combat replay filled a closed list")
    NS.ProfessionTools.Attach(window)
    InCombatLockdown = lockdown
    -- Closing drops the wait and the scan under way.
    cold[121]=true
    Click("Profitable recipes")
    NS.ProfessionTools.Hide()
    for _, frame in ipairs(frames) do assert(not next(frame.events), "the closed list still waits for items") end
    Loaded(121, true)
    Flush()
    assert(select(2, Rows())==0, "a closed list was filled")
    -- The plain list shows a name at once and colors it when its item arrives.
    cold[101]=true
    Click("Recipes")
    Flush()
    rows, count = Rows()
    assert(count==5 and rows[1].name.color[1]==1 and rows[3].name.color[1]==0, "the recipe list lost a name or its color")
    Loaded(101, true)
    assert(rows[1].name.color[1]==0 and rows[1].name.color[3]==1, "a late item left its recipe name white")
    asked = 0
    Loaded(102, false)
    assert(rows[2] and asked==0 and not timers[1], "a failed item was requested again")
    trade.IsRecipeInSkillLine, trade.GetRecipeSchematic = inLine, schematic
    C_Item.GetItemInfo, Auctionator.API.v1.GetAuctionPriceByItemID = itemInfo, price
end
NS.ProfessionTools.Hide()

-- A skill gain while the list is open reads its estimates again, on the same page; a refresh without one does not.
local level, cap = 80, 100
function window:GetProfessionInfo() return {professionID=10,skillLevel=level,maxSkillLevel=cap} end
C_TradeSkillUI.GetRecipeInfo=function(id)
    return {recipeID=id,learned=true,name="Recipe "..id,icon=12,canSkillUp=level<cap,numSkillUps=1,skillLineAbilityID=60410,relativeDifficulty=1}
end
C_Timer={After=function(_,fn) fn() end}
local many = {}
for i=1,40 do many[i]=i end
C_TradeSkillUI.GetAllRecipeIDs=function() scans=scans+1; return many end
NS.ProfessionTools.Attach(window)
Click("Recipes")
Click(">")
local function Shown(expected, chance)
    local page
    for _, label in ipairs(labels) do page = page or type(label.value)=="string" and label.value:match("^(%d+) / %d+$") end
    assert(page=="2" and scans==expected, "skill "..level..": page "..tostring(page)..", scan "..scans)
    for _, button in ipairs(buttons) do
        if button.recipe then assert(button.chance.value==chance, "skill "..level.." still shows "..button.chance.value) end
    end
end
local first = scans
Shown(first, "~50%")
NS.ProfessionTools.Attach(window)
Shown(first, "~50%")
level = 81
NS.ProfessionTools.Attach(window)
Shown(first+1, "~48%")
NS.ProfessionTools.Attach(window)
level = 100
NS.ProfessionTools.Attach(window)
Shown(first+2, "")
-- Two skill changes before the first delayed batch finishes keep the user's page.
local queue = {}
C_Timer.After = function(_, fn) queue[#queue + 1] = fn end
level = 80
NS.ProfessionTools.Attach(window)
level = 81
NS.ProfessionTools.Attach(window)
assert(#queue == 2, "two consecutive skill updates did not queue two batches")
for _, fn in ipairs(queue) do fn() end
Shown(first+4, "~48%")
C_Timer.After = function(_, fn) fn() end
NS.ProfessionTools.Hide()
-- Reuse one visible button under a stationary pointer, including a late profit sort.
do
    local saved, tip = GameTooltip, { lines = {}, writes = 0 }
    GameTooltip = tip
    -- The ordinary tooltip clears displayed lines separately from its saved item query.
    function tip:ClearLines() self.lines, self.item = {}, nil end
    function tip:ClearHandlerInfo() self.info = nil end
    function tip:IsForbidden() return self.forbidden == true end
    function tip:SetOwner(owner)
        if self.owner ~= owner then self:ClearLines() end
        self.owner = owner
    end
    function tip:IsOwned(owner) return self.opaqueOwner and secret or self.owner == owner end
    function tip:GetOwner()
        if self.secretOwner then return secret end
        return self.owner
    end
    function tip:IsShown() return self.opaqueShown and secret or self.shown end
    function tip:SetItemByID(id)
        self.writes = self.writes + 1
        if id==self.rejected then self:Hide() return false end
        self.info = { item = id, dataInstanceID = 80000 + self.writes }
        self.lines, self.item, self.shown = {}, id, true
        return true
    end
    function tip:SetText(value) self.item = value end
    function tip:AddLine(line) self.lines[#self.lines + 1] = line end
    function tip:Show() self.shown = true end
    function tip:Hide()
        self.shown, self.owner = false, nil
        self:ClearHandlerInfo()
        if self.takeover then
            self:SetOwner(self.takeover)
            self.takeover = nil
            if not self.delayShow then self:SetItemByID(7000) end
        end
    end
    function tip:OnEvent(event, id)
        if event == "TOOLTIP_DATA_UPDATE" and (not id or self.info and self.info.dataInstanceID == id) then
            self.shouldRefreshData = true
        end
    end
    function tip:OnUpdate()
        if not self.shown or not self.shouldRefreshData then return end
        self.shouldRefreshData = false
        if self.info then
            self:ClearLines()
            self.item = self.info.item
        end
    end
    local trade, priceAPI = C_TradeSkillUI, Auctionator.API.v1
    local ids, info, schematic = trade.GetAllRecipeIDs, trade.GetRecipeInfo, trade.GetRecipeSchematic
    local item, price = C_Item.GetItemInfo, priceAPI.GetAuctionPriceByItemID
    local cold, shared, noItem = false, false, false
    trade.GetAllRecipeIDs = function() return {11,10,9,8,7,6,5,4,3,2,1} end
    trade.GetRecipeInfo = function(id)
        return {recipeID=id, learned=true, name=("Potion %02d"):format(id), icon=3000+id, canSkillUp=true,
            numSkillUps=1, skillLineAbilityID=60410, relativeDifficulty=id==1 and 0 or 1}
    end
    trade.GetRecipeSchematic = function(id)
        local output = shared and 5001 or 5000+id
        if noItem and id==11 then output=nil end
        return {outputItemID=output, quantityMin=1,
            reagentSlotSchematics={{required=true, quantityRequired=id, reagents={{itemID=19}}}}}
    end
    C_Item.GetItemInfo = function(id) if not cold or id~=5001 then return item(id) end end
    priceAPI.GetAuctionPriceByItemID = function(_,id) return id==19 and 10 or 1000 end
    level = 80
    NS.ProfessionTools.Attach(window)
    Click("Recipes")
    local panel
    for _, frame in ipairs(frames) do if frame.OnMouseWheel then panel=frame end end
    local row, second = panel.rows[1], panel.rows[2]
    local function CheckTip(output, chance, profit)
        assert(tip.shown and tip.owner==row and tip.item==output, "visible recipe row retained the previous tooltip")
        assert(#tip.lines==(profit and 2 or 1) and tip.lines[1]=="Estimated skill-up chance  ~"..chance.."%",
            "stale or duplicate recipe chance")
        if profit then assert(tip.lines[2]=="Estimated profit  "..profit, "stale recipe profit") end
    end
    second:OnEnter()
    panel:OnMouseWheel(-1)
    assert(not second.recipe and not second.shown and not tip.shown, "empty recipe slot retained its tooltip")
    panel:OnMouseWheel(1)
    row:OnEnter()
    CheckTip(5001, 100)
    panel:OnMouseWheel(-1)
    assert(row.recipe.id==11 and row.name.value=="Potion 11" and row.shown)
    CheckTip(5011, 50)
    local writes = tip.writes
    panel:OnMouseWheel(-1)
    assert(tip.writes==writes, "clamping a page rebuilt an unchanged tooltip")
    local foreign = {}
    tip:SetOwner(foreign)
    tip:SetItemByID(7000)
    panel:OnMouseWheel(1)
    assert(tip.owner==foreign and tip.item==7000 and tip.shown, "scroll stole a foreign tooltip")
    for _, key in ipairs({"opaqueOwner","opaqueShown","hidden"}) do
        row:OnEnter()
        if key=="hidden" then tip.shown=false else tip[key]=true end
        writes = tip.writes
        panel:OnMouseWheel(-1)
        assert(tip.writes==writes and tip.owner==row and tip.shown==(key~="hidden"),
            "an unreadable or hidden tooltip was reopened")
        tip[key]=nil
        row:OnLeave()
        panel:OnMouseWheel(1)
    end
    row:OnEnter()
    tip.rejected = 5011
    panel:OnMouseWheel(-1)
    assert(not tip.shown and not tip.owner, "rejected item reopened the old tooltip")
    tip.rejected = nil
    noItem = true
    panel.all:OnClick()
    row:OnEnter()
    CheckTip(5001, 100)
    local instance = tip.info.dataInstanceID
    panel:OnMouseWheel(-1)
    CheckTip("Potion 11", 50)
    tip:OnEvent("TOOLTIP_DATA_UPDATE", instance)
    tip:OnUpdate()
    assert(tip.item == "Potion 11", "late item update replaced Potion 11")
    CheckTip("Potion 11", 50)
    panel:OnMouseWheel(1)
    CheckTip(5001, 100)
    tip:SetOwner(foreign)
    tip:SetItemByID(7000)
    local other = tip.info
    panel:OnMouseWheel(-1)
    assert(tip.shown and tip.owner == foreign and tip.item == 7000 and tip.info == other)
    for _, key in ipairs({"forbidden", "opaqueOwner", "opaqueShown"}) do
        panel:OnMouseWheel(1)
        row:OnEnter()
        local query = tip.info
        tip[key] = true
        panel:OnMouseWheel(-1)
        assert(tip.shown and tip.owner == row and tip.item == 5001 and tip.info == query,
            "item-to-text rebind touched a restricted tooltip")
        tip[key] = nil
        row:OnLeave()
    end
    panel:OnMouseWheel(1)
    row:OnEnter()
    tip.takeover = foreign
    panel:OnMouseWheel(-1)
    assert(tip.shown and tip.owner == foreign and tip.item == 7000, "rebind stole a tooltip claimed during release")
    tip:Hide()
    for _, claim in ipairs({"hidden", "unreadable", "same"}) do
        panel:OnMouseWheel(1)
        row:OnEnter()
        CheckTip(5001, 100)
        tip.takeover = claim == "same" and row or foreign
        tip.delayShow, tip.secretOwner = true, claim == "unreadable"
        panel:OnMouseWheel(-1)
        if claim == "same" then
            CheckTip("Potion 11", 50)
        else
            assert(tip.owner == foreign and not tip.shown and not tip.item and not tip.info and #tip.lines == 0,
                claim == "hidden" and "rebind stole a hidden foreign tooltip" or "rebind treated a secret owner as free")
        end
        tip.delayShow, tip.secretOwner = nil, nil
        tip:Hide()
    end
    noItem, cold = false, true
    panel.sales:OnClick()
    row:OnEnter()
    CheckTip(5002, 50, 930)
    cold = false
    panel:OnEvent("GET_ITEM_INFO_RECEIVED", 5001, true)
    CheckTip(5001, 100, 940)
    shared = true
    panel.sales:OnClick()
    row:OnEnter()
    CheckTip(5001, 100, 940)
    panel:OnMouseWheel(-1)
    CheckTip(5001, 50, 840)
    row:OnClick()
    assert(selection==11 and not panel.shown and not tip.shown, "selection retained a recipe tooltip")
    NS.ProfessionTools.Hide()
    trade.GetAllRecipeIDs, trade.GetRecipeInfo, trade.GetRecipeSchematic = ids, info, schematic
    C_Item.GetItemInfo, priceAPI.GetAuctionPriceByItemID, GameTooltip = item, price, saved
end
-- Recheck the item when the click arrives, even if the same item link
-- has moved into the same bag slot. Never arm on a stale or locked slot.
local action,shield,delegate,slotGUID="","",nil,"item-a"
local function SlotWidget()
    local w=Widget()
    w.SetFrameLevel,w.SetFrameStrata,w.RegisterForClicks=Noop,Noop,Noop
    w.GetFrameStrata=function() return "MEDIUM" end
    w.GetFrameLevel,w.GetWidth,w.GetHeight,w.GetEffectiveScale=function() return 1 end,function() return 22 end,
        function() return 22 end,function() return 1 end
    w.GetCenter=function() return 10,10 end
    w.IsMouseOver=function() return true end
    function w:SetAttribute(key,value) self[key]=value end
    return w
end
P.ChildFrame=function() shield=SlotWidget(); return shield end
S.CreateFrame=function() delegate=SlotWidget(); return delegate end
S.QoLItemGUID=function() return slotGUID end
P.InventoryView={TransactionOpen=function() return false end,Request=Noop}
P.BagOffline={Active=function() return false end}
P.BagsModule.config.bagTools=true
-- Bags receives the core namespace directly, unlike the skin adapter above.
NS.Safety = platform.Safety
local tooltipOwner
function GameTooltip:SetOwner(owner) tooltipOwner = owner end
function GameTooltip:IsOwned(owner) return tooltipOwner == owner end
function GameTooltip:Hide() tooltipOwner = nil end
GameTooltip.SetHyperlink,GameTooltip.AddLine,GameTooltip.Show=Noop,Noop,Noop
C_SpellBook={IsSpellKnown=function() return true end}
C_Spell={GetSpellName=function() return "Disenchant" end,GetSpellTexture=function() return 1 end}
C_TooltipInfo={GetBagItem=function() return {lines={}} end}
C_Container={GetContainerItemEquipmentSetInfo=function() return false end,
    GetContainerItemInfo=function() return {hyperlink="item:3",isLocked=false} end}
Enum.ItemClass={Armor=4,Weapon=2}
Enum.ItemArmorSubclass={Cosmetic=5}
UIParent=SlotWidget()
RegisterStateDriver=Noop
CursorHasItem=function() return false end
Load("Bags/ItemActions")
local actions=P.ItemActions
assert(not actions.Begin(P.InventoryView), "do not paint overlays in ordinary mode")
actions.Menu({CreateButton=function(_,label,callback)
    if label=="Disenchant or pick locks" then action=callback end
    return Widget()
end})
action()
local paint=actions.Begin(P.InventoryView)
paint({itemID=3,bag=0,slot=1,link="item:3",classID=4,quality=3,button=SlotWidget()})
shield:OnEnter()
assert(tooltipOwner == shield, "the item tooltip belongs to the slot overlay")
assert(not delegate.type1)
slotGUID="item-b"
delegate:PreClick()
assert(not delegate.type1, "an identical replacement is still a different item")
slotGUID="item-a"
S.InventoryProtection={active=true,items={[3]=1}}
delegate:PreClick()
assert(not delegate.type1, "protection changed before the click")
S.InventoryProtection.items={}
delegate:PreClick()
assert(delegate.type1=="spell" and delegate.spell==13262 and delegate["target-slot"]==1)
delegate:PostClick()
assert(not delegate.type1 and not delegate:IsShown())
assert(not tooltipOwner, "the item tooltip survived release of its click delegate")
-- A full lock list says so instead of dropping the click.
assert(loadfile(root.."/MSUF_Suite/Core/InventoryLists.lua"))("MSUF_Suite",NS)
local lines,printed={},nil
for id=1,200 do lines[id]=(id+10).."=1" end
P.BagsModule.active=true
S.Config=function() return {items=table.concat(lines,"\n")} end
S.SetMany=function() error("a full list was saved") end
S.Print=function(text) printed=text end
actions.Menu({CreateButton=function(_,label,callback)
    if label=="Lock or unlock items" then callback() end
    return Widget()
end})
shield:OnClick()
assert(printed=="This list is full.", "a refused lock gave no message")

-- Same interface, two distinct PTR contracts. A native curve may convert
-- a Scalar to Color, while an opaque number must never reach that curve.
do
    local scalar, color, opaque, index = {}, {}, {}, {}
    local caps = { Scalar = 2, Index = 4, Format = 8, Toggle = 16, Color = 32, Asset = 64 }
    local env = setmetatable({
        MSUF_NS = { Client = { Flavor = "Mainline" } }, Enum = {},
        GetBuildInfo = function() return "12.2.0", "71509", "", 120200 end,
        issecretvalue = function(v) return type(v) == "table" end,
        UnitHealthPercent = function() return scalar end,
        UnitPowerPercent = function() return scalar end,
        CreateColor = function(r, g, b, a) return {r = r, g = g, b = b, a = a} end,
        C_CurveUtil = {}, C_AddOns = {IsAddOnLoaded = function() return false end},
    }, {__index = _G})
    env._G = env
    local curves, evaluations = 0, 0
    function env.C_CurveUtil.CreateColorCurve()
        curves = curves + 1
        return {
            AddPoint = function(_, x, c) assert(x == c.r and (x == 0 or x == 1)) end,
            Evaluate = function(_, v)
                assert(v == scalar, "invalid secret in color curve")
                evaluations = evaluations + 1
                return { r = color }
            end,
        }
    end
    local loadPlatform = setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua")), env)
    local function Platform()
        local ns = {}
        loadPlatform("MSUF_Suite", ns)
        return ns.Client
    end
    assert(Platform().restrictsCooldownViewerItems and curves == 0, "earlier PTR access policy changed")
    env.GetBuildInfo = function() return "12.2.0", "71601", "", 120200 end
    env.Enum.SecretCapability = caps
    env.hasallsecretcaps = function(v, cap)
        return (v == scalar and cap == caps.Scalar) or (v == index and cap == caps.Index)
    end
    local client = Platform()
    assert(not client.restrictsCooldownViewerItems and client.SecretCaps == caps and client.HasSecretCaps == env.hasallsecretcaps,
        "71601 must use native capabilities and allow public viewer items")
    assert(client.HealthAlpha("player", false, {}) == color and client.PowerAlpha("player", 0, false, {}) == color)
    local timer = { EvaluateRemainingDuration = function() return scalar end }
    assert(client.DurationAlpha(timer, {}) == color and curves == 1 and evaluations == 3)
    assert(client.HasSecretCaps(index, caps.Index) and not client.HasSecretCaps(opaque, caps.Index))
    assert(client.ScalarColor(.35) == .35 and evaluations == 3, "public numbers should not allocate native colors")
end
print("12.2 roll filters, held slots, bank lifecycle, skill estimates and secret capabilities passed")
