local _, P = ...
-- Minimap page preview, the drawing: the element tables, the samples and the
-- mirrored native art, and the painters of texts, icons, artwork edges and
-- map controls. MinimapPreview.lua builds the selectable canvas on top.
local Suite, S, Tr = P.Suite, P.S, P.Tr
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ANCHORS, ROWS = Suite.AnchorPoints, Suite.MinimapRowGeometry
local OUTLINES = { "", "OUTLINE", "THICKOUTLINE", "MONOCHROME,OUTLINE" }
-- Catalog defaults stand in for settings missing from a partial config.
local TEXT_ANCHOR, WEATHER, BOX = Suite.MinimapTextAnchor, Suite.MinimapWeatherDisplay, Suite.MinimapTextBox
local LANDING, LANDING_ICON, ZOOM = Suite.MinimapLanding, Suite.MinimapLandingIcon, Suite.MinimapZoomButtons
local ROTATE, MinimapStyle = Suite.MinimapRotate, Suite.MinimapStyle
local RULES, Native = P.catalog.minimap.rules, Suite.MinimapElements
local Data = { MIN_TEXT_HEIGHT = 18 }
P.MinimapPreviewData = Data
local TEXTS, ICONS, ICON_KEYS

-- { name, sample text, key } of every info text.
function Data.Texts()
    if TEXTS then return TEXTS end
    TEXTS = {
        { "Clock", "12:34", "clock" }, { "FPS", "60 FPS", "fps" }, { "Latency", "23 ms", "latency" },
        { "Coordinates", "42.1, 56.7", "coordinates" }, { "Durability", "100%", "durability" },
        { "Location", "Current zone", "location" }, { "Weather", "Clear sky", "weather" },
        { "Difficulty", "5H", "difficulty" }, { "CalendarDay", "12", "calendarDay" },
    }
    return TEXTS
end
-- { key, label, section, visibility setting (false: native state), layer, atlas, file }
function Data.Icons()
    if ICONS then return ICONS end
    ICONS = {
        { "dungeon", "Group finder", "dungeon", "dungeonButton", "blizzard", "groupfinder-eye-single" },
        { "queueStatus", "Queue status", "elements", "queueStatusEnabled", "blizzard", "groupfinder-eye-single", nil, "QueueStatus" },
        { "tracking", "Tracking", "elements", "showTracking", "blizzard", "ui-hud-minimap-tracking-up", "Interface\\Minimap\\Tracking\\None" },
        { "calendar", "Calendar", "elements", "showCalendar", "blizzard", MinimapStyle.calendarAtlas, "Interface\\Calendar\\UI-Calendar-Button" },
        { "mail", "Mail", "elements", "showMail", "blizzard", "ui-hud-minimap-mail-up", "Interface\\Minimap\\Tracking\\Mailbox" },
        { "crafting", "Crafting", "elements", "showCrafting", "blizzard", "UI-HUD-Minimap-CraftingOrder-Up", "Interface\\Icons\\INV_Hammer_20" },
        { "compartment", "Compartment", "elements", "showCompartment", "blizzard", "ui-hud-minimap-button", "Interface\\Buttons\\UI-OptionsButton" },
        { "externalEvent", "External event", "elements", false, "blizzard", nil, "Interface\\Icons\\Spell_nature_timestop", "ExternalEvent" },
        { "difficulty", "Difficulty", "elements", "showDifficulty", "blizzard", nil, "Interface\\GroupFrame\\UI-Group-LeaderIcon" },
        { "folio", "Expansion button", "landing", "showLanding", "folio", "GarrLanding-MinimapIcon-Alliance-Up", "Interface\\Icons\\INV_Misc_Book_09" },
        { "drawer", "Addon drawer", "addons", "collectButtons", "addons" },
    }
    if not Suite.Client.isForever then
        ICONS[#ICONS + 1] = { "portals", "Dungeon portals", "portals", false, "portals", nil,
            "Interface\\Icons\\Spell_Arcane_TeleportStormWind" }
        ICONS[#ICONS + 1] = { "specialization", "Minimap specialization menu", "specialization", "specButton",
            "specialization", nil, "Interface\\Icons\\INV_Misc_QuestionMark" }
    end
    ICON_KEYS = {}
    for _, spec in ipairs(ICONS) do ICON_KEYS[spec[1]] = true end
    return ICONS
end
local ORNAMENT_EDGES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }

local function Clamp(value, low, high) return math.max(low, math.min(high, value)) end
-- Secret-safe readers from MSUF_Suite (always loaded, also without the runtime).
local Public, PublicNumber = Suite.Public, Suite.Number
local function Tint(texture, r, g, b, a) texture:SetColorTexture(r, g, b, a) end
local PlayerClassColor = P.MinimapPlayerClassRGB

------------------------------------------------------------------ samples and native art
local function Sample(name, config)
    if name == "Weather" then
        return Suite.MinimapStyle.WeatherContent(config, 0)
    end
    if name == "Clock" then return P.MinimapPreviewExtras.ClockSample(config) end
    if name == "Location" then
        local text = Suite.MinimapStyle.LocationContent(config, GetZoneText(), GetSubZoneText(), GetMinimapZoneText())
        return text ~= "--" and text or Suite.Text("Current zone")
    end
    if name == "Durability" then
        return (config.infoDurabilityIcon and "|TInterface\\Durability\\UI-Durability-Icons:12:10|t " or "")
            .. (config.infoDurabilityMode == Suite.MinimapDurabilityMode.COMBINED and "94%" or "82%")
    end
    -- The live texts' formats (Minimap/Info.lua), in the reader's language.
    if name == "FPS" then return Tr("%d FPS"):format(60) end
    if name == "Latency" then
        local mode = Suite.MinimapLatencySource
        local text = Tr("%d ms"):format(config.infoLatencySource == mode.HOME and 14 or 23)
        return config.infoLatencySource == mode.BOTH and "14 / " .. text or text
    end
    for _, spec in ipairs(TEXTS) do
        if spec[1] == name then return spec[2] end
    end
    return name
end

-- GetAtlasInfo returns nil for an atlas this client does not have.
local function SetIcon(texture, atlas, path)
    if atlas then
        local info = C_Texture.GetAtlasInfo(atlas)
        if Public(info) and info then
            texture:SetAtlas(atlas)
            return
        end
    end
    texture:SetTexture(path or WHITE)
end

local function EffectiveScale(region)
    local scale = region:GetEffectiveScale()
    return PublicNumber(scale) and scale > 0 and scale or 1
end

-- Centers are reported in each region's own effective coordinate space.
local function PlaceRegion(target, source, frame, scale, ratio)
    local fx, fy = frame:GetCenter()
    local sx, sy = source:GetCenter()
    local x = PublicNumber(fx) and PublicNumber(sx) and (sx * ratio - fx) * scale or 0
    local y = PublicNumber(fy) and PublicNumber(sy) and (sy * ratio - fy) * scale or 0
    target:ClearAllPoints()
    target:SetPoint("CENTER", target:GetParent(), "CENTER", x, y)
end

local function RegionShown(region)
    if not region or Suite.Safety.IsForbidden(region) then return false end
    local shown = region:IsShown()
    return Public(shown) and shown == true
end

local function CopyArtwork(target, source)
    local atlas = source:GetAtlas()
    if Public(atlas) and type(atlas) == "string" and atlas ~= "" then
        target:SetAtlas(atlas)
    else
        local file = source:GetTexture()
        if not Public(file) or type(file) ~= "string" and type(file) ~= "number" then return false end
        target:SetTexture(file)
        target:SetTexCoord(0, 1, 0, 1)
    end
    -- GetTexCoord always returns four (x, y) pairs, even for an uncropped atlas.
    local ulx, uly, llx, lly, urx, ury, lrx, lry = source:GetTexCoord()
    if PublicNumber(ulx) and PublicNumber(uly) and PublicNumber(llx) and PublicNumber(lly)
        and PublicNumber(urx) and PublicNumber(ury) and PublicNumber(lrx) and PublicNumber(lry) then
        target:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
    end
    local r, g, b, a = source:GetVertexColor()
    if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) and Public(a) then
        target:SetVertexColor(r, g, b, type(a) == "number" and a or 1)
    else
        target:SetVertexColor(1, 1, 1, 1)
    end
    local alpha = source:GetAlpha()
    target:SetAlpha(PublicNumber(alpha) and alpha or 1)
    local desaturation = source:GetDesaturation()
    target:SetDesaturation(PublicNumber(desaturation) and desaturation or 0)
    return true
end

local function CopyNativeTexture(target, source, frame, scale)
    if RegionShown(source) then
        local width, height = source:GetSize()
        if PublicNumber(width) and PublicNumber(height) and width > 0 and height > 0 and CopyArtwork(target, source) then
            local ratio = EffectiveScale(source) / EffectiveScale(frame)
            target:SetSize(width * ratio * scale, height * ratio * scale)
            PlaceRegion(target, source, frame, scale, ratio)
            target:Show()
            return true
        end
    end
    target:Hide()
    return false
end

local function CopyNativeText(target, source, frame, scale)
    if not RegionShown(source) then
        target:Hide()
        return
    end
    local text = Suite.PublicText(source:GetText())
    if not text then
        target:Hide()
        return
    end
    local ratio = EffectiveScale(source) / EffectiveScale(frame)
    local font, size, flags = source:GetFont()
    if Public(font) and PublicNumber(size) and Public(flags) and type(font) == "string" then
        target:SetFont(font, math.max(1, size * ratio * scale), flags)
    end
    target:SetText(text)
    local r, g, b, a = source:GetTextColor()
    if PublicNumber(r) and PublicNumber(g) and PublicNumber(b) and Public(a) then
        target:SetTextColor(r, g, b, type(a) == "number" and a or 1)
    end
    PlaceRegion(target, source, frame, scale, ratio)
    target:Show()
end

local function RowPosition(rowIndex, index, config, prefix)
    local row = ROWS[rowIndex] or ROWS[1]
    local distance = (config.elementDistance or 0) + (config.borderSize or 0)
    local step = (config.elementSize or RULES.elementSize.default) + (config.elementSpacing or 0)
    return row[1], row[2], row[3] * distance + row[5] * index * step + (config[prefix .. "X"] or 0),
        row[4] * distance + row[6] * index * step + (config[prefix .. "Y"] or 0)
end

local function TextPosition(anchor, x, y, border)
    if anchor == TEXT_ANCHOR.ABOVE then return "BOTTOM", "TOP", x, y + border end
    if anchor == TEXT_ANCHOR.BELOW then return "TOP", "BOTTOM", x, y - border end
    local point = ANCHORS[anchor] or "CENTER"
    return point, point, x, y
end

------------------------------------------------------------------ offsets
-- Setting prefix of a preview element's X/Y offsets (nil: not movable).
local function OffsetPrefix(key)
    if not key then return nil end
    if key == "dayNight" then return "buttonDayNight" end
    if key == "infoWeatherIcon" then return "infoWeather" end
    if key:find("^info") then return key end
    if key == "folio" then return "landing" end
    if key == "dungeon" or key == "queueStatus" then return key end
    if key == "portals" then return "portal" end
    if key == "specialization" then return "spec" end
    if key == "difficulty" then return "difficultyButton" end
    if key == "drawer" or key == "zoomIn" or key == "zoomOut" or key == "zoomGroup" then return key end
    if key == "ornament" or key:find("^ornament_") then return "style" end
    if ICON_KEYS[key] then return "button" .. key:sub(1, 1):upper() .. key:sub(2) end
end

local function OffsetKeys(key)
    if key == "map" then return "x", "y" end
    local prefix = OffsetPrefix(key)
    if prefix then return prefix .. "X", prefix .. "Y" end
end

------------------------------------------------------------------ painting
-- The difficulty sample ("5H") is heroic, the second tier of the live text's colours.
local SAMPLE_DIFFICULTY_TIER = 2
local function TextColor(config, name, prefix)
    if name == "Difficulty" and config.infoDifficultyColors then
        return Suite.MinimapDifficultyColors[SAMPLE_DIFFICULTY_TIER]
    end
    return config[prefix .. "Color"] or "ffffff"
end

local function TextContent(config, name, prefix, passive)
    local wanted = config[prefix] == true
    if wanted and not passive and S.MinimapInfoPreviewSource and not P.MinimapPreviewExtras.TrialText(config, name) then
        local shown, text, color, texture, invite = S.MinimapInfoPreviewSource(name)
        if shown == true and text then return shown, text, color, texture, invite end
        if shown == false then wanted = false end
    end
    return wanted
end

local function TextHeight(config, name, size)
    if name == "Weather" then return Suite.MinimapStyle.WeatherHeight(config) end
    if name == "Location" then return size * Suite.MinimapStyle.LocationLines(config) end
    if name == "Clock" then return size * MinimapStyle.ClockLines(config) end
    return size
end

local function PlaceTextDecorations(item, justify, size, width, scale, invite)
    local box = item.box
    local x = justify == "LEFT" and -4 or justify == "RIGHT" and 4 or 0
    box:ClearAllPoints()
    box:SetPoint(justify, item.button, justify, x * scale, 0)
    box:SetWidth(math.max(size * scale, width + 8 * scale))
    local mark = item.invite
    if not mark then return end
    mark:SetShown(invite == true)
    if not invite then return end
    mark:SetSize(size * scale, size * scale)
    mark:ClearAllPoints()
    if justify == "RIGHT" then
        mark:SetPoint("RIGHT", item.button, "RIGHT", -width - 2 * scale, 0)
    elseif justify == "LEFT" then
        mark:SetPoint("LEFT", item.button, "LEFT", width + 2 * scale, 0)
    else
        mark:SetPoint("LEFT", item.button, "CENTER", width / 2 + 2 * scale, 0)
    end
end

local function StylePreviewText(label, config, prefix, size, scale)
    local path = Suite.ResolveFont(config[prefix .. "Font"] or "")
    P.StylePreviewFont(label, path, math.max(1, size * scale), OUTLINES[config[prefix .. "Outline"]] or "OUTLINE",
        config[prefix .. "Rendering"], config[prefix .. "Shadow"],
        config[prefix .. "ShadowOpacity"], (config[prefix .. "ShadowDistance"] or 1) * scale)
end

local function LayoutTextLabels(item, config, prefix, text, justify, width, size, height, scale)
    local label = item.label
    StylePreviewText(label, config, prefix, size, scale)
    if item.clockSecond then
        StylePreviewText(item.clockSecond, config, prefix, size, scale)
        MinimapStyle.LayoutClock(item, config, width, justify, scale)
        MinimapStyle.SetClockText(item, text)
        return
    end
    label:ClearAllPoints()
    label:SetPoint(justify, item.button, justify)
    label:SetSize(width, (height + 8) * scale)
    label:SetJustifyH(justify)
    label:SetText(text)
    if prefix == "infoLocation" then MinimapStyle.FitLocation(item, config, width, size, scale, StylePreviewText) end
end

local function PaintText(ui, config, item, measure)
    local name, prefix = item.spec[1], "info" .. item.spec[1]
    local on, sample, liveColor, texture, invite = TextContent(config, name, prefix, ui.passive)
    local layer = name == "Difficulty" and "difficultyText" or item.spec[3]
    local shown = ui.ShowLayer(layer, on)
    local button = item.button
    if not measure then button:SetShown(shown) end
    if not shown then return end
    local size = config[prefix .. "Size"] or 12
    local contentHeight = TextHeight(config, name, size)
    local fieldWidth = config[prefix .. "Width"] or 100
    if name == "Weather" and config.infoWeatherDisplay ~= WEATHER.TEXT then
        local iconSize = config.infoWeatherIconSize or RULES.infoWeatherIconSize.default
        fieldWidth = config.infoWeatherDisplay == WEATHER.ICON and iconSize or math.max(fieldWidth, iconSize + 8)
    end
    local point, relative, x, y = TextPosition(config[prefix .. "Anchor"], config[prefix .. "X"] or 0,
        config[prefix .. "Y"] or 0, config.borderSize or 0)
    if measure then return measure(fieldWidth, contentHeight + 8, point, relative, x, y, Data.MIN_TEXT_HEIGHT) end
    if sample == nil then
        local _, sampleTexture
        sample, _, sampleTexture = Sample(name, config)
        texture = sampleTexture
    end
    local scale = ui.art.scale
    local configuredWidth = fieldWidth * scale
    button:ClearAllPoints()
    button:SetPoint(point, ui.map, relative, x * scale, y * scale)
    local justify = point:find("LEFT", 1, true) and "LEFT" or point:find("RIGHT", 1, true) and "RIGHT" or "CENTER"
    LayoutTextLabels(item, config, prefix, sample, justify, configuredWidth, size, contentHeight, scale)
    -- A font that has not loaded yet measures 0: estimate from the text.
    local measured = MinimapStyle.InfoTextWidth(item)
    if measured <= 0 then
        measured = #sample * size * scale * 0.62
    end
    if name == "Weather" and texture then
        measured = measured + (config.infoWeatherIconSize or RULES.infoWeatherIconSize.default) * scale + (sample ~= "" and 4 * scale or 0)
    end
    -- The handle is the text's field as the game clips it (its side grips edit the width); a click
    -- lands only on the drawn text, so a wide field never takes a neighbour's clicks.
    button:SetSize(configuredWidth, math.max(Data.MIN_TEXT_HEIGHT, (contentHeight + 8) * scale))
    item.box:SetHeight((contentHeight + 4) * scale)
    if name == "Weather" then
        if item.weatherTexture ~= texture then item.icon:SetTexture(texture) end
        item.weatherTexture, item.justify = texture, justify
        Suite.MinimapStyle.LayoutWeather(item, config, sample, scale)
        measured = item.contentWidth
    end
    local free = math.max(0, configuredWidth - math.min(configuredWidth, math.max(24, measured + 8 * scale)))
    local left = justify == "LEFT" and 0 or justify == "RIGHT" and free or free / 2
    button:SetHitRectInsets(left, free - left, 0, 0)
    PlaceTextDecorations(item, justify, name == "Weather" and contentHeight or size, math.min(configuredWidth, measured), scale, invite)
    local r, g, b = P.RGB(liveColor or TextColor(config, name, prefix))
    if not liveColor and config[prefix .. "ClassColor"] then r, g, b = PlayerClassColor(r, g, b) end
    item.label:SetTextColor(r or 1, g or 1, b or 1)
    if item.clockSecond then item.clockSecond:SetTextColor(r or 1, g or 1, b or 1) end
    local boxMode = config[prefix .. "Box"]
    local boxed = boxMode == BOX.BORDER or boxMode == BOX.CUSTOM
    local br, bg, bb = P.RGB(config.borderColor)
    if config.borderClassColor then br, bg, bb = PlayerClassColor(br, bg, bb) end
    if boxMode == BOX.CUSTOM then br, bg, bb = P.RGB(config[prefix .. "BoxColor"]) end
    Tint(item.box, br, bg, bb, 1)
    item.box:SetShown(boxed)
end

-- Owner visibility remains separate from the preview layer filters, since
-- hidden samples must not move the live row's buttons.
local function IconWanted(config, spec, drawer, drawerShown)
    local key, nativeKey = spec[1], spec[8] or spec[2]
    if key == "externalEvent" and config.showExternalEvent == false then return false end
    if key == "drawer" then
        return config.collectButtons and drawer ~= false and drawerShown ~= false and not Suite.MinimapButtonCollector()
    end
    if key == "specialization" then return config.specButton and (config.specShowSpec or config.specShowLoot) end
    if key == "portals" then return P.MinimapAdapter.PortalsOn() end
    if key == "dungeon" then return config.dungeonButton end
    -- Only an eye at its own offsets is drawn: hidden, or standing in for the group finder button, it has none.
    if key == "queueStatus" and Native.QueuePlacement(config) ~= "minimap" then return false end
    if key == "folio" then
        if config.showLanding == LANDING.NEVER then return false end
        nativeKey = "Landing"
    elseif key == "difficulty" then
        if not config.showDifficulty or config.infoDifficulty then return false end
    elseif key == "calendar" and config.infoCalendarDay then
        return false -- The calendar day text replaces the button.
    elseif key == "compartment" and Suite.MinimapCompartmentInDrawer(config) then
        return false -- The addon drawer holds it.
    elseif spec[4] and not config[spec[4]] then
        return false
    end
    if S.MinimapElementAvailable and not S.MinimapElementAvailable(nativeKey) then return false end
    local frame = Native.Frame(nativeKey)
    if S.MinimapElementPreviewShown then
        local shown, packed = S.MinimapElementPreviewShown(nativeKey)
        if shown ~= nil then return shown, packed end
    end
    if frame then return RegionShown(frame) end
    return spec[4] ~= false and not Native.Ready()
end

local function FallbackIcon(icon, atlas, file, inset)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", icon:GetParent(), "TOPLEFT", inset, -inset)
    icon:SetPoint("BOTTOMRIGHT", icon:GetParent(), "BOTTOMRIGHT", -inset, inset)
    icon:SetVertexColor(1, 1, 1, 1)
    icon:SetAlpha(1)
    icon:SetDesaturation(0)
    icon:SetTexCoord(0, 1, 0, 1)
    SetIcon(icon, atlas, file)
    icon:Show()
end

-- From the size the painter just gave the button: reading it back would force a layout of the fresh frames.
local function IconInset(width, height)
    return math.min(2, width / 4, height / 4)
end

-- Mirrors Blizzard's difficulty banner, or falls back to the plain icon.
local function PaintDifficulty(ui, config, item, size)
    local button, parts, scale = item.button, item.button.previewNative, ui.art.scale
    local native, mode
    if S.MinimapDifficultyPreviewSource then native, mode = S.MinimapDifficultyPreviewSource() end
    local nativeScale = size / (21 * scale)
    local mirrored = false
    if native and mode and mode.Background and mode.Border then
        local width, height = native:GetSize()
        if PublicNumber(width) and PublicNumber(height) and width > 0 and height > 0 then
            button:SetSize(width * nativeScale * scale, height * nativeScale * scale)
        end
        local content = mode.Instance or mode
        local glyph = mode.ChallengeModeTexture
        if not glyph and type(content.DifficultyTextures) == "table" then
            for i = 1, #content.DifficultyTextures do
                local candidate = content.DifficultyTextures[i]
                local shown = candidate:IsShown()
                if Public(shown) and shown then
                    glyph = candidate
                    break
                end
            end
        end
        local background = CopyNativeTexture(parts.background, mode.Background, native, scale * nativeScale)
        local border = CopyNativeTexture(parts.border, mode.Border, native, scale * nativeScale)
        mirrored = background or border
        CopyNativeTexture(parts.emblem, mode.Emblem, native, scale * nativeScale)
        CopyNativeTexture(parts.glyph, glyph, native, scale * nativeScale)
        CopyNativeText(parts.text, content.Text, native, scale * nativeScale)
    end
    if not mirrored then
        for _, part in pairs(parts) do part:Hide() end
        button:SetSize(size, size)
        FallbackIcon(button.previewIcon, nil, item.spec[7], IconInset(size, size))
    end
    button.previewIcon:SetShown(not mirrored)
    item.backdrop:SetShown(not mirrored)
end

local function NativeSize(frame)
    if not frame then return end
    local width, height = frame:GetWidth(), frame:GetHeight()
    if PublicNumber(width) and PublicNumber(height) and width > 0 and height > 0 then return width, height end
end

-- Use the same native sizing as the runtime's row and corner placements. width, height: the
-- native frame's size; boxWidth, boxHeight: the size the caller gave the button.
local function PaintNativeIcon(item, frame, source, add, border, text, width, height, scale, boxWidth, boxHeight)
    local spec, button = item.spec, item.button
    local parts, icon, mask = button.previewNative, button.previewIcon, rawget(button, "previewIconMask")
    local copied = width and CopyNativeTexture(icon, source, frame, scale)
    if copied then
        if mask then mask:SetSize(width * scale, height * scale) end
        CopyNativeTexture(parts.add, add, frame, scale)
        CopyNativeTexture(parts.border, border, frame, scale)
    else
        parts.add:Hide()
        parts.border:Hide()
        local inset = IconInset(boxWidth, boxHeight)
        FallbackIcon(icon, spec[6], spec[7], inset)
        if mask then mask:SetSize(boxWidth - 2 * inset, boxHeight - 2 * inset) end
    end
    if parts.text then
        if width then CopyNativeText(parts.text, text, frame, scale) else parts.text:Hide() end
    end
    item.backdrop:SetShown(not copied)
end

local function PaintFolio(ui, config, item, size)
    local button = item.button
    local frame, source, add = Native.Source("Landing")
    local width, height = NativeSize(frame)
    local scale = ui.art.scale
    local fit = size / 21 * 0.8
    local boxWidth, boxHeight = width and width * fit or size * 0.8, height and height * fit or size * 0.8
    button:SetSize(boxWidth, boxHeight)
    local book = config.landingIcon == LANDING_ICON.BOOK
    if book then
        button.previewIcon:Hide()
        button.previewNative.add:Hide()
        button.previewNative.border:Hide()
        Tint(item.backdrop, 0.08, 0.1, 0.14, 1)
        item.backdrop:Show()
    else
        PaintNativeIcon(item, frame, source, add, nil, nil, width, height, fit, boxWidth, boxHeight)
    end
    local glyphScale = fit
    local parts = button.previewBook
    parts[1]:SetSize(7 * glyphScale, 13 * glyphScale)
    parts[2]:SetSize(7 * glyphScale, 13 * glyphScale)
    parts[3]:SetSize(2 * glyphScale, 15 * glyphScale)
    parts[1]:SetPoint("RIGHT", button, "CENTER", -glyphScale, 0)
    parts[2]:SetPoint("LEFT", button, "CENTER", glyphScale, 0)
    for _, part in ipairs(parts) do part:SetShown(book) end
end

local function PaintSpec(ui, config, item)
    local button, scale = item.button, ui.art.scale
    local index = C_SpecializationInfo.GetSpecialization()
    local icon
    if PublicNumber(index) and index > 0 then
        local _, _, _, texture = C_SpecializationInfo.GetSpecializationInfo(index)
        if PublicNumber(texture) then icon = texture end
    end
    FallbackIcon(button.previewIcon, nil, icon or "Interface\\Icons\\INV_Misc_QuestionMark", 2 * scale)
    local r, g, b = P.RGB(config.borderColor)
    if config.borderClassColor then r, g, b = PlayerClassColor(r, g, b) end
    Tint(item.backdrop, r, g, b, 0.88)
end

-- Third-party single buttons can have several art layers (for example
-- LibDBIcon's icon, rim and background). Retain only a bounded set of textures.
local function CopyDrawerRegions(button, frame, scale, ...)
    local parts, count = button.previewDrawerArt, 0
    for index = 1, select("#", ...) do
        local source = select(index, ...)
        if not Suite.Safety.IsForbidden(source) and source:GetObjectType() == "Texture" then
            local target = parts[count + 1]
            if not target then
                target = button:CreateTexture(nil, "ARTWORK")
                parts[count + 1] = target
            end
            if CopyNativeTexture(target, source, frame, scale) then
                local layer, sublevel = source:GetDrawLayer()
                if Public(layer) and PublicNumber(sublevel) then target:SetDrawLayer(layer, sublevel) end
                local blend = source:GetBlendMode()
                if Public(blend) then target:SetBlendMode(blend) end
                count = count + 1
                if count == 8 then break end
            end
        end
    end
    for index = count + 1, #parts do parts[index]:Hide() end
    return count > 0
end

local function PaintDrawer(config, item, size, source, looks)
    local button = item.button
    local width, height = NativeSize(source)
    local copied
    if width then
        copied = CopyDrawerRegions(button, source, size / math.max(width, height), source:GetRegions())
    else
        for _, part in ipairs(button.previewDrawerArt) do part:Hide() end
    end
    if not copied then
        Suite.MinimapStyle.PaintDrawerToggle(button.previewIcon, config)
    end
    button.previewIcon:SetShown(not copied and not looks)
    P.MinimapLooks.DrawerGrid(item, looks)
end

-- Map-relative handle geometry, in settings units until the final paint.
local function IconBox(config, key, size, index)
    if key == "portals" then
        size = config.portalSize or RULES.portalSize.default
        return size, size, "BOTTOMRIGHT", "BOTTOMRIGHT", config.portalX or 0, config.portalY or 0
    end
    if key == "specialization" then
        local corner = Suite.MinimapSpecCorners[config.specCorner] or Suite.MinimapSpecCorners[1]
        size = config.specSize or RULES.specSize.default
        return size, size, corner[1], corner[2], corner[3] + (config.specX or 0), corner[4] + (config.specY or 0)
    elseif key == "dungeon" then
        local anchor = Suite.MinimapDungeonAnchors[config.dungeonAnchor]
        return config.dungeonWidth, config.dungeonHeight, anchor[1], anchor[2], config.dungeonX, config.dungeonY
    elseif key == "queueStatus" then
        local eye, x, y = Native.QueueLayout(config)
        return eye, eye, "CENTER", "TOPLEFT", x, y
    end
    local prefix = OffsetPrefix(key)
    size = size * Native.ButtonFactor(config, prefix)
    if key == "folio" then
        return size, size, "BOTTOMLEFT", "BOTTOMLEFT", 2 + (config.landingX or 0), 2 + (config.landingY or 0)
    elseif key == "difficulty" then
        return size, size, "TOPRIGHT", "TOPRIGHT", -2 + (config.difficultyButtonX or 0), -2 + (config.difficultyButtonY or 0)
    end
    local row = key == "drawer" and config.drawerRow or config.elementRow
    return size, size, RowPosition(row, row == config.elementRow and index or 0, config, prefix)
end

local function PaintIcon(ui, config, item, measure, index, single)
    local spec, button = item.spec, item.button
    local key, scale = spec[1], ui.art.scale
    local w, h, point, relative, x, y = IconBox(config, key, config.elementSize or RULES.elementSize.default, index)
    if ui.looks and key == "drawer" then
        point, relative, x, y = RowPosition(config.elementRow, index, config, "drawer")
        if measure then return measure(w, h, point, relative, x, y, nil, nil, nil, true) end
    end
    if measure then
        if key == "folio" then
            local fw, fh = NativeSize(Native.Frame("Landing"))
            w, h = (fw or 21) * w / 21 * .8, (fh or 21) * h / 21 * .8
        elseif key == "difficulty" and S.MinimapDifficultyPreviewSource then
            local frame, mode = S.MinimapDifficultyPreviewSource()
            local fw, fh = NativeSize(frame)
            if fw and mode and mode.Background and mode.Border then w, h = fw * w / 21, fh * h / 21 end
        end
        return measure(w, h, point, relative, x, y)
    end
    local size = w * scale
    button:SetSize(size, h * scale)
    button:ClearAllPoints()
    button:SetPoint(point, ui.map, relative, x * scale, y * scale)
    if key == "portals" then return end
    if key == "specialization" then
        PaintSpec(ui, config, item)
    elseif key == "dungeon" then
        local width, height = config.dungeonWidth * scale, config.dungeonHeight * scale
        local tint, r, g, b = Suite.MinimapStyle.GroupFinderTint(config)
        if tint == "class" then r, g, b = PlayerClassColor(P.RGB("e6ecf2")) elseif tint then r, g, b = P.RGB(tint) end
        local plate = Suite.MinimapStyle.PaintDungeonButton(button, button.previewIcon,
            Suite.MinimapStyle.GroupFinderStyle(config), scale, config.dungeonIcon, width, height, r, g, b)
        Tint(item.backdrop, 0, 0, 0, 1)
        item.backdrop:SetShown(plate ~= false)
    elseif key == "folio" then
        PaintFolio(ui, config, item, size)
    elseif key == "difficulty" then
        PaintDifficulty(ui, config, item, size)
    elseif key == "drawer" then
        PaintDrawer(config, item, size, single, ui.looks)
    else
        local frame, source, add, border, text = Native.Source(spec[8] or spec[2])
        local width, height = NativeSize(frame)
        local choice = key == "tracking" and config.trackingIcon or key == "calendar" and config.calendarIcon
        if choice and choice > 1 then
            local parts, symbol = button.previewNative, button.previewIcon
            parts.add:Hide()
            parts.border:Hide()
            if parts.text then parts.text:Hide() end
            item.backdrop:Hide()
            symbol:ClearAllPoints()
            symbol:SetAllPoints(button)
            symbol:SetVertexColor(1, 1, 1, 1)
            symbol:SetAlpha(1)
            symbol:SetDesaturation(0)
            Suite.MinimapStyle.PaintButtonSymbol(symbol, spec[2], choice)
            symbol:Show()
        else
            PaintNativeIcon(item, frame, source, add, border, text, width, height, width and size / math.max(width, height), size, size)
        end
    end
end

local function RowIcon(spec)
    return spec[3] == "elements" and spec[1] ~= "difficulty" and spec[1] ~= "queueStatus"
end

local function PaintIcons(ui, config, measure)
    local drawer, single, drawerShown
    if S.MinimapDrawerPreviewSource then drawer, single, drawerShown = S.MinimapDrawerPreviewSource() end
    local count, drawerItem = 0, nil
    for _, item in ipairs(ui.iconItems) do
        local key, spec = item.spec[1], item.spec
        local wanted, packed = IconWanted(config, spec, drawer, drawerShown)
        local occupiesRow = (wanted or packed) and RowIcon(spec)
        local shown = ui.ShowLayer(key == "drawer" and "addons" or key, wanted)
        if not measure then item.button:SetShown(shown) end
        item.sampleRow = shown and not occupiesRow and RowIcon(spec)
        if key == "drawer" then
            if shown then drawerItem = item end
        elseif not item.sampleRow then
            if shown then PaintIcon(ui, config, item, measure, count) end
            if occupiesRow then count = count + 1 end
        end
    end
    if drawerItem then
        if ui.looks then single = nil end
        PaintIcon(ui, config, drawerItem, measure, count, single)
    end
    if (drawerItem and ui.looks) or (config.drawerRow == config.elementRow and (drawerItem or drawer and config.collectButtons)) then count = count + 1 end
    for _, item in ipairs(ui.iconItems) do
        if item.sampleRow then
            PaintIcon(ui, config, item, measure, count)
            count = count + 1
        end
    end
end

local function PaintOrnament(ui, config)
    local art = ui.art
    local rim = math.max(12, ((config.styleScale or RULES.styleScale.default) / 100 - 1) * art.width)
    local shown = ui.layerShown.ornament == true
    local edges = ui.ornamentEdges
    edges[1]:SetWidth(art.width + rim)
    edges[2]:SetWidth(art.width + rim)
    edges[3]:SetHeight(art.height + rim)
    edges[4]:SetHeight(art.height + rim)
    for index, point in ipairs(ORNAMENT_EDGES) do
        local edge = edges[index]
        edge:ClearAllPoints()
        edge:SetPoint("CENTER", ui.map, point, (config.styleX or 0) * art.scale, (config.styleY or 0) * art.scale)
        edge:SetShown(shown)
    end
end

local function PaintZoom(ui, button, frame, x, y, width, height)
    local scale = ui.art.scale
    local rawWidth = frame and frame:GetWidth()
    local artScale = PublicNumber(rawWidth) and rawWidth > 0 and scale * width / rawWidth or scale
    button:SetSize(width * scale, height * scale)
    local copied = frame and CopyNativeTexture(button.previewIcon, Native.ButtonTexture(frame), frame, artScale)
    button.previewIcon:SetShown(copied == true)
    local glyph = rawget(button, "previewZoomOutGlyph")
    if not glyph then
        button.previewBackdrop:SetShown(not copied)
        button.previewSign:SetShown(not copied)
    else
        local enabled = not frame or frame:IsEnabled()
        MinimapStyle.PaintZoomOutGlyph(glyph, artScale, Public(enabled) and enabled == true)
    end
    button.zoomAnchorX, button.zoomAnchorY = x * scale, y * scale
end

local function ZoomGroup(ix, iy, ox, oy, iw, ih, ow, oh)
    local cx, cy = (ix + ox) / 2 - (iw + ow) / 4, (iy + oy) / 2 + (ih + oh) / 4
    local horizontal = math.abs(ix - iw / 2 - ox + ow / 2) > math.abs(iy + ih / 2 - oy - oh / 2)
    if horizontal then return cx, math.max(iy + ih, oy + oh), 0, 10 end
    return math.min(ix - iw, ox - ow), cy, -10, 0
end

local function PlaceZoomTarget(button, map, anchor, x, y)
    button:ClearAllPoints()
    button:SetPoint(anchor, map, "BOTTOMRIGHT", button.zoomAnchorX + x, button.zoomAnchorY + y)
end

function Data.MoveZoomGroup(ui, dx, dy)
    local x, y = dx * ui.art.scale, dy * ui.art.scale
    PlaceZoomTarget(ui.zoomItems[1], ui.map, "BOTTOMRIGHT", x, y)
    PlaceZoomTarget(ui.zoomItems[2], ui.map, "BOTTOMRIGHT", x, y)
    PlaceZoomTarget(ui.zoomGroup, ui.map, "CENTER", x, y)
end

function Data.StyleZoomGroupGrip(button)
    local backdrop = button:CreateTexture(nil, "BACKGROUND")
    backdrop:SetAllPoints(button)
    Tint(backdrop, 0.035, 0.05, 0.065, 0.95)
    for i = 1, 6 do
        local dot = button:CreateTexture(nil, "ARTWORK")
        dot:SetSize(2, 2)
        dot:SetPoint("CENTER", button, "CENTER", i <= 3 and -2 or 2, ((i - 1) % 3 - 1) * 4)
        Tint(dot, 0.75, 0.84, 0.94, 1)
    end
end

local function PaintMapControls(ui, config, measure)
    local mode = config.zoomButtons or RULES.zoomButtons.default
    local zoomIn, zoomOut = Native.ZoomButtons()
    local zoom
    if mode ~= ZOOM.HIDE and S.MinimapZoomPreviewShown then zoom = S.MinimapZoomPreviewShown() end
    if zoom == nil then zoom = mode == ZOOM.ALWAYS and (zoomIn and zoomOut or not Native.Ready()) and true or false end
    local shown = ui.ShowLayer("zoom", zoom)
    local grip = ui.zoomGroup
    if not measure then
        for _, button in ipairs(ui.zoomItems) do button:SetShown(shown) end
        grip:SetShown(shown)
    end
    if shown then
        local ix, iy, ox, oy, iw, ih, ow, oh = Native.ZoomOffsets(config, zoomIn, zoomOut)
        ix, iy = Native.ZoomPosition(config, true, ix, iy)
        ox, oy = Native.ZoomPosition(config, false, ox, oy)
        local x, y, gapX, gapY = ZoomGroup(ix, iy, ox, oy, iw, ih, ow, oh)
        if measure then
            measure(iw, ih, "BOTTOMRIGHT", "BOTTOMRIGHT", ix, iy)
            measure(ow, oh, "BOTTOMRIGHT", "BOTTOMRIGHT", ox, oy)
            return measure(grip:GetWidth(), grip:GetHeight(), "CENTER", "BOTTOMRIGHT", x, y, nil, gapX, gapY)
        end
        PaintZoom(ui, ui.zoomItems[1], zoomIn, ix, iy, iw, ih)
        PaintZoom(ui, ui.zoomItems[2], zoomOut, ox, oy, ow, oh)
        grip.zoomAnchorX, grip.zoomAnchorY = x * ui.art.scale + gapX, y * ui.art.scale + gapY
        Data.MoveZoomGroup(ui, 0, 0)
    end
    if measure then return end
    local rotating = config.rotate == ROTATE.ROTATE
    if config.rotate == ROTATE.BLIZZARD then
        local value = GetCVarBool("rotateMinimap")
        rotating = Public(value) and value == true
    end
    ui.compass:SetShown(ui.ShowLayer("compass", rotating and config.showNorth))
end

-- Everything above the map and its artwork, in drawing order.
local function PaintElements(ui, config, measure)
    if not measure then PaintOrnament(ui, config) end
    for _, item in ipairs(ui.textItems) do PaintText(ui, config, item, measure) end
    PaintIcons(ui, config, measure)
    PaintMapControls(ui, config, measure)
end

Data.ORNAMENT_EDGES = ORNAMENT_EDGES
Data.Clamp, Data.Tint, Data.SetIcon = Clamp, Tint, SetIcon
Data.OffsetPrefix, Data.OffsetKeys = OffsetPrefix, OffsetKeys
Data.PaintElements, Data.PaintText = PaintElements, PaintText
