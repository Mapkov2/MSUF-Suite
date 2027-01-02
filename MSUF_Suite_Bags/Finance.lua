local _, P = ...
local NS, S, M = P.NS, P.Suite, P.BagsModule
local Finance = { rows = {}, currencies = {}, currencyPool = {}, text = {}, lines = {}, linePool = {}, labels = {} }
P.BagFinance = Finance

-- The Bags gold history: each character's last recorded balance and its 30
-- days of income and spending, in the one gold ledger the DataTexts account
-- total shares (MSUF_Suite/Core/SessionGold.lua). The Gold history lists the
-- characters the Bags recorded, and the account total's characters only
-- while that DataTexts opt-in is on. One clear removes all
-- (NS.ClearCharacterGold).
local Gold = NS.GoldLedger

local function AltGold()
    local data = S.Config("dataTexts")
    return data ~= nil and data.trackAltGold == true
end

local LocalDay = Gold.LocalDay
Finance.LocalDay = LocalDay

-- Days that left the 30-day window or lost their date leave the history; a lost
-- amount counts as zero. A character keeps its last recorded balance; one
-- without a balance and without a day in the window is removed.
local function Prune(characters, today)
    for guid, record in pairs(characters) do
        local days = type(record) == "table" and type(record.days) == "table" and record.days or {}
        for i = #days, 1, -1 do
            local row = days[i]
            if type(row) ~= "table" or not S.Finite(row.day) or row.day < today - 29 or row.day > today or row.day % 1 ~= 0 then
                table.remove(days, i)
            else
                if not S.Finite(row.earned) then row.earned = 0 end
                if not S.Finite(row.spent) then row.spent = 0 end
            end
        end
        if type(record) ~= "table" or (#days == 0 and not (S.Finite(record.money) and type(record.name) == "string")) then
            characters[guid] = nil
        else
            record.days = days
        end
    end
end

-- The saved characters, checked once per session before their first use.
local function Characters()
    local characters = Gold.Characters(true)
    if characters and not Finance.pruned then
        Prune(characters, LocalDay(GetServerTime()))
        Finance.pruned = true
    end
    return characters
end

-- The first amount of a recording session, or of a new record (after a
-- clear), is its baseline: money changes while the history was off or
-- between sessions were not observed, so none is invented as income or
-- spending (Finance.observed: the last amount recorded).
function Finance.Record()
    if not M.active or not M.config.showGoldHistory then
        Finance.observed = nil
        return
    end
    local record, money, guid, created = Gold.Record("bags")
    if not record then return end
    if created then Finance.observed = nil end
    if not Finance.pruned then Characters() end
    local day = LocalDay(record.updated)
    local days = type(record.days) == "table" and record.days or {}
    record.days = days
    local current = days[#days]
    if not current or current.day ~= day then
        current = { day = day, earned = 0, spent = 0 }
        days[#days + 1] = current
    end
    local delta = Finance.observed and Finance.guid == guid and money - Finance.observed or 0
    Finance.observed, Finance.guid = money, guid
    if delta > 0 then
        current.earned = current.earned + delta
    elseif delta < 0 then
        current.spent = current.spent - delta
    end
    while #days > 30 or days[1] and days[1].day < day - 29 do table.remove(days, 1) end
end

local function CurrencyInfo(id, preview)
    local data = C_CurrencyInfo.GetCurrencyInfo(id)
    if not S.Public(data) then return nil end
    -- Keep the configured currency selectable in the preview while metadata loads.
    if preview and data == nil then return tostring(id), 0 end
    if type(data) == "table" and S.Public(data.name) and type(data.name) == "string"
        and S.Finite(data.quantity) then return data.name, data.quantity, data.iconFileID end
end

local function CollectCurrencies(currencyIDs, rows, pool, preview)
    for i = #rows, 1, -1 do rows[i] = nil end
    for value in (currencyIDs or ""):gmatch("%d+") do
        if #rows == 8 then break end
        local id, seen = tonumber(value), false
        for i = 1, #rows do
            if rows[i].id == id then
                seen = true
                break
            end
        end
        if not seen and S.Finite(id) and id > 0 and id < 2147483647 then
            local name, quantity, icon = CurrencyInfo(id, preview)
            if name then
                local index = #rows + 1
                local row = pool[index] or {}
                row.id, row.name, row.quantity, row.icon = id, name, quantity, icon
                rows[index], pool[index] = row, row
            end
        end
    end
end

local function FormatFinanceLine(currencies, showGoldHistory, out)
    for i = #out, 1, -1 do out[i] = nil end
    for i = 1, #currencies do
        local row = currencies[i]
        local icon = S.Finite(row.icon) and ("|T" .. row.icon .. ":12|t ") or ""
        out[#out + 1] = icon .. row.name .. ": " .. tostring(row.quantity)
    end
    if showGoldHistory then out[#out + 1] = S.Text("Gold history") end
    return table.concat(out, "   ")
end

local function ReadCurrencies()
    CollectCurrencies(M.config.currencyIDs, Finance.currencies, Finance.currencyPool)
end

local previewCurrencies, previewPool, previewText = {}, {}, {}
function S.BagsPreviewFinanceText(config)
    CollectCurrencies(config and config.currencyIDs, previewCurrencies, previewPool, true)
    return FormatFinanceLine(previewCurrencies, config and config.showGoldHistory == true, previewText)
end

local function Line(left, right)
    local index = #Finance.lines + 1
    local row = Finance.linePool[index] or {}
    row.left, row.right = left, right or ""
    Finance.lines[index], Finance.linePool[index] = row, row
end

-- One row per character the Bags recorded, and per account total character
-- while that opt-in is on. Returns the rows sorted by name and their total.
local function Balances(characters)
    for i = #Finance.rows, 1, -1 do Finance.rows[i] = nil end
    local total, alts = 0, AltGold()
    for _, record in pairs(characters) do
        if Gold.Listed(record) and (record.bags == true or alts and record.account == true) then
            Finance.rows[#Finance.rows + 1], total = record, total + record.money
        end
    end
    table.sort(Finance.rows, function(a, b) return a.name < b.name end)
    return Finance.rows, total
end

function Finance.BuildRows()
    for i = #Finance.lines, 1, -1 do Finance.lines[i] = nil end
    for i = 1, #Finance.currencies do
        local currency = Finance.currencies[i]
        Line(currency.name, tostring(currency.quantity))
    end
    local characters = M.config.showGoldHistory and Characters()
    if characters then
        Line(" ")
        local rows, total = Balances(characters)
        Line(S.Text("Recorded character gold"), S.MoneyText(total))
        for i = 1, #rows do Line(rows[i].name, S.MoneyText(rows[i].money)) end
        Line(S.Text("Other characters show their last recorded balance."))
        local guid = S.PublicText(UnitGUID("player"))
        local current = guid and characters[guid]
        if type(current) == "table" and type(current.days) == "table" then
            local earned, spent = 0, 0
            for i = 1, #current.days do earned, spent = earned + current.days[i].earned, spent + current.days[i].spent end
            Line(" ")
            Line(S.Text("Income recorded in the last 30 days"), S.MoneyText(earned))
            Line(S.Text("Spending recorded in the last 30 days"), S.MoneyText(spent))
            for i = #current.days, 1, -1 do
                local row = current.days[i]
                Line(date("!%Y-%m-%d", row.day * 86400),
                    "+" .. S.MoneyText(row.earned) .. " / -" .. S.MoneyText(row.spent))
            end
        end
    end
    return Finance.lines
end

local function Tooltip(button)
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(S.Text("Gold and currencies"))
    local rows = Finance.BuildRows()
    for i = 1, math.min(12, #rows) do GameTooltip:AddDoubleLine(rows[i].left, rows[i].right) end
    GameTooltip:AddLine(S.Text("Click to open the full gold history."), 0.7, 0.7, 0.7, true)
    GameTooltip:AddLine(S.Text("Right-click to choose currencies."), 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
end

local function WindowRows()
    if not Finance.window or not Finance.window:IsVisible() then return end
    local rows, font = Finance.BuildRows(), S.ResolveFont(M.config.font) or S.GlobalFontPath()
    for i = 1, #rows do
        local label = Finance.labels[i]
        if not label then
            label = { left = S.CreateFontString(Finance.content, nil, "OVERLAY"), right = S.CreateFontString(Finance.content, nil, "OVERLAY") }
            label.left:SetPoint("TOPLEFT", 0, -(i - 1) * 24)
            label.right:SetPoint("TOPRIGHT", 0, -(i - 1) * 24)
            label.right:SetWidth(245)
            label.left:SetJustifyH("LEFT")
            label.right:SetJustifyH("RIGHT")
            label.left:SetWordWrap(false)
            label.right:SetWordWrap(false)
            Finance.labels[i] = label
        end
        local width = rows[i].right == "" and 552 or 300
        if label.width ~= width then
            label.left:SetWidth(width)
            label.width = width
        end
        if label.font ~= font then
            S.BagsStyleText(label.left, M.config, font, 12)
            S.BagsStyleText(label.right, M.config, font, 12)
            label.font = font
        end
        label.left:SetText(rows[i].left)
        label.right:SetText(rows[i].right)
        label.left:Show()
        label.right:Show()
    end
    for i = #rows + 1, #Finance.labels do
        Finance.labels[i].left:Hide()
        Finance.labels[i].right:Hide()
    end
    Finance.content:SetHeight(math.max(24, #rows * 24))
end

function Gold.OnClear()
    Finance.observed = nil
    if M.active and M.config.showGoldHistory then WindowRows() end
end

-- The history records each money change independently of whether it has a
-- window. Only visible surfaces need currencies. A closed combat interval
-- keeps its last balance so the next journal read can recover the net change.
local function SyncEvents()
    if not Finance.enabled then return end
    local visible = M.frame:IsVisible() or Finance.window and Finance.window:IsVisible()
    local history = M.config.showGoldHistory and (not Finance.paused or visible) or false
    if history ~= Finance.recording then
        Finance.recording = history
        if history then
            Finance.events:RegisterEvent("PLAYER_MONEY")
            Finance.events:RegisterEvent("PLAYER_ENTERING_WORLD")
            Finance.Record()
        else
            Finance.events:UnregisterEvent("PLAYER_MONEY")
            Finance.events:UnregisterEvent("PLAYER_ENTERING_WORLD")
        end
    end
    local currency = visible and (M.config.currencyIDs or "") ~= "" or false
    if currency ~= Finance.watchingCurrency then
        Finance.watchingCurrency = currency
        if currency then
            Finance.events:RegisterEvent("CURRENCY_DISPLAY_UPDATE")
        else
            Finance.events:UnregisterEvent("CURRENCY_DISPLAY_UPDATE")
        end
    end
    if not visible and Finance.flushJob then Finance.flushJob:Cancel() end
end

local function HistoryShown()
    SyncEvents()
    if not Finance.window:IsVisible() then return end
    ReadCurrencies()
    WindowRows()
end

function Finance.Show()
    if not Finance.window then
        Finance.window = P.GridView.Window("MSUFSuiteBagGoldHistory", 610, 510, "Gold and currencies")
        local scroll = S.CreateFrame("ScrollFrame", nil, Finance.window, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 18, -38)
        scroll:SetPoint("BOTTOMRIGHT", -35, 16)
        Finance.content = S.CreateFrame("Frame", nil, scroll)
        Finance.content:SetSize(552, 24)
        scroll:SetScrollChild(Finance.content)
        Finance.window:HookScript("OnShow", HistoryShown)
        Finance.window:HookScript("OnHide", SyncEvents)
    end
    if Finance.window:IsVisible() then HistoryShown() else Finance.window:Show() end
    P.BagWidgets.RaiseWindow(Finance.window)
end

-- The footer line stands above the Suite grid's footer. In the combat
-- layout it stands right above Blizzard's money row, in the room
-- InventoryView.lua leaves below the slots (Finance.LINE), so the currencies and
-- the Gold history stay at hand during a fight. In a fight it moves on the
-- same terms as the slots of the Suite grid (LayoutSafety.lua).
Finance.LINE = 18
local function Place(combat)
    local offset = combat and 4 or 35
    local rail = not combat and P.BagPresentation.Rail(M.config) or 0
    if Finance.offset == offset and Finance.rail == rail
        or NS.IsCombatLocked() and not P.BagLayout.Frame(Finance.button) then return end
    Finance.offset, Finance.rail = offset, rail
    local money = M.frame.MoneyFrame
    Finance.button:ClearAllPoints()
    Finance.button:SetPoint("BOTTOMLEFT", money, "TOPLEFT",
        rail + 4, offset)
    Finance.button:SetPoint("BOTTOMRIGHT", money, "TOPRIGHT", -4, offset)
end

-- Whether the line has anything to show (the combat layout asks first).
function Finance.HasLine()
    return M.active and (M.config.showGoldHistory or #Finance.currencies > 0) and true or false
end

function Finance.Refresh()
    if not M.active or not M.frame then return end
    if not M.frame:IsVisible() and not (Finance.window and Finance.window:IsVisible()) then return end
    ReadCurrencies()
    WindowRows()
    if not M.frame:IsVisible() then return end
    if not Finance.button then
        -- Above the inventory view's footer, which stands on Blizzard's money
        -- row (it moves up for tracked currencies); see Place.
        Finance.button = P.ChildFrame("Button", M.frame)
        Finance.button:SetHeight(14)
        Finance.button:SetFrameLevel(M.frame:GetFrameLevel() + 16)
        Finance.button:SetScript("OnEnter", Tooltip)
        Finance.button:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
        Finance.button:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
        Finance.button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        Finance.button:SetScript("OnClick", function(button, mouseButton)
            if mouseButton == "RightButton" then S.BagCurrencyMenu(button) else Finance.Show() end
        end)
        Finance.label = S.CreateFontString(Finance.button, nil, "OVERLAY")
        Finance.label:SetAllPoints(Finance.button)
        Finance.label:SetJustifyH("LEFT")
        Finance.label:SetWordWrap(false)
    end
    local line = FormatFinanceLine(Finance.currencies, M.config.showGoldHistory, Finance.text)
    local font = S.ResolveFont(M.config.font) or S.GlobalFontPath()
    if Finance.font ~= font then
        S.BagsStyleText(Finance.label, M.config, font, 10)
        Finance.font = font
    end
    Finance.label:SetText(line)
    -- The Suite grid and the combat layout leave room for the line;
    -- Blizzard's own grid puts item rows there.
    local view = P.InventoryView
    local combat = view.CombatLine()
    local shown = #Finance.text > 0 and (view.SuiteLayout() or combat)
    if shown then Place(combat) end
    Finance.button:SetShown(shown)
end

local function Flush()
    Finance.Refresh()
end

-- One repaint per frame (a ctx:Coalesce job): events in between ride along.
function Finance.Event(_, event)
    if event == "PLAYER_MONEY" or event == "PLAYER_ENTERING_WORLD" then
        Finance.Record()
        -- A money update only changes the balance rows in the history window.
        if event == "PLAYER_MONEY" and not (Finance.window and Finance.window:IsVisible()) then return end
    end
    if not M.active or not M.frame then return end
    if not M.frame:IsVisible() and not (Finance.window and Finance.window:IsVisible()) then return end
    Finance.flushJob = Finance.flushJob or M.context:Coalesce(0, Flush)
    Finance.flushJob:Request()
end

local function BagShown()
    if not Finance.enabled then return end
    SyncEvents()
    M:ApplyGoldEvents()
    Finance.Refresh()
end

local function BagHidden()
    if not Finance.enabled then return end
    M:PauseGoldEvents()
    SyncEvents()
end

function Finance.Enable()
    if not M.active or not M.config.showGoldHistory then Finance.observed = nil end
    if not Finance.events then
        Finance.events = S.CreateFrame("Frame")
        Finance.events:SetScript("OnEvent", Finance.Event)
        M.frame:HookScript("OnShow", BagShown)
        M.frame:HookScript("OnHide", BagHidden)
    end
    Finance.enabled = M.active
    SyncEvents()
    Finance.Refresh()
    Gold.SetHistoryRecording(M.active and M.config.showGoldHistory == true or false)
end

function Finance.Pause()
    Finance.paused = true
    SyncEvents()
end

function Finance.Resume()
    Finance.paused = false
    SyncEvents()
end

function Finance.Disable()
    Finance.enabled, Finance.paused, Finance.recording, Finance.watchingCurrency = false, false, false, false
    Finance.observed = nil
    if Finance.events then Finance.events:UnregisterAllEvents() end
    if Finance.button then Finance.button:Hide() end
    if Finance.window then Finance.window:Hide() end
    Gold.SetHistoryRecording(false)
end
