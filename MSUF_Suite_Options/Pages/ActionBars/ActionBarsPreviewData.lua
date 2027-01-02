local _, P = ...
local Suite, S = P.Suite, P.S
local Preview = {}
P.ActionBarPreview = Preview
local IsSecret = Suite.IsSecret
local ENUM = Suite.ActionBarEnum
local LAST_ACTION = ENUM.BAR.LAST_ACTION
local function Number(value) return not IsSecret(value) and type(value) == "number" end

function Preview.PixelUnit()
    local factor, scale = PixelUtil.GetPixelToUIUnitFactor(), UIParent:GetEffectiveScale()
    if Suite.Finite(factor) and factor > 0 and Suite.Finite(scale) and scale > 0 then return factor / scale end
end

-- Match the live bar's root-pixel steps before fitting the sample to the menu.
-- Keep the result across paints for cooldowns, charges and action updates.
function Preview.ButtonMetrics(ui, size, gap, percent)
    local m = ui.buttonMetrics
    if m and m.size == size and m.gap == gap and m.percent == percent then
        return m
    end
    local pixel = Preview.PixelUnit()
    local width, spacing, height, rowStep = Suite.ActionBarButtonMetrics(size, gap, percent, pixel)
    m = { size = size, gap = gap, percent = percent, width = width, spacing = spacing, height = height, rowStep = rowStep }
    -- The corner map uses the same root grid. Retry an unreadable sample on the next paint.
    ui.rowPixel = pixel or false
    ui.buttonMetrics = pixel and m or nil
    return m
end

local function Slot(bar, ordinal)
    local slot = S.ActionBarPreviewSlot and S.ActionBarPreviewSlot(bar, ordinal)
    if Number(slot) then return slot end
    if bar ~= 1 then return Suite.ActionBarFirstSlots[bar] + ordinal - 1 end
    -- Without the optional runtime, Blizzard's button already resolves bonus,
    -- vehicle and ordinary pages. Read it without changing the live frame.
    local native = rawget(_G, "ActionButton" .. ordinal)
    slot = native and not Suite.Safety.IsForbidden(native) and native.action
    if Number(slot) then return slot end
    local page = GetActionBarPage()
    return ((Number(page) and page or 1) - 1) * 12 + ordinal
end

function Preview.Key(bar, ordinal, config)
    local key = GetBindingKey(Suite.ActionBarCommands[bar] .. ordinal)
    if IsSecret(key) or type(key) ~= "string" then return "" end
    if config and config.shortKeybinds == false then return GetBindingText(key) end
    return S.KeyText and S.KeyText(key) or GetBindingText(key)
end

local function Action(tile, slot, config)
    tile.slot = slot
    local has = C_ActionBar.HasAction(slot)
    tile.count:SetText(C_ActionBar.GetActionDisplayCount(slot))
    local usesText = C_ActionBar.UsesActionText(slot)
    if not IsSecret(usesText) and usesText then tile.name:SetText(C_ActionBar.GetActionText(slot)) end
    local duration = C_ActionBar.GetActionCooldownDuration(slot)
    if duration then tile.cooldown:SetCooldownFromDurationObject(duration) end
    local charges = C_ActionBar.GetActionCharges(slot)
    if not IsSecret(charges) and type(charges) == "table" then
        local active = charges.isActive
        if not IsSecret(active) and active then
            local recharge = C_ActionBar.GetActionChargeDuration(slot)
            if recharge then tile.chargeCooldown:SetCooldownFromDurationObject(recharge) end
        end
        if config.hideEmptyCharges and Number(charges.maxCharges) and charges.maxCharges > 1
            and not IsSecret(charges.currentCharges) and charges.currentCharges == 0 then tile.count:SetAlpha(0) end
    end
    return C_ActionBar.GetActionTexture(slot), not IsSecret(has) and has == true
end

local function LegacyCooldown(cooldown, start, duration, enabled)
    -- These legacy APIs do not offer duration objects. Never inspect or send
    -- protected numeric values through the tainted SetCooldown path.
    if Number(start) and Number(duration) and not IsSecret(enabled)
        and enabled and enabled ~= 0 and start > 0 and duration > 0 then
        cooldown:SetCooldown(start, duration)
    end
end

-- A sample frozen for reduced motion (ActionBarsPreviewMotion.lua) runs again
-- before it is cleared, so no live cooldown is ever read into a paused frame.
local function Release(cooldown)
    if rawget(cooldown, "abStill") then
        cooldown.abStill = nil
        cooldown:Resume()
    end
    cooldown:Clear()
end

-- A pet action's icon (a token names a global texture path) and whether the slot holds an action.
local function PetAction(ordinal)
    local name, icon, token = GetPetActionInfo(ordinal)
    if not IsSecret(token) and token and not IsSecret(icon) and type(icon) == "string" then
        icon = rawget(_G, icon)
    end
    return icon, not IsSecret(name) and name ~= nil
end

function Preview.Read(tile, bar, ordinal, config)
    tile.key:SetText(Preview.Key(bar, ordinal, config))
    tile.count:SetText("")
    tile.count:SetAlpha(1)
    tile.cost:SetText(S.ActionBarPreviewCost and S.ActionBarPreviewCost(bar, ordinal) or "")
    tile.name:SetText("")
    Release(tile.cooldown)
    Release(tile.chargeCooldown)
    local texture, filled
    if bar == ENUM.BAR.INDEPENDENT then
        tile.slot = nil
        if S.ActionBarPreviewVirtual then texture, filled = S.ActionBarPreviewVirtual(ordinal, tile, config) end
    elseif bar <= LAST_ACTION then
        texture, filled = Action(tile, Slot(bar, ordinal), config)
    elseif bar == 11 then
        local forms = GetNumShapeshiftForms()
        if Number(forms) and ordinal <= forms then
            texture = GetShapeshiftFormInfo(ordinal)
            filled = true
            LegacyCooldown(tile.cooldown, GetShapeshiftFormCooldown(ordinal))
        end
    else
        texture, filled = PetAction(ordinal)
        if filled then LegacyCooldown(tile.cooldown, GetPetActionCooldown(ordinal)) end
    end
    tile.icon:SetTexture(texture)
    tile.filled, tile.pressed = filled == true, false
    tile.icon:SetShown(tile.filled)
    tile.glow, tile.assist, tile.cooldownSample, tile.rechargeSample = false, false, false, false
    -- The color setting the bar's own paint tints this button with.
    tile.tint = bar <= LAST_ACTION and S.ActionBarPreviewTint and S.ActionBarPreviewTint(bar, ordinal) or nil
end

-- The icon a button shows now and true (nothing: an empty slot), for the small pictures of the Looks tab: the action's
-- texture, Bar 10's own action's (the module's virtual buttons), the stance's or the pet action's.
function Preview.Icon(bar, ordinal)
    if bar == ENUM.BAR.INDEPENDENT then
        if S.ActionBarPreviewVirtualIcon then return S.ActionBarPreviewVirtualIcon(ordinal) end
    elseif bar <= LAST_ACTION then
        -- The texture goes straight to SetTexture (no truth test: it may be secret).
        local slot = Slot(bar, ordinal)
        local has = C_ActionBar.HasAction(slot)
        if not IsSecret(has) and has == true then return C_ActionBar.GetActionTexture(slot), true end
    elseif bar == ENUM.BAR.STANCE then
        local forms = GetNumShapeshiftForms()
        if Number(forms) and ordinal <= forms then return (GetShapeshiftFormInfo(ordinal)), true end
    elseif bar == ENUM.BAR.PET then
        local icon, filled = PetAction(ordinal)
        if filled then return icon, true end
    end
end

-- Out of range, a spell alert and a rotation recommendation are short-lived
-- on a real bar, so their options would almost never show. While an option is
-- on, the second button the preview displays wears the out-of-range color,
-- the third the alert glow and the fourth the recommendation (Retail; the last
-- button when fewer show), on a sample icon if the slot is empty. Stance and
-- pet buttons have none of these states. `displayed` lists the `shown`
-- buttons in order, after Preview.Read.
local SAMPLE_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local SAMPLE_RANGE, SAMPLE_GLOW, SAMPLE_ASSIST = 2, 3, 4
local SAMPLE_CHARGES = "1"
local function SampleTile(displayed, shown, position)
    local tile = displayed[math.min(position, shown)]
    if not tile.filled then
        tile.icon:SetTexture(SAMPLE_ICON)
        tile.icon:SetShown(true)
        tile.filled = true
    end
    return tile
end
-- Whether a cooldown frame runs now (a secret live one counts as running).
function Preview.CooldownRunning(cooldown)
    local _, duration = cooldown:GetCooldownTimes()
    if IsSecret(duration) then return true end
    return type(duration) == "number" and duration > 0
end
function Preview.Press(tile, c, bar, color, edges, border)
    local mode = tile.pressed and c.pushedStyle
    local styles = ENUM.HIGHLIGHT
    if mode == styles.BORDER and bar > LAST_ACTION then mode = styles.FILL end
    if mode == styles.BORDER or tile.pressEdges then
        tile.pressEdges = tile.pressEdges or edges(tile)
        border(tile.pressEdges, tile, 2, color, mode == styles.BORDER)
    end
    if mode == styles.FILL or mode == styles.BLIZZARD then
        local press = tile.press or tile:CreateTexture(nil, "OVERLAY")
        tile.press = press
        press:SetAllPoints(tile.icon)
        press:SetBlendMode("ADD")
        if mode == styles.FILL then
            local r, g, b = P.RGB(color)
            press:SetColorTexture(r, g, b, .35)
        else
            press:SetTexture("Interface\\Buttons\\UI-Quickslot-Depress")
        end
        press:Show()
    elseif tile.press then tile.press:Hide() end
end

function Preview.SampleSupported(bar, state)
    return bar <= LAST_ACTION or state ~= "range" and state ~= "alert"
end

-- Only explicit previews need an explanation. The default scene deliberately mixes several effects.
function Preview.SampleBlocker(bar, config, state)
    if not state or not Preview.SampleSupported(bar, state) then return end
    local prefix = "bar" .. bar
    if Suite.ActionBarVisibilityMode(config, bar) == ENUM.VISIBILITY.NEVER then
        return Suite.ActionBarVisibilityPrefix(config, bar) .. "Visibility", "Hidden right now by a bar rule."
    elseif state == "range" then
        if not config.rangeColoring then return "rangeColoring", "Out-of-range warning", true end
        if config.rangeIndicator == 2 and not config[prefix .. "Keybind"] then
            return prefix .. "Keybind", "The warning uses hidden keybind text."
        end
    elseif state == "alert" and config.procGlow == ENUM.PROC_GLOW.NONE then
        return "procGlow", "Spell alert glow", true
    elseif state == "pressed" and config.pushedStyle == ENUM.HIGHLIGHT.NONE then
        return "pushedStyle", "Pressed highlight", true
    elseif state == "cooldown" and not config.cooldownNumbers and config.swipeAlpha == 0 then
        return "swipeAlpha", "Cooldown swipe and numbers are hidden."
    end
end

function Preview.Sample(displayed, shown, bar, config, state)
    if shown == 0 then return end
    if state and Preview.SampleSupported(bar, state) then
        local tile = SampleTile(displayed, shown, 1)
        if state == "pressed" then tile.pressed = true
        elseif state == "range" and config.rangeColoring then tile.tint = "rangeColor"
        elseif state == "alert" and config.procGlow ~= ENUM.PROC_GLOW.NONE then tile.glow = true
        elseif state == "cooldown" and not Preview.CooldownRunning(tile.cooldown) then tile.cooldownSample = true end
        return
    end
    if bar <= LAST_ACTION then
        if config.rangeColoring then SampleTile(displayed, shown, SAMPLE_RANGE).tint = "rangeColor" end
        if config.procGlow ~= ENUM.PROC_GLOW.NONE then SampleTile(displayed, shown, SAMPLE_GLOW).glow = true end
        if not Suite.Client.isForever and config.assistStyle ~= ENUM.ASSIST_STYLE.BLIZZARD then
            SampleTile(displayed, shown, SAMPLE_ASSIST).assist = true
        end
    end
    -- No live cooldown on the bar: the first button with an action runs a sample
    -- one (the preview's motion driver loops it), so the countdown shows and moves.
    local live, first, recharging = false, nil, false
    for index = 1, shown do
        local tile = displayed[index]
        live = live or Preview.CooldownRunning(tile.cooldown)
        recharging = recharging or Preview.CooldownRunning(tile.chargeCooldown)
        first = first or tile.filled and tile or nil
    end
    if first and not live then first.cooldownSample = true end
    -- No live recharge on an action bar: the last other button is a spell with
    -- two charges, one left and one recharging (the driver loops the recharge),
    -- so the charge count, the recharge edge and its numbers show.
    if bar > LAST_ACTION or recharging then return end
    for index = shown, 1, -1 do
        if not displayed[index].cooldownSample then
            local tile = SampleTile(displayed, shown, index)
            tile.rechargeSample = true
            tile.count:SetText(SAMPLE_CHARGES)
            tile.count:SetAlpha(1)
            return
        end
    end
end

-- Page arrows hang beside bar 1 only: the side they sit on ("LEFT" or
-- "RIGHT"), else nil.
function Preview.PageArrowSide(bar, config)
    if bar ~= ENUM.BAR.MAIN or not config.pageArrows then return nil end
    return config.pageArrowSide == ENUM.PAGE_ARROW_SIDE.LEFT and "LEFT" or "RIGHT"
end

-- The preview owns no timer loop. A burst of native changes gets one paint
-- next frame; subscriptions and queued work stop when this canvas hides.
local EVENTS = { "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_OVERRIDE_ACTIONBAR", "UPDATE_VEHICLE_ACTIONBAR", "UPDATE_BINDINGS", "UPDATE_MACROS",
    "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_USES", "BAG_UPDATE_DELAYED",
    "SPELL_UPDATE_ICON", "UPDATE_SUMMONPETS_ACTION",
    "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_COOLDOWN",
    "PET_BAR_UPDATE", "PET_UI_UPDATE", "PET_BAR_UPDATE_COOLDOWN", "UNIT_PET",
    "MODIFIER_STATE_CHANGED", "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED" }
-- The kit host registers the events while the preview shows and repaints once
-- a frame however many arrive; the events themselves stay here.
function Preview.Watch(ui)
    local host = ui.host
    local event = "MSUFSuite.ActionBars.ActionsChanged"
    local function ActionsChanged()
        if ui.selected() == ENUM.BAR.INDEPENDENT then ui.kit:Request("actions") end
    end
    ui.kit = Suite.PreviewKit.NewHost(nil, { frame = host, paint = function() ui.Paint() end,
        activate = function(kit)
            ui.buttonMetrics = nil
            for _, nativeEvent in ipairs(EVENTS) do host:RegisterEvent(nativeEvent) end
            EventRegistry:RegisterCallback(event, ActionsChanged, kit)
            kit:Paint("show")
        end,
        deactivate = function(kit)
            host:UnregisterAllEvents()
            EventRegistry:UnregisterCallback(event, kit)
        end })
    host:SetScript("OnEvent", function(_, event, unit)
        if event == "UNIT_PET" and (IsSecret(unit) or unit ~= "player") then return end
        if event == "UI_SCALE_CHANGED" or event == "DISPLAY_SIZE_CHANGED" then ui.buttonMetrics = nil end
        ui.kit:Request("event")
    end)
    host:SetScript("OnShow", function() ui.kit:Activate() end)
    host:SetScript("OnHide", function() ui.kit:Deactivate() end)
    if host:IsVisible() then ui.kit:Activate() end
end
