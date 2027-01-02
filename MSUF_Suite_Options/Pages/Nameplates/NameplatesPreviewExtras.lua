local _, P = ...
-- The parts of the true nameplate sample that the base painters
-- (NameplatesPreview.lua, NameplatesPreviewDecor.lua) leave out, drawn as the
-- game draws them (DECISIONS.md "Outline", "True preview"; geometry-design.md
-- new samples). Built on first use, repainted with the preview; nothing here
-- runs per frame.
--   Extras.Ring(editor, s, m, on)    the highlight ring: target / focus / aggro /
--                                    mouseover by the plate's state and priority
--   Extras.RingColor(ui, side, kind) the ring a kind draws on this plate (the same
--                                    test; NameplatesEditorLayers.Active uses it)
--   Extras.Border(s, size, color)    the plain border, under a ring when one shows
--   Extras.Hover(handle, on)         the mouse over the sample's health bar: the
--                                    wash, ring and pattern, no edit outline
--   Extras.BuildSoftTarget(s) / Extras.SoftTarget(editor, s)   the soft-target
--                                    icon with the game's cursor art
--   Extras.CastWarning(editor, s, m, style)   the cast-target warning outline
--                                    (MSUF_Suite/Core/NameplateCastWarning.lua)
--   Extras.Paint(editor, s, m, on)   class resource pips and the PvP marker (with
--                                    their Y-only handles), the threshold line's
--                                    X-only handle, the execute pulse, the custom
--                                    aura groups at their runtime layer (and the
--                                    size-only handle of a group's duration bar),
--                                    the Mouseover sample's wash
local Extras = {}
P.NameplatesPreviewExtras = Extras
local Style, X = P.Suite.NameplateStyle, P.Suite.NameplateExtensions
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local SOFT_ART = { Enemy = "Interface\\Cursor\\Attack", Friend = "Interface\\Cursor\\Speak",
    Interact = "Interface\\Cursor\\Interact" }
local PIPS, PIP_GAP, PIPS_FILLED = 5, 2, 3
local MARKER_ART = { enemy = "nameplates-icon-flag-horde", friendly = "nameplates-icon-flag-alliance" }

local State = P.NameplatesPreviewState
-- A setting of the plate type a sample draws as (m: the sample's metrics).
local Get = State.Value

local HEALTH_COLOR = {
    aggro = function(_, m) return Get(m, "enemyAggroFillEnabled") and Get(m, "enemyAggroFillColor") or nil end,
    base = function(_, m) return Get(m, "enemyBaseFillEnabled") and Get(m, "enemyBaseFillColor") or nil end,
    dots = function(_, m) return Get(m, "look") ~= 2 and P.NameplatesAuraDraft.Color(m.scope) or nil end,
    cast = function(editor, m)
        if not (m.showCast and m.styled and Get(m, "castHealthColors")) or State.Get(editor, "interrupted") then return end
        return Get(m, State.Get(editor, "uninterruptible") and "castHealthLocked" or "castHealthInterruptible")
    end,
}
-- The editor's Normal / Has aggro chips exercise the same independent overrides.
function Extras.AggroHealth(editor, s, m, hex)
    local enabled = s.prefix == "enemy" and not m.skinDisabled and not m.namesOnly
    local aggro = enabled and not editor.enemyPlayer and State.Get(editor, "aggro")
    if aggro and Get(m, "enemyAggroPulse") then
        if not s.healthPulse then
            local pulse = s.bar:CreateTexture(nil, "OVERLAY", nil, -1)
            pulse:SetAllPoints(s.progress)
            pulse:SetColorTexture(1, 1, 1, .45)
            pulse:SetBlendMode("ADD")
            s.healthPulse = pulse
        end
        local mask = s.border.slanted and s.border.fillMask or nil
        s.pulseMask = Style.ReplaceSlantedMask(s.healthPulse, s.pulseMask, mask)
        s.healthPulse:Show()
    elseif s.healthPulse then s.healthPulse:Hide() end
    -- The game stacks these colors (NameplateExtensions.lua HealthLayers); the topmost one is the bar's color here.
    local shown
    s.patternCovered = false
    if not enabled then return hex end
    for _, key in ipairs(X.ViewHealthOrder(m.view)) do
        if key == "pattern" then
            s.patternCovered = shown ~= nil
        elseif not shown and (key ~= "aggro" or aggro) then
            shown = HEALTH_COLOR[key](editor, m)
        end
    end
    return shown or hex
end
local function CoverPattern(s) if s.patternCovered then s.pattern:Hide() end end

------------------------------------------------------------------ rings
local function RingPlan(config, side)
    if config.look ~= 2 and config[side] then
        return Style.CompileHighlights(config, nil, Style.OutlineOff(config, side))
    end
end

function Extras.RingColor(ui, side, kind)
    if not (ui:LayerOn("health") and ui:LayerOn("highlightBorders")) then return nil end
    local plan = RingPlan(State.Bars(ui, State.Scope(ui)), side)
    return plan and plan[kind] or nil
end

-- The ring the game draws on this plate now (Selection.lua): only the rings
-- whose setting is on, by the plate's state; none on a plain plate.
function Extras.Ring(editor, s, m, mouseover)
    local plan = not m.skinDisabled and not m.namesOnly and editor:LayerOn("health") and editor:LayerOn("highlightBorders")
        and RingPlan(m.barSettings, s.prefix)
    local color, selected, width
    if plan then
        local Is = State.Get
        local aggro = s.prefix == "enemy" and Is(editor, "aggro")
        color, selected, width = Style.HighlightColor(plan, Is(editor, "target") and editor:LayerOn("targetBorder"),
            Is(editor, "focus") and editor:LayerOn("focusBorder"), aggro and editor:LayerOn("aggroBorder"),
            mouseover and editor:LayerOn("mouseoverBorder"))
    end
    s.customSelection = selected
    s.highlightColor, s.highlightSize = color, width
end

function Extras.Border(s, size, color)
    s.plainBorderSize, s.plainBorderColor = size, color
    Style.PaintBorder(s.border, s.bar, s.highlightColor and s.highlightSize or size, s.highlightColor or color)
end

------------------------------------------------------------------ mouseover
local hovers = setmetatable({}, { __mode = "k" })

function Extras.Build(sample)
    local bar = sample.bar
    hovers[bar] = sample
    local dim = bar:CreateTexture(nil, "OVERLAY")
    dim:SetAtlas("ui-hud-nameplates-deselected-overlay")
    dim:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 1)
    dim:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, -1)
    sample.deselectedOverlay = dim
end

-- The full-bar texture and glow work independently of the border, wash and fill pattern.
local function MouseEffects(sample, view, m)
    local resolved = view and Style.Decor.MouseTexturePath(view, P.Suite.ResolveTexture)
    local overlay = sample.mouseTexture
    if resolved then
        if not overlay then
            overlay = Style.Decor.CreateMouseTexture(sample.bar)
            sample.mouseTexture = overlay
        end
        sample.mouseTextureMask = Style.ReplaceSlantedMask(overlay, sample.mouseTextureMask, sample.hoverSlantTarget)
        local alpha = (view.mouseoverTextureAlpha or 35) / 100 * (m.opacity and m.opacity.health or 1)
        Style.Decor.PaintMouseTexture(overlay, resolved, view.mouseoverTextureColor or "ffffff", alpha)
    elseif overlay then overlay:Hide() end
    local glow = view and view.mouseoverGlow
    if glow or sample.mouseGlow then
        sample.mouseGlow = Style.Decor.MouseGlow(sample.mouseGlow, sample.bar, glow and view)
    end
end

local function Wash(sample, editor, on)
    local texture, m = sample.highlight, sample.metrics
    local view = on and State.View(m.scope)
    if view and view.look ~= 2 and view[sample.prefix] and editor:LayerOn("health") then
        MouseEffects(sample, view, m)
    elseif sample.mouseTexture or sample.mouseGlow then MouseEffects(sample, nil, m) end
    local show = view and view.look ~= 2 and view[sample.prefix] and view.mouseoverMarkerEnabled and editor:LayerOn("mouseoverMarker")
        and not (view.mouseoverExcludeTarget and State.Get(editor, "target"))
    if show or sample.hoverMarker then
        local marker = sample.hoverMarker
        if marker then marker._markerView = nil end
        sample.hoverMarker = Style.Decor.HoverMarker(marker, sample.bar, show and view)
    end
    if not (on and Get(m, "mouseoverHighlight") and Get(m, "look") ~= 2 and Get(m, sample.prefix)) then
        if texture then texture:Hide() end
        return
    end
    if not texture then
        texture = Style.CreateHighlight(sample.bar)
        sample.hoverSlantMask = Style.ReplaceSlantedMask(texture, nil, sample.hoverSlantTarget)
        sample.highlight = texture
    end
    Style.PaintHighlight(texture, Get(m, "mouseoverHighlightColor"), Get(m, "mouseoverHighlightAlpha"))
    texture:SetAlpha(m.opacity and m.opacity.health or 1)
    texture:Show()
end

function Extras.Mouseover(editor, s)
    local m = s.metrics
    local on = not m.skinDisabled and not m.namesOnly and State.Get(editor, "mouseover")
    Wash(s, editor, on)
    if not m.barSettings then return end
    if s.hoverPatternOrder and s.patternMouseover ~= on then
        P.NameplatesPreviewDecor.PaintPattern(editor, s, m, on, s.hoverPatternOrder)
        CoverPattern(s)
    end
    Extras.Ring(editor, s, m, on)
    Extras.Border(s, s.plainBorderSize or 0, s.plainBorderColor)
end

function Extras.Hover(handle, on)
    local sample, editor = hovers[handle], handle and handle.previewUI
    if not (sample and editor) then return false end
    editor.hoverHealth = on and true or nil
    Extras.Mouseover(editor, sample)
    return true
end

------------------------------------------------------------------ soft target, cast warning
function Extras.BuildSoftTarget(s)
    local icon = s.softTarget:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints(s.softTarget)
    s.softIcon = icon
end

-- Blizzard puts the unit's cursor icon on the plate (SetUnitCursorTexture):
-- the attack sword, the speech bubble or the interact gear.
function Extras.SoftTarget(editor, s)
    local kind = s.prefix == "enemy" and (editor.softInteract and "Interact" or "Enemy") or "Friend"
    if s.softKind == kind then return end
    s.softKind = kind
    s.softIcon:SetTexture(SOFT_ART[kind])
end

-- The sample's cast targets you (its cast target is your name), so the
-- warning edge shows while the Suite warning style is on.
local function CastMarkers(s, view, active, native)
    local warning = P.Suite.NameplateCastWarning
    local important, onYou
    if active then important, onYou = warning.MarkerStyles(view) end
    if important then
        s.importantMarker = warning.PlaceMarker(s.importantMarker, s.castProgress, important,
            view.enemyCastImportantMarkerColor, view.enemyCastImportantMarkerSize, view.enemyCastImportantMarkerPosition)
        s.importantMarker:Show()
    elseif s.importantMarker then
        s.importantMarker:Hide()
    end
    -- PTR2 PlayerIsSpellTarget has no Toggle capability. Show the native indicator for that client.
    if native and not s.nativeTargetMarker then
        local region = s.castProgress:CreateTexture(nil, "OVERLAY")
        region:SetAtlas("ui-hud-nameplates-targetedbyenemy")
        region:SetAllPoints(s.castProgress)
        s.nativeTargetMarker = region
    end
    if s.nativeTargetMarker then s.nativeTargetMarker:SetShown(not not native) end
    if onYou and not P.Suite.Client.SecretCaps then
        s.onYouMarker = warning.PlaceMarker(s.onYouMarker, s.castProgress, onYou,
            view.enemyCastOnYouMarkerColor, view.enemyCastOnYouMarkerSize, view.enemyCastOnYouMarkerPosition,
            important and view.enemyCastImportantMarkerPosition, view.enemyCastImportantMarkerSize)
        s.onYouMarker:Show()
    elseif s.onYouMarker then
        s.onYouMarker:Hide()
    end
end

local function CastShape(s, style, targeted, size)
    local bar, shape = s.castProgress, s.castShape
    if not (style and style.slanted) then
        if shape and shape.fill then
            shape.fill:RemoveMaskTexture(shape.mask)
            s.castBack:RemoveMaskTexture(shape.mask)
            shape.fill = nil
            Style.CastRims(bar, shape, 0)
        end
        return false
    end
    local material, fill = style.slantedDirection, bar:GetStatusBarTexture()
    if not shape then
        shape = { mask = Style.CreateShapeMask(bar, material), material = material }
        s.castShape = shape
    elseif shape.material ~= material then
        Style.SetShapeMaskMedia(shape.mask, material)
        shape.material = material
    end
    if shape.fill ~= fill then
        if shape.fill then shape.fill:RemoveMaskTexture(shape.mask) else s.castBack:AddMaskTexture(shape.mask) end
        fill:AddMaskTexture(shape.mask)
        shape.fill = fill
    end
    local count = targeted and P.Suite.NameplateCastWarning.Width(style) or size
    Style.CastRims(bar, shape, count, material)
    if count > 0 then Style.TintCastRims(shape, targeted and P.Suite.NameplateCastWarning.COLOR or style) end
    if s.castOutline then Style.PaintBorder(s.castOutline, bar, 0) end
    return true
end

function Extras.CastWarning(editor, s, m, style)
    -- Match EasyFeatures on the cast surface, independently of the warning edge.
    local showSeam = m.showCast and m.styled and m.view.castSeamLine == true or false
    if showSeam ~= (s.castSeamShown == true) then
        if not s.castSeam then
            local seam = s.castProgress:CreateTexture(nil, "OVERLAY")
            seam:SetPoint("TOPLEFT", s.castProgress, "TOPLEFT")
            seam:SetPoint("TOPRIGHT", s.castProgress, "TOPRIGHT")
            seam:SetHeight(1)
            seam:SetColorTexture(0, 0, 0, 1)
            s.castSeam = seam
        else
            s.castSeam:SetShown(showSeam)
        end
        s.castSeamShown = showSeam
    end
    local Warning = P.Suite.NameplateCastWarning
    local active = not m.skinDisabled and m.showCast == true and not State.Get(editor, "interrupted")
    local targeted, highlight
    if s.prefix == "enemy" and active then targeted, highlight = Warning.Enabled(m.view) end
    local native = highlight and (not targeted or P.Suite.Client.SecretCaps and not (style and style.outlineOff))
    if native then targeted = false end
    CastMarkers(s, m.view, active, native)
    local size = style and style.outlineSize or 0
    if style then Style.CastShape(style, m.view) end
    if CastShape(s, style, targeted, size) then return end
    if (size > 0 or targeted) and not s.castOutline then s.castOutline = P.NameplatesEditorTools.PixelBorder(s.castProgress) end
    local outline = s.castOutline
    if not outline then return end
    Warning.Paint(outline, s.castProgress, style, targeted, s.castProgress:GetEffectiveScale())
end

------------------------------------------------------------------ new samples
local function Placed(editor, s, m)
    return not (s.static or m.skinDisabled or m.npcWorldName) and Get(m, "look") ~= 2 and Get(m, s.prefix)
        and editor.sampleKind == s.prefix
end

local function BuildResource(editor, s)
    local row = PixelLayoutRegion(CreateFrame("Button", nil, s.cell))
    row.paintResource = P.Suite.HostBridge.ClassPowerSample()
    row.pips = {}
    for index = 1, row.paintResource and 0 or PIPS do
        local back = PixelLayoutRegion(row:CreateTexture(nil, "BACKGROUND"))
        back:SetColorTexture(.08, .08, .08, .9)
        row.pips[index] = { back = back, fill = PixelLayoutRegion(row:CreateTexture(nil, "ARTWORK")) }
    end
    editor:Bind(row, s.prefix .. ".classResource", P.Tr("Class resource"), nil, "targetClassResourceY", s.prefix .. "Markers")
    s.classResource = row
    return row
end

-- Your class resource on the target's plate (MSUF_Suite_Nameplates/TargetResource.lua):
-- ask the host for the active resource. Earlier hosts use a five-point sample.
function Extras.ClassResource(editor, s, m)
    local on = Placed(editor, s, m) and not m.namesOnly and Get(m, "targetClassResource") == true
        and editor:LayerOn("target") and editor:LayerOn("classResource") and State.Shown(editor, "target")
    local row = s.classResource
    if not on then
        if row and row.resourceSceneRoot then row.resourceSceneRoot:Deactivate() end
        if row then row:Hide() end
        return
    end
    row = row or BuildResource(editor, s)
    local width, height = Get(m, "targetClassResourceWidth") or 100, Get(m, "targetClassResourceHeight") or 5
    row:SetSize(width, height)
    row:ClearAllPoints()
    row:SetPoint("TOP", s.bar, "BOTTOM", 0, Get(m, "targetClassResourceY") or -6)
    if row.paintResource then
        row:SetShown(row.paintResource(row, width, height))
        return
    end
    local color = PowerBarColor and PowerBarColor.COMBO_POINTS or { r = 1, g = .8, b = 0 }
    local slot = (width - (PIPS - 1) * PIP_GAP) / PIPS
    for index, pip in ipairs(row.pips) do
        for _, texture in ipairs({ pip.back, pip.fill }) do
            texture:ClearAllPoints()
            texture:SetPoint("TOPLEFT", row, "TOPLEFT", (index - 1) * (slot + PIP_GAP), 0)
            texture:SetSize(slot, height)
        end
        pip.fill:SetColorTexture(color.r, color.g, color.b, 1)
        pip.fill:SetShown(index <= PIPS_FILLED)
    end
    row:Show()
end

-- UnitMarkers.Paint only draws markers on player plates: arena options on enemy,
-- group pointer on friendly, and each player scope's own objective flag.
local function MarkerOn(m)
    if m.namesOnly and not m.nameOnlyScope then return m.scope == "friendly" and Get(m, "nameplateGroupPointer") == true end
    if m.scope == "enemy" then
        return Get(m, "nameplateArenaNumbers") == true or Get(m, "nameplateArenaSpecs") == true
            or Get(m, "nameplateObjectives") == true
    end
    if m.scope == "friendly" then
        return Get(m, "nameplateGroupPointer") == true or Get(m, "nameplateObjectives") == true
    end
    return false
end

-- The PvP / group marker above the name (MSUF_Suite_Nameplates/UnitMarkers.lua):
-- whenever a feature that draws it is on.
function Extras.PvPMarker(editor, s, m)
    local on = Placed(editor, s, m) and editor:LayerOn("status") and MarkerOn(m)
    local group = m.scope == "friendly" and Get(m, "nameplateGroupPointer") == true
    if group and (editor.friendlyOutsider or not s.name:IsShown()) then on = false end
    local handle = s.pvpMarker
    if not on then
        if handle then handle:Hide() end
        return
    end
    if not handle then
        handle = PixelLayoutRegion(CreateFrame("Button", nil, s.cell))
        handle.icon = PixelLayoutRegion(handle:CreateTexture(nil, "ARTWORK"))
        handle.icon:SetAllPoints(handle)
        editor:Bind(handle, s.prefix .. ".pvpMarker", P.Tr("PvP and group marker"), "nameplateMarkerX", "nameplateMarkerY", s.prefix .. "Markers")
        s.pvpMarker = handle
    end
    if group then handle.icon:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\msuf_dropdown_chevron_down.tga")
    else handle.icon:SetAtlas(MARKER_ART[s.prefix] or MARKER_ART.enemy) end
    local size = Get(m, "nameplateMarkerSize") or 18
    handle:SetSize(size, size)
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOM", s.name, "TOP", Get(m, "nameplateMarkerX") or 0, Get(m, "nameplateMarkerY") or 4)
    handle:SetFrameLevel(s.bar:GetFrameLevel() + 3)
    handle:Show()
end

------------------------------------------------------------------ threshold, execute, aura layers
-- The threshold line moves on X only, in percent of the bar (critic A1):
-- one arrow press is 1%, a drag writes round((x - left) / width * 100).
local function BindThreshold(editor, s)
    local handle = PixelLayoutRegion(CreateFrame("Button", nil, s.cell))
    local function Width() return math.max(1, s.bar:GetWidth()) end
    editor:Bind(handle, "enemy.Threshold", P.Tr("Health threshold"), "enemyThresholdPercent", nil, "enemyMarkers", {
        noSnap = true,
        scale = function() return s.bar:GetEffectiveScale() * Width() / 100 end,
        follow = function(region, dx) P.NameplatesEditor.FollowHandle(region, dx * Width() / 100, 0) end,
    })
    s.thresholdHandle = handle
    return handle
end

function Extras.Threshold(editor, s)
    local line = s.decor and s.decor.threshold
    local shown = line ~= nil and line:IsShown() and not s.static and s.prefix == "enemy"
    local handle = s.thresholdHandle
    if shown and not handle then handle = BindThreshold(editor, s) end
    if not handle then return end
    if shown then
        handle:ClearAllPoints()
        handle:SetPoint("CENTER", line, "CENTER")
        handle:SetSize(8, math.max(8, s.bar:GetHeight() + 4))
        handle:SetFrameLevel(s.bar:GetFrameLevel() + 4)
    end
    handle:SetShown(shown)
end

-- The execute pulse (MSUF_Suite_Nameplates/ExtensionEffects.lua): a 2 px edge
-- that pulses below the execute health; the motion plan plays the pulse.
function Extras.Execute(editor, s, m)
    local on = s.prefix == "enemy" and not (m.skinDisabled or m.namesOnly) and Get(m, "look") ~= 2 and Get(m, "enemy")
        and Get(m, "executePulseEnabled") == true and s.state.health <= (Get(m, "executePulsePercent") or 20)
    local pulse = s.executePulse
    if on and not pulse then
        local gate = CreateFrame("Frame", nil, s.bar)
        gate:SetAllPoints(s.bar)
        local frame = CreateFrame("Frame", nil, gate)
        frame:SetAllPoints(gate)
        pulse = { gate = gate, border = P.NameplatesEditorTools.PixelBorder(frame), group = P.PreviewMotion.Pulse(frame) }
        s.executePulse = pulse
    end
    if not pulse then return end
    pulse.gate:SetShown(on == true)
    if not on then return end
    Style.PaintBorder(pulse.border, s.bar, 2, Get(m, "executePulseColor") or "ff3030")
    pulse.gate:SetAlpha((Get(m, "executePulseAlpha") or 60) / 100)
end

-- A custom aura group's duration bar (critic B9): a size-only handle on the
-- first icon's bar. Its grip changes the bar's height, never past the icon's
-- (the runtime draws min(icon height, bar height)); the bar's edge at the
-- icon's border stays. Only the editor's own sample has one.
local BAR_TOP, BAR_BOTTOM = { .5, 1 }, { .5, 0 }
local function DurationBar(editor, s, container, record, prefix, edit)
    local part = record.icons[1]
    local bar = edit and record.frame:IsShown() and part and part.frame:IsShown() and part.durationBar
    local handle = s.durationHandles and s.durationHandles[container.key]
    if not (bar and bar:IsShown()) then
        if handle then handle:Hide() end
        return
    end
    if not handle then
        handle = PixelLayoutRegion(CreateFrame("Button", nil, record.frame))
        handle:SetHitRectInsets(0, 0, -3, -3)
        editor:Bind(handle, s.prefix .. "." .. container.element .. "DurationBar", P.Tr("Duration bar"), nil, nil, prefix)
        s.durationHandles = s.durationHandles or {}
        s.durationHandles[container.key] = handle
    end
    handle._npGrow = Get(s.metrics, prefix .. "DurationBarPosition") == 2 and BAR_TOP or BAR_BOTTOM
    handle._npSizeLimit = part.frame:GetHeight()
    handle:ClearAllPoints()
    handle:SetAllPoints(bar)
    handle:SetFrameLevel(part.frame:GetFrameLevel() + 3)
    handle:Show()
end

-- Keep the handle around the visible grid. Its starting corner follows the
-- first icon, even when the last line contains fewer icons than the first.
local function PlaceNative(s, m, place, row, def, point, owner, relative, x, y)
    local model = P.Suite.NameplateAuraDisplay
    local key = model.Prefix(model.Scope(m.scope), def)
    local grid = m.styled and model.NativeLayout(m.view, key, def)
    row.nativeGrid = grid
    if grid then
        local left, down = grid.dx < 0, grid.dy < 0
        if grid.anchor then owner, relative, x, y = s.bar, grid.anchor, 0, 0 end
        point = (down and "TOP" or "BOTTOM") .. (left and "RIGHT" or "LEFT")
        local edge = 22 * row.iconScale
        x = x + (grid.x + (left and 1 or 0) - (def.key == "buff" and 1 or 0)) * edge
        y = y + (grid.y + (down and 1 or 0) - (def.key == "debuff" and 0 or .5)) * edge
        grid.corner = point
    end
    place(s, row, point, owner, relative, x, y, def.element)
end

function Extras.PlaceNativeRows(s, m, place, padding)
    local rows = P.Suite.NameplateAuraDisplay.NativeRows
    local second = s.control.icons[2]
    if second then
        second.edge:SetShown(not m.player)
        second.icon:SetShown(not m.player)
    end
    PlaceNative(s, m, place, s.auras, rows[2], "BOTTOMLEFT", s.bar, "TOPLEFT", m.classic and -3.5 * m.horizontal or 0,
        padding + (m.nameAnchor == 1 and 0 or m.nameSpacing + s.name:GetHeight()))
    PlaceNative(s, m, place, s.buffs, rows[1], "RIGHT", s.classificationBase, "LEFT", -5, 0)
    local badge = m.nativeLevel and m.levelMode == "badge" and s.level:IsShown()
    PlaceNative(s, m, place, s.control, rows[3], "LEFT", badge and s.level or s.bar, "RIGHT", badge and 5 or 5 + m.controlGap, 0)
end

local AURA_SAMPLE_IDS = { debuff = { 1714, 172, 589 }, buff = { 21562, 139 } }
local function FilterAuraRow(group, spells, excluded, reverse)
    if not excluded and not group.exclusions then return end
    group.exclusions = excluded
    local count, point = 0, reverse and "RIGHT" or "LEFT"
    for index, slot in ipairs(group.icons) do
        local show = not excluded or not excluded[spells[index]]
        slot.edge:SetShown(show)
        slot.icon:SetShown(show)
        if slot.stack then slot.stack:SetShown(show) end
        if show then
            slot.edge:ClearAllPoints()
            slot.edge:SetPoint(point, group, point, (reverse and -24 or 24) * count, 0)
            count = count + 1
        end
    end
    group:SetWidth(math.max(1, count * 24 - 2))
end

local function FilterAuras(sample)
    local state = sample.auraPreviewState
    local excluded = state and state.exclusions
    FilterAuraRow(sample.auras, AURA_SAMPLE_IDS.debuff, excluded and excluded.debuff)
    FilterAuraRow(sample.buffs, AURA_SAMPLE_IDS.buff, excluded and excluded.buff, true)
end

-- Custom auras and status items share their plate's layer origin.
local function AuraLayers(editor, s)
    local state, Auras = s.auraPreviewState, P.Suite.NameplateAuraDisplay
    local scope = state and Auras.Scope(s.prefix)
    if not scope then return end
    local base = s.cell:GetFrameLevel()
    local edit = not s.static and not editor.isGroupSample and editor.sampleKind == s.prefix
    for _, container in ipairs(Auras.Containers) do
        local record = state.containers[container.key]
        local prefix = Auras.Prefix(scope, container)
        if record and record.frame:IsShown() then
            local level = base + (tonumber(Get(s.metrics, prefix .. "Layer")) or 0)
            if record.frame:GetFrameLevel() ~= level then record.frame:SetFrameLevel(level) end
        end
        if record then DurationBar(editor, s, container, record, prefix, edit) end
    end
end

function Extras.Paint(editor, s, m, mouseover)
    FilterAuras(s)
    Extras.ClassResource(editor, s, m)
    Extras.PvPMarker(editor, s, m)
    Extras.Threshold(editor, s)
    Extras.Execute(editor, s, m)
    AuraLayers(editor, s)
    CoverPattern(s)
    Wash(s, editor, mouseover)
end

-- Like NamePlateHealthBarMixin, draw this overlay only on a modern, unselected bar.
function Extras.Dim(s, m)
    local overlay = s.deselectedOverlay
    local shown = not m.classic and not m.namesOnly and not s.state.target and not s.state.focus
    local alpha = shown and (m.styled and Style.Decor.DimAlpha(m.barSettings, m.scope) or 1)
    if alpha and alpha > 0 then
        overlay:SetAlpha(alpha)
        overlay:Show()
    else
        overlay:Hide()
    end
end

function Extras.HealthChange(s, enabled)
    if enabled then
        if not s.changeBar then
            local bar = CreateFrame("StatusBar", nil, s.bar)
            bar:EnableMouse(false)
            bar:SetHeight(2)
            bar:SetPoint("BOTTOMLEFT", s.bar, "BOTTOMLEFT")
            bar:SetPoint("BOTTOMRIGHT", s.bar, "BOTTOMRIGHT")
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            bar:SetStatusBarColor(.42, .78, 1, .84)
            bar:SetMinMaxValues(0, 100)
            s.changeBar = bar
        end
        local bar = s.changeBar
        bar.shapeMask = Style.ReplaceSlantedMask(bar:GetStatusBarTexture(), bar.shapeMask, s.border.paintSlantedRim and s.border.mask or nil)
        bar:SetAlpha(s.metrics.opacity and s.metrics.opacity.health or 1)
        bar:SetValue(s.state.health, Enum.StatusBarInterpolation.ExponentialEaseOut)
        bar:Show()
    elseif s.changeBar then s.changeBar:Hide() end
end
