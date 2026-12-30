-- DataTexts events against the client's registration rules, on Retail and
-- WoW Forever:
--   * PLAYER_SPECIALIZATION_CHANGED carries a unit (UnitDocumentation.lua,
--     live and forever): a group member's spec swap never reformats the
--     player's Specialization places.
--   * Every place that borrows the secure overlay (window and Currency places
--     too, not only Hearthstone and Specialization) releases it at
--     PLAYER_REGEN_DISABLED and gets it back at PLAYER_REGEN_ENABLED.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")

local function World(flavor, reads)
    local W = H.New(root, flavor, { clientSecurity = true, beforeModules = function(world)
        local G = world.G
        G.GetMoney = function() return 120000 end
        G.C_Container = {
            GetContainerNumSlots = function() return 20 end,
            GetContainerNumFreeSlots = function() return 8, 0 end,
        }
        G.PlayerHasToy = function() return false end
        G.C_Item = { GetItemCount = function() return 0 end, GetItemInfo = function() end }
        G.GetSpecialization, G.GetSpecializationInfo = nil, nil
        G.C_SpecializationInfo = {
            GetSpecialization = function() reads.spec = reads.spec + 1; return 1 end,
            GetSpecializationInfo = function() return 62, "Arcane", "", 135932 end,
        }
        G.GetLootSpecialization = function() return 0 end
        G.C_Spell = { GetSpellCooldownDuration = function() return nil end }
        G.Enum = G.Enum or {}
        G.Enum.LuaCurveType = G.Enum.LuaCurveType or { Step = 1 }
        G.C_CurveUtil = G.C_CurveUtil or { CreateCurve = function()
            return { SetType = function() end, AddPoint = function() end }
        end }
        G.UnitHealthPercent = G.UnitHealthPercent or function() return 1 end
    end })
    -- Frame:RegisterUnitEvent: the client delivers the event only when its
    -- first payload is one of the registered units; RegisterEvent drops the filter.
    local F = getmetatable(W.UIParent)
    local RegisterEvent = F.RegisterEvent
    function F:RegisterUnitEvent(event, ...)
        self.events[event] = true
        self.unitFilters = self.unitFilters or {}
        local units = {}
        for i = 1, select("#", ...) do units[select(i, ...)] = true end
        self.unitFilters[event] = units
    end
    function F:RegisterEvent(event)
        RegisterEvent(self, event)
        if self.unitFilters then self.unitFilters[event] = nil end
    end
    return W
end

-- W.Event with the client's unit filters.
local function UnitEvent(W, event, unit)
    for _, frame in ipairs(W.frames) do
        local units = frame.unitFilters and frame.unitFilters[event]
        if frame.events[event] and (not units or units[unit]) then W.Fire(frame, "OnEvent", event, unit) end
    end
end

local function Choice(NS, key)
    for index, value in ipairs(NS.DataTextSourceKeys) do
        if value == key then return index end
    end
    error("unknown DataText source " .. key)
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local reads = { spec = 0 }
    local W = World(flavor, reads)
    local S, NS = W.S, W.Suite
    W.LoadAddon("MSUF_Suite_DataTexts")
    local M = assert(S.instances.dataTexts)
    S.Start()
    assert(S.SetMany("dataTexts", { enabled = true, bar1Enabled = true,
        bar1Slot1 = Choice(NS, "specialization"), bar1Slot2 = Choice(NS, "specLoot"), bar1Slot3 = 1,
        bar1Slot4 = 1, bar1Slot5 = 1, bar1Slot6 = 1 }))
    local spec = M.bars[1].slots[1]
    assert(spec.text == "Specialization: Arcane", "the specialization place did not render: " .. flavor)

    -- A raid member swaps spec: the event carries their unit.
    reads.spec = 0
    for _, unit in ipairs({ "raid7", "party2", "target" }) do UnitEvent(W, "PLAYER_SPECIALIZATION_CHANGED", unit) end
    assert(reads.spec == 0, "a group member's spec swap reformatted the specialization places: " .. flavor)
    -- The player's own swap still updates them.
    UnitEvent(W, "PLAYER_SPECIALIZATION_CHANGED", "player")
    assert(reads.spec > 0, "the player's spec swap did not update the specialization places: " .. flavor)

    -- Places with no Hearthstone, Specialization or popup kind on any bar
    -- still borrow the secure overlay: a built-in window place (Coordinates)
    -- and a Currency place. PLAYER_REGEN_DISABLED (before lockdown) releases
    -- it, so no protected frame stays anchored to a place a Fit bar moves in
    -- combat; after combat the place under the pointer gets it again.
    local A = W.private.DataTextActions
    for _, key in ipairs({ "coordinates", "currency" }) do
        assert(S.SetMany("dataTexts", { bar1Slot1 = Choice(NS, key), bar1Slot2 = 1, bar1Layout = 2 }))
        local place = M.bars[1].slots[1]
        place.mouseOver, M.bars[1].frame.mouseOver = true, true
        W.Fire(place, "OnEnter")
        local overlay = assert(A.overlay, "hovering the " .. key .. " place did not attach the overlay: " .. flavor)
        assert(overlay.shown and overlay.points[1] and overlay.points[1][2] == place,
            "the overlay does not cover the " .. key .. " place: " .. flavor)
        W.SetCombat(true)
        assert(not overlay.shown and #overlay.points == 0 and overlay.owner == nil,
            "the secure overlay still depends on the " .. key .. " place in combat: " .. flavor)
        W.SetCombat(false)
        assert(overlay.shown and overlay.points[1] and overlay.points[1][2] == place,
            "the " .. key .. " place under the pointer did not get the overlay after combat: " .. flavor)
        place.mouseOver, M.bars[1].frame.mouseOver = false, false
        W.Fire(overlay, "OnLeave")
    end

    -- Combat-hidden health bar must not register UNIT_HEALTH/UNIT_MAXHEALTH in combat,
    -- and broker updates during combat must pause until combat ends.
    assert(S.SetMany("dataTexts", { bar1Visibility = NS.DataTextVisibility.OUT_OF_COMBAT,
        bar1LoadCondShowWhenInjured = true, bar1Slot1 = Choice(NS, "gold"), bar1Slot2 = 1 }))
    assert(M.events.UNIT_HEALTH ~= nil, "OOC injured bar should register UNIT_HEALTH out of combat: " .. flavor)
    W.SetCombat(true)
    assert(M.events.UNIT_HEALTH == nil and M.events.UNIT_MAXHEALTH == nil,
        "combat-hidden injured bar must not register UNIT_HEALTH/UNIT_MAXHEALTH in combat: " .. flavor)
    local Sources = W.private.DataTextSources
    local brokerUpdates = 0
    local origUpdate = M.UpdateSource
    M.UpdateSource = function(self, key, ...)
        if key == "brokerTest" then brokerUpdates = brokerUpdates + 1 end
        return origUpdate(self, key, ...)
    end
    local slot1 = M.bars[1].slots[1]
    local savedExtra, savedSource = slot1.extra, slot1.source
    local brokerBinding = { kind = "broker", broker = "TestBroker", button = slot1, icons = {} }
    Sources.bindings.brokerTest = brokerBinding
    slot1.extra, slot1.source = brokerBinding, "brokerTest"
    M.activeSources = M.activeSources or {}
    M.activeSources.brokerTest = true
    Sources.ExtensionChanged("TestBroker")
    W.Step()
    assert(brokerUpdates == 0, "broker updates must not repaint while DataTexts is paused in combat: " .. flavor)
    W.SetCombat(false)
    brokerUpdates = 0
    M.activeSources.brokerTest = true
    W.Step()
    assert(brokerUpdates == 1, "deferred broker update did not flush via FlushBrokers after combat ended: " .. flavor)
    slot1.extra, slot1.source = savedExtra, savedSource
    Sources.bindings.brokerTest = nil
    M.activeSources.brokerTest = nil
    M.UpdateSource = origUpdate
    print("Suite DataTexts combat edges and unit events passed: " .. flavor)
end
