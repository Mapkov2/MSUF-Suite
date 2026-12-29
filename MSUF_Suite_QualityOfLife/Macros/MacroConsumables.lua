local _, P = ...
local NS = P.NS
local Consumables = {}
P.MacroConsumables = Consumables
local Data = P.MacroConsumableData
local requests
local CONSUMABLE_CLASS, MISCELLANEOUS_CLASS, HOLIDAY_SUBCLASS = 0, 15, 3

local function Known(value)
    return not NS.IsSecret(value)
end

local function Usable(id)
    local usable = C_Item.IsUsableItem(id)
    return Known(usable) and usable == true
end

local function Remaining(bag, slot)
    local start, duration, enabled = C_Container.GetContainerItemCooldown(bag, slot)
    if not NS.Finite(start) or not NS.Finite(duration) or not NS.Finite(enabled) then return math.huge end
    if enabled ~= 1 then return math.huge end
    if start == 0 or duration == 0 then return 0 end
    local now = GetTime()
    return NS.Finite(now) and math.max(0, start + duration - now) or math.huge
end

-- What the item restores; 0 when the amount is not known.
local function Strength(definition, kind, health, mana)
    if not definition or definition.power == nil then return 0 end
    local resource = (kind == "mana" or kind == "drink") and mana or health
    return definition.power + (definition.percent or 0) * resource
end

local function BuffFood(id, subclass)
    if subclass ~= 5 then return false end
    if NS.Client.isForever then return Data.foreverBuffFood[id] == true end
    local _, spellID = C_Item.GetItemSpell(id)
    return NS.Finite(spellID) and Data.foodSpells[spellID] == true
end

local function Kind(subclass, definition, buffFood)
    if definition then return definition.kind end
    if buffFood then return "food" end
    return Data.subclasses[subclass] or "other"
end

local function Item(id, health, mana, bag, slot)
    local name, _, quality, level, required, _, _, _, _, _, _, class, subclass = C_Item.GetItemInfo(id)
    if not NS.PublicText(name) then return nil, "pending" end
    if not Known(class) or not Known(subclass) then return nil end
    -- Forever's Green Garden Tea is a Holiday item, not a Consumable.
    local holiday = NS.Client.isForever and class == MISCELLANEOUS_CLASS and subclass == HOLIDAY_SUBCLASS
    if class ~= CONSUMABLE_CLASS and not holiday then return nil end
    if not Usable(id) then return nil end
    local definition
    if holiday then
        definition = Data.forever[id]
        if not definition or definition.kind ~= "drink" then return nil end
    else
        definition = Data.Get(id)
    end
    local buffFood = BuffFood(id, subclass)
    local kind = Kind(subclass, definition, buffFood)
    if not NS.Finite(level) then level = 0 end
    if not NS.Finite(required) then required = 0 end
    if not NS.Finite(quality) then quality = 0 end
    -- Levels are no amounts: they only order the items whose amount is not known.
    local strength = Strength(definition, kind, health, mana)
    local rank = strength > 0 and 0 or required * 100000 + level * 100 + (definition and definition.rank or quality)
    return { id = id, kind = kind, strength = strength, rank = rank,
        stat = definition and definition.stat, conjured = definition and definition.conjured == true,
        recovery = definition and definition.recovery == true, buffFood = buffFood, cooldown = Remaining(bag, slot) }
end

local function AddBag(result, seen, bag, health, mana)
    local slots = C_Container.GetContainerNumSlots(bag)
    if not NS.Finite(slots) or slots < 0 or slots > 1000 then return end
    for slot = 1, slots do
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if Known(info) and type(info) == "table" then
            local id, count = info.itemID, info.stackCount
            if NS.Finite(id) and id > 0 and NS.Finite(count) and count > 0 and not seen[id] then
                seen[id] = true
                local entry, reason = Item(id, health, mana, bag, slot)
                if entry then
                    result[#result + 1] = entry
                elseif reason == "pending" then
                    requests = requests or P.Suite.QoLItemRequests()
                    requests:Request(id)
                end
            end
        end
    end
end

local function Sort(a, b)
    if a.cooldown ~= b.cooldown then return a.cooldown < b.cooldown end
    if a.strength ~= b.strength then return a.strength > b.strength end
    if a.rank ~= b.rank then return a.rank > b.rank end
    return a.id < b.id
end

function Consumables.Scan()
    if NS.InCombat() then return {} end
    if requests then requests:Reset() end
    local result, seen = {}, {}
    local health = UnitHealthMax("player")
    local mana = UnitPowerMax("player", 0)
    if not NS.Finite(health) then health = 0 end
    if not NS.Finite(mana) then mana = 0 end
    local last = NS.Client.isForever and 4 or 5
    for bag = 0, last do AddBag(result, seen, bag, health, mana) end
    table.sort(result, Sort)
    return result
end

-- A failed load can still succeed later, but must never trigger its own retry.
function Consumables.ItemLoaded(itemID, success)
    return requests and Known(success) and success == true and requests:Arrived(itemID)
end

local STATS = { "any", "haste", "criticalStrike", "mastery", "versatility" }

local function Accepts(entry, kind, options)
    if kind == "bufffood" then return entry.buffFood end
    if kind == "recoveryfood" then return not entry.buffFood and (entry.kind == "food" or entry.recovery) end
    if kind == "drink" and entry.buffFood then return false end
    if entry.kind ~= kind then return false end
    local stat = STATS[options.flaskStat] or "any"
    if kind == "flask" and stat ~= "any" and entry.stat ~= stat then return false end
    return true
end

-- "Prefer conjured food" is about food and drink; potions always rank by strength.
local CONJURED_KINDS = { drink = true, recoveryfood = true, bufffood = true }

local function Best(entries, kind, options)
    local conjured = options.preferConjured and CONJURED_KINDS[kind]
    local best
    for _, entry in ipairs(entries) do
        if Accepts(entry, kind, options) then
            if not best or entry.cooldown < best.cooldown
                or conjured and entry.conjured and not best.conjured and entry.cooldown == best.cooldown then
                best = entry
            end
        end
    end
    return best
end

local function Token(item)
    return "item:" .. item.id
end

local STOP_CASTING, RESET_COMBAT = "/stopcasting\n", "reset=combat "

-- Only reuse a complete generated Health sequence, never a player's extra commands.
local function LastHealthSequence(last, stop, reset)
    local oldStop, oldReset, start = last:match("^#showtooltip\n(.-)/castsequence (.-)()item:")
    if not start or oldStop == stop and oldReset == reset then return end
    if oldStop ~= "" and oldStop ~= STOP_CASTING or oldReset ~= "" and oldReset ~= RESET_COMBAT then return end
    local sequence = last:sub(start)
    local first, tail = sequence:match("^item:([1-9]%d*)(.*)$")
    if not first then return end
    local item = Data.Get(tonumber(first))
    if not item then return end
    if tail == "" then
        if item.kind == "stone" or item.kind == "potion" then return sequence end
    elseif item.kind == "stone" then
        local second = tail:match("^,item:([1-9]%d*)$")
        local potion = second and Data.Get(tonumber(second))
        if potion and potion.kind == "potion" then return sequence end
    end
end

-- Health is fixed: Healthstone first, then the best healing potion.
local function Health(options, entries, last)
    local stone = Best(entries, "stone", options)
    local potion = Best(entries, "potion", options)
    local stop = options.healthStopCasting and STOP_CASTING or ""
    local reset = options.healthResetCombat and RESET_COMBAT or ""
    local sequence
    if stone and potion then
        sequence = Token(stone) .. "," .. Token(potion)
    elseif stone or potion then
        sequence = Token(stone or potion)
    elseif last then
        sequence = LastHealthSequence(last, stop, reset)
    end
    if sequence then return "#showtooltip\n" .. stop .. "/castsequence " .. reset .. sequence end
end

local function IsFood(line)
    local definition = Data.Get(tonumber(line:match("%d+")))
    return definition ~= nil and definition.kind == "food"
end

local function Recovery(options, entries, lines, last)
    local drink = Best(entries, "drink", options)
    local food = options.drinkIncludeFood and Best(entries, "recoveryfood", options) or nil
    local mana = options.drinkCombatMana and Best(entries, "mana", options) or nil
    if mana then lines[#lines + 1] = "/use [combat] " .. Token(mana) end
    if drink and drink.recovery then food = nil end
    if food then lines[#lines + 1] = "/use [nocombat] " .. Token(food) end
    if drink and (not food or drink.id ~= food.id) then lines[#lines + 1] = "/use [nocombat] " .. Token(drink) end
    if drink or food or not last then return #lines > 1 end
    -- Out of food and drink: the last items stay, food and the combat line only while their option is on.
    local dropped
    for line, state in last:gmatch("(/use %[(%l+)%] item:%d+)") do
        if state == "nocombat" and not options.drinkIncludeFood and IsFood(line) then
            dropped = true
        elseif state == "nocombat" or options.drinkCombatMana and not mana then
            lines[#lines + 1] = line
        end
    end
    return #lines > 1 or dropped or last:find("[combat]", 1, true) ~= nil
end

-- kind: health, drink, food (buff food), flask or bandage; options: the module's settings;
-- entries: an earlier Scan() of this pass, if any; last: the text of the macro to update.
-- Returns the macro text, or nil in combat or when there is no replacement.
function Consumables.Build(kind, options, entries, last)
    if NS.InCombat() then return nil end
    entries = entries or Consumables.Scan()
    if kind == "health" then return Health(options, entries, last) end
    local lines = { "#showtooltip" }
    local available
    if kind == "drink" then
        available = Recovery(options, entries, lines, last)
    else
        local item = Best(entries, kind == "food" and "bufffood" or kind, options)
        if item then
            local condition = kind == "bandage" and "[nochanneling] " or "[nocombat] "
            lines[#lines + 1] = "/use " .. condition .. Token(item)
            available = true
        end
    end
    if available then return table.concat(lines, "\n") end
end
