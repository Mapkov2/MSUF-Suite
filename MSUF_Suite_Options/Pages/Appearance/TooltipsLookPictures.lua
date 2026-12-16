local _, P = ...
-- Small tooltip pictures for the Tooltips look tab (TooltipsLooks.lua): the look cards, the "Where do they
-- appear?" tiles and the preview of four tooltip kinds. A picture draws a tooltip card from a layout table (the
-- fields of the tooltip card, theme.tooltipLayout; nil = the saved one) with the same colors, fonts and textures
-- the tooltips use: the theme's surface and border colors, the palette colors, the quality and class colors, the
-- preview's own sample texts (P.TooltipPreview.SAMPLES). Widgets are built once per frame and repainted.
-- Cold path: runs when the look tab shows and after a write.
local Tr = P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Pictures = {}
P.TooltipsLookPictures = Pictures
local WIDTH, ROW = 184, 16
local CARD_WIDTH = { detailed = 204, minimal = 162, dense = 162 }
local WHITE = { 1, 1, 1, 1 }
local NATIVE_BORDER = { .62, .62, .62, 1 }
local EDGES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
local FALLBACK_FILL, FALLBACK_BORDER, FALLBACK_ACCENT = { .05, .06, .08, .95 }, { .42, .52, .66, 1 }, { .35, .73, .69, 1 }
local STYLE_FIELDS = { item = "itemStyle", spell = "spellStyle", unit = "unitStyle",
    quest = "questStyle", loot = "lootStyle" }

local function Engine() return P.Suite.TooltipAppearance.Engine() end

-- The value of a layout field: the layout's, else the tooltip card's default.
local function Field(layout, field)
    local value = layout[field]
    if value == nil then value = P.Suite.TooltipAppearance.defaults.tooltipLayout[field] end
    return value
end

local function Color(value, fallback)
    if type(value) == "table" and #value >= 3 then return value end
    return fallback
end

local function ThemeColor(role, fallback)
    local skin = Engine()
    if not (skin and skin.Theme) then return fallback end
    return { skin.Theme.GetColor(role) }
end

-- Whether the kind draws the tooltip card (the Tooltip builder) or the Suite style; the saved layout asks the card.
local function Rich(layout, kind, saved)
    local skin = Engine()
    if kind == "creature" then kind = "unit" end
    if saved and skin and skin.ItemTooltipCard then return skin.ItemTooltipCard.TypeStyle(kind) == "custom" end
    local own = layout[STYLE_FIELDS[kind]]
    if own == "custom" or own == "suite" then return own == "custom" end
    local base = layout.presetBase
    if base and base ~= "" then return base ~= "compact" end
    if kind == "loot" then return false end
    if kind == "quest" then return Rich(layout, "unit") end
    return P.Get("tooltipAppearance", "itemTooltipStyle") == "card" and (kind == "unit" or Field(layout, kind))
end

------------------------------------------------------------------ widgets
local function Text(parent, template)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function Build(holder, key, sample)
    local tip = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
    tip:SetWidth(key and (CARD_WIDTH[key] or WIDTH) or 224)
    tip.nativeUnit = true
    -- Fill and a one-pixel border of textures (the menu's backdrop helper is not on every host).
    tip.fill = tip:CreateTexture(nil, "BACKGROUND", nil, -8)
    tip.fill:SetAllPoints(tip)
    tip.headerBackground = tip:CreateTexture(nil, "BACKGROUND", nil, -7)
    tip.headerBackground:SetPoint("TOPLEFT", tip)
    tip.headerBackground:SetPoint("TOPRIGHT", tip)
    tip.edges = {}
    for index, points in ipairs(EDGES) do
        local edge = tip:CreateTexture(nil, "BORDER")
        edge:SetPoint(points[1], tip, points[1])
        edge:SetPoint(points[2], tip, points[2])
        if index <= 2 then edge:SetHeight(1) else edge:SetWidth(1) end
        tip.edges[index] = edge
    end
    tip.icon = tip:CreateTexture(nil, "ARTWORK")
    tip.icon:SetTexCoord(.07, .93, .07, .93)
    tip.title, tip.meta = Text(tip, "GameTooltipHeaderText"), Text(tip, "GameFontHighlightSmall")
    tip.rule = tip:CreateTexture(nil, "ARTWORK")
    tip.rule:SetHeight(1)
    tip.rows = {}
    if key == "detailed" then
        tip.stats = { unpack(sample.rows) }
        tip.stats[#tip.stats + 1] = { "Versatility", "+84" }
        tip.stats[#tip.stats + 1] = { "Hero 4/6", "BoE" }
    elseif key == "minimal" then
        tip.stats = {}
    end
    for index = 1, key and #(tip.stats or sample.rows) or 20 do
        local label, value = Text(tip, "GameTooltipText"), Text(tip, "GameTooltipText")
        value:SetJustifyH("RIGHT")
        tip.rows[index] = { label, value }
    end
    holder.lookTip = tip
    return tip
end

-- The header: the card's band (icon, title, item level and type, accent line) or the Suite style's title line.
local function PaintHeader(tip, layout, sample, rich, title, key)
    local height = rich and Field(layout, "height") or 26
    local band = Field(layout, "headerColor")
    tip.headerBackground:SetHeight(height)
    tip.headerBackground:SetColorTexture(band[1], band[2], band[3], band[4])
    tip.headerBackground:SetShown(rich and band[4] > 0)
    local x = rich and Field(layout, "x") or 10
    local icon = rich and sample.icon and Field(layout, "icon") ~= false
    local size = math.min(Field(layout, "iconSize"), height - 8)
    tip.icon:SetShown(icon and true or false)
    if icon then
        tip.icon:SetTexture(sample.icon)
        tip.icon:SetSize(size, size)
        tip.icon:SetPoint("TOPLEFT", tip, "TOPLEFT", x, -(height - size) / 2)
    end
    local left = icon and x + size + 6 or 10
    tip.title:SetPoint("TOPLEFT", tip, "TOPLEFT", left, rich and -(height / 2 - 10) or -7)
    tip.title:SetPoint("RIGHT", tip, "RIGHT", -8, 0)
    local name = key and sample.name() or P.TooltipPreviewName(tip, sample)
    tip.title:SetText(P.TooltipPreviewHeaderName(tip, sample, name, rich))
    tip.title:SetTextColor(title[1], title[2], title[3], 1)
    local metaText = rich and sample.kind and sample.id ~= "unit" and (Field(layout, "level") and sample.level
        and Tr("Item level %d"):format(sample.level) or Field(layout, "kind") and sample.kind() or nil) or nil
    if metaText and sample.level and Field(layout, "level") and Field(layout, "kind") then metaText = metaText .. " / " .. sample.kind() end
    tip.meta:SetShown(metaText ~= nil)
    if metaText then
        tip.meta:SetPoint("TOPLEFT", tip.title, "BOTTOMLEFT", 0, -1)
        tip.meta:SetText(metaText)
    end
    local accent = Color(Field(layout, "palette") and layout.accentColor, ThemeColor("accent", FALLBACK_ACCENT))
    tip.rule:SetShown(rich and Field(layout, "rule") ~= false)
    tip.rule:SetColorTexture(accent[1], accent[2], accent[3], .9)
    tip.rule:SetPoint("TOPLEFT", tip, "TOPLEFT", 8, -height)
    tip.rule:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -8, -height)
    return height
end

local function Value(value)
    if type(value) == "function" then return value() end
    return Tr(value or "")
end

local function PaintRows(tip, sample, top, key)
    local shown = 0
    -- The four clickable samples share the editor's live Lines settings and order.
    if not key then P.PaintTooltipPreviewBody(tip, sample) end
    for index, row in ipairs(tip.rows) do
        if key then
            local data = (tip.stats or sample.rows)[index]
            row[1]:SetText(data and Tr(data[1]) or "")
            row[2]:SetText(data and Value(data[2]) or "")
            row[2]:SetTextColor(.62, .83, 1)
        end
        local on = (row[1]:GetText() or "") ~= ""
        row[1]:SetShown(on)
        row[2]:SetShown(on)
        if on then
            shown = shown + 1
            local y = -(top + 6 + (shown - 1) * ROW)
            row[1]:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, y)
            row[2]:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -10, y)
        end
    end
    return top + 6 + shown * ROW
end

-- A unit's bars under the tooltip, drawn by the tooltip's own preview painter (UnitTooltipVitals.PaintPreview): health
-- and its text, the resource bar, Tooltip details' "Hide unit tooltip health bar". Returns their depth.
local function PaintVitals(tip, kind)
    local unit = kind == "unit" or kind == "creature"
    local vitals = Engine() and Engine().TooltipVitals
    if not vitals or not (unit or tip.vitals) then return 0 end
    tip.vitals = tip.vitals or P.TooltipPreview.CreateInsetVitals(vitals, tip)
    local legacyHidden = P.TooltipDetailsEnabled() and P.Get("tooltipDetails", "hideHealth")
    return vitals.PaintPreview(tip.vitals, unit, false, legacyHidden, true, true, nil, false) or 0
end
-- Fill, border and title colors as the tooltip draws them.
local function Colors(layout, sample, rich)
    local palette = Field(layout, "palette") == true
    local fill = palette and Color(layout.fillColor, nil) or ThemeColor("popup", FALLBACK_FILL)
    local title = palette and Color(layout.titleColor, nil) or ThemeColor("text", WHITE)
    if rich and Field(layout, "tint") then
        local quality = sample.color
        if type(quality) == "number" then
            local r, g, b = C_Item.GetItemQualityColor(quality)
            if type(r) == "number" and type(g) == "number" and type(b) == "number" then title = { r, g, b } end
        elseif type(quality) == "table" then
            title = { quality.r, quality.g, quality.b }
        end
    end
    local mode = Field(layout, "borderMode")
    local border = mode == "custom" and Color(layout.borderColor, FALLBACK_BORDER) or mode == "title" and title
        or mode == "native" and NATIVE_BORDER or ThemeColor("border", FALLBACK_BORDER)
    return fill, border, title
end

-- Draws the sample of a kind ("item", "spell", "unit", "creature") in `holder` with `layout` (nil: the saved one),
-- scaled to fit. Returns the tooltip frame.
function Pictures.Paint(holder, layout, kind, key)
    local saved = layout == nil
    layout = layout or P.Get("tooltipAppearance", "tooltipLayout")
    local Preview = P.TooltipPreview
    local sample = Preview.SAMPLES[Preview.KIND_SAMPLES[kind or "item"]]
    local tip = holder.lookTip or Build(holder, key, sample)
    local rich = Rich(layout, kind or "item", saved)
    local fill, border, title = Colors(layout, sample, rich)
    tip.fill:SetColorTexture(fill[1], fill[2], fill[3], fill[4] or 1)
    for _, edge in ipairs(tip.edges) do edge:SetColorTexture(border[1], border[2], border[3], border[4] or 1) end
    local top = PaintHeader(tip, layout, sample, rich, title, key)
    local height = PaintRows(tip, sample, top, key) + 8
    tip:SetHeight(height)
    -- The inset includes the full depth of both visible bars.
    local bars, label = PaintVitals(tip, kind), key and 0 or 26
    if tip.vitals then Preview.FitVitals(tip, tip.vitals, bars) end
    height = tip:GetHeight()
    local width = tip:GetWidth()
    local room = math.min(((holder:GetWidth() or width) - 12) / width, ((holder:GetHeight() or height) - label - 6) / height)
    local scale = math.max(.1, math.min(key and 1 or 1.35, room))
    if holder.zoom then scale = holder.zoom:Scale(scale) end
    tip:SetScale(scale)
    tip:ClearAllPoints()
    tip:SetPoint("CENTER", holder, "CENTER", 0, -label / scale / 2)
    if not key then holder.label:SetPoint("BOTTOMLEFT", tip, "TOPLEFT", 0, 8) end
    return tip
end
