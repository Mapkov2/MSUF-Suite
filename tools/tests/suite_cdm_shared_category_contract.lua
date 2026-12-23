local root = assert(arg[1], "repository root required")
-- Spells that share a cooldown category: a Shaman's Earth Shock also puts Flame Shock and Frost Shock on cooldown.
-- SPELL_UPDATE_COOLDOWN names only the spell that was cast and carries its category (SpellBookDocumentation.lua), so
-- every spell's icon follows that one event.
--   * Each icon reads its spell once per event, also when the cast routes to two icons.
--   * A cast without a category (nil or 0) reads the cast spell alone while icons ignore the global cooldown.
--   * "Sound when used" belongs to the spell that was cast. Two casts of one frame both run before the first event
--     arrives (it is a unique event): each still plays its own sound.
--   * The sound costs an unchanged icon nothing: no effects are drawn again.
--   * Items and potions keep their own events: the bags start an item, the item names the source of a potion.
-- Runs on the runtime contract's boot (every product file, both clients) up to its first enable.
local CLIENTS = { "IsRetail", "IsForever" }

-- Set before the product loads: it keeps the C_Spell and C_SpellBook functions. The client answers every rank of
-- every shock with the shared cooldown; times are secret in combat, isActive and isOnGCD never are.
local MODEL = [=[
do (function()
    local GCD, SHARED = 1.5, 6
    CLIENT = { gcd = -100, shared = -100, mastery = -100, trinket = -100 }
    local SHOCKS = { [8042] = "Earth Shock", [10414] = "Earth Shock", [8050] = "Flame Shock", [8056] = "Frost Shock" }
    for spell, name in pairs(SHOCKS) do names[spell], known[spell] = name, true end
    names[403], known[403] = "Lightning Bolt", true
    names[16166], known[16166] = "Elemental Mastery", true
    local function Runs(spell, ignoreGCD)
        if SHOCKS[spell] and CLIENT.shared + SHARED > now then return CLIENT.shared, SHARED, false end
        if spell == 16166 and CLIENT.mastery + SHARED > now then return CLIENT.mastery, SHARED, false end
        if not ignoreGCD and CLIENT.gcd + GCD > now then return CLIENT.gcd, GCD, true end
        return 0, 0, false
    end
    C_Spell.GetSpellCooldown = function(spell)
        cdCalls = cdCalls + 1
        cdSpells[spell] = (cdSpells[spell] or 0) + 1
        if CLIENT.onRead then CLIENT.onRead(spell) end
        local start, length, onGCD = Runs(spell)
        return { isActive = length > 0, isOnGCD = onGCD, isEnabled = true, startTime = combat and SECRET_NUM or start,
            duration = combat and SECRET_NUM or length }
    end
    C_Spell.GetSpellCooldownDuration = function(spell, ignoreGCD) return NewDuration(combat, Runs(spell, ignoreGCD)) end
    GetInventoryItemCooldown = function(_, slot)
        if slot == 13 and CLIENT.trinket + SHARED > now then return CLIENT.trinket, SHARED, 1 end
        return 0, 0, 1
    end
    C_SpellBook.IsSpellKnown = function(spell, bank) return bank ~= 1 and known[spell] == true end
    C_SpecializationInfo.GetCombatConfigIDForSpecGroup = function() end
    scrubsecretvalues = function(...)
        local values = { ... }
        for i = 1, select("#", ...) do if IsSecret(values[i]) then values[i] = nil end end
        return unpack(values, 1, select("#", ...))
    end
end)() end
]=]

local CHECKS = [=[
do (function()
    local event, CATEGORY, RECOVERY = "SPELL_UPDATE_COOLDOWN", 19, 133
    local played = {}
    PlaySoundFile = function(file) played[#played + 1] = file return true end
    config = S.Config(ID)
    config.captured, config.defaultsVersion = true, Suite.CDM.DEFAULTS_VERSION
    module.config, module.context, module.active = config, S.NewContext(ID), true
    module:Enable()
    Run()
    S.states[ID].active = true
    config.spellsData = assert(Codec.EncodeSpells({ e = { s8042 = { usedSound = "file:1" }, s8050 = { usedSound = "file:2" },
        s8056 = { usedSound = "file:3" }, s403 = { usedSound = "file:4" }, s16166 = { usedSound = "file:5" },
        e13 = { usedSound = "file:6" } } }))
    local function Bar(...)
        config.listsData = assert(Codec.EncodeLists({ v = 1, specs = { [C.state.specID] = { ess = { ... } } } }))
        module:Refresh()
        Run(5)
    end
    local function Cooling(key)
        local entry = assert(C.entries[key], key)
        local swipe = assert(entry.icon, key .. " has no icon").cd.running
        assert((entry.cooling == true) == (swipe ~= nil and swipe.length == 6), key .. ": the swipe and the state disagree")
        return entry.cooling == true
    end
    local function Cast(spell, category)
        CLIENT.gcd = now
        if spell ~= 403 then CLIENT.shared = now end
        cdCalls, cdSpells = 0, {}
        for i = #played, 1, -1 do played[i] = nil end
        assert(Fire(event, spell, nil, category, RECOVERY, nil))
    end
    -- No event tells the end of a cooldown: the swipes that run out do.
    local function Over()
        Run(6.1)
        for i = 1, #all do
            local widget = all[i]
            local run = widget.kind == "Cooldown" and widget.running
            if run and run.start + run.length <= now then
                widget.running = nil
                if widget.scripts.OnCooldownDone then widget.scripts.OnCooldownDone(widget) end
            end
        end
        Run(1)
    end

    for _, fight in ipairs({ false, true }) do
        for _, showGCD in ipairs({ false, true }) do
            local where = (fight and " in combat" or "") .. (showGCD and " with the global cooldown shown" or "")
            config.showGCD = showGCD
            Bar("s8042", "s8050", "s8056", "s403")
            if fight then Fire("PLAYER_REGEN_DISABLED") end
            combat = fight
            -- The cast names the learned rank on WoW Forever.
            for cast, spell in ipairs({ C.Ranks.on and 10414 or 8042, 8050, 8056 }) do
                assert(not (Cooling("s8042") or Cooling("s8050") or Cooling("s8056")), "the shocks start ready" .. where)
                Cast(spell, CATEGORY)
                for _, key in ipairs({ "s8042", "s8050", "s8056" }) do
                    assert(Cooling(key), key .. " looks ready after " .. names[spell] .. where)
                end
                assert(not Cooling("s403"), "a spell of no category cools down" .. where)
                assert(#played == 1 and played[1] == cast, names[spell] .. " played " .. table.concat(played, ",") .. where)
                for id, reads in pairs(cdSpells) do
                    assert(type(id) ~= "number" or reads == 1, id .. " was read " .. reads .. " times" .. where)
                end
                Over()
            end
            for _, none in ipairs({ false, 0, SECRET_NUM }) do
                Cast(403, none or nil)
                assert(showGCD or cdCalls == 1, "a cast without a category read " .. cdCalls .. where)
                assert(not Cooling("s8050") and #played == 0, "the global cooldown counts as a shared one" .. where)
                Over()
            end
            combat = false
            if fight then Fire("PLAYER_REGEN_ENABLED") end
            Run(1)
        end
    end
    config.showGCD = false

    -- Two casts of one frame: both cooldowns run when the first event arrives. Elemental Mastery is off the global one.
    Bar("s8042", "s8050", "s8056", "s16166", "e13")
    local shock, trinket = { 8042, nil, CATEGORY, RECOVERY }, { 99123, nil, 1141, nil, assert(C.entries.e13.itemID) }
    local mastery, uncategorized = { 16166, nil, 1158 }, { 16166 }
    local function Frame(what, sounds, ...)
        for i = #played, 1, -1 do played[i] = nil end
        for i = 1, select("#", ...) do
            local cast = select(i, ...)
            CLIENT[cast == shock and "shared" or cast == trinket and "trinket" or "mastery"] = now
        end
        for i = 1, select("#", ...) do Fire(event, unpack((select(i, ...)), 1, 5)) end
        Fire("BAG_UPDATE_COOLDOWN")
        Run(.1)
        assert(table.concat(played, ",") == sounds, what .. " played " .. table.concat(played, ",") .. ", not " .. sounds)
    end
    for _, fight in ipairs({ false, true }) do
        combat = fight
        Frame("a shock, then a second spell", "1,5", shock, uncategorized) Over()
        Frame("a shock, then a second spell with a category", "1,5", shock, mastery) Over()
        Frame("a spell with a category, then a shock", "5,1", mastery, shock) Over()
        Frame("a shock, then a trinket", "1,6", shock, trinket) Over()
        Frame("a trinket, then a shock", "6,1", trinket, shock) Over()
        -- The sound that was kept back ends with its frame.
        Frame("a shock", "1", shock)
        Fire(event, 8050, nil, CATEGORY, RECOVERY)
        assert(#played == 1, "a shock that was not cast played its sound later")
        Over()
    end
    combat = false
    -- Only the bags tell of an item whose event names no icon (another rank).
    CLIENT.trinket = now
    Frame("a shock, then an unnamed item", "1,6", shock)
    Over()
    -- A cast that is announced while the other icons are painted.
    CLIENT.onRead = function(spell)
        if spell ~= 8050 then return end
        CLIENT.onRead, CLIENT.mastery = nil, now
        Fire(event, 16166)
    end
    Frame("a shock with a cast inside its event", "1,5", shock)
    Over()

    -- The same event again changes nothing, with or without the sound.
    local updates, Update = 0, C.Effects.Update
    C.Effects.Update = function(...) updates = updates + 1 return Update(...) end
    Cast(8042, CATEGORY)
    assert(updates == 3 and C.entries.s16166.ov.usedSound, "a shock drew the effects of " .. updates .. " icons")
    updates = 0
    Fire(event, 8042, nil, CATEGORY, RECOVERY, nil)
    assert(updates == 0, "an unchanged shock drew the effects of " .. updates .. " icons again")
    C.Effects.Update = Update
    Over()

    -- An error while the other icons are painted leaves no sound kept back for good.
    C.Effects.Update = function(entry, ...)
        if entry == C.entries.s8050 then error("paint") end
        return Update(entry, ...)
    end
    dispatch.expect = true
    Cast(8042, CATEGORY)
    dispatch.expect = false
    assert(#dispatch.errors == 1 and #played == 1, "fixture: no error in the shared pass")
    dispatch.errors[1], C.Effects.Update = nil, Update
    Over()
    CLIENT.shared = now
    Fire(event)
    assert(table.concat(played, ",") == "1,1,2,3", "after an error the sounds were " .. table.concat(played, ","))
    Over()

    -- The cast shock needs no icon of its own.
    Bar("s8050", "s8056")
    Cast(8042, CATEGORY)
    assert(Cooling("s8050") and Cooling("s8056") and #played == 0, "a shock that is on no bar left the others ready")
    Over()

    -- The spell ID of the cast routes to two icons (an override): the event still paints each icon once.
    Bar("s8042", "s8050", "s8056")
    C.Index.AddSpell(C.entries.s8050, 8042)
    assert(C.Index.hasSharedTimeSpells, "fixture: no shared spell ID")
    Cast(8042, CATEGORY)
    assert(Cooling("s8042") and Cooling("s8050") and Cooling("s8056"), "a shared spell ID lost the shared cooldown")
    for _, id in ipairs({ 8050, 8056 }) do assert(cdSpells[id] == 1, id .. " was read " .. tostring(cdSpells[id]) .. " times") end
    Over()

    -- Two icons that follow the cast and show the same spell share one read.
    Bar("s8050", "s8056")
    Bar("s8042", "s8050", "s8056")
    assert(not C.Index.hasSharedTimeSpells, "fixture: the spell ID is still shared")
    C.Index.AddSpell(C.entries.s8056, 8050)
    C.entries.s8056.spell = 8050
    Cast(8042, CATEGORY)
    assert(cdSpells[8050] == 1, "two icons read their spell " .. tostring(cdSpells[8050]) .. " times")
    C.entries.s8056.spell = 8056
    Over()

    -- Only an item names the source of a potion.
    local potion = assert(C.entries.b52, "fixture: no potion")
    potion.catSpell, potion.catItem = 431932, 212265
    Fire(event, 431933, nil, 4, RECOVERY, nil)
    assert(potion.catSpell == 431932 and potion.catItem == 212265, "a spell replaced the item of a potion")
    Fire(event, 431933, nil, 4, nil, 212266)
    assert(potion.catSpell == 431933 and potion.catItem == 212266, "a potion lost its item")
    assert(#dispatch.errors == 0, dispatch.errors[1])
end)() end
]=]

local handle = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_contract.lua", "rb"))
local boot = handle:read("*a"):gsub("\r\n", "\n")
handle:close()
local function Cut(text, mark)
    local at = assert(text:find(mark, 1, true), "fixture text: " .. mark)
    return text:sub(1, at - 1), text:sub(at)
end
boot = Cut(boot, "------------------------------------------------------------------ enable: capture")
local before, after = Cut(boot, "------------------------------------------------------------------ boot: core")
for _, client in ipairs(CLIENTS) do
    local head, tail = Cut(after, "IsRetail=true,")
    local code = before .. MODEL .. head .. client .. "=true," .. tail:sub(#"IsRetail=true," + 1) .. CHECKS
    assert(loadstring(code, "@shared_category:" .. client))()
    scrubsecretvalues = nil
    local fallback = before .. MODEL .. "scrubsecretvalues = nil\n" .. head .. client .. "=true," .. tail:sub(#"IsRetail=true," + 1) .. CHECKS
    assert(loadstring(fallback, "@shared_category_fallback:" .. client))()
end
print("CDM shared cooldown categories passed")
