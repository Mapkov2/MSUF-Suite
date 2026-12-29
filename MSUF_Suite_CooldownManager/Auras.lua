local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Aura layer on Blizzard's AuraContainer: buff icon bars (kind 2), buff bar
-- bars (kind 3) and aura overlays on cooldown icons (kind 1). Blizzard
-- matches the auras and writes every secret value (icon, swipe, text,
-- stacks, bar) from its secure side, so no Lua runs per UNIT_AURA. This
-- file syncs each bar's containers (one container's record, groups, slots
-- and placement are AuraContainers.lua's):
--  * groups, slots and their sensors are created out of combat only;
--  * sealed buttons are restyled only while CanBeAccessedInContext() is
--    plainly true. While auras are secret the new look waits for them to
--    open; buttons that refuse while auras are plain get a new container;
--  * combat uses native container/slot switches: harmful target entries pause
--    on friendly targets, helpful own auras and icon overlays keep their bindings.
-- Per-spell stack choices ride on the same bindings, so no Lua ever reads
-- an application count: a shared count formatter colors the stack text
-- from N applications, and the stack glow is placed by an application bar
-- Blizzard fills (see NewStack). Countdown and stack text are bound only
-- while the entry shows them (per-spell choice, else the bar's switch);
-- Text on top orders their two frames. Glows are flipbooks, edges and alpha
-- loops styled by widget writes only. Sensors for master buffs and unknown
-- sound kits run on show or hide, never on a stack or duration update.
-- Known CDM kits use native aura sound registrations.
-- Everything inside a button (look, glows, text bindings, sensors) and the
-- placeholders on cells are in AuraButtons.lua.
local K = C.Const
local KIND = K.KIND
local YES = K.CHOICE.YES
local FAMILY = K.FAMILY
local DOWN, UP = K.GROW.DOWN, K.GROW.UP
local ALIGN = K.ALIGN
local Auras = { pending = {} }
C.Auras = Auras
local AuraButtons = C.AuraButtons
local Look, Hush, Quiet = AuraButtons.Look, AuraButtons.Hush, AuraButtons.Quiet
local Unholds, Placeholders = AuraButtons.Unholds, AuraButtons.Placeholders
-- One container's record, groups, slots and placement (AuraContainers.lua
-- loads first); the tables it shares with the bar sync come along.
local Containers = C.AuraContainers
local Ids, UnitOf, OnUnit, TargetRow = Containers.Ids, Containers.UnitOf, Containers.OnUnit, Containers.TargetRow
local FriendlyTarget, TargetIsPlayer = Containers.FriendlyTarget, Containers.TargetIsPlayer
local Apply, Build, Show, Bar = Containers.Apply, Containers.Build, Containers.Show, Containers.Bar
local Retire, Ensure, Place = Containers.Retire, Containers.Ensure, Containers.Place
local live, overIcon, unseen = Containers.live, Containers.overIcon, Containers.unseen
local list, where, geo, need = Containers.list, Containers.where, Containers.geo, Containers.need

local IsCombatLocked = NS.IsCombatLocked
local ceil, max = math.ceil, math.max
local pairs, next, type = pairs, next, type
local wipe = C.wipe
local EMPTY = C.EMPTY

local UNITS = { "player", "target" }
-- Flow per [vertical][grow]: flow anchor, horizontal and vertical direction
-- (AnchorUtil.FlowDirection), host point per align (center, start, end).
-- Lines always run in entry order; the block is aligned by its host point.
local function Host(center, start, last) return { [ALIGN.CENTER] = center, [ALIGN.START] = start, [ALIGN.END] = last } end
local FLOW = {
    [false] = {
        [DOWN] = { "TOPLEFT", 1, -1, Host("TOP", "TOPLEFT", "TOPRIGHT") },
        [UP] = { "BOTTOMLEFT", 1, 1, Host("BOTTOM", "BOTTOMLEFT", "BOTTOMRIGHT") },
    },
    [true] = {
        [DOWN] = { "TOPLEFT", 1, -1, Host("LEFT", "TOPLEFT", "BOTTOMLEFT") },
        [UP] = { "TOPRIGHT", -1, -1, Host("RIGHT", "TOPRIGHT", "BOTTOMRIGHT") },
    },
}

local meta = {}    -- per aura bar: role, fixed mode and look (placeholders)
local targets = {} -- live target containers, refreshed on retarget
local flushing = {}
local debounced = false
Auras.UnitOf, Auras.Ids, Auras.TargetRow = UnitOf, Ids, TargetRow


local function RefreshTargets()
    wipe(targets)
    for _, fams in pairs(live) do
        local rec = fams.aura.target
        if rec then targets[#targets + 1] = rec end
        rec = fams.over.target
        if rec then targets[#targets + 1] = rec end
    end
end

local function ReleaseFam(slot, fam)
    local byUnit = live[slot] and live[slot][fam]
    for unit in pairs(byUnit or EMPTY) do Retire(slot, fam, unit) end
end

-- Only permanent places can rule out a later overlay. In compact mode
-- Time and Effects can hide an icon without rebuilding its aura bindings.
local function ReservesIcon(entry, view)
    local ov = entry.ov or EMPTY
    if ov.reserve == 2 or entry.src == "p" then return true end
    if ov.reserve == 3 then return false end
    if view.cooldownFixed then return true end
    if view.hideOutOfStock and (entry.src == "i" or entry.spellCategory) or view.hideNoCharges and entry.charges then return false end
    if entry.hideEmpty or ov.usableOnly or ov.procOnly or ov.hideCooling or (ov.formRule or 0) > 0 then return false end
    local hide = ov.hideReady
    if hide == nil then hide = view.hideReady end
    return hide ~= true
end
Auras.ReservesIcon = ReservesIcon

-- Entries of one unit a container shows, in plan order, into list/where.
-- Register the whole resolved aura list. Only Blizzard knows which entries
-- are active, so an inactive entry must never displace a later one.
-- Overlays: the layout shows the first maxIcons visible icons, so an icon
-- behind maxIcons icons that never hide can never show and gets no slot;
-- every other overlay switches with its icon (Auras.OverlayShown).
local function Collect(plan, unit, over, view)
    local entries, n = plan.entries, 0
    local limit
    if over then
        limit = view.maxIcons
        if type(limit) ~= "number" or limit <= 0 then limit = nil end
    end
    local steady = 0
    for i = 1, #entries do
        local entry = entries[i]
        local ok
        if over then
            if entry.icon then
                if limit and steady >= limit then break end
                if limit and ReservesIcon(entry, view) then steady = steady + 1 end
                if entry.family == FAMILY.COOLDOWN and entry.hasAura and entry.src ~= "p" and OnUnit(entry, unit) then
                    local ov = entry.ov or EMPTY
                    -- An item's use buff (itemAura) shows like a spell's buff.
                    ok = ov.showAura
                    if ok == nil then ok = view.showAura == true or ov.itemAura == true end
                end
            end
        elseif entry.src ~= "p" and OnUnit(entry, unit) then
            ok = entry.family ~= FAMILY.COOLDOWN
        end
        if ok and Ids(entry) then
            n = n + 1
            list[n], where[n] = entry, i
        end
    end
    for i = #list, n + 1, -1 do list[i], where[i] = nil, nil end
    return n
end

------------------------------------------------------------------ sync
local function Debounced()
    debounced = false
    Auras.FlushPending()
end
local DEBOUNCE_WAKE = C.NewWake(Debounced)
-- Buttons that refuse a restyle while auras are plain get a new container,
-- batched so slider drags do not leak one per tick.
local function Debounce()
    if debounced then return end
    debounced = true
    C.Wake(DEBOUNCE_WAKE, .5)
end

-- What a bar's entries ask of its buttons (need, read by Ensure): countdown
-- regions (the bar shows the countdown or a spell asks for it), a glow while
-- active, a stack glow or icon swap (both on the stack bar), the pandemic
-- window (aura bars and overlays), a sensor for kit sounds (aura bars only),
-- Pixel or Autocast lines (a spell's own glow style).
local LINE_STYLES = K.LINE_STYLES
-- A master and one fallback are unambiguous. When their active glows
-- differ, prepare both buttons before Blizzard seals them. Larger groups
-- still let Blizzard choose the earliest expiry among the other buffs.
local function PairGlow(entry, view)
    if entry.mates[2] then return end
    local mate = entry.mates[1]
    local ownerOn = K.Pick(entry.ov or EMPTY, view, "auraGlow")
    if ownerOn == K.Pick(mate.ov or EMPTY, view, "auraGlow") then return end
    need.glow = true
    need.lit = need.lit or {}
    need.lit[entry] = ownerOn and entry or mate
end

local function Needs(entries, aura, view)
    if need.lit then wipe(need.lit) end
    need.glow, need.stack, need.swap, need.kit, need.pandemic, need.lines = false, false, false, false, false, false
    need.text = K.BarTime(view)
    if aura and view.auraReady then need.kit = true end
    need.timers = ""
    local isKit = C.Alerts.IsKit
    -- Border, fill or name (AuraLooks.lua): asked only while a choice of any
    -- specialization uses one (C.lookChoices, Settings.DecodeData).
    local looks = C.lookChoices
    need.looks, need.label = false, false
    for i = 1, #entries do
        local entry = entries[i]
        if entry.placeMaster then PairGlow(entry, view) end
        if aura and entry.timer and C.AuraTimers.Wants(entry, view) then need.timers = need.timers .. i .. ":" end
        local ov = entry.ov
        if ov and ov ~= EMPTY and entry.src ~= "p" then
            if aura and not need.kit and (isKit(ov.sound) or isKit(ov.lossSound)) then need.kit = true end
            -- Only a configured owner can lend its place. Sounds stay with the buff.
            if entry.placeStyle then ov = entry.placeStyle.ov or EMPTY end
            if ov.timeText == YES then need.text = true end
            local n = ov.stackGlow
            if type(n) == "number" and n >= 1 then need.stack = true end
            if not view.numbers and C.AuraGlows.Swaps(ov) then need.stack, need.swap = true, true end
            if ov.pandemic == true then need.pandemic = true end
            if LINE_STYLES[ov.glowStyle] then need.lines = true end
            -- A bar's own name needs its string (a region set: need.timers).
            if looks and (ov.activeBorder or ov.barColor or ov.barText) then
                need.looks = true
                if aura and ov.barText and ov.barText ~= "" then need.label = true end
            end
            if aura and ov.auraGlow == true then need.glow = true end
        end
    end
    if need.label then need.timers = need.timers .. "L" end
end

local function Run(slot, fam, unit, role, fixed, view, n, force, offset, split, identity)
    local rec = Ensure(slot, fam, unit, role, fixed, view, false, identity)
    if not rec then return end
    -- Filters, groups and new buttons change what shows: not aura events.
    Hush(rec)
    if not fixed then Place(rec, offset, split) end
    if Build(rec, view, n) then return rec end
    -- Sealed buttons refused the restyle; the structure is current. While
    -- auras are secret (M+ key, PvP match) the look waits for them to open
    -- (FlushPending): a new container per change would leak, since none is
    -- ever freed.
    local quiet = Quiet()
    if not (force and quiet) then
        Auras.pending[slot] = true
        if quiet then Debounce() end
        return rec
    end
    Retire(slot, fam, identity or unit)
    rec = Ensure(slot, fam, unit, role, fixed, view, true, identity)
    if not rec then return end
    if not fixed then Place(rec, offset, split) end
    Build(rec, view, n)
    return rec
end

local function SyncAura(slot, view, plan, force)
    local role = plan.kind == KIND.AURA_BAR and "bar" or "icon"
    local barMeta = meta[slot]
    if not barMeta then
        barMeta = { lk = {} }
        meta[slot] = barMeta
    end
    barMeta.role = role
    barMeta.look = Look(barMeta, view)
    local entries = plan.entries
    local layout = C.Layout
    local players = layout.AuraParts(entries)
    local fixed, _, split = layout.FixedAuras(view, entries, players)
    barMeta.fixed, barMeta.split = fixed == true, split == true
    if plan.hasTimers or C.AuraTimers.slots[slot] then C.AuraTimers.Sync(slot, view, plan, barMeta.fixed) end
    Needs(entries, true, view)
    local bar = Bar(slot)
    if not bar then return end
    local w, h, sp, per, vertical, grow, align = layout.Metrics(view)
    vertical = vertical == true
    local flow = FLOW[vertical][grow == UP and UP or DOWN]
    geo.w, geo.h, geo.gp, geo.gc = w, h, max(0, sp), sp
    geo.axis = vertical and 1 or 0
    geo.flow, geo.point = flow, flow[4][align] or flow[4][ALIGN.CENTER]
    local primary, cross = w, h
    if vertical then primary, cross = h, w end
    geo.line = per * primary + (per - 1) * geo.gp + .01
    geo.vertical = vertical
    local dir
    if vertical then
        dir = grow == UP and -1 or 1
    else
        dir = grow == UP and 1 or -1
    end
    geo.step = (cross + sp) * dir
    geo.host = bar.auraHost or bar.frame
    local lines = ceil(players / per)
    for u = 1, 2 do
        local unit = UNITS[u]
        local n = Collect(plan, unit, false, view)
        if n == 0 then
            Retire(slot, "aura", unit)
        else
            local side = barMeta.split and (u == 1 and "lead" or "tail") or nil
            Run(slot, "aura", unit, role, barMeta.fixed, view, n, force, (u == 2 and not side) and lines or 0, side)
        end
    end
    if plan.hasRecipients or C.AuraRecipients.slots[slot] then
        C.AuraRecipients.Sync(slot, "aura", view, plan, force, Run, Needs)
    end
    Placeholders(slot, view, plan, barMeta, Containers.preview == true)
end

-- Structure changes only out of combat and, on Forever, while no gamepad
-- panel would walk the new buttons (AuraButtons.Blocked): otherwise the bar
-- is marked pending for FlushPending and the sync stops.
local function Deferred(slot)
    if IsCombatLocked() or AuraButtons.Blocked() then
        Auras.pending[slot] = true
        return true
    end
    Auras.pending[slot] = nil
    return false
end

-- Structural sync of one bar (aura bars and cooldown overlays alike). Out
-- of combat only; in combat the bar is marked pending for FlushPending.
function Auras.Sync(slot, force)
    local view, plan = C.views[slot], C.plans[slot]
    if not (view and plan and view.on) then
        Auras.Release(slot)
        return
    end
    if plan.kind == KIND.COOLDOWN then
        C.AuraTimers.Release(slot)
        if live[slot] then ReleaseFam(slot, "aura") end
        Unholds(slot)
        return Auras.SyncOverlays(slot, force)
    end
    if Deferred(slot) then return end
    if live[slot] then ReleaseFam(slot, "over") end
    SyncAura(slot, view, plan, force)
    RefreshTargets()
end

-- Aura overlays on a cooldown bar: one slot per icon whose spell has an
-- aura, anchored to that icon. Needs the bar's icons (C.Icons.Sync) first.
function Auras.SyncOverlays(slot, force)
    local view, plan = C.views[slot], C.plans[slot]
    if not (view and plan and view.on and plan.kind == KIND.COOLDOWN and not view.cooldownDuration and not view.numbers) then
        if live[slot] then
            ReleaseFam(slot, "over")
            RefreshTargets()
        end
        return
    end
    if Deferred(slot) then return end
    Needs(plan.entries, false, view)
    for u = 1, 2 do
        local unit = UNITS[u]
        local n = Collect(plan, unit, true, view)
        if n == 0 then
            Retire(slot, "over", unit)
        else
            Run(slot, "over", unit, "over", true, view, n, force, 0)
        end
    end
    if plan.hasRecipients or C.AuraRecipients.slots[slot] then
        C.AuraRecipients.Sync(slot, "over", view, plan, force, Run, Needs)
    end
    RefreshTargets()
end

-- Style changes use the same diffing: unchanged structure makes no calls.
function Auras.Restyle(slot) return Auras.Sync(slot) end

function Auras.Release(slot)
    C.AuraTimers.Release(slot)
    if live[slot] then
        ReleaseFam(slot, "aura")
        ReleaseFam(slot, "over")
    end
    Unholds(slot)
    Auras.pending[slot] = nil
    RefreshTargets()
end

-- Module off. Gates parked by an earlier release in combat go too: the
-- module may be switched off after combat but before its own
-- PLAYER_REGEN_ENABLED ran (a profile change queued in combat).
function Auras.ReleaseAll()
    C.AuraTimers.ReleaseAll()
    for slot in pairs(live) do Auras.Release(slot) end
    for slot in pairs(meta) do Unholds(slot) end
    for slot in pairs(Auras.pending) do Auras.pending[slot] = nil end
    C.AuraGlows.FlushGates()
end

-- Target containers pause while the target is friendly (FriendlyTarget).
-- SetEnabled is container-level (legal in combat), refreshes the container
-- when it turns on and makes no call while the state holds.
local function TargetEnabled(rec, friendly, same)
    if rec.friendly ~= friendly or rec.sameAsPlayer ~= same then
        rec.friendly, rec.sameAsPlayer = friendly, same
        for k = 1, #rec.keys do Apply(rec, k) end
    end
    return not friendly or rec.helpfulTarget == true
end
local function React()
    local friendly = FriendlyTarget()
    local same = TargetIsPlayer()
    for i = 1, #targets do
        local rec = targets[i]
        local enabled = TargetEnabled(rec, friendly, same)
        if rec.enabled ~= enabled then
            rec.enabled = enabled
            Hush(rec)
            if rec.hasMaster then Containers.EnableMasters(rec, enabled) end
            rec.frame:SetEnabled(enabled)
        end
    end
end
-- Same-token retarget fires no UNIT_AURA: each target container is told at
-- once. A container turning on reparses inside SetEnabled; a running one
-- is marked dirty by UpdateAllAuras and parses once when it next draws, so
-- several target events in one frame still cost one parse. The pause
-- starts at once, so a friendly target is never parsed. The new target's
-- auras are no gains or losses: kit sensors stay silent.
function Auras.TargetChanged()
    if targets[1] == nil then return end
    local friendly = FriendlyTarget()
    local same = TargetIsPlayer()
    for i = 1, #targets do
        local rec = targets[i]
        local enabled = TargetEnabled(rec, friendly, same)
        Hush(rec)
        if rec.enabled ~= enabled then
            rec.enabled = enabled
            if rec.hasMaster then Containers.EnableMasters(rec, enabled) end
            rec.frame:SetEnabled(enabled)
        elseif enabled then
            if rec.hasMaster then rec.masterFrame:UpdateAllAuras() end
            rec.frame:UpdateAllAuras()
            -- Fixed slot buttons stay shown across a retarget (aura groups
            -- release and show theirs again), so the stack colour and stack
            -- glow containers inside them are told as well.
            if rec.fixed and (rec.color or rec.stackExtra) then C.StackColors.Retarget(rec) end
        end
    end
end
-- UNIT_FACTION for the target (a duel starts, a charm ends): work only when
-- its disposition changed.
function Auras.TargetReaction()
    if targets[1] ~= nil then React() end
end

-- An overlay slot follows its cooldown icon's position (SetAllPoints) but
-- is the container's child, so not its visibility. The layout calls this
-- on every change of an icon's shown state, the icon pool before it pools
-- an icon (icon given; its entry may be gone). The slot shows only while
-- its icon shows and still carries the entry the slot was built for.
-- Container-level calls only, legal in combat; unchanged state makes none;
-- an icon without an overlay costs two lookups.
function Auras.OverlayShown(entry, on, icon)
    icon = icon or (entry and entry.icon)
    local slot = icon and overIcon[icon]
    local fams = slot and live[slot]
    if not fams then return end
    local byUnit = fams.over
    for _, rec in pairs(byUnit) do
        local k = rec.byAnchor[icon]
        if k then
            local shut = icon.black == true or not (on == true and entry ~= nil and rec.entry[k] == entry)
            if rec.shut[k] ~= shut then
                rec.shut[k] = shut
                Apply(rec, k)
                C.AuraRecipients.Visibility(rec)
            end
        end
    end
end

-- Visibility, on every edge of a bar's hidden state (its rule hides it or
-- its opacity is 0): the bar's containers hide with it, so invisible
-- buttons take no mouse or tooltip and no aura work runs; shown again, a
-- container reparses at once (OnShow). Legal in combat.
function Auras.SetBarMouse(slot, on)
    C.AuraTimers.SetBarMouse(slot, on)
    local hidden = on ~= true or nil
    if unseen[slot] == hidden then return end
    unseen[slot] = hidden
    C.MissingGlowGate()
    local fams = live[slot]
    if not fams then return end
    for _, rec in pairs(fams.aura) do Show(rec) end
    for _, rec in pairs(fams.over) do Show(rec) end
    C.AuraRecipients.Watch()
end

-- PLAYER_REGEN_ENABLED, ADDON_RESTRICTION_STATE_CHANGED while something is
-- pending, and the sealed-button debounce: runs every sync that combat or
-- sealed buttons held back, then pending aura sounds.
function Auras.FlushPending()
    C.AuraGlows.FlushGates()
    if IsCombatLocked() then return end
    C.AuraButtons.AdoptWoken()
    local n = 0
    for slot in pairs(Auras.pending) do
        n = n + 1
        flushing[n] = slot
    end
    for i = 1, n do
        local slot = flushing[i]
        flushing[i] = nil
        Auras.pending[slot] = nil
        Auras.Sync(slot, true)
    end
    local alerts = C.Alerts
    if alerts.pending then alerts.SyncAuraSounds(true) end
end

-- Edit Mode / options preview: every aura-bar entry shows its sample icon
-- on its cell; compact containers step aside so nothing is drawn twice.
function Auras.SetPreview(on)
    C.AuraTimers.SetPreview()
    on = on == true
    if Containers.preview == on then return end
    Containers.preview = on
    for _, fams in pairs(live) do
        for _, rec in pairs(fams.aura) do Show(rec) end
    end
    for slot, barMeta in pairs(meta) do
        local view, plan = C.views[slot], C.plans[slot]
        if view and plan and view.on and plan.kind ~= KIND.COOLDOWN then
            Placeholders(slot, view, plan, barMeta, on)
        else
            Unholds(slot)
        end
    end
    C.AuraRecipients.Watch()
end
