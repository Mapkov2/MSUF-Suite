local _, P = ...
local NS, S = P.NS, P.Suite
local AB = P.ActionBars
local M = AB.M
local Public = S.Public
local requiresQuantityTag = NS.Client.requiresQuantityTag and not NS.Client.SecretCaps
local DurationAlpha = NS.Client.DurationAlpha
local BAR, VIS = AB.ENUM.BAR.INDEPENDENT, AB.ENUM.VISIBILITY
local Virtual = {}
AB.VirtualPaint = Virtual

-- Blizzard_Transmog uses this spell for Show Equipped Gear on both clients.
local SHOW_EQUIPPED_GEAR_SPELL_ID = 1247917
local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

local function Number(value)
    return Public(value) and type(value) == "number"
end

local function MacroIndex(id)
    if type(id) == "number" then return id end
    local index = GetMacroIndexByName(id)
    if Number(index) and index > 0 then return index end
end

function Virtual.Spell(action)
    if not action then return end
    local kind, id = action.kind, action.id
    if kind == "spell" then return id end
    local spell
    if kind == "macro" then
        local index = MacroIndex(id)
        if index then spell = GetMacroSpell(index) end
    elseif kind == "mount" then
        spell = select(2, C_MountJournal.GetMountInfoByID(id))
    end
    if Number(spell) and spell > 0 then return spell end
end

function Virtual.ActionInfo(action)
    if not action then return end
    local kind = action.kind
    if kind == "flyout" then return kind, action.id end
    local spell = Virtual.Spell(action)
    if kind == "macro" then return kind, spell, "spell" end
    if spell then return "spell", spell end
    return kind
end

local function VisualSpell(action)
    local spell = Virtual.Spell(action)
    if not spell then return end
    local override = C_Spell.GetOverrideSpell(spell)
    return Number(override) and override > 0 and override or spell
end

local function FlyoutIcon(id)
    local _, _, slots = GetFlyoutInfo(id)
    if not Number(slots) then return end
    for i = 1, slots do
        local spell, override, known = GetFlyoutSlotInfo(id, i)
        if Public(known) and known and Number(spell) then
            return C_Spell.GetSpellTexture(Number(override) and override > 0 and override or spell)
        end
    end
end

-- The icon, and a macro's name. GetSpellTexture returns further icon IDs in the name's place.
local function Texture(action, spell)
    local kind, id = action.kind, action.id
    if kind == "macro" then
        local index = MacroIndex(id)
        if index then
            local name, icon = GetMacroInfo(index)
            return icon, name
        end
    elseif kind == "item" or kind == "toy" then
        return C_Item.GetItemIconByID(id)
    elseif kind == "flyout" then
        local icon = FlyoutIcon(id)
        return icon
    elseif kind == "equipmentset" then
        local _, icon = C_EquipmentSet.GetEquipmentSetInfo(id)
        return icon
    elseif kind == "outfit" then
        if id == 0 then
            return (C_Spell.GetSpellTexture(SHOW_EQUIPPED_GEAR_SPELL_ID))
        end
        local info = C_TransmogOutfitInfo.GetOutfitInfo(id)
        if Public(info) and info then return info.icon end
    elseif kind == "battlepet" then
        local icon = select(9, C_PetJournal.GetPetInfoByPetID(id))
        return icon
    elseif spell then
        return (C_Spell.GetSpellTexture(spell))
    end
end

local function Visuals(action, spell)
    local texture, name = Texture(action, spell)
    if NS.IsSecret(texture) then
        local caps = NS.Client.SecretCaps
        if caps and not NS.Client.HasSecretCaps(texture, caps.Asset) then texture = UNKNOWN_ICON end
    elseif not texture then
        texture = UNKNOWN_ICON
    end
    return texture, name
end

local function SetDuration(frame, object)
    if object then
        frame:SetCooldownFromDurationObject(object)
    else
        frame:Clear()
    end
end

local function SetLegacyCooldown(frame, start, duration, enable)
    if Number(start) and Number(duration) and Public(enable)
        and enable and enable ~= 0 and start > 0 and duration > 0 then
        frame:SetCooldown(start, duration)
        -- The item API has no duration object or ignore-GCD flag.
        if AB.directDuration or start + duration <= GetTime() then return false end
        if duration > 1.5 then return true end
        local gcd = C_Spell.GetSpellCooldown(61304)
        if not Public(gcd) then return false end
        if not gcd then return true end
        return Number(gcd.startTime) and Number(gcd.duration) and (gcd.startTime ~= start or gcd.duration ~= duration)
    else
        frame:Clear()
    end
end

local function Cooldowns(action, spell, cooldown, charge, loc)
    local replace
    if spell then
        if loc and AB.locActive then
            local loss = C_Spell.GetSpellLossOfControlCooldownInfo(spell)
            local active = Public(loss) and loss and loss.isActive
            if Public(active) and active then
                local override = loss.shouldReplaceNormalCooldown
                replace = Public(override) and override == true
                SetDuration(loc, C_Spell.GetSpellLossOfControlCooldownDuration(spell))
            else
                loc:Clear()
            end
        elseif loc then
            loc:Clear()
        end
        SetDuration(cooldown, not replace and C_Spell.GetSpellCooldownDuration(spell) or nil)
        if charge then SetDuration(charge, not replace and C_Spell.GetSpellChargeDuration(spell) or nil) end
    else
        if loc then loc:Clear() end
        if charge then charge:Clear() end
        local kind = action.kind
        if kind == "item" or kind == "toy" then
            return nil, SetLegacyCooldown(cooldown, C_Item.GetItemCooldown(action.id))
        else
            cooldown:Clear()
        end
    end
    return replace
end

local function SetCount(frame, action, spell, config)
    if not frame then return end
    local alpha = 1
    if spell then
        frame:SetText(C_Spell.GetSpellDisplayCount(spell, 99))
        if config.hideEmptyCharges then
            local charges = C_Spell.GetSpellCharges(spell)
            if Public(charges) and type(charges) == "table" then
                local maximum, current = charges.maxCharges, charges.currentCharges
                if Number(maximum) and maximum > 1 and Number(current) and current == 0 then alpha = 0 end
            end
        end
    elseif action.kind == "item" then
        local count = C_Item.GetItemCount(action.id, false, true)
        frame:SetText(count)
    else
        frame:SetText("")
    end
    frame:SetAlpha(alpha)
    return alpha == 1
end

local function Feedback(rec, spell, replace, itemActive)
    local config = M.config
    local desaturate, alpha = config.desaturateCooldown, config.cooldownAlpha < 100
    if itemActive and (desaturate or alpha) then
        rec.feedback = true
        rec.button.icon:SetDesaturation(desaturate and 1 or 0)
        rec.button:SetAlpha(config.cooldownAlpha / 100)
        return
    end
    local object = spell and not replace and (desaturate or alpha) and C_Spell.GetSpellCooldownDuration(spell, true)
    if not object and not rec.feedback then return end
    local button = rec.button
    rec.feedback = object and true or nil
    if desaturate and object then
        local value = object:EvaluateRemainingDuration(AB.desatCurve)
        if requiresQuantityTag and not Public(value) then value = 0 end
        button.icon:SetDesaturation(value)
    else
        button.icon:SetDesaturation(0)
    end
    if alpha and object then
        if DurationAlpha then
            button:SetAlpha(DurationAlpha(object, AB.alphaCurve))
        else
            button:SetAlpha(object:EvaluateRemainingDuration(AB.alphaCurve))
        end
    else
        button:SetAlpha(1)
    end
end

function Virtual.Cooldown(rec, spell)
    local action = rec.virtualAction
    if not action then return end
    local button = rec.button
    if spell == nil then spell = VisualSpell(action) end
    local replace, itemActive = Cooldowns(action, spell, button.cooldown, button.chargeCooldown, button.lossOfControlCooldown)
    Feedback(rec, spell, replace, itemActive)
    return spell or false
end

function Virtual.Count(rec, spell)
    local action = rec.virtualAction
    if not action then return end
    if spell == nil then spell = VisualSpell(action) end
    rec.countShown = SetCount(rec.button.Count, action, spell, M.config)
end

function Virtual.CooldownAndCount(rec, spell)
    Virtual.Count(rec, Virtual.Cooldown(rec, spell))
end

local function MacroText(action)
    if action.kind == "macro" then
        local index = MacroIndex(action.id)
        if index then return GetMacroInfo(index) end
    end
    return ""
end

function Virtual.Preview(action, tile, config)
    if not action then return end
    local spell = VisualSpell(action)
    Cooldowns(action, spell, tile.cooldown, tile.chargeCooldown)
    SetCount(tile.count, action, spell, config)
    local texture, name = Visuals(action, spell)
    tile.name:SetText(name)
    return texture, true
end

local function TextureAndText(rec, spell)
    local action = rec.virtualAction
    local button = rec.button
    local texture, name = Visuals(action, spell)
    rec.macroSpell = action.kind == "macro" and spell or nil
    rec.macroIcon = action.kind == "macro" and Public(texture) and texture or nil
    button.icon:SetTexture(texture)
    button.icon:Show()
    if button.Name then button.Name:SetText(name) end
    if button.Border then
        local equipped = action.kind == "item" and C_Item.IsEquippedItem(action.id)
        if Public(equipped) and equipped then
            button.Border:SetVertexColor(0, 1, 0, .5)
            button.Border:Show()
        else
            button.Border:Hide()
        end
    end
end

-- The client reports range changes only for requested spells. Each button requests the one it shows.
function Virtual.WatchRange(rec, spell)
    local previous = rec.rangeSpell
    rec.rangeSpell, rec.outOfRange = spell, nil
    if previous then S.SetNativeSpellRange(rec.name, previous, false) end
    if spell then S.SetNativeSpellRange(rec.name, spell, true) end
end

local function Usability(rec, spell)
    local action = rec.virtualAction
    if not action then return false end
    if spell == nil then spell = VisualSpell(action) end
    local ranged = M.config.rangeColoring and spell or nil
    if rec.rangeSpell ~= ranged then Virtual.WatchRange(rec, ranged) end
    if spell then
        local inRange = ranged and C_Spell.IsSpellInRange(spell, "target")
        rec.outOfRange = Public(inRange) and inRange == false or nil
        return C_Spell.IsSpellUsable(spell)
    end
    rec.outOfRange = nil
    if action.kind == "item" then return C_Item.IsUsableItem(action.id) end
    return true
end

function Virtual.State(rec, spell)
    local action = rec.virtualAction
    local checked = false
    if M.config.castHighlight and action then
        if spell == nil then spell = VisualSpell(action) end
        if spell then
            local current = C_Spell.IsCurrentSpell(spell)
            if Public(current) and current then
                checked = true
            else
                local repeatCast = C_Spell.IsAutoRepeatSpell(spell)
                checked = Public(repeatCast) and repeatCast == true
            end
        end
    end
    rec.button:SetChecked(checked)
    rec.decorChecked = checked
    AB.UpdateDecorState(rec)
end

local function TooltipText(tooltip, title, text)
    if Public(title) and type(title) == "string" then
        tooltip:SetText(title)
        if Public(text) and type(text) == "string" and text ~= "" then tooltip:AddLine(text, 1, 1, 1, true) end
        tooltip:Show()
    end
end

function Virtual.Tooltip(rec)
    local action = rec.virtualAction
    if not action then return end
    local kind, id = action.kind, action.id
    local tooltip = GameTooltip
    if kind == "item" then
        tooltip:SetItemByID(id)
    elseif kind == "toy" then
        tooltip:SetToyByItemID(id)
    elseif kind == "macro" then
        TooltipText(tooltip, (MacroText(action)))
    elseif kind == "flyout" then
        TooltipText(tooltip, GetFlyoutInfo(id))
    elseif kind == "equipmentset" then
        tooltip:SetEquipmentSet(id)
    elseif kind == "outfit" then
        if id == 0 then
            tooltip:SetSpellByID(SHOW_EQUIPPED_GEAR_SPELL_ID)
        else
            tooltip:SetOutfit(id)
        end
    elseif kind == "battlepet" then
        local _, customName, _, _, _, _, _, name = C_PetJournal.GetPetInfoByPetID(id)
        TooltipText(tooltip, Public(customName) and customName or name)
    else
        local spell = VisualSpell(action)
        if spell then tooltip:SetSpellByID(spell) end
    end
end


function Virtual.Usable(rec, spell)
    local usable, noMana = Usability(rec, spell)
    if not Public(usable) or usable == nil then usable = false end
    AB.Painter.Usable(rec, usable, noMana)
end

function Virtual.Paint(rec)
    local painter = AB.Painter
    if rec.virtualAction then
        rec.filled, rec.tint = true, nil
        local action = rec.virtualAction
        local spell = VisualSpell(action) or false
        TextureAndText(rec, spell)
        Virtual.Usable(rec, spell)
        Virtual.State(rec, spell)
        Virtual.CooldownAndCount(rec, spell)
        local quality
        if action.kind == "item" then
            quality = C_TradeSkillUI.GetItemReagentQualityInfo(action.id)
            if Public(quality) and not quality then quality = C_TradeSkillUI.GetItemCraftedQualityInfo(action.id) end
        end
        AB.SetQuality(rec, quality)
        painter.GlowCheck(rec)
        painter.RouteSpell(rec)
        if AB.showCosts then AB.SpellCosts.Paint(rec) end
    else
        painter.Clear(rec)
        rec.outOfRange = nil
    end
    AB.UpdateAssist(rec)
end

function S.ActionBarPreviewVirtual(ordinal, tile, config)
    local bar = M.active and AB.bars[BAR]
    local rec = bar and bar.buttons[ordinal]
    if rec and rec.virtual then return Virtual.Preview(rec.virtualAction, tile, config) end
end

-- The icon alone and true (nothing: an empty slot), for the menu's small bar pictures.
function S.ActionBarPreviewVirtualIcon(ordinal)
    local bar = M.active and AB.bars[BAR]
    local rec = bar and bar.buttons[ordinal]
    local action = rec and rec.virtual and rec.virtualAction
    if action then return (Visuals(action, VisualSpell(action))), true end
end


-- Direct actions receive their own native notifications only while their
-- type is assigned to an enabled bar. The shared flush coalesces repaints.
local function Changed()
    local bar = M.active and AB.bars[BAR]
    if bar and AB.Painter.Visible(bar) then AB.MarkBar(bar) end
end

local function RangeChanged(_, _, spell, inRange, checksRange)
    if not Number(spell) or not Public(inRange) or not Public(checksRange) then return end
    local painter, buttons = AB.Painter, AB.bars[BAR].buttons
    local out = checksRange and not inRange or nil
    for i = 1, #buttons do
        local rec = buttons[i]
        if rec.rangeSpell == spell and rec.outOfRange ~= out and painter.Visible(rec.bar) then
            rec.outOfRange = out
            painter.Tint(rec)
        end
    end
end

local IN_COMBAT = { inCombat = true }
local macroActive
function Virtual.RefreshMacros()
    local bar = macroActive and M.active and AB.bars[BAR]
    if not bar or not AB.Painter.Visible(bar) then return end
    for i = 1, #bar.filled do
        local rec = bar.filled[i]
        local action = rec.virtualAction
        if action and action.kind == "macro" then
            local spell = VisualSpell(action)
            local texture = Visuals(action, spell)
            if spell ~= rec.macroSpell or not Public(texture) or texture ~= rec.macroIcon then Virtual.Paint(rec) end
        end
    end
end

local EVENTS = {
    PLAYER_REGEN_DISABLED = Virtual.RefreshMacros,
    UPDATE_MOUSEOVER_UNIT = Virtual.RefreshMacros,
    PLAYER_FOCUS_CHANGED = Virtual.RefreshMacros,
    UPDATE_STEALTH = Virtual.RefreshMacros,
    BAG_UPDATE_COOLDOWN = Changed,
    MODIFIER_STATE_CHANGED = Changed,
    PLAYER_TARGET_CHANGED = Changed,
    SPELL_UPDATE_USES = Changed,
    SPELL_RANGE_CHECK_UPDATE = RangeChanged,
}
local registered = {}

function Virtual.SyncEvents(context)
    local bar = AB.bars[BAR]
    local items, macro, spell
    if bar and NS.ActionBarVisibilityMode(M.config, BAR) ~= VIS.NEVER then
        for i = 1, #bar.buttons do
            local action = bar.buttons[i].virtualAction
            local kind = action and action.kind
            items = items or kind == "item" or kind == "toy"
            macro = macro or kind == "macro"
            spell = spell or kind == "spell" or kind == "mount"
        end
    end
    macroActive = macro
    local range = (spell or macro) and M.config.rangeColoring
    -- A fully faded mouseover bar skips both OnHide and the next paint.
    if not range and registered.SPELL_RANGE_CHECK_UPDATE and bar then
        for i = 1, #bar.buttons do
            local rec = bar.buttons[i]
            if rec.rangeSpell then Virtual.WatchRange(rec) end
        end
    end
    for event, handler in pairs(EVENTS) do
        local wanted = (event == "BAG_UPDATE_COOLDOWN" and items)
            or (event == "MODIFIER_STATE_CHANGED" and macro)
            or (event == "PLAYER_TARGET_CHANGED" and (range or macro))
            or (handler == Virtual.RefreshMacros and macro)
            or (event == "SPELL_UPDATE_USES" and (spell or macro))
            or (event == "SPELL_RANGE_CHECK_UPDATE" and range)
        if wanted and not registered[event] then
            registered[event] = true
            context:Event(event, handler, IN_COMBAT)
        elseif not wanted and registered[event] then
            registered[event] = nil
            context:RemoveEvent(event)
        end
    end
end

function Virtual.StopEvents(context)
    macroActive = nil
    for event in pairs(registered) do
        registered[event] = nil
        context:RemoveEvent(event)
    end
end
