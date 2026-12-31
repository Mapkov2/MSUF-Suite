local _, NS = ...

-- A place without its own space around text (-1) takes its bar's.
function NS.DataTextPlacePadding(own, style)
    return own and own >= 0 and own or style.padding
end
-- Every place of every bar used to store the default 5, so the bar's own space never reached a text.
function NS.MigrateDataTextPlacePadding(modules)
    local data = modules.dataTexts
    if type(data) ~= "table" then return end
    for key, value in pairs(data) do
        if value == 5 and type(key) == "string" and key:find("^bar%d+Slot%d+Padding$") then data[key] = -1 end
    end
end

-- The preview and live places use the same three texture layers.
NS.DataTextProgressWidth = 112
function NS.ClampDataTextProgress(value)
    return math.min(1, math.max(0, value))
end

function NS.PrepareDataTextProgress(button, create)
    if button.dataProgress then return end
    local track = create(button, nil, "ARTWORK", nil, 0)
    local rested = create(button, nil, "ARTWORK", nil, 1)
    local fill = create(button, nil, "ARTWORK", nil, 2)
    track:SetColorTexture(.15, .16, .18, .95)
    rested:SetColorTexture(.29, .43, .68, 1)
    fill:SetColorTexture(.25, .78, .62, 1)
    for _, texture in ipairs({ rested, fill }) do
        texture:SetPoint("TOPLEFT", track, "TOPLEFT")
        texture:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT")
        texture:Hide()
    end
    track:Hide()
    button.dataProgress = { track = track, bonus = rested, fill = fill }
end

function NS.PaintDataTextProgress(button, progress, rested)
    local visual = button.dataProgress
    local width = visual.width
    if not width or (visual.progress == progress and visual.rested == rested and visual.paintWidth == width) then return end
    visual.progress, visual.rested, visual.paintWidth = progress, rested, width
    local shown = progress ~= nil and width > 0
    visual.track:SetShown(shown)
    local fill, bonus = visual.fill, visual.bonus
    fill:SetShown(shown and progress > 0)
    bonus:SetShown(shown and rested ~= nil and rested > progress)
    if shown and progress > 0 then fill:SetWidth(width * progress) end
    if shown and rested and rested > progress then bonus:SetWidth(width * rested) end
end

function NS.LayoutDataTextProgress(button, available, inset, pixel)
    local visual = button.dataProgress
    local width = math.max(0, math.min(NS.DataTextProgressWidth, available - 2 * inset))
    visual.width = width
    local track = visual.track
    track:ClearAllPoints()
    track:SetPoint("BOTTOM", button, "BOTTOM", 0, pixel)
    track:SetSize(math.max(pixel, width), 2 * pixel)
    NS.PaintDataTextProgress(button, visual.progress, visual.rested)
end

local DATA_ICONS = {
    homeLatency = "Home", latency = "World", location = "Location", durability = "Durability",
}

function NS.DataTextMenuCaption(value)
    if type(value) == "string" then
        local caption = value:gsub("%c", " "):match("^%s*(.-)%s*$")
        if caption ~= "" then return (caption:gsub("|", "||")) end
    end
    return NS.Text("Menu")
end

-- Sanitized bar name (trimmed, stripped of control/pipe characters, UTF-8 byte-capped).
function NS.DataTextCleanBarName(value, maxBytes)
    if type(value) ~= "string" then return "" end
    local text = value:gsub("[%c|]", " "):match("^%s*(.-)%s*$") or ""
    local limit = tonumber(maxBytes) or 64
    if #text > limit then
        local edge = limit + 1
        while edge > 1 and text:byte(edge) >= 128 and text:byte(edge) < 192 do edge = edge - 1 end
        text = text:sub(1, edge - 1):match("^(.-)%s*$") or ""
    end
    return text
end

-- Display label for a DataTexts bar across Options, Search, Duplicate and Edit Mode.
function NS.DataTextBarName(config, bar)
    local name = config and NS.DataTextCleanBarName(config["bar" .. bar .. "Name"])
    if name and name ~= "" then return name end
    return NS.Text("Bar %d"):format(bar)
end

local FPS_LABEL, MS_LABEL = NS.Text("FPS"), NS.Text("MS")

local function ColorMixinHex(color)
    if not (NS.Public(color) and type(color) == "table" and color.GetRGB) then return nil end
    local r, g, b = color:GetRGB()
    if not (NS.Finite(r) and NS.Finite(g) and NS.Finite(b)) then return nil end
    return string.format("%02x%02x%02x",
        math.floor(math.max(0, math.min(1, r)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, g)) * 255 + 0.5),
        math.floor(math.max(0, math.min(1, b)) * 255 + 0.5))
end

local function RatingHex(score)
    local hex = not NS.Client.isForever and ColorMixinHex(C_ChallengeMode.GetDungeonScoreRarityColor(score))
    if hex then return hex end
    if score >= 3000 then return "ff8000" end
    if score >= 2200 then return "a335ee" end
    if score >= 1500 then return "0070dd" end
    if score >= 750 then return "1eff00" end
    return "ffffff"
end

local function KeystoneHex(level)
    local hex = not NS.Client.isForever and ColorMixinHex(C_ChallengeMode.GetKeystoneLevelRarityColor(level))
    if hex then return hex end
    if level >= 12 then return "ff8000" end
    if level >= 8 then return "a335ee" end
    if level >= 5 then return "0070dd" end
    return "1eff00"
end

local function LatencyHex(ms)
    if ms <= 50 then return "4cd964" end
    if ms <= 120 then return "ffd447" end
    return "ff5252"
end

local function FpsHex(fps)
    if fps >= 60 then return "4cd964" end
    if fps >= 30 then return "ffd447" end
    return "ff5252"
end

function NS.DataTextDynamicHex(key, value, severity)
    if type(value) ~= "string" then return nil end
    if key == "mythicRating" then
        local score = tonumber(value:match("^(%d+)"))
        return score and RatingHex(score) or nil
    elseif key == "keystone" then
        local level = tonumber(value:match("%+(%d+)"))
        return level and KeystoneHex(level) or nil
    elseif key == "durability" then
        local pct = tonumber(value:match("^(%d+)%%"))
        if not pct then return nil end
        return pct >= 80 and "4cd964" or pct >= 50 and "ffd447" or pct >= 25 and "ff9248" or "ff5252"
    elseif key == "fps" then
        local fps = tonumber(value:match("^(%d+)"))
        return fps and FpsHex(fps) or nil
    elseif key == "latency" or key == "homeLatency" then
        local ms = tonumber(value:match("^(%d+)"))
        return ms and LatencyHex(ms) or nil
    elseif key == "fpsLatency" then
        local fps, ms = value:match("^(%d+)%s*/%s*(%d+)")
        fps, ms = tonumber(fps), tonumber(ms)
        if not (fps and ms) then return nil end
        if fps < 30 or ms > 120 then return "ff5252" end
        if fps < 60 or ms > 50 then return "ffd447" end
        return "4cd964"
    elseif key == "sessionGold" or key == "todayGold" then
        if severity == "bad" then return "ff5252" end
        if value:sub(1, 1) == "+" then return "4cd964" end
        if value:sub(1, 1) == "-" or value:sub(1, 3) == "\226\136\146" then return "ff5252" end
    elseif key == "bags" then
        local free, total = value:match("^(%d+)/(%d+)")
        free, total = tonumber(free), tonumber(total)
        if free and total and total > 0 then
            local pct = free / total
            return pct > 0.30 and "4cd964" or pct > 0.15 and "ffd447" or "ff5252"
        end
        return severity == "bad" and "ff5252" or nil
    elseif key == "vault" then
        local done = tonumber(value:match("^(%d+)"))
        if not done then return nil end
        return done >= 9 and "ff8000" or done >= 6 and "a335ee" or done >= 3 and "0070dd" or done >= 1 and "1eff00" or "9aa3ad"
    end
    return nil
end

function NS.DataTextSourceSupportsName(key)
    return key and key ~= "progressBar" and key ~= "microMenu" and key ~= "compass"
end

-- True when a place shows its data name ("FPS", "Time") in front of the value.
function NS.DataTextPlaceShowsName(baseStyle, config, block, key)
    if not NS.DataTextSourceSupportsName(key) then return false end
    local style = NS.DataTextSlotStyle(baseStyle, config, block)
    if key == "fpsLatency" and style.performanceLabels then return true end
    return style.showLabels == true and (key ~= "clock" or style.clockLabel == true)
end

function NS.DataTextSlotStyle(baseStyle, config, block, classHex, target)
    local mode = config and block and config[block .. "TextColorMode"] or NS.DataTextPlaceColorMode.BAR_DEFAULT
    -- A place's own name choice (LabelMode 2 show, 3 hide) wins over the bar's names and the clock's "Time".
    local labelMode = config and block and config[block .. "LabelMode"] or NS.DataTextPlaceLabelMode.BAR_DEFAULT
    local barColors = mode == NS.DataTextPlaceColorMode.BAR_DEFAULT
    if barColors and labelMode == NS.DataTextPlaceLabelMode.BAR_DEFAULT then return baseStyle end
    local style = target or {}
    for k, v in pairs(baseStyle) do style[k] = v end
    if labelMode ~= NS.DataTextPlaceLabelMode.BAR_DEFAULT then
        local show = labelMode == NS.DataTextPlaceLabelMode.SHOW
        style.showLabels, style.clockLabel = show, show
        if not show then style.performanceLabels = nil end
    end
    style.textColorMode = not barColors and mode or nil
    style.dynamicColor = mode == NS.DataTextPlaceColorMode.DYNAMIC or nil
    if mode == NS.DataTextPlaceColorMode.CUSTOM then
        style.labelColor = config[block .. "LabelColor"] or baseStyle.labelColor
        style.valueColor = config[block .. "ValueColor"] or baseStyle.valueColor
    elseif mode == NS.DataTextPlaceColorMode.CLASS then
        style.valueColor = classHex or baseStyle.valueColor
    end
    return style
end

function NS.FormatDataText(label, value, severity, style, key, alternate)
    local dynamic = style.dynamicColor and NS.DataTextDynamicHex(key, value, severity)
    if key == "bags" and style.bagsPercent then value = alternate or "\226\128\148" end
    local valueColor = dynamic or (severity == "bad" and style.warningColor or style.valueColor)
    if key == "fpsLatency" and style.performanceLabels then
        local fps, latency = value:match("^(%d+) / (%d+)")
        if fps then
            local plain = FPS_LABEL .. ": " .. fps .. " " .. MS_LABEL .. ": " .. latency
            return plain, "|cff" .. style.labelColor .. FPS_LABEL .. ": |r|cff" .. valueColor .. fps
                .. "|r |cff" .. style.labelColor .. MS_LABEL .. ": |r|cff" .. valueColor .. latency .. "|r"
        end
    elseif key == "memory" and style.colorMemoryUnit then
        value = value:gsub(" MB$", " |cff" .. style.memoryUnitColor .. "MB|r")
    end
    if style.showLabels and label and key ~= "progressBar" and (key ~= "clock" or style.clockLabel) then
        local separator = style.labelColon and ": " or " "
        return label .. separator .. value,
            "|cff" .. style.labelColor .. label .. separator .. "|r|cff" .. valueColor .. value .. "|r"
    end
    return value, "|cff" .. valueColor .. value .. "|r"
end

function NS.DecoratedDataText(label, value, severity, style, key, alternate)
    if key == "fps" and style.fpsAccent then value = value .. " fps" end
    local plain, text = NS.FormatDataText(label, value, severity, style, key, alternate)
    if key == "fps" and style.fpsAccent and severity ~= "bad" and not style.textColorMode then
        local suffix = "|cff" .. style.valueColor .. value .. "|r"
        text = text:sub(1, #text - #suffix) .. "|cff" .. style.accentColor .. value .. "|r"
    end
    local icon = style.sourceIcons and DATA_ICONS[key]
    if icon then text = "|TInterface\\AddOns\\MSUF_Suite\\Media\\DataTextIcons\\" .. icon .. ".tga:12:12|t " .. text end
    return plain, text
end

------------------------------------------------------------------ STYLE > Shapes
-- A data bar's strip and its place blocks are panels of the Shapes family (target "dataTexts"), live and in the menu
-- preview, at the page's strength or the largest step below it whose two corners fit the bar's thickness; square
-- keeps today's art. Each holder keeps what it painted, so a repeat with the same shape and border makes no client call.

-- Clips owner's fill regions `...` to `shape` (nil: square again); true while they are clipped. A refused mask
-- stays square until the next paint tries again.
local function Clip(holder, owner, shape, ...)
    if holder.shapeDrawn ~= shape then
        local skin = NS.Skin
        holder.shapeMask, holder.shapeDrawn = skin.MaskOwnedWindow(owner, holder.shapeMask, nil), nil
        if shape then
            holder.shapeMask = skin.MaskOwnedWindow(owner, holder.shapeMask, shape, ...)
            if holder.shapeMask and holder.shapeMask.active then holder.shapeDrawn = shape end
        end
    end
    return holder.shapeDrawn ~= nil
end

-- A single direction stays one native two-color gradient, including
-- imported translucent bars. Multiple edges use the shared overlays.
function NS.PaintDataTextGradient(host, fill, style, mask, fade)
    if not fade then
        if fill.surfaceBits then NS.HideSurfaceEdges(fill) end
        return
    end
    local r, g, b = NS.RGB(style.backgroundColor)
    local fr, fg, fb = NS.RGB(style.backgroundFadeColor)
    local a, direction = style.backgroundOpacity / 100, style.surfaceDirection or 8
    local strength = (style.surfaceGradient or 100) / 100
    local base = CreateColor(r, g, b, a)
    if direction == 1 or direction == 2 or direction == 4 or direction == 8 then
        if fill.surfaceBits then NS.HideSurfaceEdges(fill) end
        local tint = CreateColor(r + (fr - r) * strength, g + (fg - g) * strength, b + (fb - b) * strength, a)
        local reverse = direction == 1 or direction == 8
        fill:SetGradient(direction < 4 and "HORIZONTAL" or "VERTICAL", reverse and tint or base, reverse and base or tint)
    else
        fill:SetGradient("VERTICAL", base, base)
        NS.PaintSurfaceGradient(host, fill, style, a, mask)
    end
end

-- The strip of `holder` (a bar or its preview): `...` (background, gradient, accent line) take the bar's shape,
-- kept as holder.barShape for its places, and an enabled border becomes an outline of it. True while shaped: the
-- caller hides its straight border edges.
function NS.ShapeDataTextStrip(holder, owner, thickness, style, ...)
    local Shape = NS.Shape
    local family = Shape.Family("dataTexts", style.uiShape)
    local size = style.uiShape and Shape.Strength(family) or Shape.Size("dataTexts")
    local shape = NS.Skin.GetWindowShape(family, size, Shape.Lean("dataTexts"),
        thickness / 2)
    holder.barShape = shape
    local shaped = Clip(holder, owner, shape, ...)
    local color = shaped and style.borderEnabled and style.borderColor or nil
    local outline = color and holder.shapeDrawn
    if holder.outlineShape ~= outline or holder.outlineColor ~= color or holder.outlineSize ~= style.borderSize then
        holder.outlineShape, holder.outlineColor, holder.outlineSize = outline, color, style.borderSize
        if outline then
            local r, g, b = NS.RGB(color)
            holder.shapeOutline = NS.Skin.PaintRoundedWindowOutline(owner, holder.shapeOutline, style.borderSize,
                r, g, b, .85, nil, nil, true, nil, outline)
        elseif holder.shapeOutline then
            holder.shapeOutline:Hide()
        end
    end
    return shaped
end

-- A place's block (its background texture `fill`, nil while it has none) takes the bar's shape.
function NS.ShapeDataTextBlock(button, shape, fill)
    if fill then Clip(button, button, shape, fill) end
end
