local root = assert(arg[1], "repository root required")
local flavor = arg[2] or "Mainline"
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local inside, housing, health = false, false, 100
local W = H.New(root, flavor, { beforeModules = function(world)
    local G = world.G
    -- Native Buttons take the pointer by default; the shared harness leaves
    -- this flag unset until EnableMouse is called.
    local createFrame = G.CreateFrame
    G.CreateFrame = function(kind, ...)
        local frame = createFrame(kind, ...)
        if kind == "Button" then frame:EnableMouse(true) end
        return frame
    end
    G.IsInInstance = function() return inside end
    G.C_Housing = { IsInsideHouseOrPlot = function() return housing end }
    G.GetMoney = function() return 10000 end
    G.GetInventoryItemDurability = function() return 100, 100 end
    G.GetGameTime = function() return 12, 0 end
    G.GetServerTime = function() return 1700000000 end
    G.C_Container = {
        GetContainerNumSlots = function() return 20 end,
        GetContainerNumFreeSlots = function() return 8, 0 end,
    }
    -- Retail and WoW Forever both scale UnitHealthPercent through a curve.
    G.Enum = { LuaCurveType = { Step = 1 } }
    G.C_CurveUtil = { CreateCurve = function()
        return { points = {}, SetType = function(self, value) self.kind = value end,
            AddPoint = function(self, x, y) self.points[#self.points + 1] = { x, y } end }
    end }
    G.UnitHealthPercent = function(unit, includeAbsorbs, curve)
        assert(unit == "player" and includeAbsorbs == false and curve.kind == 1)
        assert(curve.points[1][1] == 0 and curve.points[1][2] == 1
            and curve.points[2][1] == 1 and curve.points[2][2] == 0)
        return health
    end
end })
local G, S = W.G, W.S
W.LoadAddon("MSUF_Suite_DataTexts")
H.Enable(W, { infoFPS = false, infoClock = false, infoLocation = false })
assert(S.Set("dataTexts", "enabled", true))
local M, config = assert(S.instances.dataTexts), S.Config("dataTexts")
local first = assert(M.bars[1])
assert(first.visibilityDriver == nil and first.frame:IsShown(), "default bar gained a state driver")
for i = 1, 3 do
    for _, condition in ipairs(W.Suite.DataTextLoadConditions) do
        local key = "bar" .. i .. "LoadCond" .. condition[1]
        assert(config[key] == false and S.catalog.dataTexts.rules[key], "missing default/menu rule: " .. key)
    end
end

assert(S.Set("dataTexts", "bar1LoadCondHideMounted", true))
assert(first.visibilityDriver == "[mounted] hide; show", "mounted rule was not registered")
assert(S.SetMany("dataTexts", { bar2Enabled = true, bar2LoadCondHideInCombat = true }))
local second = assert(M.bars[2])
assert(second.visibilityDriver == "[combat] hide; show"
    and first.visibilityDriver == "[mounted] hide; show", "bar conditions leaked across bars")
assert(S.Set("dataTexts", "bar2Enabled", false))
assert(second.visibilityDriver == nil and not second.frame:IsShown(), "disabled bar kept a driver")
-- A combat Visibility decides the combat boxes (the menu greys them): a box still checked must not hide the bar in
-- the other state too. Always applies it again.
do
    local mode = W.Suite.DataTextVisibility
    local function Driver(values, expected)
        assert(S.SetMany("dataTexts", values))
        local driver = M.bars[2].visibilityDriver
        assert(driver == expected, "decided conditions reached the driver: " .. tostring(driver))
    end
    Driver({ bar2Enabled = true, bar2Visibility = mode.IN_COMBAT, bar2LoadCondHideMounted = true },
        "[nocombat] hide; [mounted] hide; show")
    Driver({ bar2Visibility = mode.OUT_OF_COMBAT, bar2LoadCondHideOutOfCombat = true, bar2LoadCondHideOutOfCombatNoTarget = true },
        "[combat] hide; [mounted] hide; [nocombat,@target,noexists] hide; show")
    Driver({ bar2Visibility = mode.ALWAYS },
        "[combat] hide; [mounted] hide; [nocombat] hide; [nocombat,@target,noexists] hide; show")
    Driver({ bar2Enabled = false, bar2LoadCondHideInCombat = false, bar2LoadCondHideMounted = false,
        bar2LoadCondHideOutOfCombat = false, bar2LoadCondHideOutOfCombatNoTarget = false }, nil)
end

assert(S.SetMany("dataTexts", { bar1LoadCondHideNoTarget = true,
    bar1LoadCondHideOutOfCombat = true, bar1LoadCondHideOutOfCombatNoTarget = true,
    bar1LoadCondShowWhenInjured = true }))
assert(first.visibilityDriver == "[mounted] hide; show",
    "injured condition did not replace the three no-target/out-of-combat rules")
-- The bar, its medallion and its places take the pointer only while shown.
local function TakesPointer(bar)
    if not bar.frame.mouse or not bar.badge.mouse then return false end
    for i = 1, #bar.slots do if not bar.slots[i].mouse then return false end end
    return true
end
local function LetsPointerThrough(bar)
    if bar.frame.mouse or bar.badge.mouse then return false end
    for i = 1, #bar.slots do if bar.slots[i].mouse or bar.slots[i].wheel then return false end end
    return true
end
health = 0
W.Event("UNIT_HEALTH", "player")
assert(first.visual.alpha == 0, "health event did not apply the native curve")
assert(LetsPointerThrough(first), "an injured-only bar at full health still took the pointer")
assert(S.Set("dataTexts", "bar1Slot12", W.Suite.DataTextSourceIndex.clock))
assert(#first.slots == 12 and LetsPointerThrough(first),
    "new extended slots must inherit the hidden bar's pointer state")
health = 1
W.Event("UNIT_HEALTH", "player")
assert(first.visual.alpha == 1 and TakesPointer(first), "an injured-only bar below full health ignored the pointer")
health = 0
W.Event("UNIT_HEALTH", "player")
health = W.secret
W.Event("UNIT_MAXHEALTH", "player")
assert(first.visual.alpha == W.secret, "secret health was inspected before SetAlpha")
assert(TakesPointer(first), "a secret health reading left the bar without the pointer")
local healthAlpha = first.visual.alpha
assert(S.Set("dataTexts", "bar1Visibility", 4))
assert(first.frame.alpha == 0 and first.visual.alpha == healthAlpha,
    "mouseover mode replaced the health gate")
W.Fire(first.frame, "OnEnter")
assert(first.frame.alpha == 1 and first.visual.alpha == healthAlpha,
    "mouseover mode overwrote the health gate")
W.Fire(first.frame, "OnLeave")
assert(S.Set("dataTexts", "bar1Visibility", 1))
assert(S.Set("dataTexts", "bar1LoadCondHideInHousing", true))
housing = true
W.Event("HOUSE_PLOT_ENTERED")
assert(first.visibilityDriver == "hide", "housing entry did not update visibility")
S.SetEditMode(true)
assert(first.visibilityDriver == "[nocombat] show; hide" and first.visual.alpha == 1,
    "Edit Mode did not reveal a condition-hidden bar")
S.SetEditMode(false)
housing = false
W.Event("HOUSE_PLOT_EXITED")
assert(first.visibilityDriver == "[mounted] hide; show", "housing exit did not restore rules")
assert(S.Set("dataTexts", "bar1LoadCondHideInInstance", true))
W.SetCombat(true)
inside = true
W.Event("ZONE_CHANGED_NEW_AREA")
assert(first.visibilityDriver == "[mounted] hide; show", "driver changed during combat")
W.SetCombat(false)
assert(first.visibilityDriver == "hide", "queued instance condition was not applied")
inside = false
W.Event("ZONE_CHANGED_NEW_AREA")
assert(first.visibilityDriver == "[mounted] hide; show", "instance exit did not restore rules")
-- Visibility macros are built on Refresh only: zone and housing events reuse
-- the cached expression (no rules table, no concat per event).
do
    local concat, built = table.concat, 0
    W.G.table = setmetatable({ concat = function(...)
        built = built + 1
        return concat(...)
    end }, { __index = table })
    for _ = 1, 5 do W.Event("ZONE_CHANGED_NEW_AREA") end
    W.Event("HOUSE_PLOT_ENTERED")
    W.Event("HOUSE_PLOT_EXITED")
    W.G.table = nil
    assert(built == 0, "visibility events rebuilt the macro expression " .. built .. " times")
    assert(first.visibilityDriver == "[mounted] hide; show", "cached visibility expression changed")
end

-- Full health fades the visuals without hiding the bar frame. The FPS
-- source must leave the active set until the health curve reveals the bar.
do
    local reads, fps = 0, 64
    G.GetFramerate = function() reads = reads + 1; return fps end
    health = 0
    assert(S.Set("dataTexts", "bar1Slot1", W.Suite.DataTextSourceIndex.fps))
    W.Advance(2)
    assert(reads == 0 and not M.due.fps, "a health-hidden FPS place kept sampling")
    health = 1
    W.Event("UNIT_HEALTH", "player")
    assert(reads == 1 and M.due.fps and first.slots[1].text == "FPS: 64", "health reveal did not start FPS")
    fps = 39
    W.Advance(1)
    assert(reads == 2 and first.slots[1].text == "FPS: 39", "the revealed FPS place did not stay live")
    health = 0
    W.Event("UNIT_HEALTH", "player")
    W.Advance(2)
    assert(reads == 2 and not M.due.fps, "the health gate did not stop FPS")

    -- Combat pauses other readers, yet injured-only visibility still tracks player health both ways,
    -- starts/stops FPS on transitions, avoids EnableMouse on a state-driven bar during lockdown, and works on combat login.
    local goldReads, origMoney = 0, G.GetMoney
    G.GetMoney = function() goldReads = goldReads + 1; return origMoney() end
    assert(S.Set("dataTexts", "bar1Slot2", W.Suite.DataTextSourceIndex.gold))
    local mouseSet, origEnableMouse = 0, first.frame.EnableMouse
    first.frame.EnableMouse = function(self, flag)
        mouseSet = mouseSet + 1
        return origEnableMouse(self, flag)
    end
    health = 0
    W.Event("UNIT_HEALTH", "player")
    assert(first.visual.alpha == 0 and first.visibilityDriver ~= nil)
    local goldBefore, fpsBefore, mouseBefore = goldReads, reads, mouseSet
    W.SetCombat(true)
    health = 1
    W.Event("UNIT_HEALTH", "player")
    W.Event("PLAYER_MONEY")
    assert(first.visual.alpha == 1, "injured-only bar stayed hidden after taking damage in combat")
    assert(mouseSet == mouseBefore, "state-driven bar frame called EnableMouse during combat lockdown")
    assert(reads == fpsBefore + 1 and M.due.fps, "combat injury reveal did not start FPS")
    assert(goldReads == goldBefore, "combat health gate unpaused non-FPS data sources")
    health = 0
    W.Event("UNIT_MAXHEALTH", "player")
    W.Advance(2)
    assert(first.visual.alpha == 0 and not M.due.fps and reads == fpsBefore + 1,
        "injured-only bar stayed visible or kept sampling FPS after healing to full in combat")
    assert(mouseSet == mouseBefore, "healing in combat called EnableMouse on protected bar frame")
    W.SetCombat(false)
    assert(first.frame.mouse == false, "leaving combat did not resync deferred bar frame mouse state")
    first.frame.EnableMouse, G.GetMoney = origEnableMouse, origMoney
end

local reads, heading = 0, 90
G.GetPlayerFacing = function()
    reads = reads + 1
    return -math.rad(heading)
end
health = 1
assert(S.SetMany("dataTexts", { bar1Width = 650, bar1Height = 28, bar1Slot1 = W.Suite.DataTextSourceIndex.compass }))
local compassButton = first.slots[1]
local view = assert(compassButton.dataCompass.view)
assert(compassButton.source == "compass" and view.frame:IsVisible() and not compassButton.label:IsShown())
local before = reads
heading = 94
W.Advance(5)
assert(reads == before + 1 and view.motion:IsPlaying(), "a stalled frame must take only one heading sample")
health = 0
W.Event("UNIT_HEALTH", "player")
before = reads
W.Advance(.2)
assert(reads == before and not view.motion:IsPlaying(), "a health-hidden compass kept sampling or animating")
W.SetCombat(true)
W.SetCombat(false)
W.Advance(.2)
assert(reads == before, "leaving combat resubscribed a hidden compass")
heading, health = 107, 1
W.Event("UNIT_HEALTH", "player")
assert(W.Suite.Compass.SlotText(compassButton) == "107\194\176" and not view.motion:IsPlaying(),
    "revealing the panel animated from the previous session's heading")
S.SetEditMode(true)
before = reads
W.Advance(.2)
assert(reads == before and W.Suite.Compass.SlotText(compassButton) == "90\194\176", "the editor must show a static sample")
S.SetEditMode(false)
assert(S.Set("dataTexts", "bar1Slot1", W.Suite.DataTextSourceIndex.gold))
before = reads
W.Advance(.2)
assert(reads == before and compassButton.label:IsShown() and not view.frame:IsShown(), "changing sources left a live compass behind")

-- Healing to full under a resting pointer leaves nothing of the faded bar behind: no secure click target, hover,
-- tooltip or popup.
do
    local previousVisibility = M.config.bar1Visibility
    local Actions, Index, tooltip = W.private.DataTextActions, W.Suite.DataTextSourceIndex, G.GameTooltip
    G.CharacterMicroButton = G.CreateFrame("Button", nil, G.UIParent)
    G.CharacterMicroButton.layoutIndex = 1
    health = 1
    assert(S.SetMany("dataTexts", { bar1Slot1 = Index.durability, bar1Slot2 = Index.microMenu, bar1Visibility = 4,
        bar2Enabled = true, bar2LoadCondHideInCombat = false, bar2Slot1 = Index.durability }))
    local function Rest(bar, slot, over)
        bar.slots[slot].mouseOver, bar.frame.mouseOver = over, over
        if over then W.Fire(bar.slots[slot], "OnEnter") end
    end
    local function Heal()
        health = 0
        W.Event("UNIT_HEALTH", "player")
        assert(first.visual.alpha == 0 and LetsPointerThrough(first), "the bar did not fade")
    end
    Rest(first, 1, true)
    assert(Actions.Owner() == first.slots[1] and Actions.overlay:IsShown() and tooltip:IsOwned(first.slots[1]))
    Heal()
    assert(not Actions.overlay:IsShown() and not Actions.Owner(), "the faded bar kept its secure click target")
    assert(not Actions.hovered and not first.hover and not tooltip:IsShown(), "the faded bar stayed hovered")
    W.SetCombat(true)
    W.SetCombat(false)
    assert(not Actions.overlay:IsShown() and not Actions.Owner(), "leaving combat put the click target back")
    Rest(first, 1, false)

    health = 1
    W.Event("UNIT_HEALTH", "player")
    local other = M.bars[2].slots[1]
    Rest(M.bars[2], 1, true)
    Heal()
    assert(Actions.overlay:IsShown() and Actions.Owner() == other and tooltip:IsOwned(other),
        "the faded bar took another bar's click target")
    Rest(M.bars[2], 1, false)
    W.Fire(Actions.overlay, "OnLeave")

    health = 1
    W.Event("UNIT_HEALTH", "player")
    Rest(first, 2, true)
    W.Fire(first.slots[2], "OnClick", "LeftButton")
    W.Advance(.3)
    assert(Actions.popup:IsShown(), "the popup of a hovered place closed")
    Heal()
    W.Advance(.3)
    assert(not Actions.popup:IsShown(), "the faded bar kept its popup open")
    Rest(first, 2, false)
    assert(S.Set("dataTexts", "bar1Visibility", previousVisibility))
end

-- Full-health injured-only bars stop polling Coordinates until injury reveals them,
-- while another visible bar with Coordinates continues sampling.
do
    local mapReads, px, py = 0, 0.42, 0.58
    local pos = { GetXY = function() return px, py end }
    G.C_Map = {
        GetBestMapForUnit = function() mapReads = mapReads + 1; return 37 end,
        GetPlayerMapPosition = function() return pos end,
    }
    health = 0
    assert(S.SetMany("dataTexts", {
        bar1Slot1 = W.Suite.DataTextSourceIndex.coordinates, bar2Enabled = false,
    }))
    mapReads = 0
    for _ = 1, 20 do W.Advance(0.51) end
    assert(mapReads == 0 and not M.due.coordinates,
        "a health-hidden Coordinates place polled the map " .. mapReads .. " times")
    px, py, health = 0.61, 0.24, 1
    W.Event("UNIT_HEALTH", "player")
    assert(mapReads == 1 and M.due.coordinates and first.slots[1].text == "Coords: 61.0, 24.0",
        "health reveal did not sample Coordinates immediately: " .. tostring(mapReads) .. " / " .. tostring(first.slots[1].text))
    health = 0
    W.Event("UNIT_HEALTH", "player")
    local afterHeal = mapReads
    for _ = 1, 20 do W.Advance(0.51) end
    assert(mapReads == afterHeal and not M.due.coordinates,
        "healing to full did not stop Coordinates polling")
    assert(S.SetMany("dataTexts", {
        bar2Enabled = true, bar2LoadCondHideInCombat = false,
        bar2Slot1 = W.Suite.DataTextSourceIndex.coordinates,
    }))
    local withVisible = mapReads
    W.Advance(0.51)
    assert(mapReads > withVisible and M.due.coordinates,
        "a visible second bar stopped polling Coordinates while bar 1 was hidden")
    assert(S.SetMany("dataTexts", {
        bar1Slot1 = W.Suite.DataTextSourceIndex.gold, bar2Enabled = false,
        bar2Slot1 = W.Suite.DataTextSourceIndex.none,
    }))
    assert(not first.hasCoordinates, "bar.hasCoordinates stayed set after changing slot")
end

-- Combat startup before lockdown must also keep the player health gate active.
assert(S.Set("dataTexts", "enabled", false))
health = 0
W.Suite.startingBeforeLockdown = true
W.Event("PLAYER_REGEN_DISABLED")
assert(S.Set("dataTexts", "enabled", true))
W.Suite.startingBeforeLockdown = nil
W.combat = true
assert(first.visual.alpha == 0)
health = 1
W.Event("UNIT_HEALTH", "player")
assert(first.visual.alpha == 1, "combat startup before lockdown dropped the injured-only health gate")
W.SetCombat(false)

-- A fight can start in Edit Mode: MSUF closes it in the same event, before lockdown and after the bars paused. The health
-- gate and a health-hidden FPS place then follow the fight as in any other one.
do
    local affecting, source = G.UnitAffectingCombat, W.Suite.DataTextSourceIndex
    health = 0
    assert(S.SetMany("dataTexts", { bar1Slot1 = source.fps, bar1LoadCondHideMounted = false }))
    S.SetEditMode(true)
    assert(first.visual.alpha == 1 and M.due.fps, "Edit Mode did not reveal the injured-only bar")
    G.UnitAffectingCombat = function() return true end
    W.Event("PLAYER_REGEN_DISABLED")
    S.SetEditMode(false)
    W.combat = true
    assert(first.visual.alpha == 0, "the bar stayed at full health when the fight closed Edit Mode")
    health = 1
    W.Event("UNIT_HEALTH", "player")
    assert(first.visual.alpha == 1 and M.due.fps, "an injured-only bar stayed hidden in a fight that closed Edit Mode")
    health = 0
    W.Event("UNIT_HEALTH", "player")
    assert(first.visual.alpha == 0 and not M.due.fps, "healing to full did not hide the bar again")
    G.UnitAffectingCombat = affecting
    W.SetCombat(false)
    S.SetEditMode(true)
    G.UnitAffectingCombat = function() return true end
    W.Event("PLAYER_REGEN_DISABLED")
    S.SetEditMode(false)
    assert(not M.due.fps, "a health-hidden FPS place kept sampling in a fight that closed Edit Mode")
    G.UnitAffectingCombat = affecting
    W.SetCombat(false)
    assert(S.SetMany("dataTexts", { bar1Slot1 = source.gold, bar1LoadCondHideMounted = true }))
end

-- One player sample drives all active bars, also through combat and a secret result.
do
    local source, read, count = W.Suite.DataTextSourceIndex, G.UnitHealthPercent, 0
    G.UnitHealthPercent = function(...)
        count = count + 1
        return read(...)
    end
    assert(S.SetMany("dataTexts", {
        bar1Slot1 = source.gold, bar2Slot1 = source.gold, bar3Slot1 = source.gold,
        bar2Slot2 = source.none, bar3Slot2 = source.none, bar3Slot3 = source.none,
        bar2Enabled = true, bar3Enabled = true, bar2LoadCondHideInCombat = false,
        bar2LoadCondShowWhenInjured = true, bar3LoadCondShowWhenInjured = true,
    }))
    local function CheckEvents(mode)
        count = 0
        W.Event("UNIT_HEALTH", "target")
        assert(count == 0, "another unit read player health")
        for i = 1, 100 do
            health = i % 2
            W.Event("UNIT_HEALTH", "player")
            for j = 1, 3 do assert(M.bars[j].visual.alpha == health, mode .. " stale alpha on bar " .. j) end
        end
        assert(count == 100, mode .. " read player health " .. count .. " times for 100 events")
        health = W.secret
        W.Event("UNIT_MAXHEALTH", "player")
        assert(count == 101, mode .. " resampled secret health")
        for j = 1, 3 do assert(rawequal(M.bars[j].visual.alpha, health), "lost secret alpha") end
    end
    CheckEvents("normal")
    W.SetCombat(true)
    CheckEvents("combat")
    W.SetCombat(false)
    assert(S.Set("dataTexts", "bar1Slot1", source.fps))
    CheckEvents("FPS")
    health = 1
    assert(S.SetMany("dataTexts", { bar1Slot1 = source.gold, bar2Enabled = false, bar3Enabled = false }))
    count, health = 0, 0
    W.Event("UNIT_HEALTH", "player")
    assert(count == 1 and first.visual.alpha == 0 and second.visual.alpha == 1, "disabled bar followed health")
    local pending = assert(M.events.UNIT_HEALTH)
    housing, count = true, 0
    W.Event("HOUSE_PLOT_ENTERED")
    W.Event("UNIT_HEALTH", "player")
    assert(count == 0 and not M.events.UNIT_HEALTH, "a housing-hidden bar still read health")
    housing = false
    W.Event("HOUSE_PLOT_EXITED")
    assert(first.visual.alpha == 0, "housing exit did not seed health")
    S.SetEditMode(true)
    count = 0
    pending(M, "UNIT_HEALTH", "player")
    W.Event("UNIT_HEALTH", "player")
    assert(count == 0 and not M.events.UNIT_HEALTH, "Edit Mode kept a health consumer")
    S.SetEditMode(false)
    assert(first.visual.alpha == 0, "leaving Edit Mode did not seed health")
    count = 0
    assert(S.Set("dataTexts", "bar1LoadCondShowWhenInjured", false))
    W.Event("UNIT_HEALTH", "player")
    W.SetCombat(true)
    W.Event("UNIT_MAXHEALTH", "player")
    assert(count == 0 and not M.events.UNIT_HEALTH and not M.events.UNIT_MAXHEALTH, "empty list still read health")
    W.SetCombat(false)
    G.UnitHealthPercent = read
end

-- Fading a hovered bar drops its pointer and all its sources in the same health pass.
do
    local source, previous = W.Suite.DataTextSourceIndex, M.Rebind
    local values = W.Suite.DataTextAntiqueFooterValues(1, config)
    values.bar1Visibility, values.bar1LoadCondShowWhenInjured, values.bar1LoadCondHideMounted = 4, true, false
    values.bar1Slot1, values.bar1Slot2, values.bar1Slot3 = source.none, source.none, source.none
    values.bar1Slot7, values.bar1Slot12 = source.microMenu, source.coordinates
    health = 1
    assert(S.SetMany("dataTexts", values))
    local rebinds = 0
    M.Rebind = function(...) rebinds = rebinds + 1 return previous(...) end
    local function CheckFade(coordinates)
        first.frame.mouseOver = true
        W.Fire(first.frame, "OnEnter")
        local extra = first.slots[7].source
        assert(first.badge:IsShown() and first.badge.mouse and first.slots[7].mouse
            and M.activeSources.bags and M.activeSources[extra], "the hovered bar lost its badge or extra place")
        assert((M.due.coordinates ~= nil) == coordinates, "wrong Coordinates state on pointer entry")
        rebinds, health = 0, 0
        W.Event("UNIT_HEALTH", "player")
        assert(rebinds == 1, "fading a hovered bar rebound its sources " .. rebinds .. " times")
        assert(not first.hover and LetsPointerThrough(first) and not M.activeSources.bags
            and not M.activeSources[extra] and not M.due.coordinates, "a faded bar kept a source or the pointer")
        first.frame.mouseOver = false
        health = 1
        W.Event("UNIT_HEALTH", "player")
        assert(not M.due.coordinates, "taking damage polled Coordinates before pointer entry")
    end
    CheckFade(true)
    assert(S.Set("dataTexts", "bar1Slot12", source.none))
    CheckFade(false)
    M.Rebind = previous
end

assert(S.Set("dataTexts", "enabled", false))
assert(first.visibilityDriver == nil and not first.frame:IsShown(), "disable kept the visibility driver")
print("Suite DataTexts load conditions passed: " .. flavor)
