local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local NO_RANKS = {}
-- Build reminders on configuration, spell, spec, equipment and bag events only.
local Public = S.Public
local MAX_ENTRIES = 12
local FLASKS, RUNES, OILS = R.FLASKS, R.RUNES, R.OILS
local FLASK_AURAS, RUNE_AURAS, OIL_WEAPON_LOCATIONS = R.FLASK_AURAS, R.RUNE_AURAS, R.OIL_WEAPON_LOCATIONS
local LETHAL_POISONS, NONLETHAL_POISONS = R.LETHAL_POISONS, R.NONLETHAL_POISONS
local ASSASSINATION_LETHAL_POISONS, OTHER_LETHAL_POISONS = R.ASSASSINATION_LETHAL_POISONS, R.OTHER_LETHAL_POISONS
local Clear, ItemCount = R.Clear, R.ItemCount
-- The two weapon slots and multiple class rules can share a rank chain.
-- Cache both hits and misses only for this build. Live aura and roster
-- decisions outside BuildEntries always consult the current spellbook.
local knownSpells = {}
local function Known(id)
    local answer = knownSpells[id]
    if answer == nil then
        answer = R.Known(id)
        knownSpells[id] = answer
    end
    return answer
end
local PlayerClass, SpecID, ClassPlan = R.PlayerClass, R.SpecID, R.ClassPlan
-- Recompile after a bag update only when a preferred stock pick changes.
local STOCK = {
    { key = "flask", choice = "flaskChoice", items = FLASKS },
    { key = "rune", choice = "runeChoice", items = RUNES },
    { key = "oil", choice = "oilChoice", items = OILS },
}

local function ID(value)
    local id = tonumber(value)
    if id and id > 0 and id < 10000000 and id == math.floor(id) then return id end
end

local function Preferred(items, value)
    local id = ID(value)
    if id then
        for index = 1, #items do
            if items[index] == id then return id end
        end
    end
end

local function FirstStocked(items, preference)
    local preferred = Preferred(items, preference)
    if preferred then
        local count = ItemCount(preferred)
        if count and count > 0 then return preferred end
    end
    for index = 1, #items do
        local itemID = items[index]
        local count = ItemCount(itemID)
        if count and count > 0 then return itemID end
    end
end

-- ItemClass.Weapon is 2 and ItemClass.Armor 4.
local ITEM_CLASS_WEAPON, ITEM_CLASS_ARMOR, SHIELD_LOCATION = 2, 4, "INVTYPE_SHIELD"

-- The item class and equip location of what a slot holds (nil: nothing readable).
local function SlotItem(slot)
    local itemID = GetInventoryItemID("player", slot)
    if not Public(itemID) or type(itemID) ~= "number" then return end
    local _, _, _, location, _, classID, subclass = C_Item.GetItemInfoInstant(itemID)
    if Public(location) and Public(classID) then return classID, location, subclass end
end

-- A shield, held item or ranged weapon is not a weapon enchant target.
local function WeaponEquipped(slot)
    local classID, location = SlotItem(slot)
    return classID == ITEM_CLASS_WEAPON and OIL_WEAPON_LOCATIONS[location] == true
end

local function WeaponSubclass(slot)
    local class, location, subclass = SlotItem(slot)
    if class == ITEM_CLASS_WEAPON and OIL_WEAPON_LOCATIONS[location] and Public(subclass)
        and type(subclass) == "number" and subclass ~= 20 then return subclass, location end
end

local function ShieldEquipped(slot)
    local classID, location = SlotItem(slot)
    return classID == ITEM_CLASS_ARMOR and location == SHIELD_LOCATION
end

-- Whether a slot holds the item an imbue needs: "weapon" or "shield".
local function SlotHolds(slot, equip)
    if equip == "shield" then return ShieldEquipped(slot) end
    return WeaponEquipped(slot)
end

local function OwnWeaponImbueKnown()
    local _, class = UnitClass("player")
    if not Public(class) or type(class) ~= "string" then return true end
    if class == "SHAMAN" then
        return Known(382021) or Known(318038) or Known(33757)
    end
    if class == "PALADIN" then return Known(433583) or Known(433568) end
    return false
end

-- Compile builds the reminder list into the idle one of two buffers and keeps
-- it only when it differs from the active list. An unchanged compile (every
-- SPELLS_CHANGED, equipment or bag event) reuses the records and allocates
-- nothing; duplicates are tracked by numeric aura and slot IDs.
local function NewBuffer()
    return { list = {}, records = {}, lethal = {}, nonlethal = {} }
end
R.NewEntryBuffer = NewBuffer
local buffers = { NewBuffer(), NewBuffer() }
local building
local buildingCategory = "personal"
local seenAuras, seenSlots = {}, {}
local seenFood = false
-- An item or spell whose data had not arrived when the build asked; a later
-- compile asks again (stock.pending).
local undecided = false

local function Full()
    return #building.list >= MAX_ENTRIES
end

-- Whether none of the aliases is in the list yet; marks them taken then.
local function ClaimAliases(aliases)
    if not aliases then return true end
    for index = 1, #aliases do
        if seenAuras[aliases[index]] then return false end
    end
    for index = 1, #aliases do seenAuras[aliases[index]] = true end
    return true
end

-- Whether neither the aura nor one of its aliases is in the list yet; marks
-- them taken then.
local function ClaimAura(auraID, aliases)
    if seenAuras[auraID] or not ClaimAliases(aliases) then return false end
    seenAuras[auraID] = true
    return true
end

-- The next record of the building list, reset to a new entry of this kind.
-- A reused record forgets the runtime state of its previous entry.
local seenImbues = {}

local function Append(kind, id)
    local list, records = building.list, building.records
    local count = #list + 1
    local entry = records[count]
    if not entry then
        entry = {}
        records[count] = entry
    end
    entry.kind, entry.id, entry.aura, entry.slot = kind, id, nil, nil
    entry.aliases, entry.poison, entry.poisonRank, entry.candidates = nil, nil, nil, nil
    entry.restock = false
    entry.category, entry.option = buildingCategory, nil
    entry.group, entry.notice, entry.missingCount, entry.castBuff = nil, nil, nil, nil
    entry.ranked, entry.spellName, entry.ownAura = nil, nil, nil
    entry.remember, entry.memory, entry.rememberedAura, entry.missingOnly = nil, nil, nil, nil
    entry.ally, entry.allyMissing, entry.dismissed = nil, nil, nil
    entry.requiredStacks, entry.tracking, entry.unit, entry.auraUnit, entry.enchantLayer = nil, nil, nil, nil, nil
    entry.blockingAuras, entry.suppressAura, entry.groupTarget, entry.boundUnit, entry.manaOnly = nil, nil, nil, nil, nil
    entry.bit, entry.present, entry.expiresAt, entry.totalDuration = nil, nil, nil, nil
    entry.auraInstanceID, entry.instanceIDs, entry.actionID, entry.count = nil, nil, nil, nil
    -- Ready checks need the names even for items missing from the bags.
    if (kind == "item" or kind == "weapon") and (building == buffers[1] or building == buffers[2]) then
        local cached = C_Item.IsItemDataCachedByID(id)
        if Public(cached) and cached == false then C_Item.RequestLoadItemDataByID(id) end
    end
    list[count] = entry
    return entry
end

-- One constructor per reminder kind. Each returns the new entry, or nil when
-- the list is full or the entry's aura, slot or the food reminder is taken.
-- restock marks the gray, inert reminder of an empty stack.

-- A spell the player casts; its aura (or one of the aliases) satisfies it.
local function AddSpell(spellID, auraID, aliases)
    if not spellID or Full() or not ClaimAura(auraID, aliases) then return end
    local entry = Append("spell", spellID)
    entry.aura, entry.aliases = auraID, aliases
    return entry
end

-- An item the player uses; its aura (or one of the aliases) satisfies it.
-- option is the switch that asked for it, nil for the player's own list.
local function AddItem(option, itemID, auraID, restock, aliases, sharedAliases)
    if not itemID or Full() or not ClaimAura(auraID, not sharedAliases and aliases) then return end
    local entry = Append("item", itemID)
    entry.option, entry.aura, entry.aliases, entry.restock = option, auraID, aliases, restock == true
    return entry
end

-- A temporary enchant on one weapon slot (16 main hand, 17 off hand).
local function AddWeapon(itemID, slot, restock, layer)
    local slots = layer == "imbue" and seenImbues or seenSlots
    if not itemID or Full() or slots[slot] then return end
    slots[slot] = true
    local entry = Append("weapon", itemID)
    entry.slot, entry.restock, entry.enchantLayer = slot, restock == true, layer
    return entry
end

-- The one food reminder: the food it clicks, or the Well Fed spell.
local function AddFood(id, restock)
    if not id or Full() or seenFood then return end
    seenFood = true
    local entry = Append("food", id)
    entry.restock = restock == true
    return entry
end

-- One slot (rank) of a Rogue poison group, "lethal" or "nonlethal". Only the
-- first rank claims the group's aliases; candidates are the group's known
-- poisons in the order the slots take them.
local function AddPoison(group, rank, candidates, aliases)
    local spellID = candidates[rank]
    if not spellID or Full() or rank == 1 and not ClaimAliases(aliases) then return end
    local entry = Append("spell", spellID)
    entry.aura, entry.aliases, entry.candidates = spellID, aliases, candidates
    entry.poison, entry.poisonRank = group, rank
    return entry
end

function R.SameEntries(left, right)
    if not left or #left ~= #right then return false end
    local forever = NS.Client.isForever
    for index = 1, #right do
        local a, b = left[index], right[index]
        if a.kind ~= b.kind or a.id ~= b.id or a.aura ~= b.aura
            or a.slot ~= b.slot or a.aliases ~= b.aliases or a.poison ~= b.poison
            or a.poisonRank ~= b.poisonRank or a.restock ~= b.restock or a.group ~= b.group or a.notice ~= b.notice
            or a.category ~= b.category or a.ranked ~= b.ranked or a.spellName ~= b.spellName
            or a.ally ~= b.ally or a.remember ~= b.remember or a.memory ~= b.memory or a.missingOnly ~= b.missingOnly
            or a.requiredStacks ~= b.requiredStacks or a.castBuff ~= b.castBuff then
            return false
        end
        if forever and (a.option ~= b.option or a.ownAura ~= b.ownAura or a.tracking ~= b.tracking or a.unit ~= b.unit
            or a.enchantLayer ~= b.enchantLayer or a.blockingAuras ~= b.blockingAuras or a.suppressAura ~= b.suppressAura
            or a.groupTarget ~= b.groupTarget or a.manaOnly ~= b.manaOnly or a.auraUnit ~= b.auraUnit) then
            return false
        end
        if a.candidates or b.candidates then
            if not a.candidates or not b.candidates or #a.candidates ~= #b.candidates then return false end
            for offset = 1, #a.candidates do
                if a.candidates[offset] ~= b.candidates[offset] then return false end
            end
        end
    end
    return true
end

-- group is "lethal" or "nonlethal": the building buffer's candidate list.
local function AddPoisonGroup(group, aliases, priority, perCategory)
    local candidates = building[group]
    for index = #candidates, 1, -1 do candidates[index] = nil end
    for index = 1, #priority do
        local spellID = priority[index]
        if Known(spellID) then candidates[#candidates + 1] = spellID end
    end
    for rank = 1, math.min(perCategory, #candidates) do AddPoison(group, rank, candidates, aliases) end
end

local function AddRoguePoisons()
    local specID = SpecID()
    if not (specID == 259 or specID == 260 or specID == 261) then return end
    -- Dragon-Tempered Blades permits two poisons per category on Assassination.
    local perCategory = specID == 259 and Known(381801) and 2 or 1
    AddPoisonGroup("lethal", LETHAL_POISONS,
        specID == 259 and ASSASSINATION_LETHAL_POISONS or OTHER_LETHAL_POISONS, perCategory)
    AddPoisonGroup("nonlethal", NONLETHAL_POISONS, NONLETHAL_POISONS, perCategory)
end

-- Class reminders (the catalog's NS.BuffReminderClassReminders, one def per
-- switch). A reminder exists when the master switch and its own switch are on,
-- the client has it, the specialization fits and the player knows one of its
-- spells. An aura or ally reminder is one spell entry; an imbue reminder is
-- one weapon-slot entry per rule that fits. An ally entry is a group entry
-- that casts on the player's target and is satisfied by the player's own aura
-- on a member (Group.lua).
local function FirstKnown(spells, read)
    read = read or Known
    for index = 1, #spells do
        if read(spells[index]) then return spells[index] end
    end
end

-- specs is a set of specialization IDs; nil allows every specialization.
local function SpecFits(specs, specID)
    return specs == nil or specs[specID] == true
end

-- The plan of a def that is switched on for this class and exists here.
local function Wanted(c, def, class)
    if def.class == class and R.ClassReminderEnabled(c, def) then return ClassPlan(def) end
end

-- The spell an aura or ally reminder casts: the specialization's own pick
-- while it is known, else the first known one.
local function ClassCast(plan, specID)
    local preferred = plan.prefer and plan.prefer[specID]
    if preferred and Known(preferred) then return preferred end
    return FirstKnown(plan.casts)
end

-- Character history is outside profiles. Only an enabled runtime entry opens
-- it; menu previews may read the cached choice but never create or update it.
local rememberedAuras
local function RememberedCast(plan, preview)
    if not rememberedAuras and not preview then rememberedAuras = S.CharacterData("buffReminders") end
    local previous = rememberedAuras and rememberedAuras[plan.remember]
    local ranks = Public(previous) and type(previous) == "number" and plan.ranks[previous]
    local cast = ranks and FirstKnown(ranks)
    if not cast then
        for _, id in ipairs(plan.casts) do
            cast = FirstKnown(plan.ranks[id])
            if cast then break end
        end
    end
    return cast, rememberedAuras
end

-- Called only after a readable aura match, using its static alias, never an
-- aura's possibly secret spell ID. Existing UNIT_AURA refreshes own the work.
function R.RememberClassAura(entry, auraID)
    local plan, memory = entry.remember, entry.memory
    if memory and memory[plan.remember] ~= auraID then memory[plan.remember] = auraID end
    if entry.rememberedAura == auraID then return false end
    local cast = FirstKnown(plan.ranks[auraID], R.Known)
    if cast then entry.rememberedAura = auraID end
    if not cast or cast == entry.id then return false end
    entry.id, entry.spellName = cast, R.RankName(cast)
    return true
end

local function AddClassSpell(def, plan, specID, preview)
    local cast, memory
    if plan.remember then cast, memory = RememberedCast(plan, preview) else cast = ClassCast(plan, specID) end
    local entry = cast and AddSpell(cast, plan.auras[1], plan.auras)
    if entry and plan.ranked then
        entry.ranked, entry.spellName, entry.ownAura = true, R.RankName(cast), plan.own
    end
    if entry then
        entry.option, entry.remember, entry.memory, entry.missingOnly = def.key, plan.remember and plan, memory, plan.missingOnly
        if plan.auraUnit then entry.auraUnit, entry.unit = plan.auraUnit, plan.unit end
    end
    if entry and plan.kind == "ally" then entry.ally, entry.group = def, true end
end

local function AddImbues(def, plan, specID)
    for _, rule in ipairs(plan.imbues) do
        local spell = rule.spells and FirstKnown(rule.spells) or rule.spell
        local slots = rule.layer == "imbue" and seenImbues or seenSlots
        if spell and SpecFits(rule.specs, specID) and Known(spell) and SlotHolds(rule.slot, rule.equip)
            and not Full() and not slots[rule.slot] and (rule.spells or ClaimAura(spell)) then
            slots[rule.slot] = true
            local entry = Append("spell", spell)
            entry.option, entry.slot, entry.enchantLayer = def.key, rule.slot, rule.layer
            if plan.ranked then entry.spellName = R.RankName(spell) end
        end
    end
end

local function AddClassReminders(c, class, preview)
    local specID, specRead
    for _, def in ipairs(NS.BuffReminderClassReminders) do
        local plan = Wanted(c, def, class)
        if plan and not specRead and (plan.specs or plan.prefer or plan.kind == "imbue") then
            specID, specRead = SpecID(), true
        end
        if plan and SpecFits(plan.specs, specID) then
            if plan.kind == "imbue" then AddImbues(def, plan, specID) else AddClassSpell(def, plan, specID, preview) end
        end
    end
end

-- Whether an ally reminder of the player's class is switched on and its spell
-- known: then the roster and the members' auras are read (Group.lua).
function R.WantsAllies(self, read)
    local c = self.config
    if c.classReminders ~= true then return false end
    local class = PlayerClass()
    for _, def in ipairs(NS.BuffReminderClassReminders) do
        local plan = Wanted(c, def, class)
        if plan and plan.kind == "ally" and FirstKnown(plan.casts, read or R.Known) and SpecFits(plan.specs, SpecID()) then
            return true
        end
    end
    return false
end

-- The configured ID lists are parsed when their setting text changes.
local configured = { spellText = false, spells = {}, itemText = false, items = {}, itemAuras = {} }
local function ParseConfigured(c)
    if configured.spellText ~= c.spellIDs then
        local spells = configured.spells
        for index = #spells, 1, -1 do spells[index] = nil end
        for token in c.spellIDs:gmatch("%d+") do
            local spellID = ID(token)
            if spellID then spells[#spells + 1] = spellID end
        end
        configured.spellText = c.spellIDs
    end
    if configured.itemText ~= c.items then
        local items, auras = configured.items, configured.itemAuras
        for index = #items, 1, -1 do items[index], auras[index] = nil, nil end
        for item, aura in ("," .. c.items .. ","):gmatch("[,%s](%d+)%s*:%s*(%d+)%f[,%s]") do
            local itemID, auraID = ID(item), ID(aura)
            if itemID and auraID then
                local index = #items + 1
                items[index], auras[index] = itemID, auraID
            end
        end
        configured.itemText = c.items
    end
end

-- A spell the client has data for (a name); asked on compile only.
local function SpellExists(spellID)
    local name = C_Spell.GetSpellName(spellID)
    if Public(name) and name ~= nil then return true end
    undecided = true
    return false
end

local function AddConfigured(c)
    ParseConfigured(c)
    local spells, items, auras = configured.spells, configured.items, configured.itemAuras
    buildingCategory = "personal"
    -- Camp Benefits cannot be cast: the reminder is a notice without a click.
    if NS.Client.isForever and c.campfireBuff and SpellExists(R.CAMP_BENEFITS) then
        local entry = AddSpell(R.CAMP_BENEFITS, R.CAMP_BENEFITS)
        if entry then entry.notice = "camp" end
    end
    for index = 1, #spells do AddSpell(spells[index], spells[index]) end
    buildingCategory = "consumable"
    for index = 1, #items do AddItem(nil, items[index], auras[index]) end
    local mainID, offID = ID(c.mainHandItem), ID(c.offHandItem)
    local forever = NS.Client.isForever
    if mainID then AddWeapon(mainID, 16, false, forever and R.ForeverItemLayer(mainID) or nil) end
    if offID then AddWeapon(offID, 17, false, forever and R.ForeverItemLayer(offID) or nil) end
    return mainID, offID
end

-- The item a category uses: the first one in the bags (false for none), and
-- the gray restock item when none is left and restock notices are on.
local function Pick(self, c, stock)
    local itemID = FirstStocked(stock.items, c[stock.choice])
    self.stock[stock.key] = itemID or false
    if itemID then return itemID, false end
    if c.restockNotice ~= true then return nil, false end
    return Preferred(stock.items, c[stock.choice]) or stock.items[1], true
end

-- A bag item's use spell identifies buff food on this client.
local EATING_SPELLS = R.EATING_SPELLS
local CONSUMABLE, FOOD_AND_DRINK = Enum.ItemClass.Consumable, Enum.ItemConsumableSubclass.Fooddrink
local foodItems, pendingFoodItems = {}, {}

local function ForeverFood(itemID)
    local name, spellID = C_Item.GetItemSpell(itemID)
    if not Public(name) or not Public(spellID) then return nil end
    if spellID == R.NUTRITIOUS_FOOD or spellID == R.NUTRITIOUS_DRINK then return true end
    if name then return R.NutritiousName(name) end
    if C_Item.IsItemDataCachedByID(itemID) then return false end
    if not pendingFoodItems[itemID] then
        pendingFoodItems[itemID] = true
        C_Item.RequestLoadItemDataByID(itemID)
    end
end

local function IsFood(itemID)
    local food = foodItems[itemID]
    if food ~= nil then return food end
    local _, _, _, _, _, classID, subClassID = C_Item.GetItemInfoInstant(itemID)
    if not Public(classID) or not Public(subClassID) then
        undecided = true
        return nil
    end
    if classID ~= CONSUMABLE or not NS.Client.isForever and subClassID ~= FOOD_AND_DRINK then
        foodItems[itemID] = false
        return false
    end
    if NS.Client.isForever then
        food = ForeverFood(itemID)
    else
        local _, spellID = C_Item.GetItemSpell(itemID)
        if Public(spellID) and type(spellID) == "number" then food = EATING_SPELLS[spellID] == true end
    end
    if food == nil then
        undecided = true
        return nil
    end
    foodItems[itemID] = food
    return food
end

-- Reuse the highest food ID only after R.BagsChanged has reported a bag
-- update, including one in combat. R.StockChanged, previews and first builds
-- also raise the revision. If a slot or item was unreadable the next compile
-- asks again. 2026-10-26 M+ trace: every combat end compiled (a spell change
-- in combat) and scanned the bags (152 slots, 0.3 ms) with no bag update.
local census = { revision = false, best = nil }
local bagRevision, bagsReported = 0, false

function R.BagsChanged()
    bagRevision, bagsReported = bagRevision + 1, true
end

local function RefreshPending(self)
    if not self.stock.pending or self.listen.suspended then return end
    self:Compile()
    self:Update("visual")
end

function R.ItemDataLoaded(self, itemID, success, callback)
    if not Public(itemID) or type(itemID) ~= "number" then return end
    local food = pendingFoodItems[itemID]
    if food then pendingFoodItems[itemID] = nil end
    if self.stock.pendingPotion == itemID then
        self.stock.pendingPotion = nil
        R.SyncItemDataEvent(self, callback)
    elseif not food or not self.config.foreverWellFed then
        return
    end
    if not Public(success) or success ~= true then return end
    if food then bagRevision = bagRevision + 1 end
    -- The native loader can report while a bag compile is still running.
    self.context:Coalesce(0, RefreshPending):Request()
end

-- The food in the bags with the highest item ID, and whether every item the
-- scan asked about was decided.
local function ScanBags()
    local best, complete = nil, true
    for bag = 0, Constants.InventoryConstants.NumBagSlots do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if not Public(itemID) then
                complete = false
            elseif type(itemID) == "number" and (not best or itemID > best) then
                local food = IsFood(itemID)
                if food then
                    best = itemID
                elseif food == nil then
                    complete = false
                end
            end
        end
    end
    return best, complete
end

local function BagFood()
    if bagsReported and census.revision == bagRevision then return census.best end
    local best, complete = ScanBags()
    if bagsReported and complete then census.revision, census.best = bagRevision, best end
    return best
end

local function OwnedFoodChoices()
    local foods, seen = {}, {}
    for bag = 0, Constants.InventoryConstants.NumBagSlots do
        local slots = C_Container.GetContainerNumSlots(bag)
        for slot = 1, S.Finite(slots) and slots or 0 do
            local itemID = C_Container.GetContainerItemID(bag, slot)
            if S.Finite(itemID) and not seen[itemID] then
                seen[itemID] = true
                if IsFood(itemID) then
                    local name = S.PublicText(C_Item.GetItemInfo(itemID))
                    if name then foods[#foods + 1] = { id = itemID, name = name, count = ItemCount(itemID) or 0 } end
                end
            end
        end
    end
    table.sort(foods, function(a, b) return a.name < b.name or a.name == b.name and a.id < b.id end)
    return foods
end

function R.OpenFoodChoices(self, button)
    local profile, foods = NS.DB, OwnedFoodChoices()
    local function Selected(id) return ID(self.config.foodChoice) == id end
    local function Choose(id)
        if not self.active or NS.DB ~= profile or NS.InCombat() then return end
        if not id or (ItemCount(id) or 0) > 0 then S.Set("buffReminders", "foodChoice", id and tostring(id) or "") end
    end
    S.ContextMenu(button, function(_, menu)
        menu:CreateTitle(S.Text("Preferred food"))
        menu:CreateRadio(S.Text("Automatic"), Selected, Choose)
        if #foods == 0 then menu:CreateTitle(S.Text("No buff food in your bags.")) end
        for _, food in ipairs(foods) do
            local label = S.Text("%s (%d in bags)"):format(food.name, food.count)
            menu:CreateRadio(label, Selected, Choose, food.id)
        end
    end)
end

-- The food the reminder clicks: the chosen one while it is in the bags, else
-- the newest food in the bags (false for none).
local function FoodPick(c)
    local choice = ID(c.foodChoice)
    if choice then
        local count = ItemCount(choice)
        if count and count > 0 and (not NS.Client.isForever or IsFood(choice)) then return choice end
    end
    return BagFood() or false
end

-- The Well Fed aura decides; the picked food is the click action. Without
-- food in the bags the reminder is a gray restock reminder (with restock
-- notices on) or a notice without a click.
local function AddFoodReminder(self, c)
    local stock = self.stock
    local food = FoodPick(c)
    stock.food = food
    if food then
        stock.lastFood = food
        AddFood(food)
        return
    end
    local restock = c.restockNotice == true
    if restock then
        local item = ID(c.foodChoice)
        if NS.Client.isForever and item and not IsFood(item) then item = nil end
        item = item or stock.lastFood
        if item then
            AddFood(item, true)
            return
        end
    end
    local entry = AddFood(NS.Client.isForever and R.FOREVER_WELL_FED or R.WELL_FED, restock)
    if entry then entry.notice = "food" end
end

local function HasSleepingBag()
    local count = ItemCount(R.SLEEPING_BAG)
    return count ~= nil and count > 0
end

local function AddForeverConsumables(self, c)
    buildingCategory = "consumable"
    if c.foreverSleepingBag then
        local maxLevel = GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
        if Public(maxLevel) and maxLevel == false then
            self.stock.sleepingBag = HasSleepingBag()
            if self.stock.sleepingBag then
                local entry = AddItem("foreverSleepingBag", R.SLEEPING_BAG, R.WELL_RESTED)
                if entry then entry.requiredStacks, entry.suppressAura = R.WELL_RESTED_STACKS, R.SleepingBagResting end
            end
        end
    end
    if c.foreverWellFed and not Full() then AddFoodReminder(self, c) end
end

-- Automatic consumables: the first owned item of each enabled category.
-- Every evaluated pick is remembered (false for "none owned").
local function AddStocked(self, c, mainID, offID)
    if c.autoFlask and not Full() then
        local itemID, restock = Pick(self, c, STOCK[1])
        AddItem("autoFlask", itemID, FLASK_AURAS[1], restock, FLASK_AURAS)
    end
    if c.autoFood and not Full() then AddFoodReminder(self, c) end
    if c.autoRune and not Full() then
        local itemID, restock = Pick(self, c, STOCK[2])
        AddItem("autoRune", itemID, RUNE_AURAS[1], restock, RUNE_AURAS)
    end
    if c.autoWeapon and not Full() and (not mainID or not offID) then
        local itemID, restock = Pick(self, c, STOCK[3])
        if itemID and not OwnWeaponImbueKnown() then
            if not mainID and WeaponEquipped(16) then AddWeapon(itemID, 16, restock) end
            if not offID and not Full() and WeaponEquipped(17) then AddWeapon(itemID, 17, restock) end
        end
    end
end

-- The potion the player wants on the maps they picked. The item's own use
-- spell is the aura it gives, asked from the game: an item without one is
-- no reminder, one whose data has not arrived yet is found by a later compile.
local potionMaps = { text = false, maps = {} }

function R.OnPotionMap(self)
    local c = self.config
    if not c.mapPotion then return false end
    if potionMaps.text ~= c.mapPotionMaps then
        Clear(potionMaps.maps)
        for token in c.mapPotionMaps:gmatch("%d+") do
            local mapID = ID(token)
            if mapID then potionMaps.maps[mapID] = true end
        end
        potionMaps.text = c.mapPotionMaps
    end
    if not next(potionMaps.maps) then return false end
    local map = C_Map.GetBestMapForUnit("player")
    return Public(map) and potionMaps.maps[map] == true
end

-- stock.potion remembers whether the potion was in the bags, so a bag update
-- that empties or refills the stack compiles again (R.StockChanged).
local function AddMapPotion(self, c)
    local stock = self.stock
    stock.onPotionMap = R.OnPotionMap(self)
    local pending = stock.pendingPotion
    stock.pendingPotion = nil
    if not stock.onPotionMap then return end
    local itemID = ID(c.mapPotionItem)
    if not itemID then return end
    local _, aura = C_Item.GetItemSpell(itemID)
    if not Public(aura) or type(aura) ~= "number" then
        if not C_Item.IsItemDataCachedByID(itemID) then
            undecided, stock.pendingPotion = true, itemID
            if pending ~= itemID then C_Item.RequestLoadItemDataByID(itemID) end
        end
        return
    end
    local count = ItemCount(itemID)
    if count then stock.potion = count > 0 end
    if count and (count > 0 or c.restockNotice == true) then
        buildingCategory = "consumable"
        AddItem("mapPotion", itemID, aura, count == 0)
    end
end

local function PotionStockChanged(self)
    local potion = self.stock.potion
    if potion == nil then return false end
    local itemID = ID(self.config.mapPotionItem)
    local count = itemID and ItemCount(itemID)
    return count ~= nil and (count > 0) ~= potion
end

-- Whether a bag update changed one of the remembered consumable picks or
-- emptied or refilled the map potion. Item counts need no item data; a bag
-- food's use spell does (IsFood). A food whose data has not arrived keeps
-- the pick for now, so the compile is owed (stock.pending): a later one
-- asks again, at the latest at combat end (Controller.lua).
function R.StockChanged(self)
    -- This is the answer to a bag update: the bags are read again.
    bagRevision = bagRevision + 1
    local picks = self.stock
    for i = 1, #STOCK do
        local stock = STOCK[i]
        local picked = picks[stock.key]
        if picked ~= nil and (FirstStocked(stock.items, self.config[stock.choice]) or false) ~= picked then return true end
    end
    if picks.sleepingBag ~= nil and HasSleepingBag() ~= picks.sleepingBag then return true end
    undecided = false
    if picks.food ~= nil and FoodPick(self.config) ~= picks.food then return true end
    if undecided then picks.pending = true end
    if picks.forever and R.ForeverStockChanged(self, WeaponSubclass) then return true end
    return PotionStockChanged(self)
end

local function AddRaidBuff(c, buff)
    if not buff then return end
    local cast, groupCast = R.RaidBuffCast(buff)
    local entry = cast and AddSpell(cast, buff.auras[1], buff.auras)
    if entry then
        entry.group = c.groupBuff == true
        entry.castBuff = c.castGroupBuffs and buff or nil
        entry.ranked = NS.Client.isForever == true
        if entry.ranked then
            entry.spellName = R.RankName(cast)
            entry.groupTarget = entry.group and not (entry.castBuff or groupCast or buff.selfCast)
            entry.manaOnly = buff.manaOnly
            for _, spellID in ipairs(buff.dedupeRanks and buff.casts or NO_RANKS) do seenAuras[spellID] = true end
        end
    end
end

-- Returns the new list, built into the buffer the active list does not use.
function R.BuildEntries(self, previewBuffer)
    -- A preview hears no bag update, and a list that was never built (first
    -- compile, or after a disable) heard none either: both read the bags again.
    if previewBuffer or not self.list.entries then bagRevision = bagRevision + 1 end
    building = previewBuffer or (self.list.entries == buffers[1].list and buffers[2] or buffers[1])
    local list = building.list
    for index = #list, 1, -1 do list[index] = nil end
    Clear(knownSpells)
    Clear(seenAuras)
    Clear(seenSlots)
    if NS.Client.isForever then Clear(seenImbues) end
    seenFood, undecided = false, false
    local c = self.config
    local class = PlayerClass()
    buildingCategory = "class"
    R.GroupRoster(self, Known)
    local stock = self.stock
    -- A full build supersedes replies queued for the previous selection.
    if stock.pending and self.context then self.context:Cancel(RefreshPending) end
    for i = 1, #STOCK do stock[STOCK[i].key] = nil end
    stock.food, stock.potion, stock.sleepingBag = nil, nil, nil
    if c.classBuff or c.groupBuff then
        AddRaidBuff(c, R.ClassBuff(class))
        for _, extra in ipairs(R.ExtraClassBuffs(class, c)) do AddRaidBuff(c, extra) end
    end
    if c.otherClassBuffs then
        for _, other in ipairs(R.BUFF_CLASSES) do
            local buff = R.ClassBuff(other)
            if buff and other ~= class and self.group.classes[other] and (not buff.manaOnly or R.ManaClass(class)) then
                local entry = AddSpell(buff.cast, buff.auras[1], buff.auras)
                if entry then
                    entry.notice = true
                    entry.ranked = NS.Client.isForever == true
                end
            end
        end
    end
    if class and (c.classReminders == true or NS.Client.isForever) then AddClassReminders(c, class, previewBuffer) end
    buildingCategory = "personal"
    if NS.Client.modernEquipment and c.autoRoguePoisons and class == "ROGUE" then AddRoguePoisons() end
    if NS.Client.isForever then R.AddForeverSpells(self, class, AddSpell) end
    local mainID, offID = AddConfigured(c)
    if NS.Client.modernEquipment then AddStocked(self, c, mainID, offID) end
    if NS.Client.isForever then
        AddForeverConsumables(self, c)
        R.AddForeverStock(self, class, AddItem, AddWeapon, WeaponSubclass)
    end
    AddMapPotion(self, c)
    stock.pending = undecided
    return list
end
