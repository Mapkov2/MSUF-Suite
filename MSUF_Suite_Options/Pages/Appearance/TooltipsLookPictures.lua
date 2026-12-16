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
local WIDTH, ROW, ROWS = 200, 16, 4
local WHITE, RARE = { 1, 1, 1, 1 }, { 0, .44, .87, 1 }
local NATIVE_BORDER = { .62, .62, .62, 1 }
local EDGES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }
local FALLBACK_FILL, FALLBACK_BORDER, FALLBACK_ACCENT = { .05, .06, .08, .95 }, { .42, .52, .66, 1 }, { .35, .73, .69, 1 }
local STYLE_FIELDS = { item = "itemStyle", spell = "spellStyle", unit = "unitStyle", creature = "unitStyle",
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
    if saved and skin and skin.ItemTooltipCard then return skin.ItemTooltipCard.TypeStyle(kind == "creature" and "unit" or kind) == "custom" end
    local own = layout[STYLE_FIELDS[kind]]
    if own == "custom" or own == "suite" then return own == "custom" end
    local base = layout.presetBase
    if base and base ~= "" then return base ~= "compact" end
    return kind ~= "loot" and layout.preset ~= nil and layout.preset ~= "compact" and layout.preset ~= ""
end

------------------------------------------------------------------ widgets
local function Text(parent, template)
    local text = parent:CreateFontString(nil, "OVERLAY", template)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(false)
    return text
end

local function Build(holder)
    local tip = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
    tip:SetWidth(WIDTH)
    -- Fill and a one-pixel border of textures (the menu's backdrop helper is not on every host).
    tip.fill = tip:CreateTexture(nil, "BACKGROUND", nil, -8)
    tip.fill:SetAllPoints(tip)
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
    for index = 1, ROWS do
        local label, value = Text(tip, "GameTooltipText"), Text(tip, "GameTooltipText")
        value:SetJustifyH("RIGHT")
        tip.rows[index] = { label, value }
    end
    holder.lookTip = tip
    return tip
end

-- The header: the card's band (icon, title, item level and type, accent line) or the Suite style's title line.
local function PaintHeader(tip, layout, sample, rich, title)
    local height = rich and Field(layout, "height") or 26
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
    tip.title:SetText(sample.name())
    tip.title:SetTextColor(title[1], title[2], title[3], 1)
    local metaText = rich and sample.kind and sample.id ~= "unit" and (Field(layout, "level") and sample.level
        and Tr("Item level %d"):format(sample.level) or Field(layout, "kind") and sample.kind() or nil) or nil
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

local function PaintRows(tip, sample, top)
    local shown = 0
    for index, row in ipairs(tip.rows) do
        local data = sample.rows and sample.rows[index]
        local label = data and Tr(data[1]) or ""
        local on = label ~= ""
        row[1]:SetShown(on)
        row[2]:SetShown(on)
        if on then
            shown = shown + 1
            local y = -(top + 6 + (shown - 1) * ROW)
            row[1]:SetPoint("TOPLEFT", tip, "TOPLEFT", 10, y)
            row[2]:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -10, y)
            row[1]:SetText(label)
            row[2]:SetText(Value(data[2]))
            row[2]:SetTextColor(.62, .83, 1)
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
    tip.vitals = tip.vitals or vitals.CreatePreview(tip)
    local legacyHidden = P.TooltipDetailsEnabled() and P.Get("tooltipDetails", "hideHealth")
    return vitals.PaintPreview(tip.vitals, unit, false, legacyHidden, true, true, nil, false) or 0
end
-- Fill, border and title colors as the tooltip draws them.
local function Colors(layout, sample)
    local palette = Field(layout, "palette") == true
    local fill = palette and Color(layout.fillColor, nil) or ThemeColor("popup", FALLBACK_FILL)
    local quality = sample.color == 3 and RARE or type(sample.color) == "table" and { sample.color.r, sample.color.g, sample.color.b }
    local title = palette and Color(layout.titleColor, nil) or Field(layout, "tint") ~= false and quality or WHITE
    local mode = Field(layout, "borderMode")
    local border = mode == "custom" and Color(layout.borderColor, FALLBACK_BORDER) or mode == "title" and title
        or mode == "native" and NATIVE_BORDER or ThemeColor("border", FALLBACK_BORDER)
    return fill, border, title or WHITE
end

-- Draws the sample of a kind ("item", "spell", "unit", "creature") in `holder` with `layout` (nil: the saved one),
-- scaled to fit. Returns the tooltip frame.
function Pictures.Paint(holder, layout, kind)
    local saved = layout == nil
    layout = layout or P.Get("tooltipAppearance", "tooltipLayout")
    local Preview = P.TooltipPreview
    local sample = Preview.SAMPLES[Preview.KIND_SAMPLES[kind or "item"]]
    local tip = holder.lookTip or Build(holder)
    local rich = Rich(layout, kind or "item", saved)
    local fill, border, title = Colors(layout, sample)
    tip.fill:SetColorTexture(fill[1], fill[2], fill[3], fill[4] or 1)
    for _, edge in ipairs(tip.edges) do edge:SetColorTexture(border[1], border[2], border[3], border[4] or 1) end
    local top = PaintHeader(tip, layout, sample, rich, title)
    local height = PaintRows(tip, sample, top) + 8
    tip:SetHeight(height)
    -- The bars hang under the tooltip as in the game: they count for the fit.
    height = height + PaintVitals(tip, kind)
    local room = math.min(((holder:GetWidth() or WIDTH) - 16) / WIDTH, ((holder:GetHeight() or height) - 12) / height)
    tip:SetScale(math.max(.4, math.min(1, room)))
    tip:ClearAllPoints()
    tip:SetPoint("CENTER", holder, "CENTER")
    return tip
end
