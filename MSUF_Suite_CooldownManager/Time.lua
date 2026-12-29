local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Only verified fields drive Lua decisions. Opaque timings and counts go
-- directly to native sinks. Keep event handlers allocation-free.
local K = C.Const
local COMBAT_POTION, HEALTH_POTION = K.SPELL_CATEGORY.COMBAT_POTION, K.SPELL_CATEGORY.HEALTH_POTION
local STOCK = C.Presets.STOCK
local DESAT = K.DESAT
local TrackingBars, views = C.TrackingBars, C.views
local Time = {}
C.Time = Time
local issecret, AnySecret = NS.IsSecret, hasanysecretvalues
local requiresQuantityTag = NS.Client.requiresQuantityTag and not NS.Client.SecretCaps
local ScalarColor = NS.Client.ScalarColor
local Dispatch = S.Dispatch
local EMPTY = C.EMPTY
local wipe = C.wipe
local GetItemCooldown = C_Item.GetItemCooldown
local GetCategoryCooldown = C_Spell.GetItemCooldown
local GetItemCount = C_Item.GetItemCount
local GetInventoryItemCooldown = GetInventoryItemCooldown
local GetTotemInfo, GetTotemDuration = GetTotemInfo, GetTotemDuration
local CreateDuration = C_DurationUtil.CreateDuration
local GetTime = GetTime
local LiveReads = C.QueryReads.LiveReads
Time.LiveReads = LiveReads
Time.NewReads = C.QueryReads.NewReads

local flushReads = Time.NewReads()
local activeReads = LiveReads
function Time.BeginQueries()
    if activeReads == flushReads then return false end
    activeReads = flushReads
    return true
end
function Time.EndQueries()
    activeReads = LiveReads
    flushReads.clear()
end
-- Ready alerts need a real cooldown of at least this long; items treat
-- anything up to a global cooldown as no cooldown.
local READY_MIN, GCD_MAX = 2, 1.5

------------------------------------------------------------------ curves
-- Resolved on bind and on behavior/choice changes only, never per event.
local function Curves(icon, entry, view, queries)
    local ov = entry.ov or EMPTY
    icon.watchCharges = view.readyPulse or view.bling and not view.numbers and ((view.flashStyle or 1) > 1 or (view.readyTrigger or 1) > 1)
    if icon.curveEntry ~= entry or not icon.watchCharges then icon.pulseSpell = nil end
    icon.curveEntry, icon.curveOv, icon.curveGen = entry, ov, view.behaviorGen
    local desat = ov.desat
    local on = desat == DESAT.ALWAYS or (desat ~= DESAT.NEVER and view.desat == true)
    icon.desatCurve = not view.numbers and on and K.DesatCurve() or nil
    local ready = ov.readyAlpha or view.readyAlpha or 100
    local cooling = ov.cdAlpha or view.cdAlpha or 100
    icon.readyAlpha, icon.coolAlpha = ready / 100, cooling / 100
    icon.lowAlpha = (ov.powerAlpha or view.cdAlpha or 100) / 100
    local gray = ov.powerDesat
    if gray == nil then gray = view.desat end
    icon.lowDesat = not view.numbers and gray and 1 or 0
    icon.alphaCurve = (ready ~= 100 or cooling ~= 100) and K.StepCurve(ready, cooling) or nil
    icon.chargeAlphaCurve = ov.hideAvailableCharges and K.StepCurve(0, 100) or nil
    local hide = ov.hideReady
    if hide == nil then hide = view.hideReady == true end
    icon.hideCooling = ov.hideCooling == true
    local bag = entry.src == "i" or entry.spellCategory ~= nil and entry.spellCategory ~= 0
    icon.checkStock = entry.hideEmpty or view.hideOutOfStock == true and bag
    icon.checkCharges = view.hideNoCharges and entry.charges and not bag and not entry.equipSlot and entry.src ~= "e"
    icon.hideReady = hide and not icon.hideCooling
    icon.needsEnd = icon.hideCooling or icon.checkCharges or view.readyPulse or ov.sound or ov.tts or ov.usedSound
    icon.blackMode = not view.numbers and K.Pick(ov, view, "blackCooldown") == true
    icon.primary = nil
    icon.mainRule = icon.blackMode or icon.needsEnd or ov.coolingGlow or ov.castSound
    if not icon.mainRule then entry.mainCooling = nil end
    if icon.waking and not icon.needsEnd then C.DisplayRules.Away(icon, false) end
    if not icon.blackMode and icon.black then C.DisplayRules.Black(entry, icon, false) end
    -- Effects.Regate also hides unusable or inactive icons.
    local form = (ov.formRule or 0) > 0
    entry.formHidden = form and C.DisplayRules.FormHidden(ov) or nil
    local gate = (ov.usableOnly == true or ov.procOnly == true or form) or nil
    icon.gate = gate
    if gate or entry.gated then C.Effects.SeedGate(entry, queries) end
    -- The item memo holds curve results: new curves repaint on the next refresh.
    icon.itemStart = nil
end
-- Plain feedback changes neither the cooldown swipe nor the recharge timer.
local function Plain(icon, gray, alpha)
    if icon.fbDesat ~= gray then
        icon.fbDesat = gray
        icon.tex:SetDesaturation(gray)
    end
    if icon.fbAlpha ~= alpha then
        icon.fbAlpha = alpha
        icon:SetAlpha(alpha)
    end
end
local function Held(icon) Plain(icon, 1, icon.coolAlpha or 1) end

local function Feedback(icon, duration, low, deferBar)
    icon.mainDuration = duration
    if icon.durationBar and not deferBar then TrackingBars.Duration(icon, duration) end
    if low then return Plain(icon, icon.lowDesat, icon.lowAlpha) end
    local desat = duration and icon.desatCurve
    local alpha = icon.alphaCurve
    if desat then
        local value = duration:EvaluateRemainingDuration(desat)
        if requiresQuantityTag and issecret(value) then value = 0 end
        icon.tex:SetDesaturation(value)
        icon.fbDesat = nil
    elseif icon.fbDesat ~= 0 then
        icon.fbDesat = 0
        icon.tex:SetDesaturation(0)
    end
    if alpha and duration then
        local value = duration:EvaluateRemainingDuration(alpha)
        if ScalarColor then value = ScalarColor(value) end
        icon:SetAlpha(value)
        icon.fbAlpha = nil
    else
        local value = alpha and icon.readyAlpha or 1
        if icon.fbAlpha ~= value then
            icon.fbAlpha = value
            icon:SetAlpha(value)
        end
    end
end
-- cdReal marks a main swipe whose end is the end of the real cooldown (a
-- GCD-free spell duration or an item cooldown); Done reads it.
local function ClearMain(icon)
    icon.cdReal = nil
    if icon.cdSet ~= false then
        icon.cdSet = false
        icon.cd:Clear()
        if icon.chargeSet then TrackingBars.UpdateChargeText(icon) end
    end
end
local function ClearCharge(icon)
    local cooldown = icon.chargeCd
    if cooldown and icon.chargeSet ~= false then
        icon.chargeSet = false
        cooldown:Clear()
        TrackingBars.UpdateChargeText(icon)
    end
end
local function CountOff(icon)
    if icon.countOff ~= true then
        icon.countOff = true
        icon.count:SetText("")
    end
end
local function ShowCount(icon, count)
    if icon.countOff ~= false or icon.lastCount ~= count then
        icon.countOff, icon.lastCount = false, count
        icon.count:SetText(count)
    end
end
------------------------------------------------------------------ spells
-- Trust isOnGCD during SPELL_UPDATE_COOLDOWN, otherwise prefer a plain GCD-free duration or the last known state.
local function Real(info, duration, previous)
    if duration and not duration:HasSecretValues() then
        local active = duration:IsActive()
        if not issecret(active) then return active == true, true end
    end
    if previous ~= nil then return previous, false end
    local gcd = info.isOnGCD
    return issecret(gcd) or not gcd, false
end
-- Keep a running recharge independent of the main cooldown. If a GCD hid
-- the last known cooldown state, a public "not recharging" settles it.
local function ChargeState(entry, icon, spell, cooling, exact, reads, reason)
    local charges = reads.charges(spell)
    if issecret(charges) then charges = nil end
    local rechargeDuration, maximum = nil, 0
    entry.fullyCharged = nil
    if charges then
        maximum = charges.maxCharges
        if issecret(maximum) or type(maximum) ~= "number" then maximum = 0 end
    end
    if maximum > 1 then
        local state = charges.isActive
        if issecret(state) then state = nil end
        if icon.watchCharges then C.Pulse.Charges(entry, icon, charges, maximum, state, cooling, exact, reason) end
        if state == true then
            rechargeDuration = reads.chargeDuration(spell)
            if issecret(rechargeDuration) then rechargeDuration = nil end
            if rechargeDuration then
                local cooldown = icon.chargeCd or C.Icons.ChargeCooldown(icon)
                cooldown:SetCooldownFromDurationObject(rechargeDuration, true)
                if not icon.chargeSet then
                    icon.chargeSet = true
                    if not icon.cdSet then TrackingBars.UpdateChargeText(icon) end
                end
            else
                ClearCharge(icon)
            end
            if not cooling and entry.cooling then cooling = true end
        else
            ClearCharge(icon)
            if state == false then
                entry.fullyCharged = true
                if not exact then cooling, icon.primary = false, false end
            end
        end
    else
        if charges or issecret(spell) or icon.pulseSpell ~= spell then icon.pulseSpell = nil end
        ClearCharge(icon)
    end
    if icon.checkCharges then icon.noCharges = C.DisplayRules.NoCharges(charges, maximum, icon.primary) end
    if icon.durationBar then
        TrackingBars.Duration(icon, rechargeDuration or icon.mainDuration)
        TrackingBars.Charges(icon, charges, rechargeDuration, maximum)
    end
    local chargeCurve = icon.chargeAlphaCurve
    if chargeCurve and maximum > 1 and not C.state.preview then
        local duration = icon.mainDuration
        if duration then
            local value = duration:EvaluateRemainingDuration(chargeCurve)
            if ScalarColor then value = ScalarColor(value) end
            icon:SetAlpha(value)
        else
            icon:SetAlpha(0)
        end
        icon.fbAlpha = nil
    end
    if icon.bling then C.Icons.Bling(icon, maximum > 1, icon.cdSet and not cooling) end
    return cooling
end
local function GCDFeedback(entry, icon, spell, reason, reads, info, duration, charged)
    local cooling, exact
    if not icon.cdSet and duration then
        icon.cdSet = true
        if icon.chargeTime then TrackingBars.UpdateChargeText(icon) end
    end
    if reason == "cooldown" then
        local gcd = info.isOnGCD
        if issecret(gcd) then cooling = true
        elseif gcd == true then
            Feedback(icon, nil, entry.resourceLow, charged)
            return false, true
        else cooling = not gcd end
        exact = true
    end
    if not exact or icon.desatCurve or icon.alphaCurve or icon.chargeAlphaCurve then
        duration = reads.duration(spell, true)
        if issecret(duration) then duration = nil end
    end
    if not exact then cooling, exact = Real(info, duration, entry.cooling) end
    Feedback(icon, duration, entry.resourceLow and not cooling, charged)
    return cooling, exact
end
-- "recharge" needs only the charge and count when the main swipe is clear.
local function SpellState(entry, icon, spell, reason, reads, bagCount)
    local cooling, exact
    local ov, charged = entry.ov, entry.charges
    if charged == nil then charged = true end -- Unknown spells still need a charge query.
    if reason == "expired" then
        cooling, exact = false, true
        if ov.actionUsableGlow then C.ActionUsableGlows.Cooldown(entry, false) end
        ClearMain(icon)
        Feedback(icon, nil, entry.resourceLow, charged)
    elseif reason == "recharge" and icon.cdSet ~= true then
        cooling, exact = entry.cooling == true, false
    else
        local info = reads.cooldown(spell)
        local hidden = issecret(info)
        local active = not hidden and info and info.isActive
        if hidden or info and issecret(active) then
            if ov.actionUsableGlow then C.ActionUsableGlows.Cooldown(entry, true) end
            return nil
        end
        if active then
            local showGCD = entry.indexedShowGCD
            if showGCD == nil or entry.indexedGCDChoices ~= ov then
                showGCD = ov and ov.showGCD
                if showGCD == nil then showGCD = C.state.showGCD end
            end
            local ignoreGCD = showGCD ~= true
            local duration = reads.duration(spell, ignoreGCD)
            if issecret(duration) then duration = nil end
            if duration then
                icon.cd:SetCooldownFromDurationObject(duration, true)
                icon.cdReal = ignoreGCD
            else ClearMain(icon) end
            if ignoreGCD then
                if reason == "cooldown" then
                    local gcd = info.isOnGCD
                    cooling, exact = issecret(gcd) or not gcd, true
                else cooling, exact = Real(info, duration, entry.cooling) end
                if duration then
                    local previous = icon.cdSet
                    icon.cdSet = not charged or cooling and (exact or previous ~= false)
                    if previous ~= icon.cdSet and icon.chargeSet then TrackingBars.UpdateChargeText(icon) end
                end
                Feedback(icon, duration, entry.resourceLow and not cooling, charged)
            else cooling, exact = GCDFeedback(entry, icon, spell, reason, reads, info, duration, charged) end
        else
            cooling, exact = false, true
            ClearMain(icon)
            Feedback(icon, nil, entry.resourceLow, charged)
        end
        if ov.actionUsableGlow then C.ActionUsableGlows.Timing(entry, info, active, cooling, exact) end
    end
    if icon.mainRule then -- Preserve the main answer before a recharge can hold it.
        icon.primary = cooling
        if not exact and entry.mainCooling ~= nil then icon.primary = entry.mainCooling end
    end
    if not charged then
        entry.fullyCharged = nil
        icon.pulseSpell = nil
        if icon.chargeCd then ClearCharge(icon) end
        if icon.durationBar then TrackingBars.Charges(icon, false, nil) end
        if icon.bling then C.Icons.Bling(icon, false, icon.cdSet and not cooling) end
    else
        cooling = ChargeState(entry, icon, spell, cooling, exact, reads, reason)
    end
    if bagCount then return cooling end -- CategoryCount owns potion and healthstone stacks.
    if icon.stackOn then
        icon.count:SetText(reads.displayCount(spell))
        icon.countOff = false
        icon.lastCount = nil
    elseif not icon.countOff then CountOff(icon) end
    return cooling
end
------------------------------------------------------------------ bag counts
-- Bag changes invalidate rank totals. Healthstones also refresh uses with their timing.
local totals, counts, uncertain, countsStale = {}, {}, {}, true
local selectedItems, heldItems = {}, {}
function Time.BagsChanged() countsStale = true end
local function RefreshCounts()
    countsStale = false
    wipe(totals)
    wipe(uncertain)
    wipe(counts)
    wipe(heldItems)
end
local function Total(category)
    if countsStale then RefreshCounts() end
    local total = totals[category]
    if total then return total end
    total = 0
    uncertain[category] = nil
    local selected, previous = nil, selectedItems[category]
    local items, weakestFirst = C.Presets.CATEGORY_ITEMS[category], not C.Presets.PAIRS[category]
    local includeUses = category ~= COMBAT_POTION and category ~= HEALTH_POTION
    if items then
        for i = 1, #items do
            local count = GetItemCount(items[i], false, includeUses)
            if issecret(count) or type(count) ~= "number" then uncertain[category] = true
            elseif count > 0 then
                total = total + count
                if not selected or items[i] == previous or weakestFirst and selected ~= previous then selected = items[i] end
            end
        end
    end
    totals[category] = total
    selectedItems[category] = selected
    return total
end
-- false when unreadable (never documented as secret, but guarded).
local function ItemCount(item)
    if countsStale then RefreshCounts() end
    local count = counts[item]
    if count == nil then
        count = GetItemCount(item, false, true)
        if issecret(count) or type(count) ~= "number" then count = false end
        counts[item] = count
    end
    return count
end
-- Each Forever family has one shared cooldown. Cache a stocked item until
-- the bags or build change. Single-item categories cost no bag read.
local lastPreferred
local function HeldItem(category)
    local items = C.Presets.CATEGORY_ITEMS[category]
    if #items == 1 then return nil end
    if countsStale then RefreshCounts() end
    local preferred = category == K.SPELL_CATEGORY.FOREVER_COMBAT_POTION and C.Presets.preferredPotions
    if category == K.SPELL_CATEGORY.FOREVER_COMBAT_POTION and lastPreferred ~= preferred then
        heldItems[category], lastPreferred = nil, preferred
    end
    local item = heldItems[category]
    if item == nil then
        item = C.Presets.Best(category, ItemCount, preferred)
        heldItems[category] = item or false
    end
    return item or nil
end
-- The item an entry stands for: the player's choice (ov.potionItem; true),
-- while that is used up another rank of it in the bags, else the best held.
local function Stands(category, pick)
    local presets = C.Presets
    if presets.LISTED[pick] ~= category then return HeldItem(category) end
    if (ItemCount(pick) or 0) > 0 then return pick, true end
    if presets.RANKED[category] then return HeldItem(category) or pick, true end
    local other = presets.OTHER_RANK[pick]
    return other and (ItemCount(other) or 0) > 0 and other or pick, true
end
-- Icon, tooltip, quality mark and keybind follow that item (categoryItem).
local function ShowItem(entry, icon, item)
    if entry.categoryItem == item then return end
    entry.categoryItem = item
    local texture, view = item and C_Item.GetItemIconByID(item), views[entry.slot]
    entry.categoryTexture = not issecret(texture) and texture or nil
    C.Icons.Texture(entry)
    if view.itemQuality and not view.numbers then C.DisplayRules.Quality(icon, item) end
    if entry.src == "i" and view.keybind and not view.numbers then C.Keybinds.Request() end
end
-- Visibility also needs totals when count text is off.
local function CategoryCount(icon, category, entry)
    local pick, items = entry.ov.potionItem or 0, C.Presets.CATEGORY_ITEMS[category]
    local choose = C.state.potionStockIcon and (category == COMBAT_POTION or category == HEALTH_POTION)
    -- Healthstone uses can drop during cooldown. Zero waits for a bag change.
    if entry.hideEmpty and totals[category] ~= 0 and #items == 1 then totals[category] = nil end
    local total = (icon.stackOn or icon.checkStock or choose) and Total(category) or 0
    local item = choose and selectedItems[category] or nil
    if pick > 0 and items then item = Stands(category, pick) end
    ShowItem(entry, icon, item)
    local own = item and ItemCount(item)
    if item then total = own or 0 end
    if (own or total > 0) and icon.stackOn then
        ShowCount(icon, total)
    else
        icon.lastCount = nil
        CountOff(icon)
    end
    if total ~= 0 or uncertain[category] or not items then return false end
    -- A newly released rank may only be known from the last category use.
    local last = not item and icon.checkStock and not entry.hideEmpty and entry.catItem
    return not last or ItemCount(last) == 0
end
------------------------------------------------------------------ items
-- Item times feed one reusable duration per icon. The swipe's OnCooldownDone
-- or the public end time retires it. A secret clears it without a ready edge.
-- A held cooldown (e.g. Healthstone in combat) counts as cooling without
-- a swipe or ready alert until BAG_UPDATE_COOLDOWN starts its timer.
local function NewItemCooldown(icon, start, length, gcd, rate)
    local over = start + length / rate <= GetTime()
    icon.itemStart, icon.itemLen, icon.itemGCD, icon.itemOver, icon.itemRate = start, length, gcd, over, rate
    local cooling = not over and length > GCD_MAX
    if cooling or gcd and not over then
        local duration = icon.itemDur
        if not duration then
            duration = CreateDuration()
            icon.itemDur = duration
        end
        if duration then
            duration:SetTimeFromStart(start, length, rate)
            icon.cd:SetCooldownFromDurationObject(duration, true)
            icon.cdSet, icon.cdReal = true, true
            if icon.bling then C.Icons.Bling(icon, false, not cooling) end
            Feedback(icon, cooling and duration or nil)
            return cooling
        end
    end
    ClearMain(icon)
    Feedback(icon, nil)
    return cooling
end
local function ItemTiming(entry, icon, reason, start, length, enable, item, rate, category)
    local hidden
    if AnySecret then hidden = AnySecret(start, length, enable)
    else hidden = issecret(start) or issecret(length) or issecret(enable) end
    -- Zero marks a cleared swipe. Curves, simulation and recycling reset it.
    if hidden then
        if category then return nil end
    elseif length == 0 and icon.itemStart == 0 and not icon.durationBar then return false end
    local cooling = false
    rate = rate or 1
    local plain = not hidden and type(length) == "number" and length > 0 and type(start) == "number"
    if plain and (enable == false or enable == 0) then
        if not icon.itemLock then
            -- The item was used: its own count is read again.
            icon.itemLock, icon.itemStart = true, nil
            if item then counts[item] = nil end
        end
        ClearMain(icon)
        Held(icon)
        cooling = true
    elseif plain and start > 0 then
        icon.itemLock = nil
        local gcd = entry.ov and entry.ov.showGCD
        if gcd == nil then gcd = C.state.showGCD == true end
        if icon.itemStart == start and icon.itemLen == length and icon.itemGCD == gcd and icon.itemRate == rate then
            if not icon.itemOver and (reason == "expired" or start + length / rate <= GetTime()) then
                icon.itemOver = true
                ClearMain(icon)
                Feedback(icon, nil)
            end
            cooling = not icon.itemOver and length > GCD_MAX
        else
            -- A new cooldown means the item was used: its own count is read again.
            if item then counts[item] = nil end
            cooling = NewItemCooldown(icon, start, length, gcd, rate)
        end
    else
        icon.itemStart, icon.itemLock = nil, nil
        ClearMain(icon)
        Feedback(icon, nil)
        if hidden then return nil end
        icon.itemStart = 0
    end
    return cooling
end
local function ItemState(entry, icon, reason)
    local slot = entry.equipSlot or (entry.src == "e" and entry.id)
    local item = entry.itemID or entry.id
    local start, length, enable, stock
    if slot then
        start, length, enable = GetInventoryItemCooldown("player", slot)
    else
        -- Healing and mana ranks add up. Different combat potions only share a cooldown.
        stock = STOCK[item]
        if stock then
            local held, own = Stands(stock, entry.ov.potionItem or 0)
            ShowItem(entry, icon, held)
            item = held or item -- None in the bags: the family's first item.
            if own or stock == K.SPELL_CATEGORY.FOREVER_COMBAT_POTION then stock = nil end
        elseif entry.hideEmpty and counts[item] ~= 0 then
            counts[item] = nil -- Healthstone uses can change during the cooldown.
        end
        start, length, enable = GetItemCooldown(item)
    end
    local cooling = ItemTiming(entry, icon, reason, start, length, enable, not slot and item or nil)
    if icon.chargeCd then ClearCharge(icon) end
    local count = not slot and (icon.stackOn or icon.checkStock) and (stock and Total(stock) or ItemCount(item))
    if count and (count ~= 1 or entry.hideEmpty) and icon.stackOn and not (count == 0 and entry.hideEmpty) then
        ShowCount(icon, count)
    else
        icon.lastCount = nil
        if not icon.countOff then CountOff(icon) end
    end
    return cooling, count == 0 and not uncertain[stock]
end
-- Forever 70170 CooldownViewerItemData.lua prefers the last category item:
-- its cover spell may have no cooldown. Older builds keep the spell fallback.
local function CategoryState(entry, icon, reason, spell, reads)
    -- Each healthstone category has one item, even before its first use
    -- event; a category of many ranks reads the one the bags hold.
    local item = entry.hideEmpty and HeldItem(entry.spellCategory) or entry.catItem
        or (entry.hideEmpty and C.Presets.CATEGORY_ITEMS[entry.spellCategory][1])
    local info = item and GetCategoryCooldown and GetCategoryCooldown(item)
    if issecret(info) then return nil end
    if not info then
        icon.itemStart, icon.itemLock = nil, nil
        if spell then return SpellState(entry, icon, spell, reason, reads, true) end
        ClearMain(icon)
        ClearCharge(icon)
        Feedback(icon, nil)
        return false
    end
    local start, length, enable, rate = info.startTime, info.duration, info.isEnabled, info.modRate
    ClearCharge(icon)
    if not issecret(rate) and (rate == nil or type(rate) == "number" and rate > 0) then
        local cooling = ItemTiming(entry, icon, reason, start, length, enable, item, rate, true)
        if cooling ~= nil then return cooling end
    end
    -- Duration setters reject tainted secret numbers. Keep the public cooling
    -- state without timing; isActive/isEnabled/isOnGCD are NeverSecret.
    icon.itemStart, icon.itemLock = nil, nil
    ClearMain(icon)
    if issecret(enable) or issecret(info.isActive) or issecret(info.isOnGCD) then return nil end
    local cooling = enable == false or info.isActive == true and info.isOnGCD ~= true
    if cooling then Held(icon) else Feedback(icon, nil) end
    return cooling
end
------------------------------------------------------------------ totem slots
-- Totem slots use their native duration for swipes and bars. The client owns restricted visibility.
-- Check the slot on PLAYER_TOTEM_UPDATE and swipe end, since expiry sends no event.
local TotemPulse = C.TotemPulse
local function TotemState(entry, icon)
    local have, _, start, length, texture, _, spell = GetTotemInfo(entry.id)
    if TotemPulse and (icon.totemPulseClock or entry.ov and entry.ov.totemPulse) then
        TotemPulse.Sync(icon, entry, have, start, length, spell)
    end
    local duration = GetTotemDuration(entry.id)
    -- A duration object can contain protected times. Its reference has to
    -- be accessible before it can be bound to a swipe or bar.
    if issecret(duration) then
        duration = nil
    elseif issecret(have) then
        if duration == nil then have = false end
    elseif have == nil and duration then
        -- GetTotemInfo may return nothing. The native clock can still tell
        -- the widget whether to show, even if its answer is a secret.
        have = duration:IsActive()
    end
    if not issecret(start) and not issecret(length) and type(start) == "number"
        and type(length) == "number" and length > 0 and start + length <= GetTime() then have = false end
    local secret = issecret(have)
    local active = secret or have == true
    if not active then duration = nil end
    ClearCharge(icon)
    CountOff(icon)
    icon.mainDuration = nil
    TrackingBars.Duration(icon, duration)
    if icon.fbDesat ~= 0 then
        icon.fbDesat = 0
        icon.tex:SetDesaturation(0)
    end
    icon.totemKnown = not secret
    if duration then
        icon.cd:SetCooldownFromDurationObject(duration, true)
        icon.cdSet, icon.cdReal = true, true
    else
        ClearMain(icon)
    end
    if secret then
        icon:SetAlphaFromBoolean(have, icon.coolAlpha, 0)
        icon.fbAlpha = nil
    else
        local alpha = active and icon.coolAlpha or icon.readyAlpha
        if icon.fbAlpha ~= alpha then
            icon.fbAlpha = alpha
            icon:SetAlpha(alpha)
        end
    end
    C.Icons.TotemTexture(entry, have, texture)
    return active, not active
end
-- No spell and no category: a totem slot reads its slot (after every
-- spell and item test, so they pay nothing for it); anything else has no
-- timing and shows ready.
local function Untimed(entry, icon)
    if entry.src == "t" then return TotemState(entry, icon) end
    ClearMain(icon)
    ClearCharge(icon)
    Feedback(icon, nil)
    CountOff(icon)
    return false
end
------------------------------------------------------------------ edges
-- Measure alert timing from the observed edge, never from a secret value.
local function Edge(entry, cooling, was, view)
    entry.cooling = cooling
    if cooling then
        if not was then
            entry.coolStart = GetTime()
            if was == false and not entry.charges and entry.ov.usedSound and (entry.src ~= "t" or entry.icon.totemKnown) then C.Alerts.Used(entry) end
        end
    elseif was then
        local start = entry.coolStart
        entry.coolStart = nil
        -- Pulse and custom flashes still fire at low resources, even on single-use spells.
        if start and GetTime() - start >= READY_MIN
            and (not entry.resourceMode or entry.resourcesAvailable or view.readyVisual) then
            C.Alerts.Ready(entry)
        end
    end
end
-- A known shortage ending can play the ready sound, never the screen pulse.
function Time.Resources(entry, low, notify)
    local previous, icon = entry.resourceLow, entry.icon
    entry.resourceLow = low
    if not icon or icon.sim then return end
    if not entry.cooling and not (icon.chargeAlphaCurve and entry.charges and not C.state.preview) then
        Plain(icon, low and icon.lowDesat or 0, low and icon.lowAlpha or icon.readyAlpha)
    end
    if icon.hideReady then C.Effects.Regate(entry, true) end
    if notify and previous == true and low == false and not entry.cooling and not C.state.preview then
        C.Alerts.Ready(entry, true)
    end
end
-- Only "cooldown" has a reliable isOnGCD. Returns whether visibility
-- changed, then true if the refresh also updated the full effects.
function Time.Refresh(entry, reason, usableQueries, timeReads)
    local icon, src = entry.icon, entry.src
    if not icon or icon.sim or src == "p" then return false end
    local view = views[entry.slot]
    if not view then return false end
    if reason == "count" then
        -- Count-only events leave swipes and cooldown state alone.
        local spell = entry.spell
        if icon.stackOn and spell then
            icon.count:SetText((timeReads or activeReads).displayCount(spell))
            icon.countOff, icon.lastCount = false, nil
        end
        return false
    end
    if icon.curveEntry ~= entry or icon.curveOv ~= entry.ov or icon.curveGen ~= view.behaviorGen then
        Curves(icon, entry, view, usableQueries)
    end
    if reason == "full" then C.Icons.Apply(entry) end
    local full = entry.fullyCharged
    local cooling, empty
    if entry.equipSlot or src == "i" or src == "e" then
        cooling, empty = ItemState(entry, icon, reason)
    else
        local category, spell = entry.spellCategory, entry.spell
        if category and category ~= 0 then
            -- Potions follow SPELL_UPDATE_COOLDOWN. Healthstones also follow bag events.
            if reason == "item" and not entry.hideEmpty then
                cooling = entry.cooling == true
            else
                cooling = CategoryState(entry, icon, reason, entry.catSpell, timeReads or activeReads)
            end
            empty = CategoryCount(icon, category, entry)
        elseif spell then
            cooling = SpellState(entry, icon, spell, reason, timeReads or activeReads)
        else
            cooling, empty = Untimed(entry, icon)
        end
    end
    if cooling == nil then
        if empty == nil then return false end
        cooling = entry.cooling -- A public bag count can change independently of the timer.
    end
    empty = empty and icon.checkStock or false
    local hide = icon.hideReady and not cooling and (not entry.resourceMode or entry.resourcesAvailable)
    local was, primaryChanged = entry.cooling
    if icon.mainRule then
        local main = icon.primary
        icon.primary = nil
        if main == nil then main = cooling == true end
        if entry.charges and main and entry.mainCooling == false and entry.ov.usedSound then C.Alerts.Used(entry) end
        primaryChanged, entry.mainCooling = entry.mainCooling ~= main, main
        if icon.blackMode then C.DisplayRules.Black(entry, icon, main) end
        if icon.hideCooling then hide = main end
        if icon.checkCharges then empty = icon.noCharges end
        local away = main and icon.needsEnd and (hide or not (empty and icon.checkStock) and (empty or icon.gate and entry.gated or icon.layShown == false))
        if away or icon.waking then C.DisplayRules.Away(icon, away, reason) end
    end
    entry.empty = empty
    local hidden = (hide or empty or icon.gate and entry.gated) and not C.state.preview or false
    -- An uninitialized entry starts visible.
    local changed = entry.hidden ~= hidden and (entry.hidden ~= nil or hidden)
    entry.hidden = hidden
    if was ~= cooling or changed or primaryChanged then
        if was ~= cooling then Edge(entry, cooling, was, view) end
        C.Effects.Update(entry, usableQueries)
        return changed, true
    elseif entry.fullyCharged ~= full then
        -- Spending one of several charges can change only the ready glow.
        C.Effects.RefreshReady(entry)
    end
    return changed
end
-- OnCooldownDone refreshes this icon only. Only a real main swipe means "expired".
function Time.Done(icon, cooldown)
    local entry = icon.entry
    if not entry or entry.icon ~= icon or icon.inDone then return end
    if icon.sim or entry.src == "p" then
        Feedback(icon, nil)
        if icon.pvHold then C.Preview.Rearm(entry) end
        return
    end
    local reason = "done"
    if cooldown ~= nil and cooldown == icon.cd and icon.cdReal then
        reason = "expired"
    elseif cooldown ~= nil and cooldown == icon.chargeCd and icon.chargeSet then
        reason = "chargeDone"
        if entry.ov.chargeSound then C.Alerts.Charge(entry) end
    end
    -- Prevent re-entry from re-arming a swipe. Dispatch clears the guard even on errors.
    icon.inDone = true
    local changed = Dispatch(Time.Refresh, entry, reason)
    icon.inDone = nil
    if changed then C.Layout.Request(entry.slot) end
end
-- Preview owns the icon until cleared (false means owned and ready).
function Time.Simulate(entry, duration)
    local icon = entry.icon
    if not icon then return end
    icon.pulseSpell = nil
    local view = entry.sampleView or C.views[entry.slot]
    if view and (icon.curveEntry ~= entry or icon.curveOv ~= entry.ov or icon.curveGen ~= view.behaviorGen) then Curves(icon, entry, view) end
    -- The live swipe is replaced either way: the item memo starts over.
    icon.itemStart, icon.itemLock = nil, nil
    if duration then
        icon.sim = duration
        icon.cd:SetCooldownFromDurationObject(duration, true)
        icon.cdSet, icon.cdReal = true, nil
        Feedback(icon, duration)
        return
    end
    icon.sim = duration == false or nil
    ClearMain(icon)
    Feedback(icon, nil)
    if icon.sim then return end
    if entry.src ~= "p" then
        Time.Refresh(entry, "full")
    else
        ClearCharge(icon)
        Time.SimulateCount(entry, nil)
    end
end
-- The preview uses the same charge swipe, count and segments. Nil means full.
local simCharges = { maxCharges = 0, currentCharges = 0, isActive = false }
function Time.SimulateCharges(entry, current, maximum, duration)
    local icon = entry.icon
    if not icon then return end
    if duration then
        local cooldown = icon.chargeCd or C.Icons.ChargeCooldown(icon)
        cooldown:SetCooldownFromDurationObject(duration, true)
        icon.chargeSet = true
        TrackingBars.UpdateChargeText(icon)
    else
        ClearCharge(icon)
    end
    TrackingBars.Duration(icon, duration)
    simCharges.maxCharges, simCharges.currentCharges, simCharges.isActive = maximum, current, duration ~= nil
    TrackingBars.Charges(icon, simCharges, duration)
    if icon.stackOn then ShowCount(icon, current) else CountOff(icon) end
end
function Time.SimulateCount(entry, count)
    local icon = entry.icon
    if not icon then return end
    count = count or entry.sampleCount
    if count and icon.stackOn then ShowCount(icon, count) else CountOff(icon) end
end
