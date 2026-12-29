local _, NS = ...

local Geometry = {}
NS.GearGeometry = Geometry
local Safety = NS.Safety
local Public, Read = Safety.Public, Safety.Read

-- Reversible geometry -------------------------------------------------------------------
-- Source: upstream/live 8ea15b61, CharacterFrameMixin:UpdateSize and
-- PaperDollFrame.xml. Only the Character page grows; sidebar collapse stays native.

local function CanLayout(frame)
    return NS.Safety.CanCreateRegions(frame, not NS.IsCombatLocked())
end

local function Points(frame)
    local points = {}
    for index = 1, math.min(frame:GetNumPoints(), 4) do
        points[index] = { frame:GetPoint(index) }
    end
    return points
end

-- Geometry is stored with less precision than Lua numbers, so offsets, sizes
-- and scales read back after Set* differ slightly from the values set. Only
-- a larger difference means Blizzard (or another addon) changed the value.
local GEOMETRY_EPSILON = 0.01
local SCALE_EPSILON = 0.0001

local function Near(current, applied, epsilon)
    if type(current) == "number" and type(applied) == "number" then
        return NS.Safety.Public(current) and math.abs(current - applied) <= epsilon
    end
    return current == applied
end

local function ReadInsets(frame)
    local left, right, top, bottom = Safety.Call(frame, "GetHitRectInsets")
    if not Public(left) or not Public(right) or not Public(top) or not Public(bottom)
        or type(left) ~= "number" or type(right) ~= "number" or type(top) ~= "number" or type(bottom) ~= "number" then return end
    return left, right, top, bottom
end

local function SameInsets(expected, left, right, top, bottom)
    return expected and left ~= nil and Near(left, expected[1], GEOMETRY_EPSILON)
        and Near(right, expected[2], GEOMETRY_EPSILON) and Near(top, expected[3], GEOMETRY_EPSILON)
        and Near(bottom, expected[4], GEOMETRY_EPSILON)
end

local function SamePoints(frame, points)
    if not points or Read(frame, "GetNumPoints") ~= #points then return false end
    for index, point in ipairs(points) do
        local a, b, c, d, e = frame:GetPoint(index)
        if not Public(a) or not Public(b) or not Public(c) or not Public(d) or not Public(e)
            or a ~= point[1] or b ~= point[2] or c ~= point[3]
            or not Near(d, point[4], GEOMETRY_EPSILON) or not Near(e, point[5], GEOMETRY_EPSILON) then
            return false
        end
    end
    return true
end

local function RecordGeometry(v, frame)
    local record = v.geometry[frame]
    if not record then
        record = {}
        v.geometry[frame] = record
    end
    return record
end

-- Anchors frame at one point (plus an optional second), remembering the
-- native points the first time we move it.
local function Place(v, frame, point, parent, relative, x, y, second)
    if not CanLayout(frame) then return end
    local record = RecordGeometry(v, frame)
    if not SamePoints(frame, record.appliedPoints) then record.points = Points(frame) end
    local applied = record.appliedPoints
    if not applied then
        applied = { {} }
        record.appliedPoints = applied
    end
    local first = applied[1]
    first[1], first[2], first[3], first[4], first[5] = point, parent, relative, x, y
    applied[2] = second
    if not SamePoints(frame, applied) then
        frame:ClearAllPoints()
        for _, anchor in ipairs(applied) do frame:SetPoint(unpack(anchor, 1, 5)) end
    end
end

local function Size(v, frame, width, height)
    if not CanLayout(frame) then return end
    local record = RecordGeometry(v, frame)
    if width then
        local current = frame:GetWidth()
        if not Near(current, record.appliedWidth, GEOMETRY_EPSILON) then record.width = current end
        if not Near(current, width, GEOMETRY_EPSILON) then frame:SetWidth(width) end
        record.appliedWidth = width
    end
    if height then
        local current = frame:GetHeight()
        if not Near(current, record.appliedHeight, GEOMETRY_EPSILON) then record.height = current end
        if not Near(current, height, GEOMETRY_EPSILON) then frame:SetHeight(height) end
        record.appliedHeight = height
    end
end

local function Conceal(v, frame)
    if not CanLayout(frame) or not frame.IsShown then return end
    local record = RecordGeometry(v, frame)
    if record.shown == nil then record.shown = frame:IsShown() end
    if frame:IsShown() then frame:Hide() end
end

local function Scale(v, frame, value)
    if not CanLayout(frame) then return end
    local record = RecordGeometry(v, frame)
    local current = frame:GetScale()
    if not Near(current, record.appliedScale, SCALE_EPSILON) then record.scale = current end
    if not Near(current, value, SCALE_EPSILON) then frame:SetScale(value) end
    record.appliedScale = value
end

-- Blizzard's panel manager lays out the windows after the Character window from
-- its width. Its own pass, run from the skin's code, would run under the skin's
-- taint and, with Talents open, call PlayerSpellsFrame.SetMinimized there
-- (FramePositionDelegate:EvaluateAutoMinimize): the windows it placed after
-- this one move by the width the layout changed instead (Policy.ShiftFollowers).
local function RepositionPanels(v, oldWidth)
    local root = v.root
    NS.WindowControlPolicy.ShiftFollowers(root, (root:GetWidth() - oldWidth) * root:GetScale())
end

-- Puts back what the layout changed on one frame. Only values we still own
-- go back; a newer native change is kept.
local function RestoreFrame(frame, record)
    if not CanLayout(frame) then return false end
    local strata = record.strata and Read(frame, "GetFrameStrata") == record.appliedStrata and record.strata
    local level = record.level
    if level then
        local current, rootLevel = Read(frame, "GetFrameLevel"), Read(record.levelRoot, "GetFrameLevel")
        local drift = (rootLevel or record.levelBase) - record.levelBase
        if current ~= record.appliedLevel and current ~= record.appliedLevel + drift then level = nil
        elseif record.levelRelative then level = level + drift end
    end
    local insets = record.insets and SameInsets(record.appliedInsets, ReadInsets(frame)) and record.insets
    if SamePoints(frame, record.appliedPoints) then
        frame:ClearAllPoints()
        for _, point in ipairs(record.points) do frame:SetPoint(unpack(point, 1, 5)) end
    end
    if record.width and Near(frame:GetWidth(), record.appliedWidth, GEOMETRY_EPSILON) then
        frame:SetWidth(record.width)
    end
    if record.height and Near(frame:GetHeight(), record.appliedHeight, GEOMETRY_EPSILON) then
        frame:SetHeight(record.height)
    end
    if record.scale and Near(frame:GetScale(), record.appliedScale, SCALE_EPSILON) then
        frame:SetScale(record.scale)
    end
    if strata then frame:SetFrameStrata(strata) end
    if level then frame:SetFrameLevel(level) end
    if insets then frame:SetHitRectInsets(unpack(insets)) end
    if record.shown ~= nil and not frame:IsShown() then frame:SetShown(record.shown) end
    return true
end

Geometry.CanLayout, Geometry.Place, Geometry.Size = CanLayout, Place, Size
Geometry.Scale, Geometry.Conceal = Scale, Conceal
Geometry.Near, Geometry.Epsilon = Near, GEOMETRY_EPSILON
Geometry.RestoreFrame, Geometry.RepositionPanels = RestoreFrame, RepositionPanels

-- Suite art sits beneath these exact Blizzard controls. The layout owner
-- never changes their parent, visibility, scripts or protected actions.
local CharacterGeometry = {}
NS.SuiteCore().Skin.CharacterGeometry = CharacterGeometry
local layout
local RELEASE_KEY = "suite-character-geometry"
local GLASS_KEY = "suite-character-glass"

function Geometry.Owns(root)
    return layout and layout.root == root
end

local function Positive(value)
    return type(value) == "number" and value > 0 and value < math.huge
end

local function Coordinate(value)
    return type(value) == "number" and value > -math.huge and value < math.huge
end

local function Movable(frame)
    local count = Read(frame, "GetNumPoints")
    if not count or count > 4 or not Safety.HasMethod(frame, "GetPoint") or not Safety.HasMethod(frame, "ClearAllPoints")
        or not Safety.HasMethod(frame, "SetPoint") then return false end
    for index = 1, count do
        local a, b, c, d, e = frame:GetPoint(index)
        if not Public(a) or not Public(b) or not Public(c) or not Public(d) or not Public(e) then return false end
    end
    return true
end

local function NativeChild(root, frame)
    if not Public(frame) or not CanLayout(frame) or not Read(frame, "GetFrameStrata")
        or not Read(frame, "GetFrameLevel") or not Safety.HasMethod(frame, "SetFrameStrata")
        or not Safety.HasMethod(frame, "SetFrameLevel") then return false end
    for _ = 1, 8 do
        frame = Read(frame, "GetParent")
        if frame == root then return true end
        if not frame then break end
    end
    return false
end

local function ResolveScale(frame, size, rootScale)
    if not Positive(size) or not Safety.HasMethod(frame, "SetScale") then return end
    local width, scale = Read(frame, "GetWidth"), Read(frame, "GetScale")
    local effective = Read(frame, "GetEffectiveScale")
    if not Positive(width) or not Positive(scale) or not Positive(effective) then return end
    local ratio = size / width
    return ratio, scale * ratio * rootScale / effective
end

local function ResolveSlot(root, entry, rootScale)
    if type(entry.token) ~= "string" or not Coordinate(entry.x) or not Coordinate(entry.y) then return end
    local frame = _G["Character" .. entry.token]
    if not NativeChild(root, frame) or not Movable(frame) or not Safety.HasMethod(frame, "GetRegions") then return end
    local ratio, scale = ResolveScale(frame, entry.size, rootScale)
    if not ratio then return end
    local slot = { frame = frame, x = entry.x / ratio, y = -entry.y / ratio, scale = scale }
    local alternateX = entry.alternateX
    if alternateX ~= nil then
        if not Coordinate(alternateX) then return end
        if alternateX ~= entry.x then
            if not Safety.HasMethod(frame, "SetHitRectInsets") or not ReadInsets(frame) then return end
            local offset = (alternateX - entry.x) / ratio
            slot.hitInsets = { math.min(0, offset), -math.max(0, offset), 0, 0 }
        end
    end
    return slot
end

local function ResolveLayout(root, plan)
    if type(plan) ~= "table" or type(plan.slots) ~= "table" or type(plan.model) ~= "table" or type(plan.close) ~= "table"
        or type(plan.strata) ~= "string" or not Positive(plan.modelLevel)
        or not Positive(plan.slotLevel) or not Positive(plan.closeLevel) then return end
    local rect = plan.model
    if not Coordinate(rect.x) or not Coordinate(rect.y) or not Positive(rect.width) or not Positive(rect.height)
        or not Coordinate(plan.close.x) or not Coordinate(plan.close.y) then return end
    local rootScale = Read(root, "GetEffectiveScale")
    if not Positive(rootScale) then return end
    local model, close = CharacterModelScene, Safety.Field(root, "CloseButton")
    if not Public(close) then return end
    close = close or CharacterFrameCloseButton
    if not NativeChild(root, model) or not Movable(model) or not NativeChild(root, close) or not Movable(close) then return end
    local modelScale, closeEffective = Read(model, "GetEffectiveScale"), Read(close, "GetEffectiveScale")
    if not Positive(modelScale) or not Positive(closeEffective) then return end
    local controls = Safety.Field(model, "ControlFrame")
    if not Public(controls) then return end
    if controls and not NativeChild(root, controls) then return end
    local closeRatio, closeScale = closeEffective / rootScale
    if plan.close.size ~= nil then
        closeRatio, closeScale = ResolveScale(close, plan.close.size, rootScale)
        if not closeRatio then return end
    end
    local slots = {}
    for _, entry in ipairs(plan.slots) do
        local slot = ResolveSlot(root, entry, rootScale)
        if slot then slots[#slots + 1] = slot elseif not entry.optional then return end
    end
    return model, close, modelScale / rootScale, closeRatio, closeScale, slots, controls
end

local function Layer(v, frame, strata, level)
    local record = RecordGeometry(v, frame)
    local currentStrata = Read(frame, "GetFrameStrata")
    if not currentStrata then return end
    if currentStrata ~= record.appliedStrata then record.strata = currentStrata end
    if currentStrata ~= strata then frame:SetFrameStrata(strata) end
    record.appliedStrata = strata
    if not level then return end
    local currentLevel = Read(frame, "GetFrameLevel")
    if not currentLevel then return end
    local base = v.levelBase
    local prior = record.appliedLevel and record.appliedLevel + base - record.levelBase
    if currentLevel ~= record.appliedLevel and currentLevel ~= prior then
        record.level = currentLevel
        record.levelRelative = Read(frame, "HasFixedFrameLevel") ~= true
    elseif record.levelRelative then
        record.level = record.level + base - record.levelBase
    end
    level = base + level
    if currentLevel ~= level then frame:SetFrameLevel(level) end
    record.appliedLevel = level
    record.levelRoot, record.levelBase = v.root, base
end

local function FadeTextures(owner, ...)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if Safety.CanAccessFrame(region) and Read(region, "GetObjectType") == "Texture" and Read(region, "GetAlpha") ~= 0 then
            NS.Cosmetics.Fade(region, owner)
        end
    end
end

-- Blizzard puts the portrait and its metal NineSlice on the OVERLAY layer
-- of dedicated art hosts. A repaint can reset texture alpha while the
-- general window skin still owns it. Suppress drawing independently.
local function SuppressArtLayer(frame, owner)
    if not Public(frame) or not Safety.CanDecorate(frame, true) or not Safety.HasMethod(frame, "SetDrawLayerEnabled") then return false end
    local enabled = Read(frame, "IsDrawLayerEnabled", "OVERLAY")
    if type(enabled) ~= "boolean" then return false end
    if enabled then
        owner[frame] = "layer"
        frame:SetDrawLayerEnabled("OVERLAY", false)
    end
    return true
end

local function HideArtTexture(region, owner)
    if Public(region) and Safety.CanDecorate(region, true) and Read(region, "IsShown") == true and Safety.HasMethod(region, "SetShown") then
        owner[region] = "texture"
        region:SetShown(false)
    end
end

local function RestoreCharacterArt(owner)
    for region, kind in pairs(owner) do
        if Safety.CanDecorate(region, true) then
            if kind == "layer" and Read(region, "IsDrawLayerEnabled", "OVERLAY") == false then
                region:SetDrawLayerEnabled("OVERLAY", true)
            elseif kind == "texture" and Read(region, "IsShown") == false then
                region:SetShown(true)
            end
            owner[region] = nil
        end
    end
    NS.Cosmetics.RestoreOwner(owner)
end

local function PaintCharacterChrome(view)
    local owner, root = view.chromeOwner, view.root
    if not owner then return end
    if not view.presentation then
        RestoreCharacterArt(owner)
        return
    end
    local slice = Safety.Field(root, "NineSlice")
    if Public(slice) and not Safety.IsForbidden(slice) and not SuppressArtLayer(slice, owner) then
        NS.Cosmetics.VisitNineSlice(slice, HideArtTexture, owner)
    end
    local container = Safety.Field(root, "PortraitContainer")
    if Public(container) and not Safety.IsForbidden(container) and not SuppressArtLayer(container, owner) then
        HideArtTexture(Read(root, "GetPortrait") or Safety.Field(container, "portrait"), owner)
    end
    local glow = Safety.Field(root, "FrameGlow")
    if Public(glow) and Safety.CanDecorate(glow, true) and Read(glow, "GetAlpha") ~= 0 then NS.Cosmetics.Fade(glow, owner) end
end

-- The original button covers the union of the two authored icon positions.
-- Owned blockers in the Suite view expose only the active part of that span.
local function ApplyHitInsets(v, frame, insets)
    local record = v.geometry[frame]
    if not insets and not record.insets then return end
    local left, right, top, bottom = ReadInsets(frame)
    if left == nil then return end
    local ownsInsets = SameInsets(record.appliedInsets, left, right, top, bottom)
    if insets then
        if not ownsInsets then record.insets = { left, right, top, bottom } end
        if not SameInsets(insets, left, right, top, bottom) then frame:SetHitRectInsets(unpack(insets)) end
    else
        if ownsInsets then frame:SetHitRectInsets(unpack(record.insets)) end
        record.insets = nil
    end
    record.appliedInsets = insets
end

local function ApplySlot(v, slot, plan)
    local frame = slot.frame
    Scale(v, frame, slot.scale)
    Place(v, frame, "TOPLEFT", v.root, "TOPLEFT", slot.x, slot.y)
    Layer(v, frame, plan.strata, plan.slotLevel)
    ApplyHitInsets(v, frame, slot.hitInsets)
    FadeTextures(v, frame:GetRegions())
    local border = Safety.Field(frame, "BorderFrame")
    if Safety.CanAccessFrame(border) then FadeTextures(v, Safety.Call(border, "GetRegions")) end
end

-- Blizzard sets the overlay's alpha on every native PaperDoll show and shows it
-- again after Retail's pet page. The window skin may already fade it: borrow
-- its claim then, and give back only ours.
local function ConcealOverlay(v, region)
    if not Public(region) or not region then return end
    local owner = NS.Cosmetics.GetOwner(region) or v
    if NS.Cosmetics.FadeDecoration(region, owner, v) then v.overlays[region] = owner end
end

local function ReleaseOverlays(v)
    for region, owner in pairs(v.overlays) do
        NS.Cosmetics.ReleaseDecoration(region, owner, v)
        v.overlays[region] = nil
    end
end

local function ApplyModel(v, model, plan, ratio, controls)
    local rect, root = plan.model, v.root
    -- Two corners size the Forever scene without changing its implicit
    -- native dimensions. Retail's fixed size also stays in the native object.
    local bottom = { "BOTTOMRIGHT", root, "TOPLEFT", (rect.x + rect.width) / ratio, -(rect.y + rect.height) / ratio }
    Place(v, model, "TOPLEFT", root, "TOPLEFT", rect.x / ratio, -rect.y / ratio, bottom)
    Layer(v, model, plan.strata, plan.modelLevel)
    -- Keep the stock toolbar behind Suite art even when raising the scene shifts its children.
    if controls then Layer(v, controls, "LOW") end
    FadeTextures(v, Safety.Field(model, "BackgroundTopLeft"), Safety.Field(model, "BackgroundTopRight"),
        Safety.Field(model, "BackgroundBotLeft"), Safety.Field(model, "BackgroundBotRight"),
        CharacterModelFrameBackgroundTopLeft, CharacterModelFrameBackgroundTopRight,
        CharacterModelFrameBackgroundBotLeft, CharacterModelFrameBackgroundBotRight,
        PaperDollInnerBorderTopLeft, PaperDollInnerBorderTopRight, PaperDollInnerBorderBottomLeft,
        PaperDollInnerBorderBottomRight, PaperDollInnerBorderLeft, PaperDollInnerBorderRight,
        PaperDollInnerBorderTop, PaperDollInnerBorderBottom, PaperDollInnerBorderBottom2)
    -- parentKey on Forever, global on Retail.
    local globalOverlay = CharacterModelFrameBackgroundOverlay
    ConcealOverlay(v, Safety.Field(model, "BackgroundOverlay"))
    if globalOverlay then ConcealOverlay(v, globalOverlay) end
end

local CoverOpening
local flyoutHooked

local function RaiseFlyout()
    local v = layout
    if not v or v.releasing or NS.IsCombatLocked() then return end
    local flyout = Safety.Field(_G, "EquipmentFlyoutFrame")
    if not flyout or not CanLayout(flyout) or not Read(flyout, "GetFrameStrata")
        or not Read(flyout, "GetFrameLevel") then return end
    Layer(v, flyout, v.plan.strata, v.plan.closeLevel + 20)
end

function CharacterGeometry.Apply(root, plan)
    if NS.IsCombatLocked() or root ~= CharacterFrame or not CanLayout(root) then return false end
    if layout and (layout.root ~= root or layout.releasing) then return false end
    if layout and layout.applying then return true end
    local basic = NS.CharacterDetails.views[root]
    if basic and basic.geometry and next(basic.geometry) then return false end
    local base = Read(root, "GetFrameLevel")
    if type(base) ~= "number" then return false end
    local model, close, modelRatio, closeRatio, closeScale, slots, controls = ResolveLayout(root, plan)
    if not model then return false end
    NS.CombatGate.Cancel(RELEASE_KEY)
    local v = layout or { root = root, geometry = {}, overlays = {} }
    layout, v.applying, v.plan, v.levelBase = v, true, plan, base
    v.model, v.controls, v.slots = model, controls, slots
    plan.rootLevel = base
    ApplyModel(v, model, plan, modelRatio, controls)
    for _, slot in ipairs(slots) do ApplySlot(v, slot, plan) end
    if closeScale then Scale(v, close, closeScale) end
    Place(v, close, "TOPLEFT", root, "TOPLEFT", plan.close.x / closeRatio, -plan.close.y / closeRatio)
    Layer(v, close, plan.strata, plan.closeLevel)
    local flyout = Safety.Field(_G, "EquipmentFlyoutFrame")
    if flyout and CanLayout(flyout) and Read(flyout, "GetFrameStrata") and Read(flyout, "GetFrameLevel") then
        Layer(v, flyout, plan.strata, plan.closeLevel + 20)
        if not flyoutHooked then
            flyoutHooked = true
            Safety.HookScript(flyout, "OnShow", RaiseFlyout)
        end
    end
    if v.presentation then PaintCharacterChrome(v) end
    v.applying = nil
    NS.ContentMotion.SetOpeningCover(root, CoverOpening)
    return true
end

-- Keep the native panel, equipment hit targets and flyout scripts in place.
-- Camelot parents the model to PaperDollFrame and its equipment flyout there
-- on open. Preserve both renderers and the cooldown and text layers of the
-- original equipment slots under the Suite view.
local function SetGlassAlpha(record, frame, ignore)
    if Read(frame, "IsIgnoringParentAlpha") ~= ignore then
        frame:SetIgnoreParentAlpha(ignore)
    end
    record.applied = ignore
end

-- The stats host's OnShow and UpdateSize can run before the root OnShow.
-- Arm only after a real Glass close. If no cover follows, the queued pass
-- reconciles the live pool once, even when the opening animation is disabled.
local function ResumeStats(v)
    local resume, target = v.resumeStats, v.statsTarget
    v.resumeStats, v.statsTarget = nil, nil
    if resume and Read(v.root, "IsVisible") == true then Safety.Dispatch(resume, target) end
end

local function CheckOpening()
    if layout and not layout.glass and layout.resumeStats then
        layout.expectCover = nil
        ResumeStats(layout)
    end
end

function Geometry.DeferStats(callback, target, rowsOnly)
    local v = layout
    if not v or v.releasing then return false end
    if not v.glass and (not v.expectCover or NS.IsCombatLocked() or NS.Client.IsGamepadUI()
        or not NS.Surface.UsesGlassCompositing("windows")) then return false end
    -- A full pane pass includes its rows. Keep it over a host-only refresh.
    if not rowsOnly or not v.resumeStats then v.resumeStats, v.statsTarget = callback, target end
    if not v.glass then NS.Registry.QueueJob(CheckOpening) end
    return true
end

local function ClearGlass(v)
    local glass = v.glass
    v.expectCover = nil
    if not glass then return ResumeStats(v) end
    v.glass = nil
    for frame, record in pairs(glass.alpha) do
        if Safety.HasMethod(frame, "SetIgnoreParentAlpha")
            and Read(frame, "IsIgnoringParentAlpha") == record.applied then
            frame:SetIgnoreParentAlpha(record.original)
        end
    end
    if not Safety.IsForbidden(v.root) then NS.Cosmetics.Restore(v.root, glass) end
    if glass.controls and not Safety.IsForbidden(glass.controls) then NS.Cosmetics.Restore(glass.controls, glass) end
    if v.coverSurface and not v.releasing and Read(v.root, "IsVisible") == false then
        v.resumeStats, v.statsTarget = nil, nil
        v.expectCover = true
    else
        ResumeStats(v)
    end
end

local function CaptureGlassAlpha(glass, frame)
    local original = Read(frame, "IsIgnoringParentAlpha")
    if type(original) ~= "boolean" or not CanLayout(frame) or not Safety.HasMethod(frame, "SetIgnoreParentAlpha") then return false end
    glass.alpha[frame] = { original = original, applied = original }
    return true
end

local glassHookRoot
local function StopNativeFade(root)
    -- The Suite view owns its own opening animation. End only the current
    -- window transform before hiding the native root beneath it.
    local motion = NS.ContentMotion
    local record = motion.records[root]
    if record and motion.active[record] then motion.StopOwner(record.owner, root) end
end

local function NativeGlassAlphaChanged(root, alpha)
    local glass = layout and layout.root == root and layout.glass
    if not glass or glass.writing or not glass.refresh or not Public(alpha) then return end
    if NS.Cosmetics.GetOwner(root) ~= glass then return end
    NS.Cosmetics.CaptureNativeAlpha(root, glass)
    if alpha ~= 0 then glass.refresh() end
end

local function HookGlassAlpha(v, refresh)
    if refresh and glassHookRoot ~= v.root then
        hooksecurefunc(v.root, "SetAlpha", NativeGlassAlphaChanged)
        glassHookRoot = v.root
    end
end

local function StartGlass(v, surface, refresh)
    if not CanLayout(v.root) or Read(surface, "GetParent") ~= v.root then return end
    local flyout = Safety.Field(_G, "EquipmentFlyoutFrame")
    local glass = { alpha = {}, surface = surface, model = v.model, slots = v.slots, refresh = refresh }
    if not CaptureGlassAlpha(glass, surface) or not CaptureGlassAlpha(glass, v.model) then return end
    if flyout and not CaptureGlassAlpha(glass, flyout) then return end
    for _, slot in ipairs(glass.slots) do
        if not CaptureGlassAlpha(glass, slot.frame) then return end
    end
    StopNativeFade(v.root)
    if not NS.Cosmetics.Fade(v.root, glass) then return end
    if CanLayout(v.controls) and NS.Cosmetics.Fade(v.controls, glass) then glass.controls = v.controls end
    SetGlassAlpha(glass.alpha[surface], surface, true)
    if flyout then SetGlassAlpha(glass.alpha[flyout], flyout, true) end
    v.glass, v.expectCover = glass, nil
    HookGlassAlpha(v, refresh)
end

local function GlassRootHidden(root, glass, alpha)
    if alpha == 0 then return true end
    if not alpha or not CanLayout(root) or NS.Cosmetics.GetOwner(root) ~= glass then return false end
    glass.writing = true
    StopNativeFade(root)
    NS.Cosmetics.Fade(root, glass)
    glass.writing = nil
    return Read(root, "GetAlpha") == 0
end

-- The Suite opens its Character view on the next Timers tick after the native
-- window shows. Under Glass that view hides the native root anyway, so the
-- opening frame hides it already (ContentMotion.SetOpeningCover) instead of
-- fading the whole CharacterFrame tree, and SetGlass adopts this early glass.
-- An open the Suite does not take over gets the native window back two frames
-- later. The cover never starts in combat, under the Gamepad UI,
-- outside Glass or before the view has shown Glass once (coverSurface).
local function SettleCover(glass, tick)
    local v = layout
    if not v or v.glass ~= glass or not glass.early then return end
    if glass.settleHops > 1 then
        glass.settleHops = glass.settleHops - 1
        C_Timer.After(0, tick)
    elseif NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(GLASS_KEY, tick)
    else
        ClearGlass(v)
    end
end

CoverOpening = function(root)
    local v = layout
    if not v or v.root ~= root or v.glass or not v.coverSurface or NS.IsCombatLocked()
        or NS.Client.IsGamepadUI() or not NS.Surface.UsesGlassCompositing("windows") then return false end
    -- No refresh: model and slots follow the root (alpha 0) until SetGlass.
    StartGlass(v, v.coverSurface)
    local glass = v.glass
    if not glass then return false end
    glass.early, glass.settleHops = true, 2
    -- A timer from a closed view must never settle the next opening's cover.
    local function Tick() SettleCover(glass, Tick) end
    C_Timer.After(0, Tick)
    return Read(root, "GetAlpha") == 0
end

local function AdoptGlass(v, glass, surface, refresh)
    if not glass or not glass.early or glass.surface ~= surface then return end
    glass.early, glass.refresh = nil, refresh
    HookGlassAlpha(v, refresh)
end

function CharacterGeometry.SetGlass(root, surface, enabled, modelVisible, gearVisible, refresh)
    local v = layout
    if not v or v.root ~= root then return false end
    local glass = v.glass
    if not enabled then
        local visible = Read(surface, "IsVisible")
        -- RefreshAppearance runs between the native OnShow and our surface's
        -- OnShow. Keep the early cover and its original deadline across that gap.
        if visible == false and glass and glass.early and glass.surface == surface
            and Read(root, "IsVisible") == true and not NS.IsCombatLocked() then return false end
        if visible == true then v.coverSurface = nil end
    end
    -- A cold open may use the normal preflight in combat. CanLayout then
    -- requires every target to be unprotected, and Fade needs public alpha.
    if NS.IsCombatLocked() and (glass or not enabled) then
        if not enabled and glass then
            NS.CombatGate.RunOrDefer(GLASS_KEY, function() ClearGlass(v) end)
        elseif enabled then
            NS.CombatGate.Cancel(GLASS_KEY)
            AdoptGlass(v, glass, surface, refresh)
        end
        return enabled and glass and Read(root, "GetAlpha") == 0 or false,
            glass and Read(glass.model, "IsIgnoringParentAlpha") ~= false, glass and glass.gearVisible
    end
    NS.CombatGate.Cancel(GLASS_KEY)
    if not enabled then
        ClearGlass(v)
        return false
    end
    if glass and (glass.surface ~= surface or glass.model ~= v.model) then ClearGlass(v) end
    if not v.glass then StartGlass(v, surface, refresh) end
    glass = v.glass
    if not glass then return false end
    AdoptGlass(v, glass, surface, refresh)
    v.coverSurface = surface
    local alpha = Read(root, "GetAlpha")
    if alpha ~= 0 then SetGlassAlpha(glass.alpha[surface], surface, true) end
    SetGlassAlpha(glass.alpha[glass.model], glass.model, modelVisible)
    if glass.gearVisible ~= gearVisible or alpha ~= 0 then
        for _, slot in ipairs(glass.slots) do SetGlassAlpha(glass.alpha[slot.frame], slot.frame, gearVisible) end
        glass.gearVisible = gearVisible
    end
    return GlassRootHidden(root, glass, alpha), Read(glass.model, "IsIgnoringParentAlpha") ~= false, gearVisible
end

local function ReleaseLayout()
    local v = layout
    if not v or v.releasing or Safety.IsForbidden(v.root) then return end
    v.releasing = true
    NS.ContentMotion.SetOpeningCover(v.root, nil)
    v.coverSurface = nil
    ClearGlass(v)
    v.presentation = nil
    PaintCharacterChrome(v)
    for frame, record in pairs(v.geometry) do
        if RestoreFrame(frame, record) then v.geometry[frame] = nil end
    end
    ReleaseOverlays(v)
    NS.Cosmetics.RestoreOwner(v)
    v.releasing = nil
    if not next(v.geometry) then layout = nil end
end

function CharacterGeometry.Release(root)
    if layout and layout.root == root then NS.CombatGate.RunOrDefer(RELEASE_KEY, ReleaseLayout) end
end

function CharacterGeometry.RefreshChrome(root)
    local view = layout
    if view and view.root == root and view.chromeOwner then
        NS.CombatGate.RunOrDefer(view.chromeOwner, view.refreshChrome)
    end
end

function CharacterGeometry.Present(root, surface)
    local view = layout
    if view and view.root == root then
        view.presentation = surface
        if not view.chromeOwner then
            view.chromeOwner = {}
            view.refreshChrome = function() PaintCharacterChrome(view) end
        end
        CharacterGeometry.RefreshChrome(root)
    end
    NS.WindowControls.SetSuitePresentation(root, surface ~= nil)
    NS.WindowFocus.Present(root, surface)
end

-- InspectFrame must stay shown while Blizzard owns outstanding inventory
-- links. Alpha alone leaves its slots, tabs and equipment list clickable.
local inspectState = {}

local function RestoreInspect()
    for frame, saved in pairs(inspectState) do
        if Safety.CanAccessFrame(frame) then
            if saved.modelAlpha and Read(frame, "GetModelAlpha") == 0 then frame:SetModelAlpha(saved.modelAlpha) end
            if saved.alpha and Read(frame, "GetAlpha") == 0 then frame:SetAlpha(saved.alpha) end
            if Safety.CanControl(frame) then
                if saved.click then frame:SetMouseClickEnabled(true) end
                if saved.motion then frame:SetMouseMotionEnabled(true) end
                if saved.wheel then frame:EnableMouseWheel(true) end
            end
        end
        inspectState[frame] = nil
    end
end

-- SetAlpha is cosmetic on both clients. Mouse setters are protected.
-- A restricted child must never veto the custom view or its parent's fade.
local function CoverInspect(frame, depth, model)
    if depth > 16 or not Public(frame) or not Safety.CanAccessFrame(frame) then return end
    local alpha, modelAlpha, click, motion, wheel
    if depth == 0 or frame == model or Read(frame, "IsIgnoringParentAlpha") then
        local current = Read(frame, "GetAlpha")
        if current and current > 0 then alpha = current end
    end
    -- InspectModelFrame draws its 3D unit independently of inherited UI alpha.
    -- Keep Blizzard's shown state and its out-of-range faction fallback intact.
    if frame == model and Safety.ReadableMethod(frame, "SetModelAlpha") then
        local current = Read(frame, "GetModelAlpha")
        if current and current > 0 then modelAlpha = current end
    end
    if Safety.CanControl(frame) then
        click = Read(frame, "IsMouseClickEnabled")
        motion = Read(frame, "IsMouseMotionEnabled")
        wheel = Read(frame, "IsMouseWheelEnabled")
    end
    if alpha or modelAlpha or click or motion or wheel then
        inspectState[frame] = { alpha = alpha, modelAlpha = modelAlpha, click = click, motion = motion, wheel = wheel }
        if modelAlpha then frame:SetModelAlpha(0) end
        if alpha then frame:SetAlpha(0) end
        if click then frame:SetMouseClickEnabled(false) end
        if motion then frame:SetMouseMotionEnabled(false) end
        if wheel then frame:EnableMouseWheel(false) end
    end
    Safety.ReduceArgs(CoverInspect, depth + 1, model, nil, nil, nil, frame:GetChildren())
end

function CharacterGeometry.PresentInspect(root, surface)
    if surface then
        if not Safety.CanAccessFrame(root) then return false end
        StopNativeFade(root)
        local model = Safety.Field(_G, "InspectModelFrame")
        CoverInspect(root, 0, Public(model) and model or nil)
    else
        RestoreInspect()
    end
    NS.WindowFocus.Present(root, surface)
    return true
end

function CharacterGeometry.WindowAction(root, action, control)
    if not layout or layout.root ~= root then return false end
    return NS.WindowControls.SuiteAction(root, layout.plan, action, control)
end
