local _, P = ...
local NS, S = P.NS, P.Suite
local Search = {}
P.InventorySearch = Search
local Saved = P.SavedSearches
local PRESETS = {
    { "All items", "" }, { "Equipment", "is:equipment" }, { "Junk", "quality=0" },
    { "Rare equipment", "is:equipment quality=3" }, { "Epic equipment", "is:equipment quality=4" },
    { "Unbound items", "!is:bound" }, { "Quest items", "is:quest" },
    { "Bind on Equip", "is:boe" }, { "Warbound items", "is:warbound | is:wue" },
}

-- A saved search is the player's own text; the menu would read a "|" in it as
-- an escape code.
local function Shown(text)
    return (text:gsub("|", "||"))
end

-- EditBox escapes typed pipes. Presets and the visual builder use single pipes.
function Search.Query(edit)
    local text = S.PublicText(edit:GetText()) or ""
    if not text:find("||", 1, true) then return text end
    return (text:gsub("||", "|"))
end

local function Apply(edit, text)
    if edit:IsShown() and not NS.IsCombatLocked() then edit:SetText(text) end
end

-- Saved searches: apply one, save what the box holds now, or remove one.
local function AddSaved(menu, edit)
    local state = S.ModuleState("bags")
    if not state then return end
    local list = Saved.List(state)
    menu:CreateDivider()
    if #list > 0 then
        menu:CreateTitle(S.Text("Saved searches"))
        for i = 1, #list do
            local text = list[i]
            menu:CreateButton(Shown(text), function() Apply(edit, text) end)
        end
    end
    local save = menu:CreateButton(S.Text("Save this search"), function() Saved.Add(list, Search.Query(edit)) end)
    save:SetEnabled((Saved.CanAdd(list, Search.Query(edit))))
    if #list > 0 then
        local remove = menu:CreateButton(S.Text("Remove a saved search"))
        for i = 1, #list do remove:CreateButton(Shown(list[i]), function() Saved.Remove(list, i) end) end
    end
end

-- A recorded inventory (OfflineInventory.lua) is shown only: nothing moves.
local function Recorded(view)
    return view == P.InventoryView and P.BagOffline.Active()
end

local function MatchScope(view)
    if not view.context.transactions or view.context.query ~= view.smartQuery or Recorded(view) then return false end
    local selected = view.selected
    if view == P.InventoryView and selected ~= nil and selected ~= "all" then
        local c = P.BagsModule.config
        if c.inventoryView ~= NS.BagsView.CATEGORIES or c.collapseCategorySidebar then return false end
    end
    if selected == "keyring" then return false end
    if view.renderedTab then return view.context.selected == "all" and selected == "tab:" .. view.renderedTab end
    if selected ~= view.context.selected then return false end
    if selected and selected ~= "all" then return true end
    return view.smartQuery and view.smartQuery:find("%S") and NS.InventoryRules.HasTerms(view.model.queryRule)
end

local function TransferSource(view, transfer)
    if not transfer or not MatchScope(view) then return end
    local ready, bankType = transfer:CanBatch()
    if not ready then return end
    local selected = view.selected
    if view ~= P.InventoryView then
        local mode = view.modeButton and view.modeButton.mode or P.BagsModule.config.bankView
        if mode == NS.BagsBankView.CHARACTER and bankType ~= Enum.BankType.Character
            or mode == NS.BagsBankView.WARBANK and bankType ~= Enum.BankType.Account then return end
        local tab = view.renderedTab
        if tab then
            local container = view.index.containers[tab]
            if selected == "tab:" .. tab and container and container.bankType == bankType then return bankType end
            return
        end
    end
    return bankType
end

local function MatchingStacks(view, bankType)
    local items = {}
    local all = view.selected == nil or view.selected == "all" or view.renderedTab ~= nil
    for _, group in ipairs(view.model.groups) do
        if group.visible then
            for _, row in ipairs(group.rows) do
                local item = row.item
                if item.itemID and row.stacks == 1 and (not all or not row.alias)
                    and (bankType == nil or item.bankType == bankType) then items[#items + 1] = item end
            end
        end
    end
    return items
end

local function TransferMatches(view, transfer, direction, bankType)
    if not view.frame:IsVisible() or NS.InCombat() or TransferSource(view, transfer) ~= bankType then return end
    transfer:Batch(MatchingStacks(view, direction == "withdraw" and bankType or nil), direction)
end

local function QuickAction(view)
    if NS.InCombat() or not S.instances then return end
    local transfer = S.instances.bankTransfer
    local bankType = TransferSource(view, transfer)
    if bankType then return view == P.InventoryView and "deposit" or "withdraw", transfer, bankType end
    local vendor = S.instances.lootVendorRules
    if view == P.InventoryView and vendor and MatchScope(view) and vendor:CanSellMatches() then return "sell", vendor end
end

local function ClickQuick(button)
    local view = button.searchView
    if not view.frame:IsVisible() then return end
    local action, owner, bankType = QuickAction(view)
    if not action or action ~= button.searchAction or bankType ~= button.searchBankType then return end
    if action == "sell" then
        owner:SellMatches(MatchingStacks(view))
    else
        TransferMatches(view, owner, action, bankType)
    end
end

local QUICK_LABEL = { deposit = "Deposit matching stacks", withdraw = "Withdraw matching stacks", sell = "Sell marked items" }

function Search.UpdateQuickAction(view)
    local action, _, bankType = QuickAction(view)
    local button = view.transferButton
    local shown = button and button:IsShown() or false
    if not action then
        if shown then button:Hide() end
    else
        if not button then
            button = P.GridView.Button(view.searchParent, "", 22, ClickQuick)
            button.searchView = view
            button:SetPoint("RIGHT", view.filterButton, "LEFT", -6, 0)
            view.transferButton = button
        end
        if button.searchAction ~= action then
            button.bagTool = QUICK_LABEL[action]
            button:SetText(action == "sell" and "$" or action == "deposit" and ">" or "<")
        end
        button.searchAction, button.searchBankType = action, bankType
        if not shown then button:Show() end
    end
    local visible = action ~= nil
    if shown == visible then return false end
    if view.searchPlace then view.searchPlace(view.smartSearch, view.filterButton, visible and button or nil) end
    return true
end

local function AddInventoryTools(menu, button, view)
    local isBag = view == P.InventoryView
    local direction = isBag and "deposit" or "withdraw"
    local transfer = S.instances and S.instances.bankTransfer
    local bankType = TransferSource(view, transfer)
    if bankType then
        local label = S.Text(isBag and "Deposit matching stacks" or "Withdraw matching stacks")
        local selected, query, profile = view.selected, view.smartQuery, NS.DB
        menu:CreateButton(label, function()
            if selected == view.selected and query == view.smartQuery and profile == NS.DB then
                TransferMatches(view, transfer, direction, bankType)
            end
        end)
    end
    local archive = S.InventoryArchive
    if archive and archive.active then
        menu:CreateButton(S.Text("Inventory archive"), function()
            if archive.active then archive:Browse(isBag and "bags" or "bank") end
        end)
    end
    if isBag and not Recorded(view) then
        menu:CreateButton(S.Text("Sort bag slots"), function() P.InventoryActions.SortMenu(button) end)
    end
    if isBag or archive and archive.active or bankType then menu:CreateDivider() end
    if isBag and P.BagOffline.AddMenu(menu) then menu:CreateDivider() end
end

function Search.Menu(button, edit, view)
    P.BagFilterMenu.Show(button, function(_, menu)
        if view then AddInventoryTools(menu, button, view) end
        if not edit:IsShown() then return end
        menu:CreateButton(S.Text("Build search visually"), function()
            if edit:IsShown() then P.QueryEditor.Open(edit) end
        end)
        menu:CreateTitle(S.Text("Smart search presets"))
        for i = 1, #PRESETS do
            local preset = PRESETS[i]
            menu:CreateButton(S.Text(preset[1]), function() Apply(edit, preset[2]) end)
        end
        AddSaved(menu, edit)
        local query = Search.Query(edit)
        local compiled = NS.InventoryRules.Compile(query)
        local create = menu:CreateButton(S.Text("Create category from this search"), function() P.InventoryEditor.FromSearch(query) end)
        create:SetEnabled(compiled ~= nil and NS.InventoryRules.HasTerms(compiled)
            and #P.InventoryModel.DecodeCategories(S.Config("bags").customCategories) < 24)
    end)
end

-- Where the bag view puts the box and its Filters button.
local function PlaceInBag(edit, button)
    edit:SetPoint("TOPLEFT", 18, -91)
    edit:SetPoint("TOPRIGHT", -104, -91)
    button:SetPoint("TOPRIGHT", -12, -91)
end

-- The smart search box of a view: its text lands in view.smartQuery and
-- request() asks for a new pass. parent and place default to the bag view's
-- chrome and position; the bank view passes its own.
function Search.Create(view, request, parent, place)
    parent = parent or view.chrome
    view.searchParent, view.searchPlace, view.transferButton = parent, place, nil
    local edit = P.ChildFrame("EditBox", parent, "InputBoxInstructionsTemplate")
    edit:SetHeight(23)
    edit:SetAutoFocus(false)
    edit:SetMaxBytes(512)
    edit.Instructions:SetText(S.Text("Smart search: name, quality>=3, !is:bound"))
    -- Each view checks its native frames before rendering. Safe bag layouts
    -- can filter immediately; protected/bank layouts retain the query for later.
    edit:SetScript("OnTextChanged", function(self)
        local query = Search.Query(self)
        -- This replaces the template's InputBoxInstructions_OnTextChanged
        -- (Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua), which hid the hint.
        self.Instructions:SetShown(query == "")
        local compiled = NS.InventoryRules.Compile(query)
        self:SetTextColor(1, compiled and 1 or .4, compiled and 1 or .3)
        view.model.typedQuery, view.model.typedRule = query, compiled
        view.smartQuery, view.scroll = query, 0
        request()
    end)
    edit:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    local button = P.GridView.Button(parent, "Filters", 80, function(self) Search.Menu(self, edit, view) end)
    place = place or PlaceInBag
    place(edit, button)
    view.smartSearch, view.filterButton = edit, button
end

function Search.RefreshBagVisibility(view, hidden)
    local edit = view.smartSearch
    if edit:IsShown() == not hidden then return end
    if hidden then
        if P.BagFilterMenu.owner == view.filterButton then P.BagFilterMenu.Close() end
        if P.QueryEditor.target == edit then P.QueryEditor.Close() end
        edit:ClearFocus()
        if S.PublicText(edit:GetText()) then edit:SetText("") end
        -- A hidden edit box may not deliver OnTextChanged until it shows again.
        if view.smartQuery and view.smartQuery ~= "" then
            view.model.typedQuery, view.model.typedRule = nil, nil
            view.smartQuery, view.scroll = "", 0
            edit.Instructions:Show()
            edit:SetTextColor(1, 1, 1)
        end
    end
    edit:SetShown(not hidden)
    view.filterButton:SetText(hidden and S.Text("Tools") or S.Text("Filters"))
end

function Search.RuleControls(editor, label, input, action)
    label(editor.frame, "Automatic rule (optional)", 18, -176)
    editor.rule = input(editor.frame, 24, -197, 263)
    editor.rule:SetMaxBytes(512)
    action(editor.frame, "Filters", 300, -197, 90, function(self) Search.Menu(self, editor.rule) end)
end
