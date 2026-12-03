local _, P = ...
-- The minimap preview's further elements (pattern v2 items 7 and 10; owner
-- review 2026-12-01): drawn and selectable like the canvas' own elements
-- (MinimapPreview.lua), with the handles MinimapPreviewMeta names.
--   Rings       the backdrop plate, the glow, the outer frame and the shadow
--               around the map, each a handle sized to what MinimapPreviewArt
--               and MinimapStyle drew. One picker under the map takes the
--               clicks between the map and the rings and selects the smallest
--               ring there, so every ring stays reachable.
--   Weather icon  with Weather display "Icon and text" the icon is a handle
--               of its own (its size grip); its drag moves the whole weather.
--   Shortcuts   the expansion shortcuts card beside the expansion button
--               (MSUF_Suite_QualityOfLife/MapLandingShortcuts.lua: TOPLEFT at
--               the button's BOTTOMRIGHT plus its offsets, its size, its look
--               in the module's QoL palette, MSUF_Suite/Core/QoLCardPalette.lua).
--   Day/night   WoW Forever's day/night ring on the rim, placed as
--               MSUF_Suite_Minimap/Elements.lua LayoutDiel places it, with the
--               game's living sky (MSUF_Suite/Core/MinimapSky.lua, the painter
--               of MSUF_Suite_Minimap/DielSky.lua): the game hour and weather.
--   Samples     the toolbar's sample switch (MinimapPreviewMeta.SAMPLES): a sample shows only while
--               it has something to show (Extras.SampleShown).
-- Built once with the canvas, painted with it; nothing runs per frame. The
-- sky's motion plays on the page's preview driver (Extras.Motion).
local Suite, T = P.Suite, P.T
local ID, QOL = "minimap", "mapLandingShortcuts"
local HANDLE_COLOR = { 0.30, 0.74, 1.00 }
local RINGS = { { "plate", "Backdrop" }, { "glow", "Glow" }, { "outerBorder", "Outer frame" }, { "shadow", "Shadow" } }
-- The direction LayoutDiel puts the ring in (Blizzard_Minimap/Camelot/Diel.lua).
local DIEL_X, DIEL_Y = 55, 86
-- WoW Forever's sky painter; nil on Retail, where the ring is never built.
local Sky = Suite.MinimapSky
local Extras = {}
P.MinimapPreviewExtras = Extras

local function HoverFill(button)
    local fill = button:CreateTexture(nil, "OVERLAY", nil, -1)
    fill:SetAllPoints(button)
    fill:SetColorTexture(HANDLE_COLOR[1], HANDLE_COLOR[2], HANDLE_COLOR[3], 0.18)
    fill:Hide()
    button._hoverFill = fill
end

-- A selectable element without offsets: a kit handle (selection, outline,
-- grips) that a click selects.
local function SelectOnly(ui, button, key, label)
    ui.BindHandle(button, key, label)
    ui.kit:Add(key, button, nil, nil, { select = false, clicks = { "LeftButtonUp" } })
end

------------------------------------------------------------------ rings
local function Pick(ui)
    local x, y = GetCursorPosition()
    local best, area
    for _, ring in ipairs(ui.rings) do
        local left, bottom, width, height
        if ring:IsShown() then left, bottom, width, height = P.PreviewResize.ScreenRect(ring) end
        if left and x >= left and x <= left + width and y >= bottom and y <= bottom + height
            and (not area or width * height < area) then
            best, area = ring, width * height
        end
    end
    return best
end

local function BuildRings(ui, level)
    ui.rings = {}
    for _, spec in ipairs(RINGS) do
        local ring = CreateFrame("Button", nil, ui.canvas)
        ring:SetFrameLevel(level)
        ring:SetPoint("CENTER", ui.map, "CENTER")
        HoverFill(ring)
        SelectOnly(ui, ring, spec[1], spec[2])
        -- The picker takes the clicks: rings overlap, the smallest one under the cursor wins.
        ring:EnableMouse(false)
        ring:Hide()
        ui.rings[#ui.rings + 1] = ring
    end
    local picker = CreateFrame("Button", nil, ui.canvas)
    picker:SetFrameLevel(level)
    picker:SetPoint("CENTER", ui.map, "CENTER")
    picker:EnableMouse(true)
    picker:RegisterForClicks("LeftButtonUp")
    picker:SetScript("OnClick", function()
        if P.Combat() then return end
        local ring = Pick(ui)
        if ring then ui.SelectElement(ring) else ui.ClearSelection() end
    end)
    picker:Hide()
    ui.ringPicker = picker
end

local function Shown(region) return region ~= nil and region:IsShown() == true end

-- Each ring as drawn now: shown, width, height.
local function RingSizes(art)
    local style, shadow = art.style, art.shadows[#art.shadows]
    local outer = art.outerDisc
    return {
        plate = { Shown(style.backdrop), style.backdrop:GetWidth(), style.backdrop:GetHeight() },
        glow = { Shown(style.glow), style.glow:GetWidth(), style.glow:GetHeight() },
        outerBorder = { Shown(outer) or Shown(art.outerEdges[1]), outer:GetWidth(), outer:GetHeight() },
        shadow = { Shown(shadow.disc) or Shown(shadow.edges[1]), shadow.disc:GetWidth(), shadow.disc:GetHeight() },
    }
end

local function PaintRings(ui)
    local sizes, maxW, maxH = RingSizes(ui.art), 0, 0
    for index, spec in ipairs(RINGS) do
        local ring, size = ui.rings[index], sizes[spec[1]]
        local width, height = tonumber(size[2]) or 0, tonumber(size[3]) or 0
        local shown = size[1] and width > 0 and height > 0
        ring:SetShown(shown == true)
        if shown then
            ring:SetSize(width, height)
            maxW, maxH = math.max(maxW, width), math.max(maxH, height)
        end
    end
    ui.ringPicker:SetShown(maxW > 0)
    if maxW > 0 then ui.ringPicker:SetSize(maxW, maxH) end
end

------------------------------------------------------------------ the weather icon
local function Item(list, key)
    for _, item in ipairs(list or {}) do
        if item.spec[1] == key then return item end
    end
end

-- A drag of the icon draws the whole weather text where it goes (the kit writes on release).
local function FollowWeather(ui, item, dx, dy)
    local point = item.anchor
    if not point then return end
    local scale = ui.art.scale or 1
    item.button:ClearAllPoints()
    item.button:SetPoint(point[1], point[2], point[3], (point[4] or 0) + dx * scale, (point[5] or 0) + dy * scale)
end

local function BuildWeatherIcon(ui)
    local item = Item(ui.textItems, "Weather")
    if not (item and item.icon) then return end
    local handle = CreateFrame("Button", nil, item.button)
    handle:SetFrameLevel(item.button:GetFrameLevel() + 1)
    handle:SetAllPoints(item.icon)
    HoverFill(handle)
    ui.BindHandle(handle, "infoWeatherIcon", "Weather")
    ui.AddHandle(handle, "infoWeatherIcon", function(_, dx, dy) FollowWeather(ui, item, dx, dy) end)
    handle:Hide()
    ui.weatherIcon = { handle = handle, item = item }
end

local function PaintWeatherIcon(ui, config)
    local icon = ui.weatherIcon
    if not icon then return end
    local item = icon.item
    local shown = item.button:IsShown() and item.icon:IsShown() and config.infoWeatherDisplay == Suite.MinimapWeatherDisplay.BOTH
    item.anchor = item.button:IsShown() and { item.button:GetPoint(1) } or nil
    icon.handle:SetShown(shown == true)
end

------------------------------------------------------------------ the expansion shortcuts card
local function BuildShortcuts(ui)
    local card = ui.Target("landingShortcuts", "Expansion shortcuts", 18, 18)
    card.fill = card:CreateTexture(nil, "BACKGROUND")
    card.fill:SetAllPoints(card)
    card.stripe = card:CreateTexture(nil, "BORDER")
    card.stripe:SetPoint("TOPLEFT", card, "TOPLEFT")
    card.stripe:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT")
    card.stripe:SetWidth(2)
    -- The runtime card's glyph: three ASCII periods, in every WoW font.
    card.glyph = T.Font(card, "GameFontHighlightSmall", "...", T.colors.text)
    card.glyph:SetPoint("CENTER", card, "CENTER", 0, 1)
    card:Hide()
    ui.shortcuts = card
end

-- Shown as the runtime shows it: the module on, one menu entry or more, the expansion button drawn.
local function ShortcutsWanted(folio)
    if not (folio and folio.button:IsShown() and P.Available(QOL) and P.Get(QOL, "enabled")) then return false end
    return P.Get(QOL, "showLandingPage") or P.Get(QOL, "showVault") or P.Get(QOL, "showJournal") or P.Get(QOL, "showMap")
end

local function PaintShortcuts(ui)
    local card, folio = ui.shortcuts, Item(ui.iconItems, "folio")
    local shown = ui.ShowLayer("landingShortcuts", ShortcutsWanted(folio) and true or false)
    card:SetShown(shown)
    if not shown then return end
    local scale, rules = ui.art.scale or 1, P.catalog[QOL].rules
    local size = (tonumber(P.Get(QOL, "size")) or rules.size.default) * scale
    card:SetSize(size, size)
    card:ClearAllPoints()
    card:SetPoint("TOPLEFT", folio.button, "BOTTOMRIGHT", (tonumber(P.Get(QOL, "offsetX")) or 0) * scale,
        (tonumber(P.Get(QOL, "offsetY")) or 0) * scale)
    local font = card.glyph:GetFont()
    if font then card.glyph:SetFont(font, math.max(6, 13 * scale), "OUTLINE") end
    -- The runtime card's colours: the module's look, an accent stripe and glyph.
    Suite.QoLCardPalette.PaintShortcuts(P.S.Config(QOL), card.fill, card.stripe, card.glyph)
end

------------------------------------------------------------------ the day/night ring (WoW Forever)
-- The ring is a handle above the sky's own frame: the sky (with its copy of Blizzard's ring) keeps the
-- ring's atlas size, as in the game, and the preview's zoom scales it.
local function BuildDayNight(ui)
    if not Suite.Client.isForever then return end
    local level = (tonumber((ui.canvas:GetFrameLevel())) or 0) + 5
    local holder = CreateFrame("Frame", nil, ui.canvas)
    holder:SetFrameLevel(level)
    holder:EnableMouse(false)
    local ring = CreateFrame("Button", nil, ui.canvas)
    ring:SetFrameLevel(level + 2)
    holder:SetPoint("CENTER", ring, "CENTER")
    ring.holder = holder
    HoverFill(ring)
    SelectOnly(ui, ring, "dayNight", "Day/night indicator")
    ring:Hide()
    holder:Hide()
    ui.dayNight = ring
end

-- The sky, once the ring first shows. The game clock has no event: a repeating engine timer of Sky.TICK
-- seconds repaints the sun and the colours (the runtime's minute tick) on the page's preview driver.
local function BuildSky(ring)
    local holder = ring.holder
    local sky = Sky.Build(holder)
    sky:SetFrameLevel(holder:GetFrameLevel() + 1)
    sky:Show()
    local clock = holder:CreateAnimationGroup()
    clock:SetLooping("REPEAT")
    clock:CreateAnimation("Animation"):SetDuration(Sky.TICK)
    clock:SetScript("OnLoop", function() Sky.Paint(sky) end)
    ring.sky, ring.clock = sky, clock
    return sky
end

local function AtlasWidth(atlas, fallback)
    local info = C_Texture.GetAtlasInfo(atlas)
    local width = Suite.Public(info) and type(info) == "table" and tonumber(info.width)
    return width and width > 0 and width or fallback
end

local function PaintDayNight(ui, config)
    local ring = ui.dayNight
    if not ring then return end
    local shown = ui.ShowLayer("dayNight", config.showDayNight == true and Sky.Available())
    ring:SetShown(shown)
    ring.holder:SetShown(shown)
    if not shown then return end
    local art, scale = ui.art, ui.art.scale or 1
    local width = AtlasWidth(Sky.RING_ATLAS, 52)
    ring:SetSize(width * scale, width * scale)
    ring.holder:SetSize(width, width)
    ring.holder:SetScale(scale)
    local length = math.sqrt(DIEL_X * DIEL_X + DIEL_Y * DIEL_Y)
    local ux, uy = DIEL_X / length, DIEL_Y / length
    local round = config.shape == Suite.MinimapShape.CIRCLE
    local reach = round and art.width / 2 or math.min(art.width / 2 / ux, art.height / 2 / uy)
    ring:ClearAllPoints()
    ring:SetPoint("CENTER", ui.map, "CENTER", ux * reach, uy * reach)
    -- As the runtime: a new size or weather lays the weather again and repaints; else the minute decides.
    local sky = ring.sky or BuildSky(ring)
    local resized = Sky.Size(sky, ring.holder)
    local weather = Sky.ReadWeather(sky)
    if resized or weather then Sky.ApplyWeather(sky, false) end
    Sky.Paint(sky, resized or weather)
end

-- The sky's motion on the page's preview driver (MinimapPreviewTools RefreshMotion): its minute clock,
-- and the weather's precipitation and lightning as in the game. Reduced motion shows the weather still.
function Extras.Motion(ui, motion)
    local ring = ui.dayNight
    local sky = ring and ring:IsShown() and ring.sky
    local far, near, flash
    if sky and not Suite.HostBridge.MenuReducedMotion() then far, near, flash = Sky.Motion(sky) end
    motion:Group("skyClock", sky and ring.clock or nil)
    motion:Group("skyFar", far)
    motion:Group("skyNear", near)
    motion:Group("skyFlash", flash)
end

------------------------------------------------------------------ samples
-- Switches the preview's sample (default, mouseover size, queued eye); the
-- selection stays, the grips follow the sample's sizes.
function Extras.SetSample(ui, sample)
    if P.Combat() or ui.sample == sample then return end
    ui.sample = sample
    ui.Paint()
end

-- Mouseover shows the real map size and lets the user resize it directly. The queue sample
-- requires an actual eye or group finder button to draw.
function Extras.SampleShown(ui, sample)
    if sample == "queued" then return ui.ActiveLayer("queueStatus") == true or ui.ActiveLayer("dungeon") == true end
    return true
end

------------------------------------------------------------------ build and paint
function Extras.Build(ui)
    local level = tonumber((ui.canvas:GetFrameLevel())) or 0
    BuildRings(ui, level + 1)
    BuildWeatherIcon(ui)
    BuildShortcuts(ui)
    BuildDayNight(ui)
end

-- After the canvas painted the map and its elements.
function Extras.Paint(ui, config)
    PaintRings(ui)
    PaintWeatherIcon(ui, config)
    PaintShortcuts(ui)
    PaintDayNight(ui, config)
end
