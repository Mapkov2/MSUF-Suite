local _, NS = ...
local Art = { WIDTH = 660, HEIGHT = 130 }
NS.AnnouncementArt = Art
-- Room for wrapped localized gains at the largest subtitle size.
Art.LEVEL_HEIGHT = 212

-- Indices match the announcement artStyle choices. Each part specifies its
-- top-left offset and size. Blizzard's tutorial and event toast atlases are
-- available on Retail and Forever.
local ARROWS = 2
local WAYFARER, LEVEL_LINES = 5, 6
local BRASS = "Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerCompass.tga"
local PANEL_INSET, PANEL_TOP, PANEL_BOTTOM = 65, 8, 11
local PANEL_WIDTH, PANEL_HEIGHT = Art.WIDTH - 2 * PANEL_INSET, Art.HEIGHT - PANEL_TOP - PANEL_BOTTOM
-- The panel the background fills and the frame outlines; the menu preview
-- places its click targets on it.
Art.PANEL = { x = PANEL_INSET, y = -PANEL_TOP, width = PANEL_WIDTH, height = PANEL_HEIGHT }
local DIVIDER = { 200, -75, 260, 1, alpha = .62 }
local STYLES = {
    { { 312.5, -12, 35, 2, alpha = .95 }, DIVIDER },
    {
        { 16, -38, 44, 44, alpha = .95, atlas = "NPE_ArrowRight" },
        { 600, -38, 44, 44, alpha = .95, atlas = "NPE_ArrowLeft" },
    },
    {
        { 97, -6, 466, 10, alpha = .90, atlas = "levelup-bar-gold" },
        { 97, -108, 466, 10, alpha = .90, atlas = "levelup-bar-gold" },
    },
    { { 120, -9, 420, 79, alpha = .45, atlas = "levelup-glow-gold" }, DIVIDER },
    {
        { 145, 3, 370, 23, alpha = 1, file = BRASS },
        { 167, -109, 326, 20, alpha = .88, file = BRASS },
    },
    { { 216, -68, 228, 1, alpha = .72 } },
}

-- frameStyle: Full box, Top and bottom lines, Corner brackets;
-- frameColorSource: Classic gold, Headline color, Custom color
-- (MSUF_Suite/Core/Catalog/HUD.lua).
local FRAME_BOX, FRAME_LINES, FRAME_CORNERS = 1, 2, 3
local FRAME_HEADLINE, FRAME_CUSTOM = 2, 3
local GOLD_R, GOLD_G, GOLD_B = .96, .81, .44
local CORNER_LENGTH = 24
-- Layout without settings (the menu preview of another HUD) draws nothing.
local HIDDEN = { showBoxArt = false, showFrame = false }
local CLEAN_LEVEL = { showFrame = false, artStyle = LEVEL_LINES }
-- colorStyle: Suite skin + default accents, Custom colors.
local CUSTOM_COLORS = 2
-- The headline color of each banner kind, and its setting under Custom colors.
local KIND_COLORS = {
    zone = { .96, .88, .67 }, quest = { .98, .79, .39 },
    achievement = { .88, .69, .41 }, level = { .47, .81, .98 },
    scenario = { .69, .58, .96 }, notice = { .66, .84, .98 },
}
local COLOR_KEYS = {
    zone = "zoneColor", quest = "questColor", achievement = "achievementColor",
    level = "levelColor", scenario = "scenarioColor", notice = "noticeColor",
}
-- The top of the headline and subtitle rows; the subtitle sits a little
-- further in than the headline.
local TITLE_TOP, SUBTITLE_TOP, SUBTITLE_PAD = -23, -84, 4

local function Text(parent, createFontString)
    local text = createFontString(parent, nil, "OVERLAY")
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    return text
end

-- The banner on parent: the runtime banner and the menu's sample draw the
-- same parts through the same functions, so the sample cannot drift.
function Art.Create(parent, createTexture, createFontString)
    createTexture = createTexture or parent.CreateTexture
    createFontString = createFontString or parent.CreateFontString
    local background = createTexture(parent, nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", PANEL_INSET, -PANEL_TOP)
    background:SetPoint("BOTTOMRIGHT", -PANEL_INSET, PANEL_BOTTOM)
    return { parent = parent, createTexture = createTexture, background = background, accents = {}, inset = 14, cleanLevel = false,
        border = {}, frameCount = 0, rings = {}, ringCount = 0, revision = 0,
        title = Text(parent, createFontString), subtitle = Text(parent, createFontString),
        biome = NS.AnnouncementBiomes and Text(parent, createFontString) or nil }
end

-- STYLE > Shapes (HUD): the panel's geometry, read on Art.Theme; nil while square.
local function PanelShape()
    local Shape = NS.Shape
    local family = Shape.Family("hud")
    return family ~= "square" and NS.Skin.GetWindowShape(family, Shape.Size("hud"), Shape.Lean("hud")) or nil
end

function Art.PaintBackground(art, r, g, b, opacity, texture)
    art.backgroundOpacity = opacity
    NS.PaintHUDBackground(art.background, texture, r, g, b, opacity, art.shape)
    art.background:SetShown(opacity > 0)
end

-- The frame's edges as top-left offset and size: the whole box, only its top
-- and bottom lines, or a bracket at each corner. Thicker lines grow inwards,
-- so a one pixel box is the frame the banner always had.
local function FrameParts(shape, thickness)
    local left, top = PANEL_INSET, -PANEL_TOP
    local right, bottom = left + PANEL_WIDTH - thickness, top - PANEL_HEIGHT + thickness
    if shape == FRAME_CORNERS then
        local arm, across = CORNER_LENGTH - thickness, right + thickness - CORNER_LENGTH
        return {
            { left, top, CORNER_LENGTH, thickness }, { left, top - thickness, thickness, arm },
            { across, top, CORNER_LENGTH, thickness }, { right, top - thickness, thickness, arm },
            { left, bottom, CORNER_LENGTH, thickness }, { left, bottom + arm, thickness, arm },
            { across, bottom, CORNER_LENGTH, thickness }, { right, bottom + arm, thickness, arm },
        }
    end
    local parts = { { left, top, PANEL_WIDTH, thickness }, { left, bottom, PANEL_WIDTH, thickness } }
    if shape ~= FRAME_LINES then
        parts[3] = { left, top - thickness, thickness, PANEL_HEIGHT - 2 * thickness }
        parts[4] = { right, top - thickness, thickness, PANEL_HEIGHT - 2 * thickness }
    end
    return parts
end

-- Headline color follows the last Art.Tint; until then the frame is gold.
local function FrameColor(art)
    if art.frameSource == FRAME_HEADLINE and art.tintR then return art.tintR, art.tintG, art.tintB end
    if art.frameRGB then return unpack(art.frameRGB) end
    return GOLD_R, GOLD_G, GOLD_B
end

local function PaintFrame(art)
    if art.frameCount == 0 and art.ringCount == 0 then return end
    local r, g, b = FrameColor(art)
    for index = 1, art.frameCount do art.border[index]:SetColorTexture(r, g, b, art.frameAlpha) end
    for index = 1, art.ringCount do art.rings[index]:SetVertexColor(r, g, b, art.frameAlpha) end
end

-- A shaped Full box: one ring of the panel's shape per pixel of thickness, inwards like the box's edges.
local function PlaceRings(art, count)
    for index = 1, count do
        local ring = art.rings[index]
        if not ring then
            ring = art.createTexture(art.parent, nil, "BORDER")
            art.rings[index] = ring
        end
        local inset = index - 1
        ring:ClearAllPoints()
        ring:SetPoint("TOPLEFT", PANEL_INSET + inset, -PANEL_TOP - inset)
        ring:SetSize(PANEL_WIDTH - 2 * inset, PANEL_HEIGHT - 2 * inset)
        NS.Skin.ShapeOwnedTexture(ring, art.shape, true)
        ring:Show()
    end
    for index = count + 1, #art.rings do art.rings[index]:Hide() end
    art.ringCount = count
end

local function PlaceFrame(art, shape, thickness)
    local rings = shape == FRAME_BOX and art.shape and thickness or 0
    PlaceRings(art, rings)
    local parts = (shape == 0 or rings > 0) and {} or FrameParts(shape, thickness)
    for index, part in ipairs(parts) do
        local edge = art.border[index]
        if not edge then
            edge = art.createTexture(art.parent, nil, "BORDER")
            art.border[index] = edge
        end
        local x, y, width, height = unpack(part)
        edge:ClearAllPoints()
        edge:SetPoint("TOPLEFT", x, y)
        edge:SetSize(width, height)
        edge:Show()
    end
    for index = #parts + 1, #art.border do art.border[index]:Hide() end
    art.frameCount = #parts
end

-- A config saved before the frame had its own switch hid the frame with the
-- artwork. Normalized profiles carry that over (the catalog's prepareConfig);
-- a config without the setting follows the artwork switch the same way.
local function LayoutFrame(art, config)
    local shown = config.showFrame
    if shown == nil then shown = config.showBoxArt ~= false end
    local shape = shown and (config.frameStyle or 1) or 0
    local thickness, alpha = config.frameThickness or 1, (config.frameOpacity or 48) / 100
    local source = config.frameColorSource or 1
    local custom = source == FRAME_CUSTOM and config.frameColor or nil
    if art.frameShape ~= shape or art.frameThickness ~= thickness or art.frameGeometry ~= art.shape then
        art.frameShape, art.frameThickness, art.frameGeometry = shape, thickness, art.shape
        PlaceFrame(art, shape, thickness)
        art.revision = art.revision + 1
    end
    if art.frameAlpha ~= alpha or art.frameSource ~= source or art.frameCustom ~= custom then
        art.frameAlpha, art.frameSource, art.frameCustom = alpha, source, custom
        art.frameRGB = custom and { NS.RGB(custom) } or nil
        art.revision = art.revision + 1
    end
    PaintFrame(art)
end

local function Available(index)
    local style = STYLES[index]
    if not style then return 1 end
    for _, part in ipairs(style) do
        if part.atlas and not C_Texture.GetAtlasInfo(part.atlas) then return 1 end
    end
    return index
end

-- One native pass over the upper ornament. The live banner and the
-- settings sample each allocate it only on their first celebration.
function Art.StopGleam(art)
    if art and art.gleam then
        art.gleam:Stop()
        art.light:Hide()
    end
end

function Art.PlayGleam(art, kind)
    if not art or art.style ~= WAYFARER or art.artOpacity <= 0 then return end
    if kind ~= "level" and kind ~= "quest" then return end
    if not art.gleam then
        local light = art.createTexture(art.parent, nil, "OVERLAY")
        light:SetTexture("Interface\\AddOns\\MSUF_Suite\\Media\\WayfarerGleam.tga")
        light:SetPoint("TOPLEFT", art.parent, "TOPLEFT", 85, 2)
        light:SetSize(112, 22)
        light:SetVertexColor(1, .83, .44)
        light:SetBlendMode("ADD")
        local pass = light:CreateAnimationGroup()
        local shift = pass:CreateAnimation("Translation")
        shift:SetOffset(378, 0)
        shift:SetDuration(1.05)
        local fade = pass:CreateAnimation("Alpha")
        fade:SetStartDelay(.79)
        fade:SetDuration(.26)
        fade:SetToAlpha(0)
        pass:SetScript("OnFinished", function() light:Hide() end)
        art.gleam, art.light, art.fade = pass, light, fade
    end
    art.fade:SetFromAlpha(art.artOpacity)
    art.light:SetAlpha(art.artOpacity)
    art.light:Show()
    art.gleam:Play()
end

-- art.revision changes with every visible change of the artwork or frame.
function Art.Layout(art, config)
    config = config or HIDDEN
    LayoutFrame(art, config)
    local requested = config.showBoxArt ~= false and (config.artStyle or 1) or 0
    local opacity = (config.artOpacity or 100) / 100
    if art.requested == requested and art.artOpacity == opacity then return end
    Art.StopGleam(art)
    art.requested, art.artOpacity = requested, opacity
    art.revision = art.revision + 1
    local show = requested ~= 0
    local style = show and Available(requested) or 0
    art.style, art.inset = style, style == ARROWS and 65 or 14
    if not show then
        for _, texture in ipairs(art.accents) do texture:Hide() end
        return
    end
    for index, part in ipairs(STYLES[style]) do
        local texture = art.accents[index]
        if not texture then
            texture = art.createTexture(art.parent, nil, "ARTWORK")
            art.accents[index] = texture
        end
        local x, y, width, height = unpack(part)
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", x, y)
        texture:SetSize(width, height)
        if part.atlas then
            texture:SetAtlas(part.atlas)
        elseif part.file then
            texture:SetTexture(part.file)
            texture:SetTexCoord(0, 1, 0, 1)
        end
        texture:SetAlpha((part.file or part.atlas) and part.alpha * opacity or 1)
        texture:Show()
    end
    for index = #STYLES[style] + 1, #art.accents do art.accents[index]:Hide() end
end

-- The headline color of the banner on show: it tints the plain accents and,
-- with Headline color, the frame.
function Art.Tint(art, r, g, b)
    art.tintR, art.tintG, art.tintB = r, g, b
    PaintFrame(art)
    local style = STYLES[art.style]
    if not style then return end
    if art.accentR then r, g, b = art.accentR, art.accentG, art.accentB end
    for index, part in ipairs(style) do
        local texture = art.accents[index]
        if part.atlas or part.file then
            if art.accentR then texture:SetVertexColor(r, g, b) texture.accentTinted = true
            elseif texture.accentTinted then texture:SetVertexColor(1, 1, 1) texture.accentTinted = nil end
        else
            if texture.accentTinted then texture:SetVertexColor(1, 1, 1) texture.accentTinted = nil end
            texture:SetColorTexture(r, g, b, part.alpha * art.artOpacity)
        end
    end
end

------------------------------------------------------------------ text
-- The offset settings of each text row: x moves right, y moves up.
local OFFSET_KEYS = { title = { "titleOffsetX", "titleOffsetY" }, subtitle = { "subtitleOffsetX", "subtitleOffsetY" },
    biome = { "biomeOffsetX", "biomeOffsetY" } }
Art.OFFSET_KEYS = OFFSET_KEYS

function Art.TextOffset(config, key)
    local keys = OFFSET_KEYS[key]
    return config[keys[1]] or 0, config[keys[2]] or 0
end

-- A text row ("title", "subtitle" or Forever's "biome") inside the artwork's
-- insets, moved by x and y. The menu preview draws a dragged row here before
-- it is saved. The biome row sits under the subtitle wherever that was moved.
function Art.PlaceText(art, key, x, y)
    local text, pad = art[key], art.inset + (key == "title" and 0 or SUBTITLE_PAD)
    local top
    if key == "biome" then
        top = art.biomeTop
    elseif art.cleanLevel then
        top = key == "subtitle" and -80 or -15
    else
        top = key == "subtitle" and SUBTITLE_TOP or TITLE_TOP
    end
    top = top + y
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", pad + x, top)
    text:SetPoint("TOPRIGHT", x - pad, top)
end

local function PlaceTexts(art, config)
    local tx, ty = Art.TextOffset(config, "title")
    local sx, sy = Art.TextOffset(config, "subtitle")
    local bx, by = Art.TextOffset(config, "biome")
    local biomeTop = SUBTITLE_TOP + sy - (config.subtitleSize or 16) - 1
    local placed = art.placed
    if placed and placed[1] == art.inset and placed[2] == tx and placed[3] == ty and placed[4] == sx
        and placed[5] == sy and placed[6] == bx and placed[7] == by and placed[8] == biomeTop then return end
    art.placed, art.biomeTop = { art.inset, tx, ty, sx, sy, bx, by, biomeTop }, biomeTop
    Art.PlaceText(art, "title", tx, ty)
    Art.PlaceText(art, "subtitle", sx, sy)
    if art.biome then Art.PlaceText(art, "biome", bx, by) end
    art.revision = art.revision + 1
end

-- Fonts, colors, background, artwork and text rows from the settings.
-- skin: the Suite skin's palette (GetColor, GetLook), nil while it is off.
function Art.UseCleanLevel(config, level)
    return level == true and config.levelClean ~= false
end

function Art.PrepareTheme(config, skin)
    local dark = not skin or not skin.GetLook or skin:GetLook() == "midnightDark"
    local theme = {
        font = NS.ResolveFont(config.font) or NS.GlobalFontPath(),
        titleSize = config.titleSize or 31, subtitleSize = config.subtitleSize or 16, biomeSize = config.biomeSize or 12,
        titleArgs = { NS.HUDTextArgs(config, "banner") }, subtitleArgs = { NS.HUDTextArgs(config, "subtitle") },
        opacity = (config.backgroundOpacity or (dark and 57 or 50)) / 100,
        texture = NS.HUDBackgroundPath(config.backgroundTexture),
        colors = KIND_COLORS,
    }
    if config.colorStyle == CUSTOM_COLORS then
        theme.background, theme.subtitle = { NS.RGB(config.backgroundColor) }, { NS.RGB(config.subtitleColor) }
        theme.colors = {}
        for kind, key in pairs(COLOR_KEYS) do theme.colors[kind] = { NS.RGB(config[key]) } end
    elseif skin then
        theme.background, theme.subtitle = { skin:GetColor("surface") }, { skin:GetColor("text") }
    else
        theme.background, theme.subtitle = { .02, .025, .035 }, { .91, .93, .96 }
    end
    return theme
end

function Art.Theme(art, config, skin, level, prepared)
    local theme = prepared or Art.PrepareTheme(config, skin)
    local clean = Art.UseCleanLevel(config, level)
    art.shape = PanelShape()
    if art.cleanLevel ~= clean then
        art.cleanLevel, art.placed = clean, nil
        art.subtitle:SetWordWrap(clean)
    end
    local setFont = NS.Suite.SetStyledFont
    setFont(art.title, theme.font, theme.titleSize + (clean and 6 or 0), unpack(theme.titleArgs, 1, 5))
    setFont(art.subtitle, theme.font, theme.subtitleSize, unpack(theme.subtitleArgs, 1, 5))
    -- The biome names carry their own colors; the dots between them take the subtitle's.
    if art.biome then
        setFont(art.biome, theme.font, theme.biomeSize, unpack(theme.subtitleArgs, 1, 5))
        art.biome:SetTextColor(unpack(theme.subtitle))
    end
    Art.Layout(art, clean and CLEAN_LEVEL or config)
    local r, g, b = unpack(theme.background)
    Art.PaintBackground(art, r, g, b, clean and 0 or theme.opacity, theme.texture)
    NS.PaintSurfaceGradient(art.parent, art.background, config, clean and 0 or theme.opacity)
    if art.background.surfaceEdges and (art.shape or art.gradientMask and art.gradientMask.active) then
        local e = art.background.surfaceEdges
        local first = not art.gradientMask
        art.gradientMask = NS.Skin.MaskOwnedWindow(art.parent, art.gradientMask, art.shape, e[1], e[2], e[4], e[8])
        if first and art.gradientMask then
            local mask = art.gradientMask.mask
            mask:ClearAllPoints()
            mask:SetAllPoints(art.background)
        end
    end
    if config.artAccentColor and config.artAccentColor ~= "" then
        art.accentR, art.accentG, art.accentB = NS.RGB(config.artAccentColor)
    else
        art.accentR = nil
    end
    art.subtitle:SetTextColor(unpack(theme.subtitle))
    art.theme = theme
    PlaceTexts(art, config)
end

-- The headline color of a banner kind; an unknown kind takes the zone's.
function Art.KindColor(config, kind, clean)
    if config.colorStyle == CUSTOM_COLORS then return NS.RGB(config[COLOR_KEYS[kind] or COLOR_KEYS.zone]) end
    if clean then return .99, .86, .60 end
    local color = KIND_COLORS[kind] or KIND_COLORS.zone
    return color[1], color[2], color[3]
end

-- WoW Forever's biome kinds by key (Catalog/HUD.lua) and the line of a
-- place's keys ("forest wasteland haunted"): each name in its color, joined
-- by middle dots; nil when no key is known. The samples show this place.
local BIOMES = {}
if NS.Client.isForever then
    for _, kind in ipairs(NS.AnnouncementBiomes) do BIOMES[kind[1]] = kind end
end
Art.SAMPLE_BIOMES = "forest wasteland haunted"

function Art.BiomeLine(config, keys)
    local line
    for key in keys:gmatch("%S+") do
        local kind = BIOMES[key]
        if kind then
            local name = "|cff" .. (config[kind[2]] or kind[4]) .. NS.Text(kind[3]) .. "|r"
            line = line and line .. " \194\183 " .. name or name
        end
    end
    return line
end

-- One banner: its texts, the headline in its kind's color, which also tints
-- the plain accents and a headline-colored frame. biomes: the place's biome
-- keys, shown under a zone banner while the biome line is on (Forever).
function Art.Show(art, config, kind, title, subtitle, biomes)
    local r, g, b
    local theme = art.theme
    if not theme then
        r, g, b = Art.KindColor(config, kind, art.cleanLevel)
    elseif art.cleanLevel and theme.colors == KIND_COLORS then
        r, g, b = .99, .86, .60
    else
        r, g, b = unpack(theme.colors[kind] or theme.colors.zone)
    end
    art.title:SetText(title)
    art.title:SetTextColor(r, g, b)
    art.subtitle:SetText(subtitle or "")
    art.title:Show()
    art.subtitle:SetShown(subtitle ~= nil and subtitle ~= "")
    if art.biome then
        local line = kind == "zone" and biomes and config.showBiome ~= false and Art.BiomeLine(config, biomes) or nil
        art.biome:SetText(line or "")
        art.biome:SetShown(line ~= nil)
    end
    Art.Tint(art, r, g, b)
end

-- PLAYER_LEVEL_UP delivers deltas in this order on both clients, with Spirit
-- appended on Forever. Keep only public, positive gains on the queued item.
local function Positive(value)
    if NS.Finite(value) and value > 0 then return value end
end

function Art.LevelGains(health, power, talents, _, strength, agility, stamina, intellect, spirit)
    return {
        health = Positive(health), power = Positive(power), talents = Positive(talents),
        strength = Positive(strength), agility = Positive(agility), stamina = Positive(stamina),
        intellect = Positive(intellect), spirit = Positive(spirit),
    }
end

local function Gain(parts, value, label)
    if value then
        parts[#parts + 1] = ("+%d %s"):format(value, label)
    end
end

function Art.LevelDetails(config, gains)
    local main, attributes = {}, {}
    if config.levelHealth ~= false then Gain(main, gains.health, HEALTH or NS.Text("Health")) end
    if config.levelPower ~= false then Gain(main, gains.power, NS.Text("Resource")) end
    if config.levelTalents ~= false then
        local talents = gains.talents
        if talents == 1 then
            main[#main + 1] = NS.Text("1 new talent point")
        elseif talents then
            main[#main + 1] = NS.Text("%d new talent points"):format(talents)
        end
    end
    if config.levelAttributes == true then
        Gain(attributes, gains.strength, SPELL_STAT1_NAME or NS.Text("Strength"))
        Gain(attributes, gains.agility, SPELL_STAT2_NAME or NS.Text("Agility"))
        Gain(attributes, gains.stamina, SPELL_STAT3_NAME or NS.Text("Stamina"))
        Gain(attributes, gains.intellect, SPELL_STAT4_NAME or NS.Text("Intellect"))
        Gain(attributes, gains.spirit, SPELL_STAT5_NAME or NS.Text("Spirit"))
    end
    local primary, secondary = table.concat(main, "  -  "), table.concat(attributes, "  -  ")
    if primary == "" then
        if secondary == "" and config.levelClean == false then return NS.Text("LEVEL UP") end
        return secondary
    end
    return secondary == "" and primary or primary .. "\n" .. secondary
end

-- Nothing of the banner shows (the menu preview of another HUD).
function Art.Clear(art)
    Art.Layout(art)
    art.background:Hide()
    if art.background.surfaceBits then NS.HideSurfaceEdges(art.background) end
    art.title:Hide()
    art.subtitle:Hide()
    if art.biome then art.biome:Hide() end
end
