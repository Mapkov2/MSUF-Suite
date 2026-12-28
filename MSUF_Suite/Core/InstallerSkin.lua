local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end

-- The setup's choice of a look for windows: the preset's own, one of the Skinning page's looks or Blizzard's windows.
-- Every choice is a small painted window, the chosen one also a large one over the preview.
local Skins = {}
Suite.InstallerSkin = Skins
local Text, A = Suite.Text, Suite.InstallerAppearance
-- Kept in the profile's resetPreset.skin (Presets.ResetSelection, Profiles.lua).
Skins.BLIZZARD = "blizzard"
local CHOICES = { { nil, "As in preset" }, { "midnightDark", "Midnight Dark" }, { "midnight", "Midnight Blue" },
    { "cleanModern", "Clean Modern" }, { "classColor", "Class Style" }, { "foreverGlass", "MSUF Forever Glass" },
    { "modernUI2010", "ModernUI2010" }, { Skins.BLIZZARD, "Blizzard's windows" } }
-- Blizzard's dark stone, metal edge, gold titles and red buttons.
local METAL, GOLD = { .55, .48, .36, 1 }, { 1, .82, 0, 1 }
local NATIVE = { theme = { iconBorderStyle = "quality", colors = { background = { .1, .09, .08, .96 }, border = METAL,
    surface = { .05, .045, .04, .9 }, rim = { .33, .29, .23, 1 }, title = GOLD, text = { 1, 1, 1, 1 },
    muted = { .75, .7, .6, 1 }, accent = GOLD, buttonFill = { .4, .05, .03, 1 }, buttonBorder = METAL, iconBorder = METAL } },
    geometry = { family = "round", radius = 6, border = 2, controlShape = "round" } }
-- Icon, name and quality color.
local ITEMS = { { 135274, "Iron Blade", { .12, 1, 0, 1 } }, { 133770, "Old Cape", { 0, .55, 1, 1 } },
    { 132679, "Silk Robe", { .76, .28, 1, 1 } }, { 134952, "Oak Shield", { 1, 1, 1, 1 } },
    { 133345, "Rune Ring", { 0, .55, 1, 1 } },
    { "Interface\\Icons\\INV_Helmet_01", "Crystalline Helm", { .12, 1, 0, 1 } } }
local TABS = { "Stats", "Titles", "Sets" }

-- The skin engine paints the shapes; nil while its addon is off.
local function Engine()
    if not Suite.Client.AddOnEnabled("MSUF_Suite_Skin") or not Suite.Skin.EnsureEngine() then return end
    return Suite.Skin.LoadedEngine()
end

function Skins.Label(skin)
    for _, choice in ipairs(CHOICES) do if choice[1] == skin then return Text(choice[2]) end end
end

------------------------------------------------------------------ painting
-- A picture draws its parts in one order, so a later paint takes the same ones again.
local function Texture(canvas, level, x, y, width, height)
    canvas.at = canvas.at + 1
    local texture = canvas.parts[canvas.at]
    if not texture then
        texture = PixelLayoutRegion(canvas:CreateTexture(nil, "ARTWORK", nil, level))
        texture:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -y)
        texture:SetSize(width, height)
        canvas.parts[canvas.at] = texture
    end
    return texture
end

local function Fill(canvas, level, x, y, width, height, color)
    Texture(canvas, level, x, y, width, height):SetColorTexture(unpack(color))
end

local function Words(canvas, size, x, y, width, height, text, color)
    canvas.at = canvas.at + 1
    local label = canvas.parts[canvas.at]
    if not label then
        label = A.Text(canvas, size, x, y, width, height)
        label:SetWordWrap(false)
        label:SetJustifyV("MIDDLE")
        label:SetText(text)
        canvas.parts[canvas.at] = label
    end
    A.Tint(label, color)
    return label
end

-- A panel in the look's own corners and edge; control: a button's shape.
local function Plate(canvas, level, x, y, width, height, fill, edge, opacity, control)
    local geometry, painter = canvas.look.geometry, canvas.engine.Geometry
    local shape = painter.Resolve({ shape = control and geometry.controlShape or geometry.family, border = geometry.border,
        radius = math.min(geometry.radius, height < 60 and 4 or 12), pillHeight = height })
    for part = 1, 2 do
        local texture, asset, color = Texture(canvas, level + part - 1, x, y, width, height), shape.fill, fill
        if part == 2 then asset, color = shape.edge, edge end
        texture:SetShown(asset ~= nil)
        if asset then
            painter.ConfigureShape(texture, asset, shape)
            texture:SetVertexColor(color[1], color[2], color[3], (color[4] or 1) * (opacity or 1))
        end
    end
end

local function Icon(canvas, x, y, size, item, theme)
    Fill(canvas, -4, x, y, size, size, theme.iconBorderStyle == "quality" and item[3] or theme.colors.iconBorder or theme.colors.border)
    local icon = Texture(canvas, -3, x + 1, y + 1, size - 2, size - 2)
    icon:SetTexture(item[1])
    icon:SetTexCoord(.08, .92, .08, .92)
end

local function Small(canvas, theme, colors)
    Plate(canvas, -8, 0, 0, 132, 66, colors.background, colors.border, theme.shellOpacity)
    Fill(canvas, -4, 8, 7, 38, 4, colors.title)
    Fill(canvas, -4, 118, 6, 6, 6, colors.accent)
    Fill(canvas, -4, 2, 16, 128, 1, colors.border)
    for index = 1, 4 do
        local x, y = 8 + (index - 1) % 2 * 59, 20 + math.floor((index - 1) / 2) * 16
        Plate(canvas, -6, x, y, 57, 14, colors.surface, colors.rim, theme.panelOpacity)
        Icon(canvas, x + 2, y + 2, 10, ITEMS[index], theme)
        Fill(canvas, -4, x + 16, y + 6, index % 2 == 1 and 34 or 26, 3, colors.text)
    end
    for index = 1, 3 do
        local x = 8 + (index - 1) * 34
        Fill(canvas, -6, x, 53, 32, 9, index == 1 and colors.accent or colors.buttonBorder)
        Fill(canvas, -5, x + 1, 54, 30, 7, colors.buttonFill)
    end
end

local function Large(canvas, theme, colors)
    Plate(canvas, -8, 0, 0, 420, 286, colors.background, colors.border, theme.shellOpacity)
    Words(canvas, 17, 16, 6, 340, 30, Text("Character"), colors.title)
    Words(canvas, 17, 390, 6, 20, 28, "x", colors.accent)
    Fill(canvas, -4, 2, 40, 416, 1, colors.border)
    for index, item in ipairs(ITEMS) do
        local x, y = 14 + (index - 1) % 2 * 199, 52 + math.floor((index - 1) / 2) * 60
        Plate(canvas, -6, x, y, 193, 54, colors.surface, colors.rim, theme.panelOpacity)
        Icon(canvas, x + 7, y + 7, 40, item, theme)
        Words(canvas, 14, x + 56, y + 8, 130, 20, Text(item[2]), item[3])
        Words(canvas, 12, x + 56, y + 28, 130, 18, tostring(626 + index * 3), colors.muted)
    end
    for index, name in ipairs(TABS) do
        local x, on = 14 + (index - 1) * 104, index == 1
        Plate(canvas, -6, x, 242, 98, 30, colors.buttonFill, on and colors.accent or colors.buttonBorder, theme.controlOpacity, true)
        Words(canvas, 13, x + 4, 242, 90, 30, Text(name), on and colors.accent or colors.text):SetJustifyH("CENTER")
    end
end

local function Canvas(parent, x, y, width, height)
    local canvas = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    canvas:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    canvas:SetSize(width, height)
    canvas.parts, canvas.look = {}, false
    return canvas
end

local function Draw(canvas, engine, look, paint)
    if canvas.look == look then return end
    canvas.engine, canvas.look, canvas.at = engine, look, 0
    paint(canvas, look.theme, look.theme.colors)
end

-- What Install would give the windows, without touching the skin in use.
local function Look(engine, tile, state)
    local key = tile.skin or state.layout .. ":" .. (state.look or "")
    if tile.key == key then return tile.look end
    local look = tile.skin == Skins.BLIZZARD and NATIVE or nil
    if tile.skin and not look then look = { theme = {}, geometry = {} }
    elseif not look then look = engine.ProfileIO.PrepareProfile(Suite.Presets.Layout(state.layout, "Skin")) end
    local style = tile.skin or state.look
    if look and look ~= NATIVE and style then engine.Theme.StyleProfile(look, style) end
    tile.key, tile.look = key, look and { theme = look.theme, geometry = look.geometry } or false
    return tile.look
end

------------------------------------------------------------------ the step
local function Tile(page, index, choose)
    local skin = CHOICES[index][1]
    local tile = A.Tile(page, A.PAD + (index - 1) % 2 * 200, 150 + math.floor((index - 1) / 2) * 121, 192, 113,
        function() choose(skin) end)
    tile.skin, tile.key, tile.look = skin or false, false, false
    tile.back = PixelLayoutRegion(tile:CreateTexture(nil, "BORDER"))
    tile.back:SetPoint("TOPLEFT", tile, "TOPLEFT", 3, -3)
    tile.back:SetSize(186, 82)
    tile.back:SetVertexColor(.9, .9, .9)
    tile.canvas = Canvas(tile, 30, 11, 132, 66)
    tile.title = A.Text(tile, 14, 10, 86, 172, 26, "soft")
    tile.title:SetJustifyV("MIDDLE")
    tile.title:SetWordWrap(false)
    tile.title:SetText(Text(CHOICES[index][2]))
    return tile
end

-- choose(skin): nil for the preset's own look.
function Skins.Build(window, page, choose)
    window.skins = {}
    for index = 1, #CHOICES do window.skins[index] = Tile(page, index, choose) end
    -- The large window lies over the preview, which takes no clicks below it.
    local stage = CreateFrame("Frame", nil, page)
    stage:SetPoint("TOPLEFT", page, "TOPLEFT", A.RAIL, -A.HEAD)
    stage:SetSize(A.STAGE_WIDTH - 1, A.STAGE_HEIGHT)
    stage:SetFrameLevel(window.layoutPreview.canvas:GetFrameLevel() + 140)
    stage:EnableMouse(true)
    stage.dim = stage:CreateTexture(nil, "BACKGROUND")
    stage.dim:SetAllPoints(stage)
    stage.dim:SetColorTexture(0, 0, 0, .55)
    stage.canvas = Canvas(stage, 190, 82, 420, 286)
    window.skinStage = stage
end

-- state: skin, layout and look. -> title and text of the dock
function Skins.Paint(window, state)
    local engine, look = Engine(), nil
    for _, tile in ipairs(window.skins) do
        local chosen = tile.skin == (state.skin or false)
        A.Style(tile, chosen and engine ~= nil)
        A.Tone(tile.title, chosen and "text" or "soft")
        A.Enable(tile, engine ~= nil)
        Suite.InstallerGallery.Picture(tile.back, state.layout, 186 / 82)
        local own = engine and Look(engine, tile, state) or nil
        tile.canvas:SetShown(own ~= nil)
        if own then Draw(tile.canvas, engine, own, Small) end
        if chosen then look = own end
    end
    window.skinStage:SetShown(look ~= nil)
    if look then Draw(window.skinStage.canvas, engine, look, Large) end
    if not engine then
        return Text("Skinning is off"),
            Text("The Suite skin engine did not load. Check that \"MSUF Suite - Skinning\" is on and up to date in the AddOn list, then reload.")
    end
    local preset = engine.LookPresets[state.skin]
    return Skins.Label(state.skin), Text(preset and preset.description
        or state.skin and "Blizzard's windows keep their own look." or "The windows match the colors of the preset.")
end
