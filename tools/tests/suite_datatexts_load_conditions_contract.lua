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
end

assert(S.Set("dataTexts", "enabled", false))
assert(first.visibilityDriver == nil and not first.frame:IsShown(), "disable kept the visibility driver")
print("Suite DataTexts load conditions passed: " .. flavor)
