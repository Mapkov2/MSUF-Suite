-- Floating combat text and a unit that turns after the module has read it: a boss that can be attacked only after its
-- speech, a duel, a charm. The client tells it with UNIT_FACTION or UNIT_FLAGS, once for every token of the unit, or for
-- "player" when the player turned (Blizzard_AuraContainerUtil.lua: both events invalidate the side checks). It selects
-- nothing again and keeps the nameplate (Blizzard_NamePlateUnitFrame.lua repaints it in place on UNIT_FACTION).
-- usage: lua suite_floating_combat_text_sides_contract.lua <suite root>
local root = assert(arg[1], "suite root required")
local ID, MAX_UNIT_TOKENS = "floatingCombatText", 4 -- Constants.UnitEventConstants.MAX_UNIT_TOKENS_IN_EVENT
local OWN, ALL_ENEMIES, CURRENT_TARGET = 1, 2, 3
local NAMEPLATE = 1 -- hitSide: above the nameplate
local SOURCES = { "Your hits", "All hits on enemies", "All hits on current target" }
local NOOP = function() end
local secret = {} -- the amount of UNIT_COMBAT
wipe = function(map) for key in pairs(map) do map[key] = nil end return map end

-- A client with the real catalog entry, runtime, timers and combat text files. No order is documented for the events of
-- one unit's tokens: targetFirst picks one.
local function Open(isForever, source, targetFirst, hitSide)
    local W = { lines = 0, asked = 0, units = {}, frames = {}, grouped = source ~= OWN, charmed = false, away = false }
    local widget = {}
    for name in ([[SetFrameStrata EnableMouse SetFrameLevel SetJustifyH SetJustifyV SetTextColor SetOrder SetFromAlpha
        SetToAlpha SetDuration SetStartDelay ClearAllPoints SetPoint SetSize SetAllPoints SetWordWrap SetNonSpaceWrap
        SetClipsChildren SetOffset Play Stop Restart Show Hide]]):gmatch("%a+") do widget[name] = NOOP end
    function widget:GetFrameLevel() return 0 end
    function widget:SetFont(path, size, flags)
        self.path, self.size, self.flags = path, size, flags
        W.fontWrites = (W.fontWrites or 0) + 1
        return true
    end
    function widget:SetShadowColor(_, _, _, alpha) self.shadowAlpha = alpha end
    function widget:SetShadowOffset(x, y) self.dx, self.dy = x, y end
    function widget:SetFormattedText() W.lines = W.lines + 1 end
    widget.SetText = widget.SetFormattedText
    function widget:SetScript(name, fn) self.scripts[name] = fn end
    function widget:RegisterEvent(event) self.events[event] = true end
    function widget:RegisterUnitEvent(event, ...)
        assert(select("#", ...) <= MAX_UNIT_TOKENS, "the client filters at most four units for one frame")
        local units = {}
        for i = 1, select("#", ...) do units[(select(i, ...))] = true end
        self.events[event] = units -- a second call replaces the filter
    end
    function widget:UnregisterEvent(event) self.events[event] = nil end
    function widget:UnregisterAllEvents() wipe(self.events) end
    local function New()
        local frame = setmetatable({ events = {}, scripts = {} }, { __index = widget })
        W.frames[#W.frames + 1] = frame
        return frame
    end
    widget.CreateAnimationGroup, widget.CreateAnimation = New, New

    -- hostile and immune are the unit's own state, charmed and away (a vehicle, a teleport) the player's.
    function W.Unit(token, hostile)
        local unit = { token = token, hostile = hostile, immune = false, up = false, plate = {} }
        function unit.plate:GetUnit() return unit.token end
        W.units[#W.units + 1] = unit
        return unit
    end
    local function Resolve(token)
        if token == "target" then return W.target end
        for _, unit in ipairs(W.units) do if unit.up and unit.token == token then return unit end end
    end
    UnitCanAttack = function(_, token)
        W.asked = W.asked + 1
        local unit = Resolve(token)
        return unit ~= nil and unit.hostile ~= W.charmed and not unit.immune and not W.away
    end
    C_NamePlate = {
        GetNamePlateForUnit = function(token)
            local unit = Resolve(token)
            return unit and unit.up and unit.plate or nil
        end,
        GetNamePlates = function()
            local list = {}
            for _, unit in ipairs(W.units) do if unit.up then list[#list + 1] = unit.plate end end
            return list
        end,
    }
    function W.Fire(event, ...)
        for i = 1, #W.frames do
            local frame = W.frames[i]
            local wanted = frame.events[event]
            if wanted and (wanted == true or wanted[(...)]) then frame.scripts.OnEvent(frame, event, ...) end
        end
    end
    -- One event for every token of the unit.
    function W.Tell(event, unit, ...)
        local first, second = W.target == unit and "target", unit.up and unit.token
        if not targetFirst then first, second = second, first end
        if first then W.Fire(event, first, ...) end
        if second then W.Fire(event, second, ...) end
    end
    function W.Select(unit)
        if W.target ~= nil then
            W.target = nil
            W.Fire("PLAYER_TARGET_CHANGED")
        end
        if not unit then return end
        W.target = unit
        W.Fire("PLAYER_TARGET_CHANGED")
    end
    function W.AddPlate(unit)
        unit.up = true
        W.Fire("NAME_PLATE_UNIT_ADDED", unit.token)
    end
    function W.RemovePlate(unit)
        W.Fire("NAME_PLATE_UNIT_REMOVED", unit.token)
        unit.up = false
    end
    -- The lines drawn for one hit on the unit.
    function W.Hit(unit)
        local before = W.lines
        W.Tell("UNIT_COMBAT", unit, "WOUND", "", secret, 1)
        return W.lines - before
    end
    -- The lines that still move above the unit's nameplate.
    function W.Above(unit)
        local count = 0
        for _, slot in ipairs(W.M.display.slots) do if slot.anchor == unit.plate then count = count + 1 end end
        return count
    end
    -- The units whose event reaches the module.
    function W.Heard(event)
        local units = {}
        for _, frame in ipairs(W.frames) do
            local wanted = frame.events[event]
            if wanted == true then return "every unit" end
            for unit in pairs(wanted or {}) do units[#units + 1] = unit end
        end
        table.sort(units)
        return table.concat(units, " ")
    end

    UIParent = New()
    GetTime, UnitName, GetRealmName = function() return 1 end, function() return "Tester" end, function() return "Realm" end
    Enum = { PowerType = { Mana = 0, Rage = 1, ComboPoints = 4 } }
    IsInGroup = function() return W.grouped end
    local cvars = {}
    C_CVar = { GetCVar = function(key) return cvars[key] or "1" end,
        SetCVar = function(key, value) cvars[key] = tostring(value) return true end }
    C_Timer = { After = NOOP }
    UnitLevel, UnitXP, UnitXPMax = function() return 20 end, function() return 10 end, function() return 1000 end
    C_CombatText = { GetActiveUnit = function() return "player" end }
    local S = { instances = {} }
    local NS = {
        Suite = S, RootDB = {}, Client = { isForever = isForever, SupportsEvent = function() return true end },
        Public = function(value) return value ~= secret end, IsSecret = function(value) return value == secret end,
        Finite = function(value) return type(value) == "number" end, Safety = { IsForbidden = function() return false end },
        Dispatch = function(fn, ...) return fn(...) end, InCombat = function() return false end,
        Text = function(text) return text end, Skin = { Release = NOOP },
    }
    _G.MSUFSuite = NS
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/QualityOfLifeCombatText.lua"))("MSUF_Suite", NS)
    S.catalog, S.CreateFrame, S.CreateFontString, S.HonorProgress = NS.SuiteCatalog, New, New, NOOP
    S.RGB, NS.GlobalFontPath, S.ResolveFont = function() return 1, 1, 1 end, function() return "font" end, NOOP
    assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", NS)
    NS.QoLCardPalette = {}
    local P = {}
    for _, file in ipairs({ "MSUF_Suite_Modules/Runtime", "MSUF_Suite_Modules/Timers",
        "MSUF_Suite_QualityOfLife/Bootstrap",
        "MSUF_Suite_QualityOfLife/CombatText/FloatingTextDisplay", "MSUF_Suite_QualityOfLife/CombatText/FloatingTextGains",
        "MSUF_Suite_QualityOfLife/CombatText/FloatingCombatText" }) do
        assert(loadfile(root .. "/" .. file .. ".lua"))(file:match("^[^/]+"), P)
    end
    local M = assert(S.instances[ID])
    M.config = {}
    for key, rule in pairs(S.catalog[ID].rules) do M.config[key] = rule.default end
    M.config.hitSource = source
    if hitSide then M.config.hitSide = hitSide end
    W.M = M
    M.context = S.NewContext(ID)
    -- As the controller starts and stops a module and applies a changed setting.
    function W.Start() M.active = true M:Enable() end
    function W.Stop() M.active = false M:Disable() M.context:Release() end
    function W.Choose(choice) M.config.hitSource = choice M:Refresh() end
    W.Start()
    return W
end

local where
local function Check(actual, expected, message)
    if actual ~= expected then error(("%s: %s (%s instead of %s)"):format(where, message, tostring(actual), tostring(expected)), 2) end
end

do
    local W = Open(false, ALL_ENEMIES)
    local module = W.M
    local c, slot = module.config, module.display.slots[1]
    assert(slot.normal.flags == "OUTLINE" and slot.critical.flags == "OUTLINE" and slot.normal.shadowAlpha == 0)
    c.fontOutline, c.fontRendering = 3, 2
    c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance = true, 55, 2
    module:Refresh()
    for _, text in ipairs({ slot.normal, slot.critical }) do
        assert(text.flags == "THICKOUTLINE,MONOCHROME" and text.shadowAlpha == .55 and text.dx == 2 and text.dy == -2)
    end
    local writes = W.fontWrites
    c.hitSide = 2
    module:Refresh()
    assert(W.fontWrites == writes, "moving a text lane wrote all fonts again")
    c.fontRendering = 3
    module:Refresh()
    assert(slot.normal.flags == "OUTLINE,SLUG" and slot.critical.shadowAlpha == 0 and slot.critical.dx == 0)
    assert(c.fontShadow and c.fontShadowOpacity == 55 and c.fontShadowDistance == 2)
    W.Stop()
end

-- The selected unit can be attacked only later.
local function SelectedUnit(isForever, source, targetFirst)
    local W = Open(isForever, source, targetFirst)
    local boss, friend = W.Unit("nameplate1", true), W.Unit("nameplate2", false)
    boss.immune = true
    W.AddPlate(boss)
    W.AddPlate(friend)
    W.Select(boss)
    Check(W.Hit(boss), 0, "a hit on a boss that cannot be attacked was drawn")
    W.Tell("UNIT_FLAGS", boss)
    Check(W.Hit(boss), 0, "flags that change nothing made the talking boss an enemy")
    boss.immune = false
    W.Tell("UNIT_FLAGS", boss)
    Check(W.Hit(boss), 1, "the hits on a boss that can be attacked now stay hidden until it is selected again")
    -- An immune phase: what already burns on the boss still ticks.
    boss.immune = true
    W.Tell("UNIT_FLAGS", boss)
    Check(W.Hit(boss), 1, "a boss that turned immune lost its last ticks")
    W.Select(boss)
    Check(W.Hit(boss), 0, "a hit on a boss selected in its immune phase was drawn")
    boss.immune = false
    W.Tell("UNIT_FLAGS", boss)
    Check(W.Hit(boss), 1, "the hits did not come back after the immune phase")
    -- The player can attack nothing during a teleport or in a vehicle.
    W.away = true
    W.Select(boss)
    Check(W.Hit(boss), 0, "a hit was drawn while the player cannot attack")
    W.away = false
    W.Fire("UNIT_FLAGS", "player")
    Check(W.Hit(boss), 1, "the hits stay hidden after the player could not attack for a while")
    -- A loading screen and a restarted module go on listening.
    for _, again in ipairs({ function() W.Fire("PLAYER_ENTERING_WORLD", false, false) end, function() W.Stop() W.Start() end }) do
        boss.immune = true
        W.Select(boss)
        again()
        boss.immune = false
        W.Tell("UNIT_FLAGS", boss)
        Check(W.Hit(boss), 1, "a loading screen or a restart lost the listener of the talking boss")
    end
    -- Flags also change with every stun and every change of combat: an enemy is not read again for them.
    local asked = W.asked
    W.Tell("UNIT_FLAGS", boss)
    Check(W.asked, asked, "the flags of an enemy read its side again")
    if source ~= ALL_ENEMIES then
        W.Fire("UNIT_FLAGS", "player")
        Check(W.asked, asked, "the player's flags read the side of an enemy again")
        Check(W.Heard("UNIT_FLAGS"), "player target", "the flags of other units reach the module")
    end
    -- Only the faction makes a friend of an enemy.
    W.Select(friend)
    friend.hostile = true
    W.Tell("UNIT_FACTION", friend)
    Check(W.Hit(friend), 1, "a friend that turned hostile shows no hits")
    friend.hostile = false
    W.Tell("UNIT_FACTION", friend)
    Check(W.Hit(friend), 0, "an enemy that turned friendly still shows hits")
    -- In a group "Your hits" draws nothing and listens to nothing; alone again it goes on.
    boss.immune = true
    W.Select(boss)
    if source == OWN then
        W.grouped = true
        W.Fire("GROUP_ROSTER_UPDATE")
        Check(W.Heard("UNIT_FLAGS"), "", "Your hits kept the flags listener in a group")
        W.grouped = false
        W.Fire("GROUP_ROSTER_UPDATE")
        boss.immune = false
        W.Tell("UNIT_FLAGS", boss)
        Check(W.Hit(boss), 1, "the hits stay hidden after the group was left")
        boss.immune = true
        W.Select(boss)
    end
    -- Another choice in the menu, while the boss still talks.
    W.grouped = false
    for _, choice in ipairs({ OWN, CURRENT_TARGET, ALL_ENEMIES, CURRENT_TARGET, ALL_ENEMIES, OWN }) do
        W.Choose(choice)
        Check(W.Hit(boss), 0, "a change to " .. SOURCES[choice] .. " drew a hit on the talking boss")
        boss.immune = false
        W.Tell("UNIT_FLAGS", boss)
        Check(W.Hit(boss), 1, "a change to " .. SOURCES[choice] .. " lost the listener of the talking boss")
        boss.immune = true
        W.Select(boss)
    end
    W.Stop()
    for _, frame in ipairs(W.frames) do Check(next(frame.events), nil, "a stopped module still listens") end
end

-- "All hits on enemies": a unit turns under its nameplate while another enemy is selected.
local function BesideTarget(isForever, targetFirst)
    local W = Open(isForever, ALL_ENEMIES, targetFirst, NAMEPLATE)
    local boss, add, friend = W.Unit("nameplate1", true), W.Unit("nameplate2", true), W.Unit("nameplate150", false)
    add.immune = true
    for _, unit in ipairs({ boss, add, friend }) do W.AddPlate(unit) end
    W.Select(boss)
    local function Shown(onBoss, onAdd, onFriend, when)
        Check(W.Hit(boss), onBoss, "lines for a hit on the selected enemy " .. when)
        Check(W.Hit(add), onAdd, "lines for a hit on the unit beside it " .. when)
        Check(W.Hit(friend), onFriend, "lines for a hit on the friend " .. when)
    end
    Shown(1, 0, 0, "while the unit beside it cannot be attacked")
    add.immune = false
    W.Tell("UNIT_FLAGS", add)
    Shown(1, 1, 0, "after it can be attacked")
    W.Select(add)
    W.Select(boss)
    Shown(1, 1, 0, "after it was selected for a while")
    -- A charm: the numbers it already got finish their way, a new hit draws none.
    local above = W.Above(add)
    add.hostile = false
    W.Tell("UNIT_FACTION", add)
    Check(W.Above(add), above, "lines above a unit that turned friendly")
    Shown(1, 0, 0, "after it turned friendly")
    -- The client reuses the frame of a nameplate that left.
    W.RemovePlate(add)
    Check(W.Above(add), 0, "lines above the nameplate of a turned unit that left")
    W.AddPlate(add)
    add.hostile = true
    W.Tell("UNIT_FACTION", add)
    Shown(1, 1, 0, "after it turned hostile again")
    -- A duel: the last unit of the token list turns.
    friend.hostile = true
    W.Tell("UNIT_FACTION", friend)
    Shown(1, 1, 1, "after the friend turned hostile")
    friend.hostile = false
    W.Tell("UNIT_FACTION", friend)
    -- An immune phase: what already burns on the unit still ticks.
    add.immune = true
    W.Tell("UNIT_FLAGS", add)
    Shown(1, 1, 0, "after it turned immune")
    add.immune = false
    W.Tell("UNIT_FLAGS", add)
    -- The player is charmed: every side is the other one.
    W.charmed = true
    W.Fire("UNIT_FACTION", "player")
    Shown(0, 0, 1, "after the player was charmed")
    W.charmed = false
    W.Fire("UNIT_FACTION", "player")
    Shown(1, 1, 0, "after the charm on the player ended")
    -- The nameplate comes up while the player can attack nothing.
    W.RemovePlate(add)
    W.away = true
    W.Fire("UNIT_FLAGS", "player")
    W.AddPlate(add)
    Shown(1, 0, 0, "while the player cannot attack")
    W.away = false
    local asked = W.asked
    W.Fire("UNIT_FLAGS", "player")
    Check(W.asked - asked, 2, "sides read after the player's flags: only those of the units without hits")
    Shown(1, 1, 0, "after the player could not attack for a while")
    asked = W.asked
    W.Tell("UNIT_FLAGS", add)
    Check(W.asked, asked, "the flags of an enemy read its side again")
    -- Only this choice hears the other units, also after a change in the menu.
    for _, event in ipairs({ "UNIT_FACTION", "UNIT_FLAGS" }) do
        local _, units = W.Heard(event):gsub("%S+", "")
        Check(units, 152, event .. " of the player, the target and every nameplate")
    end
    W.Choose(CURRENT_TARGET)
    for _, event in ipairs({ "UNIT_FACTION", "UNIT_FLAGS" }) do
        Check(W.Heard(event), "player target", event .. " is heard for other units than the target's hits need")
    end
    Shown(1, 0, 0, "when only the target's hits are wanted")
    add.immune = true
    W.Choose(ALL_ENEMIES)
    Shown(1, 0, 0, "after a change back to all enemies")
    add.immune = false
    W.Tell("UNIT_FLAGS", add)
    Shown(1, 1, 0, "after the change back, once it can be attacked")
    W.Stop()
    for _, frame in ipairs(W.frames) do Check(next(frame.events), nil, "a stopped module still listens") end
end

for _, isForever in ipairs({ true, false }) do
    for _, targetFirst in ipairs({ true, false }) do
        where = ("%s, beside the target, %s first"):format(isForever and "Forever" or "Retail", targetFirst and "target" or "nameplate")
        BesideTarget(isForever, targetFirst)
    end
    for source, choice in ipairs(SOURCES) do
        for _, targetFirst in ipairs({ true, false }) do
            where = ("%s, %s, %s first"):format(isForever and "Forever" or "Retail", choice, targetFirst and "target" or "nameplate")
            SelectedUnit(isForever, source, targetFirst)
        end
    end
end
print("Floating combat text: hits follow a unit that turns later, selected or beside the target, on Forever and Retail")
