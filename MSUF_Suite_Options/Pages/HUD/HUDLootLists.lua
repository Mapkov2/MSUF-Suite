local _, P = ...
-- The Filtered loot notice tab's two item lists (Suite pattern v2, HUD page): the inspector rows of itemIDs
-- (the items that show a notice; empty = every item of the chosen quality and type) and itemGoals (item
-- ID:amount pairs: these items always show a notice with their count). Registry flag editor = "lootItems" /
-- "lootGoals" (HUDRegistryData2.lua); this file adds the two row builders to the tab's editor rows at load.
-- A row: the setting's name, an "Item ID or link" field (goals: and the amount) with Add, a strip that takes
-- an item dropped from the bags (or held on the cursor), the reason an entry was refused, then one line per
-- item: icon, name in its quality color and the ID (goals: the amount field), Remove. A name may load late:
-- the list asks the client (P.ReminderEditor.Identity) and repaints on ITEM_DATA_LOAD_RESULT while shown.
-- Every add, remove or amount change is one P.Set: one undo step. The field carries the setting's search
-- identity, so MSUF's search and the page search land on it as on any setting row.
-- The runtime reads the same text (MSUF_Suite_QualityOfLife/Loot/LootToastFilter.lua: S.QoLParseIDs and
-- ReadGoals, 100 entries each).
--   P.HUDLootLists.Parse(goals, text) -> { { id =, amount = } }; Format(goals, entries) -> text
--   P.HUDLootLists.ItemID(text) -> id | nil, reason; Add(goals, id, amount) / Remove(goals, id) /
--     SetAmount(id, amount) -> ok, reason
-- Performance: built once per inspector panel; paints on the page refresh and on item data of listed IDs.
local Lists = {}
P.HUDLootLists = Lists
local T, Tr, HM, M = P.T, P.Tr, P.HM, P.M
local Public = P.Suite.Public
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local floor = math.floor
local ID, PAGE = "lootToastFilter", "suite_hud"
local KIND_ITEMS, KIND_GOALS = "lootItems", "lootGoals"
local KEYS = { [false] = "itemIDs", [true] = "itemGoals" }
-- The runtime's limits: 100 entries, item IDs below 10000000 (S.QoLParseIDs), goal IDs up to 2^31 - 1 and
-- amounts 1 to 1000000 (ReadGoals).
local MAX_ENTRIES, MAX_ID, MAX_GOAL_ID, MAX_AMOUNT = 100, 9999999, 2147483647, 1000000
local LINE, ICON, BUTTON, AMOUNT, GAP = 24, 20, 64, 56, 6
local EMPTY = {
    [false] = "No items listed: every item of the chosen quality and type shows a notice.",
    [true] = "No loot goals: add an item and the amount you want to collect.",
}

------------------------------------------------------------------ model
local function WholeIn(value, low, high)
    value = tonumber(value)
    if value and value >= low and value <= high and value == floor(value) then return value end
end

-- The stored text as the runtime reads it: IDs separated by commas, spaces or semicolons; goals as
-- "ID:amount" pairs separated by commas, semicolons or new lines (a repeated goal keeps its last amount).
-- Broken entries and repeats are left out.
function Lists.Parse(goals, text)
    local entries, byId = {}, {}
    if type(text) ~= "string" or not Public(text) then return entries end
    for token in text:gmatch(goals and "[^,;\n]+" or "[^,%s;]+") do
        local id, amount
        if goals then
            id, amount = token:match("^%s*(%d+)%s*:%s*(%d+)%s*$")
            id, amount = WholeIn(id, 1, MAX_GOAL_ID), WholeIn(amount, 1, MAX_AMOUNT)
            if not amount then id = nil end
        else
            id = WholeIn(token:match("^(%d+)$"), 1, MAX_ID)
        end
        if id and byId[id] then
            byId[id].amount = amount
        elseif id then
            byId[id] = { id = id, amount = amount }
            entries[#entries + 1] = byId[id]
            if #entries == MAX_ENTRIES then break end
        end
    end
    return entries
end

function Lists.Format(goals, entries)
    local parts = {}
    for index, entry in ipairs(entries) do
        parts[index] = goals and (entry.id .. ":" .. entry.amount) or tostring(entry.id)
    end
    return table.concat(parts, ",")
end

-- The item of a typed ID or a pasted item link: id, or nil and why not.
function Lists.ItemID(text)
    local token = type(text) == "string" and (text:match("item:(%d+)") or text:match("^%s*([%-%d%.]+)%s*$"))
    local number = tonumber(token)
    if not number then return nil, Tr("Enter an item ID or an item link.") end
    local id = WholeIn(number, 1, MAX_ID)
    if not id then return nil, Tr("Item IDs are whole numbers from 1 to %d."):format(MAX_ID) end
    if C_Item.GetItemInfoInstant(id) == nil then return nil, Tr("No item has the ID %d."):format(id) end
    return id
end

local function Full() return Tr("The list holds up to %d items."):format(MAX_ENTRIES) end
local function BadAmount() return Tr("Enter an amount from 1 to %d."):format(MAX_AMOUNT) end

-- One P.Set of the whole list: one undo step.
local function Write(goals, entries)
    local key = KEYS[goals]
    local value = Lists.Format(goals, entries)
    if #value > P.catalog[ID].rules[key].maxLength then return false, Full() end
    local ok, reason = P.Set(ID, key, value)
    return ok ~= false, reason
end

local function Current(goals) return Lists.Parse(goals, P.Get(ID, KEYS[goals])) end

function Lists.Add(goals, id, amount)
    if P.Combat() then return false, Tr("Finish combat before editing the suite") end
    local entries = Current(goals)
    for _, entry in ipairs(entries) do
        if entry.id == id then return false, Tr("This item is already listed.") end
    end
    if #entries >= MAX_ENTRIES then return false, Full() end
    amount = goals and WholeIn(amount, 1, MAX_AMOUNT) or nil
    if goals and not amount then return false, BadAmount() end
    entries[#entries + 1] = { id = id, amount = amount }
    return Write(goals, entries)
end

function Lists.Remove(goals, id)
    if P.Combat() then return false end
    local kept = {}
    for _, entry in ipairs(Current(goals)) do
        if entry.id ~= id then kept[#kept + 1] = entry end
    end
    return Write(goals, kept)
end

function Lists.SetAmount(id, amount)
    amount = WholeIn(amount, 1, MAX_AMOUNT)
    if P.Combat() then return false end
    if not amount then return false, BadAmount() end
    local entries = Current(true)
    for _, entry in ipairs(entries) do
        if entry.id == id then
            if entry.amount == amount then return true end
            entry.amount = amount
            return Write(true, entries)
        end
    end
    return false
end

------------------------------------------------------------------ widgets
local function Box(parent, width, letters)
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, parent, "InputBoxTemplate"))
    box:SetSize(width, 20)
    box:SetAutoFocus(false)
    box:SetMaxLetters(letters)
    T.SkinEditBox(box)
    HM.SkipHistoryCheckpoint(box)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local function SmallButton(parent, label, width, onClick)
    local button = T.Button(parent, label, width, 20, { noSearch = true, history = false })
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() if not P.Combat() then onClick() end end)
    return button
end

-- The item on the cursor (picked up from the bags), or nil.
local function CursorItem()
    local kind, id, link = GetCursorInfo()
    if kind ~= "item" then return nil end
    return tonumber(id) or tonumber(type(link) == "string" and link:match("item:(%d+)") or nil)
end

local function ItemTip(line)
    local entry = line.entry
    if not entry or P.Suite.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(line, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(entry.id)
    GameTooltip:Show()
end

local function HideTip(line)
    if not P.Suite.Safety.IsForbidden(GameTooltip) and GameTooltip:IsOwned(line) then GameTooltip:Hide() end
end

------------------------------------------------------------------ the row
local Paint

local function Report(state, ok, reason)
    state.message = not ok and reason or nil
    Paint(state)
    return ok
end

-- Add from the field (goals: "ID:amount" in the field, else the amount field).
local function Submit(state)
    if P.Combat() then return end
    local text, amount = state.input:GetText() or "", nil
    if state.goals then
        local item, count = text:match("^%s*(%d+)%s*:%s*(%d+)%s*$")
        if item then text, amount = item, count else amount = state.amount:GetText() end
    end
    local id, reason = Lists.ItemID(text)
    local ok = false
    if id then ok, reason = Lists.Add(state.goals, id, amount) end
    if ok then state.input:SetText("") end
    Report(state, ok, reason)
end

-- An item dropped on the strip (or clicked onto it): the field takes its ID and adds it.
local function Drop(state)
    local id = CursorItem()
    if not id or P.Combat() then return end
    ClearCursor()
    state.input:SetText(tostring(id))
    Submit(state)
end

local function CommitAmount(state, line)
    local entry, box = line.entry, line.amount
    if not entry then return end
    local ok, reason = Lists.SetAmount(entry.id, box:GetText())
    if not ok then box:SetText(tostring(entry.amount)) end
    Report(state, ok, reason)
end

local function Line(state, index)
    local line = state.lines[index]
    if line then return line end
    line = PixelLayoutRegion(CreateFrame("Frame", nil, state.frame))
    line:SetSize(state.width, LINE)
    line:EnableMouse(true)
    line.icon = P.Suite.PrepareIconTexture(line:CreateTexture(nil, "ARTWORK"), true)
    line.icon:SetSize(ICON, ICON)
    line.icon:SetPoint("LEFT", line, "LEFT", 0, 0)
    line.remove = SmallButton(line, "Remove", BUTTON, function()
        if line.entry then Report(state, Lists.Remove(state.goals, line.entry.id)) end
    end)
    line.remove:SetPoint("RIGHT", line, "RIGHT", 0, 0)
    local right = line.remove
    if state.goals then
        line.amount = Box(line, AMOUNT, 7)
        line.amount:SetPoint("RIGHT", line.remove, "LEFT", -GAP, 0)
        line.amount:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        -- Escape keeps the stored amount (the focus loss then writes nothing).
        line.amount:SetScript("OnEscapePressed", function(self)
            if line.entry then self:SetText(tostring(line.entry.amount)) end
            self:ClearFocus()
        end)
        line.amount:SetScript("OnEditFocusLost", function() CommitAmount(state, line) end)
        right = line.amount
    end
    line.idText = T.Font(line, "GameFontHighlightSmall", "", T.colors.muted)
    line.idText:SetPoint("RIGHT", right, "LEFT", -GAP, 0)
    line.name = T.Font(line, "GameFontHighlightSmall", "", T.colors.text)
    line.name:SetPoint("LEFT", line.icon, "RIGHT", GAP, 0)
    line.name:SetPoint("RIGHT", line.idText, "LEFT", -GAP, 0)
    line.name:SetJustifyH("LEFT")
    line.name:SetWordWrap(false)
    line:SetScript("OnEnter", ItemTip)
    line:SetScript("OnLeave", HideTip)
    state.lines[index] = line
    return line
end

-- Icon, name in the item's quality color ("Loading item…" until the client has it) and the ID.
local function PaintLine(state, line, entry, usable)
    local rebound = not line.entry or line.entry.id ~= entry.id
    line.entry = entry
    local name, icon = P.ReminderEditor.Identity({ kind = "item", id = entry.id })
    line.icon:SetTexture(icon)
    local loaded = name ~= tostring(entry.id)
    local color = T.colors.muted
    if loaded then
        local quality = C_Item.GetItemQualityByID(entry.id)
        local r, g, b = C_Item.GetItemQualityColor(Public(quality) and tonumber(quality) or 1)
        color = Public(r) and { r, g, b } or T.colors.text
    end
    P.SetTranslatedText(line.name, loaded and name or Tr("Loading item…"))
    line.name:SetTextColor(color[1], color[2], color[3])
    P.SetTranslatedText(line.idText, tostring(entry.id))
    line.remove:SetEnabled(usable)
    if line.amount then
        line.amount:EnableMouse(usable)
        -- A repaint keeps the amount being typed, but never carries it to another item.
        if rebound or not line.amount:HasFocus() then line.amount:SetText(tostring(entry.amount)) end
    end
end

-- Names the client loads later repaint the list while it shows.
local function WatchItems(state)
    local watcher = CreateFrame("Frame", nil, state.frame)
    local function Listen(self) self:RegisterEvent("ITEM_DATA_LOAD_RESULT") end
    watcher:SetScript("OnShow", Listen)
    watcher:SetScript("OnHide", watcher.UnregisterAllEvents)
    watcher:SetScript("OnEvent", function(_, _, itemID, success)
        if not (Public(itemID) and Public(success)) or success ~= true then return end
        for _, entry in ipairs(state.entries) do
            if entry.id == itemID then return Paint(state) end
        end
    end)
    if watcher:IsVisible() then Listen(watcher) end
    state.watcher = watcher
end

-- The row grows and shrinks with its list: the All settings panel places its rows again.
local function Resize(state, bottom)
    local before, row = state.bottom, state.row
    state.bottom = bottom
    if before == nil or before == bottom or row.height == nil then return end
    row.height = math.max(24, row.height + before - bottom)
    row.frame:SetHeight(row.height)
    local mod = P.EditorRegistry.Modules()[ID]
    local panel = state.ui and mod.allSettings.Current(state.ui)
    if panel and panel.rowByKey[state.rule.key] == row and panel.frame:IsVisible() then
        mod.allSettings.Layout(state.ui, panel)
    end
end

Paint = function(state)
    local entries = Current(state.goals)
    state.entries = entries
    local usable = P.RuleEnabled(ID, state.rule) == true
    state.frame:SetAlpha(usable and 1 or .55)
    state.input:EnableMouse(usable)
    if state.amount then state.amount:EnableMouse(usable) end
    state.add:SetEnabled(usable)
    state.drop:EnableMouse(usable)
    local message = state.message or ""
    P.SetTranslatedText(state.status, message)
    state.status:SetShown(message ~= "")
    local y = state.statusTop - (message ~= "" and math.ceil(state.status:GetStringHeight() or 14) + 6 or 0)
    state.empty:ClearAllPoints()
    state.empty:SetPoint("TOPLEFT", state.frame, "TOPLEFT", 16, y)
    state.empty:SetShown(#entries == 0)
    if #entries == 0 then y = y - math.ceil(state.empty:GetStringHeight() or 14) - 4 end
    for index, entry in ipairs(entries) do
        local line = Line(state, index)
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", state.frame, "TOPLEFT", 16, y)
        PaintLine(state, line, entry, usable)
        line:Show()
        y = y - LINE
    end
    for index = #entries + 1, #state.lines do
        state.lines[index].entry = nil
        state.lines[index]:Hide()
    end
    Resize(state, y)
end

-- The strip an item from the bags is dropped on (or clicked onto while held).
local function DropStrip(state, y)
    local strip = T.Panel(state.frame, nil, T.colors.panel2 or T.colors.panel, T.colors.borderSoft)
    strip:SetPoint("TOPLEFT", state.frame, "TOPLEFT", 16, y)
    strip:SetSize(state.width, 24)
    strip:EnableMouse(true)
    local label = T.Font(strip, "GameFontHighlightSmall", "Drop an item here", T.colors.muted)
    label:SetPoint("CENTER", strip, "CENTER", 0, 0)
    local function Take() Drop(state) end
    local function Tint(color) label:SetTextColor(color[1], color[2], color[3]) end
    strip:SetScript("OnReceiveDrag", Take)
    strip:SetScript("OnMouseUp", Take)
    strip:SetScript("OnEnter", function() if CursorItem() then Tint(T.colors.accent) end end)
    strip:SetScript("OnLeave", function() Tint(T.colors.muted) end)
    return strip
end

-- The field (goals: and the amount), Add and the drop strip under the setting's name.
local function Composer(state, y)
    local frame = state.frame
    local input = Box(frame, state.width - BUTTON - GAP - (state.goals and AMOUNT + GAP or 0), 255)
    input:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, y)
    input:SetScript("OnEnterPressed", function() Submit(state) end)
    input:HookScript("OnTextChanged", function(_, typed) if typed and state.message then Report(state, true) end end)
    input.editBox, state.input = input, input
    P.SetTextPlaceholder(input, "Item ID or link (e.g. 4304)")
    local last = input
    if state.goals then
        state.amount = Box(frame, AMOUNT, 7)
        state.amount:SetPoint("LEFT", input, "RIGHT", GAP, 0)
        state.amount:SetScript("OnEnterPressed", function() Submit(state) end)
        P.SetTextPlaceholder(state.amount, "Amount")
        last = state.amount
    end
    state.add = SmallButton(frame, "Add", BUTTON, function() Submit(state) end)
    state.add:SetPoint("LEFT", last, "RIGHT", GAP, 0)
    state.drop = DropStrip(state, y - 26)
    state.statusTop = y - 56
end

-- One list row of the inspector (EditorSettingRows builder: env, row, spec -> the row's bottom y).
local function Build(goals, env, row, spec)
    local key = spec.keys[1]
    local rule = P.catalog[ID].rules[key]
    local frame, width = row.frame, env.controlWidth
    local state = { goals = goals, rule = rule, row = row, ui = env.ui, frame = frame, width = width, lines = {},
        entries = {} }
    row.lootList = state -- the list's widgets and lines, for its contract (suite_hud_loot_lists_contract.lua)
    row.label = P.Text(frame, rule.label, 16, -4, width)
    Composer(state, -4 - math.max(14, math.ceil(row.label:GetStringHeight() or 0)) - 6)
    -- The setting's search identity is the field's: a search hit or exact link lands on it.
    M.RegisterControlMetadata(state.input, P.Meta(PAGE, ID, key, "setting", env.sectionId), rule.label, "textinput")
    for _, widget in ipairs({ state.input, state.add, state.drop }) do row.widgets[#row.widgets + 1] = widget end
    if state.amount then row.widgets[#row.widgets + 1] = state.amount end
    state.status = P.Text(frame, "", 16, state.statusTop, width, T.colors.danger or T.colors.muted)
    state.empty = P.Text(frame, EMPTY[goals], 16, state.statusTop, width, T.colors.muted)
    WatchItems(state)
    M.TrackRefresh(env.ctx, function() Paint(state) end)
    Paint(state)
    return state.bottom
end

------------------------------------------------------------------ quality
-- Minimum item quality (registry flag editor = "quality"): the game's own quality names (ITEM_QUALITY<n>_DESC:
-- Poor .. Artifact) in a dropdown, the stored number unchanged; the row keeps its rule's gates and search identity.
function Lists.QualityChoices(rule)
    local values = {}
    local names = { [0] = ITEM_QUALITY0_DESC, ITEM_QUALITY1_DESC, ITEM_QUALITY2_DESC, ITEM_QUALITY3_DESC,
        ITEM_QUALITY4_DESC, ITEM_QUALITY5_DESC, ITEM_QUALITY6_DESC, ITEM_QUALITY7_DESC }
    for quality = rule.min, rule.max do
        values[#values + 1] = { value = quality, text = names[quality] or tostring(quality), translate = false }
    end
    return values
end

-- The dropdown's row data (also the Basics view's row: HUDPageAdapter BasicsRows.quality) and its rule.
function Lists.QualityRow(key, section)
    local rule = P.catalog[ID].rules[key]
    local data = P.RuleRow(PAGE, ID, rule, nil, section)
    data.kind, data.values = "dropdown", function() return Lists.QualityChoices(rule) end
    data.previewModule, data.previewKey = ID, function() return key end
    return data, rule
end

local function Quality(env, row, spec)
    local data, rule = Lists.QualityRow(spec.keys[1], env.sectionId)
    local built = { rows = { data }, pending = { rule }, strings = {} }
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { rule }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y
end

------------------------------------------------------------------ registration
-- The tab's editor rows take the three builders (registry flag editor = "lootItems" / "lootGoals" / "quality").
local rows = P.EditorShell.Module(ID).rows
rows.EDITORS[KIND_ITEMS] = function(env, row, spec) return Build(false, env, row, spec) end
rows.EDITORS[KIND_GOALS] = function(env, row, spec) return Build(true, env, row, spec) end
rows.EDITORS.quality = Quality
