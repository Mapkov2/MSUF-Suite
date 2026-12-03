local _, P = ...
local Markers = {}
P.NameplatesEditorMarkers = Markers
local Style, Tr = P.Suite.NameplateStyle, P.Tr
local function State() return P.NameplatesPreviewState end

function Markers.BindTarget(editor, sample)
    local prefix, cell = sample.prefix, sample.cell
    local primary = CreateFrame("Button", nil, cell)
    local right = CreateFrame("Button", nil, cell)
    local pair = CreateFrame("Button", nil, cell)
    sample.targetVisual = {}
    sample.primaryArrow, sample.rightArrow, sample.targetPair = primary, right, pair
    editor:Bind(pair, prefix .. ".targetPair", Tr("Target arrows"), "enemyTargetOffsetX", "enemyTargetOffsetY", "enemyMarkers")
    editor:Bind(primary, prefix .. ".target", Tr("Primary target arrow"),
        "enemyTargetPrimaryOffsetX", "enemyTargetPrimaryOffsetY", "enemy")
    editor:Bind(right, prefix .. ".targetRight", Tr("Right target arrow"),
        "enemyTargetMirrorOffsetX", "enemyTargetMirrorOffsetY", "enemy")
end

local function PlaceHandle(handle, marker, size, visible)
    handle:SetShown(marker ~= nil and visible)
    handle:ClearAllPoints()
    if not marker then return end
    handle:SetPoint("CENTER", marker, "CENTER", 0, 0)
    handle:SetSize(size, size)
    handle:SetFrameLevel(marker:GetFrameLevel() + 1)
end

-- The target arrows as the game draws them on the target's plate; drawn
-- only while the sample shows them (a part that is off is not drawn).
-- positionSample "targetPair": the "Both arrows" handle moves the pair.
function Markers.PaintTarget(sample, targeted, rightGap, leftGap, positionSample, bars)
    local m, prefix = sample.metrics, sample.prefix
    local view = State().View(m.scope)
    local editArrow = positionSample == "target" or positionSample == "targetRight" or positionSample == "targetPair"
    local canDraw = view.look ~= 2 and view[prefix] and (view.enemyTargetMarker or editArrow)
        and (editArrow or prefix == "enemy" or not view.enemyTargetHideFriendly)
    local visible = targeted and canDraw
    local target = visible and Style.TargetConfig(view, bars, prefix)
    if target and positionSample == "targetRight" and target.bossTargetLayout == "SINGLE" then
        target.bossTargetLayout = "BOTH_IN"
    end
    local marker = Style.PaintTarget(sample.targetVisual, sample.bar, visible, target, sample.cell, rightGap, leftGap)
    local size = target and target.bossTargetSize
    PlaceHandle(sample.primaryArrow, marker, size, visible)
    local right
    if marker and target.bossTargetLayout ~= "SINGLE" then right = marker.mirror end
    PlaceHandle(sample.rightArrow, right, size, visible)
    local pair = sample.targetPair
    if not pair then return end
    PlaceHandle(pair, positionSample == "targetPair" and marker or nil, size, visible)
    if positionSample == "targetPair" then
        sample.primaryArrow:Hide()
        sample.rightArrow:Hide()
    end
end

function Markers.TargetActive(ui)
    local scope = State().Scope(ui)
    return State().Setting(scope, "enemyTargetMarker")
        and (ui.sampleKind == "enemy" or not State().Setting(scope, "enemyTargetHideFriendly"))
end
