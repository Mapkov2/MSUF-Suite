local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- The event map, specialization detection, the assisted-combat source and
-- the combat edges. Events register only while something consumes them.
-- Cooldown events refresh their entries at once, inside the event, because
-- isOnGCD is only trustworthy there; the other hot events mark entries and
-- share the flush (Flush.lua). Hot handlers guard payloads with the client's
-- issecretvalue directly.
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
local ForSpell, ForBase, ForCategory, ForItem, AddSpell =
    Index.ForSpell, Index.ForBase, Index.ForCategory, Index.ForItem, Index.AddSpell
local Proc, Range, ReadRange, Assist = Effects.Proc, Effects.Range, Effects.ReadRange, Effects.Assist
local UsableShown = Effects.UsableShown
local cooldownEntries, chargedEntries, usableEntries = Index.cooldown, Index.charged, Index.usable
local bagEntries, itemEntries, rangedEntries = Index.bags, Index.items, Index.ranged
local AuraTimers = C.AuraTimers

-- staleRoutes: an override arrived in combat and was routed without a
-- rebuild; seedLater: category entries wait for combat to end;
-- learnedProbe: a spellbook change in combat waits for the catalog unit.
local staleRoutes, seedLater, learnedProbe = false, false, false
local events = {}
-- SPELL_UPDATE_USABLE has no spell payload. Bound its visible-icon sweep to
-- five times per second for ordinary tinting, ten for resource-ready glows.
-- The cold index selects the interval. A trailing refresh keeps the final
-- state; range, target and show edges still paint immediately.
-- In combat the ordinary tint window is 0.5 s (owner decision 2026-11-11,
-- an accepted trade: 2026-11-11 raid trace, 7,817 SPELL_UPDATE_USABLE in
-- 300 s, 1,442 sweeps at 4.8/s, 19,604 usable reads, 273 ms inclusive; the
-- worst-case tint latency in a storm goes from 0.2 s to 0.5 s in combat).
-- Resource-ready glows (0.1 s) and "show only when usable" gates keep their
-- window. The length is read when a window opens (C.state.inCombat follows
-- PLAYER_REGEN_DISABLED, before InCombatLockdown turns true).
local USABLE_INTERVAL, USABLE_COMBAT_INTERVAL = .2, .5
local usableNext, usableArmed = 0, false
local function UsableWindow()
    local interval = Index.usableInterval or USABLE_INTERVAL
    if interval >= USABLE_INTERVAL and C.state.inCombat and #Index.gated == 0 then return USABLE_COMBAT_INTERVAL end
    return interval
end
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

local function CanShareCooldown(spellID, baseSpellID, category, recovery, itemID)
    if issecret(spellID) or spellID == nil then return #cooldownEntries > 1 end
    local a = Index.bySpell[spellID]
    local b = not issecret(baseSpellID) and Index.bySpell[baseSpellID]
    if a and #a > 1 or b and #b > 1 or a and b and a[1] ~= b[1] then return true end
    if not issecret(recovery) and recovery == GCD then
        local gcd = Index.gcd
        if #gcd > 1 or #gcd == 1 and (a or b) and gcd[1] ~= (a or b)[1] then return true end
    end
    if not issecret(itemID) and itemID and not issecret(category) and category and category ~= 0 then
        local list = Index.byCategory[category]
        if list and (#list > 1 or (a or b) and list[1] ~= (a or b)[1]) then return true end
    end
end

local OnCooldown, OnCooldownWithSharing = (function()
    -- Prebuilt callbacks; per-event values travel through these upvalues.
    local stamp, curSpell, curItem = 0, nil, nil
    local liveCooldownReads = C.Time.LiveReads
    local cooldownReads, sharingCooldown = C.Time.NewReads(), false
    local Dispatch = S.Dispatch

    local function CooldownRefresher(reads)
        return function(entry)
            if entry.cdStamp == stamp or not entry.icon then return end
            entry.cdStamp = stamp
            if Refresh(entry, "cooldown", nil, reads) then Request(entry.slot) end
        end
    end

    local RefreshCooldown = CooldownRefresher(liveCooldownReads)
    local RefreshSharedCooldown = CooldownRefresher(cooldownReads)

    local function SetCategorySpell(entry) entry.catSpell, entry.catItem = curSpell, curItem end

    -- SPELL_UPDATE_COOLDOWN: nil or unreadable spell = all; category payloads
    -- (potions, healthstones) name the spell that started the category; a GCD
    -- start touches every icon only while icons show the GCD. A payload value
    -- that is secret counts as absent.
    local function CooldownHandler(refresh)
        return function(_, _, spellID, baseSpellID, category, recovery, itemID)
            stamp = stamp + 1
            if AuraTimers.hasManual then AuraTimers.Cooldown(spellID, baseSpellID) end
            if C.state.assistIcon and (issecret(spellID) or spellID == nil or spellID == GCD_SPELL
                or not issecret(recovery) and recovery == GCD) then Effects.RecommendationGCD() end
            local item = not issecret(itemID) and itemID
            local categoryItem = item and not issecret(category) and category and category ~= 0
            if categoryItem then
                curSpell = not issecret(baseSpellID) and baseSpellID or (not issecret(spellID) and spellID or nil)
                curItem = item
                ForCategory(category, SetCategorySpell)
            end
            if issecret(spellID) or spellID == nil then return EachCooldown(refresh) end
            if categoryItem then ForCategory(category, refresh) end
            if not issecret(recovery) and recovery == GCD then
                local list = Index.gcd
                for i = 1, #list do refresh(list[i]) end
            end
            ForSpell(spellID, baseSpellID, refresh)
            if item then ForItem(item, refresh) end
        end
    end

    local OnCooldown = CooldownHandler(RefreshCooldown)
    local RunSharedCooldown = CooldownHandler(RefreshSharedCooldown)

    -- Existing deferred flush reads are separate. Invalidating a direct snapshot
    -- makes the rest of that pass use live reads after a nested cooldown event.
    local function OnCooldownWithSharing(module, event, spellID, baseSpellID, category, recovery, itemID)
        if sharingCooldown then
            cooldownReads.invalidated = true
            return OnCooldown(module, event, spellID, baseSpellID, category, recovery, itemID)
        end
        if not CanShareCooldown(spellID, baseSpellID, category, recovery, itemID) then
            return OnCooldown(module, event, spellID, baseSpellID, category, recovery, itemID)
        end
        sharingCooldown = true
        Dispatch(RunSharedCooldown, module, event, spellID, baseSpellID, category, recovery, itemID)
        cooldownReads.clear()
        sharingCooldown = false
    end
    return OnCooldown, OnCooldownWithSharing
end)()

local countedSet = Index.countedSet
local function MarkCount(entry)
    if countedSet[entry] then
        Mark(entry, "count")
    end
end
local function MarkItem(entry) Mark(entry, "item") end
-- SPELL_UPDATE_CHARGES names no spell. Spending a charge arrives with the
-- spell's SPELL_UPDATE_COOLDOWN and a charge coming back with the recharge
-- swipe's OnCooldownDone (Blizzard's viewer never registers this event), so
-- only entries whose recharge swipe runs refresh it and their count (Time
-- "recharge"); entries with every charge cost one read each.
local function OnCharges()
    for i = 1, #chargedEntries do
        local entry = chargedEntries[i]
        local icon = entry.icon
        if icon and icon.chargeSet then Mark(entry, "recharge") end
    end
end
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
-- Visibility keeps transparent bars in the plan. Only visible icons need
-- a usability read; Visibility.Paint catches up on the show edge. The
-- trailing refresh of a throttle window is one shared callback behind an
-- armed flag (no timer object per window, C.Wake); a disable does not
-- cancel it, the callback finds the module inactive.
local function UsableWindowDone()
    usableArmed = false
    if not M.active then return end
    usableNext = GetTime() + UsableWindow()
    dirty.usable = true
    Schedule()
end
local USABLE_WAKE = C.NewWake(UsableWindowDone)
local function OnUsable()
    if dirty.usable or usableArmed then return end
    for i = 1, #usableEntries do
        if UsableShown(usableEntries[i]) then
            local now = GetTime()
            if now >= usableNext then
                usableNext = now + UsableWindow()
                dirty.usable = true
                Schedule()
            else
                usableArmed = true
                C.Wake(USABLE_WAKE, usableNext - now)
            end
            return
        end
    end
end
-- While entries are shown only while usable (Index.gated), the sweep runs
-- whatever shows: they are asked hidden too. Registered in place of
-- OnUsable only then (UpdateEvents).
local function OnUsableGated()
    if dirty.usable or usableArmed then return end
    local now = GetTime()
    local wait = usableNext - now
    if wait > 0 then
        usableArmed = true
        return C.Wake(USABLE_WAKE, wait)
    end
    usableNext, dirty.usable = now + UsableWindow(), true
    Schedule()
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
    if issecret(spellID) or spellID == nil then return EachCooldown(Retexture) end
    ForSpell(spellID, nil, Retexture)
end

local function ProcOn(entry) Proc(entry, true) end
local function ProcOff(entry) Proc(entry, false) end
local function OnGlowShow(_, _, spellID) ForSpell(spellID, nil, ProcOn) end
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
    if entry.icon then Mark(entry, "full") end
    if entry.auraIDs and entry.slot then
        sync[entry.slot] = true
        dirty.alerts, dirty.events = true, true
    end
    AddSpell(entry, entry.override)
end
local function OnOverride(_, _, base, override)
    if not C.Catalog.OnOverride(base, override) then return end
    local shared = Index.hasSharedTimeSpells
    if ForBase(base, Overridden) == 0 then return end
    if not shared and Index.hasSharedTimeSpells then dirty.events = true end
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
-- Trinket slots and slots an entry tracks; other gear changes cost a lookup.
local function OnEquipment(_, _, slot)
    if Public(slot) and slot ~= nil and slot ~= TRINKET1 and slot ~= TRINKET2 and not Index.byEquip[slot] then return end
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

------------------------------------------------------------------ category seeds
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
    local state = C.state
    state.inCombat = true
    if state.assistIcon then C.Effects.RecommendationVisibility() end
    C.Preview.HideLabels()
    C.ActionUsableGlows.Repaint()
    C.Preview.Simulate(false)
    C.Effects.CombatChanged(true)
    C.Visibility.CombatChanged()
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

------------------------------------------------------------------ event map
-- Context:Event's named option: the handler also runs in combat.
local IN_COMBAT = { inCombat = true }
-- The payload storms of the 2026-10-07 raid trace (60 s) reach their
-- handlers straight from the context's direct frame (Runtime.lua
-- DirectEvent), without RouteEvent and a Dispatch each: SPELL_UPDATE_COOLDOWN
-- 1,596, SPELL_UPDATE_USABLE 1,291 (the usability sweep's trigger) and
-- BAG_UPDATE_COOLDOWN 686 (the item refresh's trigger) events.
local DIRECT = { inCombat = true, direct = true }
local EVENT_OPTIONS = { SPELL_UPDATE_COOLDOWN = DIRECT, SPELL_UPDATE_USABLE = DIRECT, BAG_UPDATE_COOLDOWN = DIRECT }
-- events[event]: the handler registered now; another handler re-registers.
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
        if plan.kind == KIND.COOLDOWN and view and view.keybind and #plan.entries > 0 then return true end
    end
    return false
end
-- Gear changes matter to every shown bar that holds an equipment slot
-- record, learned or not (the trinkets on Essential, trinket buffs, any bar
-- a Blizzard layout moved one to), and to custom item entries.
local function EquipWatch()
    local views = C.views
    for bar in pairs(C.Catalog.equipBars) do
        local view = views[bar]
        if view and view.on then return true end
    end
    return #itemEntries > 0
end
local function UpdateEvents()
    local cooldown = #cooldownEntries > 0
    local onCooldown = Index.hasSharedTimeSpells and OnCooldownWithSharing or OnCooldown
    Want("SPELL_UPDATE_COOLDOWN", cooldown or AuraTimers.Wanted() or C.state.assistIcon and C.state.assistIconGCD, onCooldown)
    Want("SPELL_UPDATE_USES", #Index.counted > 0, OnUses)
    Want("SPELL_UPDATE_ICON", cooldown, OnIcon)
    local timers = C.AuraTimers.Wanted()
    totemTimers = timers
    Want("PLAYER_TOTEM_UPDATE", timers or #Index.totems > 0, OnTotem)
    Want("UNIT_SPELLCAST_SUCCEEDED", timers, C.AuraTimers.Cast, "player")
    Want("SPELL_UPDATE_CHARGES", #Index.charged > 0, OnCharges)
    Want("BAG_UPDATE_COOLDOWN", #Index.bags > 0, OnBag)
    Want("BAG_UPDATE_DELAYED", #Index.items > 0, OnBagContents)
    local gated = #Index.gated > 0
    Flush.Gated(gated)
    Want("SPELL_UPDATE_USABLE", #Index.usable > 0 or gated, gated and OnUsableGated or OnUsable)
    Want("ACTION_USABLE_CHANGED", C.ActionUsableGlows.wanted, C.ActionUsableGlows.Changed)
    Want("ACTIONBAR_UPDATE_USABLE", C.ActionUsableGlows.wanted, C.ActionUsableGlows.Queue)
    Want("PLAYER_MOUNT_DISPLAY_CHANGED", C.ActionUsableGlows.wanted, C.ActionUsableGlows.Queue)
    Want("SPELL_RANGE_CHECK_UPDATE", #Index.ranged > 0, OnRange)
    local proc = #Index.proc > 0
    Want("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", proc, OnGlowShow)
    Want("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", proc, OnGlowHide)
    Want("COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED", cooldown or #Index.aura > 0, OnOverride)
    local target = TargetWatch() or C.ActionGlows.targetWanted
        or C.state.assistIcon and C.state.assistIconVis == K.VIS.COMBAT_OR_TARGET
    Want("PLAYER_TARGET_CHANGED", #Index.ranged > 0 or target, OnTarget)
    Want("UNIT_FACTION", target, OnTargetUnitChanged)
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
    Want("UPDATE_SHAPESHIFT_FORM", keys and C.state.keybindStable == false or actionGlows, OnActionPage)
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

-- A release under lockdown parks state driver work (visibility drivers,
-- glow combat gates); a glow gate also waits while its sealed aura button
-- refuses access (AuraGlows). The module's own combat and restriction
-- events may be gone by then (the module or its last aura bar was switched
-- off): this standalone listener applies the work once combat or the
-- restriction ends, and lets go when nothing is parked any more.
local parkedListener, watchingParked
local function ReleaseParked()
    if NS.IsCombatLocked() then return end
    C.Visibility.FlushPending()
    C.AuraGlows.FlushGates()
    if C.Visibility.HasPending() or C.AuraGlows.HasParkedGates() then return end
    watchingParked = false
    parkedListener:UnregisterEvent("PLAYER_REGEN_ENABLED")
    parkedListener:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end
local function OnParked(_, event, _, state)
    if event == "PLAYER_REGEN_ENABLED" then
        ReleaseParked()
    elseif Public(state) and state == RESTRICTION_OFF then
        C_Timer.After(0, ReleaseParked)
    end
end
function Events.WatchParked()
    if watchingParked then return end
    watchingParked = true
    if not parkedListener then
        parkedListener = S.CreateFrame("Frame")
        parkedListener:SetScript("OnEvent", OnParked)
    end
    parkedListener:RegisterEvent("PLAYER_REGEN_ENABLED")
    parkedListener:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end

-- A skinned bar's MSUF anchor follows the pixel grid (Layout.FitAnchor):
-- while an anchored bar draws a skin (the settings read tells), a scale event
-- fits the anchors, in a fight at its end (Layout.SettleAnchors); without a
-- skin nothing listens here and OnScale runs alone.
local scaleListener, watchingScale
local function FitOnScale()
    C.Layout.InvalidateScale()
    C.Layout.FitAnchors()
end
function Events.WatchScale(on)
    on = on == true
    if watchingScale == on then return end
    watchingScale = on
    if not scaleListener then
        if not on then return end
        scaleListener = S.CreateFrame("Frame")
        scaleListener:SetScript("OnEvent", FitOnScale)
    end
    if on then
        scaleListener:RegisterEvent("UI_SCALE_CHANGED")
        scaleListener:RegisterEvent("DISPLAY_SIZE_CHANGED")
    else
        scaleListener:UnregisterEvent("UI_SCALE_CHANGED")
        scaleListener:UnregisterEvent("DISPLAY_SIZE_CHANGED")
    end
end
function Events.WatchingScale() return watchingScale == true end

-- Disable: the poll stops, every event goes and routing work parked for the
-- end of combat is dropped; parked driver work keeps its combat end.
function Events.Release(context)
    C.KickMark.Release()
    usableNext, bagNext = 0, 0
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
