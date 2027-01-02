local _, NS = ...
local Card, Safety = NS.ItemTooltipCard, NS.Safety
local Client = NS.SuiteCore().Client
local Vitals = {}
NS.TooltipVitals = Vitals

local FILL = "Interface\\Buttons\\WHITE8X8"
local NATIVE_FILL = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"
local UNIT = Enum.TooltipDataType.Unit
local UNIT_NAME = Enum.TooltipDataLineType.UnitName
local nativeViews, pendingCardBounds, depths = {}, {}, {}
local panelView
local active
local config = {}
local UnitHealthPercent = UnitHealthPercent
local scaleTo100 = CurveConstants.ScaleTo100
local nativeStyle = { fill = NATIVE_FILL, background = FILL, color = { 0, 1, 0, 1 },
    tint = { .03, .04, .05, .95 }, width = 100, height = 8, x = 0, y = 0 }

local function Readable(value)
    return Safety.Public(value) and type(value) == "table" and canaccesstable(value)
end

local function PublicUnit(unit)
    return Safety.Public(unit) and type(unit) == "string" and unit ~= ""
end

local function UnitFromData(tooltip, data)
    if not Readable(data) then return end
    -- SetUnit keeps its original C_TooltipInfo.GetUnit arguments for TooltipDataHandler rebuilds.
    local info = Safety.Read(tooltip, "GetPrimaryTooltipInfo")
    if Readable(info) then
        local getter, args, primary = info.getterName, info.getterArgs, info.tooltipData
        if Safety.Public(getter) and getter == "GetUnit" and Safety.Public(primary) and primary == data
            and Readable(args) and PublicUnit(args[1]) then
            return args[1]
        end
    end
    local lines = data.lines
    local first = Readable(lines) and lines[1]
    if Readable(first) and Safety.Public(first.type) and first.type == UNIT_NAME and PublicUnit(first.unitToken) then
        return first.unitToken
    end
    -- Use the documented GUID lookup without the native Lua wrapper, which
    -- branches on the same tooltip fields before checking for restricted data.
    local guid = data.guid
    if not PublicUnit(guid) then return end
    local unit = UnitTokenFromGUID(guid)
    if PublicUnit(unit) then return unit end
end

local function FillTexture(bar, path)
    bar:SetStatusBarTexture(path)
    local fill = bar:GetStatusBarTexture()
    if fill then
        if path == FILL then fill:SetColorTexture(1, 1, 1, 1) end
        fill:SetDrawLayer("ARTWORK")
    end
end

local function Bar(parent)
    local bar = Safety.CreateChildFrame("StatusBar", parent)
    FillTexture(bar, FILL)
    local bg = bar:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    bg:SetColorTexture(.03, .04, .05, .95)
    local text = bar:CreateFontString(nil, "OVERLAY", "GameTooltipTextSmall")
    text:SetPoint("LEFT", 2, 0)
    text:SetPoint("RIGHT", -2, 0)
    text:SetWordWrap(false)
    bar:Hide()
    return bar, text, bg
end

local function Place(view, shape)
    local config = view.trial or config
    local bar = shape.bar
    if not shape.shown then return end
    local fit = config.fit
    local anchor = fit and view.fitAnchor or view.parent
    local cardLeft, cardRight = view.cardLeft, view.cardRight
    if anchor ~= view.parent or not fit and view.native and config.mode == "native" then
        cardLeft, cardRight = 0, 0
    end
    local x, inset = fit and 0 or shape.x, fit and 0 or 2
    if not fit and view.width and view.width > 0 and shape.width ~= 100 then
        local width = view.width + cardRight - cardLeft
        if width > 4 then inset = (width - (width - 4) * shape.width / 100) / 2 end
    end
    local left = cardLeft + x + inset
    local right = cardRight + x - inset
    local y = shape.y - shape.offset
    if shape.anchor ~= anchor or shape.left ~= left or shape.right ~= right or shape.top ~= y then
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", left, y)
        bar:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", right, y)
        shape.anchor, shape.left, shape.right, shape.top = anchor, left, right, y
    end
    if shape.appliedHeight ~= shape.height then
        bar:SetHeight(shape.height)
        shape.appliedHeight = shape.height
    end
end

local function Resize(view, width, left, right, fitAnchor)
    local config = view.trial or config
    local resized = Safety.Public(width) and type(width) == "number" and width > 0 and width ~= view.width
    local shifted = left ~= nil and (view.cardLeft ~= left or view.cardRight ~= right or view.fitAnchor ~= fitAnchor)
    if not resized and not shifted then return end
    if resized then view.width = width end
    if shifted then view.cardLeft, view.cardRight, view.fitAnchor = left, right, fitAnchor end
    local scaled = resized and not config.fit
    if shifted or scaled and view.healthShape.width ~= 100 then Place(view, view.healthShape) end
    if shifted or scaled and view.powerShape.width ~= 100 then Place(view, view.powerShape) end
end

local function Create(parent, native)
    local health, healthText, healthBg = Bar(parent)
    local power, powerText, powerBg = Bar(parent)
    local view = { parent = parent, health = health, healthText = healthText, power = power, powerText = powerText,
        cardLeft = 0, cardRight = 0,
        healthShape = { bar = health, bg = healthBg, text = healthText, fill = FILL },
        powerShape = { bar = power, bg = powerBg, text = powerText, fill = FILL } }
    view.width = Safety.Read(parent, "GetWidth")
    if not native then
        parent:HookScript("OnSizeChanged", function(_, width) Resize(view, width) end)
    end
    return view
end

local function ApplyMaterial(shape, style, config)
    if shape.style == style and shape.material == config.barShape then return end
    shape.style, shape.material = style, config.barShape
    if shape.fill ~= style.fill then
        FillTexture(shape.bar, style.fill)
        shape.fill = style.fill
    end
    shape.bar:SetStatusBarColor(unpack(style.color))
    if style.background == FILL then shape.bg:SetColorTexture(1, 1, 1, 1)
    else shape.bg:SetTexture(style.background) end
    shape.bg:SetVertexColor(unpack(style.tint))
    -- A bar that never had a shape skips the painter while square.
    if shape.material or shape.shaped then
        shape.shaped = shape.material ~= nil
        NS.SuiteCore().ShapeArt.ShapeBar(shape.bar, shape.material, shape.bar:GetStatusBarTexture(), shape.bg)
    end
end

local function HideBar(shape)
    if not shape.shown then return end
    shape.shown = false
    shape.bar:Hide()
end

local function PaintBar(view, shape, style, offset, shown, showText, draft)
    if not shown then HideBar(shape) return 0 end
    shape.shown = true
    shape.bar:SetShown(true)
    shape.offset = offset
    shape.x = draft and draft.x or style.x
    shape.y = draft and draft.y or style.y
    shape.width = draft and draft.width or style.width
    shape.height = draft and draft.height or style.height
    ApplyMaterial(shape, style, view.trial or config)
    Place(view, shape)
    shape.text:SetShown(showText)
    return offset - shape.y + shape.height
end

local TEXT_OUTLINES = { false, "", "OUTLINE", "THICKOUTLINE" }
local function StyleBarText(view, bar, text, style, draft)
    if view.textStyle ~= style then
        if not view.nativeTextFont then
            view.nativeTextFont = { text:GetFont() }
            if text.GetShadowColor and text.GetShadowOffset then
                view.nativeTextColor, view.nativeTextOffset = { text:GetShadowColor() }, { text:GetShadowOffset() }
            end
        end
        local base, baseSize, flags = unpack(view.nativeTextFont)
        local size = style.size > 0 and math.max(6, style.size) or baseSize
        if base and size then
            NS.Suite.SetStyledFont(text, style.font or base, size, TEXT_OUTLINES[style.outline] or flags,
                style.rendering, style.shadow == 2, style.opacity, style.distance)
            if style.shadow == 1 and style.rendering ~= 3 and view.nativeTextColor and view.nativeTextColor[1] then
                text:SetShadowColor(unpack(view.nativeTextColor))
                text:SetShadowOffset(unpack(view.nativeTextOffset))
            end
        end
        text:SetTextColor(unpack(style.color))
        view.textStyle = style
    end
    local x, y = draft and draft.x or style.x, draft and draft.y or style.y
    if view.textX ~= x or view.textY ~= y then
        view.textX, view.textY = x, y
        text:ClearAllPoints()
        text:SetPoint("LEFT", bar, "LEFT", 2 + x, y)
        text:SetPoint("RIGHT", bar, "RIGHT", -2 + x, y)
    end
end

local function Paint(view, health, power, native, nativeHeight, draft, hideHealthText)
    local config = view.trial or config
    local style = native and nativeStyle or config.health
    local showHealthText = not native and not hideHealthText and config.healthText.mode ~= "off"
    local hpDepth = PaintBar(view, view.healthShape, style, 1, health, showHealthText,
        not native and draft and draft.unitHealth)
    if health and showHealthText then
        StyleBarText(view, view.health, view.healthText, config.healthText, draft and draft.unitHealthText)
    end
    local offset = health and (view.healthShape.height + 3) or nativeHeight and (nativeHeight + 3) or 1
    local powerDepth = PaintBar(view, view.powerShape, config.resource, offset, power, config.text,
        draft and draft.unitPower)
    if power and config.text then
        StyleBarText(view.powerShape, view.power, view.powerText, config.powerText, draft and draft.unitPowerText)
    end
    return math.max(hpDepth, powerDepth)
end

-- The live bars hang below their frame. A corner-held card lifts the frame by this much.
local function SetDepth(view, depth)
    depth = math.max(0, depth)
    if depths[view.parent] == depth then return end
    depths[view.parent] = depth
    Card.ReachChanged(view.parent)
end

function Vitals.Depth(frame) return depths[frame] or 0 end

-- The bar and FontString are the only consumers of restricted numbers.
local function SetValues(bar, text, value, maximum, showText)
    bar:SetMinMaxValues(0, maximum)
    bar:SetValue(value)
    if showText then text:SetFormattedText("%d / %d", value, maximum) end
end

local function HealthValues(view, value, maximum)
    local config = view.trial or config
    SetValues(view.health, view.healthText, value, maximum, config.healthText.mode == "value")
    if config.healthText.mode ~= "percent" then return end
    if Safety.Public(value) and Safety.Public(maximum) and type(value) == "number"
        and type(maximum) == "number" and maximum > 0 then
        view.healthText:SetFormattedText("%.0f%%", value / maximum * 100)
    else
        view.healthText:SetText("")
    end
end

local function ValidMaximum(value)
    if not Safety.Public(value) then return true end
    return type(value) == "number" and value > 0
end

local function NativeBar(tooltip)
    local bar = Safety.Field(tooltip, "StatusBar")
    if not Safety.Public(bar) then return end
    return bar or (tooltip == GameTooltip and GameTooltipStatusBar or nil)
end

local function NativeHeight(tooltip)
    local bar = NativeBar(tooltip)
    if Safety.Read(bar, "IsShown") == true then
        local alpha = Safety.Read(bar, "GetAlpha")
        if alpha == nil or alpha > 0 then return Safety.Read(bar, "GetHeight") or 8 end
    end
end

local function FadeNative(view, fade)
    local bar = NativeBar(view.parent)
    if view.faded and (not fade or view.faded ~= bar) then
        NS.Cosmetics.Restore(view.faded, view)
        view.faded = nil
    end
    if not fade then return true end
    if not bar then return true end
    if Safety.Read(bar, "GetAlpha") == 0 then return true end
    if not NS.Cosmetics.Fade(bar, view) then return false end
    view.faded = bar
    return true
end

local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }

local function UnitEvents(frame, events, unit)
    if unit then
        for i = 1, #events do frame:RegisterUnitEvent(events[i], unit) end
    else
        for i = 1, #events do frame:UnregisterEvent(events[i]) end
    end
end

local function SetWatch(view, unit)
    local health = unit and config.mode == "show" or nil
    local power = unit and config.power or nil
    local frame = view.event
    if health ~= view.watchHealth then
        if health then
            frame:RegisterEvent("PLAYER_REGEN_DISABLED")
            frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        else
            frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
            frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        end
    end
    -- RegisterUnitEvent replaces the unit filter on this event and frame.
    if health ~= view.watchHealth or health and unit ~= view.unit then
        UnitEvents(frame, HEALTH_EVENTS, health and unit)
    end
    if power ~= view.watchPower or power and unit ~= view.unit then
        UnitEvents(frame, POWER_EVENTS, power and unit)
    end
    view.unit, view.watchHealth, view.watchPower = unit, health, power
end

local function Stop(view)
    if not view then return end
    view.mirror, view.mirrorPending, view.mirrorDirty = nil, nil, nil
    view.mirrorPercent, view.mirrorText, view.mirrorValue = nil, nil, nil
    if view.faded then FadeNative(view, false) end
    if view.unit then SetWatch(view, nil) end
    view.pending, view.unitShown, view.healthOn, view.powerOn = nil, nil, nil, nil
    HideBar(view.healthShape)
    HideBar(view.powerShape)
    SetDepth(view, 0)
end

-- The native health bar uses a public 0-1 range. Show percentages when its
-- fill value is also public. Its secret values go straight to the status bar.
local function MirrorPercent(text, value, config)
    if config.healthText.mode ~= "percent" or not Safety.Public(value) or type(value) ~= "number" then return false end
    text:SetFormattedText("%.0f%%", value * 100)
    return true
end

local function PaintMirrorText(view, value, restyle)
    local show = view.mirrorPercent and MirrorPercent(view.healthText, value, config)
    if restyle or view.mirrorText ~= show then
        view.mirrorText = show
        SetDepth(view, Paint(view, true, false, false, nil, nil, not show))
    end
end

-- Blizzard still owns the unit identity and updates its display value.

local function WantsMirror(view)
    return config.mode == "show" and view.unitShown and not (view.unit or view.pending or view.mirror)
end

local function EndMirror(view)
    view.mirror, view.mirrorDirty, view.mirrorPending, view.mirrorValue = nil, nil, nil, nil
    HideBar(view.healthShape)
    FadeNative(view, false)
    SetDepth(view, 0)
end

local function StartMirror(view)
    local bar = view.healthSource
    if not WantsMirror(view) or Safety.Read(view.parent, "IsShown") ~= true
        or Safety.Read(bar, "IsShown") ~= true then return end
    local minimum, maximum = Safety.Call(bar, "GetMinMaxValues")
    local value = Safety.Call(bar, "GetValue")
    -- Native StatusBar getters do not re-tag restricted values as Quantity.
    if Client.requiresQuantityTag and (not Safety.Public(minimum) or not Safety.Public(maximum)
        or not Safety.Public(value)) then return end
    if (Safety.Public(minimum) and minimum == nil) or not ValidMaximum(maximum)
        or (Safety.Public(value) and value == nil) or not FadeNative(view, true) then return end
    view.mirror = true
    view.mirrorPercent = Safety.Public(minimum) and minimum == 0 and Safety.Public(maximum) and maximum == 1
    view.mirrorValue = Safety.Public(value) and value or nil
    view.health:SetMinMaxValues(minimum, maximum)
    view.health:SetValue(value)
    PaintMirrorText(view, value, true)
end

local function BindHealthSource(view)
    local bar = NativeBar(view.parent)
    if not Safety.HasMethod(bar, "HookScript") then return end
    view.healthSource = bar
    Safety.HookScript(bar, "OnShow", function() StartMirror(view) end)
    Safety.HookScript(bar, "OnHide", function()
        if not view.mirror then return end
        EndMirror(view)
    end)
    local Public = Safety.Public
    bar:HookScript("OnValueChanged", function(_, value)
        if Client.requiresQuantityTag then
            if not Public(value) then
                if view.mirror then EndMirror(view) end
                return
            end
            if not view.mirror then StartMirror(view) return end
        end
        if not view.mirror then return end
        if view.mirrorPending then
            view.mirrorDirty = true
        else
            local public = Public(value)
            if public and view.mirrorValue == value then return end
            view.mirrorValue = public and value or nil
            view.health:SetValue(value)
            if (view.mirrorPercent and public) or view.mirrorText then
                PaintMirrorText(view, value)
            end
        end
    end)
end

local function RequestMirror(view)
    if not WantsMirror(view) then return end
    if not view.healthSource then BindHealthSource(view) end
    StartMirror(view)
end

local function UpdateHealth(view, unit)
    local scaled = config.healthText.mode == "percent" and UnitHealthPercent
    local maximum = scaled and 100
    if not scaled then maximum = UnitHealthMax(unit) end
    if not ValidMaximum(maximum) then return false end
    if view.native and view.faded == nil and not FadeNative(view, true) then return false end
    if scaled then
        -- One display value feeds both sinks without stepping through Lua arithmetic.
        local percent = UnitHealthPercent(unit, true, scaleTo100)
        SetValues(view.health, view.healthText, percent, 100, false)
        view.healthText:SetFormattedText("%.0f%%", percent)
    else HealthValues(view, UnitHealth(unit), maximum) end
    return true
end

local function Update(view, event)
    local unit = view.unit
    if not unit then return end
    local health, power = config.mode == "show", config.power
    if health and (not event or event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH") then
        health = UpdateHealth(view, unit)
    elseif event then health = view.healthOn end
    if power and (not event or event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER") then
        local maximum = UnitPowerMax(unit)
        power = ValidMaximum(maximum)
        if power then SetValues(view.power, view.powerText, UnitPower(unit), maximum, config.text) end
    elseif event then power = view.powerOn end
    local hideNative = config.mode == "hide"
    if view.native and not health and (hideNative or view.faded) then FadeNative(view, hideNative) end
    if not event or health ~= view.healthOn or power ~= view.powerOn then
        view.healthOn, view.powerOn = health, power
        SetDepth(view, Paint(view, health, power, false, power and view.native and not health and NativeHeight(view.parent)))
    end
end

local function Watch(view, unit)
    if not PublicUnit(unit) or not (config.mode == "show" or config.power) then
        Stop(view)
        return
    end
    SetWatch(view, unit)
    Update(view)
end

local function Bind(parent, native)
    if not Safety.CanCreateRegions(parent) then return end
    local view = Create(parent, native)
    view.native = native
    view.event = CreateFrame("Frame")
    view.event:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
            event = "UNIT_HEALTH"
        end
        Update(view, event)
    end)
    if not native then
        parent:HookScript("OnHide", function() if view.unit then Stop(view) end end)
    end
    return view
end

function Vitals.NativeShown(tooltip)
    local view = nativeViews[tooltip]
    if not view or not active then return end
    local pending = view.pending
    view.pending = nil
    if pending then Watch(view, pending) end
    if config.mode == "hide" and view.unitShown then FadeNative(view, true) end
    RequestMirror(view)
end

function Vitals.NativeHidden(tooltip)
    Stop(nativeViews[tooltip])
end

function Vitals.NativeResized(tooltip, width, left, right, fitAnchor)
    local view = nativeViews[tooltip]
    if view then
        Resize(view, width, left, right, fitAnchor)
    elseif left ~= nil then
        -- First creation may be deferred in combat while the card is visible.
        local bounds = pendingCardBounds[tooltip] or {}
        bounds.left, bounds.right, bounds.fitAnchor = left, right, fitAnchor
        pendingCardBounds[tooltip] = bounds
    end
end

function Vitals.NativeCleared(tooltip)
    local view = nativeViews[tooltip]
    if view and view.mirror and Safety.Read(view.parent, "IsShown") == true then
        view.unitShown, view.mirrorPending = nil, true
        return true
    end
    Stop(view)
end

function Vitals.FinishNativeClear(tooltip)
    local view = nativeViews[tooltip]
    if view and view.mirrorPending then Stop(view) end
end

local function ResumeMirror(view)
    local restyle = view.healthShape.style ~= config.health
    if not view.mirrorDirty and not restyle then return end
    local value = Safety.Call(view.healthSource, "GetValue")
    if Client.requiresQuantityTag and not Safety.Public(value) then EndMirror(view) return end
    if Safety.Public(value) and value == nil then Stop(view) return end
    if view.mirrorDirty then
        view.mirrorDirty = nil
        view.mirrorValue = Safety.Public(value) and value or nil
        view.health:SetValue(value)
    end
    PaintMirrorText(view, value, restyle)
end

function Vitals.Native(tooltip, data)
    if not active or not Safety.Public(tooltip) then return end
    local view = nativeViews[tooltip]
    if not view or Safety.IsForbidden(tooltip) then return end
    local unit
    if config.mode == "show" or config.power then unit = UnitFromData(tooltip, data) end
    if view.mirror and (unit or config.mode ~= "show") or not unit and (view.unit or view.pending) then Stop(view) end
    view.unitShown, view.mirrorPending = true, nil
    if unit then
        if Safety.Read(tooltip, "IsShown") ~= true then view.pending = unit
        else Watch(view, unit) end
    end
    if config.mode == "hide" then FadeNative(view, true) end
    if view.mirror then ResumeMirror(view)
    else RequestMirror(view) end
end

local function ObservePanel(panel, unit)
    if not active then return end
    if panelView and panelView.parent ~= panel then
        Stop(panelView)
        panelView = nil
    end
    panelView = panelView or Bind(panel, false)
    if panelView then Watch(panelView, unit) end
end

local function ReadStyle(prefix, resolve)
    return { fill = resolve(Card.Setting(prefix .. "Texture"), FILL),
        background = resolve(Card.Setting(prefix .. "Background"), FILL),
        color = { Card.UnitBarColor(prefix .. "Color") }, tint = { Card.UnitBarColor(prefix .. "BackgroundColor") },
        height = Card.Setting(prefix .. "Height"), width = Card.Setting(prefix .. "Width"),
        x = Card.Setting(prefix .. "X"), y = Card.Setting(prefix .. "Y") }
end

local function ReadBarText(suite, prefix, mode)
    local key = Card.Setting(prefix .. "Font")
    return { mode = mode, font = suite and suite.ResolveFont and suite.ResolveFont(key),
        size = Card.Setting(prefix .. "Size"), color = { Card.UnitBarColor(prefix .. "Color") },
        outline = Card.Setting(prefix .. "Outline"), rendering = Card.Setting(prefix .. "Rendering"),
        shadow = Card.Setting(prefix .. "Shadow"), opacity = Card.Setting(prefix .. "ShadowOpacity"),
        distance = Card.Setting(prefix .. "ShadowDistance"),
        x = Card.Setting(prefix .. "X"), y = Card.Setting(prefix .. "Y") }
end

local function DefaultTexture(_, fallback) return fallback end

local function ReadConfig(suite, config, trial)
    local resolve = suite and suite.ResolveTexture or DefaultTexture
    local mode, power = Card.Setting("unitHealth"), Card.Setting("unitPower")
    config.mode, config.power, config.text = mode, power, Card.Setting("unitValueText")
    config.fit = Card.Setting("unitBarsFit")
    config.health = ReadStyle("unitHealth", resolve)
    config.resource = ReadStyle("unitPower", resolve)
    local format = Card.Setting("unitHealthTextFormat")
    if format == "" then format = config.text and "value" or "off" end
    config.healthText = ReadBarText(suite, "unitHealthText", format)
    config.powerText = power and config.text and ReadBarText(suite, "unitPowerText") or nil
    -- The bars' Shapes material (STYLE > Shapes, Tooltips), read once per refresh.
    local Shape = suite and suite.Shape
    local family = Shape and Shape.Family("tooltips", trial)
    config.barShape = Shape and suite.ShapeArt.BarMaterial(family,
        trial and Shape.Strength(family) or Shape.Size("tooltips"), Shape.Lean("tooltips"))
    return mode, power
end

local function BindNative(tooltip)
    if not tooltip or nativeViews[tooltip] then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(Vitals, Vitals.Refresh)
        return
    end
    local view = Bind(tooltip, true)
    if not view then return end
    nativeViews[tooltip] = view
    local bounds = pendingCardBounds[tooltip]
    if bounds then
        Resize(view, nil, bounds.left, bounds.right, bounds.fitAnchor)
        pendingCardBounds[tooltip] = nil
    end
end

function Vitals.Refresh()
    local suite = NS.SuiteCore()
    local mode, power = ReadConfig(suite, config)
    local wanted = NS.DB.enabled and (mode ~= "native" or power)
    local host = suite and suite.HostBridge
    if wanted then
        BindNative(GameTooltip)
        if host then BindNative(host.UnitFrameNativeTooltip()) end
    end
    local previouslyActive = active
    active = wanted == true
    Vitals.Enabled = active
    local watchPanel = active and (mode == "show" or power)
    if host then
        local ownsHealth = active and nativeViews[GameTooltip] ~= nil and mode ~= "native"
        if ownsHealth and not host.TooltipOwnsHealth and host.ReleaseLegacyTooltipHealth then
            host.ReleaseLegacyTooltipHealth()
        end
        host.TooltipOwnsHealth = ownsHealth
        if host.SetUnitFrameTooltipPanelObserver then
            host.SetUnitFrameTooltipPanelObserver(watchPanel and ObservePanel or nil)
        end
    end
    if not watchPanel then Stop(panelView)
    elseif panelView and panelView.unit then Watch(panelView, panelView.unit) end
    if not active then
        for tooltip in pairs(pendingCardBounds) do pendingCardBounds[tooltip] = nil end
    end
    for tooltip, view in pairs(nativeViews) do
        if not active then
            Stop(view)
        else
            if not previouslyActive then Resize(view, Safety.Read(tooltip, "GetWidth"), 0, 0) end
            local data = Safety.Read(tooltip, "GetPrimaryTooltipData")
            if view.unitShown or Readable(data) and Safety.Public(data.type) and data.type == UNIT then
                Vitals.Native(tooltip, data)
            else Stop(view) end
        end
    end
    return active
end

local function RefreshMedia()
    Vitals.Refresh()
    NS.Registry.NotifyListeners("tooltipMedia")
end

function Vitals.MediaRegistered(key)
    if not NS.DB or key == nil or key == "" then return end
    if key == Card.Setting("unitHealthTexture") or key == Card.Setting("unitHealthBackground")
        or key == Card.Setting("unitPowerTexture") or key == Card.Setting("unitPowerBackground") then
        NS.CombatGate.RunOrDefer(RefreshMedia, RefreshMedia)
    end
end

function Vitals.FontRegistered(key)
    if NS.DB and key and key ~= "" and (key == Card.Setting("unitHealthTextFont") or key == Card.Setting("unitPowerTextFont")) then
        NS.CombatGate.RunOrDefer(RefreshMedia, RefreshMedia)
    end
end

function Vitals.CreatePreview(parent)
    if not config.healthText then ReadConfig(NS.SuiteCore(), config) end
    return Create(parent)
end

function Vitals.PaintPreview(view, visible, panel, legacyHidden, healthLayer, powerLayer, previewSize, restricted, trial)
    view.trial = (NS.previewLayout or trial) and {} or nil
    if view.trial then ReadConfig(NS.SuiteCore(), view.trial, trial) end
    local config = view.trial or config
    local native = not panel and config.mode == "native" and not legacyHidden
    local hiddenUnit = not panel and restricted
    local mirrored = hiddenUnit and config.mode == "show"
    local health = visible and healthLayer and (native or config.mode == "show")
    local power = visible and powerLayer and config.power == true and not hiddenUnit
    local hideHealthText
    if health then
        if native or mirrored then
            SetValues(view.health, view.healthText, .7601, 1, false)
            hideHealthText = mirrored and not MirrorPercent(view.healthText, .7601, config)
        else HealthValues(view, 7601, 10000) end
    end
    if power then SetValues(view.power, view.powerText, 63, 100, config.text) end
    return Paint(view, health, power, native, nil, previewSize, hideHealthText)
end
