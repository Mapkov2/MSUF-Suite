local _, P = ...
-- Where the tooltip preview's parts sit in the editor's preview column (EditorShell lays out
-- Parts | Preview | Inspector): the shared toolbar on top (TooltipsPreviewTools.lua), the canvas,
-- then the selection bar. True preview: no caption, no dropdown and no layer rail. Laid out on
-- build, on a column resize and when the sample's height changes; never per frame.
local Layout = {}
P.TooltipPreviewLayout = Layout
local Interaction = P.PreviewInteraction
local MARGIN, TOP = 8, 6

local function Put(frame, parent, x, y, width, height)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    frame:SetSize(width, height)
end

-- The column's inner width (the editor sets the column; a narrow fallback before it did).
local function Columns(preview)
    local header = preview.ui.header
    local width = header:GetWidth()
    width = width and width > 100 and width or preview.ui.width or 360
    preview.availableWidth = math.max(204, width - 2 * MARGIN)
    preview.center:ClearAllPoints()
    preview.center:SetPoint("TOPLEFT", header, "TOPLEFT", MARGIN, -TOP)
    preview.center:SetSize(preview.availableWidth, 1)
end
Layout.Columns = Columns

-- The toolbar's row (the stage hangs under it); returns the stage's y under the column's top.
local function Tools(preview, width)
    local bar = preview.toolbar
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", preview.center, "TOPLEFT", 0, 0)
    local height = bar:Layout(width)
    return height > 0 and -(height + P.PreviewToolbar.BELOW) or 0
end

-- Every part in its place below the tools.
function Layout.Place(preview)
    if not preview.root:IsShown() then return end
    preview.placing = true
    Columns(preview)
    local Position, center = P.TooltipPositionPreview, preview.center
    local width = preview.availableWidth
    local y = Tools(preview, width)
    local room = math.max(1, width - (preview.anchorMode and 76 or 32))
    local native = preview.nativeScale or 1
    local fit = math.min(1.6, room / (310 * native))
    local scale = native * (preview.viewZoom and preview.viewZoom:Scale(fit) or 1)
    if preview.displayScale ~= scale then
        preview.displayScale = scale
        preview.frame:SetScale(scale)
        preview.toolbar:Refresh()
    end
    local baseHeight = (preview.anchorMode and 205 or 152) + (preview.insetHeight or 0) + (preview.bodyExtra or 0)
    local stageHeight = math.max(baseHeight, preview.frame:GetHeight() * scale + 32)
    local kind = P.TooltipKinds.Current()
    local units = kind == "unit"
    if preview.chips then
        preview.hint:SetShown(units)
        if preview.groupHint then preview.groupHint:SetShown(units or kind == "creature") end
        preview.snap:SetShown(units)
        for _, chip in ipairs(preview.chips) do chip:SetShown(units) end
        preview.showMe:SetShown(units)
        if units then
            stageHeight = math.max(stageHeight + 84, (preview.ui.visibleHeight and preview.ui.visibleHeight() or 0) - 125)
        end
    end
    Put(preview.stage, center, 0, y, width, stageHeight)
    preview.frame:SetWidth(math.min(310, room / scale))
    Position.Place(preview)
    Interaction.SizeBar(preview.bar, width)
    Interaction.LayoutSelectionBar(preview.selection, width)
    local bar = preview.selection and preview.selection:IsShown() and preview.selection or preview.bar
    y = y - stageHeight - 5
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", center, "TOPLEFT", 0, y)
    preview.barBottom = -y + (bar:IsShown() and bar:GetHeight() or 0)
    Layout.Declare(preview)
    preview.placing = nil
end

-- The preview's whole height (tools, stage, selection bar, the bar size fields under it) for the
-- editor's preview column, which scrolls it when the column is shorter (host.onHeight).
function Layout.Declare(preview)
    local declare = preview.ui.onHeight
    if not (declare and preview.barBottom) then return end
    local fields = preview.fieldsHeight or 0
    declare(TOP + preview.barBottom + (fields > 0 and fields + 4 or 0) + MARGIN)
end
