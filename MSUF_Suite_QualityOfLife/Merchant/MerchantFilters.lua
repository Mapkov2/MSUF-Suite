local _, P = ...
local NS, S = P.NS, P.Suite
local Filters = {}
P.MerchantFilters = Filters

-- Indices always refer to the current native stock. Only an active filter
-- needs an index; name edits reuse the category pass and folded labels.
local function MatchesCategory(id, kind)
    if kind == "toy" or kind == "mount" then
        local result
        if kind == "toy" then result = C_ToyBox.GetToyInfo(id)
        else result = C_MountJournal.GetMountFromItem(id) end
        if not S.Public(result) then return nil end
        if S.Finite(result) and result > 0 then return true end
        local cached = C_Item.IsItemDataCachedByID(id)
        if S.Public(cached) and cached then return false end
    else
        local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
        if not S.Finite(class) then return nil end
        if type(kind) == "number" then
            if class ~= Enum.ItemClass.Armor then return false end
            if S.Finite(sub) then return sub == kind end
        else
            return class == Enum.ItemClass[kind]
        end
    end
    return nil -- unreadable or still loading
end

-- Only show confirmed category matches. The item event rebuilds this index.
local function Include(self, index, kind, known)
    local id = GetMerchantItemID(index)
    if not S.Finite(id) or id < 1 then return kind == nil end
    if kind then
        local match = MatchesCategory(id, kind)
        if match == nil and self.requests:Request(id) then self.filters.waiting = true end
        if not match then return false end
    end
    return not known or not known(index, id)
end

function Filters.Display(info)
    local currency, available = info.currencyID, info.numAvailable
    if S.Finite(currency) and S.Finite(available) then
        local entry = C_CurrencyInfo.GetCurrencyContainerInfo(currency, available)
        if S.Public(entry) and type(entry) == "table" and canaccesstable(entry) then return entry.name, entry.icon, entry.displayAmount end
    end
    return info.name, info.texture, available
end

local function SearchName(self, index)
    local info = C_MerchantFrame.GetItemInfo(index)
    if S.Public(info) and type(info) == "table" and canaccesstable(info) then
        local name = S.PublicText(Filters.Display(info))
        if name then return NS.InventoryRules.Fold(name) end
    end
    if self.requests:Request(GetMerchantItemID(index)) then self.filters.waiting = true end
    -- Keep misses out of the name cache. On the next query, a previously
    -- failed lookup may be readable. Requests are still issued once per visit.
    return nil
end

function Filters.Offers(self, count, known)
    local f = self.filters
    local kind, query = f.kind, f.query
    f.dirty = nil
    if not known and not kind and query == "" then
        self.offerCount = nil
        return count
    end
    if self.offerCount ~= count or f.indexKind ~= kind or f.known ~= known then
        f.waiting, f.matched = false, nil
        local offers = f.offers
        wipe(offers)
        wipe(f.names)
        for i = 1, count do
            if not (known or kind) or Include(self, i, kind, known) then offers[#offers + 1] = i end
        end
        self.offerCount, f.indexKind, f.known = count, kind, known
    end
    if query == "" then return #f.offers, f.offers, f.waiting end
    if f.matched ~= query then
        local matches, names = f.matches, f.names
        wipe(matches)
        for _, index in ipairs(f.offers) do
            local name = names[index]
            if name == nil then
                name = SearchName(self, index)
                names[index] = name
            end
            if name and name:find(query, 1, true) then matches[#matches + 1] = index end
        end
        f.matched = query
    end
    return #f.matches, f.matches, f.waiting
end

local function Changed(self)
    local f = self.filters
    f.clear:SetShown(f.kind ~= nil or f.query ~= "")
    self.offset, f.dirty = 0, true
    if self.active and self.panel:IsVisible() then self.repaint:Request() end
end

local function Select(self, kind, label)
    local f = self.filters
    if f.kind == kind then return end
    f.kind = kind
    f.category:SetText(label)
    Changed(self)
end

local function Menu(self)
    local f = self.filters
    f.search:ClearFocus()
    S.ContextMenu(f.category, function(_, menu)
        local function Add(kind, label)
            menu:CreateButton(label, function()
                if self.active and self.panel:IsVisible() then Select(self, kind, label) end
            end)
        end
        Add(nil, S.Text("All items"))
        Add("Armor", S.Text("Armor"))
        for sub = Enum.ItemArmorSubclass.Cloth, Enum.ItemArmorSubclass.Plate do
            local label = S.PublicText(C_Item.GetItemSubClassInfo(Enum.ItemClass.Armor, sub))
            if label then Add(sub, label) end
        end
        Add("Weapon", S.Text("Weapons"))
        Add("Recipe", S.Text("Recipes"))
        Add("mount", S.Text("Mounts"))
        Add("toy", S.Text("Toys"))
    end)
end

function Filters.Reset(self)
    local f = self.filters
    if not f then return end
    f.search:ClearFocus()
    f.search:SetText("")
    Select(self, nil, S.Text("All items"))
    self.offerCount, f.waiting = nil, false
    wipe(f.offers)
    wipe(f.names)
    wipe(f.matches)
end

function Filters.Build(self, panel, child)
    local search = child("EditBox", panel, "InputBoxInstructionsTemplate")
    local category = child("Button", panel, "UIPanelButtonTemplate")
    local clear = child("Button", panel, "UIPanelButtonTemplate")
    local empty = S.QoLLabel(panel, "No matching items")
    local f = { search = search, category = category, clear = clear, empty = empty, query = "", offers = {}, matches = {}, names = {} }
    self.filters = f
    empty:SetPoint("CENTER", panel, "CENTER", 0, -14)
    search:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -3)
    search:SetSize(152, 22)
    search:SetAutoFocus(false)
    search:SetMaxBytes(128)
    search.Instructions:SetText(S.Text("Search"))
    search:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
    search:SetScript("OnEscapePressed", function(box)
        box:SetText("")
        box:ClearFocus()
    end)
    search:HookScript("OnTextChanged", function(box)
        local text = S.PublicText(box:GetText())
        local query = text and NS.InventoryRules.Fold(text:match("^%s*(.-)%s*$")) or ""
        if f.query == query then return end
        f.query, f.matched = query, nil
        Changed(self)
    end)
    category:SetSize(124, 22)
    category:SetPoint("TOPLEFT", panel, "TOPLEFT", 168, -3)
    category:SetText(S.Text("All items"))
    category:SetScript("OnClick", function() Menu(self) end)
    clear:SetSize(22, 22)
    clear:SetPoint("LEFT", category, "RIGHT", 3, 0)
    clear:SetText("X")
    clear:SetScript("OnClick", function() Filters.Reset(self) end)
    clear:SetScript("OnEnter", function(button)
        if NS.Safety.IsForbidden(GameTooltip) then return end
        GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
        GameTooltip:SetText(S.Text("Reset filters"))
    end)
    clear:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    clear:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    clear:Hide()
end
