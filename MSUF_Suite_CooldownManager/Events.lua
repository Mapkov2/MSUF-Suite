local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Cooldown events read isOnGCD during dispatch. Other consumers share Flush.lua
-- and check secret payloads with the client's issecretvalue directly.
local M = C.M
local SLOTS = NS.CDM.SLOTS
local Public = S.Public
local issecret = _G.issecretvalue
local EMPTY = C.EMPTY
local pairs, type, next = pairs, type, next
local K = C.Const
local GCD, GCD_SPELL = K.GCD_CATEGORY, K.GCD_SPELL
local TRINKET1, TRINKET2 = K.TRINKET1, K.TRINKET2
local KIND, AURA_KINDS = K.KIND, K.AURA_KINDS
local QUIET = 2   -- seconds without sounds after loading screens and activation
local Flush, Settings = C.Flush, C.Settings
local dirty, sync, style = Flush.dirty, Flush.sync, Flush.style
local Mark, Schedule = Flush.Mark, Flush.Schedule
local CaptureWhenReady, CaptureAfterCombat = Settings.CaptureWhenReady, Settings.CaptureAfterCombat
local Events = {}
C.Events = Events
-- Every layer the hot handlers call loads before this file, so its
-- functions are resolved once here: an event costs no module lookup.
-- Index.Rebuild wipes the routing arrays in place, never replaces them.
local Index, Effects = C.Index, C.Effects
local resolveStage = C.Resolve.stage
local Refresh, BagsChanged, Request = C.Time.Refresh, C.Time.BagsChanged, C.Layout.Request
local ForSpell, ForBase, AddSpell = Index.ForSpell, Index.ForBase, Index.AddSpell
local Proc, Range, ReadRange, Assist = Effects.Proc, Effects.Range, Effects.ReadRange, Effects.Assist
local Alerts = C.Alerts
local UsableShown = Effects.UsableShown
local cooldownEntries, usableEntries = Index.cooldown, Index.usable
local bagEntries, itemEntries, rangedEntries = Index.bags, Index.items, Index.ranged
local AuraTimers = C.AuraTimers

-- staleRoutes: an override arrived in combat and was routed without a
-- rebuild; seedLater: category entries wait for combat to end;
-- learnedProbe: a spellbook change in combat waits for the catalog unit.
local staleRoutes, seedLater, learnedProbe = false, false, false
local events = {}
-- SPELL_UPDATE_USABLE carries no spell ID. Keep the 100 ms response for
-- resource feedback separate from ordinary tinting (200 ms, 500 ms in
-- combat per the 2026-11-11 raid measurement). Windows are event-driven.
local USABLE_INTERVAL, USABLE_COMBAT_INTERVAL = .2, .5
local primary, tint = { deadline = 0 }, { deadline = 0 }
local waiting = false
-- BAG_UPDATE_COOLDOWN has no payload either and arrived 19 times a second
-- in combat (2026-10-11 raid trace: 1,701 events, 1,523 item reads, 0.30
-- ms/s). The same leading edge and trailing refresh, at most ten item
-- refreshes per second; bag contents (BAG_UPDATE_DELAYED) stay immediate.
local ITEM_INTERVAL = .1
local bagNext, bagArmed = 0, false

-- Loading screens and activation: combat state is read fresh and sounds
-- stay quiet for a moment.
local function EnterWorld()
    local state = C.state
    state.inCombat = NS.IsCombatLocked()
    state.soundQuietUntil = GetTime() + QUIET
end
Events.EnterWorld = EnterWorld

------------------------------------------------------------------ spec
local specName, specIcon
local function UpdateSpec()
    local id, name, icon
    local index = C_SpecializationInfo.GetSpecialization()
    if Public(index) and type(index) == "number" and index > 0 then
        local sid, sname, _, sicon = C_SpecializationInfo.GetSpecializationInfo(index)
        if Public(sid) and type(sid) == "number" and sid > 0 then
            id = sid
            name = Public(sname) and type(sname) == "string" and sname or nil
            icon = Public(sicon) and sicon or nil
        end
    end
    specName, specIcon = name, icon
    local state, tag, key = C.state, C.Catalog.SpecTag(), NS.CDM.PlayerSpecKey(id, C.state.specID)
    if state.specID == key and state.specTag == tag then return false end
    state.specID, state.specTag = key, tag
    return true
end
Events.UpdateSpec = UpdateSpec

-- The options page asks several times per repaint: the client is read at
-- most once per frame (catalog events keep the state current while the
-- module runs).
local specFrame
function S.CooldownManagerSpec()
    local now = GetTime()
    if specFrame ~= now then
        specFrame = now
        if UpdateSpec() and M.active then
            dirty.catalog, dirty.resolve = true, true
            Schedule()
        end
    end
    return C.state.specID, specName, specIcon
end

------------------------------------------------------------------ hot event handlers
local curRangeSpell, curRange
local function EachCooldown(fn)
    for i = 1, #cooldownEntries do fn(cooldownEntries[i]) end
end
local Scrub = scrubsecretvalues
local bySpell, state = Index.bySpell, C.state
local liveReads, sharedReads = C.Time.LiveReads, C.Time.NewReads()
local sharing, stamp = false, 0

-- A global notification already has a unique list. A named update can
-- also arrive inside another update, so stamp even its single recipient.
local function RefreshAll(reads)
    local list = cooldownEntries
    for i = 1, #list do
        local entry = list[i]
        if Refresh(entry, "cooldown", nil, reads) then Request(entry.slot) end
    end
end
local function RefreshMerged(reads, list, mark)
    for i = 1, #list do
        local entry = list[i]
        -- A nested route may already have painted a newer event.
        if (entry.cdStamp or 0) < mark and entry.icon then
            entry.cdStamp = mark
            if Refresh(entry, "cooldown", nil, reads) then Request(entry.slot) end
        end
    end
end
local function RefreshRoutes(reads, spells, bases, categories, gcd, items, peers)
    stamp = stamp + 1
    local mark = stamp
    if Alerts.kept then Alerts.Own(spells, bases) end
    if spells then RefreshMerged(reads, spells, mark) end
    if bases then RefreshMerged(reads, bases, mark) end
    if peers then Alerts.Follow(RefreshMerged, reads, peers, mark) end
    if categories then RefreshMerged(reads, categories, mark) end
    if gcd then RefreshMerged(reads, gcd, mark) end
    if items then RefreshMerged(reads, items, mark) end
end
local function Shared(spells, bases, categories, gcd)
    if spells and #spells > 1 or bases and #bases > 1 or spells and bases and spells[1] ~= bases[1] then return true end
    if gcd and Index.hasSharedGCDSpells then return true end
    local first = spells or bases
    return categories and (#categories > 1 or first and categories[1] ~= first[1])
end

-- A nested event invalidates only this snapshot. Always release it after dispatch.
local function WithSharing(refresh, ...)
    sharing = true
    S.Dispatch(refresh, sharedReads, ...)
    sharedReads.clear()
    sharing = false
end

local function OnCooldown(_, _, spellID, ...)
    local baseSpellID, category, recovery, itemID = ...
    if sharing then sharedReads.invalidated = true end
    if AuraTimers.hasManual then
        AuraTimers.Cooldown(spellID, baseSpellID)
        if not cooldownEntries[1] and not state.assistIcon then return end
    end
    -- A hidden spell means all cooldowns. Keep public category and item IDs.
    if Scrub then
        spellID, baseSpellID, category, recovery, itemID = Scrub(spellID, baseSpellID, category, recovery, itemID)
    else
        if issecret(spellID) then spellID = nil end
        -- A spell-only event has no optional values to inspect. Count arguments
        -- rather than testing potentially restricted values for presence.
        if select("#", ...) > 0 then
            if issecret(itemID) then itemID = nil end
            if issecret(category) then category = nil end
            if issecret(baseSpellID) then baseSpellID = nil end
            if issecret(recovery) then recovery = nil end
        end
    end
    if state.assistIcon then
        if spellID == nil or spellID == GCD_SPELL or recovery == GCD then Effects.RecommendationGCD() end
        if not cooldownEntries[1] then return end
    end
    local merged, categories, items, bases, gcd, peers = Alerts.kept -- A sound kept back can be this spell's.
    if itemID then
        items = Index.byItem[itemID]
        if category and category ~= 0 then categories = Index.byCategory[category] end
        merged = items or categories or merged
        for i = 1, #(categories or EMPTY) do
            categories[i].catSpell, categories[i].catItem = baseSpellID or spellID, itemID
        end
    -- Other spells can share the category (a Shaman's shocks), and no event names them.
    elseif category and category ~= 0 then peers, merged = Index.spells, true end
    if spellID == nil then
        if not Index.hasSharedTimeSpells or sharing then return RefreshAll(liveReads) end
        return WithSharing(RefreshAll)
    end
    local spells = bySpell[spellID]
    if baseSpellID and baseSpellID ~= spellID then bases = bySpell[baseSpellID] end
    if recovery == GCD and Index.gcd[1] then gcd, merged = Index.gcd, true end
    if bases or merged then
        if not Index.hasSharedTimeSpells or sharing or not Shared(spells, bases, categories or peers, gcd) then
            return RefreshRoutes(liveReads, spells, bases, categories, gcd, items, peers)
        end
        return WithSharing(RefreshRoutes, spells, bases, categories, gcd, items, peers)
    end
    if not spells then return end
    local entry, mark = spells[1], stamp + 1
    stamp = mark
    if not spells[2] then
        entry.cdStamp = mark
        if Refresh(entry, "cooldown", nil, liveReads) then Request(entry.slot) end
    elseif not Index.hasSharedTimeSpells or sharing then
        RefreshMerged(liveReads, spells, mark)
    else
        WithSharing(RefreshMerged, spells, mark)
    end
end

local countedSet = Index.countedSet
local function MarkCount(entry)
    if countedSet[entry] then
        Mark(entry, "count")
    end
end
local function MarkItem(entry) Mark(entry, "item") end
-- SPELL_UPDATE_USES: the count alone (Time "count"), for entries that show
-- counts; the cooldown stays with SPELL_UPDATE_COOLDOWN.
local function OnUses(_, _, spellID, baseSpellID) ForSpell(spellID, baseSpellID, MarkCount) end
-- Item cooldowns: items and equipment slots only (the flush marks them,
-- dirty.bags). Potion and healthstone entries follow their category payload
-- in SPELL_UPDATE_COOLDOWN. The first event refreshes next frame; later
-- ones within ITEM_INTERVAL share one trailing refresh, which reads the
-- final state. Like the usable window, a disable leaves the callback to
-- find the module inactive.
local function BagWindowDone()
    bagArmed = false
    if not M.active then return end
    bagNext = GetTime() + ITEM_INTERVAL
    dirty.bags = true
    Schedule()
end
local BAG_WAKE = C.NewWake(BagWindowDone)
local function OnBag()
    if dirty.bags or bagArmed then return end
    local now = GetTime()
    if now >= bagNext then
        bagNext = now + ITEM_INTERVAL
        dirty.bags = true
        Schedule()
    else
        bagArmed = true
        C.Wake(BAG_WAKE, bagNext - now)
    end
end
-- Bag contents changed: potion counts are recounted once, then every item
-- and category entry refreshes.
local function OnBagContents()
    BagsChanged()
    for i = 1, #itemEntries do MarkItem(itemEntries[i]) end
end
-- One prebuilt trailing wake per window. If both groups are due in the
-- same frame, true selects one full pass with shared spell/item answers.
local function Due(window, now)
    window.armed, waiting = false, false
    if not M.active or window == tint and not Index.mixedUsable then return end
    local batch, interval = true, Index.usableInterval
    if Index.mixedUsable then
        batch = window == tint and Index.tintUsable or Index.fastUsable
        if window == tint then interval = USABLE_INTERVAL end
    end
    if interval == USABLE_INTERVAL and C.state.inCombat and (window == tint or #Index.gated == 0) then
        interval = USABLE_COMBAT_INTERVAL
    end
    window.deadline = now + interval
    dirty.usable = dirty.usable and true or batch
    Schedule()
end
primary.wake = C.NewWake(function() Due(primary, GetTime()) end)
tint.wake = C.NewWake(function() Due(tint, GetTime()) end)

local function QueueWindow(window, list, gated)
    if window.armed or dirty.usable == true or dirty.usable == list then return end
    if not gated then
        local i = 1
        while i <= #list and not UsableShown(list[i]) do i = i + 1 end
        if i > #list then return end
    end
    local now = GetTime()
    if now >= window.deadline then return Due(window, now) end
    window.armed = true
    C.Wake(window.wake, window.deadline - now)
end
-- An event storm usually arrives while both trailing wakes are pending.
-- Skip even the list checks until one of them fires.
local function OnUsable()
    if waiting then return end
    if Index.mixedUsable then
        QueueWindow(primary, Index.fastUsable, #Index.gated > 0)
        QueueWindow(tint, Index.tintUsable)
        waiting = primary.armed and tint.armed
    else
        QueueWindow(primary, usableEntries, #Index.gated > 0)
        waiting = primary.armed
    end
end

-- PLAYER_TOTEM_UPDATE: one handler for both consumers, registered while
-- either has work. Totem slot entries of that slot refresh at once (rare
-- event: a cast, a totem destroyed or replaced); summon timers on buff bars
-- (AuraTimers) follow the same payload.
local totemTimers = false
local function RefreshTotem(entry)
    if not entry.icon then return end
    if Refresh(entry, "totem") then Request(entry.slot) end
    -- A replacement clock can arrive after the slot event. Retry once on
    -- the normal flush; a still-empty slot then sleeps until the next event.
    if not entry.icon.cdReal then Mark(entry, "full") end
end
local function OnTotem(_, event, slot)
    if totemTimers then AuraTimers.Totem(nil, event, slot) end
    Index.ForTotem(slot, RefreshTotem)
end
-- Slot data can change across a loading screen or restriction transition
-- without a cast. Coalesce those updates in the next normal refresh.
local function MarkTotems()
    local totems = Index.totems
    for i = 1, #totems do
        if totems[i].icon then Mark(totems[i], "full") end
    end
end

-- SPELL_UPDATE_ICON names the base spell (nil = all).
local function Retexture(entry)
    local catalog, tex = C.Catalog, nil
    if entry.src == "b" then
        local rec = catalog.records[entry.id]
        tex = rec and catalog.RecordTexture(rec)
    elseif entry.src == "s" then
        tex = catalog.SpellTexture(entry.base)
    end
    if tex and tex ~= entry.texture then
        entry.texture = tex
        C.state.entryGen = (C.state.entryGen or 0) + 1
        C.Icons.Texture(entry)
    end
end
local function OnIcon(_, _, spellID)
    -- A staged combat resolve may hold keys new to it with the old texture:
    -- any icon update fills it again (ResolveStages.lua).
    resolveStage.stale = resolveStage.on
    if issecret(spellID) or spellID == nil then EachCooldown(Retexture)
    else ForSpell(spellID, nil, Retexture) end
    if next(Index.overrideSounds) then Alerts.OverrideIcon(spellID) end
end

local procPlayed
local function ProcOn(entry)
    local was = entry.procOn
    Proc(entry, true)
    if not was and not procPlayed and entry.ov.procSound then procPlayed = Alerts.Proc(entry) end
end
local function ProcOff(entry) Proc(entry, false) end
local function OnGlowShow(_, _, spellID)
    procPlayed = false
    ForSpell(spellID, nil, ProcOn)
end
local function OnGlowHide(_, _, spellID) ForSpell(spellID, nil, ProcOff) end

-- Only the entry holding the check for this spell follows its update.
local function RangeEntry(entry)
    if entry.rangeSpell == curRangeSpell then Range(entry, curRange) end
end
local function OnRange(_, _, spell, inRange, checksRange)
    if issecret(spell) or spell == nil then return end
    curRangeSpell, curRange = spell, nil
    if not (issecret(checksRange) or issecret(inRange)) and checksRange then curRange = inRange end
    ForSpell(spell, nil, RangeEntry)
end

local function OnTarget()
    if C.state.assistIcon and C.state.assistIconVis == K.VIS.COMBAT_OR_TARGET then C.Effects.RecommendationVisibility() end
    for i = 1, #rangedEntries do ReadRange(rangedEntries[i]) end
    C.Auras.TargetChanged()
    C.AuraButtons.TargetMissingChanged()
    if C.ActionGlows.targetWanted then C.ActionGlows.TargetChanged() end
end
-- The target's disposition can flip without a retarget (a duel, a charm):
-- target aura containers pause while it is friendly. Death only affects
-- a missing-DoT stand-in. Other units: one compare.
local function OnTargetUnitChanged(_, event, unit)
    if not issecret(unit) and unit == "target" then
        if event == "UNIT_FACTION" then C.Auras.TargetReaction() end
        C.AuraButtons.TargetMissingChanged()
    end
end
-- A restriction ended (M+ key, PvP match, encounter): aura restyles that
-- sealed buttons held back run next frame, not at the next combat end.
-- Registered only while aura containers or overlays exist.
local RESTRICTION_OFF = Enum.AddOnRestrictionState.Inactive
local function OnRestriction(_, _, _, state)
    C.DisplayRules.Restrictions()
    if Public(state) and state == RESTRICTION_OFF then
        if next(C.Auras.pending) or C.Alerts.pending or C.AuraGlows.HasParkedGates() then
            C_Timer.After(0, C.Auras.FlushPending)
        end
        if C.ActionGlows.pending then C_Timer.After(0, C.ActionGlows.Refresh) end
    end
end
local function OnTotemRestriction(...)
    MarkTotems()
    OnRestriction(...)
end

-- The override changes spell, texture and routing of entries with that
-- base. Both lookups are by base spell: a base nothing tracks costs two
-- reads. The new ID is routed at once; the full index rebuild waits for
-- the end of combat.
local function Overridden(entry)
    if entry.src ~= "b" and entry.src ~= "s" then return end
    Flush.MarkChanged(entry, true)
    if entry.auraIDs and entry.slot then
        sync[entry.slot] = true
        dirty.alerts, dirty.events = true, true
    end
    Index.OverrideResources(entry)
    AddSpell(entry, entry.override)
end
local function OnOverride(_, _, base, override)
    if issecret(override) then return end -- an unreadable ID is not a removal
    local changed = C.Catalog.OnOverride(base, override)
    if next(Index.overrideSounds) then Alerts.Override(base, override) end
    if not changed then return end
    if ForBase(base, Overridden) == 0 then return end
    if C.state.inCombat then
        staleRoutes = true
    else
        dirty.index = true
    end
    Schedule()
end

------------------------------------------------------------------ cold event handlers
local RESOLVING = { SPELLS_CHANGED = true, TRAIT_CONFIG_UPDATED = true,
    ACTIVE_PLAYER_SPECIALIZATION_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true, ACTIVE_COMBAT_CONFIG_CHANGED = true }
local function OnCatalog(_, event)
    dirty.catalog = true
    -- Learned state of custom spells and per-spec lists follow these. In
    -- combat the catalog unit decides whether to build (learnedProbe).
    if RESOLVING[event] then
        if C.Resolve.SpellsChanged() then
            learnedProbe = true
        else
            dirty.resolve = true
        end
    end
    Schedule()
end
-- Native data can settle after the first world-entry snapshot without a
-- saved-layout change (notably equipped item readiness). Use the same
-- notification as Blizzard's viewers, then let the catalog detect changes.
Events.OnDataChanged = OnCatalog
-- Blizzard's layout callbacks carry no payload here and also fire for its
-- own in-memory merges: rebuild only when the saved layout string moved.
function Events.OnLayoutChanged()
    if C.Catalog.LayoutStale() then
        dirty.catalog = true
        Schedule()
    end
end
-- Trinket slots and slots an entry or bar lists; other gear changes cost a lookup.
local function OnEquipment(_, _, slot)
    if Public(slot) and slot ~= nil and slot ~= TRINKET1 and slot ~= TRINKET2 and not Index.byEquip[slot] then
        local home = C.Resolve.slotHome[slot]
        if not (home and C.views[home] and C.views[home].on) then return end
    end
    dirty.catalog, dirty.resolve = true, true
    Schedule()
end
local function OnBindings()
    C.Keybinds.Request(true)
    C.ActionGlows.RouteChanged()
end
Events.OnBindings = OnBindings
-- The suite action bars started, stopped or changed their form pages: the
-- key texts they answered are stale, and their glows may start or stop.
function Events.OnActionBars()
    C.Keybinds.Request(true)
    C.ActionGlows.RouteChanged(true)
end
local function OnActionPage()
    if C.DisplayRules.hasForms then C.DisplayRules.Forms() end
    if C.state.keybindStable == false then C.Keybinds.Request(true) end
    C.ActionGlows.RouteChanged()
end
Events.OnActionPage = OnActionPage

local function AlertsWanted()
    local list = Index.aura
    for i = 1, #list do
        local ov = list[i].ov
        if ov and ov ~= EMPTY and ((ov.sound and ov.sound ~= "") or (ov.lossSound and ov.lossSound ~= "")) then return true end
    end
    return (C.Alerts.Registrations()) > 0
end

-- Loading screens: a short silence, then a rebuild that passes on what
-- changed; visibility sources re-read their state (a transition during the
-- loading screen may have had no event).
local function OnWorld()
    EnterWorld()
    MarkTotems()
    if AlertsWanted() then C.Alerts.SyncAuraSounds() end
    C.Resolve.SpellsChanged()
    dirty.catalog, dirty.resolve, dirty.visibility = true, true, true
    Schedule()
end

-- The pixel grid moved: every look and position, aura container flow too.
local function OnScale()
    C.Layout.InvalidateScale()
    for i = 1, #SLOTS do
        local slot = SLOTS[i].key
        local view = C.views[slot]
        if view then
            view.styleGen, view.layoutGen = view.styleGen + 1, view.layoutGen + 1
            style[slot] = true
            if AURA_KINDS[view.kind] then sync[slot] = true end
        end
    end
    dirty.layout = true
    Schedule()
end
------------------------------------------------------------------ assisted combat
-- With Blizzard's highlight on, its own change callback feeds us; otherwise
-- a 0.2 s poll runs in combat only.
local assistMode, assistTicker
local function Suggested(spell)
    if Public(spell) and type(spell) == "number" then return spell end
end
local function OnHighlight()
    if assistMode ~= "callback" then return end
    Assist(Suggested(AssistedCombatManager.lastNextCastSpellID))
end
local function Poll()
    Assist(Suggested(C_AssistedCombat.GetNextCastSpell(true)))
end
local function StopPoll()
    if assistTicker then
        assistTicker:Cancel()
        assistTicker = nil
    end
end
local function StartPoll()
    if assistTicker or assistMode ~= "poll" or not C.state.inCombat then return end
    assistTicker = C_Timer.NewTicker(.2, Poll)
    Poll()
end
-- Blizzard's highlight callback source is AssistedCombatManager. Forever
-- loads it too (its Blizzard_ActionBar.toc:21 lists the file for the mainline
-- game type, which includes Forever's camelot), but the Suite keeps the poll
-- as Forever's only source: it reads C_AssistedCombat itself and needs
-- neither that table nor the highlight CVar.
local function HighlightOn()
    if NS.Client.isForever then return false end
    local value = C_CVar.GetCVar("assistedCombatHighlight")
    return Public(value) and value == "1"
end
local function UpdateAssist()
    local mode
    if #Index.assist > 0 or C.state.assistIcon and HighlightOn() then
        local available = C_AssistedCombat.IsAvailable()
        if Public(available) and available then mode = HighlightOn() and "callback" or "poll" end
    end
    if mode ~= assistMode then
        StopPoll()
        assistMode = mode
        if mode == "callback" then
            M.context:Callback("AssistedCombatManager.OnAssistedHighlightSpellChange", OnHighlight)
            OnHighlight()
        end
        if not mode then Assist(nil) end
    end
    StartPoll()
end
Events.OnAssistPolicyChanged = UpdateAssist

-- Category entries retain the last item and spell that started their category.
-- The source is read out of combat only; seeded icons refresh.
local function SeedCategories()
    local get = C_Spell.GetLastCategoryCooldownSource
    for i = 1, #itemEntries do
        local entry = itemEntries[i]
        local category = entry.spellCategory
        if category and category ~= 0 and not entry.catItem then
            local spell, item = get(category)
            if Public(item) and type(item) == "number" and item > 0 then
                entry.catItem = item
                entry.catSpell = Public(spell) and type(spell) == "number" and spell > 0 and spell or nil
                if entry.icon then Mark(entry, "full") end
            end
        end
    end
end
------------------------------------------------------------------ combat edges
local function OnCombatStart()
    C.state.inCombat = true
    if C.state.assistIcon then C.Effects.RecommendationVisibility() end
    C.Preview.HideLabels()
    C.ActionUsableGlows.Repaint()
    C.Preview.Simulate(false)
    C.Effects.CombatChanged(true)
    C.Visibility.CombatChanged()
    C.DisplayRules.Stock()
    C.Alerts.CombatStart()
    UpdateAssist()
end
-- Protected work parked during combat (aura structure, state drivers,
-- sounds, the first-run capture) runs here, and so do the routing rebuild
-- and category seeds combat held back.
local function OnCombatEnd()
    C.state.inCombat = false
    if C.state.assistIcon then C.Effects.RecommendationVisibility() end
    C.Preview.PaintLabels(true)
    C.ActionUsableGlows.Repaint()
    if C.Resolve.ResumeConditions() then
        dirty.resolve = true
        Schedule()
    end
    C.Effects.CombatChanged(true)
    C.Visibility.CombatChanged()
    C.DisplayRules.Stock()
    C.Visibility.FlushPending()
    C.Auras.FlushPending()
    C.ActionGlows.Refresh()
    if C.Layout.CombatEnded() then OnScale() end
    -- MSUF's skin work a scale change in combat deferred (anchor footprint,
    -- icon decorations).
    C.Layout.SettleAnchors()
    C.Icons.CombatEnded()
    if assistMode == "poll" then
        StopPoll()
        Assist(nil)
    end
    CaptureAfterCombat()
    if staleRoutes then
        staleRoutes = false
        dirty.index = true
        Schedule()
    end
    if seedLater then
        seedLater = false
        SeedCategories()
    end
end
-- Context:Event's named option: the handler also runs in combat.
local IN_COMBAT = { inCombat = true }
-- The payload storms of the 2026-10-07 raid trace (60 s) reach their
-- handlers straight from the context's direct frame (Runtime.lua
-- DirectEvent), without RouteEvent and a Dispatch each: SPELL_UPDATE_COOLDOWN
-- 1,596, SPELL_UPDATE_USABLE 1,291 (the usability sweep's trigger) and
-- BAG_UPDATE_COOLDOWN 686 (the item refresh's trigger) events.
local DIRECT = { inCombat = true, direct = true }
local EVENT_OPTIONS = { SPELL_UPDATE_COOLDOWN = DIRECT, SPELL_UPDATE_USABLE = DIRECT, BAG_UPDATE_COOLDOWN = DIRECT }
local function Want(event, on, handler, unit)
    local want = on and handler or nil
    local have = events[event]
    if have == want then return end
    events[event] = want
    if have then M.context:RemoveEvent(event) end
    if want then M.context:Event(event, want, EVENT_OPTIONS[event] or IN_COMBAT, unit) end
end
local function TargetWatch()
    local list = Index.aura
    for i = 1, #list do
        if list[i].unit ~= "player" then
            return true
        end
    end
    list = Index.overlay
    for i = 1, #list do
        if list[i].unit ~= "player" then
            return true
        end
    end
    return false
end
local function KeybindWatch()
    if C.state.assistIcon and C.state.assistIconKeybind then return true end
    for slot, plan in pairs(C.plans) do
        local view = C.views[slot]
        if plan.kind == KIND.COOLDOWN and view and view.keybind and not view.numbers and #plan.entries > 0 then return true end
    end
    return false
end
-- Gear changes matter to shown bars holding a Blizzard equipment record or
-- a tracked custom equipment slot, and to custom item entries.
local function EquipWatch()
    local views = C.views
    for bar in pairs(C.Catalog.equipBars) do if views[bar] and views[bar].on then return true end end
    for _, bar in pairs(C.Resolve.slotHome) do if views[bar] and views[bar].on then return true end end
    return #itemEntries > 0
end
local function UpdateEvents()
    local cooldown = #cooldownEntries > 0
    Want("SPELL_UPDATE_COOLDOWN", cooldown or AuraTimers.Wanted() or C.state.assistIcon and C.state.assistIconGCD, OnCooldown)
    Want("SPELL_UPDATE_USES", #Index.counted > 0, OnUses)
    Want("SPELL_UPDATE_ICON", cooldown, OnIcon)
    local timers = C.AuraTimers.Wanted()
    totemTimers = timers and not NS.Client.restrictsCooldownViewerItems
    Want("PLAYER_TOTEM_UPDATE", totemTimers or #Index.totems > 0, OnTotem)
    C.DisplayRules.Watch(Want, timers)
    Want("SPELL_UPDATE_CHARGES", #Index.charged > 0, Flush.OnCharges)
    Want("BAG_UPDATE_COOLDOWN", #Index.bags > 0, OnBag)
    Want("BAG_UPDATE_DELAYED", #Index.items > 0, OnBagContents)
    local gated = #Index.gated > 0
    Flush.Gated(gated)
    C.ActionUsableGlows.Watch(Want, (#Index.usable > 0 or gated) and OnUsable or nil)
    Want("SPELL_RANGE_CHECK_UPDATE", #Index.ranged > 0, OnRange)
    local proc = #Index.proc > 0
    Want("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", proc, OnGlowShow)
    Want("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", proc, OnGlowHide)
    Want("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", cooldown or #Index.aura > 0, OnOverride)
    local target = TargetWatch() or C.ActionGlows.targetWanted
        or C.state.assistIcon and C.state.assistIconVis == K.VIS.COMBAT_OR_TARGET
    Want("PLAYER_TARGET_CHANGED", #Index.ranged > 0 or target, OnTarget)
    Want("UNIT_FACTION", target, OnTargetUnitChanged, "target")
    local watchTargetHealth, auraEntries = false, Index.aura
    for i = 1, #auraEntries do
        if C.AuraButtons.WantsTargetMissing(auraEntries[i]) then
            watchTargetHealth = true
            break
        end
    end
    Want("UNIT_HEALTH", watchTargetHealth, OnTargetUnitChanged, "target")
    local slots = #Index.totems > 0
    Want("ADDON_RESTRICTION_STATE_CHANGED", slots or #Index.aura > 0 or #Index.overlay > 0 or C.ActionGlows.wanted,
        slots and OnTotemRestriction or OnRestriction)
    Want("PLAYER_EQUIPMENT_CHANGED", EquipWatch(), OnEquipment)
    local keys = KeybindWatch()
    local actionGlows = C.ActionGlows.wanted or C.ActionUsableGlows.wanted
    Want("UPDATE_BINDINGS", keys, OnBindings)
    Want("ACTIONBAR_SLOT_CHANGED", keys or actionGlows, OnBindings)
    Want("ACTIONBAR_PAGE_CHANGED", keys and C.state.keybindStable == false or actionGlows, OnActionPage)
    Want("UPDATE_SHAPESHIFT_FORM", C.DisplayRules.hasForms or keys and C.state.keybindStable == false or actionGlows, OnActionPage)
end
-- Catalog, combat, scale and loading-screen events while the module runs.
local CATALOG_EVENTS = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_TABLE_HOTFIXED" }
function Events.CoreEvents()
    for i = 1, #CATALOG_EVENTS do Want(CATALOG_EVENTS[i], true, OnCatalog) end
    Want("PLAYER_ENTERING_WORLD", true, OnWorld)
    Want("PLAYER_REGEN_DISABLED", true, OnCombatStart)
    Want("PLAYER_REGEN_ENABLED", true, OnCombatEnd)
    Want("UI_SCALE_CHANGED", true, OnScale)
    Want("DISPLAY_SIZE_CHANGED", true, OnScale)
end
-- Disable: the poll stops, every event goes and routing work parked for the
-- end of combat is dropped; parked driver work keeps its combat end.
function Events.Release(context)
    C.KickMark.Release()
    C.DisplayRules.Release()
    primary.deadline, tint.deadline, bagNext = 0, 0, 0
    StopPoll()
    assistMode = nil
    for event in pairs(events) do
        events[event] = nil
        context:RemoveEvent(event)
    end
    staleRoutes, seedLater, learnedProbe = false, false, false
    if C.Visibility.HasPending() or C.AuraGlows.HasParkedGates() then Events.WatchParked() end
end
------------------------------------------------------------------ data units of the flush
-- Spec and catalog (a waiting first-run capture runs once Blizzard's data
-- is in, bar positions follow the specialization), the routing index with
-- its category seeds, event registration, and the keybind and sound
-- watches after a resolve.
local function CatalogUnit(locked, fresh)
    -- In combat the catalog reads in slices (Catalog.lua): nil until the
    -- pass lands, and the flush continues it next frame. The spec is read
    -- once per pass, when it starts.
    if fresh and UpdateSpec() then dirty.resolve = true end
    local changed = C.Catalog.Rebuild(locked, fresh)
    if changed == nil then
        if not dirty.catalog then dirty.catalog = "slice" end
        return
    end
    -- A changed catalog may move equipment slot records between bars.
    if changed then dirty.resolve, dirty.events = true, true end
    -- A spellbook change in combat builds only for a learned state that moved.
    if learnedProbe then
        if not dirty.resolve and C.Resolve.RefillChanged() then dirty.resolve = true end
        learnedProbe = false
    end
    CaptureWhenReady(locked)
    Settings.SpecPositions()
end
local function IndexUnit(locked)
    staleRoutes = false
    Index.Rebuild()
    C.KickMark.Rebuild()
    if locked then
        seedLater = true
    else
        SeedCategories()
    end
end
local function EventsUnit()
    UpdateEvents()
    UpdateAssist()
end
local function KeysLaterUnit()
    if KeybindWatch() then C.Keybinds.Request(false) end
end
local function AlertsUnit()
    if AlertsWanted() then C.Alerts.SyncAuraSounds() end
end
Flush.BindDataUnits(CatalogUnit, IndexUnit, EventsUnit, KeysLaterUnit, AlertsUnit)
