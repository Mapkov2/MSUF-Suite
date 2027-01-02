local _, P = ...
local NS, S = P.NS, P.Suite
-- The event map: one event frame (the module context) marks work in the
-- dirty mask (Flush.lua); only slot-level payloads (usability, range, proc
-- glows) paint their buttons at once. Visibility edges, page changes from
-- the restricted page handler and the dispatcher's start and stop are here
-- too. No per-event allocation.
local AB = P.ActionBars
local M = AB.M
local Public = S.Public
-- The client's secret test (Platform.lua), called directly on the hot
-- payloads.
local IsSecret = NS.IsSecret
-- SpellConstantsDocumentation.lua: the start recovery category of the GCD
-- (read when the dispatcher starts).
local GCD_RECOVERY
local PROC_PIXEL, PROC_NONE = AB.ENUM.PROC_GLOW.PIXEL, AB.ENUM.PROC_GLOW.NONE
local MAIN_BAR = AB.ENUM.BAR.MAIN
local Painter, Dirty, Virtual = AB.Painter, AB.Dirty, AB.VirtualPaint
local slotMap, Visible, NewChargeEpoch = Painter.slotMap, Painter.Visible, Painter.NewChargeEpoch
local spellButtons = Painter.spellButtons
local Usable, Cooldown, ReleaseRange = Painter.Usable, Painter.Cooldown, Painter.ReleaseRange
local ActionSpell, SetGlow, GlowCheck = Painter.ActionSpell, Painter.SetGlow, Painter.GlowCheck
local GLOW_SPELL, GLOW_DYNAMIC, GLOW_FLYOUT = Painter.GLOW_SPELL, Painter.GLOW_DYNAMIC, Painter.GLOW_FLYOUT
local Walk, WalkNative, MapButton, UnmapButton, Remap, AllKeyTexts = Painter.Walk, Painter.WalkNative, Painter.MapButton, Painter.UnmapButton,
    Painter.Remap, Painter.AllKeyTexts
local dirtySlots, gridBars, protected, reported = Dirty.slots, Dirty.grid, Dirty.protected, Dirty.reported
local gridFill, gridHold = Dirty.gridFill, Dirty.gridHold
local spellCooldowns = Dirty.spellCooldowns
local Schedule, Mark, WakeRetry = Dirty.Schedule, Dirty.Mark, Dirty.WakeRetry
-- The resolved slot accessors (Paint.lua AB.ResolveAPI), as Paint reads them.
local api = Painter.api

------------------------------------------------------------------ events
-- A suite button's shown-button plan depends on its slot being filled and,
-- for a plain spell, on that spell (press and hold; AB.SNIPPET.BUTTON). The
-- client also sends ACTIONBAR_SLOT_CHANGED when neither changed: a macro
-- whose conditions it evaluates again (2026-11-10 idle trace: one macro slot,
-- 12 plans of 0.44 ms in 20 s). gridFill and gridHold hold what the last
-- event of a mapped slot saw; an unreadable answer forgets it. Blizzard's
-- reused buttons follow the same rule: its own plan cannot show a button the
-- suite hid, and its hides are corrected by the restricted hide wrap or, under
-- a hidden header, by the grid repair (Blizzard.lua).
local function GridChanged(slot, kind, id)
    local has = api.HasAction(slot)
    if not Public(has) or not Public(kind) or not Public(id) then
        gridFill[slot], gridHold[slot] = nil, nil
        return true
    end
    has = has == true
    local hold = kind == "spell" and id or false
    if gridFill[slot] == has and gridHold[slot] == hold then return false end
    gridFill[slot], gridHold[slot] = has, hold
    return true
end

local function SlotChanged(_, _, slot)
    if AB.snapshotChanged then AB.snapshotChanged(slot) end
    if not Public(slot) or type(slot) ~= "number" or slot == 0 then
        AB.InvalidateHoverHide()
        AB.MarkAll()
        return
    end
    -- A filled or emptied slot changes which buttons show; a slot becoming or
    -- ceasing to be a flyout changes key routing. Suite buttons re-read their
    -- action when repainted. Native buttons need only their enabled effects.
    local list = slotMap[slot]
    -- A slot's list outlives its buttons (Remap empties it), so an empty list
    -- is a slot no button shows.
    if not list or #list == 0 then
        gridFill[slot], gridHold[slot] = nil, nil
        WakeRetry()
        return
    end
    local kind, id, subtype = GetActionInfo(slot)
    if AB.flyoutMarkers then AB.Flyouts.SlotMarkers(list, kind, id, subtype) end
    local flyout = Public(kind) and kind == "flyout"
    local nativeEffects = AB.nativeSlotEffects
    local changed = GridChanged(slot, kind, id)
    for i = 1, #list do
        local rec = list[i]
        if changed then
            gridBars[rec.bar] = true
            AB.InvalidateProc(rec)
        end
        if changed or flyout or rec.bar.hoverHideBlockerSlot == slot then
            AB.SlotChangedHoverHide(rec.bar, slot, kind)
        end
        if rec.native then
            if nativeEffects and not rec.bar.paintDormant then dirtySlots[slot] = true end
        else
            dirtySlots[slot] = true
            if rec.flyout ~= flyout then
                rec.flyout = flyout
                gridBars[rec.bar] = true
                protected.routing = true
            end
        end
    end
    if changed or dirtySlots[slot] then
        Schedule()
    else
        WakeRetry()
    end
end

local function UsableChanged(_, _, changes)
    if type(changes) ~= "table" then
        Mark("usable")
        return
    end
    for i = 1, #changes do
        local change = changes[i]
        local slot = type(change) == "table" and change.slot
        local readable = not IsSecret(slot)
        if readable and slot then reported[slot] = true end
        local list = readable and slotMap[slot]
        if list then
            for n = 1, #list do
                local rec = list[n]
                if not rec.native and rec.filled and Visible(rec.bar) then Usable(rec, change.usable, change.noMana) end
            end
        end
    end
end

local function RangeChanged(_, _, slot, inRange, checksRange)
    if not M.config.rangeColoring then return end
    local list = not IsSecret(slot) and slotMap[slot]
    if not list then return end
    local out = not IsSecret(inRange) and not IsSecret(checksRange) and checksRange and not inRange or nil
    for i = 1, #list do
        local rec = list[i]
        if rec.rangeSlot == slot and rec.outOfRange ~= out and Visible(rec.bar) then
            rec.outOfRange = out
            if not out then
                Usable(rec)
            else
                Painter.Tint(rec)
            end
        end
    end
end

-- Directed proc updates for public spells. Only dynamic actions and flyouts
-- need the live checks; a transient slot replacement refreshes its route.
local glowSpell, glowShow
local function GlowMatch(rec)
    if rec.procPending then Painter.CacheAction(rec) end
    local kind = rec.glowKind
    if kind == GLOW_SPELL then
        if rec.glowID ~= glowSpell and rec.glowOverride ~= glowSpell then return end
        local show = glowShow
        if not show and rec.glowOverride then
            local other = rec.glowID == glowSpell and rec.glowOverride or rec.glowID
            local overlayed = api.Overlayed(other)
            show = Public(overlayed) and overlayed or false
        end
        SetGlow(rec, show)
    elseif kind == GLOW_FLYOUT then
        GlowCheck(rec)
    elseif kind == GLOW_DYNAMIC then
        local id, flyout
        if rec.virtual then
            id, flyout = Painter.ButtonSpell(rec)
        else
            id, flyout = ActionSpell(rec.slot)
        end
        if id == glowSpell then
            SetGlow(rec, glowShow and M.config.procGlow ~= PROC_NONE)
        elseif flyout then
            GlowCheck(rec)
        end
    end
end
local function RefreshGlow(rec)
    Painter.CacheAction(rec)
    GlowMatch(rec)
end

local function ProcVisible(rec, native)
    local bar = rec.bar
    if AB.bars[bar.index] ~= bar or not Visible(bar) then return false end
    if bar.native then return native and bar.index <= 8 and rec.button:IsVisible() end
    return bar.index <= 10 and rec.filled
end

local function Glow(_, event, spell)
    if M.config.procGlow == PROC_NONE then return end
    if not Public(spell) or type(spell) ~= "number" then
        AB.MarkAll()
        return
    end
    glowSpell, glowShow = spell, event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"
    local native = M.config.procGlow == PROC_PIXEL
    if AB.procRoutesStale then
        AB.procRoutesStale = nil
        Walk(RefreshGlow)
        if native then WalkNative(RefreshGlow) end
        return
    end
    for rec in pairs(AB.ProcButtons(spell)) do
        if ProcVisible(rec, native) then GlowMatch(rec) end
    end
    for rec in pairs(AB.procFallback) do
        if ProcVisible(rec, native) then GlowMatch(rec) end
    end
end

-- SPELL_UPDATE_COOLDOWN (SpellBookDocumentation.lua): spellID "can be a
-- base spell or an override spell", baseSpellID is the base of an
-- override, nil means every cooldown; category is the spell's cooldown
-- category. As Blizzard's cooldown viewer decides it
-- (CooldownViewerItemMixin:OnSpellUpdateCooldownEvent), a nil spell and a
-- global cooldown start repaint every cooldown. So does a cooldown category:
-- other spells and items can share it, and no separate event for them is
-- documented. Any unreadable payload value repaints every cooldown too. A
-- plain named spell repaints only the suite buttons listed under it (the
-- action's spell, its override, the previous ones; Paint.lua).
local AnySecret = NS.Client.hasSecrets and hasanysecretvalues
local function MarkSpell(id)
    local list = spellButtons[id]
    if not list or not list[1] then return false end
    for i = 1, #list do spellCooldowns[list[i]] = true end
    return true
end
local function SpellCooldown(_, _, spellID, baseSpellID, category, recovery)
    if IsSecret(spellID) or spellID == nil then
        Mark("cooldown")
        return
    end
    -- An unnamed event already invalidates every cooldown. For a named
    -- spell the remaining fields share the same conservative fallback.
    local hidden
    if AnySecret then
        hidden = AnySecret(baseSpellID, category, recovery)
    else
        hidden = IsSecret(baseSpellID) or IsSecret(category) or IsSecret(recovery)
    end
    if hidden
        or recovery == GCD_RECOVERY
        or (category ~= nil and category ~= 0) then
        Mark("cooldown")
        return
    end
    local marked = MarkSpell(spellID)
    if baseSpellID ~= nil and baseSpellID ~= spellID then marked = MarkSpell(baseSpellID) or marked end
    if marked then Schedule() end
end

local function ActiveLossOfControl()
    local count = C_LossOfControl.GetActiveLossOfControlDataCountByUnit("player")
    if Public(count) and type(count) == "number" then return count > 0 end
end

local function LossOfControl(_, _, unit)
    if Public(unit) and unit and unit ~= "player" then return end
    -- The event marks both the start and the end of an effect. Keep checking
    -- individual action slots only while the player has an active effect.
    local active = ActiveLossOfControl()
    AB.locActive = active == nil and true or active
    Mark("cooldown")
end

-- Key texts are cosmetic and update at once, also in combat; routing waits
-- for combat to end (Bindings.lua).
local function ClickAttributes()
    if NS.IsCombatLocked() then AB.attributesPending = true else AB.UpdateClickAttributes() end
end

local function Bindings()
    ClickAttributes()
    if AB.snapshotChanged then
        AB.snapshotChanged()
    elseif AB.snapshotReady then
        AB.snapshotReady()
    end
    AllKeyTexts()
    AB.UpdateRouting()
end

local function CVarChanged(_, _, name)
    if Public(name) and (name == "ActionButtonUseKeyDown" or name == "lockActionBars"
        or name == "LOCK_ACTIONBAR" or name == "enableMouseoverCast") then ClickAttributes() end
end

local function FormsChanged()
    local bar = AB.bars[11]
    if not bar then return end
    local forms, formCount = AB.HasForms()
    local count = AB.Count(bar, M.config)
    if bar.count == count and bar.forms == forms and bar.formCount == formCount then return end
    -- Layout, adoption and the driver are protected: re-apply after combat.
    if NS.IsCombatLocked() then
        S.Queue("actionbars")
    else
        M:Refresh()
    end
end

local function FinishRegen()
    if not M.active or NS.InCombat() then return end
    AB.Virtual.Resume()
    if AB.qualityPending then AB.RestorePendingQuality() end
    Virtual.RefreshMacros()
    if AB.flyoutMarkerPending then
        AB.flyoutMarkerPending = nil
        if AB.flyoutMarkers then AB.Flyouts.RefreshMarkers() end
    end
    if AB.snapshotReady then AB.snapshotReady() end
    -- A spellbook or macro window closed (or opened) in combat.
    if AB.panelPending then AB.SyncPanelReveal() end
    if AB.routingPending then AB.UpdateRouting() end
    if AB.attributesPending then
        AB.attributesPending = nil
        AB.UpdateClickAttributes()
    end
    if AB.specialPending then AB.SyncSpecialButtons() end
    if AB.dragPending or AB.dragging then AB.ApplyDrag() end
    AB.FlushHoverHide()
    if protected.grid or protected.routing or next(gridBars) then Schedule() end
end

local function RegenEnabled()
    if AB.showCosts then
        AB.SpellCosts.Drop()
        Mark("icon")
    end
    if NS.IsCombatLocked() then return end
    if NS.InCombat() and NS.CombatGate then
        NS.CombatGate.RunOrDefer("actionbars:regen", FinishRegen, true)
        return
    end
    if NS.CombatGate then NS.CombatGate.Cancel("actionbars:regen") end
    FinishRegen()
end

-- A new UI scale or resolution moves the pixel grid: one refresh per burst,
-- next frame (after Blizzard applied the scale), re-snaps and restyles every
-- bar (Controller.lua Collect). In combat the refresh waits for combat end.
local scalePending = false
local function ApplyScale()
    scalePending = false
    if M.active then M:Refresh() end
end
local function ScaleChanged()
    if scalePending then return end
    scalePending = true
    C_Timer.After(0, ApplyScale)
end

local function GamepadChanged(_, event)
    if not M.active then return end
    if AB.padKeys and event == "GAME_PAD_ACTIVE_CHANGED" then AllKeyTexts() end
    if not NS.Client.isForever or not AB.AnyGamepadHidden() then return end
    if NS.IsCombatLocked() then
        AB.gamepadVisibilityPending = true
        S.Queue("actionbars")
    else
        AB.ApplyVisibility()
    end
end

-- Blizzard's buttons on Retail and Forever follow ACTIONBAR_UPDATE_COOLDOWN
-- for swipes (the suite's spell actions follow SPELL_UPDATE_COOLDOWN's
-- spell instead, the rest of the buttons ACTIONBAR_UPDATE_COOLDOWN; the
-- 2026-10-02 raid trace counted 1,463 payload-less cooldown events and 7,653
-- button cooldown reads in 120 s), SPELL_UPDATE_CHARGES for counts, and for usability the slot
-- payloads of ACTION_USABLE_CHANGED plus one full re-read on
-- PLAYER_MOUNT_DISPLAY_CHANGED (Blizzard_ActionBar/Shared/ActionButton.lua;
-- ACTIONBAR_UPDATE_USABLE is no longer registered there); so do these.
-- Whether ACTION_USABLE_CHANGED also covers slots without a registered
-- Blizzard button (C_ActionBar.RegisterActionUIButton) is not documented:
-- ACTIONBAR_UPDATE_USABLE re-reads the suite buttons on slots it never named.
local function RefreshSpellAnswers()
    AB.procRoutesStale = true
    NewChargeEpoch()
    Mark("icon")
end
-- VirtualActions registers the spec event after the dispatcher and so replaces
-- this entry (one callback per event); its handler runs this refresh itself.
AB.RefreshSpellAnswers = RefreshSpellAnswers
-- Forms, learned spells and the level also change what a spell costs.
local function RefreshSpells()
    if AB.showCosts then AB.SpellCosts.Drop() end
    RefreshSpellAnswers()
end

local EVENTS = {
    ADDON_LOADED = function()
        AB.SyncPanelReveal()
        AB.SyncSpecialButtons()
    end,
    ACTIONBAR_SLOT_CHANGED = SlotChanged,
    ACTIONBAR_UPDATE_COOLDOWN = function() Mark("actionbarCooldown") end,
    SPELL_UPDATE_COOLDOWN = SpellCooldown,
    SPELL_UPDATE_CHARGES = function()
        NewChargeEpoch()
        Mark("count")
    end,
    LOSS_OF_CONTROL_ADDED = LossOfControl,
    LOSS_OF_CONTROL_UPDATE = LossOfControl,
    ACTION_USABLE_CHANGED = UsableChanged,
    ACTIONBAR_UPDATE_USABLE = function() Mark("unreported") end,
    PLAYER_MOUNT_DISPLAY_CHANGED = function() Mark("usable") end,
    ACTIONBAR_UPDATE_STATE = function() Mark("state") end,
    COMPANION_UPDATE = function(_, _, kind) if Public(kind) and kind == "MOUNT" then Mark("state") end end,
    PET_BAR_UPDATE = function() Mark("state") end,
    ARCHAEOLOGY_CLOSED = function() Mark("state") end,
    CURRENT_SPELL_CAST_CHANGED = function() Mark("state") end,
    START_AUTOREPEAT_SPELL = function() Mark("state") end,
    STOP_AUTOREPEAT_SPELL = function() Mark("state") end,
    TRADE_SKILL_SHOW = function() Mark("state") end,
    TRADE_SKILL_CLOSE = function() Mark("state") end,
    UPDATE_SHAPESHIFT_FORM = RefreshSpells,
    SPELL_UPDATE_ICON = RefreshSpellAnswers,
    SPELLS_CHANGED = RefreshSpells,
    PLAYER_SPECIALIZATION_CHANGED = RefreshSpellAnswers,
    COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED = RefreshSpellAnswers,
    UPDATE_SUMMONPETS_ACTION = function()
        NewChargeEpoch()
        Mark("icon")
    end,
    BAG_UPDATE_DELAYED = function() Mark("count") end,
    PLAYER_LEVEL_UP = RefreshSpells,
    PLAYER_EQUIPMENT_CHANGED = function()
        if AB.showCosts then AB.SpellCosts.Drop() end
        NewChargeEpoch()
        AB.MarkAll()
    end,
    PLAYER_ENTERING_WORLD = function()
        AB.VisibilityZoneChanged()
        AB.Virtual.Sync()
        if AB.snapshotReady then AB.snapshotReady() end
        NewChargeEpoch()
        AB.MarkAll()
    end,
    PET_STABLE_UPDATE = function() AB.MarkAll() end,
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = Glow,
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = Glow,
    ACTION_RANGE_CHECK_UPDATE = RangeChanged,
    UPDATE_BINDINGS = Bindings,
    CVAR_UPDATE = CVarChanged,
    ACTIONBAR_SHOWGRID = function() AB.CursorChanged(true) end,
    ACTIONBAR_HIDEGRID = function() AB.CursorChanged(true) end,
    CURSOR_CHANGED = function()
        AB.CursorChanged()
        if AB.snapshotReady then AB.snapshotReady() end
    end,
    UPDATE_SHAPESHIFT_FORMS = function()
        NewChargeEpoch()
        FormsChanged()
    end,
    PLAYER_REGEN_ENABLED = RegenEnabled,
    UI_SCALE_CHANGED = ScaleChanged,
    DISPLAY_SIZE_CHANGED = ScaleChanged,
    GAME_PAD_ACTIVE_CHANGED = GamepadChanged,
    GAME_PAD_CONNECTED = GamepadChanged,
    GAME_PAD_DISCONNECTED = GamepadChanged,
    INPUT_DEVICE_INTERFACE_TRANSITION = GamepadChanged,
}

-- Range checks and spell overlays can fire frequently in combat. Keep their
-- listeners absent when the matching paint feature is off; Refresh re-syncs
-- them after settings change without touching the stable event dispatcher.
local optionalEvents = {
    GAME_PAD_ACTIVE_CHANGED = true,
    GAME_PAD_CONNECTED = true,
    GAME_PAD_DISCONNECTED = true,
    INPUT_DEVICE_INTERFACE_TRANSITION = true,
    ACTION_RANGE_CHECK_UPDATE = true,
    SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = true,
    SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = true,
}
-- Context:Event's named option: the handler also runs in combat.
local IN_COMBAT = { inCombat = true }
-- The cooldown and state storms of the 2026-10-07 raid trace (60 s) reach
-- their handlers straight from the context's direct frame (Runtime.lua
-- DirectEvent), without RouteEvent and a Dispatch each:
-- SPELL_UPDATE_COOLDOWN 1,596, ACTIONBAR_UPDATE_COOLDOWN 739,
-- CURRENT_SPELL_CAST_CHANGED 381 and ACTIONBAR_UPDATE_STATE 278 events.
local DIRECT = { inCombat = true, direct = true }
local DIRECT_EVENTS = { ACTIONBAR_SLOT_CHANGED = DIRECT, SPELL_UPDATE_COOLDOWN = DIRECT, ACTIONBAR_UPDATE_COOLDOWN = DIRECT,
    CURRENT_SPELL_CAST_CHANGED = DIRECT, ACTIONBAR_UPDATE_STATE = DIRECT }
local function WantsPadEvent(event)
    return NS.Client.isForever and AB.AnyGamepadHidden() or event == "GAME_PAD_ACTIVE_CHANGED" and AB.padKeys
end

function AB.SyncPadEvent()
    if WantsPadEvent("GAME_PAD_ACTIVE_CHANGED") then
        M.context:Event("GAME_PAD_ACTIVE_CHANGED", GamepadChanged, IN_COMBAT)
    else
        M.context:RemoveEvent("GAME_PAD_ACTIVE_CHANGED")
    end
end

function AB.SyncOptionalEvents()
    local context = M.context
    if Virtual then Virtual.SyncEvents(context) end
    for event in pairs(optionalEvents) do
        local gamepadEvent = event == "GAME_PAD_ACTIVE_CHANGED" or event == "GAME_PAD_CONNECTED"
            or event == "GAME_PAD_DISCONNECTED" or event == "INPUT_DEVICE_INTERFACE_TRANSITION"
        local wanted = event == "ACTION_RANGE_CHECK_UPDATE" and M.config.rangeColoring
            or event ~= "ACTION_RANGE_CHECK_UPDATE" and M.config.procGlow ~= PROC_NONE
        if gamepadEvent then wanted = WantsPadEvent(event) end
        if wanted then
            context:Event(event, EVENTS[event], event == "ACTION_RANGE_CHECK_UPDATE" and DIRECT or IN_COMBAT)
        else
            context:RemoveEvent(event)
        end
    end
end

-- Visibility edges: a shown bar repaints from live state; a hidden bar
-- releases its range checks and is skipped by every walk.
local function Shown(header)
    local bar = M.active and AB.headers[header]
    if not bar or bar.hoverHideExiting then return end
    if bar.hideHoverActive then
        if header:GetAttribute("state-vis") == "fade" then
            bar.hover = bar.hoverSensor:IsMouseOver()
        end
        AB.UpdateAlpha(bar, false, nil, true)
        AB.ScheduleHoverSettle(bar)
        if bar.native then AB.RefreshNativeBar(bar)
        elseif bar.owned then AB.Painter.PaintBar(bar) end
        return
    end
    if bar.native then AB.RefreshNativeBar(bar) else AB.MarkBar(bar) end
end
local function Hidden(header)
    local bar = AB.headers[header]
    if not bar then return end
    if bar.hideHoverActive then
        bar.hover = nil
        AB.CancelHoverSettle(bar)
        AB.SetBarDormant(bar, true)
    end
    if not bar.owned then return end
    for i = 1, #bar.buttons do ReleaseRange(bar.buttons[i]) end
end

-- Page changes arrive from the restricted page handlers, also in combat.
-- Bar 1's buttons and those of a custom paged bar (Paging.lua) move in the
-- slot map. The bars' own paging (target, modifier, custom, opt-outs) fires
-- no ACTIONBAR_PAGE_CHANGED, so the cooldown manager's glows learn of it
-- from ActionsChanged.
local ACTIONS_CHANGED = "MSUFSuite.ActionBars.ActionsChanged"
function AB.OnHeaderAttribute(bar, name, value)
    if not M.active then return end
    if name == "actionpage" and (bar.index == MAIN_BAR or bar.customPage) then
        local buttons = bar.buttons
        for i = 1, #buttons do
            AB.InvalidateProc(buttons[i])
            UnmapButton(buttons[i])
        end
        AB.PageSlots(bar, value)
        for i = 1, #buttons do MapButton(buttons[i]) end
        if AB.flyoutMarkers then AB.Flyouts.BarMarkers(bar) end
        if bar.index == MAIN_BAR and not bar.native then protected.routing = true end
        AB.MarkBar(bar)
        EventRegistry:TriggerEvent(ACTIONS_CHANGED)
    elseif name == "msuf-launcher" and bar.hoverHideBlockerSlot ~= value then
        -- A secure page switch changed the active popup anchor. Sync Lua
        -- before the header changes visibility, without protected writes.
        bar.hoverHideBlockerSlot = value
        bar.hideHoverActive = not value or nil
        if value then AB.UpdateAlpha(bar, true) end
    elseif name == "state-vis" then
        -- Combat can end over an already shown bar. No OnShow runs in that
        -- transition, so cover a leave before the first AutoHide tick too.
        if value == "fade" and bar.hideHoverActive and bar.header:IsShown() then
            AB.ScheduleHoverSettle(bar)
        end
        if bar.hover then AB.HoverChanged(bar) else AB.UpdateAlpha(bar) end
    end
end
-- Hooked only on cooldowns StartDispatcher recorded in AB.cooldownOwner.
local function CooldownDone(frame)
    local rec = AB.cooldownOwner[frame]
    if not rec or not M.active then return end
    if rec.native then
        if not AB.directDuration and Visible(rec.bar) then AB.NativeButtons.Feedback(rec) end
    elseif rec.filled and Visible(rec.bar) then
        if rec.virtual then Virtual.Cooldown(rec) else Cooldown(rec) end
    end
end

function AB.StartDispatcher()
    local context = M.context
    GCD_RECOVERY = Constants.SpellCooldownConsts.GLOBAL_RECOVERY_CATEGORY
    AB.locActive = ActiveLossOfControl()
    for event, handler in pairs(EVENTS) do
        if not optionalEvents[event] then context:Event(event, handler, DIRECT_EVENTS[event] or IN_COMBAT) end
    end
    AB.SyncOptionalEvents()
    AB.cooldownOwner = AB.cooldownOwner or {}
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar and not bar.visHooked then
            bar.visHooked = true
            bar.header:HookScript("OnShow", Shown)
            bar.header:HookScript("OnHide", Hidden)
        end
    end
    for i = 1, #AB.owned do
        local rec = AB.owned[i]
        local cooldown = rec.button.cooldown
        if cooldown and not AB.cooldownOwner[cooldown] then
            AB.cooldownOwner[cooldown] = rec
            cooldown:HookScript("OnCooldownDone", CooldownDone)
        end
    end
    for index = 1, AB.ENUM.BAR.LAST_ACTION do
        local bar = AB.bars[index]
        if bar and (index == MAIN_BAR or bar.customPage) then AB.PageSlots(bar, bar.header:GetAttribute("actionpage")) end
    end
    Remap()
    AB.MarkAll()
end

function AB.StopDispatcher()
    if Virtual then Virtual.StopEvents(M.context) end
    for event in pairs(EVENTS) do M.context:RemoveEvent(event) end
    for i = 1, #AB.owned do
        local rec = AB.owned[i]
        if not rec.native then
            ReleaseRange(rec)
            SetGlow(rec, false)
        end
    end
    Dirty.Reset()
    AB.locActive = nil
end
