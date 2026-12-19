local _, P = ...
-- STYLE > Shapes: one shape for the whole UI (Core/Shape.lua, Catalog/Shapes.lua). The look column
-- (Menu/LookPage.lua) holds the three family tiles, each a small scene in its family, Corner size and Slant lean,
-- and "Where it shows": every target with the shape it follows, or its own as an orange chip that a click resets.
-- The preview beside it draws the sample UI (ShapesPreview.lua) in the shapes the targets draw. The shapes module
-- never runs: its settings are edited as they are. Built once per open; a refresh repaints only what changed.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local Suite = P.Suite
local Shape, Page, Scene = Suite.Shape, P.LookPage, P.ShapesScene
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
local PAGE, ID = "suite_shapes", "shapes"
local FAMILIES, NAMES = { "square", "rounded", "slanted" }, { square = "Square", rounded = "Rounded", slanted = "Slanted" }
local GAP, LOOKS_MIN, TILE_GAP = 12, 420, 8
local ShapesPage = {}
P.ShapesPage = ShapesPage

-- The tiles are the controls of the shapes settings (the host's search and the menu's coverage find them).
local function Register(frame, key, label)
    M.RegisterControlMetadata(frame, P.Meta(PAGE, ID, key), label, "button")
end

local function Caption(parent, text)
    local label = T.Font(parent, "GameFontHighlightSmall", "", T.colors.muted, "caption")
    P.SetTranslatedText(label, Tr(text))
    return label
end

------------------------------------------------------------------ family tiles
local familyRow = { kind = "families", columns = 3, minWidth = 150, height = 168, items = {
    { name = "Square", note = "As today", values = { family = 1 } },
    { name = "Rounded", values = { family = 2 } },
    { name = "Slanted", values = { family = 3 } },
} }

-- A tile: its scene, the name and "As today" or "Selected". A click is one undo step "Shapes, Whole UI: <name>".
function familyRow.make(page, parent, item)
    local tile = Page.Surface(parent)
    tile.item = item
    tile.picture = PixelLayoutRegion(CreateFrame("Frame", nil, tile))
    tile.picture:SetPoint("TOPLEFT", tile, "TOPLEFT", 6, -6)
    tile.picture:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -6, 34)
    tile.picture:SetClipsChildren(true)
    Page.Stone(tile.picture)
    tile.name = T.Font(tile, "GameFontNormalLarge", "", T.colors.title)
    tile.name:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 12, 10)
    P.SetTranslatedText(tile.name, Tr(item.name))
    tile.note = Caption(tile, "")
    tile.note:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -12, 11)
    tile:SetScript("OnClick", function() Page.ApplyTile(page, familyRow, item) end)
    Register(tile, "family", item.name)
    return tile
end

function familyRow.mark(tile, on)
    Page.SetSelected(tile, on)
    local color = on and T.colors.accent or T.colors.muted
    P.SetTranslatedText(tile.note, Tr(on and "Selected" or tile.item.note or ""))
    tile.note:SetTextColor(color[1], color[2], color[3], 1)
end

-- The tile's scene in its family with the page's corner size and lean (LookPage paints after a write or resize).
function familyRow.paint(item, picture)
    local scene = picture.scene or Scene.New(picture, Scene.MINI)
    picture.scene = scene
    Scene.Fit(scene, picture:GetWidth(), picture:GetHeight())
    local _, size, lean = Shape.Global()
    Scene.Paint(scene, FAMILIES[item.values.family], size, lean)
end

------------------------------------------------------------------ corner size and slant lean
-- Two groups side by side, each a heading over its picture tiles; Slant lean is grey unless the shape is Slanted.
local choiceRow = { kind = "choices", columns = 2, minWidth = 200, height = 96, items = {
    { title = "Corner size", key = "size", names = { "Small", "Medium", "Large" } },
    { title = "Slant lean", caption = "only for Slanted", key = "lean", slanted = true,
        names = { "Cut top left and bottom right", "Cut top right and bottom left" } },
} }

function choiceRow.make(page, parent, item)
    local group = CreateFrame("Frame", nil, parent)
    group.item, group.picture, group.tiles = item, group, {}
    local title = T.Font(group, "GameFontNormal", "", T.colors.title)
    title:SetPoint("TOPLEFT", group, "TOPLEFT", 0, -4)
    P.SetTranslatedText(title, Tr(item.title))
    if item.caption then Caption(group, item.caption):SetPoint("LEFT", title, "RIGHT", 8, 0) end
    local row = { title = item.title }
    for value, name in ipairs(item.names) do
        local tile = Page.Surface(group)
        tile.values = { [item.key] = value }
        tile.swatch = Scene.Swatch(tile)
        tile.swatch:SetSize(40, 22)
        -- Lean tiles show only their picture; the name is the undo step's.
        tile.swatch:SetPoint("CENTER", tile, "CENTER", 0, item.slanted and 0 or 9)
        if not item.slanted then
            local label = T.Font(tile, "GameFontHighlight", "", T.colors.text)
            label:SetPoint("BOTTOM", tile, "BOTTOM", 0, 7)
            P.SetTranslatedText(label, Tr(name))
        end
        tile:SetScript("OnClick", function() Page.ApplyTile(page, row, { name = name, values = tile.values }) end)
        group.tiles[value] = tile
    end
    Register(group, item.key, item.title)
    return group
end

function choiceRow.mark(group)
    local enabled = not group.item.slanted or P.Get(ID, "family") == 3
    group:SetAlpha(enabled and 1 or .45)
    for _, tile in ipairs(group.tiles) do
        tile:SetEnabled(enabled)
        Page.SetSelected(tile, enabled and Page.Matches(ID, tile.values))
    end
end

-- Corner sizes draw in the page's family (Rounded while it is Square), the leans as slanted windows.
function choiceRow.paint(item, group)
    local width = math.floor((group:GetWidth() - 2 * TILE_GAP) / 3)
    local family, size, lean = Shape.Global()
    if family == "square" then family = "rounded" end
    for value, tile in ipairs(group.tiles) do
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", group, "TOPLEFT", (value - 1) * (width + TILE_GAP), -30)
        tile:SetSize(width, 62)
        if item.slanted then Scene.PaintSwatch(tile.swatch, "slanted", size, value)
        else Scene.PaintSwatch(tile.swatch, family, value, lean) end
    end
end

------------------------------------------------------------------ where it shows
local function NavIcon(parent, key)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16)
    icon:SetPoint("LEFT", parent, "LEFT", 2, 0)
    local cell, media, muted = T.navIconGrid and T.navIconGrid[key], T.media and T.media.navIcons, T.colors.muted
    if not (cell and media) then return icon end
    icon:SetTexture(media)
    icon:SetTexCoord(cell[1] / 8, (cell[1] + 1) / 8, cell[2] / 8, (cell[2] + 1) / 8)
    icon:SetVertexColor(muted[1], muted[2], muted[3], 1)
    return icon
end

-- Like everything again, in one undo step over every addon the target's settings live in. A window target kept
-- rounded by Skinning's Round all windows opens Skinning instead: that switch is the Skin's, for every window.
local function Follow(page, target)
    if P.Combat() then return end
    if Shape.RoundedBySkin(target.id) then return M.SelectPage("suite_skin") end
    P.WithHistory(Tr("%s: %s"):format(Tr(target.label), Tr("Like everything")), "suite:shapes.follow",
        function() return target:Reset() end)
    P.Refresh()
    page:Refresh(true)
end

local function ListRow(page, parent, item)
    local row = CreateFrame("Button", nil, parent)
    row.page, row.item, row.target = page, item, item.target
    HM.SkipHistoryCheckpoint(row)
    local line, soft = row:CreateTexture(nil, "BACKGROUND"), T.colors.borderSoft
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, -5)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, -5)
    line:SetColorTexture(soft[1], soft[2], soft[3], .6)
    NavIcon(row, row.target.page or "uf_player")
    row.label = T.Font(row, "GameFontHighlight", "", T.colors.text)
    row.label:SetPoint("LEFT", row, "LEFT", 26, 0)
    P.SetTranslatedText(row.label, Tr(row.target.label))
    local arrow = T.Font(row, "GameFontNormalLarge", "›", T.colors.text)
    arrow:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    row.picture = row:CreateTexture(nil, "ARTWORK")
    row.picture:SetSize(22, 10)
    row.picture:SetPoint("RIGHT", arrow, "LEFT", -10, 0)
    row.state = Caption(row, "Like everything")
    row.state:SetPoint("RIGHT", row.picture, "LEFT", -8, 0)
    row:SetScript("OnClick", function() if not P.Combat() then row.target:Open() end end)
    return row
end

-- The orange chip of a row whose target keeps its own shape, made the first time it does.
local SKIN_TIP = "Skinning's Round all windows keeps it rounded. Click to open Skinning."
local function OwnChip(row)
    local chip, color = Page.Surface(row), P.ShapeOwnColor()
    chip:SetHeight(20)
    chip:SetPoint("RIGHT", row.picture, "LEFT", -8, 0)
    chip.markColor = color
    Page.SetSelected(chip, true)
    chip.text = T.Font(chip, "GameFontHighlightSmall", "", color)
    chip.text:SetPoint("CENTER", chip, "CENTER")
    chip:SetScript("OnClick", function() Follow(row.page, row.target) end)
    M.AddTooltip(chip, Tr("Own shape"), function()
        return Tr(Shape.RoundedBySkin(row.target.id) and SKIN_TIP or "Click to follow this page again.")
    end, { hook = true })
    row.own = chip
    return chip
end

-- Whether a setting or MSUF's frame shapes changed since `holder` last painted; notes the new state.
local function Stale(holder)
    local frames = Suite.HostBridge.FrameShapes()
    local core = frames and frames.Revision() or 0
    if holder.data == P.dataRevision and holder.core == core then return false end
    holder.data, holder.core = P.dataRevision, core
    return true
end

local function PaintListRow(row)
    if not Stale(row) then return end
    local target = row.target
    local own = target:IsOwn()
    row.state:SetShown(not own)
    if own then
        local chip = row.own or OwnChip(row)
        chip:Show()
        P.SetTranslatedText(chip.text, Tr("Own: %s"):format(Tr(target:OwnLabel())))
        chip:SetWidth(math.ceil(chip.text:GetStringWidth()) + 20)
    elseif row.own then
        row.own:Hide()
    end
    local _, _, lean = Shape.Global()
    P.ShapePicture(row, target.id == "frames" and (Shape.Global()) or Shape.Family(target.id), lean)
    local color = own and P.ShapeOwnColor() or T.colors.accent
    row.picture:SetVertexColor(color[1], color[2], color[3], 1)
end

local function ListSpec(targets)
    local items = {}
    for index, target in ipairs(targets) do items[index] = { target = target } end
    return { kind = "list", title = "Where it shows", caption = "Every part follows this page, or keeps its own shape",
        columns = 1, height = 24, make = ListRow, mark = PaintListRow, items = items }
end

------------------------------------------------------------------ the preview
local function Preview(body)
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, body))
    P.BasicsPanel.Surface(panel)
    local view = CreateFrame("Frame", nil, panel)
    view:SetPoint("TOPLEFT", panel, "TOPLEFT", 1, -1)
    view:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -1, 1)
    Page.Stone(view)
    panel.title = CreateFrame("Frame", nil, view, "BackdropTemplate")
    T.ApplyBackdrop(panel.title, T.colors.panel, T.colors.border)
    panel.title:SetPoint("TOPLEFT", view, "TOPLEFT", 14, -14)
    panel.title:SetHeight(32)
    panel.text = T.Font(panel.title, "GameFontNormalLarge", "", T.colors.title)
    panel.text:SetPoint("LEFT", panel.title, "LEFT", 12, 0)
    local stage = CreateFrame("Frame", nil, view)
    stage:SetPoint("TOPLEFT", view, "TOPLEFT", 14, -60)
    stage:SetPoint("BOTTOMRIGHT", view, "BOTTOMRIGHT", -14, 14)
    panel.scene = Scene.New(stage, Scene.FULL)
    return panel
end

-- The look column takes about half the width, the preview the rest; the scene scales into its stage.
local function Place(ui)
    local width, height = math.floor(ui.body:GetWidth() or 0), math.floor(ui.body:GetHeight() or 0)
    if width < 200 or width == ui.width and height == ui.height then return end
    ui.width, ui.height = width, height
    local looks = math.max(LOOKS_MIN, math.floor((width - GAP) * 0.48))
    local frame, panel = ui.looks.frame, ui.preview
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMLEFT", ui.body, "BOTTOMLEFT", 0, 0)
    frame:SetWidth(looks)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", ui.body, "TOPLEFT", looks + GAP, 0)
    panel:SetPoint("BOTTOMRIGHT", ui.body, "BOTTOMRIGHT", 0, 0)
    Scene.Fit(panel.scene, width - looks - GAP - 30, height - 76)
end

-- The look column refreshes itself; the preview repaints after a setting or MSUF's frame shapes changed.
local function Refresh(ui)
    if not ui.body:IsVisible() then return end
    ui.looks:Refresh()
    local panel = ui.preview
    if not Stale(panel) then return end
    local family, size, lean = Shape.Global()
    if panel.family ~= family then
        panel.family = family
        P.SetTranslatedText(panel.text, Tr("Your UI with %s"):format(Tr(NAMES[family])))
        panel.title:SetWidth(math.ceil(panel.text:GetStringWidth()) + 24)
    end
    Scene.Paint(panel.scene, nil, size, lean)
end

local function Build(ctx)
    if ctx.searchRows then return end
    local builder = P.W.PageBuilder(ctx)
    local ui = { ctx = ctx }
    ShapesPage.ui = ui
    -- One tab, as every page on the shared shell has; a Layout button would have no columns to order here.
    ui.head = P.EditorTopBar.Header(ctx, builder, nil, { values = { { value = PAGE, text = Tr("Shapes") } },
        title = "Shapes", oneRow = true, meta = P.Meta(PAGE, ID, "view.tab", "ephemeral"),
        get = function() return PAGE end, set = function() end })
    if ui.head and ui.head.layoutButton then ui.head.layoutButton:Hide() end
    local section = builder:Section(Tr("Shapes"), 700)
    if section.title then section.title:Hide() end
    local body = PixelLayoutRegion(CreateFrame("Frame", nil, section))
    body:SetPoint("TOPLEFT", section, "TOPLEFT", 12, -8)
    body:SetPoint("BOTTOMRIGHT", section, "BOTTOMRIGHT", -12, 8)
    ui.body = body
    P.EditorShell.FillPage(ctx, ui, builder, section, PAGE)
    ui.looks = Page.New(body, { id = ID, page = PAGE, scope = "Shapes, Whole UI", title = "One shape for your whole UI",
        caption = "Windows, buttons, bars and icons of every module. Square is the look you have today.",
        rows = { familyRow, choiceRow, ListSpec(Shape.Targets()) } })
    ui.preview = Preview(body)
    Place(ui)
    ui.looks.frame:Show()
    body:SetScript("OnSizeChanged", function() Place(ui) end)
    M.TrackRefresh(ctx, function() Refresh(ui) end)
end

------------------------------------------------------------------ the Skinning link
-- Skinning's Shape row (SkinningLooks.lua) links here: the shape the windows draw, and a click opens this page.
local function LinkText(chip)
    local family = Shape.Family("windows")
    if chip.family == family then return end
    chip.family = family
    P.SetTranslatedText(chip.text, Tr("Shape: %s (from Shapes)"):format(Tr(NAMES[family])) .. "  ›")
end

local function LinkChip(_, parent, item)
    local chip = Page.Surface(parent)
    chip.item = item
    chip.text = T.Font(chip, "GameFontHighlight", "", T.colors.text)
    chip.text:SetPoint("LEFT", chip, "LEFT", 12, 0)
    LinkText(chip)
    chip:SetScript("OnClick", function() if not P.Combat() then M.SelectPage(PAGE) end end)
    return chip
end

P.ShapesLink = { name = "Shape", make = LinkChip, get = function() return false end }

-- The Skinning Shape row's mark: the link repaints its family, the other chips are marked as usual.
function P.ShapesLinkMark(frame, on)
    if frame.item == P.ShapesLink then return LinkText(frame) end
    Page.SetSelected(frame, on)
end

P.RegisterPage({ key = PAGE, label = "Shapes", title = "Shapes", build = Build, reset = false, icon = { 6, 1 },
    nav = "style", navOrder = 0,
    aliases = { "shapes", "shape", "rounded", "round", "slanted", "slant", "corners", "pill", "angled" } })
