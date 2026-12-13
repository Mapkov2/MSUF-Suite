local _, P = ...
local S, M, T, Tr = P.S, P.M, P.T, P.Tr
local PAGE, ID = "suite_dataTexts", "dataTexts"
-- The choice values of the crest and source settings (Core/Catalog/DataTexts.lua).
local CREST_MODE = P.Suite.DataTextCrestMode
local function CrestCurrencyMenu(anchor)
    local current = P.ProfileGuard()
    local baseline = P.Get(ID, "crestCurrencyIDs")
    local suite=P.Suite
    local selected,order,seen={},{},{}
    for value in (P.Get(ID,'crestCurrencyIDs') or ''):sub(1,4096):gmatch('%d+') do
        local id=tonumber(value)
        if suite.Finite(id) and id>0 and id<2147483647 and not selected[id] and #order<32 then
            selected[id]=true
            order[#order+1]=id
        end
    end
    local function Add(menu,id,info)
        if not suite.Finite(id) or id<=0 or seen[id] or not suite.Public(info) or type(info)~='table'
            or not suite.Public(info.name) or type(info.name)~='string' then return end
        seen[id]=true
        local label=info.name..' ('..id..')'
        if suite.Finite(info.iconFileID) then label='|T'..info.iconFileID..':16|t '..label end
        menu:CreateCheckbox(label,function() return selected[id]==true end,function()
            if not current() or P.Get(ID, "crestCurrencyIDs") ~= baseline then return end
            local values={}
            for _,value in ipairs(order) do if value~=id then values[#values+1]=value end end
            if not selected[id] and #values<32 then values[#values+1]=id end
            P.SetMany(ID,{crestMode=CREST_MODE.SELECTED,crestCurrencyIDs=table.concat(values,',')})
            CrestCurrencyMenu(anchor)
        end)
    end
    P.ContextMenu(anchor,function(_,menu)
        menu:SetScrollMode(420)
        menu:CreateTitle(Tr('Select your current-season crests from the native currency list.'))
        menu:CreateTitle(Tr('Selection order is display order. Remove and select again to move a currency last.'))
        if #order > 0 then
            menu:CreateTitle(Tr('Selected crests: %d'):format(#order))
            menu:CreateButton(Tr('Clear selection'),function()
                if current() and P.Get(ID, "crestCurrencyIDs") == baseline then
                    P.SetMany(ID,{crestMode=CREST_MODE.SELECTED,crestCurrencyIDs=''})
                end
            end)
        end
        for _,id in ipairs(order) do Add(menu,id,C_CurrencyInfo.GetCurrencyInfo(id)) end
        menu:CreateDivider()
        for index=1,C_CurrencyInfo.GetCurrencyListSize() do
            local info=C_CurrencyInfo.GetCurrencyListInfo(index)
            if suite.Public(info) and type(info)=='table' and suite.Public(info.name) and type(info.name)=='string' then
                if suite.Public(info.isHeader) and info.isHeader then
                    local row=index
                    local expanded=suite.Public(info.isHeaderExpanded) and info.isHeaderExpanded==true
                    local header=menu:CreateButton(info.name..(expanded and ' -' or ' +'),function()
                        if not current() then return end
                        C_CurrencyInfo.ExpandCurrencyList(row,not expanded)
                        CrestCurrencyMenu(anchor)
                    end)
                    header:SetResponse(MenuResponse.Open)
                else
                    local link=C_CurrencyInfo.GetCurrencyListLink(index)
                    if suite.Public(link) and type(link)=='string' then Add(menu,C_CurrencyInfo.GetCurrencyIDFromLink(link),info) end
                end
            end
        end
    end)
end
-- The upgrade stages DataTexts observed this login. Sources.lua belongs to
-- the load-on-demand DataTexts addon and exports them on S (Suite.Suite), not
-- on the namespace: before it loads, the menu offers only the reset to all
-- observed stages.
-- A checkbox click keeps Blizzard's menu open and redraws every tick, so
-- both read the saved stages, not the ones the menu opened with.
local function StageSelected(order)
    for value in (P.Get(ID, "crestCurrencies") or ""):gmatch("%d+") do
        if tonumber(value) == order then return true end
    end
    return false
end
local function SeasonStagesMenu(anchor)
    local current = P.ProfileGuard()
    local sources = S.DataTextExtraSources
    local choices = sources and sources.CrestChoices() or {}
    P.ContextMenu(anchor, function(_, menu)
        menu:CreateButton(Tr("Show all observed stages"), function()
            if current() then P.SetMany(ID, { crestMode = CREST_MODE.OBSERVED, crestCurrencies = "" }) end
        end)
        for _, cost in ipairs(choices) do
            local order = cost.order
            local info = cost.currencyID and C_CurrencyInfo.GetCurrencyInfo(cost.currencyID)
            local name = info and info.name or cost.itemID and C_Item.GetItemInfo(cost.itemID) or tostring(order)
            menu:CreateCheckbox(tostring(order) .. ": " .. name, function() return current() and StageSelected(order) end, function()
                if not current() then return end
                local values = {}
                for value in (P.Get(ID, "crestCurrencies") or ""):gmatch("%d+") do
                    if tonumber(value) ~= order then values[#values + 1] = value end
                end
                if not StageSelected(order) then values[#values + 1] = tostring(order) end
                P.SetMany(ID, { crestMode = CREST_MODE.OBSERVED, crestCurrencies = table.concat(values, ",") })
            end)
        end
    end)
end

-- The crest menus open from their rows on the page (DataTextsShellEditors.lua).
P.DataTextEditors = { CrestCurrencyMenu = CrestCurrencyMenu, SeasonStagesMenu = SeasonStagesMenu }

-- The page runs on the editor shell (DataTextsShell.lua builds it).
local function Build(ctx) return P.DataTextsShell.Build(ctx) end

P.RegisterPage({ key = PAGE, label = "Data Bars", title = "Data Bars", build = Build, icon = { 5, 2 },
    nav = "interface", navOrder = 6,
    aliases = { "datatext", "datatexts", "data bars", "info bar", "system info" } })
