local _, P = ...
local Page, Tr = P.CDMPage, P.Tr
local CDM = P.Suite.CDM
local COOLDOWN, AURA = CDM.FAMILY.COOLDOWN, CDM.FAMILY.AURA
local Stock = {}
Page.PickerStock = Stock

local Plain = Page.Plain
local EMPTY = {}

local function ItemID(value)
    value = Plain(value)
    if type(value) == "number" and value > 0 then return value end
end

function Stock.EachBagItem(visit)
    local seen = {}
    for bag = 0, NUM_BAG_SLOTS do
        local slots = Plain(C_Container.GetContainerNumSlots(bag))
        if type(slots) == "number" then
            for slot = 1, math.min(slots, 100) do
                local id = ItemID(C_Container.GetContainerItemID(bag, slot))
                if id and not seen[id] then
                    seen[id] = true
                    visit(id)
                end
            end
        end
    end
end

-- Known spells of the player's spellbook: the external defensives, Buff Reminders' spell choice.
function Stock.EachBookSpell(visit)
    local lines = Plain(C_SpellBook.GetNumSpellBookSkillLines())
    if type(lines) ~= "number" then return end
    for line = 1, lines do
        local info = Plain(C_SpellBook.GetSpellBookSkillLineInfo(line))
        local offset = info and Plain(info.itemIndexOffset)
        local count = info and Plain(info.numSpellBookItems)
        if type(offset) == "number" and type(count) == "number" then
            for index = offset + 1, offset + count do
                local item = Plain(C_SpellBook.GetSpellBookItemInfo(index, Enum.SpellBookSpellBank.Player))
                local id = item and ItemID(item.spellID)
                if id and Plain(C_SpellBook.IsSpellKnown(id)) == true then visit(id) end
            end
        end
    end
end

-- The ranks of a potion share their name and icon: Blizzard's mark of the
-- rank tells them apart ("" without one).
local function Mark(id)
    local quality = P.S.CooldownManagerItemQuality
    local info = quality and quality(id)
    local atlas = info and Plain(info.iconChat)
    return type(atlas) == "string" and atlas ~= "" and ("|A:%s:16:16|a "):format(atlas) or ""
end
local function ItemName(id, request)
    local name = Plain(C_Item.GetItemNameByID(id))
    if type(name) == "string" then return name end
    request(id)
    return Tr("Item %d"):format(id)
end
function Page.ItemLabel(id) return Mark(id) .. ItemName(id, C_Item.RequestLoadItemDataByID) end
-- An entry's name in the lists; only added items have a rank of their own.
function Page.MarkedName(key, name)
    if key:sub(1, 1) ~= "i" or type(Plain(name)) ~= "string" then return name end
    return Mark(CDM.EntryID(key)) .. name
end

-- The menu of "Potion or item" (potionItem): the entry's own way, then every
-- item it can stand for, with the number in the bags. False: no such entry.
function Page.PotionChoices(menu, key)
    local choices = P.S.CooldownManagerPotionChoices
    local items, best
    if choices then items, best = choices(key) end
    if not items then return false end
    local n, seen = 1, {}
    menu[1].text = best and "Best in bags" or "Default"
    if not best then n, menu[2] = 2, { value = CDM.POTION_BEST, text = "Best in bags" } end
    for _, id in ipairs(items) do
        local label, count = Page.ItemLabel(id), Plain(C_Item.GetItemCount(id, false, false))
        -- WoW Forever's improved healthstones have no mark and the plain one's name.
        seen[label] = (seen[label] or -1) + 1
        if seen[label] > 0 then label = label .. " +" .. seen[label] end
        n = n + 1
        menu[n] = { value = id, short = label, translate = false, icon = Plain(C_Item.GetItemIconByID(id)),
            text = type(count) == "number" and count > 0 and label .. " (" .. count .. ")" or label }
    end
    for i = #menu, n + 1, -1 do menu[i] = nil end
    return true
end

local function KnownRacial(id)
    local known = C_SpellBook.IsSpellKnownOrInSpellBook or IsPlayerSpell
    return known and Plain(known(id)) == true
end

local function EachCatalogItem(lists, visit)
    for _, list in ipairs(lists or EMPTY) do
        for _, id in ipairs(list) do visit(id) end
    end
end

-- The bar an entry is on now. A built-in bar also shows entries no saved list names (the own racial, the Healthstones).
local function Homes()
    local homes = {}
    for _, info in ipairs(CDM.SLOTS) do
        local entries = info.builtin and Page.Family(info.key) == COOLDOWN and Page.Entries(info.key) or EMPTY
        for i = 1, #entries do
            local key = Page.EntryKey(entries[i])
            if key and not homes[key] then homes[key] = info.key end
        end
    end
    return homes
end

function Stock.Add(n, picker, row, request, native)
    local catalog = P.S.CooldownManagerConsumableCatalog
    if not catalog then return n end
    local potions, racials = catalog()
    local index, seen, entries, homes = n + 1, {}, {}, Homes()
    row(index, "header", Tr("Potions and racials"))
    local function AddPotion(id, listed)
        if seen[id] then return end
        local count = Plain(C_Item.GetItemCount(id, false, false))
        if not picker.allStock and (type(count) ~= "number" or count <= 0) then return end
        if not listed then
            local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(id)
            class, subclass = Plain(class), Plain(subclass)
            if class == nil then request(id) end
            if class ~= Enum.ItemClass.Consumable or subclass ~= Enum.ItemConsumableSubclass.Potion then return end
        end
        seen[id] = true
        local key = "i" .. id
        index = index + 1
        local item = row(index, "entry", ItemName(id, request), key,
            Plain(C_Item.GetItemIconByID(id)), true, homes[key] or Page.WhereIs(key), COOLDOWN)
        item.stock, item.mark = type(count) == "number" and count or nil, Mark(id)
        entries[key] = item
    end
    EachCatalogItem(potions, function(id) AddPotion(id, true) end)
    Stock.EachBagItem(AddPotion)
    local bySpell = {}
    for _, record in ipairs(native) do
        local spell, override = record.spell, record.override
        if spell and not bySpell[spell] then bySpell[spell] = record.key end
        if override and not bySpell[override] then bySpell[override] = record.key end
    end
    EachCatalogItem(racials, function(id)
        local key = bySpell[id] or "s" .. id
        if entries[key] then return end
        local known = KnownRacial(id) == true
        if not picker.allStock and not known then return end
        local name = Plain(C_Spell.GetSpellName(id))
        if type(name) ~= "string" then name = Tr("Spell %d"):format(id) end
        index = index + 1
        entries[key] = row(index, "entry", name, key,
            Plain(C_Spell.GetSpellTexture(id)), known, homes[key] or Page.WhereIs(key), COOLDOWN, id)
    end)
    return index == n + 1 and n or index, entries
end

function Stock.CreateControls(picker)
    local function Choose(all)
        if P.Combat() then return end
        picker.allStock = all
        picker.scroll:SetVerticalScroll(0)
        Page.RebuildPicker()
    end
    picker.inBags = Page.Button(picker, "In bags", 100, 21, function() Choose(false) end)
    picker.inBags:SetPoint("TOPLEFT", picker.search, "BOTTOMLEFT", 0, -5)
    picker.allItems = Page.Button(picker, "All items", 100, 21, function() Choose(true) end)
    picker.allItems:SetPoint("LEFT", picker.inBags, "RIGHT", 5, 0)
end

function Stock.PlaceControls(picker, shown)
    -- Choose mode picks one ID: no second add button, no "stay open" hint.
    picker.addB:SetShown(not picker.choose)
    picker.hint:SetShown(not picker.choose)
    if picker.stockControlsShown == shown then
        if not shown then return end
    else
        picker.stockControlsShown = shown
        picker.inBags:SetShown(shown)
        picker.allItems:SetShown(shown)
        local y = shown and -91 or -66
        picker.scroll:ClearAllPoints()
        picker.scroll:SetPoint("TOPLEFT", picker, "TOPLEFT", 12, y)
        picker.scroll:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -26, 132)
        picker.empty:ClearAllPoints()
        picker.empty:SetPoint("TOPLEFT", picker, "TOPLEFT", 16, y - 6)
    end
    picker.inBags:SetEnabled(picker.allStock == true)
    picker.allItems:SetEnabled(picker.allStock ~= true)
end

-- Choose mode: Buff Reminders' ID field (picker.choose) brings its rows and its pick.
-- choose = { title, items = true for item IDs, Rows(row, request) -> last row, Pick(id) -> nil or a note }.
function Stock.Choose(picker, row, request)
    local choose = picker.choose
    Page.SetRaw(picker.title, Tr(choose.title))
    picker.count, picker.family = choose.Rows(row, request), choose.items and COOLDOWN or AURA
    Stock.PlaceControls(picker, false)
    Page.SetRaw(picker.idTitle, Tr(choose.items and "Item ID" or "Spell ID or name"))
    Page.ButtonText(picker.addA, Tr("Choose"))
    Page.EchoCustom()
    Page.FilterPicker()
end
