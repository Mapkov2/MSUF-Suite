local _, P = ...
local NS, S = P.NS, P.Suite
-- Static button styling (configuration time, out of combat). Suite buttons
-- use the regions of ActionButtonTemplate; adopted stance/pet buttons are
-- Blizzard's, so only cosmetic regions are touched there and every suite
-- texture lives in the suite's own records, never on Blizzard tables.
-- Every button remembers the style generations it was styled with (the
-- global AB.styleGen and its bar's styleGen); a refresh restyles only the
-- buttons whose look changed.
local AB = P.ActionBars
local M = AB.M
local max, floor = math.max, math.floor
-- The color setting of each usable state (S.USABLE).
local USABLE = S.USABLE
local TINT_KEYS = { [USABLE.USABLE] = "usableColor", [USABLE.NO_POWER] = "noPowerColor", [USABLE.UNUSABLE] = "unusableColor" }
AB.TINT_KEYS = TINT_KEYS
-- Highlight and pressed choices (the fourth, none, draws nothing).
local STYLE_BORDER, STYLE_FILL, STYLE_BLIZZARD = AB.ENUM.HIGHLIGHT.BORDER, AB.ENUM.HIGHLIGHT.FILL, AB.ENUM.HIGHLIGHT.BLIZZARD
local PROC_BLIZZARD = AB.ENUM.PROC_GLOW.BLIZZARD
local CanAccessFrame = NS.Safety.CanAccessFrame
-- Cooldown frames beside the main swipe that follow the icon.
local EXTRA_COOLDOWNS = { "chargeCooldown", "lossOfControlCooldown" }
local CAST_EFFECTS = { "SpellCastAnimFrame", "InterruptDisplay", "TargetReticleAnimFrame" }
local NATIVE_CAST_BUTTON_SIZE = 45
AB.styleGen = 0

local function Class()
    local _, class = UnitClass("player")
    return S.Public(class) and class or nil
end

-- The usability tints, by usable state. A color left at its default keeps
-- the stock tint (S.USABLE_TINT, Blizzard's own), so the defaults paint
-- exactly what the bars always did. customTints tells the reused Blizzard
-- buttons whether the suite has to paint usability at all.
local function BuildTints(style, config)
    local tints, rules, stock = style.tints or {}, S.catalog.actionbars.rules, S.USABLE_TINT
    style.tints, style.customTints = tints, false
    for state, key in pairs(TINT_KEYS) do
        local color = tints[state] or {}
        tints[state] = color
        if config[key] == rules[key].default then
            color[1], color[2], color[3] = stock[state][1], stock[state][2], stock[state][3]
        else
            color[1], color[2], color[3] = S.RGB(config[key])
            style.customTints = true
        end
    end
end

-- Resolved once per style change; buttons read plain values from here.
function AB.BuildStyle()
    local config = M.config
    local style = AB.style or {}
    AB.style = style
    style.font = S.ResolveFont(config.font)
    style.texts = style.texts or {}
    for _, key in ipairs({ "keybind", "macro", "count", "cooldown" }) do
        local text = style.texts[key] or {}
        style.texts[key] = text
        NS.ActionBarTextStyle(text, config, key, style.font)
    end
    style.zoom = config.iconZoom / 100
    AB.ResolveShape(style, config)
    -- MSUF's icon skin for the button shape (a shaped button takes skins of
    -- its shape over its mask) draws the border in place of the Suite's own;
    -- Button border 0 turns borders off and a SharedMedia border texture wins.
    style.mediaBorder = config.mediaBorder and config.mediaBorder ~= "" and AB.ResolveMediaBorder(config.mediaBorder) or nil
    style.skin = config.borderSize > 0 and not style.mediaBorder and NS.HostBridge.IconSkinLook(config.iconSkin, style.shape) or nil
    style.border = (style.skin or style.mediaBorder) and 0 or config.borderSize
    local classR, classG, classB = S.ClassRGB(Class())
    if config.borderClassColor and classR then
        style.br, style.bg, style.bb = classR, classG, classB
    else
        style.br, style.bg, style.bb = S.RGB(config.borderColor)
    end
    if config.interactionClassColor and classR then
        style.ir, style.ig, style.ib = classR, classG, classB
    else
        style.ir, style.ig, style.ib = S.RGB(config.interactionColor)
    end
    style.sr, style.sg, style.sb = S.RGB(config.slotColor)
    style.slotAlpha = config.slotAlpha / 100
    style.kr, style.kg, style.kb = S.RGB(config.keybindColor)
    style.mr, style.mg, style.mb = S.RGB(config.macroColor)
    style.cr, style.cg, style.cb = S.RGB(config.countColor)
    style.dr, style.dg, style.db = S.RGB(config.cooldownColor)
    style.pr, style.pg, style.pb = S.RGB(config.spellCostColor)
    AB.showCosts = config.spellCosts
    if AB.showCosts then AB.SpellCosts.Drop() end
    style.wr, style.wg, style.wb = S.RGB(config.swipeColor)
    style.swipeAlpha = config.swipeAlpha / 100
    style.highlight, style.pushed = config.highlightStyle, config.pushedStyle
    style.rr, style.rg, style.rb = S.RGB(config.rangeColor)
    style.rangeKey = config.rangeIndicator == 2 or config.rangeIndicator == 3
    style.rangeIcon = config.rangeIndicator ~= 2
    BuildTints(style, config)
    AB.roundSkinActive = false
    AB.styleGen = AB.styleGen + 1
    return style
end

-- Four textures on the button, created once per record and key.
function AB.Edges(rec, key, layer, sublevel)
    local set = rec[key]
    if not set then
        set = {}
        local owner = layer == "OVERLAY" and AB.DecorationHost(rec) or rec.button
        for i = 1, 4 do set[i] = S.CreateTexture(owner, nil, layer, nil, sublevel) end
        rec[key] = set
    end
    return set
end

-- Four edges inside the button rect (shared with the cooldown manager).
AB.PlaceEdges = S.PlaceEdges

function AB.ShowEdges(set, shown)
    if not set then return end
    for i = 1, 4 do set[i]:SetShown(shown) end
end

local Edges, PlaceEdges, ShowEdges = AB.Edges, AB.PlaceEdges, AB.ShowEdges

-- Remembers a template texture's own art once, so "Blizzard" can restore it.
local function Remember(rec, key, texture)
    rec.art = rec.art or {}
    if texture and rec.art[key] == nil then
        rec.art[key] = {
            atlas = texture:GetAtlas(),
            file = texture:GetTexture(),
            blend = texture:GetBlendMode(),
        }
    end
    return rec.art[key]
end

local function StyleInteraction(rec, key, texture, mode, alpha)
    if not texture then return end
    local art = Remember(rec, key, texture)
    local style = AB.style
    texture:ClearAllPoints()
    texture:SetAllPoints(rec.button)
    if mode == STYLE_BLIZZARD and art then
        if art.atlas then
            texture:SetAtlas(art.atlas)
        elseif art.file then
            texture:SetTexture(art.file)
        end
        texture:SetBlendMode(art.blend or "ADD")
        texture:SetVertexColor(1, 1, 1, 1)
        texture:SetAlpha(1)
    elseif mode == STYLE_FILL then
        texture:SetColorTexture(style.ir, style.ig, style.ib, alpha)
        texture:SetBlendMode("ADD")
        texture:SetAlpha(1)
    else
        texture:SetAlpha(0)
    end
end

local function Text(fontString, size, r, g, b, shown, kind)
    if not fontString then return end
    local text = AB.style.texts[kind]
    S.SetStyledFont(fontString, text.font, size, text.flags, text.rendering,
        text.shadow, text.shadowOpacity, text.shadowDistance)
    fontString:SetTextColor(r, g, b)
    fontString:SetAlpha(shown and 1 or 0)
end

local function Hide(region)
    if region then region:SetAlpha(0) end
end

local function HideRegion(region)
    if region then region:Hide() end
end

-- Blizzard's proc alert on a suite button, played exactly as
-- ActionButtonSpellAlertManager plays a default alert on a button without
-- a bar or action field (template, 1.4x size, start animation, then loop).
-- The manager is not called: it records every alert in its shared
-- activeAlerts table, which Blizzard walks for its own buttons, and a
-- suite entry there would taint that walk. The frame is created raw, as
-- the manager creates it, so the flipbook looks the same. Both clients ship
-- the template (Blizzard_ActionBar/Shared/ActionButtonSpellAlerts.xml).
local ALERT_TEMPLATE = "ActionButtonSpellAlertTemplate"
local interface = GetBuildInfo and select(4, GetBuildInfo())
local restrictedAlert = type(interface) == "number" and interface >= 120200 and not (NS.Client and NS.Client.SecretCaps)
local ShouldAurasBeSecret = restrictedAlert and C_Secrets.ShouldAurasBeSecret
-- Work the client denied while auras are secret: suite alerts to hide and
-- reused buttons whose alert opacity is still to write.
local pendingAlertHides, pendingNativeAlerts = {}, {}
local alertWatcher

local function StopAlert(alert)
    if not CanAccessFrame(alert) then return false end
    alert:Hide()
    alert.ProcStartAnim:Stop()
    pendingAlertHides[alert] = nil
    return true
end

local function ResumeAlerts(watcher)
    for alert in pairs(pendingAlertHides) do StopAlert(alert) end
    for button in pairs(pendingNativeAlerts) do
        AB.SetNativeAlertAlpha(button, M.active and M.config.procGlow ~= PROC_BLIZZARD and 0 or 1)
    end
    if not next(pendingAlertHides) and not next(pendingNativeAlerts) then watcher:UnregisterAllEvents() end
end

local function WatchAlerts()
    if not alertWatcher then
        alertWatcher = CreateFrame("Frame")
        alertWatcher:SetScript("OnEvent", ResumeAlerts)
    end
    alertWatcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    if NS.Client.SupportsEvent("ADDON_RESTRICTION_STATE_CHANGED") then
        alertWatcher:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
end

-- Writes the opacity, or answers the alert the client denies for now.
local function FadeAlert(alert, alpha)
    if not CanAccessFrame(alert) then return S.Public(alert) and alert end
    alert:SetAlpha(alpha)
end

-- Blizzard's proc alerts on a reused button. ActionButtonSpellAlertManager
-- puts the alert of the assisted-combat rotation action on the button's
-- AssistedCombatRotationFrame instead of the button itself.
function AB.SetNativeAlertAlpha(button, alpha)
    if not CanAccessFrame(button) then return end
    local rotation = button.AssistedCombatRotationFrame
    local denied = FadeAlert(button.SpellActivationAlert, alpha)
    denied = FadeAlert(CanAccessFrame(rotation) and rotation.SpellActivationAlert, alpha) or denied
    if denied and not pendingNativeAlerts[button] then
        pendingNativeAlerts[button] = true
        WatchAlerts()
    elseif not denied and pendingNativeAlerts[button] then
        pendingNativeAlerts[button] = nil
    end
end

function AB.AlertAvailable(alert)
    if not S.Public(alert) then return false end
    if alert then return CanAccessFrame(alert) end
    return not (ShouldAurasBeSecret and ShouldAurasBeSecret())
end

function AB.ShowAlert(button)
    local alert = button.SpellActivationAlert
    if not alert then
        alert = CreateFrame("Frame", nil, button, ALERT_TEMPLATE)
        button.SpellActivationAlert = alert
        if not CanAccessFrame(alert) then return false end
        alert:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
    pendingAlertHides[alert] = nil
    alert:SetSize(button:GetWidth() * 1.4, button:GetHeight() * 1.4)
    alert:Show()
    alert.ProcStartAnim:Play()
    return true
end

function AB.HideAlert(button)
    local alert = button.SpellActivationAlert
    if StopAlert(alert) or not S.Public(alert) or not alert then return end
    pendingAlertHides[alert] = true
    WatchAlerts()
end

-- Icon crop, hidden template art and the empty-slot fill behind the icon
-- (filled slots cover it).
local function StyleIcon(rec, border)
    local button, style = rec.button, AB.style
    local icon = button.icon
    if icon then
        if button.IconMask and not rec.unmasked then
            icon:RemoveMaskTexture(button.IconMask)
            rec.unmasked = true
        end
        local bar = rec.bar
        local size = bar.size or M.config[bar.key.Size]
        local framed = rec.roundLook or style.round or M.config.borderArt == AB.ENUM.BORDER_ART.BLIZZARD
        NS.PlaceActionBarIcon(icon, button, size, bar.height or size, style.zoom, border, framed)
    end
    Hide(button:GetNormalTexture())
    HideRegion(button.SlotArt)
    HideRegion(button.SlotBackground)
    if rec.owned then
        Hide(button.Flash)
        Hide(button.NewActionTexture)
        Hide(button.SpellHighlightTexture)
    end
    local slot = rec.slotTexture
    if not slot then
        slot = S.CreateTexture(button, nil, "BACKGROUND", nil, -8)
        rec.slotTexture = slot
    end
    slot:ClearAllPoints()
    slot:SetPoint("TOPLEFT", button, "TOPLEFT", border, -border)
    slot:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -border, border)
    slot:SetColorTexture(style.sr, style.sg, style.sb, style.slotAlpha)
end

-- Border, mouseover and pressed looks. Mouseover uses HIGHLIGHT-layer edges
-- that show on hover without scripts. The pressed border needs press state
-- (owned buttons only); adopted buttons fall back to the fill.
local function StyleInteractions(rec, size, border)
    local button, style = rec.button, AB.style
    PlaceEdges(Edges(rec, "borderEdges", "OVERLAY", 6), button, border, style.br, style.bg, style.bb, 1)
    -- A round button's mouseover border is a ring (Decorations.lua).
    local circle = rec.roundLook or style.round
    local hoverWidth = style.highlight == STYLE_BORDER and not circle and max(1, floor(size / 20 + .5)) or 0
    PlaceEdges(Edges(rec, "hoverEdges", "HIGHLIGHT", 7), button, hoverWidth, style.ir, style.ig, style.ib, 1)
    AB.HoverRing(rec, size, circle and style.highlight == STYLE_BORDER)
    StyleInteraction(rec, "highlight", button:GetHighlightTexture(), style.highlight, .25)
    local pushed = style.pushed
    if pushed == STYLE_BORDER and not rec.owned then pushed = STYLE_FILL end
    local press = Edges(rec, "pressEdges", "OVERLAY", 7)
    PlaceEdges(press, button, pushed == STYLE_BORDER and max(1, floor(size / 15 + .5)) or 0, style.ir, style.ig, style.ib, 1)
    ShowEdges(press, false)
    rec.pressBorder = pushed == STYLE_BORDER
    StyleInteraction(rec, "pushed", button:GetPushedTexture(), pushed, .35)
    local checked = style.highlight == STYLE_BLIZZARD and STYLE_BLIZZARD or STYLE_FILL
    StyleInteraction(rec, "checked", button:GetCheckedTexture(), checked, .3)
end

-- Keybind top right, count bottom right, macro name at the bottom. Native
-- and adopted buttons show the key on a suite font string, because
-- Blizzard rewrites its own HotKey text.
local TEXT_POINTS = NS.AnchorPoints
local function AnchorText(text, rec, group, default, x, y)
    local c, keys = M.config, rec.bar.key
    local choice = c[keys[group .. "Point"]] or 1
    local point = TEXT_POINTS[choice - 1]
    if point then x, y = 0, 0 else point = default end
    text:ClearAllPoints()
    text:SetPoint(point, rec.button, point, x + (c[keys[group .. "X"]] or 0), y + (c[keys[group .. "Y"]] or 0))
    text:SetJustifyH(point:find("LEFT", 1, true) and "LEFT" or point:find("RIGHT", 1, true) and "RIGHT" or "CENTER")
end
local function CooldownText(text, rec, size, fontScale)
    local c, style = M.config, AB.style
    local fontSize = max(6, c[rec.bar.key.CooldownSize] - fontScale)
    if c[rec.bar.key.CooldownAutoSize] ~= false then fontSize = math.min(fontSize, max(6, floor(size * .42))) end
    AnchorText(text, rec, "Cooldown", "CENTER", 0, 0)
    Text(text, fontSize, style.dr, style.dg, style.db, true, "cooldown")
end

local function StyleTexts(rec, size, border, fontScale)
    local button, style, config = rec.button, AB.style, M.config
    local keys = rec.bar.key
    local hotkey = rec.owned and not rec.native and button.HotKey or rec.keyText
    if not rec.owned or rec.native then
        Hide(button.HotKey)
        if not hotkey then
            hotkey = S.CreateFontString(button, nil, "OVERLAY")
            rec.keyText = hotkey
        end
    end
    if hotkey then
        hotkey:ClearAllPoints()
        AnchorText(hotkey, rec, "Keybind", "TOPRIGHT", -1 - border, -2 - border)
        local keySize = max(6, config[keys.KeybindSize] - fontScale)
        hotkey:SetWordWrap(false)
        hotkey:SetSize(max(1, size - 2), keySize + 2)
        Text(hotkey, keySize, style.kr, style.kg, style.kb, config[keys.Keybind], "keybind")
        if style.rangeKey then
            rec.keyRangeStyle = nil
            AB.RangeKey(rec)
        end
    end
    local count = button.Count
    if count then
        count:ClearAllPoints()
        AnchorText(count, rec, "Count", "BOTTOMRIGHT", -1 - border, 2 + border)
        Text(count, config[keys.CountSize], style.cr, style.cg, style.cb,
            rec.nativeCountAlpha ~= 0 and rec.countShown ~= false, "count")
    end
    local cost = rec.costText
    if AB.showCosts and not cost and rec.bar.index <= AB.ENUM.BAR.LAST_ACTION then
        cost = S.CreateFontString(button, nil, "OVERLAY")
        rec.costText = cost
    end
    if cost then
        cost:ClearAllPoints()
        cost:SetPoint("TOPLEFT", button, "TOPLEFT", 1 + border, -2 - border)
        Text(cost, config.spellCostSize, style.pr, style.pg, style.pb, AB.showCosts, "count")
        rec.costShort = nil
        AB.SpellCosts.Color(rec)
    end
    local name = button.Name
    if name then
        name:ClearAllPoints()
        AnchorText(name, rec, "Macro", "BOTTOM", 0, 2 + border)
        name:SetWidth(max(1, size - 2))
        name:SetHeight(config[keys.MacroSize] + 2)
        name:SetWordWrap(false)
        local showMacro = rec.owned and config[keys.Macro] == true
        Text(name, config[keys.MacroSize], style.mr, style.mg, style.mb, showMacro, "macro")
        name:SetShown(showMacro)
    end
end

local function RestoreSwipe(cast)
    if not M.active then return end
    local button = cast:GetParent()
    local rec = AB.records[button]
    if rec and rec.native then
        local style = AB.style
        button.cooldown:SetSwipeColor(style.wr, style.wg, style.wb, style.swipeAlpha)
    end
end

local function StyleCooldowns(rec, size, fontScale, border)
    local button, style, config = rec.button, AB.style, M.config
    -- Reuse the slot's inner rectangle for all three swipes under a flat stroke.
    local target = border > 0 and not (rec.roundLook or style.round) and rec.slotTexture or button.icon or button
    local cooldown = button.cooldown
    if cooldown then
        cooldown:ClearAllPoints()
        cooldown:SetAllPoints(target)
        local cast = rec.native and button.SpellCastAnimFrame
        if cast and not rec.swipeHooked then
            NS.Safety.HookScript(cast, "OnHide", RestoreSwipe)
            rec.swipeHooked = true
        end
        if not cast or not cast:IsShown() then cooldown:SetSwipeColor(style.wr, style.wg, style.wb, style.swipeAlpha) end
        cooldown:SetDrawEdge(false)
        cooldown:SetDrawBling(false)
        cooldown:SetHideCountdownNumbers(not config.cooldownNumbers)
        local text = cooldown:GetCountdownFontString()
        if text then
            CooldownText(text, rec, size, fontScale)
        end
    end
    local rechargeNumbers = config.cooldownNumbers and config.rechargeNumbers
    for i = 1, #EXTRA_COOLDOWNS do
        local key = EXTRA_COOLDOWNS[i]
        local extra = button[key]
        if extra then
            extra:ClearAllPoints()
            extra:SetAllPoints(target)
            extra:SetHideCountdownNumbers(key == "lossOfControlCooldown" or not rechargeNumbers)
            local text = extra:GetCountdownFontString()
            if text then CooldownText(text, rec, size, fontScale) end
        end
    end
end

local function StyleEffect(context, frame, enabled)
    if not frame then return end
    if enabled then
        context:RestoreProperty(frame, "SetAlpha")
    else
        context:Alpha(frame, 0)
    end
end

local function StyleAnimations(rec, size)
    local button = rec.button
    local context, config = M.context, M.config
    -- Keep Blizzard's animation callbacks running, including its cast state cleanup.
    if rec.owned then
        for _, key in ipairs(CAST_EFFECTS) do
            local frame = button[key]
            if frame then context:Scale(frame, size / NATIVE_CAST_BUTTON_SIZE) end
            StyleEffect(context, frame, config.castAnimations)
        end
    elseif rec.bar.index == AB.ENUM.BAR.PET then
        if button.Flash then
            context:Property(button.Flash, "GetWidth", "SetWidth", 31.6 * size / 30)
            context:Property(button.Flash, "GetHeight", "SetHeight", 30.9 * size / 30)
        end
    end
    if button.AutoCastOverlay then context:Scale(button.AutoCastOverlay, size / (rec.owned and NATIVE_CAST_BUTTON_SIZE or 30)) end
    StyleEffect(context, button.CooldownFlash, config.cooldownReadyFlash)
    -- The main swipe already has bling disabled; charge recharges have their own cooldown.
    local charges = button.chargeCooldown
    if charges then
        if config.cooldownReadyFlash then
            context:RestoreProperty(charges, "SetDrawBling")
        else
            context:Property(charges, "GetDrawBling", "SetDrawBling", false)
        end
    end
end

-- Reuse the decoration host so the effect never touches the clickable
-- button, its swipe or its text. Engine animations only, built on style.
local ROUND_RIPPLE = "Interface\\AddOns\\MSUF_Suite\\Media\\PressRound.tga"
local RIPPLES = {
    RECTANGLE = "Interface\\AddOns\\MSUF_Suite\\Media\\PressSquare.tga",
    ROUNDED = ROUND_RIPPLE, ROUNDED_S1 = ROUND_RIPPLE, ROUNDED_S2 = ROUND_RIPPLE,
    ROUNDED_S4 = ROUND_RIPPLE, ROUNDED_S5 = ROUND_RIPPLE,
    CIRCLE = "Interface\\AddOns\\MSUF_Suite\\Media\\PressCircle.tga",
}
local function HideRipple(group)
    local art = group.art
    if art then art:Hide() end
end

local function NewRipple(rec)
    local rim = S.CreateTexture(AB.DecorationHost(rec), nil, "OVERLAY", nil, 7)
    rim:SetAllPoints(rec.button)
    rim:SetBlendMode("ADD")
    rim:SetAlpha(0)
    rim:Hide()
    local group = rim:CreateAnimationGroup()
    group.art = rim
    local grow = group:CreateAnimation("Scale")
    grow:SetOrder(1)
    grow:SetScaleFrom(.88, .88)
    grow:SetScaleTo(1.25, 1.25)
    grow:SetOrigin("CENTER", 0, 0)
    grow:SetSmoothing("OUT")
    grow:SetDuration(.26)
    local light = group:CreateAnimation("Alpha")
    light:SetOrder(1)
    light:SetFromAlpha(.95)
    light:SetToAlpha(0)
    light:SetSmoothing("IN_OUT")
    light:SetDuration(.26)
    group:SetScript("OnFinished", HideRipple)
    group:SetScript("OnStop", HideRipple)
    rec.rippleArt, rec.rippleGroup = rim, group
end

local function StyleRipple(rec, look)
    if rec.rippleGroup then rec.rippleGroup:Stop() end
    rec.pressRipple = nil
    if not M.config.pressRipple or not rec.owned or rec.masqued or rec.index > rec.bar.count
        or M.config[rec.bar.key.Visibility] == AB.ENUM.VISIBILITY.NEVER then return end
    local art = RIPPLES[look.shape] or look.ring
    if not art then return end
    if not rec.rippleGroup then NewRipple(rec) end
    rec.rippleArt:SetTexture(art)
    rec.rippleArt:SetVertexColor(AB.style.ir, AB.style.ig, AB.style.ib, 1)
    rec.pressRipple = rec.rippleGroup
end

-- Applies the static look to one button; all writes are idempotent and
-- nothing here runs from events. A button Masque skins (Masque.lua) keeps
-- only the Suite's texts and cooldowns: icon, frame, interaction art, shape
-- and icon skin are Masque's then.
-- Cache one circular look per style generation. A bar only switches
-- references during its style pass, never during action or cooldown updates.
local circleConfig, circleLook = { buttonShape = NS.ActionBarEnum.BUTTON_SHAPE.CIRCLE }, {}
local function RoundLook()
    if circleLook.generation ~= AB.styleGen then
        local style = AB.style
        AB.ResolveShape(circleLook, circleConfig)
        circleLook.skin = M.config.borderSize > 0 and not style.mediaBorder
            and NS.HostBridge.IconSkinLook(M.config.iconSkin, circleLook.shape) or nil
        circleLook.border = (circleLook.skin or style.mediaBorder) and 0 or M.config.borderSize
        circleLook.br, circleLook.bg, circleLook.bb = style.br, style.bg, style.bb
        AB.roundSkinActive, AB.roundSkinSignature = true, circleLook.skin and circleLook.skin.signature
        circleLook.generation = AB.styleGen
    end
    return circleLook
end

-- UpdateButtonArt runs again on layout changes, and the quality overlay
-- may not exist until the first crafted item reaches the slot.
local function NativeArt(button)
    local rec = M.active and AB.records[button]
    if not rec or rec.masqued then return end
    Hide(button:GetNormalTexture())
    HideRegion(button.SlotArt)
    HideRegion(button.SlotBackground)
    StyleInteraction(rec, "pushed", button:GetPushedTexture(), AB.style.pushed, .35)
end

local function NativeQuality(button)
    local rec = M.active and AB.records[button]
    local frame = rec and button.ProfessionQualityOverlayFrame
    if frame and CanAccessFrame(frame) and (rec.qualityFrame ~= frame or rec.qualitySize ~= rec.bar.size) then
        local scale = math.min(rec.bar.size, rec.bar.height or rec.bar.size) / NATIVE_CAST_BUTTON_SIZE
        if not M.context:UnprotectedProperty(frame, "GetScale", "SetScale", scale) then
            if NS.IsCombatLocked() then
                rec.qualityPending = true
                AB.qualityPending = true
            end
            return
        end
        rec.qualityFrame, rec.qualitySize = frame, rec.bar.size
    end
end

function AB.RestorePendingQuality()
    AB.qualityPending = nil
    for _, rec in ipairs(AB.owned) do
        if rec.qualityPending then
            rec.qualityPending = nil
            NativeQuality(rec.button)
        end
    end
end

local function StyleNative(rec)
    local button = rec.button
    if not rec.nativeArtHooks then
        if button.UpdateButtonArt then hooksecurefunc(button, "UpdateButtonArt", NativeArt) end
        if button.UpdateProfessionQuality then hooksecurefunc(button, "UpdateProfessionQuality", NativeQuality) end
        rec.nativeArtHooks = true
    end
    rec.qualityFrame = nil
    if button.ProfessionQualityOverlayFrame then NativeQuality(button) end
end

function AB.StyleButton(rec)
    local button, bar = rec.button, rec.bar
    local size = bar.size or M.config[bar.key.Size]
    local shortSide = math.min(size, bar.height or size)
    local masqued = rec.masqued == true
    rec.roundLook = not masqued and M.config[bar.key.RoundButtons] and RoundLook() or nil
    local look = rec.roundLook or AB.style
    local border = masqued and 0 or look.border
    local fontScale = rec.owned and 0 or 2
    if not masqued then
        StyleIcon(rec, border)
        StyleInteractions(rec, size, border)
    end
    StyleTexts(rec, size, border, fontScale)
    StyleCooldowns(rec, shortSide, fontScale, border)
    StyleAnimations(rec, shortSide)
    if rec.native then StyleNative(rec) end
    if M.config.pressRipple or rec.pressRipple then StyleRipple(rec, look) end
    if AB.style.mediaBorder or rec.mediaBorderFrame then AB.StyleMediaBorder(rec) end
    -- The skin's layers are textures of the button around its icon, under
    -- the cooldown swipe and texts; drawn here only (out of combat, like the
    -- whole style pass), never by a paint or an event.
    local skin = look.skin
    if masqued then
        if rec.quality then
            AB.SizeQuality(rec, size)
            AB.PlaceQuality(rec)
        end
        rec.styleGen, rec.barStyleGen = AB.styleGen, bar.styleGen
        AB.RecolorGlow(rec)
        return
    end
    if skin or rec.skinned then rec.skinned = NS.HostBridge.PaintIconSkin(button, skin, size, bar.height or size) or nil end
    AB.StyleDecoration(rec, size)
    if rec.owned and button.Border then
        button.Border:ClearAllPoints()
        button.Border:SetAllPoints(button)
    end
    local alert = button.SpellActivationAlert
    if rec.owned and CanAccessFrame(alert) then alert:SetSize(size * 1.4, (bar.height or size) * 1.4) end
    if rec.native then AB.SetNativeAlertAlpha(button, M.config.procGlow == PROC_BLIZZARD and 1 or 0) end
    -- A showing pixel glow takes the new interaction color.
    AB.RecolorGlow(rec)
    rec.styleGen, rec.barStyleGen = AB.styleGen, bar.styleGen
end

-- Press state for native and routed keys; also drives the "Border" pressed
-- style. WoW manages the button state for physical mouse presses.
-- The cooldown manager publishes its press export only while it shows
-- presses; the spell is a spell action's or a macro's that shows one.
local function NotifyPress(rec)
    local group = rec.pressRipple
    if group and not rec.decorPushed then
        group:Stop()
        if rec.rippleArt then rec.rippleArt:Show() end
        group:Play()
    end
    local pressed = S.CooldownManagerActionPressed
    if not pressed then return end
    local spellID = rec.virtual and AB.Painter.ButtonSpell(rec) or rec.slot and AB.Painter.ActionSpell(rec.slot)
    if spellID then pressed(spellID) end
end

function AB.SetPushed(rec, down)
    if down then NotifyPress(rec) end
    rec.decorPushed = down == true
    AB.UpdateDecorState(rec)
    if rec.owned then rec.button:SetButtonState(down and "PUSHED" or "NORMAL") end
    if rec.pressBorder then ShowEdges(rec.pressEdges, down) end
end

-- WoW owns the pressed state during a physical mouse click. Forcing it back
-- to NORMAL in OnMouseUp can cancel the release click before OnClick fires.
-- Only the suite's custom border needs a mouse hook; keyboard presses still
-- use SetPushed above because they do not generate mouse events.
local function MouseDown(button)
    local rec = AB.records[button]
    if rec and M.active then
        NotifyPress(rec)
        rec.decorPushed = true
        AB.UpdateDecorState(rec)
        if rec.pressBorder then ShowEdges(rec.pressEdges, true) end
    end
end
local function MouseUp(button)
    local rec = AB.records[button]
    if rec and M.active then
        rec.decorPushed = false
        AB.UpdateDecorState(rec)
        if rec.pressBorder then ShowEdges(rec.pressEdges, false) end
    end
end
-- Routed keys arrive as "Keybind" clicks, which do not change the button
-- state themselves.
local function PreClick(button, mouse, down)
    local rec = AB.records[button]
    if rec and M.active and mouse == "Keybind" then AB.SetPushed(rec, down) end
end
-- CheckButton toggles on both edges. A cast-state event may land in between.
local function RestoreChecked(button)
    local rec = AB.records[button]
    if rec and M.active then button:SetChecked(rec.decorChecked == true) end
end
function AB.HookPress(rec)
    if rec.pressHooked or not rec.owned then return end
    rec.pressHooked = true
    local button = rec.button
    button:HookScript("OnMouseDown", MouseDown)
    button:HookScript("OnMouseUp", MouseUp)
    button:HookScript("OnDragStart", MouseUp)
    if not rec.native then
        button:HookScript("PostClick", RestoreChecked)
        button:HookScript("PreClick", PreClick)
    end
end

-- Restyles the buttons whose look changed: every button after a global
-- style change (rebuild set), else only those of bars whose styleGen moved.
function AB.StyleStanceSlot(bar, slot, style)
    slot:SetColorTexture(style.sr, style.sg, style.sb, style.slotAlpha)
    local fill = M.config[bar.key.RoundButtons] and RoundLook().fill or style.fill
    local masks = bar.slotMasks
    local mask = masks and masks[slot]
    if fill then
        if not mask then
            mask = bar.header:CreateMaskTexture()
            mask:SetAllPoints(slot)
            bar.slotMasks = masks or {}
            bar.slotMasks[slot] = mask
        end
        mask:SetTexture(fill, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        if not mask.attached then slot:AddMaskTexture(mask) end
        mask.attached = true
    elseif mask and mask.attached then
        slot:RemoveMaskTexture(mask)
        mask.attached = nil
    end
end

local function StyleEmptySlots(bar, gen, barGen)
    if not bar.emptySlots or (bar.slotStyleGen == gen and bar.slotBarStyleGen == barGen) then return end
    local style = AB.style
    for _, slot in pairs(bar.emptySlots) do
        AB.StyleStanceSlot(bar, slot, style)
    end
    bar.slotStyleGen, bar.slotBarStyleGen = gen, barGen
end

function AB.StyleAll(rebuild)
    if rebuild or not AB.style then AB.BuildStyle() end
    local gen = AB.styleGen
    for index = 1, AB.BAR_COUNT do
        local bar = AB.bars[index]
        if bar then
            local barGen = bar.styleGen
            StyleEmptySlots(bar, gen, barGen)
            for i = 1, #bar.buttons do
                local rec = bar.buttons[i]
                if rec.styleGen ~= gen or rec.barStyleGen ~= barGen then AB.StyleButton(rec) end
                AB.HookPress(rec)
            end
        end
    end
end
