local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- The CDM owns candidate order, activation and the bounded binding queue.
local V, Public = C.MultiDotDisplay, S.Public
local T = {}
C.MultiDot = T

-- Only public plate lifetimes enter this list. Each new lifetime owns its
-- record, including queued work. A reused token cannot inherit a binding.
local units, dirty, slots, delayed = {}, {}, {}, {}
local count, serial, showing = 0, 0, false
local plan, watching, encounter, below, empty, retry
local first, last, draining
local spares, spareN, SPARE_MAX = {}, 0, 24
local Queue, Resume, Recheck, belowKey, emptyKey
local armed, pendingFill
local selected, practice, refreshTarget, focusSerial
local function Safe(obj)
    return Public(obj) and obj and not NS.Safety.IsForbidden(obj)
end
local function Token(unit)
    return Public(unit) and type(unit) == "string" and S.NameplateUnit[unit]
end
local function Unlink(r)
    if r.prev then r.prev.next = r.next else first = r.next end
    if r.next then r.next.prev = r.prev else last = r.prev end
    r.prev, r.next = nil, nil
end
local function Drop(r)
    if not r.live then return end
    if r.slot then
        V.Unbind(r.slot)
        slots[r.slot] = nil
        r.slot, r.warning = nil, nil
    end
    Unlink(r)
    r.live, r.bar, r.retryBar = nil, nil, nil
    count = count - 1
end
local function Clear()
    for i = 1, plan.limit do
        local r = slots[i]
        if r then
            V.Unbind(i)
            slots[i], r.slot, r.warning, r.bar, r.retryBar = nil, nil, nil, nil, nil
        end
    end
    showing, below = false, nil
    V.Hide()
end
local function Watch(on)
    if watching == on then return end
    watching = on
    C.Events.MultiDotWatch(on, on and plan.practice)
end
local function Recycle(r)
    if spareN < SPARE_MAX then
        C.wipe(r)
        spareN = spareN + 1
        spares[spareN] = r
    end
end
local function Reset()
    if watching then Watch(false) end
    if showing then Clear() end
    C.wipe(units)
    C.wipe(dirty)
    C.wipe(delayed)
    C.wipe(spares)
    first, last, count, serial, spareN = nil, nil, 0, 0, 0
    below, empty, retry, pendingFill = nil, nil, nil, nil
    selected, practice, refreshTarget, focusSerial = nil, nil, nil, nil
end
local function Mark(unit)
    local r = units[unit]
    if not r then
        if spareN > 0 then
            r, spares[spareN], spareN = spares[spareN], nil, spareN - 1
            r.unit = unit
        else
            r = { unit = unit }
        end
        units[unit] = r
    elseif r.dirty then return end
    r.dirty = true
    dirty[#dirty + 1] = r
    Queue()
end
local function MissingAnchor(r)
    return r.slot and not r.bar and (plan.mark or plan.timer)
end
function T.Event(_, event, unit)
    if not watching or not Public(unit) or type(unit) ~= "string" or not S.NameplateUnit[unit] then return end
    local r = units[unit]
    if plan.practice and (event == "NAME_PLATE_UNIT_ADDED" or event == "NAME_PLATE_UNIT_REMOVED")
        and (unit == selected or not selected and event == "NAME_PLATE_UNIT_ADDED") then
        refreshTarget = true
    end
    -- ADDED may reuse both the unit token and the same pooled frame.
    -- A snapshot queued earlier in this frame has no assigned ID yet.
    if r and (event == "NAME_PLATE_UNIT_REMOVED" or event == "NAME_PLATE_UNIT_ADDED" and r.id) then
        units[unit] = nil
        if delayed[unit] == r then delayed[unit] = nil end
        if unit == selected then Queue(true) end
        if r.live then
            Drop(r)
            if count == 0 then Clear() end
            Queue(true)
        end
        -- Pool detached records once no queued check, delayed retry or
        -- practice target still owns the old identity.
        if not draining and not r.dirty and r ~= practice then
            Recycle(r)
        end
    end
    if event ~= "NAME_PLATE_UNIT_REMOVED" then
        -- Threat changes only wake an idle plate. Flags and removal cover
        -- the end of a binding without polling every combat unit.
        if event == "UNIT_THREAT_LIST_UPDATE" and r and r.live and not r.idle
            and not (r.slot and not r.bar and (plan.mark or plan.timer)) then return end
        Mark(unit)
        if event == "NAME_PLATE_UNIT_ADDED" then
            delayed[unit] = units[unit]
            Recheck()
        end
    end
end

local function Snapshot()
    local plates = C_NamePlate.GetNamePlates()
    if not Public(plates) or not plates then return end
    for i = 1, #plates do
        local plate = plates[i]
        if Safe(plate) then
            local unit = plate.unitToken
            if Token(unit) then Mark(unit) end
        end
    end
end
local function Attackable(unit)
    local attack = UnitCanAttack("player", unit)
    if not Public(attack) or not attack then return false end
    local dead = UnitIsDeadOrGhost(unit)
    return Public(dead) and dead == false
end
local function NPC(unit)
    local controlled = UnitPlayerControlled(unit)
    if not Public(controlled) or controlled ~= false then return false end
    if UnitIsBattlePet then
        local pet = UnitIsBattlePet(unit)
        if not Public(pet) or pet then return false end
    end
    return true
end
local function Fighting(r, unit)
    if not plan.practice then
        -- In dungeons and raids only combat units qualify; reject idle plates
        -- before the heavier attackable and death checks.
        local combat = UnitAffectingCombat(unit)
        if not Public(combat) or combat ~= true then return false end
        local attack = UnitCanAttack("player", unit)
        if not Public(attack) or not attack then return false end
        local dead = UnitIsDeadOrGhost(unit)
        return Public(dead) and dead == false
    end
    local attack = UnitCanAttack("player", unit)
    if not Public(attack) or not attack then return false end
    local dead = UnitIsDeadOrGhost(unit)
    if not Public(dead) or dead ~= false then return false end
    local combat = UnitAffectingCombat(unit)
    if not Public(combat) then return false end
    if combat == true then return true end
    if combat == false and C.state.inCombat and (practice or unit == selected) and NPC(unit) then
        r.idle = true
        return practice ~= nil
    end
    return false
end
-- Training dummies can stay out of combat even when the player is fighting.
-- The client has no public dummy flag. Only widen the outdoor list while
-- the player's selected attackable NPC has a public false combat flag.
local function ReadTarget()
    refreshTarget = nil
    local unit
    if C.state.inCombat and plan.practice then
        local plate = C_NamePlate.GetNamePlateForUnit("target")
        local token = Safe(plate) and plate.unitToken
        if Token(token) and Attackable(token) then
            unit = token
            Mark(unit)
            if selected ~= unit or not units[unit].focus then
                focusSerial = (focusSerial or 0) + 1
                units[unit].focus = focusSerial
            end
        end
    end
    selected = unit
end
function T.Target()
    if not watching or not plan.practice then return end
    refreshTarget = true
    Queue(true)
end
-- Waitlisted enemies and a single boss never need a health-bar lookup.
local function HealthBar(r, checkedPlate)
    if not (plan.mark or plan.timer) then return end
    local plate, isForbidden = checkedPlate or r.plate, NS.Safety.IsForbidden
    if not checkedPlate and not (Public(plate) and plate and not isForbidden(plate)) then return end
    local uf = plate.UnitFrame
    if not (Public(uf) and uf and not isForbidden(uf)) then return end
    local bars = uf.HealthBarsContainer
    local bar = Public(bars) and bars and not isForbidden(bars) and bars.healthBar
    if Public(bar) and bar and not isForbidden(bar) and V.CanAnchor(bar) then return bar end
    bar = uf.healthBar
    if Public(bar) and bar and not isForbidden(bar) and V.CanAnchor(bar) then return bar end
end
local function Check(r)
    local unit = r.unit
    r.dirty = nil
    if units[unit] ~= r then
        if r ~= practice and delayed[unit] ~= r then Recycle(r) end
        return false
    end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local token = Public(plate) and plate and not NS.Safety.IsForbidden(plate) and plate.unitToken
    r.idle = nil
    if not Public(token) or token ~= unit or not Fighting(r, unit) then
        if not r.live then return false end
        Drop(r)
        return true
    end
    local replaced = r.live and r.plate ~= plate
    if r.plate ~= plate then
        Drop(r)
        r.plate, r.id, r.retryBar = plate, nil, nil
    end
    if r.live then
        if not r.slot then return false end
        local bar = HealthBar(r, plate)
        if r.bar == bar then return false end
        V.Unbind(r.slot)
        slots[r.slot], r.slot, r.warning, r.bar = nil, nil, nil, nil
        return true
    end
    -- Do not pick up a new unrelated fight during Vanish.
    if not C.state.inCombat and not encounter then return replaced end
    if not r.id then
        serial = serial + 1
        r.id = serial
    end
    r.live, r.prev = true, last
    if last then last.next = r else first = r end
    last, count = r, count + 1
    return true
end

-- Decide after the batch, so a real enemy later in the same snapshot wins
-- before any idle plates get containers. A temporary deselect keeps the
-- original plate as the anchor only while that same record is still live.
local function Practice(real)
    local pick = selected and units[selected]
    if not selected and practice and units[practice.unit] == practice then pick = practice end
    if plan.practice and C.state.inCombat and pick and pick.idle and not real and (practice or not first) then
        if not practice then
            Mark(pick.unit)
            Snapshot()
        end
        practice = pick
    elseif practice then
        practice = nil
        local r = first
        while r do
            local nextUnit = r.next
            if r.idle then Drop(r) end
            r = nextUnit
        end
        return true
    end
end

-- One coalesced work item. Container activations are the expensive part.
-- Unbinding never waits for the budget. A warning cannot displace a column.
local function RetryAnchor(r)
    if r.retryBar then return end
    r.retryBar = true
    delayed[r.unit] = r
    Recheck()
end
local function Fill()
    local budget, shown, span, r = 2, 0, 0, first
    local more = false
    -- In a crowded yard evict an untouched dummy first, then the least
    -- recently selected one. Retargeting the same group costs no rebinds.
    local focus = practice and units[selected]
    if focus and focus.live and not focus.slot and count > plan.limit then
        local i = plan.limit
        for j = 1, plan.limit do
            if not slots[j] then i = j break end
            if slots[i] and (slots[j].focus or 0) <= (slots[i].focus or 0) then i = j end
        end
        local old = slots[i]
        if old then
            V.Unbind(i)
            old.slot, old.warning, old.bar, old.retryBar = nil, nil, nil, nil
        end
        slots[i], focus.slot, focus.bar = focus, i, HealthBar(focus)
        V.Bind(i, focus.unit, focus.id, focus.bar)
        budget = budget - 1
    end
    for i = 1, plan.limit do
        if not slots[i] then
            while r and r.slot do r = r.next end
            if r then
                if budget > 0 then
                    r.slot, slots[i] = i, r
                    r.bar = HealthBar(r)
                    V.Bind(i, r.unit, r.id, r.bar)
                    r, budget = r.next, budget - 1
                else
                    more = true
                end
            end
        end
        if slots[i] then
            shown, span = shown + 1, i
            if MissingAnchor(slots[i]) then RetryAnchor(slots[i]) end
        end
    end
    if plan.plateAura then
        for i = 1, plan.limit do
            local slot = slots[i]
            if slot and not slot.warning and slot.bar then
                if budget == 0 then more = true break end
                if V.Warn(i, slot.unit, slot.bar) then
                    slot.warning, budget = true, budget - 1
                else
                    slot.bar = nil
                    RetryAnchor(slot)
                end
            end
        end
    end
    V.Count(count, shown, span)
    if more then Queue(true) end
end
local function Evaluate()
    if count == 0 and not C.state.inCombat and not encounter then
        if not empty then empty = GetTime() + 5 C.Wake(emptyKey, 5) end
    else
        empty = nil
    end
    if count < plan.threshold then
        if showing then
            if count == 0 or below and GetTime() >= below then Clear()
            elseif not below then below = GetTime() + .35 C.Wake(belowKey, .35) end
        end
        return
    end
    showing, below = true, nil
    Fill()
end
local workKey = C.NewWake(function()
    if not watching then armed = nil return end
    draining = true
    if refreshTarget then ReadTarget() end
    armed = nil
    local changed, real = pendingFill
    pendingFill = nil
    for i = 1, #dirty do
        local r = dirty[i]
        dirty[i] = nil
        if Check(r) then changed = true end
        if practice and r.live and not r.idle then real = true end
    end
    if (practice or plan.practice) and Practice(real) then changed = true end
    if changed then Evaluate() end
    draining = nil
end)
Queue = function(fill)
    if fill then pendingFill = true end
    if armed then return end
    armed = true
    C.Wake(workKey, 0)
end
belowKey = C.NewWake(function()
    if not watching or not below then return end
    local left = below - GetTime()
    if left > 0 then C.Wake(belowKey, left) else Evaluate() end
end)
emptyKey = C.NewWake(function()
    if not watching or not empty then return end
    local left = empty - GetTime()
    if left > 0 then C.Wake(emptyKey, left)
    elseif count == 0 and not C.state.inCombat and not encounter then Reset() end
end)
local retryKey = C.NewWake(function()
    if not watching or not retry then return end
    retry = nil
    if plan.practice then T.Target() end
    for unit, r in pairs(delayed) do
        delayed[unit] = nil
        if units[unit] == r then
            if not r.live or MissingAnchor(r) or not C.state.inCombat then Mark(unit) end
        end
    end
end)
Recheck = function()
    if not retry then retry = true C.Wake(retryKey, .1) end
end
local function Start()
    if not plan or not plan.ready or S.editMode then return end
    if not C.state.inCombat and not encounter and not watching then return end
    Watch(true)
    if plan.practice then ReadTarget() end
    if C.state.inCombat or encounter then
        empty = nil
        Snapshot()
    end
    for unit, r in pairs(units) do
        if r.live and not C.state.inCombat then Mark(unit) end
        if not r.live or MissingAnchor(r) or not C.state.inCombat then delayed[unit] = r end
    end
    Recheck()
    Queue(true)
end

local function Allowed(config)
    local inside, kind = IsInInstance()
    if not Public(inside) or not Public(kind) then return false end
    if kind == "none" or kind == "neighborhood" then
        return config.multiDotWorld, config.multiDotPractice ~= false
    end
    if kind == "raid" then return config.multiDotRaid end
    if kind == "party" or kind == "scenario" then return config.multiDotDungeon end
    return false
end

local keys = { "multiDotLimit", "multiDotLabels", "multiDotPlates", "multiDotLabelGlow", "multiDotLow",
    "multiDotSpells", "multiDotStyle", "multiDotRefreshOnly", "multiDotPandemic", "multiDotWarning", "multiDotSize",
    "multiDotGap", "multiDotLabelSize", "multiDotTimeSize", "multiDotBarWidth", "multiDotCounter",
    "multiDotBackground", "multiDotMissing", "multiDotSide", "multiDotBarColor", "multiDotWarnColor", "multiDotRingColor",
    "font", "fontOutline", "fontRendering", "fontShadow", "fontShadowOpacity", "fontShadowDistance" }
local function Selection(config)
    local choices, ids, fields = C.Choices(), {}, {}
    T.conditions = nil
    for _, id in ipairs({ NS.CDM.MultiDotIDs(config.multiDotSpells, C.state.specID) }) do
        local ov = choices["m" .. id]
        local gated = ov and (ov.requireSpell1 or ov.requireSpell2 or ov.requireSpell3
            or ov.excludeSpell1 or ov.excludeSpell2 or ov.excludeSpell3)
        if gated then T.conditions = true end
        if not gated or C.Resolve.ConditionsAllow(ov) then
            ids[#ids + 1], fields[id] = id, ov
        end
    end
    return ids, fields
end
local function SameFields(old, new)
    if old == new then return true end
    if not old or not new then return false end
    for key, value in pairs(old) do if new[key] ~= value then return false end end
    for key in pairs(new) do if old[key] == nil then return false end end
    return true
end
local function Same(config, ids, fields)
    if not plan or plan.spec ~= C.state.specID or plan.fontPath ~= C.state.font or #ids ~= #plan.ids then return false end
    for i = 1, #keys do if plan[keys[i]] ~= config[keys[i]] then return false end end
    for i, id in ipairs(ids) do
        if plan.ids[i] ~= id or not SameFields(plan.fields[id], fields[id]) then return false end
    end
    return true
end
local warmArmed
local warmKey = C.NewWake(function()
    warmArmed = nil
    Resume()
end)
local function Warm(delay)
    if warmArmed then return end
    warmArmed = true
    C.Wake(warmKey, delay or 0)
end
Resume = function()
    if not plan then return end
    if NS.InCombat() then
        if not C.state.inCombat and NS.CombatGate and not NS.IsCombatLocked() then
            NS.CombatGate.RunOrDefer("cdm:multi-dot", Resume, true)
        end
        return
    end
    if T.deferred then
        T.deferred = nil
        T.Refresh(C.Settings.Source(C.M.config))
        return
    end
    if plan.ready then return end
    if NS.Client.AuraBuildBlocked() then
        NS.Client.AfterAuraBuild(T, Resume)
        return
    end
    local secret = C_Secrets.ShouldAurasBeSecret()
    if not Public(secret) then return end
    if plan.built == 0 then
        if not V.Begin(plan) then T.Release() return end
    end
    local i = plan.built + 1
    -- New slots are styled in initializeFrame before the client seals them.
    -- Previously sealed slots must wait for unrestricted access to restyle.
    if not V.Prepare(i, plan.retry, secret) then
        if secret then return end
        plan.retry = true
        Warm(.5)
        return
    end
    plan.retry = nil
    plan.built = i
    if i < plan.limit then Warm() return end
    plan.ready, T.pending, plan.edit = true, nil, S.editMode
    if S.editMode then V.Edit() else Start() end
end
local function Stop()
    if not plan then return end
    if NS.CombatGate then NS.CombatGate.Cancel("cdm:multi-dot") end
    NS.Client.CancelAuraBuild(T)
    Reset()
    for i = 1, plan.built do V.Unbind(i) end
    V.Hide()
    plan, T.enabled, T.pending, T.deferred = nil, nil, nil, nil
end
function T.Release()
    T.conditions = nil
    if not plan then return end
    Stop()
    encounter = nil
    C.Events.MultiDotContext(false)
end
function T.HideEdit()
    if not plan or not plan.edit then return end
    plan.edit = false
    V.Hide()
    if C.state.inCombat then Start() end
end
function T.Refresh(config)
    T.spec = C.state.specID
    if not config.multiDotEnabled or not C.state.specID then T.Release() return end
    local allowed, outdoor = Allowed(config)
    if not allowed then T.Release() return end
    if plan and plan.practice ~= outdoor then
        plan.practice = outdoor
        if watching then
            C.Events.MultiDotWatch(true, outdoor)
            ReadTarget()
            Queue(true)
        end
    end
    local ids, fields = Selection(config)
    if Same(config, ids, fields) then
        T.deferred = nil
        if plan.threshold ~= config.multiDotThreshold then
            plan.threshold = config.multiDotThreshold
            if watching then Queue(true) end
        end
        if plan.x ~= config.multiDotX or plan.y ~= config.multiDotY then
            plan.x, plan.y = config.multiDotX, config.multiDotY
            if plan.built > 0 then V.Place() end
        end
        if plan.ready and plan.edit ~= S.editMode then
            plan.edit = S.editMode
            Reset()
            if S.editMode then V.Edit()
            else
                V.Hide()
                Start()
            end
        end
        return
    end
    if not ids[1] then
        local gated = T.conditions
        T.Release()
        T.conditions = gated
        return
    end
    if plan and plan.ready and plan.spec == C.state.specID then
        local secret = C_Secrets.ShouldAurasBeSecret()
        if NS.InCombat() or not Public(secret) or secret then
            T.deferred = true
            return
        end
    end
    Stop()
    local p = { spec = C.state.specID, ids = ids, fields = fields, built = 0, edit = S.editMode, fontPath = C.state.font,
        practice = outdoor, threshold = config.multiDotThreshold,
        x = config.multiDotX, y = config.multiDotY }
    for i = 1, #keys do p[keys[i]] = config[keys[i]] end
    plan, T.enabled, T.pending = p, true, true
    C.Events.MultiDotContext(true)
    Resume()
end
function T.World()
    encounter = nil
    Reset()
    T.Refresh(C.Settings.Source(C.M.config))
    if T.pending then Warm() end
    Start()
end
function T.Combat()
    if not C.state.inCombat and (T.pending or T.deferred) then Warm() end
    Start()
end
function T.Encounter(_, event)
    encounter = event == "ENCOUNTER_START"
    Start()
end
function T.RestrictionEnded()
    if T.pending or T.deferred then Warm() end
end
