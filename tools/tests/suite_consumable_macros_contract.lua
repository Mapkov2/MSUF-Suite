-- Consumable macros (Quality of Life): Create macro makes a character macro, the same
-- button then picks it up, and the runtime keeps its item line current outside combat.
local root = assert(arg[1], "repository root required")
local checks = 0
local function Check(value, message)
    checks = checks + 1
    assert(value, message)
end

local function CatalogMacros(NS)
    local handle = assert(io.open(root .. "/MSUF_Suite/Core/Catalog/QualityOfLifeComfort.lua", "rb"))
    local block = assert(handle:read("*a"):match("NS%.ConsumableMacros = %b{}"), "consumable macro list missing")
    handle:close()
    local chunk = assert(loadstring(block))
    setfenv(chunk, { NS = NS })
    chunk()
end

local function Run(flavor)
    local combat, cursor, printed = false, nil, 0
    local macros, items, bag, timers, frames, cooldowns = {}, {}, {}, {}, {}, {}
    local creates, edits, scans, pickups = 0, 0, 0, 0
    local accountLimit, characterLimit = 120, 30
    local NS = { Client = { isForever = flavor == "Forever", SupportsEvent = function() return true end } }
    local secret = {}
    NS.IsSecret = function(value) return value == secret end
    NS.Finite = function(value)
        return value ~= secret and type(value) == "number" and value == value and math.abs(value) < math.huge
    end
    NS.PublicText = function(value) return value ~= secret and type(value) == "string" and value ~= "" and value end
    NS.InCombat = function() return combat end
    NS.Finish = function(callback, ...) return true, callback(...) end
    NS.Dispatch = function(callback, ...) return callback(...) end
    NS.Print = function() printed = printed + 1 end
    UnitHealthMax = function() return 200000 end
    UnitPowerMax = function() return 100000 end
    Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = accountLimit, MAX_CHARACTER_MACROS = characterLimit } }
    GetNumMacros = function()
        local account, character = 0, 0
        for index in pairs(macros) do
            if index <= accountLimit then account = account + 1 else character = character + 1 end
        end
        return account, character
    end
    GetMacroIndexByName = function(name)
        for index, row in pairs(macros) do if row.name == name then return index end end
        return 0
    end
    GetMacroInfo = function(index)
        local row = macros[index]
        if row then return row.name, row.icon, row.body end
    end
    CreateMacro = function(name, icon, body, perCharacter)
        Check(not combat, "CreateMacro ran in combat")
        Check(perCharacter == true, "consumable macros must be character macros")
        local _, character = GetNumMacros()
        local index = accountLimit + character + 1
        macros[index] = { name = name, icon = icon, body = body }
        creates = creates + 1
        return index
    end
    EditMacro = function(index, name, icon, body)
        Check(not combat, "EditMacro ran in combat")
        local row = macros[index]
        Check(row ~= nil, "EditMacro wrote an unknown slot")
        -- Blizzard keeps the name and the icon when they are nil.
        macros[index] = { name = name or row.name, icon = icon or row.icon, body = body }
        edits = edits + 1
        return index
    end
    GetCursorInfo = function() return cursor end
    PickupMacro = function() pickups = pickups + 1 end
    C_Container = {
        GetContainerNumSlots = function(id) scans = scans + 1 return id == 0 and #bag or 0 end,
        GetContainerItemInfo = function(_, slot)
            local id = bag[slot]
            return id and { itemID = id, stackCount = 3 }
        end,
        GetContainerItemCooldown = function(_, slot) return 1, cooldowns[bag[slot]] or 0, 1 end,
    }
    C_Item = {
        GetItemInfo = function(id)
            local item = items[id]
            if not item then return nil end
            return item.name, "item:" .. id, 1, item.level or 1, item.required or 1,
                "Consumable", "", 20, "", 134400, 1, item.class or 0, item.subclass or 1
        end,
        IsUsableItem = function(id) return items[id] ~= nil end,
        GetItemSpell = function(id) if id == 888888 then return "Refreshment", 1232481 end end,
        RequestLoadItemDataByID = function() end,
    }
    GetTime = function() return 1 end
    C_Timer = { NewTimer = function(_, callback)
        local timer = { callback = callback }
        function timer:Cancel() self.cancelled = true end
        timers[#timers + 1] = timer
        return timer
    end }
    local function Tick()
        local pending = timers
        timers = {}
        for _, timer in ipairs(pending) do if not timer.cancelled then timer.callback() end end
    end
    local function Frame()
        local frame = { events = {}, scripts = {} }
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterAllEvents() self.events = {} end
        function frame:SetScript(name, callback) self.scripts[name] = callback end
        frames[#frames + 1] = frame
        return frame
    end
    local function Event(event, ...)
        for _, frame in ipairs(frames) do
            if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
        end
    end
    local S = { Finite = NS.Finite, CreateFrame = Frame, Text = function(text) return text end }
    local module
    S.Install = function(id, instance) Check(id == "macroBuilder", "module id changed") module = instance end
    CatalogMacros(NS)
    -- The Forever cooked food list belongs to the core (action bar flyouts share it).
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/ActionBarFlyouts.lua"))("MSUF_Suite", NS)
    local P = { NS = NS, Suite = S }
    for _, file in ipairs({ "SharedItems", "MacroConsumableData", "MacroConsumables", "MacroBuilder" }) do
        assert(loadfile(dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", file) .. ".lua"))("QoL", P)
    end
    Check(scans == 0 and #frames == 0, "load time scanned bags or allocated a frame")
    local Build = P.MacroConsumables.Build
    local defaults = { healthResetCombat = true, drinkIncludeFood = true, preferConjured = true, flaskStat = 1 }
    module.config, module.active = defaults, true

    items[5512] = { name = "Healthstone", level = 1 }
    items[118] = { name = "Potion", level = 1 }
    items[858] = { name = "Better potion", level = 2 }
    items[159] = { name = "Water", level = 1, subclass = 5 }
    items[113509] = { name = "Mage food", level = 1, subclass = 5 }
    items[1251] = { name = "Bandage", level = 1, subclass = 7 }
    items[241325] = { name = "Haste flask", level = 1, subclass = 3 }
    items[241322] = { name = "Mastery flask", level = 1, subclass = 3 }
    bag = { 5512, 118, 858, 159, 113509, 1251, 241325, 241322 }

    -- Item choice per kind and option.
    Check(Build("health", defaults) == "#showtooltip\n/castsequence reset=combat item:5512,item:858",
        "health is not Healthstone, then the best potion")
    cooldowns[858] = 30
    Check(Build("health", defaults):find("item:5512,item:118", 1, true), "a potion on cooldown displaced a ready one")
    cooldowns[858] = nil
    local options = { healthStopCasting = true, healthResetCombat = false }
    Check(Build("health", options) == "#showtooltip\n/stopcasting\n/castsequence item:5512,item:858",
        "health options were ignored")
    local body = Build("drink", defaults)
    Check(body:find("item:113509", 1, true) and not body:find("item:159", 1, true), "conjured food preference failed")
    Check(not Build("drink", defaults):find("[combat]", 1, true), "mana potion line was written while off")
    Check(Build("bandage", defaults) == "#showtooltip\n/use [nochanneling] item:1251", "bandage channel guard missing")
    Check(Build("flask", { flaskStat = 4 }):find("item:241322", 1, true), "flask stat Mastery was ignored")
    Check(Build("flask", { flaskStat = 2 }):find("item:241325", 1, true), "flask stat Haste was ignored")
    items[999999] = { name = "Unclassified solid food", level = 100, subclass = 5 }
    bag = { 999999 }
    Check(Build("drink", defaults) == nil, "unknown solid food was used as a drink")
    if flavor == "Forever" then
        items[17405] = { name = "Green Garden Tea", class = 15, subclass = 3 }
        items[17407] = { name = "Graccu's Homemade Meat Pie", subclass = 5 }
        items[999998] = { name = "Unknown holiday item", class = 15, subclass = 3 }
        bag = { 17405, 17407, 999998 }
        body = assert(Build("drink", defaults))
        Check(body:find("item:17405", 1, true) and body:find("item:17407", 1, true), "holiday drink and pie were not combined")
        Check(not body:find("item:999998", 1, true), "unknown holiday item entered the recovery macro")
        -- "Prefer conjured food" must not pick a weak conjured potion over a strong one.
        items[13446] = { name = "Major Healing Potion", level = 1 }
        items[268881] = { name = "Conjured potion", level = 1 }
        bag = { 5512, 13446, 268881 }
        Check(Build("health", defaults) == "#showtooltip\n/castsequence reset=combat item:5512,item:13446",
            "the conjured preference reached healing potions")
    end
    if flavor == "Mainline" then
        for _, id in ipairs({ 271884, 288945, 288946 }) do
            items[id] = { name = "Health potion", level = 1 }
        end
        bag = { 5512, 271884, 288945, 288946 }
        for _, id in ipairs({ 288946, 288945, 271884 }) do
            Check(Build("health", defaults) == "#showtooltip\n/castsequence reset=combat item:5512,item:" .. id,
                "health macro should select potion " .. id)
            table.remove(bag)
        end
    end
    -- An item without a known amount only has its level: that never beats a measured amount.
    local function Potion(expected, ...)
        bag = { ... }
        local text = Build("health", defaults)
        Check(text == "#showtooltip\n/castsequence reset=combat item:" .. expected,
            ("the bag with potions %s chose %s"):format(table.concat(bag, ", "), text:match("item:.*")))
    end
    if flavor == "Forever" then
        items[282011] = { name = "Starter potion", level = 5, required = 1 }
        items[13446] = { name = "Major Healing Potion", level = 55, required = 45 }
        Potion(13446, 282011, 13446)
        Potion(282011, 282011)
    else
        items[929] = { name = "Healing Potion", level = 22, required = 5 }
        items[13446] = { name = "Major Healing Potion", level = 55, required = 35 }
        items[211880] = { name = "Algari Healing Potion", level = 71, required = 71 }
        items[258138] = { name = "Potion without an amount", level = 81, required = 81 }
        Potion(211880, 929, 211880)
        Potion(288946, 13446, 288946)
        Potion(13446, 929, 13446)
        -- The potion list puts this one between the current ones and all older ones.
        Potion(258138, 258138, 211880)
        Potion(271884, 258138, 271884)
    end
    local buffFoodID = flavor == "Forever" and 6290 or 888888
    items[buffFoodID] = { name = "Verified buff food", level = 80, subclass = 5 }
    items[1113] = { name = "Conjured bread", level = 1, subclass = 5 }
    bag = { 1113, buffFoodID }
    body = assert(Build("food", defaults))
    Check(body:find("item:" .. buffFoodID, 1, true) and not body:find("item:1113", 1, true), "buff food chose ordinary bread")
    bag = { 1113, 159, buffFoodID }
    body = assert(Build("drink", defaults))
    Check(body:find("item:1113", 1, true) and not body:find("item:" .. buffFoodID, 1, true),
        "recovery consumed stat food instead of ordinary food")

    -- Create macro, then Pick up, never in combat.
    bag = { 5512, 118 }
    local function Only(event)
        local frame, count = frames[1], 0
        for _ in pairs(frame.events) do count = count + 1 end
        return count == 1 and frame.events[event] == true
    end
    module:Enable()
    Check(#frames == 1 and Only("UPDATE_MACROS"), "bag events ran with no Suite macro made")
    -- The macro list can load after the module starts; deleting the macro stops the bag events.
    macros[accountLimit + 1] = { name = "Suite Health", icon = 134400, body = "#showtooltip" }
    Event("UPDATE_MACROS")
    Check(frames[1].events.BAG_UPDATE_DELAYED, "a macro list loaded late did not start the bag events")
    Tick()
    Check(macros[accountLimit + 1].body == "#showtooltip\n/castsequence reset=combat item:5512,item:118",
        "a macro list loaded late was not refreshed")
    macros[accountLimit + 1] = nil
    Event("UPDATE_MACROS")
    Check(Only("UPDATE_MACROS") and #timers == 0, "a deleted macro kept the bag events")
    combat = true
    Check(not module:Use("health") and creates == 0, "a macro was created in combat")
    combat = false
    Check(module:Use("health") and creates == 1, "Create macro did not make the macro")
    local index = GetMacroIndexByName("Suite Health")
    Check(index > accountLimit and macros[index].body == "#showtooltip\n/castsequence reset=combat item:5512,item:118",
        "the health macro is not a character macro with the current items")
    Check(#frames == 1 and frames[1].events.BAG_UPDATE_DELAYED, "a made macro did not start the bag events")
    Check(module:Use("health") and creates == 1 and pickups == 1, "the second click did not pick the macro up")
    cursor = "item"
    Check(not module:Use("health") and pickups == 1, "an occupied cursor was overwritten")
    cursor = nil
    bag = {}
    Check(module:Use("flask") and macros[GetMacroIndexByName("Suite Flask")].body == "#showtooltip",
        "a macro with no item in the bags was not created")
    for slot = accountLimit + 3, accountLimit + characterLimit do macros[slot] = { name = "Own" .. slot, body = "" } end
    Check(not module:Use("bandage") and printed == 1 and GetMacroIndexByName("Suite Bandage") == 0,
        "a full character macro list was not refused")

    -- Bag changes rewrite only the item line; the player's icon stays; combat suspends.
    macros[index].icon = 135915
    bag = { 5512, 858 }
    Tick()
    Event("BAG_UPDATE_DELAYED")
    Event("BAG_UPDATE_DELAYED")
    Check(#timers == 1, "bag events were not coalesced")
    Tick()
    Check(macros[index].body:find("item:5512,item:858", 1, true) and macros[index].icon == 135915
        and macros[index].name == "Suite Health", "the refresh did not keep name and icon or missed the new potion")
    local before = edits
    Event("BAG_UPDATE_DELAYED")
    Tick()
    Check(edits == before, "an unchanged macro was rewritten")

    do
        local loaded, potion, requests = "ITEM_DATA_LOAD_RESULT", items[858], 0
        local perScan = NS.Client.isForever and 5 or 6
        local reads = scans
        Event(loaded, 999999, true)
        Tick()
        Check(scans == reads, "an unrelated item load scanned the bags")

        bag, items[858] = { 5512, 118, 858, 858 }, nil
        C_Item.RequestLoadItemDataByID = function(id)
            Check(id == 858, "a cached item was requested")
            requests = requests + 1
        end
        Event("BAG_UPDATE_DELAYED")
        Tick()
        Check(requests == 1 and macros[index].body:find("item:118", 1, true), "the cold potion displaced the ready one")
        reads = scans
        Event(loaded, 858, false)
        Check(#timers == 0, "a failed item load scheduled another request")
        Event(loaded, 118, true)
        Event(loaded, secret, true)
        Event(loaded, 858, secret)
        Tick()
        Check(scans == reads and requests == 1, "an unrelated or unreadable result retried the cold item")
        items[858] = potion
        Event(loaded, 858, true)
        Event(loaded, 858, true)
        Tick()
        Check(scans == reads + perScan and macros[index].body:find("item:858", 1, true), "the loaded potion missed its one refresh")
        Event(loaded, 858, true)
        Check(#timers == 0, "a duplicate success scanned warm bags")

        items[858] = nil
        Event("BAG_UPDATE_DELAYED")
        Tick()
        bag = { 5512, 118 }
        Event("BAG_UPDATE_DELAYED")
        Tick()
        Event(loaded, 858, true)
        Check(requests == 2 and #timers == 0, "a removed item still triggered bag work")

        -- A request can answer inside the call, while the scan is still running.
        C_Item.RequestLoadItemDataByID = function(id)
            items[id] = potion
            Event(loaded, id, true)
        end
        bag = { 5512, 858 }
        Event("BAG_UPDATE_DELAYED")
        Tick()
        Check(#timers == 1, "synchronous item completion missed its refresh")
        Tick()
        Check(#timers == 0 and macros[index].body:find("item:858", 1, true), "synchronous item completion did not settle")
    end
    bag = {}
    Event("BAG_UPDATE_DELAYED")
    Tick()
    Check(macros[index].body:find("item:858", 1, true), "an empty bag cleared the last item")
    combat = true
    Event("PLAYER_REGEN_DISABLED")
    local registered = 0
    for event in pairs(frames[1].events) do
        registered = registered + 1
        Check(event == "PLAYER_REGEN_ENABLED", "combat kept a bag event")
    end
    Check(registered == 1 and #timers == 0, "combat did not suspend to the resume event")
    combat = false
    bag = { 5512, 118 }
    Event("PLAYER_REGEN_ENABLED")
    Tick()
    Check(macros[index].body:find("item:5512,item:118", 1, true), "combat exit did not refresh the macro")
    module.config = { healthStopCasting = true, healthResetCombat = true }
    module:Refresh()
    Tick()
    Check(macros[index].body:find("/stopcasting", 1, true), "a settings edit did not rewrite the macro")

    -- With no stock, keep only the generated items and apply each setting independently.
    do
        local both = "#showtooltip\n/stopcasting\n/castsequence reset=combat "
        local plain = "#showtooltip\n/castsequence "
        local function RefreshHealth()
            module:Refresh()
            Tick()
            return macros[index].body
        end
        bag = { 118 }
        Check(RefreshHealth() == both .. "item:118", "stocked health macro lost its settings")
        Event("PLAYER_REGEN_DISABLED")
        combat, bag = true, {}
        module.config.healthStopCasting = false
        local prior = edits
        Check(RefreshHealth() == both .. "item:118" and edits == prior, "empty health macro changed during combat")
        combat = false
        Event("PLAYER_REGEN_ENABLED")
        Tick()
        Check(macros[index].body == plain .. "reset=combat item:118", "empty health macro still stops casting after combat")
        module.config.healthResetCombat = false
        Check(RefreshHealth() == plain .. "item:118", "empty health macro kept combat reset")
        Check(RefreshHealth() == plain .. "item:118" and edits == prior + 2, "unchanged health macro was rewritten")
        module.config.healthStopCasting, module.config.healthResetCombat = true, true
        for _, sequence in ipairs({ "item:5512", "item:118", "item:5512,item:118" }) do
            Check(Build("health", module.config, {}, plain .. sequence) == both .. sequence, "lost health sequence " .. sequence)
        end
        for _, text in ipairs({ plain .. "item:159", plain .. "item:118,item:5512", plain .. "item:999999",
            plain .. "item:5512,item:118,item:858", plain .. "item:118\n/say mine", plain .. "reset=5 item:118",
            "#showtooltip\n/other\n/castsequence item:118" }) do
            Check(Build("health", module.config, {}, text) == nil, "replaced custom health macro " .. text)
        end
        macros[index].body = secret
        Check(RefreshHealth() == secret and edits == prior + 2, "unreadable macro text was replaced")
        macros[index].body = plain .. "item:118"
        bag = { 5512, 858 }
        Check(RefreshHealth() == both .. "item:5512,item:858", "restock did not replace the previous potion")
    end

    -- The combat line of the drink macro follows its option and the mana potion in the bags;
    -- the food and drink lines keep their last item.
    macros[index + 1] = nil
    items[2455], items[3385] = { name = "Mana potion", level = 1 }, { name = "Better mana potion", level = 2 }
    module.config = { drinkCombatMana = true }
    local function Drink(...)
        bag = { ... }
        module:Refresh()
        Tick()
        return macros[GetMacroIndexByName("Suite Drink")].body
    end
    local COMBAT, WATER = "\n/use [combat] item:2455", "\n/use [nocombat] item:159"
    bag = { 2455 }
    Check(module:Use("drink") and Drink(2455) == "#showtooltip" .. COMBAT, "a mana potion alone made no combat line")
    Check(Drink(2455, 159) == "#showtooltip" .. COMBAT .. WATER, "water did not join the combat line")
    Check(Drink(2455) == "#showtooltip" .. COMBAT .. WATER, "the last water left the macro")
    Check(Drink() == "#showtooltip" .. COMBAT .. WATER, "empty bags cleared the last items")
    Check(Drink(3385) == "#showtooltip\n/use [combat] item:3385" .. WATER, "the combat line kept a used up potion")
    module.config = {}
    Check(Drink(3385) == "#showtooltip" .. WATER, "the combat line stayed after its option went off")
    macros[GetMacroIndexByName("Suite Drink")].body = "#showtooltip" .. COMBAT
    Check(Drink(2455) == "#showtooltip", "a combat line alone stayed after its option went off")

    -- The food line follows its option the same way: bread in the bags is not eaten once food is
    -- off, with or without a drink. What eats and drinks in one counts as the drink.
    local BREAD, MAGE_FOOD = "\n/use [nocombat] item:1113", "\n/use [nocombat] item:113509"
    local function Food(included, ...)
        module.config = { drinkIncludeFood = included }
        return Drink(...)
    end
    Check(Food(true, 1113, 159) == "#showtooltip" .. BREAD .. WATER, "bread and water were not combined")
    Check(Food(true) == "#showtooltip" .. BREAD .. WATER, "empty bags cleared the last food")
    Check(Food(false, 1113) == "#showtooltip" .. WATER, "the food line stayed after its option went off")
    Check(Food(true, 1113) == "#showtooltip" .. BREAD, "bread alone made no food line")
    Check(Food(false, 1113) == "#showtooltip", "a food line alone stayed after its option went off")
    before = edits
    Check(Food(false, 1113) == "#showtooltip" and edits == before, "a macro without lines was written again")
    Check(Food(false, 113509) == "#showtooltip" .. MAGE_FOOD and Food(false) == "#showtooltip" .. MAGE_FOOD,
        "the food option removed the last drink")
    macros[GetMacroIndexByName("Suite Drink")].body = "/use [nomounted] item:1113"
    Check(Food(false, 1113) == "/use [nomounted] item:1113", "the food option replaced the player's own text")
    module.active = false
    module:Disable()
    Check(next(frames[1].events) == nil and GetMacroIndexByName("Suite Health") == index, "disable kept work or removed the macro")
end

Run("Mainline")
Run("Forever")
print("suite_consumable_macros_contract: " .. checks .. " checks passed")
