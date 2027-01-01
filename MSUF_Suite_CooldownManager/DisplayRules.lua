local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Optional icon rules and their samples in the settings canvas.
local HealthAlpha = NS.Client and NS.Client.HealthAlpha
local Rules = {}
C.DisplayRules = Rules

-- Bind once per settings change. Hiding and tinting share the charge read,
-- but tinting alone never hides the icon or needs a wake timer.
function Rules.ConfigureCooldown(entry, icon, view, ov)
    local bag = entry.src == "i" or entry.spellCategory ~= nil and entry.spellCategory ~= 0
    local charged = entry.charges and not bag and not entry.equipSlot and entry.src ~= "e"
    icon.checkStock = entry.hideEmpty or view.hideOutOfStock == true and bag
    icon.hideNoCharges = charged and view.hideNoCharges
    icon.blackMode = not view.numbers and C.Const.Pick(ov, view, "blackCooldown")
    icon.blackNoCharges = icon.blackMode and charged and C.Const.Pick(ov, view, "blackNoCharges")
    icon.checkCharges = icon.hideNoCharges or icon.blackNoCharges
    if not icon.blackMode and icon.black then Rules.Black(entry, icon, false) end
end

-- Recharging alone does not mean empty. During restrictions use the main
-- cooldown (without the GCD), never the longer recharge swipe.
function Rules.NoCharges(charges, maximum, primary)
    if maximum == 0 then return primary == true end
    if maximum == 1 then return false end
    local current = charges.currentCharges
    if S.Public(current) and type(current) == "number" then return current == 0 end
    return primary == true
end

-- A condition, Maximum icons or the icon's own cooldown ("Hide on cooldown", "Hide when no charges are ready") hides it while
-- its swipe runs. A hidden swipe never reports its end and the client sends no event for it, so a transparent one on the
-- bar does: it brings the icon back and plays its ready alerts.
local function Return(wake)
    local icon = wake.icon
    if not icon.waking or icon.sim then return end -- A sample owns its icon.
    icon.cdReal = true -- The icon's own swipe may show the global cooldown, this one ran for the real cooldown.
    C.Time.Done(icon, icon.cd)
end
local function NewWake(icon)
    local ownerBar = icon.entry and C.bars[icon.entry.slot]
    local bar = ownerBar and ownerBar.frame or icon:GetParent()
    local wake = S.CreateFrame("Cooldown", nil, bar)
    wake:SetPoint("TOPLEFT", bar, "TOPLEFT")
    wake:SetSize(1, 1)
    wake:SetAlpha(0)
    wake:SetDrawSwipe(false)
    wake:SetDrawBling(false)
    wake:SetHideCountdownNumbers(true)
    wake:SetScript("OnCooldownDone", Return)
    wake.icon, icon.wake = icon, wake
    return wake
end
-- away: the icon is hidden and its running cooldown's end is needed (icon.needsEnd). A used-up item's is not: it waits for
-- the bags. icon.waking: the report is arranged.
function Rules.Away(icon, away, reason)
    if not away then
        if icon.waking then
            icon.waking = nil
            icon.wake:Clear()
        end
    elseif icon.cdSet and icon.mainDuration then
        -- A public recharge can move the deadline in either direction. A
        -- restricted one may describe only the GCD or an expired duration.
        if reason == "recharge" and icon.waking and icon.mainDuration:HasSecretValues() then return end
        local wake = icon.wake or NewWake(icon)
        icon.waking = true
        wake:SetCooldownFromDurationObject(icon.mainDuration, true)
    end
end
-- The layout showed or hid the icon.
function Rules.Drawn(entry, drawn)
    local icon = entry.icon
    if drawn then
        if icon.waking then Rules.Away(icon, false) end
    elseif icon.needsEnd and entry.cooling and not icon.waking and not (entry.empty and icon.checkStock) then
        Rules.Away(icon, true)
    end
end

-- Forever: forms gain new rank spell IDs (Devotion Aura, Stealth) and Dire Bear Form
-- replaces Bear Form. Compare saved form rules by canonical form identity on mismatch.
function Rules.FormKey(spell)
    if spell == 9634 then return 5487 end
    return C.Ranks.Canon(spell)
end

function Rules.FormHidden(ov)
    local key = ov.formRule
    if not key or key == 0 then return false end
    local index = GetShapeshiftForm()
    if not S.Public(index) then return false end
    local match
    if key == 1 then match = index == 0
    elseif key == 2 then
        local value = IsStealthed()
        if not S.Public(value) then return false end
        match = value == true
    elseif index and index > 0 then
        local _, _, _, spell = GetShapeshiftFormInfo(index)
        if not S.Public(spell) then return false end
        match = spell == key or C.Ranks.on and Rules.FormKey(spell) == Rules.FormKey(key)
    end
    return (match == true) == (ov.formOutside == true)
end

function Rules.Sample(fake, key, view)
    local icon = fake.icon
    local space = key and key:sub(1,1) == "x"
    if space then
        if not icon.space then
            local mark = S.CreateFontString(icon.over, nil, "OVERLAY", "GameFontNormalLarge")
            mark:SetPoint("CENTER", icon)
            mark:SetText("· · ·")
            icon.space = mark
        end
        icon.tex:Hide()
        icon.space:Show()
        if icon.keyText then icon.keyText:Hide() end
        if icon.keyBackground then icon.keyBackground:Hide() icon.keyBorder:Hide() end
        icon.count:Hide()
        return
    elseif icon.space and icon.space:IsShown() then
        icon.space:Hide()
        icon.count:Show()
        if icon.keyText then icon.keyText:SetShown(not view.numbers and view.keybind == true) end
        C.Icons.KeyBadge(icon, view)
        icon.tex:SetShown(not view.numbers)
    end
    if view.numbers and not icon.simFx and icon.stackOn then C.Time.SimulateCount(fake, fake.id % 3 + 1) end
end

-- All cursor bars share one point. No scheduled work for hidden bars.
local cursor, ticker, lastX, lastY, lastScale
local function Move()
    local x, y = GetCursorPosition()
    if not S.Public(x) or not S.Public(y) then return end
    local scale = UIParent:GetEffectiveScale()
    if lastX == x and lastY == y and lastScale == scale then return end
    lastX, lastY, lastScale = x, y, scale
    cursor:ClearAllPoints()
    cursor:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / scale, y / scale)
end
function Rules.Cursor()
    if not cursor then
        cursor = S.CreateFrame("Frame", nil, UIParent)
        cursor:SetSize(1, 1)
        Move()
    end
    return cursor
end
local function OnCursor(slot)
    local seen, limit = 0, #NS.CDM.SLOTS
    while slot and seen <= limit do
        local view = C.views[slot]
        if view and view.followCursor then return true end
        local bar = C.bars[slot]
        slot, seen = bar and bar.parent, seen + 1
    end
    return false
end
function Rules.Follow(stop)
    if not cursor then return end
    if not stop and not C.state.preview then
        for slot, bar in pairs(C.bars) do
            local view = C.views[slot]
            local assisted = slot == "ess" and C.state.assistIconAnchor == 2 and C.state.recommendationShown
            if (assisted or view and view.on and bar.shown and not bar.hidden and not bar.empty) and OnCursor(slot) then
                if not ticker then
                    Move()
                    ticker = C_Timer.NewTicker(1 / 60, Move)
                end
                return
            end
        end
    end
    if ticker then ticker:Cancel() ticker = nil end
end

-- Owned cooldown for the post-cast highlight. Its completion clears only
-- this reason for glowing, leaving ready and proc notifications intact.
local function Done(clock)
    local icon = clock.owner
    clock:Hide()
    clock.seconds = nil
    C.Effects.SetGlow(icon, "active", false)
end
function Rules.Clear(icon)
    local clock = icon.afterCast
    if clock and clock.seconds then clock:Clear() Done(clock) end
end
function Rules.AfterCast(entry)
    local icon, seconds = entry.icon, entry.ov.activeSeconds
    if not icon or not seconds or seconds <= 0 then return end
    local clock = icon.afterCast
    if not clock then
        clock = S.CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
        clock.owner, icon.afterCast = icon, clock
        clock:SetAllPoints(icon)
        clock:SetDrawEdge(false)
        clock:SetHideCountdownNumbers(true)
        clock:SetReverse(true)
        clock:SetSwipeColor(.22, .82, .45, .35)
        clock:SetScript("OnCooldownDone", Done)
    end
    clock.seconds = seconds
    clock:SetDrawSwipe(not (entry.sampleView or C.views[entry.slot]).numbers)
    clock:SetCooldown(GetTime(), seconds)
    clock:Show()
    C.Effects.SetGlow(icon, "active", true)
end
local function Start(entry)
    if entry.icon and not entry.icon.sim then Rules.AfterCast(entry) end
end
local function Cast(self, event, unit, guid, spell)
    C.AuraTimers.Cast(self, event, unit, guid, spell)
    if S.Public(unit) and unit == "player" and S.Public(spell) and spell then
        C.Index.ForSpell(spell, nil, Start)
    end
end

local forms, stock = {}, {}
local target, focus = {}, {}
local alerts = { focus = focus, target = target }
function Rules.Forms()
    for i = 1, #forms do
        local entry = forms[i]
        entry.formHidden = Rules.FormHidden(entry.ov)
        C.Effects.Regate(entry)
    end
end

local function Count(icon, hide)
    if (icon.hideStock == true) == hide then return end
    icon.hideStock = hide
    icon.count:SetAlpha(hide and 0 or 1)
end
local function HasStock(entry)
    return entry.src == "i" or entry.itemID or entry.categoryItem or (entry.spellCategory or 0) > 0
end
Rules.HasStock = HasStock
function Rules.StockSample(fake, reset)
    Count(fake.icon, not reset and fake.sampleView.itemCountRest and HasStock(fake.real or fake) and true or false)
end
function Rules.Stock()
    for i = 1, #stock do
        local entry = stock[i]
        if entry.icon then Count(entry.icon, C.state.inCombat == true) end
    end
end

-- As Blizzard's item buttons read it: potions and other stackable goods
-- carry a reagent quality, crafted gear a crafted one.
function Rules.QualityInfo(item)
    local info = C_TradeSkillUI.GetItemReagentQualityInfo(item)
    if S.Public(info) and not info then info = C_TradeSkillUI.GetItemCraftedQualityInfo(item) end
    return S.Public(info) and info or nil
end
function Rules.Quality(icon, item)
    if icon.qualityItem == item then return end
    icon.qualityItem = item
    local info = item and Rules.QualityInfo(item)
    local atlas = info and info.iconInventory
    if not S.Public(atlas) or type(atlas) ~= "string" or atlas == "" then
        if icon.quality then icon.quality:Hide() end
        return
    end
    local texture = icon.quality
    if not texture then
        texture = S.CreateTexture(icon.over, nil, "OVERLAY", nil, 7)
        icon.quality = texture
        texture:SetPoint("TOPLEFT", icon, "TOPLEFT", 0, 0)
    end
    local size = math.min(icon.w, icon.h) * .5
    texture:SetSize(size, size)
    texture:SetAtlas(atlas)
    texture:Show()
end
-- The icon of the item the player chose for an entry (ov.potionItem), for
-- samples and lists; the best one in the bags is known on a live entry only.
function Rules.PotionTexture(ov, live)
    local item = ov.potionItem or 0
    if ov.icon or item == 0 then return nil end
    if item == NS.CDM.POTION_BEST then return live and live.categoryTexture or nil end
    local texture = C_Item.GetItemIconByID(item)
    return S.Public(texture) and texture or nil
end
function Rules.Item(icon, entry, view)
    local source = entry.real or entry
    local item = entry.categoryItem or source.categoryItem or source.itemID or source.src == "i" and source.id
    if icon.hideStock or view.itemCountRest then
        Count(icon, view.itemCountRest and not entry.canvas and HasStock(source) and C.state.inCombat == true or false)
    end
    icon.qualityItem = false
    Rules.Quality(icon, view.itemQuality and not view.numbers and item or nil)
end
function Rules.Recycle(icon)
    Rules.Clear(icon)
    Rules.Away(icon, false)
    Count(icon, false)
    Rules.Quality(icon, nil)
end

-- Cast alerts deliberately do not inspect the interruptibility of a cast.
local ENEMIES = { "focus", "target" }
local recent = { focus = {}, target = {} }
local function Duplicate(previous, now, id)
    return previous.time and now - previous.time < .15 and (not id or not previous.id or previous.id == id)
end
local function EnemyCast(_, _, unit, _, _, castID)
    if C.state.preview or not S.Public(unit) then return end
    local list = alerts[unit]
    if not list or not list[1] then return end
    local hostile = UnitCanAttack("player", unit)
    if not S.Public(hostile) or not hostile then return end
    local now = GetTime()
    if not S.Public(castID) then castID = nil end
    local previous = recent[unit]
    if Duplicate(previous, now, castID) then return end
    local other = unit == "target" and "focus" or "target"
    if Duplicate(recent[other], now, castID) then
        local same = UnitIsUnit(unit, other)
        if S.Public(same) and same then return end
    end
    for i = 1, #list do
        local entry = list[i]
        local ov = entry.ov
        if (ov.castAny or entry.mainCooling == false) and C.Alerts.Play(ov.castSound) then
            previous.time, previous.id = now, castID
            return
        end
    end
end
function Rules.Watch(want, timers)
    C.wipe(forms)
    C.wipe(target)
    C.wipe(focus)
    C.wipe(stock)
    local active
    for _, entry in ipairs(C.Index.cooldown) do
        local ov = entry.ov
        if (ov.formRule or 0) > 0 then forms[#forms + 1] = entry end
        if ov.castSound and ov.castSound ~= "" then
            local list = ov.castUnit == 2 and target or focus
            list[#list + 1] = entry
        end
        if (ov.activeSeconds or 0) > 0 then active = true end
        if C.views[entry.slot].itemCountRest and HasStock(entry) then
            stock[#stock + 1] = entry
        end
    end
    Rules.hasForms = #forms > 0
    want("UPDATE_STEALTH", Rules.hasForms, Rules.Forms)
    want("UNIT_SPELLCAST_SUCCEEDED", timers or active, active and Cast or C.AuraTimers.Cast, "player")
    want("UNIT_SPELLCAST_START", #target + #focus > 0, EnemyCast, ENEMIES)
    want("UNIT_SPELLCAST_EMPOWER_START", #target + #focus > 0, EnemyCast, ENEMIES)
    want("UNIT_SPELLCAST_CHANNEL_START", #target + #focus > 0, EnemyCast, ENEMIES)
end
function Rules.Release()
    Rules.Follow(true)
    C.wipe(forms)
    C.wipe(target)
    C.wipe(focus)
    C.wipe(stock)
    Rules.hasForms = nil
    C.wipe(recent.target)
    C.wipe(recent.focus)
end

local Public = S.Public
-- A missing aura depends on aura and restriction changes, never on a health
-- tick. Duplicate buttons for the same spell or threshold share one read.
local hpGroups, buffGroups = {}, {}
local driver, health, absent
local function Present(id)
    local hidden = C_Secrets.ShouldSpellAuraBeSecret(id)
    if not Public(hidden) or hidden then return true end
    local aura = C_UnitAuras.GetPlayerAuraBySpellID(id)
    return not Public(aura) or aura ~= nil
end
local function Blocked(id)
    local family = C.Ranks.on and C.Ranks.Family(id)
    if not family then return Present(id) end
    for i = #family, 1, -1 do if Present(family[i]) then return true end end
    return false
end
local function PaintGate(rec)
    if rec.blocked then
        rec.frame:SetAlpha(0)
    elseif rec.hpCurve then
        rec.frame:SetAlpha((HealthAlpha or UnitHealthPercent)("player", false, rec.hpCurve))
    else
        rec.frame:SetAlpha(1)
    end
end
function Rules.Resume(rec)
    if rec.on == false then return end
    rec.blocked = rec.missing and Blocked(rec.missing) or false
    PaintGate(rec)
end
function Rules.Restrictions()
    if not absent then return end
    for id, members in pairs(buffGroups) do
        local blocked
        for rec in pairs(members) do
            if rec.on ~= false then
                if blocked == nil then blocked = Blocked(id) end
                if rec.blocked ~= blocked then
                    rec.blocked = blocked
                    PaintGate(rec)
                end
            end
        end
    end
end
local function GateChanged(_, event)
    if event == "UNIT_AURA" then return Rules.Restrictions() end
    for _, group in pairs(hpGroups) do
        local read, alpha = false
        for rec in pairs(group.members) do
            if rec.on ~= false and not rec.blocked then
                if not read then
                    alpha = (HealthAlpha or UnitHealthPercent)("player", false, group.curve)
                    read = true
                end
                rec.frame:SetAlpha(alpha)
            end
        end
    end
end
function Rules.WatchGates()
    C.ActionGlows.gatesChanged = nil
    local needHealth, needBuff = next(hpGroups) ~= nil, next(buffGroups) ~= nil
    if needHealth == health and needBuff == absent then return end
    if not driver then
        if not needHealth and not needBuff then return end
        driver = S.CreateFrame("Frame")
        driver:SetScript("OnEvent", GateChanged)
    end
    if needHealth ~= health then
        for _, name in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH" }) do
            if needHealth then driver:RegisterUnitEvent(name, "player") else driver:UnregisterEvent(name) end
        end
    end
    if needBuff ~= absent then
        if needBuff then driver:RegisterUnitEvent("UNIT_AURA", "player") else driver:UnregisterEvent("UNIT_AURA") end
    end
    health, absent = needHealth, needBuff
end
local function Threshold(rec, key)
    local old = rec.hpKey
    if key == old then return end
    if old then
        local members = hpGroups[old].members
        members[rec] = nil
        if not next(members) then hpGroups[old] = nil end
    end
    rec.hpKey, rec.hpCurve = key, nil
    if not key then return end
    local group = hpGroups[key]
    if not group then
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, key < 0 and 0 or 1)
        curve:AddPoint(math.abs(key) / 100, key < 0 and 1 or 0)
        group = { curve = curve, members = {} }
        hpGroups[key] = group
    end
    group.members[rec], rec.hpCurve = true, group.curve
end
function Rules.ConfigureGate(rec, ov)
    C.ActionGlows.gatesChanged = true
    local threshold = ov.glowHealth or 0
    Threshold(rec, threshold > 0 and (ov.glowAbove and -threshold or threshold) or nil)
    local missing = ov.glowWithout and ov.actionGlowRequireSpell or nil
    if missing and C.Ranks.on then missing = C.Ranks.Canon(missing) end
    if rec.missing ~= missing then
        if rec.missing then
            local old = buffGroups[rec.missing]
            old[rec] = nil
            if not next(old) then buffGroups[rec.missing] = nil end
        end
        if missing then
            local members = buffGroups[missing] or {}
            members[rec], buffGroups[missing] = true, members
        end
        rec.missing = missing
    end
    if rec.hpCurve or missing then
        rec.actionGate = true
        Rules.Resume(rec)
    elseif rec.actionGate then
        rec.actionGate, rec.blocked = nil, nil
        rec.frame:SetAlpha(1)
    end
end

local function CursorRoom(offset, span)
    local extra = math.abs(offset) + 10 - span * .5
    if extra <= 0 then return 0 end
    return offset < 0 and -extra or extra
end
function Rules.AnchorSample(holder, view, width, height)
    if not view.followCursor then
        if holder.cursor then holder.cursor:Hide() end
        holder.cursorPadX, holder.cursorPadY = nil, nil
        return
    end
    local marker = holder.cursor
    if not marker then
        marker = S.CreateFrame("Frame", nil, holder)
        marker:SetFrameLevel(holder:GetFrameLevel() + 12)
        marker:SetSize(20, 20)
        local text = S.CreateFontString(marker, nil, "OVERLAY", "GameFontNormalLarge")
        text:SetPoint("CENTER")
        text:SetText("+")
        text:SetShadowOffset(1, -1)
        text:SetShadowColor(0, 0, 0, 1)
        holder.cursor = marker
    end
    local x, y = view.mouseX or 0, view.mouseY or 0
    holder.cursorPadX, holder.cursorPadY = CursorRoom(x, width), CursorRoom(y, height)
    marker:ClearAllPoints()
    marker:SetPoint("CENTER", holder, "CENTER", -x, -y)
    marker:Show()
end
function Rules.Black(entry, icon, on)
    if (icon.black == true) == on then return end
    icon.black = on
    if entry.hasAura then C.Auras.OverlayShown(entry, icon.layShown, icon) end
    C.Effects.Tint(entry)
end
