local _, P = ...
-- STYLE > Shapes: one shape for the whole UI (Core/Shape.lua, Catalog/Shapes.lua). The look column
-- (Menu/LookPage.lua) holds the three family tiles, each a small scene in its family, the family's settings (the
-- Roundness or Slant strength slider, Menu/LookSlider.lua, and the Direction tiles) and "Where it shows": every
-- target with a dropdown of its module's Shape row (its own shape orange) and a › to it.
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
local function Register(frame, key, label, kind)
    M.RegisterControlMetadata(frame, P.Meta(PAGE, ID, key), label, kind or "button")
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
    M.RegisterControlMetadata(tile, P.ShapeFamilyMeta(FAMILIES[item.values.family]), item.name, "button")
    return tile
end

function familyRow.mark(tile, on)
    Page.SetSelected(tile, on)
    local color = on and T.colors.accent or T.colors.muted
    P.SetTranslatedText(tile.note, Tr(on and "Selected" or tile.item.note or ""))
    tile.note:SetTextColor(color[1], color[2], color[3], 1)
end

-- The tile's scene in its family with that family's strength and the page's lean (LookPage paints after a write or
-- resize).
function familyRow.paint(item, picture)
    local scene = picture.scene or Scene.New(picture, Scene.MINI)
    picture.scene = scene
    Scene.Fit(scene, picture:GetWidth(), picture:GetHeight())
    local _, _, lean = Shape.Global()
    local family = FAMILIES[item.values.family]
    Scene.Paint(scene, family, Shape.Strength(family), lean)
end

------------------------------------------------------------------ the family's settings
-- One row, its three groups built once: Square (nothing to set), Rounded (Roundness slider and scope note) and
-- Slanted (Slant strength and the two Direction buttons for the lean). The live preview beside the column shows the
-- actual look, so the settings row keeps controls only. The page's family shows its group; Rounded or Slanted also
-- while a part draws it (that part takes its strength), the two side by side, Direction under Slant strength then.
local BOX_H, DIR_H, HEADING_H, CAPTION_H = 64, 36, 20, 18
local ONE_H, TWO_H = BOX_H + CAPTION_H + 6, BOX_H + 8 + HEADING_H + DIR_H + 4
local GROUPS = {
    { family = "square", title = "Square", note = "Plain corners. Nothing to set.",
        caption = "Windows, bars and icons stay exactly square." },
    { family = "rounded", key = "roundness", caption = "windows · bars · icons · minimap · MSUF frames" },
    { family = "slanted", key = "slant", heading = "Direction" },
}
local LEANS = { "Leans right", "Leans left" }
local settingsRow = { kind = "settings", columns = 1, height = ONE_H, items = { {} } }
-- The families whose groups show, in their order, and a count of their changes.
local shown, shownRevision = {}, 0

-- Notes the groups that show (a part draws their family: Shape.Draws) and fits the row's height to them (the page
-- lays out again when it changed).
local function FitSettings(page)
    local family, count, changed, hasSlanted = Shape.Global(), 0, false, false
    for _, spec in ipairs(GROUPS) do
        if spec.family == family or spec.family ~= "square" and Shape.Draws(spec.family) then
            count = count + 1
            changed = changed or shown[count] ~= spec.family
            shown[count] = spec.family
            if spec.family == "slanted" then hasSlanted = true end
        end
    end
    for index = #shown, count + 1, -1 do shown[index], changed = nil, true end
    if not changed then return end
    shownRevision = shownRevision + 1
    local height = (count > 1 and hasSlanted) and TWO_H or ONE_H
    if settingsRow.height == height then return end
    settingsRow.height = height
    if page then page:Layout() end
end

-- The left part: the slider box (Rounded, Slanted) or Square's name and note.
local function GroupLeft(group, spec)
    if spec.key then
        local box = Page.Slider(ShapesPage.ui.ctx, group, { id = ID, key = spec.key, page = PAGE, ticks = true,
            scope = false })
        Register(box.slider, spec.key, P.catalog[ID].rules[spec.key].label, "slider")
        group.box = box
        return box
    end
    local left = CreateFrame("Frame", nil, group)
    local title = T.Font(left, "GameFontNormal", "", T.colors.title)
    title:SetPoint("TOPLEFT", left, "TOPLEFT", 0, -4)
    P.SetTranslatedText(title, Tr(spec.title))
    local note = Caption(left, spec.note)
    note:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    group.note = note
    return left
end

local function Group(page, parent, spec)
    local group = CreateFrame("Frame", nil, parent)
    group.spec, group.pictures = spec, {}
    group.left = GroupLeft(group, spec)
    if spec.heading then
        group.heading = T.Font(group, "GameFontNormal", "", T.colors.title)
        P.SetTranslatedText(group.heading, Tr(spec.heading))
    end
    if spec.caption then group.caption = Caption(group, spec.caption) end
    if spec.family ~= "slanted" then return group end
    local row = { title = spec.heading }
    for lean, name in ipairs(LEANS) do
        local tile = Page.Surface(group)
        tile.values, tile.choice = { lean = lean }, true
        local label = T.Font(tile, "GameFontHighlight", "", T.colors.text)
        label:SetPoint("CENTER", tile, "CENTER", 0, 0)
        P.SetTranslatedText(label, Tr(name))
        tile:SetScript("OnClick", function() Page.ApplyTile(page, row, { name = name, values = tile.values }) end)
        group.pictures[lean] = tile
    end
    Register(group, "lean", spec.heading)
    return group
end

function settingsRow.make(page, parent, item)
    local frame = CreateFrame("Frame", nil, parent)
    frame.item, frame.picture, frame.groups = item, frame, {}
    for _, spec in ipairs(GROUPS) do frame.groups[spec.family] = Group(page, frame, spec) end
    return frame
end

-- A group `width` wide: Square and Rounded span the width (caption below); Slanted puts Direction beside its slider
-- when alone, or under it when two groups share the row.
local function PlaceGroup(group, width, alone)
    local count = #group.pictures
    local half = math.floor(width / 2)
    local split = alone and count > 0
    group.left:ClearAllPoints()
    group.left:SetPoint("TOPLEFT", group, "TOPLEFT", 0, 0)
    group.left:SetSize(split and half - 6 or width, BOX_H)
    if count > 0 then
        local x, y = split and half + 6 or 0, split and 4 or BOX_H + 8
        if group.heading then
            group.heading:ClearAllPoints()
            group.heading:SetPoint("TOPLEFT", group, "TOPLEFT", x, -y)
            y = y + HEADING_H
        end
        local w = math.floor((width - x - (count - 1) * TILE_GAP) / count)
        for index, picture in ipairs(group.pictures) do
            picture:ClearAllPoints()
            picture:SetPoint("TOPLEFT", group, "TOPLEFT", x + (index - 1) * (w + TILE_GAP), -y)
            picture:SetSize(w, DIR_H)
        end
    end
    if group.caption then
        group.caption:ClearAllPoints()
        if group.note then
            group.caption:SetPoint("TOPLEFT", group.note, "BOTTOMLEFT", 0, -4)
        else
            group.caption:SetPoint("TOPLEFT", group, "TOPLEFT", 0, -(BOX_H + 6))
        end
    end
end

-- Shows the groups that show side by side; again only when they or the row's width changed.
local function PlaceGroups(frame)
    local width = math.floor(frame:GetWidth() or 0)
    if frame.width == width and frame.revision == shownRevision then return end
    frame.width, frame.revision = width, shownRevision
    local each = math.floor((width - (#shown - 1) * GAP) / #shown)
    for _, group in pairs(frame.groups) do group:Hide() end
    for index, family in ipairs(shown) do
        local group = frame.groups[family]
        group:ClearAllPoints()
        group:SetPoint("TOPLEFT", frame, "TOPLEFT", (index - 1) * (each + GAP), 0)
        group:SetSize(each, frame:GetHeight())
        PlaceGroup(group, each, #shown == 1)
        group:Show()
    end
end

function settingsRow.mark(frame)
    PlaceGroups(frame)
    for _, group in pairs(frame.groups) do
        if group.box then group.box:Refresh() end
    end
    for _, tile in ipairs(frame.groups.slanted.pictures) do Page.SetSelected(tile, Page.Matches(ID, tile.values)) end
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

-- A row: the target's name, an orange dot after it while it keeps a shape of its own, a dropdown with its Shape row's
-- choices (ShapeRow.lua; MSUF's frames: the four, through the host's frame shapes) and › to its Shape setting (none
-- while the target cannot open it: MSUF's aura icons on a host without their opener, CanOpen).
local FIELD_W, LINK_W, LIKE = 190, 28, 1
local SKIN_TIP = "Skinning's Round all windows keeps it rounded."
-- A target whose shape another module's setting keeps (a pick cannot change it): why, on its field.
local KEPT = { combat = "A battle res card you sized keeps its square art." }

-- MSUF's frames and aura icons in one undo step over every addon. The frames: every part in the picked family with
-- the page's values for it (Shape.CoreArgs), or back to the page's shape (Like everything). The aura icons: their
-- choice, written also when it holds already (MSUF's own menu may have changed the icons since).
local HOST = { frames = true, auras = true }
local function PickHost(target, item)
    if P.Combat() then return end
    P.WithHistory(Tr("%s: %s"):format(Tr(target.label), Tr(item.name)), "suite:shapes." .. target.id, function()
        if target.id == "auras" then return target:Choose(item.value) end
        if not item.shape then return target:Reset() end
        return Suite.HostBridge.FrameShapes().Set(nil, Shape.CoreArgs(item.shape))
    end)
    P.Refresh()
end

local function Pick(row, index)
    local target, item = row.target, row.choices[index]
    if HOST[target.id] then PickHost(target, item) else P.ShapePick(target, item) end
    row.page:Refresh(true)
end

-- KEPT's reason while the target shows another shape than its choice; nil else.
local function Kept(row)
    local target = row.target
    local reason = KEPT[target.id]
    local chosen = reason and row.choices[P.Get(target.owner, target.key)]
    return chosen and P.ShapeShown(target, row.choices) ~= chosen and Tr(reason) or nil
end

-- The › : the target's page (a Quality of Life feature's own section, wherever it lives now), then the landing a
-- search hit on its Shape setting has there: the row scrolled into view and flashed. Skinning's two rows live in its
-- Looks, built on their first show; without the Skin's engine the page has no Looks and shows its notice only.
-- MSUF's rows open their own settings through the host (All frames > Frame shape, > Aura icons > Icon shape).
local function Land(target)
    if P.Combat() or not target:Open() or HOST[target.id] then return end
    if target.page == "suite_skin" then
        local nav = P.EditorRegistry.Module("skinning").nav
        if not (nav and nav.ui) then return end
        P.SkinningLooks.Choose(nav.ui, "looks")
    end
    local section = target.section and "suite_qualityOfLife_" .. target.owner .. "_" .. target.section
    P.PreviewInteraction.RevealDetail(M.activeKey, target.owner, target.key, section)
end

-- The dropdown's list (P.ShapeValues, the target's Shape row's choices) and what Like everything and Square do. An own
-- Square of Skinning's windows and buttons is squarer than before Shapes: it wins over the Skin's rounding.
local function Values(row)
    local target, entries = row.target, {}
    row.values, row.entries = P.ShapeValues(target, {}, entries), entries
    entries[LIKE].tooltip = function()
        if Shape.RoundedBySkin(target.id) then return Tr(SKIN_TIP) end
        return Tr("Now %s, the shape above."):format(Tr(NAMES[(Shape.Global())]))
    end
    entries[LIKE + 1].tooltip = target.page == "suite_skin" and Tr("Square corners, even where the Skin rounds them.")
        or Tr("Plain square, as before Shapes.")
end

local function ListRow(page, parent, item)
    local row, target = CreateFrame("Frame", nil, parent), item.target
    row.page, row.item, row.target, row.choices = page, item, target, P.ShapeChoices(target)
    local line, soft = row:CreateTexture(nil, "BACKGROUND"), T.colors.borderSoft
    line:SetHeight(1)
    line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, -4)
    line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, -4)
    line:SetColorTexture(soft[1], soft[2], soft[3], .6)
    NavIcon(row, target.page or "uf_player")
    row.label = T.Font(row, "GameFontHighlight", "", T.colors.text)
    row.label:SetPoint("LEFT", row, "LEFT", 26, 0)
    P.SetTranslatedText(row.label, Tr(target.label))
    row.dot = P.ShapeOwnDot(row, 7)
    row.dot:SetPoint("LEFT", row.label, "RIGHT", 6, 0)
    row.dot:Hide()
    local link = T.Button(row, "›", LINK_W, T.controlHeights.input)
    link:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    link:SetScript("OnClick", function() Land(target) end)
    HM.SkipHistoryCheckpoint(link)
    row.link = link
    Values(row)
    local field = P.W.Dropdown(row, "", row.values, FIELD_W)
    local title = HM.GetControlTitle(field)
    if title then title:Hide() end
    field:ClearAllPoints()
    field:SetPoint("RIGHT", link, "LEFT", -6, 0)
    field:SetOnValueChanged(function(index) Pick(row, index) end)
    if P.supportsDropdownPreview then
        P.M.Widgets.BindDropdownPreview(field, function(index)
            local panel = page.shapePreview
            if not panel then return end
            if not panel:IsVisible() or P.Combat() then
                if index == nil then panel.data = nil end
                return
            end
            local _, _, lean = Shape.Global()
            Scene.Paint(panel.scene, nil, nil, lean, row.choices[index])
        end)
    end
    M.AddTooltip(field, Tr(target.label), function() return Kept(row) end,
        { hook = true, enabled = function() return Kept(row) ~= nil end })
    -- The field edits the target's own Shape setting (MSUF's frames: theirs, an action of this page).
    local meta = target.key and P.Meta(PAGE, target.owner, target.key) or P.Meta(PAGE, ID, "action.frames", "action")
    M.RegisterControlMetadata(field, meta, target.label, "dropdown")
    row.field = field
    return row
end

-- Whether a setting or MSUF's frame shapes changed since `holder` last painted; notes the new state.
local function Stale(holder)
    local frames = Suite.HostBridge.FrameShapes()
    local core = frames and frames.Revision() or 0
    if holder.data == P.dataRevision and holder.core == core then return false end
    holder.data, holder.core = P.dataRevision, core
    return true
end

-- The list again (an own shape the module can draw now), then the field shows the choice the target shows or "Own:
-- <shape>" (P.ShapeValue); orange and with the dot while the target keeps a shape of its own. Like everything's
-- picture is the page's family.
local function PaintListRow(row)
    if not Stale(row) then return end
    local target, field = row.target, row.field
    row.link:SetShown(not target.CanOpen or target:CanOpen())
    P.ShapeValues(target, row.values, row.entries)
    local own, family = target:IsOwn(), Shape.Global()
    for _, choice in ipairs(row.choices) do
        if choice.shape == family then row.entries[LIKE].icon = choice.picture end
    end
    field:SetValue(P.ShapeValue(target))
    row.dot:SetShown(own)
    local label, color = HM.GetControlLabel(field), own and P.ShapeOwnColor() or T.colors.text
    if label then label:SetTextColor(color[1], color[2], color[3], 1) end
end

local function ListSpec(targets)
    local items = {}
    for index, target in ipairs(targets) do items[index] = { target = target } end
    return { kind = "list", title = "Where it shows", caption = "Every part follows this page, or keeps its own shape",
        columns = 1, height = 30, make = ListRow, mark = PaintListRow, items = items }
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

-- After a setting or MSUF's frame shapes changed the family's settings show the groups in use and the preview
-- repaints; the look column refreshes itself.
local function Refresh(ui)
    if not ui.body:IsVisible() then return end
    local panel = ui.preview
    local stale = Stale(panel)
    if stale then FitSettings(ui.looks) end
    ui.looks:Refresh()
    if not stale then return end
    local family, _, lean = Shape.Global()
    if panel.family ~= family then
        panel.family = family
        P.SetTranslatedText(panel.text, Tr("Your UI with %s"):format(Tr(NAMES[family])))
        panel.title:SetWidth(math.ceil(panel.text:GetStringWidth()) + 24)
    end
    Scene.Paint(panel.scene, nil, nil, lean)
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
    FitSettings()
    ui.looks = Page.New(body, { id = ID, page = PAGE, scope = "Shapes, Whole UI", title = "One shape for your whole UI",
        caption = "Windows, buttons, bars and icons of every module. Square is the look you have today.",
        rows = { familyRow, settingsRow, ListSpec(Shape.Targets()) } })
    ui.preview = Preview(body)
    ui.looks.shapePreview = ui.preview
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
