local root = assert(arg[1], "repository root required")
local forever = arg[2] == "Forever"
-- Damage meter audit fixes: Hide in Delves matches Delves only; the Mythic+
-- reset is hidden where there are no keystones (WoW Forever); the header timer
-- size and offsets grey with its switch; a threat window offers no fights (its
-- header has no Session button, its fight and spell settings are greyed); the
-- page answers to the names players know from other meters; a chat report
-- escapes "|" and a failed send cannot wedge the next report.
-- Retail runs the base meter fixture, WoW Forever (argument "Forever") the
-- threat fixture, which loads the meter with the Forever client model.
MSUF_DM_FEATURE_TESTS = true
local originalLoad, private = loadfile
loadfile = function(path)
    local chunk = assert(originalLoad(path))
    return function(addon, namespace)
        if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
        return chunk(addon, namespace)
    end
end
dofile(root .. "/tools/tests/" .. (forever and "suite_damage_meter_threat_contract.lua"
    or "suite_damage_meter_contract.lua"))
loadfile = originalLoad
local D, S, M, NS = private.DamageMeter, private.Suite, private.DamageMeter.M, MSUFSuite
local rules = S.catalog.damageMeter.rules
local ID = "damageMeter"
local function Settings(values) assert(S.SetMany(ID, values)) end

------------------------------------------------------------------ the options page, loaded without Menu2
-- A stand-in for everything the page asks of the options host: any name is a
-- function that returns itself, so Build runs through and registers its gate.
local Any
Any = setmetatable({}, { __index = function() return Any end, __call = function() return Any end })
local registered
-- The settings the gate reads: the page's own copy, so the runtime stays as it is.
local values = { windowCount = 2, w1Type = 1, w2Type = 3 }
local P = setmetatable({
    Suite = NS, S = { Config = function() return values end }, catalog = S.catalog, SearchPreparers = {}, Gates = {},
    Get = function(_, key)
        if values[key] == nil then return rules[key].default end
        return values[key]
    end,
    RegisterPage = function(page) registered = page end,
}, { __index = function() return Any end })
assert(originalLoad(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeter.lua"))("MSUF_Suite_Options", P)
assert(registered and registered.key == "suite_damageMeter", "the page did not register")
registered.build(Any)
local gate = assert(P.Gates[ID], "the page registered no gate")

------------------------------------------------------------------ search aliases
do
    local aliases = {}
    for _, alias in ipairs(registered.aliases) do aliases[alias] = true end
    for _, word in ipairs({ "meter", "dps", "details", "skada", "recount" }) do
        assert(aliases[word], "the page lacks the search alias '" .. word .. "'")
    end
end

------------------------------------------------------------------ header timer greying
do
    for _, key in ipairs({ "headerTimerSize", "headerTimerOffsetX", "headerTimerOffsetY" }) do
        assert(rules[key].enableKey == "headerTimer" and not rules[key].hidden,
            key .. " must grey with the header timer switch")
    end
    -- Show combat time has no row: the timers' switches (editor gate) turn it on, so they never wait for it.
    assert(rules.headerTimer.enableKey == nil and rules.timer.enableKey == nil, "a timer switch waits for Show combat time")
end

------------------------------------------------------------------ the Mythic+ reset
do
    assert(rules.mythicReset.hidden == (forever or nil), "the Mythic+ reset must be hidden on Forever only")
    for i = 1, NS.DamageMeterMaxWindows do
        assert(rules["w" .. i .. "MythicSwap"].hidden == (forever or nil)
            and rules["w" .. i .. "MythicType"].hidden == (forever or nil), "the window Mythic+ choices follow the client")
    end
    if forever then
        assert(S.Config(ID).mythicReset == true and not D.WantsMythicEvents(),
            "Forever listens for keystones, so the reset would have an effect")
    end
end

------------------------------------------------------------------ window fight settings
do
    for _, key in ipairs({ "w1Session", "w1SyncSession", "w2Session", "w2SyncSession", "w1Width" }) do
        assert(gate({ key = key }, key) == true, key .. " must stay editable on a meter window")
    end
    local ok, reason, target = gate({ key = "w3Session" }, "w3Session")
    assert(ok == false and reason:find("3", 1, true) and target == "windowCount", "a hidden window must name the required count")
    if forever then
        values.w2Type = D.THREAT + 1
        local reasons = { w2Session = "Threat windows do not use fights.", w2SyncSession = "Threat windows do not use fights.",
            w2AutoCurrent = "Threat windows do not use fights.", w2OwnSpells = "Threat windows do not list spells." }
        for key, want in pairs(reasons) do
            ok, reason, target = gate({ key = key }, key)
            assert(ok == false and reason == want and target == "w2Type", key .. " must grey on a threat window")
        end
        -- A pick can show another meter in the same window: then its fights and spells count there.
        for _, pick in ipairs({ "CombatType", "WipeType", "RoleTank", "RoleHealer", "RoleDamager" }) do
            for _, meter in ipairs({ D.THREAT, D.TYPE.DamageDone }) do
                values["w2" .. pick] = meter + 2
                for key in pairs(reasons) do
                    assert(gate({ key = key }, key) == (meter ~= D.THREAT), ("%s with %s set to meter %d"):format(key, pick, meter))
                end
            end
            values["w2" .. pick] = nil
        end
        for _, key in ipairs({ "w2Width", "w2Height", "w2X", "w1Session", "w1SyncSession", "w1OwnSpells", "w1AutoCurrent" }) do
            assert(gate({ key = key }, key) == true, key .. " greyed without a threat window reason")
        end
        values.w2Type = 3
    else
        assert(NS.DamageMeterThreatType == nil, "Retail has no threat meter")
    end
end

------------------------------------------------------------------ Hide in Delves (Retail fixture)
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local delve, reads = false, 0
    C_DelvesUI = { HasActiveDelve = function() reads = reads + 1; return delve end }
    f.SetCombat(false)
    f.SetZone("none")
    f.SetRoster({ { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 } })
    f.api.secret, f.api.empty, f.api.targetMode = false, false, false
    -- Window 1 hides in dungeons only, window 2 in Delves only.
    Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 3,
        w1HideDungeon = true, w1HideDelve = false, w2HideDungeon = false, w2HideDelve = true })
    local first, second = D.windows[1], D.windows[2]
    local function Zone(kind, active)
        f.SetZone(kind)
        delve = active
        D.EvaluateVisibility()
    end
    Zone("none", false)
    assert(first.shown and second.shown and reads == 0, "outside instances nothing hides, and no Delve is asked for")
    Zone("party", false)
    assert(not first.shown and second.shown and reads == 0, "a dungeon is not a scenario: no Delve lookup")
    Zone("scenario", true)
    assert(first.shown and not second.shown, "a Delve must hide with Hide in Delves only")
    assert(reads == 1, "one Delve lookup per visibility pass")
    Zone("scenario", false)
    assert(not first.shown and second.shown, "another scenario must keep following Hide in dungeons")
    -- A protected answer is no Delve and must not be compared.
    Zone("scenario", f.Secret("delve"))
    assert(not first.shown and second.shown, "a protected Delve answer must read as no Delve")
    Settings({ w1HideDungeon = false, w2HideDelve = false })
    Zone("none", false)
end

------------------------------------------------------------------ per-window load conditions and event ownership
do
    local f = MSUF_DM_FIXTURE
    local function Event(name)
        assert(M.events[name], "expected event: " .. name)
        local frame = M.context.frame
        frame:GetScript("OnEvent")(frame, name)
    end
    local originalInGroup, originalUnitExists = IsInGroup, UnitExists
    local inGroup, hasTarget = false, false
    IsInGroup = function() return inGroup end
    UnitExists = function(unit)
        if unit == "target" then return hasTarget end
        return originalUnitExists and originalUnitExists(unit)
    end
    if f then f.SetCombat(false) end
    M.inCombat = false
    Settings({ enabled = true, windowCount = 2, visibility = 1, w1Type = 1, w2Type = 3,
        w1LoadVisibility = 3, w2LoadVisibility = 4, w1GroupCondition = 2, w1RequireTarget = true })
    local first, second = D.windows[1], D.windows[2]
    assert(not first.shown and second.shown and M.events.PLAYER_TARGET_CHANGED and M.events.GROUP_ROSTER_UPDATE,
        "hidden windows must still listen for conditions that can reveal them")
    if f then f.SetCombat(true) end
    Event("PLAYER_REGEN_DISABLED")
    assert(not first.shown and not second.shown and not M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED,
        "the out-of-combat window or the targetless window remained active during combat")
    hasTarget = true
    Event("PLAYER_TARGET_CHANGED")
    assert(first.shown and not second.shown and M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED,
        "acquiring a target did not reveal the combat window or restore its data events")
    inGroup = true
    Event("GROUP_ROSTER_UPDATE")
    assert(not first.shown, "joining a group did not hide the solo window")
    inGroup = false
    Event("GROUP_ROSTER_UPDATE")
    assert(first.shown, "leaving the group did not restore the solo window")
    hasTarget = false
    Event("PLAYER_TARGET_CHANGED")
    assert(not first.shown and not M.events.DAMAGE_METER_CURRENT_SESSION_UPDATED, "losing the target kept the window active")
    if f then f.SetCombat(false) end
    Event("PLAYER_REGEN_ENABLED")
    assert(not first.shown and second.shown, "the out-of-combat window did not return")
    Settings({ visibility = 5, w1LoadVisibility = 1, w1GroupCondition = 1, w1RequireTarget = false, w2LoadVisibility = 5,
        w2ClickThrough = 3 })
    assert(not first.shown and second.shown and second.faded and not second.passive,
        "window mouseover did not override the shared Never choice or blocked interaction")
    assert(not M.events.PLAYER_TARGET_CHANGED, "the target event remained without a target condition")
    values.visibility, values.w2LoadVisibility = 5, 5
    assert(not gate(rules.w2ClickThrough, "w2ClickThrough"), "click-through was editable on a mouseover window")
    values.visibility, values.w2LoadVisibility = 4, 2
    assert(gate(rules.w2ClickThrough, "w2ClickThrough"), "shared mouseover incorrectly disabled click-through")
    M.preview = true
    D.EvaluateVisibility()
    assert(first.shown and second.shown, "load conditions blocked the preview")
    M.preview = false
    D.EvaluateVisibility()
    assert(not first.shown and second.shown, "closing the preview failed to restore load conditions")
    IsInGroup, UnitExists = originalInGroup, originalUnitExists
    Settings({ visibility = 1, w1LoadVisibility = 1, w2LoadVisibility = 1, w2ClickThrough = 1 })
end

------------------------------------------------------------------ window entrance on both clients
do
    local speed = assert(rules.windowEntranceSpeed, "missing window entrance speed")
    assert(speed.default == 100 and speed.min == 25 and speed.max == 300)
    assert(speed.requiresChoice.key == "windowEntrance" and not speed.requiresChoice.values[1])
    local first, second = D.windows[1], D.windows[2]
    assert(not first.entrance and not second.entrance, "disabled entrance allocated an animation")
    -- Record only the native animation calls on the existing meter fixture.
    local function Group()
        local group = { plays = 0 }
        function group:CreateAnimation(kind)
            local a = { kind = kind }
            function a:SetOrder(v) self.order = v end
            function a:SetDuration(v) self.duration = v end
            function a:SetSmoothing(v) self.smoothing = v end
            function a:SetOffset(x, y) self.x, self.y = x, y end
            function a:SetFromAlpha(v) self.from = v end
            function a:SetToAlpha(v) self.to = v end
            self[#self + 1] = a
            return a
        end
        function group:Play() self.playing, self.plays = true, self.plays + 1 end
        function group:IsPlaying() return self.playing end
        function group:Stop() self.playing = false end
        function group:SetScript(key, fn) self[key] = fn end
        return group
    end
    local make1, make2 = first.frame.CreateAnimationGroup, second.frame.CreateAnimationGroup
    first.frame.CreateAnimationGroup, second.frame.CreateAnimationGroup = Group, Group
    Settings({ windowEntrance = 2 })
    local group = first.entrance.group
    local start, motion, fade = group[1], group[2], group[3]
    assert(group ~= second.entrance.group and motion.duration == .18 and fade.duration == .18)
    assert(start.duration == 0 and start.order < motion.order and motion.order == fade.order)
    assert(fade.from == 0 and fade.to == 1 and fade.kind == "Alpha")
    for mode, delta in ipairs({ {0, 0}, {0, 9}, {0, -9}, {-9, 0}, {9, 0} }) do
        Settings({ windowEntrance = mode + 1 })
        assert(speed.requiresChoice.values[mode + 1] and rules.windowEntrance.choices[mode + 1])
        assert(first.entrance.group == group and motion.x == delta[1] and motion.y == delta[2])
        assert(start.x == -motion.x and start.y == -motion.y, "entrance moved the final anchor")
    end
    for _, percent in ipairs({ 25, 300, 100 }) do
        Settings({ windowEntranceSpeed = percent })
        assert(first.entrance.group == group and math.abs(motion.duration - 18 / percent) < .000001)
        assert(fade.duration == motion.duration and second.entrance.group[3].duration == motion.duration)
    end
    Settings({ visibility = 5 })
    assert(not first.shown and not group.playing)
    Settings({ visibility = 1 })
    assert(first.shown and group.playing, "re-enabling the window skipped its entrance")
    local plays = group.plays
    D.EvaluateVisibility()
    assert(group.plays == plays, "visibility refresh replayed the entrance")
    M:Refresh()
    assert(group.playing and group.plays == plays, "unchanged refresh cut off the entrance")
    if not forever then
        local f = assert(MSUF_DM_FIXTURE)
        Settings({ hideDuringBoss = true, windowEntrance = 5, windowEntranceSpeed = 60 })
        f.Event("ENCOUNTER_START", 2902, "Boss", 16, 20)
        assert(not first.shown and not group.playing)
        M.preview = true
        D.EvaluateVisibility()
        assert(first.shown and not group.playing and group.plays == plays, "preview played a live entrance")
        M.preview = false
        D.EvaluateVisibility()
        assert(not first.shown)
        f.Event("ENCOUNTER_END", 2902, "Boss", 16, 20, 1)
        plays = plays + 1
        assert(first.shown and group.playing and group.plays == plays and motion.x == -9 and motion.duration == .3,
            "restoring the meter after a boss must play one configured entrance")
        Settings({ hideDuringBoss = false, windowEntranceSpeed = 100 })
    end
    Settings({ windowEntrance = 1 })
    assert(not group.playing)
    D.SetShown(first, false)
    D.SetShown(first, true)
    assert(group.plays == plays, "disabled entrance replayed")
    Settings({ windowEntranceSpeed = 25 })
    Settings({ windowEntrance = 5 })
    assert(first.entrance.group == group and group.plays == plays and motion.duration == .72)
    D.SetShown(first, false)
    D.SetShown(first, true)
    assert(group.playing and group.plays == plays + 1 and motion.x == -9 and motion.y == 0)
    Settings({ windowEntrance = 1, windowEntranceSpeed = 100 })
    local host = CreateFrame("Frame", nil, UIParent)
    local sample = S.DamageMeterDrawMenuPreview(host, 1)
    sample.frame.CreateAnimationGroup = Group
    local draft = setmetatable({ windowEntrance = 5, windowEntranceSpeed = 60 }, { __index = M.config })
    local function Draw() S.DamageMeterDrawMenuPreview(host, 1, false, nil, draft, "windowEntrance") end
    Draw()
    local demo = assert(sample.entrance, "menu did not demonstrate the selected entrance")
    assert(demo.group.plays == 1 and demo.motion.x == -9 and demo.motion.duration == .3)
    Draw()
    assert(demo.group.playing and demo.group.plays == 1, "menu repaint restarted the entrance")
    draft.windowEntranceSpeed = 25
    Draw()
    assert(demo.group.plays == 2 and demo.motion.duration == .72)
    draft.windowEntrance = 1
    Draw()
    assert(not demo.group.playing and not group.playing and group.plays == plays + 1)
    draft.windowEntrance = 5
    Draw()
    assert(demo.group.plays == 3, "menu did not restore the last entrance")
    host:Hide()
    if not forever then
        local dock, registry = S.MinimapDock, EventRegistry
        local map, footer = CreateFrame("Frame", nil, UIParent), CreateFrame("Frame", nil, UIParent)
        map:SetSize(226, 226)
        map:SetFrameLevel(10)
        map.right, map.bottom, footer.bottom = 1000, 430, 397
        local x, y = M.config.w1X, M.config.w1Y
        local notifications = 0
        EventRegistry = { TriggerEvent = function() notifications = notifications + 1 end }
        dock.SetMap(map)
        dock.SetMeter(2, 1, 13)
        local tab = assert(M.mapTab, "missing minimap toggle")
        local click = tab:GetScript("OnClick")
        local function Check(point, relative, other, dx, dy)
            local p = first.frame.points[1]
            assert(p[1] == point and p[2] == relative and p[3] == other and p[4] == dx and p[5] == dy,
                "unexpected minimap anchor " .. tostring(p[1]) .. " " .. tostring(p[3]) .. " " .. tostring(p[4]) .. " " .. tostring(p[5]))
        end
        Check("TOPRIGHT", map, "TOPLEFT", -13, 0)
        assert(tab:IsShown() and tab:GetFrameLevel() > map:GetFrameLevel() + 3)
        local mover = MSUF_DM_FIXTURE.elements.window1
        assert(mover.isEnabled() and not (mover.isPositionLocked and mover.isPositionLocked()),
            "docked window cannot be moved in Edit Mode")
        local state = mover.captureState()
        local move = { state = state, deltaX = -40, deltaY = -23, phase = "preview" }
        assert(mover.movePosition(move))
        Check("TOPRIGHT", map, "TOPLEFT", -53, -23)
        assert(M.config.w1MapX == 0 and M.config.w1MapY == 0, "preview changed the profile")
        assert(mover.restoreState(state))
        Check("TOPRIGHT", map, "TOPLEFT", -13, 0)
        move.phase = "commit"
        assert(mover.movePosition(move))
        assert(M.config.w1MapX == -40 and M.config.w1MapY == -23 and M.config.w1X == x and M.config.w1Y == y)
        local shifted = mover.captureState()
        M:Refresh()
        Check("TOPRIGHT", map, "TOPLEFT", -53, -23)
        assert(mover.resetPosition())
        Check("TOPRIGHT", map, "TOPLEFT", -13, 0)
        assert(mover.restoreState(shifted))
        dock.SetMeter(2, 3, 13)
        local right = mover.captureState()
        assert(right.origin.w1X == 0 and right.values.w1MapX == -40)
        assert(mover.movePosition({ state = right, deltaX = 5, deltaY = -7, phase = "preview" }))
        local follower = { state = right, deltaX = -10, deltaY = -35, centerX = 1100, phase = "preview" }
        assert(not mover.movePosition(follower))
        follower.phase = "commit"
        assert(mover.movePosition(follower))
        Check("TOPLEFT", map, "TOPRIGHT", 18, -30)
        assert(mover.movePosition({ state = right, deltaX = 10, phase = "commit" }))
        Check("TOPLEFT", map, "TOPRIGHT", 23, -23)
        assert(mover.restoreState(shifted))
        dock.SetMeter(2, 1, 13)
        assert(mover.extraControls[1].set(-3000))
        local edge = mover.captureState()
        assert(edge.origin.w1X > -1000 and edge.values.w1MapX == -3000)
        assert(mover.movePosition({ state = edge, deltaX = 10, phase = "commit" }))
        assert(M.config.w1MapX == edge.origin.w1X + 10)
        assert(mover.restoreState(shifted))
        dock.SetMeter(3, 1, 13)
        assert(M.mapWindow == second and M.config.w2MapX == 0 and M.config.w2MapY == 0)
        assert(not mover.movePosition(move) and M.config.w1X == x, "stale drag changed the free window")
        dock.SetMeter(2, 1, 13)
        Check("TOPRIGHT", map, "TOPLEFT", -53, -23)
        assert(mover.extraControls[1].set(-18))
        Check("TOPRIGHT", map, "TOPLEFT", -31, -23)
        assert(mover.restoreState(state))
        Check("TOPRIGHT", map, "TOPLEFT", -13, 0)
        dock.SetFooter(footer)
        dock.SetMeter(2, 2, 0)
        Check("TOPRIGHT", footer, "BOTTOMRIGHT", 0, -13)
        dock.SetMeter(2, 2, 13)
        Check("TOPRIGHT", footer, "BOTTOMRIGHT", 0, -13)
        assert(dock.Anchor(true) == first.frame)
        click()
        assert(not first.shown and tab:IsShown() and dock.Anchor(true) == footer)
        S.editMode = true
        M:OnEditModeChanged()
        assert(first.shown and not tab:IsShown())
        dock.SetMap(nil)
        dock.SetMap(map)
        dock.SetFooter(footer)
        S.editMode = false
        M:OnEditModeChanged()
        assert(M.mapClosed and not first.shown and tab:IsShown(), "edit history opened a closed meter")
        click()
        assert(first.shown and dock.Anchor(true) == first.frame)
        dock.SetMeter(2, 3, 0)
        Check("TOPLEFT", map, "TOPRIGHT", 0, 0)
        dock.SetMeter(2, 4, 13)
        Check("BOTTOMRIGHT", map, "TOPRIGHT", 0, 13)
        map.right, map.bottom = 1895, 829
        dock.SetMeter(2, 4, 13)
        Check("TOPRIGHT", footer, "BOTTOMRIGHT", 0, -13)
        dock.SetMeter(2, 3, 13)
        Check("TOPRIGHT", map, "TOPLEFT", -13, 0)
        Settings({ windowEntrance = 5, windowEntranceSpeed = 60, hideDuringBoss = true })
        local otherShown = second.shown
        click()
        local exit = first.exitGroup
        assert(first.shown and first.closing and exit.playing and exit[1].duration == .3 and exit[2].x == 9)
        click()
        exit:OnFinished()
        assert(first.shown and not first.closing and not exit.playing, "cancelled exit hid the window")
        click()
        exit:OnFinished()
        assert(not first.shown and second.shown == otherShown and tab:IsShown())
        click()
        assert(first.shown and group.playing)
        click()
        MSUF_DM_FIXTURE.Event("ENCOUNTER_START", 2902, "Boss", 16, 20)
        assert(not first.shown and not tab:IsShown() and not first.closing)
        exit:OnFinished()
        MSUF_DM_FIXTURE.Event("ENCOUNTER_END", 2902, "Boss", 16, 20, 1)
        assert(first.shown and tab:IsShown() and not M.mapClosed)
        Settings({ visibility = D.VISIBILITY.MOUSEOVER })
        tab:GetScript("OnEnter")()
        assert(not first.faded)
        click()
        tab:GetScript("OnLeave")()
        D.HoverEnter(first.header)
        D.HoverLeave(first.header)
        assert(first.closing, "leaving the tab cancelled the pending close")
        exit:OnFinished()
        tab:GetScript("OnEnter")()
        click()
        assert(first.shown and not first.faded and group.playing)
        tab:GetScript("OnLeave")()
        assert(first.faded)
        Settings({ visibility = 1, windowEntrance = 1, windowEntranceSpeed = 100, hideDuringBoss = false })
        click()
        dock.SetMeter(3, 1, 13)
        assert(M.mapIndex == 2 and first.shown and not M.mapClosed)
        -- The free first meter occupies the default dock in Daylight.
        local scale = M.config.w1Scale
        Settings({ w1X = -264, w1Y = 808, w1Scale = 100 })
        assert(second.mapPointX < -first.frame:GetWidth() and M.config.w2MapX == 0,
            "selecting another window covered the free first window")
        local secondState = MSUF_DM_FIXTURE.elements.window2.captureState()
        assert(secondState.origin.w2X == second.mapPointX)
        Settings({ w1X = x, w1Y = y, w1Scale = scale })
        -- Exercise the active map's settings refresh during slot compaction.
        local config, state = S.Config("minimap"), S.states.minimap
        local previous, active, enabled, selected = S.instances.minimap, state.active, config.enabled, config.meterWindow
        S.instances.minimap = { Refresh = function(self)
            dock.SetMeter(self.config.meterWindow, self.config.meterSide, self.config.meterGap)
        end }
        state.active, config.enabled = true, true
        Settings({ windowCount = 3, w3MapX = -37, w3MapY = -19 })
        assert(S.Set("minimap", "meterWindow", 4))
        local third = D.windows[3]
        assert(M.mapWindow == third and third.shown)
        click()
        assert(M.mapClosed and not third.shown)
        assert(S.DamageMeterPrepareCloseWindow(2)())
        assert(config.meterWindow == 3 and M.mapWindow == third and M.mapIndex == 2)
        assert(M.config.w2MapX == -37 and M.config.w2MapY == -19)
        assert(M.mapClosed and not third.shown and tab:IsShown(), "removing the previous window opened the collapsed meter")
        click()
        assert(third.shown and not M.mapClosed)
        assert(S.Set("minimap", "meterWindow", 1))
        S.instances.minimap, state.active, config.enabled, config.meterWindow = previous, active, enabled, selected
        dock.SetMap(nil)
        assert(not M.mapIndex and not tab:IsShown() and notifications > 0)
        assert(M.config.w1X == x and M.config.w1Y == y)
        dock.SetMeter(1, 1, 13)
        EventRegistry = registry
    end
    first.frame.CreateAnimationGroup, second.frame.CreateAnimationGroup = make1, make2
    first.entrance, second.entrance = nil, nil
end

------------------------------------------------------------------ hideDuringBoss (Retail fixture)
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local prevEncounter = IsEncounterInProgress
    local encounterAPI = false
    IsEncounterInProgress = function() return encounterAPI end
    f.SetCombat(false)
    f.SetZone("party")
    f.SetGroup(true)
    f.SetRoster({
        { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
        { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true },
    })
    Settings({ visibility = 1, w1LoadVisibility = 1, w2LoadVisibility = 1, combatDetails = true, hideDuringBoss = true })
    D.SeedIdentities(true)
    local win = assert(D.windows[1])
    assert(M.load.boss == true and win.shown and M.events.ENCOUNTER_START and M.events.ENCOUNTER_END,
        "hideDuringBoss must track encounters and keep window visible outside boss fights")
    assert(D.HasIdentities(), "identities should be seeded before boss pull")
    -- ENCOUNTER_START truly hides windows, unregisters combat session updates, and preserves identities.
    encounterAPI = true
    f.Event("ENCOUNTER_START", 2902, "Boss", 16, 20)
    assert(M.inEncounter == true and D.BossHidden() == true and not win.shown,
        "ENCOUNTER_START with hideDuringBoss must hide meter windows")
    assert(not M.events.DAMAGE_METER_COMBAT_SESSION_UPDATED,
        "boss sleep must stop DAMAGE_METER_COMBAT_SESSION_UPDATED")
    assert(D.HasIdentities(), "boss sleep must preserve cached group identities")
    -- Preview overrides boss hide, then returns to hidden.
    M.preview = true
    D.EvaluateVisibility()
    assert(win.shown and not D.BossHidden(), "preview must override hideDuringBoss")
    M.preview = false
    D.EvaluateVisibility()
    assert(not win.shown and D.BossHidden(), "closing preview during boss must re-hide windows")
    -- ENCOUNTER_END wakes cleanly even when IsEncounterInProgress() is still transiently true.
    f.Event("ENCOUNTER_END", 2902, "Boss", 16, 20, 1)
    assert(M.inEncounter == false and not D.BossHidden() and win.shown,
        "ENCOUNTER_END must wake windows even if IsEncounterInProgress() is stale")
    assert(M.events.DAMAGE_METER_COMBAT_SESSION_UPDATED,
        "waking from boss sleep must restore DAMAGE_METER_COMBAT_SESSION_UPDATED")
    encounterAPI = false
    IsEncounterInProgress = prevEncounter
    f.SetGroup(false)
    f.SetZone("none")
    Settings({ hideDuringBoss = false })
end

------------------------------------------------------------------ chat report (Retail fixture)
-- Chat refuses a lone "|": a Bar value format or a "|" separator prints one.
-- A send that raises must not leave the report in flight.
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local sent, failing = {}, false
    C_ChatInfo = { InChatMessagingLockdown = function() return false end,
        SendChatMessage = function(text)
            if failing then error("chat rejected the line") end
            sent[#sent + 1] = text
        end }
    DEFAULT_CHAT_FRAME = { AddMessage = function() end }
    f.SetCombat(false)
    f.SetZone("none")
    f.SetRoster({
        { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
        { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true },
        { name = "Healer-Realm", class = "PRIEST", guid = "Player-Heal", total = 300000, pps = 3000, death = 51 },
    })
    Settings({ w1Type = 1, w1Session = 1, reportLines = 2, numberFormat = 5, valueOrder = 3, valueSeparator = 4 })
    D.MarkAll()
    D.PaintDirty()
    local win = D.windows[1]

    -- Say outside an instance sends every line at once.
    assert(D.SendReport(win, "SAY") and #sent == 4, "the report did not go out")
    local bars
    for _, text in ipairs(sent) do
        local rest = text:gsub("||", "")
        assert(not rest:find("|", 1, true), "chat would refuse the line '" .. text .. "'")
        bars = bars or text:find("||", 1, true)
    end
    assert(bars, "the custom layout prints bars: they must go out doubled")
    assert(not M.report, "the report stayed in flight")

    -- The first line raises.
    sent, failing = {}, true
    assert(not pcall(D.SendReport, win, "SAY"), "the stand-in send did not raise")
    assert(M.report == nil, "a raising send left the report in flight")
    failing, sent = false, {}
    assert(D.SendReport(win, "SAY") and #sent == 4, "the next report could not start")

    -- A later line raises, one line per tick in a group.
    f.SetGroup(true)
    sent = {}
    assert(D.SendReport(win, "PARTY") and #sent == 1 and M.report, "a group report sends line by line")
    failing = true
    assert(not pcall(D.ReportTick), "the stand-in send did not raise")
    assert(M.report == nil, "a raising later line left the report in flight")
    failing, sent = false, {}
    assert(D.SendReport(win, "PARTY") and #sent == 1, "the next group report could not start")
    D.CancelReport()
    f.SetGroup(false)
end

------------------------------------------------------------------ target filter (Retail fixture)
-- An attacker row that is no player (pet, guardian, totem, NPC) is left out;
-- a name that fits several players, or a protected name, fails the filter.
if not forever then
    local f = assert(MSUF_DM_FIXTURE)
    local win = D.windows[1]
    local attacker
    local source = C_DamageMeter.GetCombatSessionSourceFromType
    C_DamageMeter.GetCombatSessionSourceFromType = function(kind, meter, guid, creature)
        local detail = source(kind, meter, guid, creature)
        if meter == D.TYPE.EnemyDamageTaken and attacker ~= nil then
            detail.combatSpells[1].combatSpellDetails.unitName = attacker
        end
        return detail
    end
    local roster = {
        { name = "Tank-Realm", class = "WARRIOR", guid = "Player-Tank", total = 1500000, pps = 15000, death = 17 },
        { name = "Me", class = "MAGE", guid = "Player-1", total = 900000, pps = 9000, death = 34, isLocal = true },
    }
    f.SetRoster(roster)
    f.api.secret, f.api.empty, f.api.targetMode = false, false, true
    Settings({ w1Type = 1, w1Session = 1 })
    assert(D.SelectTarget(win, { name = "Boss", guid = "Creature-0-99", creature = 99 }))
    -- What the filtered window ranks after the first boss ability (Tank, 1000) came from `name`.
    local function Ranking(name)
        attacker = name
        D.InvalidateTargets()
        D.Paint(win)
        return win.session
    end
    local function Names(session)
        local list = {}
        for _, row in ipairs(session.combatSources) do list[#list + 1] = row.name .. "=" .. row.totalAmount end
        return table.concat(list, ",")
    end
    assert(Names(Ranking(nil)) == "Tank-Realm=1600,Me=700", "the unchanged boss ranking")
    do
        local api = f.api
        local fetch, fetchID = api.fetch, api.fetchID
        local id, forced, inCombat = win.sessionID, M.forced, M.inCombat
        M.forced, M.inCombat = false, false
        f.SetCombat(true)
        assert(D.FetchSession(win) == nil and api.fetch == fetch,
            "target filter fetched a live session during lockdown")
        f.SetCombat(false)
        win.sessionID, M.inCombat = 17, true
        assert(D.FetchSession(win) == nil and api.fetchID == fetchID,
            "a restricted pinned target allocated a discarded snapshot")
        M.forced, api.empty = true, true
        assert(D.IsSample(D.FetchSession(win)) and api.fetchID == fetchID + 1,
            "the empty edit-mode view lost its sample")
        win.sessionID, M.forced, M.inCombat, api.empty = id, forced, inCombat, false
        assert(Names(D.FetchSession(win)) == "Tank-Realm=1600,Me=700" and api.fetch == fetch + 1,
            "unrestricted target ranking did not resume")
    end
    for _, pet in ipairs({ "Imp", "Tank-OtherRealm", "" }) do
        local session = assert(Ranking(pet), "the attacker '" .. pet .. "' failed the whole target filter")
        assert(Names(session) == "Me=700,Tank-Realm=600", "the attacker '" .. pet .. "' was credited to a player")
    end
    -- Two sources share the short name "Tank", which the boss's other abilities use: it cannot pick one.
    f.SetRoster({
        { name = "Tank-RealmA", class = "WARRIOR", guid = "Player-A", total = 1500000, pps = 15000, death = 17 },
        { name = "Tank-RealmB", class = "WARRIOR", guid = "Player-B", total = 900000, pps = 9000, death = 34 },
    })
    assert(Ranking("Tank") == nil and win.status.text == "Target data unavailable",
        "an ambiguous attacker must fail the filter, not be guessed")
    -- A protected attacker name is never compared.
    f.SetRoster(roster)
    assert(Ranking(f.Secret("attacker")) == nil and win.status.text == "Target data unavailable",
        "a protected attacker name must fail the filter")
    C_DamageMeter.GetCombatSessionSourceFromType = source
    attacker, f.api.targetMode = nil, false
    D.ClearTarget(win)
    D.InvalidateTargets()
    D.Paint(win)
end

------------------------------------------------------------------ a threat window has no Session button (Forever fixture)
if forever then
    local win = assert(D.windows[1], "the threat fixture left no window")
    local c = S.Config(ID)
    c.headerVisible, c.headerSelectors, c.targetSelector = true, true, true
    local step = math.min(c.headerIconSize, c.headerHeight) + 2
    local function X(button) return button.points[#button.points][4] end
    local function Slot(index) return -3 - (index - 1) * step end
    D.SetWindowType(win, 0)
    D.StyleHeader(win)
    local buttons = win.buttons
    assert(buttons.session.shown and buttons.type.shown and buttons.target.shown, "a damage window shows all five buttons")
    assert(X(buttons.settings) == Slot(1) and X(buttons.reset) == Slot(2) and X(buttons.session) == Slot(3)
        and X(buttons.type) == Slot(4) and X(buttons.target) == Slot(5), "the damage window's button slots changed")
    local timerAt = X(win.timer)
    D.SetWindowType(win, D.THREAT)
    assert(win.meterType == D.THREAT and win.styleGen == M.styleGen, "the window did not switch to threat in place")
    assert(not buttons.session.shown and not buttons.session.configuredShown, "a threat window must not offer fights")
    assert(not buttons.sessionToggle.configuredShown, "Threat must not have a fight toggle")
    D.OpenTypeMenu(win, win.header)
    assert(not D.typePanel.sessionButtons[1].shown and not D.typePanel.sessionButtons[2].shown)
    D.HideTypeMenu()
    assert(buttons.settings.shown and buttons.reset.shown and buttons.type.shown and not buttons.target.shown,
        "a threat window keeps settings, reset and the meter picker")
    assert(X(buttons.settings) == Slot(1) and X(buttons.reset) == Slot(2) and X(buttons.type) == Slot(3),
        "the meter picker must close the Session button's slot")
    assert(X(win.timer) == -3 - 3 * step - 2 and X(win.timer) > timerAt, "the header timer must follow the shorter button row")
    -- Without header selectors the row is settings and reset in both cases.
    c.headerSelectors = false
    D.StyleHeader(win)
    assert(buttons.settings.shown and buttons.reset.shown and not buttons.session.shown and not buttons.type.shown,
        "turning the selectors off leaves settings and reset")
    c.headerSelectors = true
    D.SetWindowType(win, 0)
    assert(buttons.session.shown and X(buttons.session) == Slot(3) and X(buttons.type) == Slot(4),
        "leaving threat must bring the Session button back")
end

------------------------------------------------------------------ hover-only and Dark Mode header controls
do
    local win = assert(D.windows[1], "the fixture left no window")
    assert(S.GetActionTrackerMeterAnchor() == win.header, "the live Damage Done window did not publish its header")
    local settings, reset, typeButton = win.buttons.settings, win.buttons.reset, win.buttons.type
    local glyph = settings.icon
    local region = getmetatable(glyph)
    function region:SetDesaturated(dark) self.desaturated = dark end
    function region:SetVertexColor(r, g, b) self.tint = {r, g, b} end
    local function Right(region) return region.points[#region.points][4] end
    local function CheckControls(alpha, titleRight)
        assert(settings.alpha == alpha and reset.alpha == alpha, "header controls did not follow hover visibility")
        assert(win.title.shown and Right(win.title) == titleRight, "the title did not get the available header width")
    end

    assert(rules.headerButtonStyle.default == 1 and rules.headerButtonStyle.choices[2] == "Midnight Dark",
        "existing profiles must retain the default button style and be able to choose Midnight Dark")
    D.SetWindowType(win, 0)
    win.hover = false
    Settings({headerVisible = true, headerSelectors = false, headerOutside = true, headerMouseover = true,
        headerTimer = false, combatTime = true, headerButtonStyle = 2, titleOffsetX = 0, showTitle = true})
    local c = S.Config(ID)
    local visibleRight = -5 - 2 * (math.min(c.headerIconSize, c.headerHeight) + 2) - 12
    local toggle = assert(win.buttons.sessionToggle, "the header must have one C/O toggle")
    assert(not win.buttons.current and not win.buttons.overall, "the old pair of header buttons is still present")
    D.SetWindowSession(win, D.SESSION.CURRENT)
    assert(toggle.label.text == "C" and toggle.alpha == 0 and toggle.shown,
        "the compact header must keep the toggle ready for hover")
    CheckControls(0, -5)
    assert(glyph.desaturated and glyph.tint[1] == glyph.tint[2] and glyph.tint[2] == glyph.tint[3] and glyph.tint[3] < 1,
        "Midnight Dark must desaturate and tint the existing atlas glyphs")
    assert(typeButton.bars[1].color[1] == glyph.tint[1] and win.buttons.target.label.textColor[1] == glyph.tint[1],
        "drawn and text-only controls must use the same Midnight Dark color")
    local titleRed, titleGreen, titleBlue = S.RGB(c.titleColor)
    assert(win.title.textColor[1] == titleRed and win.title.textColor[2] == titleGreen and win.title.textColor[3] == titleBlue,
        "the button style changed the title's custom color")

    D.HoverEnter(win.header)
    CheckControls(1, visibleRight)
    assert(toggle.alpha == 1)
    toggle.scripts.OnClick(toggle)
    assert(win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O")
    toggle.scripts.OnClick(toggle)
    assert(win.cfgSession == D.SESSION.CURRENT and toggle.label.text == "C")
    D.SetWindowSession(win, D.SESSION.CURRENT, 7, 65)
    assert(win.sessionID == 7 and win.buttons.session.label.text == "#" and toggle.label.text == "C",
        "the pinned fight must remain identifiable")
    toggle.scripts.OnClick(toggle)
    assert(not win.sessionID and win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O",
        "the toggle did not leave the pinned fight")
    toggle.scripts.OnClick(toggle)
    D.HeaderClick(win.header, "RightButton")
    local currentTile, overallTile = unpack(D.typePanel.sessionButtons)
    assert(currentTile.shown and currentTile.arrow.text == "C" and overallTile.shown and overallTile.arrow.text == "O",
        "right-click meter picker must include both session shortcuts")
    overallTile.scripts.OnClick(overallTile)
    assert(win.cfgSession == D.SESSION.OVERALL and toggle.label.text == "O" and not D.typePanel:IsShown(),
        "the menu choice did not update the header toggle")
    toggle.scripts.OnClick(toggle)
    win.header.IsMouseOver = function() return true end
    D.HoverLeave(settings)
    CheckControls(1, visibleRight)
    win.header.IsMouseOver = nil
    D.HoverLeave(win.header)
    CheckControls(0, -5)

    win.menuPreview = true
    D.StyleHeader(win)
    CheckControls(1, visibleRight)
    win.menuPreview = nil
    Settings({headerButtonStyle = 1})
    CheckControls(0, -5)
    assert(glyph.desaturated == false and glyph.tint[1] == 1 and glyph.tint[2] == 1 and glyph.tint[3] == 1,
        "selecting the default style must restore the original atlas colors")
    Settings({headerSelectors = true})
    assert(win.buttons.session.shown and win.buttons.session.label.text == "v" and toggle.label.text == "C",
        "the fight dropdown must remain available without duplicating the C/O glyph")
    Settings({headerSessionShortcuts = false})
    assert(not toggle.shown and win.buttons.session.label.text == "C")
    D.HeaderClick(win.header, "RightButton")
    assert(currentTile.shown and overallTile.shown, "disabling the header shortcuts hid the picker entries")
    D.HideTypeMenu()
end

------------------------------------------------------------------ Remove window (the options page's button)
do
    Settings({ windowCount = 4, visibility = 1, w2Type = 3, w2X = -500, w2Y = 500,
        w3Type = 5, w3Width = 333, w3Height = 160, w3Scale = 125, w3AnchorWindow = 3, w3AnchorGap = 10,
        w4AnchorWindow = 4, timerWindow = 4 })
    local c = S.Config(ID)
    local first, removed, child, docked = unpack(D.windows, 1, 4)
    assert(not D.CloseWindow(first), "window 1 must stay")
    assert(D.CloseWindow(removed), "window 2 was not removed")
    assert(c.windowCount == 3 and c.w2Type == 5 and c.w2Width == 333, "window 3 did not move up into slot 2")
    assert(D.windows[1] == first and D.windows[2] == child and D.windows[3] == docked and not removed.shown,
        "removing one window replaced or hid another window")
    assert(c.w2AnchorWindow == 1 and c.w2X == -400 and c.w2Y == 230,
        "a window attached to the removed window did not keep its screen position")
    assert(c.w3AnchorWindow == 3 and D.AnchorParent(3) == child, "another window lost its surviving anchor")
    assert(c.timerWindow == 3, "the docked timer lost its surviving window")
    assert(c.w4AnchorWindow == rules.w4AnchorWindow.default, "the freed slot kept old settings")
    assert(not D.CloseWindow(removed), "the removed frame closed another window")

    local write = S.SetMany
    S.SetMany = function() return false end
    local closed = D.CloseWindow(child)
    S.SetMany = write
    assert(not closed and c.windowCount == 3 and D.windows[2] == child and child.index == 2 and child.shown
        and D.windows[3] == docked and docked.index == 3, "a refused delete changed the live windows")

    local pending = assert(S.DamageMeterPrepareCloseWindow(3))
    assert(D.CloseWindow(docked) and c.timerWindow == 2, "the timer did not fall back to the preceding window")
    Settings({ windowCount = 3, w3Type = 3 })
    assert(D.windows[3] == docked and not pending() and c.windowCount == 3 and c.w3Type == 3,
        "a pending confirmation deleted a replacement in the same slot")
    for index = 3, 2, -1 do
        local remove = assert(S.DamageMeterPrepareCloseWindow(index))
        assert(remove() and not remove(), "one confirmation removed more than one window")
    end
    assert(c.windowCount == 1 and D.windows[1] == first and first.shown and not S.DamageMeterPrepareCloseWindow(1)
        and not S.DamageMeterPrepareCloseWindow(2), "the last window was not protected")
end

print("Damage meter audit: Delves, reports, Mythic+ reset, header timer and buttons, threat fights, search aliases and Remove window passed")
