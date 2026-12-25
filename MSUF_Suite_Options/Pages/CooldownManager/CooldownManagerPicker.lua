local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
-- Cooldown manager page, spell picker: Blizzard's cooldowns or buffs for the
-- selected bar, totem slots, equipment slots with a use and custom spell,
-- item and aura IDs. A pooled popup (CooldownManagerWidgets.lua) that stays
-- open for several picks. Buff Reminders' ID fields open it to choose one ID.
local Page = P.CDMPage
local Stock = Page.PickerStock
local Tr = P.Tr
local CDM = P.Suite.CDM
local FAMILY = CDM.FAMILY
local EMPTY = {}
local QUESTION = Page.QUESTION
local floor, max, min, format = math.floor, math.max, math.min, string.format
local Public, Plain, EntryKey, SetIcon = Page.Public, Page.Plain, Page.EntryKey, Page.SetIcon
local Accent, TextColor, MutedColor, SetRaw = Page.Accent, Page.TextColor, Page.MutedColor, Page.SetRaw
local Button, Label, ShowTip, HideTip = Page.Button, Page.Label, Page.ShowTip, Page.HideTip

local PICK_W, PICK_H = 340, 470
local picker

-- Suggestions for buffs received from another player. These are aura IDs,
-- not the caster's cooldown entries: the player AuraContainer accepts every
-- caster. Only selected IDs become live aura groups; this list is options-only.
local RECEIVED_BUFFS = {
    10060,  -- Power Infusion
    29166,  -- Innervate
    6940,   -- Blessing of Sacrifice
    1022,   -- Blessing of Protection
    1044,   -- Blessing of Freedom
    33206,  -- Pain Suppression
    47788,  -- Guardian Spirit
    102342, -- Ironbark
    116849, -- Life Cocoon
    357170, -- Time Dilation
}

-- WoW Forever spell ranks (the runtime's S.CooldownManagerSpellRanks): a
-- rank of a spell stands for the whole spell. A typed rank is filed under
-- the family's first rank, every rank finds Blizzard's entry of the spell
-- and its row in the search. Retail, or no runtime yet: the ID itself.
local function SpellRanks(id)
    local ranks = P.S.CooldownManagerSpellRanks
    if ranks and id then return ranks(id) end
    return id, nil
end
local function BySpell(bySpell, id, item)
    if not id then return end
    if not bySpell[id] then bySpell[id] = item end
    local _, family = SpellRanks(id)
    for i = 1, #(family or EMPTY) do
        local rank = family[i]
        if rank ~= id and bySpell[rank] ~= item then item.search = item.search .. format(" %d", rank) end
        if not bySpell[rank] then bySpell[rank] = item end
    end
end

local function SortCatalog(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.known ~= b.known then return a.known end
    return a.sortName < b.sortName
end
local function Item(n, kind, text, key, texture, known, slot, family, spell, override, tooltip)
    local items = picker.items
    local item = items[n]
    if not item then
        item = {}
        items[n] = item
    end
    item.kind, item.text, item.key, item.texture = kind, text, key, texture
    item.known, item.slot, item.family = known ~= false, slot, family
    item.potion, item.tip, item.count, item.keys, item.stock, item.mark = nil, nil, nil, nil, nil, nil
    item.search = kind == "entry" and Page.SearchText(text, key, spell, override, tooltip) or nil
    return item
end
-- The runtime's name of a totem or equipment slot key (S.CooldownManagerSlotLabel:
-- WoW Forever's Shaman names totem slots by element), else a plain one.
local function SlotLabel(key)
    local get = P.S.CooldownManagerSlotLabel
    local label = get and get(key)
    if type(label) == "string" then return label end
    return format(Tr(CDM.EntryKind(key) == "t" and "Totem slot %d" or "Equipment slot %d"), CDM.EntryID(key))
end
-- An equipment slot (trinkets 13 and 14 by number, the others by name);
-- row is the runtime's catalog entry of that slot, if any.
local function SlotItem(n, slot, row)
    local key = "e" .. slot
    local texture = not Page.ForeignSpec() and GetInventoryItemTexture("player", slot)
    if not Public(texture) or texture == nil then texture = row and Plain(row.texture) or nil end
    local itemID = not Page.ForeignSpec() and GetInventoryItemID("player", slot)
    local name = Public(itemID) and type(itemID) == "number" and C_Item.GetItemNameByID(itemID) or nil
    local trinket = slot == 13 or slot == 14
    local label = trinket and format(Tr("Trinket slot %d"), slot - 12) or SlotLabel(key)
    if Public(name) and type(name) == "string" then
        label = trinket and format(Tr("Trinket slot %d: %s"), slot - 12, name) or format(Tr("%s: %s"), label, name)
    end
    -- The runtime knows where the slot lives even without an explicit list.
    local home = row and Plain(row.slot) or Page.WhereIs(key)
    Item(n, "entry", label, key, texture, true, home, 1)
end
local function RowSpell(value)
    value = Plain(value)
    if type(value) == "number" and value > 0 then return value end
end
local function ResolveSpell(text)
    if text == "" then return nil end
    local id = tonumber(text)
    if not id then
        id = C_Spell.GetSpellIDForSpellIdentifier(text)
        if not Public(id) then id = nil end
    end
    if type(id) ~= "number" or id < 1 or id >= 2147483648 or id ~= floor(id) then return nil end
    local name = C_Spell.GetSpellName(id)
    if not Public(name) or type(name) ~= "string" then return nil end
    local texture = C_Spell.GetSpellTexture(id)
    return id, name, Public(texture) and texture or nil
end
local function ResolveItem(text)
    local id = tonumber(text)
    if type(id) ~= "number" or id < 1 or id >= 2147483648 or id ~= floor(id) then return nil end
    local name, texture = C_Item.GetItemNameByID(id), C_Item.GetItemIconByID(id)
    if not Public(name) then name = nil end
    if not Public(texture) then texture = nil end
    if name == nil then
        picker.pendingItem = id
        C_Item.RequestLoadItemDataByID(id)
    end
    if name == nil and texture == nil then return nil end
    return id, type(name) == "string" and name or format(Tr("Item %d"), id), texture
end

local function PickerRowEnter(self)
    self.hover:Show()
    local item = self.item
    if item and item.kind ~= "header" then
        local first = not item.known and Tr("Not learned right now; you can add it anyway.") or nil
        if item.potion then first = Tr("Shows the active buff; instant healing and mana potions do not leave a buff.") end
        if item.tip then first = item.tip end
        local second = item.slot and item.slot ~= Page.selected and format(Tr("Picking it moves it from %s."), Page.BarName(item.slot)) or nil
        ShowTip(self, Public(item.text) and (item.mark or "") .. item.text or item.key, first, second)
    end
end
local function PickerRowLeave(self)
    self.hover:Hide()
    HideTip(self)
end
local function Chosen(id)
    local note = picker.choose.Pick(id)
    if note then SetRaw(picker.note, Tr(note)) else picker:Hide() end
end
local function PickerRowClick(self)
    local item = self.item
    if not item or item.kind == "header" or P.Combat() then return end
    if picker.choose then Chosen(item.key) else Page.PickItem(item) end
end
-- Rows fill the viewport; forward their wheel input to the current styled
-- handler so the host remains the sole owner of scrolling and its easing.
local function PickerRowWheel(_, delta)
    local scroll = picker.scroll
    local handler = scroll:GetScript("OnMouseWheel")
    if handler then handler(scroll, delta) end
end
local function PickerRow(index)
    local row = picker.rows[index]
    if row then return row end
    row = PixelLayoutRegion(CreateFrame("Button", nil, picker.content))
    row:SetSize(PICK_W - 40, 24)
    row:RegisterForClicks("LeftButtonUp")
    row.hover = row:CreateTexture(nil, "BACKGROUND")
    row.hover:SetAllPoints(row)
    row.hover:SetColorTexture(1, 1, 1, 0.06)
    row.hover:Hide()
    row.icon = P.Suite.PrepareIconTexture(row:CreateTexture(nil, "ARTWORK"), true)
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", row, "LEFT", 2, 0)
    row.text = Label(row, "GameFontHighlightSmall", "")
    row.text:SetPoint("LEFT", row, "LEFT", 28, 0)
    row.status = Label(row, "GameFontDisableSmall", "", "muted")
    row.status:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.status:SetWidth(112)
    row.status:SetJustifyH("RIGHT")
    row.text:SetPoint("RIGHT", row.status, "LEFT", -6, 0)
    row.text:SetWordWrap(false)
    row:EnableMouseWheel(true)
    row:SetScript("OnMouseWheel", PickerRowWheel)
    row:SetScript("OnClick", PickerRowClick)
    row:SetScript("OnEnter", PickerRowEnter)
    row:SetScript("OnLeave", PickerRowLeave)
    picker.rows[index] = row
    return row
end
local function PaintPickerRow(row, item)
    row.item = item
    local r, g, b = TextColor()
    if item.kind == "header" then
        r, g, b = Accent()
        row.icon:Hide()
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 2, 0)
        row.text:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        row.text:SetText(item.text)
        row.status:SetText("")
        row:SetAlpha(1)
    else
        row.icon:Show()
        SetIcon(row.icon, item.texture)
        row.icon:SetDesaturated(not item.known)
        row.text:ClearAllPoints()
        row.text:SetPoint("LEFT", row, "LEFT", 28, 0)
        row.text:SetPoint("RIGHT", row.status, "LEFT", -6, 0)
        SetRaw(row.text, Public(item.text) and (item.mark or "") .. item.text or item.key)
        local status, alpha = "", 1
        if item.slot == Page.selected then
            status, alpha = Tr("On this bar"), 0.45
        elseif item.slot then
            status = format(Tr("On %s"), Page.BarName(item.slot))
        elseif item.count then
            status = format(Tr("Adds %d"), item.count)
        elseif item.stock then
            status = tostring(item.stock)
        elseif picker.removed[item.key] then
            status = Tr("Removed")
        elseif not item.known then
            status = Tr("Not learned")
        end
        SetRaw(row.status, status)
        row:SetAlpha(item.known and alpha or min(alpha, 0.55))
    end
    row.text:SetTextColor(r, g, b)
end

function Page.FilterPicker()
    if not picker then return end
    local query = Page.Query(picker.search)
    local spec = not picker.choose and Page.Spec()
    picker.removed = spec and Page.ListsView().hidden[spec] or EMPTY
    local items, count = picker.items, picker.count
    local any, section = false, nil
    for i = 1, count do
        local item = items[i]
        if item.kind == "header" then
            section = item
            item.match = false
        else
            item.match = query == "" or (item.search ~= nil and item.search:find(query, 1, true) ~= nil)
            if item.match and section then
                section.match = true
                any = true
            end
        end
    end
    local shown = 0
    for i = 1, count do
        local item = items[i]
        if item.match then
            shown = shown + 1
            local row = PickerRow(shown)
            PaintPickerRow(row, item)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", picker.content, "TOPLEFT", 0, -(shown - 1) * 24)
            row:Show()
        end
    end
    for i = shown + 1, #picker.rows do
        picker.rows[i].item = nil
        picker.rows[i]:Hide()
    end
    picker.shown = shown
    picker.content:SetHeight(max(1, shown * 24))
    if picker.query ~= query then picker.scroll:SetVerticalScroll(0) end
    picker.query = query
    SetRaw(picker.empty, any and "" or Tr("Nothing matches. Try an ID below."))
    picker.empty:SetShown(not any)
    picker.lookup:SetShown(not any and query ~= "")
    -- The host already smooths this ScrollFrame. Adopt authored content only,
    -- otherwise the skin adds a second translation to every scroll update.
    P.Suite.Skin.RegisterMenu(picker, "cdmMenuMotion", true)
    P.Suite.Skin.AnimateContent(picker.content, query, "cdmMenuMotion")
end

-- Blizzard's catalog entries for the bar's family, sorted for the picker
-- (pooled records); equipment slots go to equip for the trinket section.
local function CollectCatalog(slot, family)
    local sorted, bySpell, equip = picker.sorted, picker.bySpell, picker.equip
    for i = #sorted, 1, -1 do sorted[i] = nil end
    for id in pairs(bySpell) do bySpell[id] = nil end
    for id in pairs(equip) do equip[id] = nil end
    local catalog = Page.Catalog(family) or EMPTY
    for i = 1, #catalog do
        local entry = catalog[i]
        local key = EntryKey(entry)
        if key and CDM.EntryKind(key) == "e" then
            -- Equipment slots belong to the equipment section below.
            equip[CDM.EntryID(key)] = entry
        elseif key then
            local record = picker.pool[i]
            if not record then
                record = {}
                picker.pool[i] = record
            end
            record.entry, record.key, record.slot = entry, key, Plain(entry.slot)
            record.rank = record.slot == nil and 0 or record.slot == slot and 2 or 1
            record.known = Plain(entry.known) ~= false
            record.sortName = Public(entry.name) and type(entry.name) == "string" and entry.name:lower() or key
            record.spell, record.override = RowSpell(entry.spell), RowSpell(entry.override)
            record.tooltip = RowSpell(entry.tooltip)
            -- WoW Forever offers what this talent group can use now; a listed entry stays.
            if record.known or record.slot ~= nil or not P.Suite.Client.isForever then sorted[#sorted + 1] = record end
        end
    end
    table.sort(sorted, SortCatalog)
    return sorted, bySpell, equip
end

-- Buffs other players cast on you (Power Infusion, Innervate, ...), after
-- the catalog; n is the last row so far, the result the new last row.
local function AddReceivedBuffs(n)
    local headerAdded = false
    -- The haste buff of any source (Bloodlust and its look-alikes) is one row.
    -- Its search text holds every source's name; a client that knows none of
    -- them (WoW Forever) has no row.
    local key = CDM.HASTE_KEY
    local group = CDM.AURA_GROUPS[CDM.EntryID(key)]
    local texture, names = nil, ""
    for i = 1, #group.ids do
        local name = C_Spell.GetSpellName(group.ids[i])
        if Public(name) and type(name) == "string" then
            names = names .. " " .. P.Suite.InventoryRules.Fold(name)
            texture = texture or C_Spell.GetSpellTexture(group.ids[i])
        end
    end
    if names ~= "" then
        n = n + 1
        Item(n, "header", Tr("Received buffs (any caster)"))
        headerAdded = true
        n = n + 1
        -- The group's name is its translation key (CDM.AURA_GROUPS).
        local item = Item(n, "entry", Tr("Bloodlust (any source)"), key, Public(texture) and texture or nil, true, Page.WhereIs(key),
            FAMILY.AURA, group.spell)
        item.search = item.search .. names
        item.tip = Tr("Shows any active haste buff: Bloodlust, Heroism, Time Warp, Primal Rage and similar.")
    end
    n = Page.SpiralPick(n, Item)
    for i = 1, #RECEIVED_BUFFS do
        local id = RECEIVED_BUFFS[i]
        local name = C_Spell.GetSpellName(id)
        if Public(name) and type(name) == "string" then
            if not headerAdded then
                n = n + 1
                Item(n, "header", Tr("Received buffs (any caster)"))
                headerAdded = true
            end
            local texture = C_Spell.GetSpellTexture(id)
            n = n + 1
            Item(n, "entry", name, "a" .. id, Public(texture) and texture or nil,
                true, Page.WhereIs("a" .. id), 2, id)
        end
    end
    return n
end

-- Discover learned external defensive auras only while opening the picker.
-- Blizzard's own CDM entries still cover spells whose cast and aura IDs differ.
local function AddDefensiveRow(n, id, key, header)
    local name = Plain(C_Spell.GetSpellName(id))
    if type(name) ~= "string" then return n, header end
    if not header then
        n = n + 1
        Item(n, "header", Tr("Defensive auras cast by you"))
        header = true
    end
    n = n + 1
    Item(n, "entry", name, key, Plain(C_Spell.GetSpellTexture(id)), true, Page.WhereIs(key), FAMILY.AURA, id)
    return n, header
end

local function AddExternalDefensives(n)
    if Page.ForeignSpec() then return n end
    local seen, header = {}, false
    if not P.Suite.Client.isForever and Plain(C_SpellBook.IsSpellKnown(190456)) == true then
        n, header = AddDefensiveRow(n, 190456, "a190456", header) -- Ignore Pain
    end
    Stock.EachBookSpell(function(id)
        if not seen[id] and Plain(C_Spell.IsExternalDefensive(id)) == true then
            seen[id] = true
            n, header = AddDefensiveRow(n, id, "g" .. id, header)
        end
    end)
    return n
end

-- Potion choices are built only in the editor. The running client supplies
-- bag-item use spells; no item IDs or Retail spell data are assumed on Forever.
local function AddPotionSpell(n, spell, itemID, itemName)
    spell = RowSpell(spell)
    if not spell then return n end
    local name = C_Spell.GetSpellName(spell)
    if not Public(name) or type(name) ~= "string" or name == "" then return n end
    local key, item = "a" .. spell, picker.potionRows[spell]
    local searchName = name .. " " .. Tr("Potions")
    if Public(itemName) and type(itemName) == "string" then searchName = searchName .. " " .. itemName end
    local search = Page.SearchText(searchName, key, spell, itemID)
    if item then
        item.search = item.search .. " " .. search
        return n
    end
    local texture = C_Spell.GetSpellTexture(spell)
    n = n + 1
    item = Item(n, "entry", name, key, Plain(texture), true, Page.WhereIs(key), FAMILY.AURA, spell)
    item.search, item.potion = search, true
    picker.potionRows[spell] = item
    return n
end
local function RequestItemData(itemID)
    if picker.potionLoads[itemID] ~= nil then return end
    local cached = C_Item.IsItemDataCachedByID(itemID)
    if not Public(cached) or cached ~= false then return end
    picker.potionLoads[itemID] = true
    C_Item.RequestLoadItemDataByID(itemID)
end
local function AddBagPotion(n, itemID)
    local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(itemID)
    if not Public(class) or not Public(subclass) then return n end
    if class == nil then RequestItemData(itemID) end
    if class ~= Enum.ItemClass.Consumable or subclass ~= Enum.ItemConsumableSubclass.Potion then return n end
    local _, spell = C_Item.GetItemSpell(itemID)
    local name = C_Item.GetItemNameByID(itemID)
    if RowSpell(spell) == nil or Plain(name) == nil then RequestItemData(itemID) end
    return AddPotionSpell(n, spell, itemID, name)
end
local function AddPotions(n)
    local before = n
    picker.potionRows = {}
    n = n + 1
    Item(n, "header", Tr("Potions"))
    if not P.Suite.Client.isForever then
        for i = 1, #CDM.POTION_BUFFS do n = AddPotionSpell(n, CDM.POTION_BUFFS[i]) end
    end
    Stock.EachBagItem(function(itemID) n = AddBagPotion(n, itemID) end)
    return n == before + 1 and before or n
end
local function WatchPotionItems()
    picker:UnregisterAllEvents()
    if picker:IsShown() then
        picker:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        if picker.family == FAMILY.AURA or P.S.CooldownManagerConsumableCatalog then
            picker:RegisterEvent("BAG_UPDATE_DELAYED")
        end
    end
end
local function PotionItemsChanged(_, event, itemID, success)
    if not picker:IsShown() or P.Combat() then return end
    if event == "ITEM_DATA_LOAD_RESULT" then
        if not Public(itemID) then return end
        if picker.pendingItem == itemID then
            picker.pendingItem = nil
            if Public(success) and success == true then Page.EchoCustom() end
        end
        -- A bag potion (buff bars) or an equipped item (cooldown bars) loaded.
        if not picker.potionLoads[itemID] then return end
        picker.potionLoads[itemID] = false
        if picker.allStock and picker.family == FAMILY.COOLDOWN then
            if not picker.stockRefresh then
                picker.stockRefresh = true
                C_Timer.After(0, function()
                    picker.stockRefresh = nil
                    if picker:IsShown() and not P.Combat() then Page.RebuildPicker() end
                end)
            end
            return
        end
    end
    Page.RebuildPicker()
end

-- Spell groups (the runtime's Presets.CATEGORY_ORDER): id and name of each.
-- A row adds the character's known spells of the group.
local GROUPS = {
    [FAMILY.COOLDOWN] = {
        { "interrupts", "Interrupts" }, { "crowdcontrol", "Crowd control spells" },
        { "movement", "Movement" }, { "battlerez", "Battle resurrection" },
        { "dispels", "Dispels" }, { "offensive", "Major offensive cooldowns" },
        { "shamanCooldowns", "Shaman cooldowns" },
    },
    [FAMILY.AURA] = {
        { "shamanBuffs", "Shaman buffs" }, { "shamanDebuffs", "Shaman target debuffs" },
    },
}

local function AddGroups(n, slot, family, groups)
    if not groups then return n end
    local on, shown = {}, Page.Entries(slot) or EMPTY
    for i = 1, #shown do on[EntryKey(shown[i]) or ""] = true end
    local started = false
    for _, group in ipairs(GROUPS[family] or EMPTY) do
        local list = groups[group[1]]
        if list and #list > 0 then
            if not started then
                started = true
                n = n + 1
                Item(n, "header", Tr("Add a group of spells"))
            end
            local fresh = 0
            for j = 1, #list do
                if not on[list[j]] then fresh = fresh + 1 end
            end
            n = n + 1
            local text = Tr(group[2])
            local item = Item(n, "group", text, group[1], list.icon, true, fresh == 0 and slot or nil, family)
            item.keys, item.count, item.search = list, fresh, P.Suite.InventoryRules.Fold(text) .. " " .. group[1]
            item.tip = Tr("Adds every known spell of this group; spells on another bar move here.")
        end
    end
    return n
end

-- Group members omitted from the native catalog remain single-spell picks.
local function AddKnownSpells(n, groups, bySpell)
    if not groups or not P.Suite.Client.isForever or Page.ForeignSpec() then return n end
    local seen = {}
    for _, group in ipairs(GROUPS[FAMILY.COOLDOWN]) do
        for _, key in ipairs(groups[group[1]] or EMPTY) do
            local base = CDM.EntryKind(key) == "s" and SpellRanks(CDM.EntryID(key))
            if base and not bySpell[base] and not seen[base] then
                local id, name, texture = ResolveSpell(tostring(base))
                if not id then id, name, texture = ResolveSpell(tostring(CDM.EntryID(key))) end
                if id then
                    if not next(seen) then
                        n = n + 1
                        Item(n, "header", Tr("Spellbook"))
                    end
                    local spellKey = "s" .. base
                    n = n + 1
                    local item = Item(n, "entry", name, spellKey, texture, true, Page.WhereIs(spellKey), FAMILY.COOLDOWN, base)
                    BySpell(seen, base, item)
                end
            end
        end
    end
    return n
end

local TOTEM_ICON = 136099
local function AddTotems(n, slot)
    local count = Plain(GetNumTotemSlots())
    if type(count) ~= "number" or count < 1 then return n end
    count = min(count, CDM.TOTEM_SLOTS)
    local keys, fresh, search = {}, 0, P.Suite.InventoryRules.Fold(Tr("Totems"))
    for i = 1, count do
        keys[i] = "t" .. i
        if Page.WhereIs(keys[i]) ~= slot then fresh = fresh + 1 end
    end
    n = n + 1
    Item(n, "header", Tr("Totems"))
    n = n + 1
    local all = Item(n, "group", Tr("All totem slots"), "totems", TOTEM_ICON, true, fresh == 0 and slot or nil, FAMILY.COOLDOWN)
    all.keys, all.count, all.search = keys, fresh, P.Suite.InventoryRules.Fold(Tr("All totem slots")) .. " " .. search
    all.tip = Tr("Adds every totem slot; an empty slot hides its icon.")
    for i = 1, count do
        local key, label = keys[i], SlotLabel(keys[i])
        local have, name, _, _, texture = GetTotemInfo(i)
        if Plain(have) == true and type(Plain(name)) == "string" and name ~= "" then label = format(Tr("%s: %s"), label, name) end
        n = n + 1
        local item = Item(n, "entry", label, key, Plain(have) == true and Plain(texture) or TOTEM_ICON, true, Page.WhereIs(key), FAMILY.COOLDOWN)
        item.search = item.search .. " " .. search
        item.tip = Tr("Shows the totem, statue or summon in this slot; hidden while the slot is empty.")
    end
    return n
end

-- List trinkets and equipped items with a use; cache the result while open.
local EQUIP_ORDER = { 13, 14, 1, 2, 3, 15, 5, 4, 19, 9, 10, 6, 7, 8, 11, 12, 16, 17, 18 }
local function UseLine(slot)
    local prefix = ITEM_SPELL_TRIGGER_ONUSE
    local info = Plain(C_TooltipInfo.GetInventoryItem("player", slot))
    local lines = type(info) == "table" and Plain(info.lines)
    if type(lines) ~= "table" then return false end
    for i = 1, min(#lines, 40) do
        local text = type(lines[i]) == "table" and Plain(lines[i].leftText)
        if type(text) == "string" and text:sub(1, #prefix) == prefix then return true end
    end
    return false
end
local function HasUse(slot, itemID)
    if picker.useItem[slot] == itemID then return picker.useAnswer[slot] end
    local _, spell = C_Item.GetItemSpell(itemID)
    local use = RowSpell(spell) ~= nil
    if not use and Plain(C_Item.IsItemDataCachedByID(itemID)) == false then
        RequestItemData(itemID)
        return false
    end
    use = use or UseLine(slot)
    picker.useItem[slot], picker.useAnswer[slot] = itemID, use
    return use
end
local function AddEquipment(n, equip)
    n = n + 1
    Item(n, "header", Tr("Trinkets and items"))
    local foreign = Page.ForeignSpec()
    for i = 1, #EQUIP_ORDER do
        local slot = EQUIP_ORDER[i]
        local itemID = not foreign and RowSpell(GetInventoryItemID("player", slot))
        if slot == 13 or slot == 14 or Page.WhereIs("e" .. slot) or itemID and HasUse(slot, itemID) then
            n = n + 1
            SlotItem(n, slot, equip[slot])
        end
    end
    return n
end

function Page.RebuildPicker()
    if picker.choose then return Stock.Choose(picker, Item, RequestItemData) end
    local slot = Page.selected
    local family = Page.Family(slot)
    SetRaw(picker.title, format(Tr("Add to %s"), Page.BarName(slot)))
    local sorted, bySpell, equip = CollectCatalog(slot, family)
    local n, stockRows, groups = 0
    if family == FAMILY.COOLDOWN then n, stockRows = Stock.Add(n, picker, Item, RequestItemData, sorted) end
    if family == FAMILY.COOLDOWN or Page.ShowsShamanSetup() and not Page.ForeignSpec() then
        local keys, target, live = P.S.CooldownManagerGroupKeys, Page.TargetContext(), not Page.ForeignSpec()
        groups = keys and (live or target) and keys(Page.SharedList(slot), family, live, target)
    end
    n = AddGroups(n, slot, family, groups)
    n = n + 1
    Item(n, "header", Tr(family == FAMILY.COOLDOWN and "Blizzard cooldowns" or "Blizzard buffs"))
    for i = 1, #sorted do
        local record = sorted[i]
        local item = stockRows and stockRows[record.key]
        if not item then
            n = n + 1
            item = Item(n, "entry", record.entry.name, record.key, record.entry.texture, record.known, record.slot,
                family, record.spell, record.override, record.tooltip)
        end
        BySpell(bySpell, record.spell, item)
        BySpell(bySpell, record.override, item)
    end
    if family == FAMILY.AURA then n = AddPotions(AddReceivedBuffs(AddExternalDefensives(n))) end
    if family == FAMILY.COOLDOWN then n = AddEquipment(AddTotems(AddKnownSpells(n, groups, bySpell), slot), equip) end
    if family == FAMILY.COOLDOWN then n = Page.SpacePick(n, Item) end
    picker.count = n
    picker.family = family
    Stock.PlaceControls(picker, family == FAMILY.COOLDOWN and P.S.CooldownManagerConsumableCatalog ~= nil)
    WatchPotionItems()
    SetRaw(picker.idTitle, Tr(family == FAMILY.COOLDOWN and "Custom spell or item ID" or "Custom aura ID"))
    picker.addA:SetText(family == FAMILY.COOLDOWN and "Add spell" or "Buff on me")
    picker.addB:SetText(family == FAMILY.COOLDOWN and "Add item" or "Debuff on target")
    Page.EchoCustom()
    Page.FilterPicker()
end

function Page.PickItem(item)
    if item.slot == Page.selected then return false end
    local name = Public(item.text) and item.text or item.key
    local from = item.slot
    local group = item.kind == "group"
    local ok, reason
    if group then
        ok, reason = Page.AddGroup(Page.selected, item.keys, item.family)
    else
        ok, reason = Page.AddEntry(Page.selected, item.key, item.family)
    end
    if ok then
        item.slot = Page.selected
        local text = from and format(Tr("Moved %s from %s."), name, Page.BarName(from)) or format(Tr("Added %s."), name)
        SetRaw(picker.note, text)
        Page.Note(text)
    else
        SetRaw(picker.note, Tr(reason or "That did not work."))
    end
    -- A group changes what the other groups still add.
    if (group or item.key and item.key:sub(1, 1) == "x") and ok then Page.RebuildPicker() else Page.FilterPicker() end
    return ok
end

function Page.EchoCustom()
    local text = (picker.idBox:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
    picker.pendingItem = nil
    local choose = picker.choose
    local spellID, spellName, spellIcon = ResolveSpell(choose and choose.items and "" or text)
    local itemID, itemName, itemIcon
    if picker.family == FAMILY.COOLDOWN then itemID, itemName, itemIcon = ResolveItem(text) end
    -- Cooldowns reuse Blizzard's entry. A received buff must keep its own
    -- a<spellID> key: Blizzard's entry can be unlearned or caster-filtered.
    -- A chosen spell keeps the typed ID (the field stores what was typed).
    local blizzard = picker.family == FAMILY.COOLDOWN and spellID and picker.bySpell[spellID] or nil
    picker.customSpell, picker.customItem, picker.customBlizzard = choose and spellID or (SpellRanks(spellID)), itemID, blizzard
    local r, g, b = MutedColor()
    if text == "" then
        SetRaw(picker.echo, Tr("Type an ID or a spell name."))
    elseif spellID or itemID then
        r, g, b = 0.35, 0.95, 0.45
        local parts = spellID and format(Tr(blizzard and "Spell %d: %s (Blizzard's entry)" or "Spell %d: %s"), spellID, spellName) or ""
        if itemID then parts = parts .. (parts ~= "" and "  |  " or "") .. format(Tr("Item %d: %s"), itemID, itemName) end
        SetRaw(picker.echo, parts)
    else
        r, g, b = 1, 0.35, 0.3
        SetRaw(picker.echo, Tr("No spell or item with this ID."))
    end
    picker.echo:SetTextColor(r, g, b)
    picker.echoIcon:SetTexture(spellIcon or itemIcon or QUESTION)
    picker.echoIcon:SetShown((spellID or itemID) ~= nil)
    picker.addA:SetEnabled((choose and choose.items and itemID or spellID) ~= nil)
    picker.addB:SetEnabled(picker.family == FAMILY.COOLDOWN and itemID ~= nil or picker.family ~= FAMILY.COOLDOWN and spellID ~= nil)
end
local function AddCustom(prefix)
    if P.Combat() then return end
    local choose = picker.choose
    local id = (prefix == "i" or choose and choose.items) and picker.customItem or picker.customSpell
    if not id then return end
    if choose then return Chosen(id) end
    local blizzard = prefix ~= "i" and picker.customBlizzard or nil
    local keys = CDM.KEYS[Page.selected]
    if keys.shareContents and P.Get(Page.ID, keys.shareContents) then blizzard = nil end
    if blizzard then
        if blizzard.slot == Page.selected then
            SetRaw(picker.note, Tr("Blizzard's entry for this spell is already on this bar."))
        elseif Page.PickItem(blizzard) then
            picker.idBox:SetText("")
        end
        return
    end
    local key = prefix .. id
    local from = Page.WhereIs(key)
    local ok, reason = Page.AddEntry(Page.selected, key, (prefix == "a" or prefix == "d") and 2 or 1)
    if ok then
        local text = from and from ~= Page.selected and format(Tr("Moved %s from %s."), Page.Identity(key), Page.BarName(from))
            or format(Tr("Added %s."), Page.Identity(key))
        SetRaw(picker.note, text)
        Page.Note(text)
        picker.idBox:SetText("")
    else
        SetRaw(picker.note, Tr(reason or "That did not work."))
    end
end

local function EnsurePicker()
    if picker then return picker end
    picker = Page.NewPopup(PICK_W, PICK_H)
    Page.picker = picker
    picker.items, picker.rows, picker.sorted, picker.pool, picker.count = {}, {}, {}, {}, 0
    picker.bySpell, picker.equip, picker.potionLoads, picker.useItem, picker.useAnswer = {}, {}, {}, {}, {}
    picker:SetScript("OnEvent", PotionItemsChanged)
    picker.title = Label(picker, "GameFontNormal", "")
    picker.title:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, -12)
    picker.title:SetWidth(PICK_W - 60)
    picker.close = Button(picker, "x", 22, 20, function() picker:Hide() end)
    picker.close:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -8, -8)
    picker.search = Page.SearchBox(picker, PICK_W - 28, Tr("Type a name or ID to filter"), Page.FilterPicker)
    picker.search:SetPoint("TOPLEFT", picker, "TOPLEFT", 14, -36)
    picker.scroll, picker.content = Page.ScrollArea(picker, PICK_W - 40)
    picker.scroll:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, -66)
    picker.scroll:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -26, 132)
    picker.empty = Label(picker, "GameFontHighlightSmall", "", "muted")
    picker.empty:SetPoint("TOPLEFT", picker, "TOPLEFT", 16, -72)
    picker.lookup = Button(picker, "Look up this name or ID",PICK_W - 32, 22, function()
        picker.idBox:SetText(picker.search:GetText() or "")
        Page.EchoCustom()
        picker.idBox:SetFocus()
    end)
    picker.lookup:SetPoint("TOPLEFT", picker.empty, "BOTTOMLEFT", 0, -8)
    picker.idTitle = Label(picker, "GameFontHighlightSmall", "", "muted")
    picker.idTitle:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 14, 112)
    picker.idBox = Page.SearchBox(picker, 120, Tr("ID or name"), Page.EchoCustom)
    picker.idBox:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 16, 82)
    picker.addA = Button(picker, "", 90, 22, function() AddCustom(picker.family == FAMILY.COOLDOWN and "s" or "a") end)
    picker.addA:SetPoint("LEFT", picker.idBox, "RIGHT", 8, 0)
    picker.addB = Button(picker, "", 100, 22, function() AddCustom(picker.family == FAMILY.COOLDOWN and "i" or "d") end)
    picker.addB:SetPoint("LEFT", picker.addA, "RIGHT", 6, 0)
    picker.echoIcon = P.Suite.PrepareIconTexture(picker:CreateTexture(nil, "ARTWORK"), true)
    picker.echoIcon:SetSize(16, 16)
    picker.echoIcon:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 14, 56)
    picker.echo = Label(picker, "GameFontHighlightSmall", "")
    picker.echo:SetPoint("LEFT", picker.echoIcon, "RIGHT", 6, 0)
    picker.echo:SetWidth(PICK_W - 50)
    picker.note = Label(picker, "GameFontHighlightSmall", "", "muted")
    picker.note:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 14, 16)
    picker.note:SetWidth(PICK_W - 28)
    picker.hint = Label(picker, "GameFontDisableSmall", "Picks stay open so you can add several.", "muted")
    picker.hint:SetPoint("BOTTOMLEFT", picker, "BOTTOMLEFT", 14, 34)
    Stock.CreateControls(picker)
    picker.OnClosed = function(self)
        self:UnregisterAllEvents()
        self.pendingItem = nil
        self.search:ClearFocus()
        self.idBox:ClearFocus()
    end
    return picker
end

-- choose: Buff Reminders' field (Stock.Choose); it needs no Cooldown Manager runtime.
function Page.TogglePicker(anchor, choose)
    if picker and picker:IsShown() and picker.anchor == anchor then
        picker:Hide()
        return false
    end
    if P.Combat() or not choose and Page.EditorBlocked() then return false end
    EnsurePicker()
    picker.potionLoads, picker.useItem, picker.useAnswer, picker.choose = {}, {}, {}, choose
    Page.ClosePopups(picker)
    Page.PlacePopup(picker, anchor)
    picker.note:SetText("")
    picker.search:SetText("")
    picker.idBox:SetText("")
    picker.scroll:SetVerticalScroll(0)
    Page.RebuildPicker()
    picker:Show()
    WatchPotionItems()
    return true
end
