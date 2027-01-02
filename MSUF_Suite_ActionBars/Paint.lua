local _, P = ...
local NS, S = P.NS, P.Suite
-- Paint the Suite's buttons and maintain the slot map and filled lists.
local AB = P.ActionBars
local M, Virtual = AB.M, AB.VirtualPaint
local ENUM = AB.ENUM
local INDEPENDENT = ENUM.BAR.INDEPENDENT
local PROC_BLIZZARD, PROC_PIXEL, PROC_NONE = ENUM.PROC_GLOW.BLIZZARD, ENUM.PROC_GLOW.PIXEL, ENUM.PROC_GLOW.NONE
local USABLE = S.USABLE
local USABLE_OK, NO_POWER, UNUSABLE, OUT_OF_RANGE = USABLE.USABLE, USABLE.NO_POWER, USABLE.UNUSABLE, USABLE.OUT_OF_RANGE
local IsSecret, UNKNOWN_ICON = NS.IsSecret, 134400
local requiresQuantityTag = NS.Client.requiresQuantityTag and not NS.Client.SecretCaps
local DurationAlpha = NS.Client.DurationAlpha
local UpdateAssist = AB.UpdateAssist
local api = {}
local slotMap = {}
local chargeEpoch = 0
local rangeRefs = {}
local feedbackDesaturate, feedbackAlpha
local feedbackDuration, feedbackDesatCurve, feedbackAlphaCurve
local WalkNative
-- Distinguish a previously applied public nil from a secret count.
local NO_COUNT = {}
-- Blizzard keeps the vehicle/override page (133-144) alive separately.
local SPECIAL_FIRST, SPECIAL_LAST = 133, 144

-- Both clients use C_ActionBar duration objects. Resolve them on enable.
function AB.ResolveAPI()
    local bar = C_ActionBar
    api.HasAction = bar.HasAction
    api.Texture = bar.GetActionTexture
    api.DisplayCount = bar.GetActionDisplayCount
    api.CooldownDuration = bar.GetActionCooldownDuration
    feedbackDuration = api.CooldownDuration
    api.Charges = bar.GetActionCharges
    api.ChargeDuration = bar.GetActionChargeDuration
    api.LoC = bar.GetActionLossOfControlCooldownInfo
    api.LoCDuration = bar.GetActionLossOfControlCooldownDuration
    api.Usable = bar.IsUsableAction
    api.Current = bar.IsCurrentAction
    api.AutoRepeat = bar.IsAutoRepeatAction
    api.Equipped = bar.IsEquippedAction
    api.UsesText = bar.UsesActionText
    api.Text = bar.GetActionText
    api.InRange = bar.IsActionInRange
    api.EnableRange = bar.EnableActionRangeCheck
    api.Overlayed = C_SpellActivationOverlay.IsSpellOverlayed
    api.Override = C_Spell.GetOverrideSpell
    api.IsItem = bar.IsItemAction
    api.Quality = bar.GetProfessionQualityInfo
    if AB.desatCurve then return end
    local step = Enum.LuaCurveType.Step
    AB.desatCurve, AB.alphaCurve = C_CurveUtil.CreateCurve(), C_CurveUtil.CreateCurve()
    feedbackDesatCurve, feedbackAlphaCurve = AB.desatCurve, AB.alphaCurve
    AB.desatCurve:SetType(step)
    AB.alphaCurve:SetType(step)
    AB.desatCurve:AddPoint(0, 0)
    AB.desatCurve:AddPoint(0.001, 1)
end

-- Cooldown opacity curve: full alpha when ready, the setting while the
-- remaining (GCD-free) duration is above zero. Rebuilt on refresh only.
function AB.UpdateCurves()
    local config = M.config
    local desaturate, opacity = config.desaturateCooldown, config.cooldownAlpha
    feedbackDesaturate, feedbackAlpha = desaturate, opacity < 100
    AB.directDuration = not desaturate and opacity >= 100
    if AB.nativeCooldownHooked then AB.SyncNativeCooldownGate() end
    local alpha = opacity / 100
    if AB.curveAlpha == alpha then return end
    AB.curveAlpha = alpha
    local curve = feedbackAlphaCurve
    curve:ClearPoints()
    curve:AddPoint(0, 1)
    curve:AddPoint(0.001, alpha)
end

local function Visible(bar) return not bar.paintDormant and bar.header:IsVisible() end

------------------------------------------------------------------ range
local Tint = AB.TintIcon
function AB.SetTint(painter)
    Tint, AB.Painter.Tint = painter, painter
end

local function ReleaseRange(rec)
    local slot = rec.rangeSlot
    if not slot then return rec.rangeSpell and Virtual.WatchRange(rec) end -- Bar 10 watches spells.
    rec.rangeSlot, rec.outOfRange = nil, nil
    if rec.native then return end
    local count = (rangeRefs[slot] or 1) - 1
    if count > 0 then
        rangeRefs[slot] = count
        return
    end
    rangeRefs[slot] = nil
    -- Blizzard's still-visible buttons (vehicle, override, extra) own the
    -- special pages; the suite never switches those range checks off.
    if slot < SPECIAL_FIRST or slot > SPECIAL_LAST then api.EnableRange(slot, false) end
end

-- One reference per button. Read the initial range because there is no event.
local function AcquireRange(rec)
    local slot = rec.slot
    if rec.native then
        rec.rangeSlot = M.config.rangeColoring and slot or nil
        local inRange = rec.rangeSlot and api.InRange(slot)
        rec.outOfRange = not IsSecret(inRange) and inRange == false or nil
        return
    end
    if not M.config.rangeColoring or not rec.filled or not slot then
        ReleaseRange(rec)
        return
    end
    if rec.rangeSlot ~= slot then
        ReleaseRange(rec)
        rec.rangeSlot = slot
        local count = rangeRefs[slot] or 0
        rangeRefs[slot] = count + 1
        if count == 0 and (slot < SPECIAL_FIRST or slot > SPECIAL_LAST) then api.EnableRange(slot, true) end
    end
    local inRange = api.InRange(slot)
    rec.outOfRange = not IsSecret(inRange) and inRange == false or nil
end

------------------------------------------------------------------ paint parts
local function Usable(rec, usable, noMana)
    -- Range masks usability. Consume payloads now and resolve unknown state at the range edge.
    if usable == nil and rec.outOfRange and AB.style.rangeIcon and not AB.showCosts then
        Tint(rec)
        return
    end
    if usable == nil then usable, noMana = api.Usable(rec.slot) end
    rec.usable = (not IsSecret(usable) and usable) and USABLE_OK
        or (not IsSecret(noMana) and noMana) and NO_POWER or UNUSABLE
    Tint(rec)
end

local function State(rec, slotPaint)
    local slot, checked = rec.slot, false
    if M.config.castHighlight then
        local current = api.Current(slot)
        if not IsSecret(current) and current then
            checked = current
        else
            local repeating = api.AutoRepeat(slot)
            checked = not IsSecret(repeating) and repeating or false
        end
    end
    -- A check button can toggle itself on click, independently of action state.
    if slotPaint and rec.decorChecked == checked then
        local shown = rec.button:GetChecked()
        if not IsSecret(shown) and (shown == true) == checked then return end
    end
    rec.button:SetChecked(checked)
    rec.decorChecked = checked
    AB.UpdateDecorState(rec)
end

-- Cooldown forwards the checked maximum (0 if unavailable). A raw sample
-- marked true still needs validation. An unqueried slot is read here.
local function Count(rec, charges, limit)
    local slot, count = rec.slot, rec.button.Count
    if not count then return end
    local text = api.DisplayCount(slot)
    -- Only public counts can be compared on the next paint.
    if IsSecret(text) or text == false then
        count:SetText(text)
        rec.displayCount = nil
    else
        local seen = text == nil and NO_COUNT or text
        if rec.displayCount ~= seen then
            count:SetText(text)
            rec.displayCount = seen
        end
    end
    if M.config.hideEmptyCharges and rec.noChargeEpoch ~= chargeEpoch then
        if not limit or limit == true then
            if not limit then charges = api.Charges(slot) end
            limit = 0
            if not IsSecret(charges) and type(charges) == "table" then
                local maximum = charges.maxCharges
                if not IsSecret(maximum) and type(maximum) == "number" then limit = maximum end
            end
        end
        if limit > 1 then
            local current = charges.currentCharges
            if not IsSecret(current) and current == 0 then
                count:SetAlpha(0) -- Style can show a hidden count again.
                rec.countShown = false
                return charges, true
            end
        end
    end
    if not rec.countShown then
        count:SetAlpha(1)
        rec.countShown = true
    end
    return charges, limit and true
end

local function Text(rec)
    local name = rec.button.Name
    if not name then return end
    local text = ""
    if api.UsesText(rec.slot) then text = api.Text(rec.slot) end
    local secret = IsSecret(text)
    if secret or text == nil or rec.actionText ~= text then
        name:SetText(text)
        rec.actionText = not secret and text or nil
    end
end

local function Equipped(rec)
    local border = rec.button.Border
    if not border then return end
    local equipped = api.Equipped(rec.slot)
    if not IsSecret(equipped) and equipped then
        rec.borderHidden = nil
        border:SetVertexColor(0, 1, 0, .5)
        border:Show()
    elseif not rec.borderHidden then
        border:Hide()
        rec.borderHidden = true
    end
end

local function CooldownFeedback(rec, active)
    local button = rec.button
    local desaturate, alpha = feedbackDesaturate, feedbackAlpha
    if not desaturate and not alpha then
        if rec.feedback then
            rec.feedback = nil
            button.icon:SetDesaturation(0)
            button:SetAlpha(1)
        end
        return
    end
    rec.feedback = true
    if not active then
        button.icon:SetDesaturation(0)
        button:SetAlpha(1)
        return
    end
    local object = feedbackDuration(rec.slot, true)
    if not object then
        button.icon:SetDesaturation(0)
        button:SetAlpha(1)
        return
    end
    if not desaturate then
        button.icon:SetDesaturation(0)
    elseif requiresQuantityTag then
        local value = object:EvaluateRemainingDuration(feedbackDesatCurve)
        if IsSecret(value) then value = 0 end
        button.icon:SetDesaturation(value)
    else
        button.icon:SetDesaturation(object:EvaluateRemainingDuration(feedbackDesatCurve))
    end
    if not alpha then
        button:SetAlpha(1)
    elseif DurationAlpha then
        button:SetAlpha(DurationAlpha(object, feedbackAlphaCurve))
    else
        button:SetAlpha(object:EvaluateRemainingDuration(feedbackAlphaCurve))
    end
end

-- Some 12.1 slots return no duration, including known charge actions.
local function Swipe(frame, duration)
    if duration then
        frame:SetCooldownFromDurationObject(duration)
        return true
    end
    frame:Clear()
    return nil
end

-- Reuse public charge-type proof until a charge, spell or action change.
local function Cooldown(rec, charges, chargesQueried, slotPaint)
    local slot, button = rec.slot, rec.button
    local cooldown, charge, loc, replace, limit = button.cooldown, button.chargeCooldown, button.lossOfControlCooldown
    if loc and AB.locActive then
        local lossInfo = api.LoC(slot)
        local shown = lossInfo and lossInfo.isActive
        if not IsSecret(shown) and shown then
            replace = lossInfo.shouldReplaceNormalCooldown == true
            rec.locCooldownShown = Swipe(loc, api.LoCDuration(slot))
        elseif rec.locCooldownShown then
            loc:Clear()
            rec.locCooldownShown = nil
        end
    elseif loc and rec.locCooldownShown then
        loc:Clear()
        rec.locCooldownShown = nil
    end
    if charge and rec.noChargeEpoch ~= chargeEpoch then
        if not chargesQueried and rec.chargeTypeEpoch == chargeEpoch then
            if not replace then
                local span = api.ChargeDuration(slot)
                if span then charge:SetCooldownFromDurationObject(span) else charge:Clear() end
                rec.chargeCooldownShown = span and true
            elseif rec.chargeCooldownShown then
                charge:Clear()
                rec.chargeCooldownShown = nil
            end
        else
            if not chargesQueried then charges = api.Charges(slot) end
            limit = 0
            if not IsSecret(charges) and type(charges) == "table" then
                local recharging = charges.isActive
                local hidden = IsSecret(recharging)
                if not hidden and recharging and not replace then
                    rec.chargeCooldownShown = Swipe(charge, api.ChargeDuration(slot))
                elseif not hidden and rec.chargeCooldownShown then
                    charge:Clear()
                    rec.chargeCooldownShown = nil
                end
                -- Public zero with an inactive swipe rules out charges for this epoch.
                local maximum = charges.maxCharges
                if not IsSecret(maximum) and type(maximum) == "number" then
                    limit = maximum
                    if maximum > 0 then
                        rec.chargeTypeEpoch = chargeEpoch
                    elseif maximum == 0 and not hidden and recharging == false then
                        rec.noChargeEpoch, rec.chargeTypeEpoch = chargeEpoch, nil
                    end
                end
            end
        end
    end
    if not replace then
        local duration = api.CooldownDuration(slot)
        -- The native setter clears zero spans. Skip redundant public clears.
        if slotPaint and duration and not duration:HasSecretValues() and duration:IsZero() then
            if rec.cooldownShown then cooldown:Clear() end
            rec.cooldownShown = nil
        elseif duration then
            cooldown:SetCooldownFromDurationObject(duration)
            rec.cooldownShown = true
        else
            cooldown:Clear()
            rec.cooldownShown = nil
        end
    elseif rec.cooldownShown then
        cooldown:Clear()
        rec.cooldownShown = nil
    end
    if not AB.directDuration or rec.feedback then CooldownFeedback(rec, not replace) end
    return charges, limit
end

------------------------------------------------------------------ glows
-- Cache spell IDs until repaint. Reread macros and opaque actions on each
-- proc event because modifiers can change spells. Flyouts rescan their slots.
local GLOW_NONE, GLOW_SPELL, GLOW_DYNAMIC, GLOW_FLYOUT = 0, 1, 2, 3

-- The action's kind, ID and subtype; nothing while any of them is secret.
local function ReadAction(slot)
    local kind, id, sub = GetActionInfo(slot)
    if IsSecret(kind) or IsSecret(id) or IsSecret(sub) then return end
    return kind, id, sub
end

-- The spell a proc glow matches on this action, else its flyout.
local function ActionSpell(slot)
    local kind, id, sub = ReadAction(slot)
    if kind == "spell" or (kind == "macro" and sub == "spell") then return id end
    if kind == "flyout" then return nil, id end
end

local function ButtonSpell(rec)
    if not rec.virtual then return ActionSpell(rec.slot) end
    local action = rec.virtualAction
    if action and action.kind == "flyout" then return nil, action.id end
    return Virtual.Spell(action)
end

-- The override the client currently applies to a spell, else nil.
local function OverrideOf(spell)
    local override = api.Override(spell)
    if IsSecret(override) or type(override) ~= "number" or override == spell then return nil end
    return override
end

-- Caches what GlowMatch compares; returns the action's spell or flyout.
local function CacheAction(rec)
    local kind, id, sub
    if rec.virtual then
        kind, id, sub = Virtual.ActionInfo(rec.virtualAction)
    else
        kind, id, sub = ReadAction(rec.slot)
        if not rec.native and (sub == "assistedcombat" or rec.rotation) then AB.Rotation(rec, sub == "assistedcombat") end
    end
    rec.procPending, rec.glowOverride = nil, nil
    if kind == "spell" and not IsSecret(id) and type(id) == "number" then
        local override = OverrideOf(id)
        rec.glowKind, rec.glowID, rec.glowOverride = GLOW_SPELL, id, override
        AB.RouteProc(rec, id, override)
        return id
    elseif kind == "flyout" then
        AB.RouteProc(rec, nil, nil, true)
        rec.glowKind, rec.glowID = GLOW_FLYOUT, id
        return nil, id
    elseif kind == "macro" or kind == "spell" or kind == nil then
        AB.RouteProc(rec, nil, nil, true)
        rec.glowKind, rec.glowID = GLOW_DYNAMIC, nil
        if sub == "spell" then return id end
        return
    end
    rec.glowKind, rec.glowID = GLOW_NONE, nil
    AB.RouteProc(rec)
end

local AlertAvailable, ShowAlert, HideAlert = AB.AlertAvailable, AB.ShowAlert, AB.HideAlert

-- Shaped buttons use their ring for the interaction glow.
local function PixelGlow(rec)
    if rec.roundLook or AB.style.round then
        AB.ShowEdges(rec.glowEdges, false)
        AB.GlowRing(rec, true)
        return
    end
    AB.GlowRing(rec, false)
    local style = AB.style
    AB.PlaceEdges(AB.Edges(rec, "glowEdges", "OVERLAY", 7), rec.button, 2, style.ir, style.ig, style.ib, 1)
end

-- Repaint visible pixel glows on style changes because SetGlow skips unchanged glows.
function AB.RecolorGlow(rec)
    -- A switch away from the pixel glow repaints that glow right after
    -- (SetGlow); its ring was parked in this style pass (Decorations.lua).
    if rec.glow and rec.glowMode == PROC_PIXEL
        and (M.config.procGlow == PROC_PIXEL or M.config.procGlow == PROC_BLIZZARD
            and not AlertAvailable(rec.button.SpellActivationAlert)) then
        PixelGlow(rec)
    end
end

local function SetGlow(rec, show)
    local mode, button = M.config.procGlow, rec.button
    if show and mode == PROC_BLIZZARD and not AlertAvailable(button.SpellActivationAlert) then mode = PROC_PIXEL end
    if rec.glow == show and rec.glowMode == mode then return end
    -- Hide whatever the previous mode drew before switching.
    if rec.glow then
        if rec.glowMode == PROC_BLIZZARD then HideAlert(button) end
        AB.ShowEdges(rec.glowEdges, false)
        AB.GlowRing(rec, false)
    end
    rec.glow, rec.glowMode = show, mode
    if not show then return end
    if mode == PROC_BLIZZARD then
        if ShowAlert(button) then return end
        rec.glowMode = PROC_PIXEL
    end
    if rec.glowMode == PROC_PIXEL then PixelGlow(rec) end
end

local function GlowCheck(rec)
    local spell, flyout = CacheAction(rec)
    local show = false
    if spell then
        local overlayed = api.Overlayed(spell)
        show = not IsSecret(overlayed) and overlayed or false
        if not show and rec.glowOverride then
            overlayed = api.Overlayed(rec.glowOverride)
            show = not IsSecret(overlayed) and overlayed or false
        end
    elseif flyout then
        local _, _, slots = GetFlyoutInfo(flyout)
        for i = 1, not IsSecret(slots) and type(slots) == "number" and slots or 0 do
            local id = GetFlyoutSlotInfo(flyout, i)
            local overlayed = not IsSecret(id) and id and api.Overlayed(id)
            if not IsSecret(overlayed) and overlayed then
                show = true
                break
            end
        end
    end
    SetGlow(rec, show and M.config.procGlow ~= PROC_NONE)
end

------------------------------------------------------------------ spell cooldown routes
-- SPELL_UPDATE_COOLDOWN routes by current spell and override, plus the
-- previous pair on the same slot. A dropped override can still report a
-- final cooldown without a base (CooldownViewerItemDataMixin:SetOverrideSpell).
-- RouteSpell populates and reuses these lists after GlowCheck.
local spellButtons = {}

local function Join(rec, id)
    if id == nil then return end
    local list = spellButtons[id]
    if not list then
        list = {}
        spellButtons[id] = list
    end
    for i = 1, #list do
        if list[i] == rec then return end
    end
    list[#list + 1] = rec
end

local function Leave(rec, id, a, b, c, d)
    if id == nil or id == a or id == b or id == c or id == d then return end
    local list = spellButtons[id]
    for i = #list, 1, -1 do
        if list[i] == rec then
            table.remove(list, i)
            return
        end
    end
end

local function SetRoute(rec, spell, override, previous, previousOverride)
    Leave(rec, rec.cdSpell, spell, override, previous, previousOverride)
    Leave(rec, rec.cdOverride, spell, override, previous, previousOverride)
    Leave(rec, rec.cdPrevious, spell, override, previous, previousOverride)
    Leave(rec, rec.cdPreviousOverride, spell, override, previous, previousOverride)
    rec.cdSpell, rec.cdOverride, rec.cdPrevious, rec.cdPreviousOverride = spell, override, previous, previousOverride
    Join(rec, spell)
    Join(rec, override)
    Join(rec, previous)
    Join(rec, previousOverride)
end

local function UnrouteSpell(rec)
    if rec.cdSpell == nil and rec.cdOverride == nil and rec.cdPrevious == nil and rec.cdPreviousOverride == nil then return end
    SetRoute(rec, nil, nil, nil, nil)
    rec.cdSlot = nil
end

-- Bar 1's own and form pages hold slots 1-120. Above them it pages to the
-- skyriding (Forever: possess), vehicle, possess, temporary shapeshift and
-- override pages, whose spells may get their cooldowns only through
-- ACTIONBAR_UPDATE_COOLDOWN, which Blizzard's own buttons follow: bar 1
-- stays off the routes there. The other bars hold fixed player slots (bars
-- 6-8 at 145-180).
local LAST_PAGE_SLOT, MAIN_BAR = 120, ENUM.BAR.MAIN

local function RouteSpell(rec)
    local spell = rec.glowKind == GLOW_SPELL and rec.glowID or nil
    if spell and rec.bar.index == MAIN_BAR and rec.slot > LAST_PAGE_SLOT then spell = nil end
    if not spell then
        UnrouteSpell(rec)
        return
    end
    local override = rec.glowOverride
    local oldSpell, oldOverride = rec.cdSpell, rec.cdOverride
    local action = rec.virtualAction or rec.slot
    if spell == oldSpell and override == oldOverride and rec.cdSlot == action then return end
    -- The IDs the button leaves stay listed for one change on the same slot;
    -- another slot (a page) starts without them.
    local previous, previousOverride
    if rec.cdSlot == action then
        if oldSpell ~= spell and oldSpell ~= override then previous = oldSpell end
        if oldOverride ~= spell and oldOverride ~= override then previousOverride = oldOverride end
    end
    SetRoute(rec, spell, override, previous, previousOverride)
    rec.cdSlot = action
end

-- Route the payload-less event directly in the filled list. A spell with
-- no charges in this epoch only needs the named spell event. The epoch can
-- change in a setter, so check the live route as each button is reached.
local function ActionCooldowns(filled, pending, skipPass, withCount)
    for i = 1, #filled do
        local rec = filled[i]
        if rec.paintedPass == skipPass then
            pending[rec] = nil
        elseif rec.cdSpell == nil or rec.button.chargeCooldown and rec.noChargeEpoch ~= chargeEpoch then
            pending[rec] = nil
            if withCount then Count(rec, Cooldown(rec)) else Cooldown(rec) end
        elseif withCount then
            Count(rec)
        end
    end
end

------------------------------------------------------------------ buttons
local function Clear(rec)
    AB.HideQuality(rec)
    local button = rec.button
    rec.filled, rec.tex, rec.displayCount, rec.actionText, rec.iconShown = false, nil, nil, nil, nil
    if button.icon then
        button.icon:SetTexture(nil)
        button.icon:Hide()
    end
    button.cooldown:Clear()
    if button.chargeCooldown then button.chargeCooldown:Clear() end
    if button.lossOfControlCooldown then button.lossOfControlCooldown:Clear() end
    rec.cooldownShown, rec.chargeCooldownShown, rec.locCooldownShown, rec.noChargeEpoch = nil, nil, nil, nil
    rec.chargeTypeEpoch = nil
    if button.Count then button.Count:SetText("") end
    if button.Name then button.Name:SetText("") end
    if button.Border then button.Border:Hide() end
    button:SetChecked(false)
    if rec.rotation then rec.rotation:Hide() end
    if rec.decorChecked then
        rec.decorChecked = false
        AB.UpdateDecorState(rec)
    end
    if rec.feedback then
        rec.feedback = nil
        if button.icon then
            button.icon:SetDesaturation(0)
        end
        button:SetAlpha(1)
    end
    rec.glowKind, rec.glowID, rec.glowOverride, rec.procPending = GLOW_NONE, nil, nil, nil
    AB.RouteProc(rec)
    UnrouteSpell(rec)
    SetGlow(rec, false)
    ReleaseRange(rec)
    if rec.keyRange then rec.outOfRange = nil AB.RangeKey(rec) end
    if rec.costText then AB.SpellCosts.Paint(rec) end
end

local function ProfessionQuality(rec)
    local item = api.IsItem(rec.slot)
    AB.SetQuality(rec, not IsSecret(item) and item and api.Quality(rec.slot))
end

local function Paint(rec, slotPaint)
    local slot = rec.slot
    local has = slot and api.HasAction(slot)
    if IsSecret(has) or not has then
        Clear(rec)
        UpdateAssist(rec)
        return
    end
    rec.noChargeEpoch, rec.chargeTypeEpoch = nil, nil
    rec.filled = true
    local icon = rec.button.icon
    local texture = api.Texture(slot)
    local secret = IsSecret(texture)
    if secret and NS.Client.SecretCaps and not NS.Client.HasSecretCaps(texture, NS.Client.SecretCaps.Asset) then
        texture, secret = UNKNOWN_ICON, false
    end
    if secret or texture == nil or rec.tex ~= texture then
        icon:SetTexture(texture)
        rec.tex = not secret and texture or nil
    end
    if not rec.iconShown then icon:Show() end
    rec.iconShown = true
    if rec.tintGen ~= AB.styleGen then rec.tint, rec.tintGen = nil, AB.styleGen end
    AcquireRange(rec)
    Usable(rec)
    State(rec, slotPaint)
    local charges, chargesQueried = Count(rec)
    Text(rec)
    Equipped(rec)
    ProfessionQuality(rec)
    Cooldown(rec, charges, chargesQueried, slotPaint)
    GlowCheck(rec)
    RouteSpell(rec)
    UpdateAssist(rec)
    if AB.showCosts then AB.SpellCosts.Paint(rec) end
end

-- The cooldown route can change even when the icon does not.
local function Icon(rec)
    local texture = api.Texture(rec.slot)
    if rec.tex ~= nil and not IsSecret(texture) and texture == rec.tex then
        local spell = rec.cdSpell
        if not spell then
            if AB.procRoutesStale and rec.glowKind == GLOW_SPELL then GlowCheck(rec) end
            return
        end
        local kind, id = ReadAction(rec.slot)
        if kind == "spell" and id == spell and OverrideOf(spell) == rec.cdOverride then
            if rec.procPending then CacheAction(rec) end
            return
        end
    end
    Paint(rec)
end

local function Refill(bar)
    local filled, count = bar.filled, 0
    for i = 1, #bar.buttons do
        local rec = bar.buttons[i]
        rec.refillFilled = rec.filled
        if rec.filled and i <= (bar.count or 12) then
            count = count + 1
            filled[count] = rec
        end
    end
    for i = count + 1, #filled do filled[i] = nil end
end

-- slotMap: slot -> the owned buttons showing it. A slot's list is created
-- the first time a button shows that slot and reused afterwards.
local function MapButton(rec)
    local slot = rec.slot
    if not slot then return end
    local list = slotMap[slot]
    if not list then
        list = { markerGeneration = -1, markerShown = false }
        slotMap[slot] = list
    end
    list.markerGeneration = -1
    list[#list + 1] = rec
end

local function UnmapButton(rec)
    local list = rec.slot and slotMap[rec.slot]
    if not list then return end
    for i = #list, 1, -1 do
        if list[i] == rec then
            table.remove(list, i)
            return
        end
    end
end

local function Remap()
    for _, list in pairs(slotMap) do
        for i = #list, 1, -1 do list[i] = nil end
    end
    for i = 1, #AB.owned do
        local rec = AB.owned[i]
        rec.noChargeEpoch, rec.chargeTypeEpoch = nil, nil
        MapButton(rec)
    end
end

-- Page flips keep their command. Only bindings and the active pad change a label.
local function KeyTexts(bar)
    for i = 1, #bar.buttons do
        local rec = bar.buttons[i]
        local text = rec.keyText or (rec.owned and rec.button.HotKey)
        if text then AB.PaintKey(rec, text) end
    end
end

local function AllKeyTexts()
    local previous = AB.padKeys
    AB.padKeys = nil
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar then KeyTexts(bar) end
    end
    if previous ~= AB.padKeys then AB.SyncPadEvent() end
end

local function PaintBar(bar)
    if not bar.owned or bar.native then return end
    local first = bar.buttons[1]
    local paint = first and first.virtual and Virtual.Paint or Paint
    for i = 1, #bar.buttons do paint(bar.buttons[i]) end
    Refill(bar)
end

local function Walk(fn)
    local bars = AB.bars
    for index = 1, 10 do
        local bar = bars[index]
        if bar and not bar.native and Visible(bar) then
            local filled = bar.filled
            local paint = fn
            if index == INDEPENDENT and filled[1] and filled[1].virtual then paint = Virtual.walk[fn] or fn end
            for i = 1, #filled do paint(filled[i]) end
        end
    end
end

WalkNative = function(fn)
    if AB.nativeFeedbackVisible == false then return end
    local bars = AB.bars
    for index = 1, 8 do
        local bar = bars[index]
        if bar and bar.native and Visible(bar) then
            for i = 1, #bar.buttons do
                local rec = bar.buttons[i]
                if rec.button:IsVisible() then fn(rec) end
            end
        end
    end
end

function AB.ShowTooltip(rec)
    if not rec.filled or not (rec.virtual or rec.slot) or NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, rec.button)
    if rec.virtual then
        Virtual.Tooltip(rec)
    else
        GameTooltip:SetAction(rec.slot)
    end
end

-- Charge reads are skipped for actions known to have no charges until the
-- next charge-related event starts a new epoch.
local function NewChargeEpoch() chargeEpoch = chargeEpoch + 1 end

-- Diagnostics: the number of suite range references held.
function AB.Diagnostics.RangeReferences()
    local total = 0
    for _, count in pairs(rangeRefs) do total = total + count end
    return total
end

AB.Painter = {
    api = api, slotMap = slotMap, Visible = Visible, NewChargeEpoch = NewChargeEpoch,
    spellButtons = spellButtons, ActionCooldowns = ActionCooldowns,
    Tint = Tint, SetTint = AB.SetTint, ReleaseRange = ReleaseRange, AcquireRange = AcquireRange,
    Usable = Usable, State = State, Count = Count, Cooldown = Cooldown, CooldownFeedback = CooldownFeedback,
    CacheAction = CacheAction, ActionSpell = ActionSpell, ButtonSpell = ButtonSpell, SetGlow = SetGlow, GlowCheck = GlowCheck,
    Clear = Clear, RouteSpell = RouteSpell,
    GLOW_SPELL = GLOW_SPELL, GLOW_DYNAMIC = GLOW_DYNAMIC, GLOW_FLYOUT = GLOW_FLYOUT,
    Paint = Paint, Icon = Icon, Refill = Refill, MapButton = MapButton, UnmapButton = UnmapButton, Remap = Remap,
    AllKeyTexts = AllKeyTexts, PaintBar = PaintBar, Walk = Walk, WalkNative = WalkNative,
}
