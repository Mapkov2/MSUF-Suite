local _, NS = ...
local Tools, Safety = NS.ProfessionTools, NS.Safety
local S, strip, panel, job, tooltipRow
local Trade = C_TradeSkillUI
local PAGE, WIDTH = 10, 372
local function Blocked()
    return NS.IsCombatLocked() or NS.SuiteCore().InCombat()
end

local function Price(scan, id)
    if not id or id < 1 then return end
    local value = scan.prices[id]
    if value == nil then
        local ask = scan.lookup
        if not ask then return end
        local amount = Safety.Dispatch(ask, "MSUF Suite", id)
        value = S.Finite(amount) and amount > 0 and amount or false
        scan.prices[id] = value
    end
    return value or nil
end

-- Lower output count, lowest output quality, least expensive required
-- inputs. Never assume that unpriced materials or currencies are free.
local function Profit(scan, schematic, output)
    if not scan.lookup or not output or schematic.isRecraft then return end
    local sell = Price(scan, output)
    if not sell or schematic.quantityMin < 1 then return end
    local cost = 0
    for _, slot in ipairs(schematic.reagentSlotSchematics) do
        if slot.required then
            local lowest
            if slot.quantityRequired <= 0 or (slot.variableQuantities and #slot.variableQuantities > 0) then return end
            for _, reagent in ipairs(slot.reagents) do
                local value = Price(scan, reagent.itemID)
                if value and (not lowest or value < lowest) then lowest = value end
            end
            if not lowest then return end
            cost = cost + slot.quantityRequired * lowest
        end
    end
    if cost <= 0 then return end
    return math.floor(.95 * sell * schematic.quantityMin) - cost
end

-- GetItemInfo answers nothing for an item the client has not loaded, and requests it: the recipe waits in
-- scan.missing[item] for the one answer (ItemLoaded). false: it came.
local function Hold(scan, item, id)
    local held = scan.missing[item]
    if held == nil then
        held = {}
        scan.missing[item] = held
    end
    if held then held[#held + 1] = id end
end

local function Recipe(scan, id)
    if not Trade.IsRecipeInSkillLine(id, scan.line) then return end
    local info = Trade.GetRecipeInfo(id)
    if not info or not info.learned or info.disabled or info.isRecraft then return end
    local schematic = Trade.GetRecipeSchematic(id, false)
    if not schematic then return end
    local output = info.qualityItemIDs and info.qualityItemIDs[1] or schematic.outputItemID
    local margin
    if scan.profit then
        if not output then return end
        local name, _, _, _, _, _, _, _, _, _, _, _, _, bind = C_Item.GetItemInfo(output)
        if not name then return Hold(scan, output, id) end
        if S.Finite(bind) and (bind == 0 or bind == Enum.ItemBind.OnEquip or bind == Enum.ItemBind.OnUse) then
            margin = Profit(scan, schematic, output)
        end
        if not margin or margin <= 0 then return end
    end
    local list = scan.list
    list[#list + 1] = { id = id, name = info.name, icon = info.icon, output = output,
        chance = Tools.Chance(info, scan.profession), margin = margin }
end

local function Order(a, b)
    if a.margin ~= b.margin then return (a.margin or -math.huge) > (b.margin or -math.huge) end
    if a.chance ~= b.chance then return (a.chance or 0) > (b.chance or 0) end
    return a.name < b.name
end

local function Label(frame, width)
    local label = S.CreateFontString(frame, nil, "OVERLAY")
    S.SetFont(label, nil, 12, "OUTLINE")
    label:SetWidth(width)
    label:SetWordWrap(false)
    return label
end

local function Background(frame, r, g, b)
    local bg = S.CreateTexture(frame, nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(r, g, b, .98)
end

local function Button(parent, width, title, action)
    local button = S.CreateFrame("Button", nil, parent)
    button:SetSize(width, 26)
    Background(button, .09, .13, .18)
    local glow = S.CreateTexture(button, nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetColorTexture(.3, .71, 1, .2)
    if title then
        button.text = Label(button, width - 6)
        button.text:SetPoint("CENTER")
        button.text:SetText(title)
    end
    button:SetScript("OnClick", action)
    return button
end

local TooltipSafety = NS.SuiteCore().Safety
local Leave = TooltipSafety.HideOwnedTooltip

local function FillTooltip(button)
    local row = button.recipe
    if row and row.output then
        local accepted = GameTooltip:SetItemByID(row.output)
        if not Safety.Public(accepted) or accepted == false then
            tooltipRow = nil
            Leave(button)
            return
        end
    else
        GameTooltip:SetText(row and row.name or button.tip)
    end
    if row and row.chance then GameTooltip:AddLine(S.Text("Estimated skill-up chance") .. "  ~" .. row.chance .. "%") end
    if row and row.margin and row.margin > 0 then
        GameTooltip:AddLine(S.Text("Estimated profit") .. "  " .. C_CurrencyInfo.GetCoinTextureString(math.abs(row.margin)))
    end
    GameTooltip:Show()
end

local function Enter(button)
    tooltipRow = button.recipe and button
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    FillTooltip(button)
end

local function RefreshTooltip(button, previous)
    -- The pointer can stay over a recycled button after the shared tooltip has moved on.
    if not button.recipe or not TooltipSafety.IsTooltipOwned(button) or not Safety.Read(GameTooltip, "IsShown") then
        tooltipRow = nil
    elseif Blocked() or not Safety.Read(button, "IsVisible") then
        tooltipRow = nil
        Leave(button)
    else
        -- SetItemByID already replaces all lines through TooltipDataHandler.
        if not button.recipe.output then
            if previous and previous.output then
                -- OnHide drops the old item query. ClearLines alone leaves it available for a late data update.
                Leave(button)
                if Safety.Read(GameTooltip, "IsShown") == false then
                    -- An OnHide listener may already own the hidden tooltip. A secret owner is not a free slot.
                    local owner = GameTooltip:GetOwner()
                    if Safety.Public(owner) and (owner == nil or owner == button) then return Enter(button) end
                end
                tooltipRow = nil
                return
            end
            GameTooltip:ClearLines()
        end
        FillTooltip(button)
    end
end

local function Select(button)
    if Blocked() or not button.recipe then return end
    local info = Trade.GetRecipeInfo(button.recipe.id)
    if info and info.learned and Trade.IsRecipeInSkillLine(button.recipe.id, panel.line) then
        strip.page:SelectRecipe(info)
        panel:Hide()
    end
end

local function Row(index)
    local row = Button(panel, WIDTH - 12, nil, Select)
    row:SetPoint("TOPLEFT", 6, -34 - (index - 1) * 28)
    row.icon = S.PrepareIconTexture(S.CreateTexture(row, nil, "ARTWORK"), true)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetSize(22, 22)
    row.name = Label(row, WIDTH - 184)
    row.name:SetPoint("LEFT", 31, 0)
    row.name:SetJustifyH("LEFT")
    row.chance = Label(row, 50)
    row.chance:SetPoint("RIGHT", -88, 0)
    row.chance:SetTextColor(1, .77, .31)
    row.price = Label(row, 82)
    row.price:SetPoint("RIGHT", -5, 0)
    row.price:SetJustifyH("RIGHT")
    row:SetScript("OnEnter", Enter)
    row:SetScript("OnLeave", Leave)
    row:SetScript("OnHide", Leave)
    return row
end

-- White until the client has loaded the item (ItemLoaded).
local function Tint(row)
    local output = row.recipe.output
    local quality = output and select(3, C_Item.GetItemInfo(output))
    local color = S.Finite(quality) and ITEM_QUALITY_COLORS[quality]
    if color then row.name:SetTextColor(color.r, color.g, color.b) else row.name:SetTextColor(1, 1, 1) end
end

local function Paint(page)
    local hovered = tooltipRow
    local previous = hovered and hovered.recipe
    local list = panel.list
    local pages = math.max(1, math.ceil(#list / PAGE))
    panel.page = math.max(1, math.min(page, pages))
    panel.prev:SetEnabled(panel.page > 1)
    panel.next:SetEnabled(panel.page < pages)
    panel.counter:SetText(panel.page .. " / " .. pages)
    for i, button in ipairs(panel.rows) do
        local entry = list[(panel.page - 1) * PAGE + i]
        button.recipe = entry
        button:SetShown(entry ~= nil)
        if entry then
            button.icon:SetTexture(entry.icon)
            button.name:SetText(entry.name)
            Tint(button)
            button.chance:SetText(entry.chance and ("~" .. entry.chance .. "%") or "")
            local amount = entry.margin
            if amount and amount > 0 then
                button.price:SetTextColor(.41, .96, .65)
                button.price:SetText(C_CurrencyInfo.GetCoinTextureString(amount))
            else
                button.price:SetText("")
            end
        else
            Leave(button)
        end
    end
    if hovered and hovered == tooltipRow and hovered.recipe ~= previous then RefreshTooltip(hovered, previous) end
end

local function Batch()
    local scan = job
    if not scan then return end
    if Blocked() or not panel:IsVisible() then
        panel:Hide()
        return
    end
    local last = math.min(scan.next + 19, #scan.ids)
    for i = scan.next, last do Recipe(scan, scan.ids[i]) end
    scan.next = last + 1
    if last < #scan.ids then
        panel.counter:SetText(math.floor(last / #scan.ids * 100) .. "%")
        C_Timer.After(0, scan.step)
        return
    end
    job = nil
    table.sort(scan.list, Order)
    panel.list = scan.list
    panel.empty:SetShown(#scan.list == 0)
    panel.empty:SetText(S.Text("No matching recipes"))
    Paint(scan.page or panel.page)
    scan.page = nil
end

local RESUME_KEY = "recipe-browser:items"
local pendingScan

local function ResumeLoaded()
    local scan = pendingScan
    pendingScan = nil
    if scan and scan == panel.scan and not job and scan.next <= #scan.ids then
        job = scan
        Batch()
    end
end

-- GET_ITEM_INFO_RECEIVED: a loaded item colors its rows, and the recipes held back for it go through the scan once
-- more. A failed one is not read again, which would only request it again.
local function ItemLoaded(_, _, item, success)
    local scan = panel.scan
    local held = scan.missing[item]
    if held then scan.missing[item] = false end
    if not success then return end
    for _, row in ipairs(panel.rows) do
        if row.recipe and row.recipe.output == item then Tint(row) end
    end
    if not held then return end
    for _, id in ipairs(held) do scan.ids[#scan.ids + 1] = id end
    if job or pendingScan then return end
    if Blocked() then
        pendingScan = scan
        NS.CombatGate.RunOrDefer(RESUME_KEY, ResumeLoaded)
        return
    end
    job = scan
    C_Timer.After(0, scan.step)
end

local function Stop()
    if pendingScan then
        pendingScan = nil
        NS.CombatGate.Cancel(RESUME_KEY)
    end
    job, panel.scan = nil, nil
    panel:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
end

local function Lookup()
    local api = Safety.Field(_G.Auctionator, "API")
    local lookup = Safety.Field(Safety.Field(api, "v1"), "GetAuctionPriceByItemID")
    if type(lookup) == "function" then return lookup end
end

local function Start(profit, page)
    if Blocked() then return end
    local profession = strip.root:GetProfessionInfo()
    if not profession or not profession.professionID or profession.professionID == 0 then return end
    local lookup = Lookup()
    panel.line, panel.list, panel.profit = profession.professionID, {}, profit
    panel.level, panel.cap = profession.skillLevel, profession.maxSkillLevel
    Paint(1)
    panel.all.text:SetTextColor(1, 1, 1)
    panel.sales.text:SetTextColor(1, 1, 1)
    local picked = profit and panel.sales or panel.all
    picked.text:SetTextColor(.36, .86, 1)
    panel:Show()
    panel.empty:Show()
    panel.help:SetText(lookup and S.Text("Auctionator • Minimum yield, required materials and 5% fee") or S.Text("Auctionator prices unavailable"))
    Stop()
    if profit and not lookup then
        panel.empty:SetText(S.Text("Auctionator prices unavailable"))
        return
    end
    panel.empty:SetText(S.Text("Loading recipes…"))
    local scan = { lookup = profit and lookup, ids = Trade.GetAllRecipeIDs(), line = panel.line, profession = profession,
        next = 1, prices = {}, missing = {}, list = {}, profit = profit, page = page or 1 }
    if not scan.ids then return panel:Hide() end
    job, panel.scan = scan, scan
    panel:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    scan.step = function() if job == scan then Batch() end end
    Batch()
end

local function Close()
    tooltipRow = nil
    Stop()
    panel.list = {}
    for _, row in ipairs(panel.rows) do
        Leave(row)
        row.recipe = nil
    end
end

local function CreateBrowser()
    panel = S.CreateFrame("Frame", nil, strip)
    panel:Hide()
    panel:SetFrameStrata("DIALOG")
    panel:SetClampedToScreen(true)
    panel:SetSize(WIDTH, 378)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    Background(panel, .035, .055, .077)
    panel.all = Button(panel, 142, S.Text("Recipes"), function() Start(false) end)
    panel.all:SetPoint("TOPLEFT", 6, -4)
    panel.sales = Button(panel, WIDTH - 193, S.Text("Profitable recipes"), function() Start(true) end)
    panel.sales:SetPoint("TOPLEFT", panel.all, "TOPRIGHT", 3, 0)
    Button(panel, 30, "×", function() panel:Hide() end):SetPoint("TOPRIGHT", -6, -4)
    panel.rows = {}
    for i = 1, PAGE do panel.rows[i] = Row(i) end
    panel.prev = Button(panel, 55, "<", function() Paint(panel.page - 1) end)
    panel.prev:SetPoint("BOTTOMLEFT", 6, 34)
    panel.next = Button(panel, 55, ">", function() Paint(panel.page + 1) end)
    panel.next:SetPoint("BOTTOMRIGHT", -6, 34)
    panel.counter = Label(panel, 160)
    panel.counter:SetPoint("BOTTOM", 0, 40)
    panel.empty = Label(panel, WIDTH - 16)
    panel.empty:SetPoint("CENTER")
    panel.help = Label(panel, WIDTH - 10)
    panel.help:SetWordWrap(true)
    panel.help:SetHeight(31)
    panel.help:SetPoint("BOTTOM", 0, 6)
    panel.help:SetTextColor(.68, .77, .85)
    panel:SetScript("OnHide", Close)
    panel:SetScript("OnEvent", ItemLoaded)
    panel:SetScript("OnMouseWheel", function(_, d) if not job then Paint(panel.page - d) end end)
end

local function Toggle()
    if Blocked() then return end
    if not panel then CreateBrowser() end
    if panel:IsShown() then return panel:Hide() end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", strip.root, "TOPRIGHT", 5, 0)
    Start(false)
end

local function Switch(button)
    if Blocked() or not button.line then return end
    if panel then panel:Hide() end
    Trade.OpenTradeSkill(button.line)
end

local function Tab(i)
    local button = Button(strip, 27, nil, Switch)
    button:SetPoint("LEFT", (i - 1) * 30, 0)
    button.icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
    button.icon:SetSize(22, 22)
    button.icon:SetPoint("CENTER")
    button:SetScript("OnEnter", Enter)
    button:SetScript("OnLeave", Leave)
    button:SetScript("OnHide", Leave)
    return button
end

local function HidePanel()
    if panel then panel:Hide() end
end

function Tools.Hide()
    HidePanel()
    if strip then strip:Hide() end
end

function Tools.Attach(root)
    if not root:IsShown() or not root.CraftingPage or Blocked() then return end
    if Trade.IsTradeSkillLinked() or Trade.IsTradeSkillGuild() then return Tools.Hide() end
    S = NS.SuiteCore().Suite
    if not S.CreateFrame then
        C_AddOns.LoadAddOn("MSUF_Suite_Modules")
        if not S.CreateFrame then return end
    end
    if not strip then
        strip = S.CreateFrame("Frame", nil, root.CraftingPage)
        strip.root, strip.page, strip.tabs = root, root.CraftingPage, {}
        strip:SetClampedToScreen(true)
        strip:SetSize(280, 27)
        strip:SetPoint("BOTTOM", root, "TOP", 0, 3)
        strip.browse = Button(strip, 132, S.Text("Recipes"), Toggle)
        strip:SetScript("OnHide", function()
            strip.line = nil
            for _, tab in ipairs(strip.tabs) do Leave(tab) end
            HidePanel()
        end)
    end
    local current = root:GetProfessionInfo()
    if not current then return Tools.Hide() end
    if strip.line == current.professionID and strip:IsVisible() then
        -- The estimates belong to the skill the list was read at.
        if panel and panel:IsShown() and (panel.level ~= current.skillLevel or panel.cap ~= current.maxSkillLevel) then
            Start(panel.profit, job and job.page or panel.page)
        end
        return
    end
    strip.line = current.professionID
    if panel and panel.line ~= current.professionID then panel:Hide() end
    local count = 0
    local slots = { GetProfessions() }
    for i = 1, 5 do
        local index = slots[i]
        if index then
            local name, icon, _, _, _, _, line = GetProfessionInfo(index)
            if name and line and line > 0 then
                count = count + 1
                local button = strip.tabs[count] or Tab(count)
                strip.tabs[count] = button
                button.line, button.tip = line, name
                button.icon:SetTexture(icon)
                button:SetAlpha((current.parentProfessionID == line or current.professionID == line) and 1 or .73)
                button:Show()
            end
        end
    end
    for i = count + 1, #strip.tabs do
        Leave(strip.tabs[i])
        strip.tabs[i]:Hide()
    end
    strip.browse:ClearAllPoints()
    strip.browse:SetPoint("LEFT", count * 30, 0)
    strip:Show()
end
