local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- One dirty mask with a prebuilt next-frame flush. The settings
-- reader (Settings.lua), the event map (Events.lua) and the layers mark work
-- here; the flush runs it in dependency order: catalog, resolve, index,
-- structure (icons before aura overlays), style, cooldown state, effects,
-- layout, visibility. A resolve passes on only what changed: bars whose plan
-- moved sync, lay out and repaint; entries that kept their place but changed
-- refresh alone.
-- The data units that need the event wiring (spec and catalog, routing,
-- event registration, keybind and sound watches) live in Events.lua and bind
-- here once at its load (Flush.BindDataUnits), so every call stays an upvalue.
local M = C.M
local SLOTS = NS.CDM.SLOTS
local COOLDOWN = C.Const.KIND.COOLDOWN
local AURA_FAMILY = C.Const.FAMILY.AURA
local pairs, next = pairs, next
local wipe = C.wipe
local Flush = {}
C.Flush = Flush

------------------------------------------------------------------ dirty mask
-- keysLater: keybind texts after a resolve, through the coalesced request.
-- bags: a capped bag cooldown refresh (Events.lua OnBag) for the item and
-- equipment entries. catalog: true starts a catalog pass, "slice" continues
-- a combat pass (CatalogUnit). Pending names every key; the contract checks
-- that.
local dirty = { catalog = false, resolve = false, index = false, events = false, cooldowns = false, usable = false, effects = false,
    keybinds = false, keysLater = false, alerts = false, layout = false, visibility = false, bags = false, virtual = false }
-- Per slot: sync (structure), style, behavior (entry refresh), visible
-- (driver and alpha), laid (layout of that bar only).
local sync, style, behavior, visible, laid, marked = {}, {}, {}, {}, {}, {}
Flush.dirty, Flush.sync, Flush.style, Flush.behavior, Flush.visible = dirty, sync, style, behavior, visible
-- Every unit of flush work runs isolated with one retry (S.NewUnitRunner,
-- Runtime.lua).
local Run, Settle, ResetUnits = S.NewUnitRunner()
-- Layout requests of runtime paths (Layout.Request) and the item entries
-- bag cooldowns refresh: both tables keep their identity (wiped in place).
local layoutRequests, bagEntries = C.Layout.dirty, C.Index.bags
local Index, Effects = C.Index, C.Effects
-- The plan (and its generation) each bar was last synced with.
local seenPlan, seenGen = {}, {}
local scheduled = false

local FlushNow
local function Schedule()
    if scheduled or not M.active then return end
    scheduled = true
    C_Timer.After(0, FlushNow)
end
C.Schedule, Flush.Schedule = Schedule, Schedule

-- Notify MSUF once for the exported bars appearing, disappearing or
-- changing scale. MSUF defers its own protected work in combat.
local anchorNotify, appliedScale = false, nil
local function FireAnchorChanged()
    anchorNotify = false
    EventRegistry:TriggerEvent("MSUFSuite.CooldownManager.AnchorChanged")
end
function C.AnchorChanged()
    if anchorNotify then return end
    anchorNotify = true
    C_Timer.After(0, FireAnchorChanged)
end

-- Marks in one frame merge to the one that refreshes most: "full" (texture,
-- state, effects) over "charges" (state and count) over "recharge" (the
-- recharge swipe and count, SPELL_UPDATE_CHARGES) over "count" (the count
-- alone, SPELL_UPDATE_USES) over "item" (bag contents: potion and
-- healthstone entries keep their cooldown).
local RANK = { sweep = 0, item = 1, count = 2, recharge = 3, charges = 4, full = 5 }
local function Mark(entry, reason)
    local pending = marked[entry]
    if pending == nil or RANK[reason] > RANK[pending] then marked[entry] = reason end
    if not scheduled then Schedule() end
end
Flush.Mark = Mark

-- A refill changed the entry in place. Its icon's memos (Time's curves,
-- Icons.Apply) name the entry, not its fields: both are read again. An override
-- moves only the spell and its name: the show conditions and a timer row read them.
local function MarkChanged(entry, override)
    local icon = entry.icon
    if not icon then return end
    if not override or icon.gate then icon.curveGen = nil end
    if not override or icon.durationBar then icon.esBehavior = nil end
    Mark(entry, "full")
end
Flush.MarkChanged = MarkChanged

-- SPELL_UPDATE_CHARGES has no spell ID. Only a running recharge needs
-- its swipe and count refreshed. Preserve stronger marks in the same frame.
local charged = C.Index.charged
function Flush.OnCharges()
    for i = 1, #charged do
        local entry = charged[i]
        local icon = entry.icon
        if icon and icon.chargeSet then
            local pending = marked[entry]
            if not pending or pending ~= "recharge" and RANK[pending] < RANK.recharge then
                marked[entry] = "recharge"
            end
            if not scheduled then Schedule() end
        end
    end
end

local function ResetDirty()
    for key in pairs(dirty) do dirty[key] = false end
    wipe(sync)
    wipe(style)
    wipe(behavior)
    wipe(visible)
    wipe(laid)
    wipe(marked)
    ResetUnits()
end
-- Every flush asks this at its end (2026-10-11 raid trace: 1,097 flushes,
-- 2.1 us each as a pairs() walk of the mask): the flags are named, no walk.
local function Pending(checkedPlacement)
    local flags = dirty
    return flags.catalog or flags.resolve or flags.index or flags.events or flags.cooldowns or flags.usable
        or flags.effects or flags.keybinds or flags.keysLater or flags.alerts or flags.bags or flags.virtual
        or next(sync) ~= nil or next(style) ~= nil or next(behavior) ~= nil or next(marked) ~= nil
        or (not checkedPlacement and (flags.layout or flags.visibility or next(visible) ~= nil or next(laid) ~= nil))
end
Flush.Reset = ResetDirty
function Flush.Pending() return Pending(false) end

-- Disable: the next activation syncs every bar again, also after a flush that raised before its end.
function Flush.Forget()
    wipe(seenPlan)
    wipe(seenGen)
    appliedScale = nil
    scheduled = false
end

------------------------------------------------------------------ resolve results
-- After a resolve: bars whose plan appeared, went or changed its list
-- sync, lay out and repaint; entries that kept their place but changed on
-- refill refresh alone (their aura containers sync when their aura IDs
-- moved). Routing, sounds and keybind texts follow only a real change. A
-- talent build with other potions changes no field of the potion entry.
local preferred
local function Resolved(any)
    if preferred ~= C.Presets.preferredPotions then preferred, dirty.bags = C.Presets.preferredPotions, true end
    local plans = C.plans
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local plan = plans[slot]
        local gen = plan and plan.gen
        if seenPlan[slot] ~= plan or seenGen[slot] ~= gen then
            seenPlan[slot], seenGen[slot] = plan, gen
            sync[slot], visible[slot], laid[slot] = true, true, true
            any = true
        end
    end
    local R = C.Resolve
    local touched, auraTouched = R.touched, R.auraTouched
    for i = 1, #touched do
        local entry = touched[i]
        MarkChanged(entry)
        local slot = entry.slot
        if slot and (entry.family == AURA_FAMILY or auraTouched[entry]) then sync[slot] = true end
    end
    if any or touched[1] ~= nil then dirty.index, dirty.alerts, dirty.keysLater = true, true, true end
end

local function MarkPlans(only)
    for slot, plan in pairs(C.plans) do
        if plan.kind == COOLDOWN and (not only or only[slot]) then
            local list = plan.entries
            for i = 1, #list do marked[list[i]] = "full" end
        end
    end
end

------------------------------------------------------------------ isolated units
-- Units of flush work: a dirty flag, one bar's structure, layout or
-- visibility, one marked entry, one layout request (Run, above).
local CatalogUnit, IndexUnit, EventsUnit, KeysLaterUnit, AlertsUnit
function Flush.BindDataUnits(catalog, index, events, keysLater, alerts)
    CatalogUnit, IndexUnit, EventsUnit, KeysLaterUnit, AlertsUnit = catalog, index, events, keysLater, alerts
end
-- In combat a resolve stages its entries over frames (ResolveStages.lua):
-- nil until it lands; dirty.resolve "stage" continues it, true restarts it.
local function ResolveUnit(locked, fresh)
    local plans, any = C.Resolve.Build(locked, fresh)
    if plans == nil then
        if not dirty.resolve then dirty.resolve = "stage" end
        return
    end
    C.Preview.Decorate()
    Resolved(any)
    C.ActionGlows.Refresh()
    C.Visibility.SyncVisualAll()
end
local function PrepareLayer(slot)
    local bar, view = C.bars[slot], C.views[slot]
    if bar and view and bar.layer ~= view.layer then C.Layout.ApplyLayer(bar, view) end
end
local function SyncUnit(slot)
    PrepareLayer(slot)
    C.Icons.Sync(slot)
    C.Auras.Sync(slot)
end
local function StyleUnit(slot)
    PrepareLayer(slot)
    C.Icons.Style(slot)
    C.Auras.Restyle(slot)
end
-- Exact spell/item answers are shared by rebinds, show edges and the
-- usability broadcast in one synchronous entry pass. Never retain answers across
-- passes; range, target and show edges outside this pass still read fresh.
local usableSpells = { seen = {}, usable = {}, noPower = {} }
local usableItems = { seen = {}, usable = {}, noPower = {} }
local usableQueries = { spells = usableSpells, items = usableItems }
local GetItemCooldown, IsSecret = C_Item.GetItemCooldown, NS.IsSecret
-- Only an unmarked, hidden healthstone in a generic bag sweep can be idle.
-- Always check timing once after a stock change and keep every alert edge.
local function IdleStone(entry)
    if not entry.hideEmpty or entry.hidden ~= true or entry.cooling ~= false
        or C.state.preview or entry.equipSlot then return false end
    local icon, view, ov = entry.icon, C.views[entry.slot], entry.ov
    if not icon or not view or not ov or icon.sim ~= nil or icon.waking or icon.itemLock or icon.hideReady or icon.durationBar
        or icon.curveEntry ~= entry or icon.curveOv ~= ov or icon.curveGen ~= view.behaviorGen
        or view.readyVisual or icon.mainRule then return false end
    local item = entry.itemID or entry.id
    if C.Presets.STOCK[item] then return false end
    local revision = C.Time.EmptyStockRevision(item)
    if not revision then return false end
    if entry.emptyBagRevision ~= revision then
        entry.emptyBagRevision = revision
        return false
    end
    -- A use can start a cooldown before a count invalidation arrives.
    local start, length, enable = GetItemCooldown(item)
    return not IsSecret(start) and not IsSecret(length) and not IsSecret(enable)
        and length == 0 and enable ~= false and enable ~= 0
end

local function EntryUnit(entry, reason)
    if reason == "sweep" then
        -- Query timing inside the isolated entry job, just like a full read.
        if IdleStone(entry) then return end
        reason = "item"
    end
    if reason ~= "full" then
        if C.Time.Refresh(entry, reason, usableQueries) then C.Layout.Request(entry.slot) end
        return
    end
    C.Icons.Texture(entry)
    local changed, painted = C.Time.Refresh(entry, reason, usableQueries)
    if changed then C.Layout.Request(entry.slot) end
    if not painted then C.Effects.Update(entry, usableQueries) end
end
local function UsableUnit(batch)
    local list = batch or C.Index.usable
    -- A rebind may have seeded answers, and virtual buttons may still need them.
    local spells
    if list.directCount ~= #list or usableQueries.used or dirty.virtual then
        spells = usableSpells
        usableQueries.used = true
    else
        return C.Effects.DirectUsable(list)
    end
    local usable, preview = C.Effects.Usable, C.state.preview
    for i = 1, #list do
        local entry = list[i]
        if entry.hidden and not entry.resourceMode and not preview then
            entry.usablePending = true
        else
            usable(entry, entry.src == "i" and usableItems or spells, true)
        end
    end
end
-- "Show only when usable" (Index.gated): the same sweep, then the gate list,
-- asked from the same answers also while hidden. Bound in place of the
-- plain sweep only while the list holds entries (Flush.Gated, the event
-- registration), so the plain sweep costs what it did.
local function GatedUsableUnit(batch)
    UsableUnit(batch)
    if batch and batch == C.Index.tintUsable then return end
    local list, fx = C.Index.gated, C.Effects
    for i = 1, #list do fx.GateUsable(list[i], usableQueries) end
end
local usableUnit = UsableUnit
function Flush.Gated(on) usableUnit = on and GatedUsableUnit or UsableUnit end
local function EffectsUnit()
    C.Effects.CombatChanged()
    C.ActionGlows.Refresh()
end
local function KeybindsUnit() C.Keybinds.Rebuild() end
local function LayoutAllUnit()
    C.Layout.ApplyAll()
    -- A child can move even if its own pixel size rounded to the same value.
    -- Refresh host anchor snapshots only after the parent chain is laid out.
    local scale = C.views.ess and C.views.ess.scale
    if appliedScale and appliedScale ~= scale then C.AnchorChanged() end
    appliedScale = scale
end
local function LayoutUnit(slot) C.Layout.Apply(slot) end
local function VisibilityAllUnit() C.Visibility.ApplyAll() end
local function VisibilityUnit(slot) C.Visibility.Apply(slot) end
local function BehaviorUnit(slot)
    local plan = C.plans[slot]
    if plan and plan.kind == COOLDOWN then
        local list = plan.entries
        for i = 1, #list do marked[list[i]] = "full" end
    end
    C.Visibility.SyncVisual(slot, true)
end

------------------------------------------------------------------ flush steps, in dependency order
-- Catalog, resolve, routing index and event registration. Only the catalog
-- and index units read the lockdown, so only they ask for it (the combat
-- state cannot change inside one flush). In combat the catalog reads in
-- slices over consecutive frames, and such a frame runs nothing else of
-- this step: the resolve a pass asks for comes a frame later, so no frame
-- holds both. True when the rest waits. After DEFER such frames while the
-- rest has work, the catalog waits one frame instead: catalog events every
-- few frames cannot starve the resolve (it stages as usual).
local DEFER, deferred = 3, 0
local function CatalogStep()
    local fresh, locked = dirty.catalog == true, NS.IsCombatLocked()
    local waiting = locked and (dirty.resolve or dirty.index or dirty.events)
    if not waiting then
        deferred = 0
    elseif deferred >= DEFER then
        deferred = 0
        return false
    end
    dirty.catalog = false
    -- A catalog event stages a combat resolve again (its inputs may move).
    local stage = C.Resolve.stage
    if fresh then stage.stale = stage.on end
    Run(dirty, "catalog", true, CatalogUnit, locked, fresh)
    if waiting then deferred = deferred + 1 end
    return locked
end
Flush.DEFER = DEFER
local function FlushData()
    if dirty.catalog and CatalogStep() then return end
    if dirty.resolve then
        local fresh = dirty.resolve == true
        dirty.resolve = false
        Run(dirty, "resolve", true, ResolveUnit, NS.IsCombatLocked(), fresh)
    end
    if dirty.index then
        dirty.index, dirty.events = false, true
        Run(dirty, "index", true, IndexUnit, NS.IsCombatLocked())
    end
    if dirty.events then
        dirty.events = false
        Run(dirty, "events", true, EventsUnit)
    end
end

-- Structure (icons before aura overlays) or, without it, the look.
local function FlushStructure()
    local changed = false
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        if sync[slot] then
            changed = true
            sync[slot], style[slot], laid[slot] = nil, nil, true
            Run(sync, slot, true, SyncUnit, slot)
        elseif style[slot] then
            changed = true
            style[slot] = nil
            Run(style, slot, true, StyleUnit, slot)
        end
    end
    if changed and (C.ActionGlows.wanted or C.ActionUsableGlows.wanted) then S.Dispatch(C.ActionGlows.Refresh) end
    -- Plans and timer routes exist only after structure sync. Reconcile
    -- native summon sources here, including first enable and removing one.
    if changed then S.Dispatch(C.Native.Apply) end
end

-- Cooldown state of marked entries, usability of visible icons, effects.
local function FlushEntries(flags)
    if flags.cooldowns then
        flags.cooldowns = false
        Run(flags, "cooldowns", true, MarkPlans)
    end
    if next(behavior) then
        for slot in pairs(behavior) do
            behavior[slot] = nil
            Run(behavior, slot, true, BehaviorUnit, slot)
        end
    end
    -- A capped bag cooldown refresh (Events.lua OnBag) marks the item and
    -- equipment entries as Mark would: "item" never replaces a pending mark.
    if flags.bags then
        flags.bags = false
        for i = 1, #bagEntries do
            local entry = bagEntries[i]
            if marked[entry] == nil then
                marked[entry] = entry.empty and entry.src == "i" and "sweep" or "item"
            end
        end
    end
    if next(marked) then
        local timeQueries = Index.hasSharedTimeSpells and C.Time.BeginQueries()
        for entry, reason in pairs(marked) do
            marked[entry] = nil
            if entry.icon and entry.slot then Run(marked, entry, reason, EntryUnit, entry, reason) end
        end
        if timeQueries then C.Time.EndQueries() end
    end
    local batch = flags.usable
    if batch then
        flags.usable = false
        local full = batch == true or not Index.mixedUsable
        local list = full and Index.usable or batch
        if usableUnit == UsableUnit and not usableQueries.used and not flags.virtual and list.directCount == #list then
            Run(flags, "usable", true, Effects.DirectUsable, list)
        elseif full then Run(flags, "usable", true, usableUnit)
        else Run(flags, "usable", true, usableUnit, batch) end
    end
    if flags.virtual then
        flags.virtual = false
        Run(flags, "virtual", true, C.ActionUsableGlows.Virtual, usableSpells)
    end
    if usableQueries.used then
        usableQueries.used = false
        -- Run isolates raising units; Settle only re-marks them for a later
        -- pass. Cleanup therefore also runs after a failed rebind or sweep.
        if next(usableSpells.seen) ~= nil then
            wipe(usableSpells.seen)
            wipe(usableSpells.usable)
            wipe(usableSpells.noPower)
        end
        if next(usableItems.seen) ~= nil then
            wipe(usableItems.seen)
            wipe(usableItems.usable)
            wipe(usableItems.noPower)
        end
    end
    if flags.effects then
        flags.effects = false
        Run(flags, "effects", true, EffectsUnit)
    end
end

-- Keybind setting changes invalidate the mapping. Resolves wait for the
-- coalesced request. Aura sounds follow their entries.
local function FlushTextsAndSounds()
    if dirty.keybinds then
        dirty.keybinds, dirty.keysLater = false, false
        Run(dirty, "keybinds", true, KeybindsUnit)
    end
    if dirty.keysLater then
        dirty.keysLater = false
        Run(dirty, "keysLater", true, KeysLaterUnit)
    end
    if dirty.alerts then
        dirty.alerts = false
        Run(dirty, "alerts", true, AlertsUnit)
    end
end

-- Layout (all bars or the marked ones, then the layout's own requests),
-- then visibility.
local function FlushPlacement()
    if dirty.layout then
        dirty.layout = false
        wipe(laid)
        Run(dirty, "layout", true, LayoutAllUnit)
    else
        for i = 1, #SLOTS do
            local slot = SLOTS[i].key
            if laid[slot] then
                laid[slot] = nil
                Run(laid, slot, true, LayoutUnit, slot)
            end
        end
        C.Layout.Flush(Run)
    end
    if dirty.visibility then
        dirty.visibility = false
        wipe(visible)
        Run(dirty, "visibility", true, VisibilityAllUnit)
    else
        for slot in pairs(visible) do
            visible[slot] = nil
            Run(visible, slot, true, VisibilityUnit, slot)
        end
    end
    if C.Preview.mode then S.Dispatch(C.Preview.PaintLabels, true) end
end

-- The flush flag clears whatever raised, so the bars never freeze until a
-- reload. Raising units get their marks back at the end (Settle); after an
-- error only the next mark schedules a flush, so a unit that keeps raising
-- never repeats every frame.
-- The structure and placement steps run only while one of their own marks
-- is there: an empty table or a clear flag would make them a no-op walk of
-- every bar (2026-10-11 raid trace: 1,097 flushes, 4.0 and 3.3 us each).
-- The tables themselves are asked, so no mark from any writer (the units'
-- retry included) can be missed; the earlier steps run before each check.
FlushNow = function()
    if not M.active then
        scheduled = false
        ResetDirty()
        return
    end
    local flags = dirty
    if flags.catalog or flags.resolve or flags.index or flags.events then FlushData() end
    if next(sync) or next(style) then FlushStructure() end
    FlushEntries(flags)
    if flags.keybinds or flags.keysLater or flags.alerts then FlushTextsAndSounds() end
    local placement = flags.layout or flags.visibility or next(laid) or next(visible) or next(layoutRequests)
    if placement then FlushPlacement() end
    scheduled = false
    if Settle() then return end
    -- Without placement there was no callback after the empty check.
    -- Settle only re-marks work on its true branch, which returned above.
    if Pending(not placement) or (placement and next(layoutRequests)) then Schedule() end
end
-- An isolated trailing tick is already asynchronous. Share the normal
-- flush (including placement, retries and cleanup). Mixed usability
-- windows keep their shared next-frame query when both can be due.
function Flush.Trailing(field)
    if not M.active then return end
    dirty[field] = true
    if scheduled then return end
    scheduled = true
    FlushNow()
end
Flush.Now = FlushNow
