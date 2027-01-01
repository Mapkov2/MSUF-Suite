local _, P = ...
local NS, S, Model = P.NS, P.Suite, P.InventoryModel
local Editor = { selected = 1, rows = {} }
P.InventoryEditor = Editor
local Refresh

local function CloseRuleBuilder()
    if P.QueryEditor.target == Editor.rule then P.QueryEditor.Close() end
end

function Editor.Hide()
    if not Editor.open then return end
    Editor.profile, Editor.open = nil, nil
    CloseRuleBuilder()
    Editor.frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
    NS.Registry.RemoveListener(Editor)
    P.BagTabSelection.HideList(Editor)
    -- OnHide also runs when a parent hides and the window itself is still shown.
    if Editor.frame:IsShown() then Editor.frame:Hide() end
end

local function ProfileChanged(_, domain)
    if domain == "profile" then Editor.Hide() end
end

local function Label(parent, text, x, y)
    local label = P.GridView.Font(parent, 12)
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(S.Text(text))
    return label
end

local function Input(parent, x, y, width)
    return P.BagWidgets.Input(parent, x, y, width)
end

local function Action(parent, text, x, y, width, callback)
    local button = P.BagWidgets.Button(parent, text, width, callback, 24)
    button:SetPoint("TOPLEFT", x, y)
    return button
end

local function CurrentSession()
    if Editor.open and Editor.profile == NS.DB and not NS.InCombat() then return true end
    Editor.Hide()
    return false
end

-- The saved categories, or the pins as one category.
local function Load()
    if not Editor.editPins then return Model.DecodeCategories(S.Config("bags").customCategories) end
    local state, items = S.ModuleState("bags"), {}
    for id, enabled in pairs(P.InventoryIndex.PinOwner(state, S.Config("bags").personalPins).pinned or {}) do items[id] = enabled end
    return { { name = S.Text("Pinned items"), enabled = true, items = items } }
end

local function SameRule(shown, saved)
    return shown and saved and shown.name == saved.name and shown.query == saved.query
end

-- Sidebar drops and the settings write the same list while the window is
-- open: every action starts from the saved one. Returns it with its selected
-- category, or nothing when that one is gone (the window then shows the list).
local function Current()
    if not CurrentSession() then return end
    if Editor.editPins and Editor.pinOwner ~= (S.Config("bags").personalPins == true) then
        Refresh()
        return
    end
    local list, shown = Load(), Editor.categories[Editor.selected]
    local saved = list[Editor.selected]
    if not shown or SameRule(shown, saved) then return list, saved end
    Refresh(nil, false, list)
end

local function SamePins(current, pins)
    if not current then return not next(pins) end
    for id in pairs(pins) do if current[id] ~= true then return false end end
    for id in pairs(current) do if not pins[id] then return false end end
    return true
end

local function Store(list)
    if not CurrentSession() then return false end
    if Editor.editPins then
        local state = S.ModuleState("bags")
        if not state then return false end
        local config = S.Config("bags")
        local owner = P.InventoryIndex.PinOwner(state, config.personalPins)
        local pins = list[1] and list[1].items or {}
        if SamePins(owner.pinned, pins) then return true end
        owner.pinned = pins
        P.InventoryControls.PinsChanged(config)
        return true
    end
    local encoded = Model.EncodeCategories(list)
    if encoded then return S.Set("bags", "customCategories", encoded) end
    Editor.status:SetText(S.Text("Category data is full. Remove unused item IDs first."))
    return false
end

local function Select(button)
    Editor.animateSelection = true
    Refresh(button.index)
end

local function ItemText(items)
    local ids = {}
    for id, enabled in pairs(items) do if enabled then ids[#ids + 1] = id end end
    table.sort(ids)
    return table.concat(ids, ", ")
end

Refresh = function(index, keepDraft, loaded)
    local previous = Editor.categories and Editor.categories[Editor.selected]
    Editor.status:SetText("")
    Editor.pinOwner = Editor.editPins and (S.Config("bags").personalPins == true)
    Editor.categories = loaded or Load()
    index = Editor.editPins and 1 or math.min(math.max(index or Editor.selected, 1), #Editor.categories)
    local category = Editor.categories[index]
    -- Save and move keep the draft, add and delete replace it. Otherwise compare the saved rule.
    if keepDraft == nil then keepDraft = index == Editor.selected and SameRule(previous, category) end
    if not keepDraft then CloseRuleBuilder() end
    Editor.selected = index
    for i = 1, #Editor.rows do Editor.rows[i]:Hide() end
    for i = 1, #Editor.categories do
        local row = Editor.rows[i]
        if not row then
            row = P.GridView.Button(Editor.child, "", 332, Select, 24)
            row:SetPoint("TOPLEFT", 0, -(i - 1) * 27)
            row.bagNavigation = true
            row:SetFrameLevel(Editor.child:GetFrameLevel() + 1)
            Editor.rows[i] = row
        end
        row.index = i
        row:SetText(Editor.categories[i].name)
        row:Show()
    end
    Editor.child:SetHeight(math.max(27, #Editor.categories * 27))
    P.BagWidgets.UpdateScroll(Editor.scroll)
    P.BagTabSelection.List(Editor, Editor.child, Editor.rows, Editor.selected, S.Config("bags"), Editor.animateSelection)
    Editor.animateSelection = false
    Editor.name:SetText(category and category.name or "")
    Editor.items:SetText(category and ItemText(category.items) or "")
    Editor.rule:SetText(category and category.query or "")
    Editor.rule:SetEnabled(not Editor.editPins)
    Editor.enabled:SetChecked(not category or category.enabled)
    Editor.save:SetEnabled(category ~= nil)
    Editor.remove:SetEnabled(category ~= nil)
    Editor.up:SetEnabled(Editor.selected > 1)
    Editor.down:SetEnabled(category ~= nil and Editor.selected < #Editor.categories)
    Editor.add:SetEnabled(not Editor.editPins)
    Editor.name:SetEnabled(not Editor.editPins)
    Editor.enabled:SetEnabled(not Editor.editPins)
end

local function AddCategory(query)
    if NS.InCombat() or Editor.editPins then return end
    local list = Load()
    if #list >= 24 then return end
    list[#list + 1] = { name = S.Text("New category"), enabled = true, items = {}, query = query }
    if Store(list) then
        Refresh(#list, false)
        Editor.name:SetFocus()
        Editor.name:HighlightText()
    end
end

local function NewCategory() AddCategory() end

-- The typed items plus what drops changed since the window read the list.
local function KeepDrops(items, shown, saved)
    for id in pairs(saved) do if not shown[id] then items[id] = true end end
    for id in pairs(shown) do if not saved[id] then items[id] = nil end end
end

local function SaveCategory()
    local list, category = Current()
    if not category then return end
    local shown = Editor.categories[Editor.selected]
    local name = Editor.name:GetText():gsub("[\r\n]", " ")
    if not name:find("%S") then
        Editor.status:SetText(S.Text("Enter a category name."))
        return
    end
    local input, count = Editor.items:GetText(), 0
    local invalid = input:find("[^%d, ]")
    for value in input:gmatch("%d+") do
        count = count + 1
        if tonumber(value) <= 0 or tonumber(value) >= 2147483647 or count > 500 then invalid = true end
    end
    local typed = not invalid and Model.DecodeCategories("1|x|" .. input)[1]
    if typed then KeepDrops(typed.items, shown.items, category.items) end
    if not typed or Model.CountItems(typed) > Model.CATEGORY_ITEMS then
        Editor.status:SetText(S.Text("Use up to 500 positive item IDs, separated by commas."))
        return
    end
    local query = P.InventorySearch.Query(Editor.rule):match("^%s*(.-)%s*$")
    local compiled, why = NS.InventoryRules.Compile(query)
    if not compiled then
        Editor.status:SetText(S.Text(why))
        return
    end
    -- A rule of blanks is no rule: it would take every item.
    if not NS.InventoryRules.HasTerms(compiled) then query = nil end
    category.query = not Editor.editPins and query or nil
    category.name, category.items = name, typed.items
    local enabled = Editor.enabled:GetChecked() == true
    if enabled ~= shown.enabled then category.enabled = enabled end
    if Store(list) then Refresh(Editor.selected, true) end
end

local function RemoveCategory()
    local index = Editor.selected
    local target = Editor.categories[index]
    if not CurrentSession() or not target then return end
    local function Commit()
        -- A reopened editor owns a new draft. Ignore the old answer without closing it.
        if Editor.categories[index] ~= target then return end
        local list = Current()
        if not list then return end
        table.remove(list, index)
        if Store(list) then Refresh(index, false) end
    end
    local label = tostring(target.name or "")
    S.Confirm("bags-delete-category", {
        text = "%s",
        text_arg1 = S.Text("Delete category \"%s\"? Items inside are never deleted."):format(label),
        callback = Commit,
        acceptText = S.Text("Delete"),
        cancelText = S.Text("Cancel"),
    })
end

local function MoveCategory(button)
    local list, from = Current(), Editor.selected
    local to = from + button.delta
    if not list or not list[to] then return end
    list[from], list[to] = list[to], list[from]
    if Store(list) then
        Refresh(to, true)
    end
end

local function Create()
    local frame = P.BagWidgets.Window("MSUFSuiteBagCategories", 410, 566, S.Text("Bag categories"))
    Editor.frame = frame
    frame:HookScript("OnHide", Editor.Hide)
    frame:SetScript("OnEvent", Editor.Hide)
    Label(frame, "Name", 18, -40)
    Editor.name = Input(frame, 24, -61, 357)
    Editor.name:SetMaxLetters(64)
    Editor.name:SetMaxBytes(65)
    Label(frame, "Item IDs (or drop items onto the sidebar)", 18, -93)
    Editor.items = Input(frame, 24, -115, 357)
    Editor.items:SetMaxLetters(5500)
    Editor.enabled = P.BagWidgets.Check(frame, 15, -147, "Show this category")
    P.InventorySearch.RuleControls(Editor, Label, Input, Action)
    Editor.save = Action(frame, "Save", 18, -245, 80, SaveCategory)
    Editor.add = Action(frame, "New", 104, -245, 80, NewCategory)
    Editor.remove = Action(frame, "Delete", 190, -245, 80, RemoveCategory)
    Editor.up = Action(frame, "Up", 278, -245, 50, MoveCategory)
    Editor.up.delta = -1
    Editor.down = Action(frame, "Down", 333, -245, 59, MoveCategory)
    Editor.down.delta = 1
    Editor.scroll, Editor.child = P.BagWidgets.Scroll(frame, 340)
    Editor.scroll:SetPoint("TOPLEFT", 20, -286)
    Editor.scroll:SetPoint("BOTTOMRIGHT", -40, 62)
    Label(frame, "Deleting a category never deletes its items.", 18, -512)
    Editor.status = Label(frame, "", 18, -530)
    Editor.status:SetWidth(375)
    Editor.status:SetTextColor(1, 0.55, 0.2)
end

function Editor.Show(pinned, index, rename)
    if NS.InCombat() or not UIParent:IsVisible() then return end
    local keepDraft
    if Editor.open and Editor.editPins ~= (pinned == true) then keepDraft = false end
    Editor.editPins = pinned == true
    if not Editor.frame then Create() end
    if not Editor.open then
        Editor.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        NS.Registry.AddListener(Editor, ProfileChanged)
    end
    Editor.profile, Editor.open = NS.DB, true
    Refresh(index, keepDraft)
    Editor.frame:Show()
    P.BagWidgets.RaiseWindow(Editor.frame)
    if rename and Editor.categories[Editor.selected] then
        Editor.name:SetFocus()
        Editor.name:HighlightText()
    end
end

function S.OpenBagCategoryEditor()
    Editor.Show()
end

function Editor.ShowPinned()
    Editor.Show(true)
end

function Editor.FromSearch(query)
    if NS.InCombat() then return end
    local compiled = NS.InventoryRules.Compile(query)
    if not compiled or not NS.InventoryRules.HasTerms(compiled) then return end
    Editor.Show()
    if Editor.open then AddCategory(query) end
end
