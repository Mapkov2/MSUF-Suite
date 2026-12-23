local _, NS = ...
local Card, Safety = NS.ItemTooltipCard, NS.Safety
local Palette, Setting = NS.TooltipPalette, Card.Setting
local WIDTH, HEIGHT = 238, Card.HeaderBaseHeight
local SPEC = { role = "popup", radius = 0, border = 0, opaqueFill = true, media = "header",
    resolveFill = Palette.Fill, appearanceToken = "tooltipPalette" }
local BACKING = { role = "popup", radius = 0, border = 0, motion = false, depth = false, ownedArt = true, media = "background",
    resolveFill = Palette.Fill, appearanceToken = "tooltipPalette" }

local function Label(frame, font, x, y)
    local text = frame:CreateFontString(nil, "OVERLAY", font)
    text:SetPoint("TOPLEFT", x, y)
    text:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -11, y)
    text:SetJustifyH("LEFT")
    text:SetMaxLines(1)
    text:SetWordWrap(false)
    return text
end

function Card.Create(parent, detached)
    local frame = detached and Safety.CreateChildFrame("Frame", parent) or CreateFrame("Frame", nil, parent)
    frame:EnableMouse(false)
    frame:SetSize(WIDTH, HEIGHT)
    local icon = NS.SuiteCore().PrepareIconTexture(frame:CreateTexture(nil, "ARTWORK"), true)
    icon:SetPoint("LEFT", 10, 0)
    icon:SetSize(30, 30)
    local title = Label(frame, "GameFontNormal", 49, -7)
    local meta = Label(frame, "GameFontHighlightSmall", 49, -27)
    NS.Surface.Attach(frame, SPEC)
    local background = frame:CreateTexture(nil, "ARTWORK", nil, -7)
    background:SetAllPoints()
    local rule = frame:CreateTexture(nil, "OVERLAY")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    return { frame = frame, icon = icon, title = title, meta = meta, rule = rule, background = background }
end

function Card.CreateBacking(parent, level)
    local frame = Safety.CreateChildFrame("Frame", parent)
    frame:EnableMouse(false)
    frame:SetFrameLevel(level)
    frame:Hide()
    if NS.Surface.Attach(frame, BACKING) then return frame end
end

-- The unified card's Shapes panel (STYLE > Shapes, Tooltips); nil while square or without the Skin addon.
function Card.Shape(trial)
    local suite = NS.SuiteCore()
    local Shape = suite.Shape
    local family = Shape.Family("tooltips", trial)
    return suite.Skin.GetWindowShape(family, trial and Shape.Strength(family) or Shape.Size("tooltips"), Shape.Lean("tooltips"))
end

function Card.SetUnifiedHeader(target, unified)
    if (target.unified == true) == unified then return end
    NS.Surface.SetVisible(target.frame, not unified)
    target.unified = unified
end

function Card.PlaceContent(target, x, y)
    local inset = x + (target.hasIcon and target.iconSize + 9 or 0)
    local meta = (target.height < 42 and -22 or -27) + y
    target.icon:ClearAllPoints()
    target.icon:SetPoint("LEFT", x, y)
    target.title:SetPoint("TOPLEFT", inset, -7 + y)
    target.title:SetPoint("TOPRIGHT", -11, -7 + y)
    target.meta:SetPoint("TOPLEFT", inset, meta)
    target.meta:SetPoint("TOPRIGHT", -11, meta)
end

function Card.Draw(target, name, icon, kind, level, quality, maxHeight, previewSize)
    local height = math.min(previewSize and previewSize.height or Card.HeaderHeight(), maxHeight or HEIGHT)
    local size = math.min(height - 8, previewSize and previewSize.iconSize or Setting("iconSize"))
    local secretIcon = not Safety.Public(icon)
    local showIcon = Setting("icon") and (secretIcon or icon ~= nil)
    target.hasIcon, target.iconSize, target.height = showIcon, size, height
    target.secretIcon = showIcon and secretIcon
    target.frame:SetHeight(height)
    if not showIcon then icon = nil end
    -- SetTexture accepts display-only assets from Blizzard.
    target.icon:SetTexture(icon)
    target.icon:SetShown(showIcon)
    target.icon:SetSize(size, size)
    Card.PlaceContent(target, Setting("x"), Setting("y"))
    target.title:SetText(name)
    local r, g, b = Palette.Title()
    if Setting("tint") and type(quality) == "number" then
        local qr, qg, qb = C_Item.GetItemQualityColor(quality)
        if Safety.Public(qr) and Safety.Public(qg) and Safety.Public(qb)
            and type(qr) == "number" and type(qg) == "number" and type(qb) == "number" then r, g, b = qr, qg, qb end
    elseif type(quality) == "table" and Setting("tint") then
        r, g, b = quality.r, quality.g, quality.b
    end
    target.r, target.g, target.b = r, g, b
    target.title:SetTextColor(r, g, b)
    local br, bg, bb, ba = Card.HeaderColor()
    target.background:SetColorTexture(br, bg, bb, ba)
    target.background:SetShown(ba > 0)
    target.rule:SetColorTexture(Palette.Accent(r, g, b))
    target.rule:SetShown(Setting("rule"))
    local meta = level and Setting("level") and level or nil
    if kind and Setting("kind") then meta = meta and meta .. "  " .. kind or kind end
    target.meta:SetText(meta or "")
    NS.LabelStyle.Apply(target.title, target, false)
    NS.LabelStyle.Apply(target.meta, target, false)
end

function Card.CreateOutline(parent, detached)
    local frame = detached and Safety.CreateChildFrame("Frame", parent) or CreateFrame("Frame", nil, parent)
    frame:EnableMouse(false)
    local edges = {}
    for index, point in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = frame:CreateTexture(nil, "OVERLAY")
        if index <= 2 then
            edge:SetPoint(point .. "LEFT")
            edge:SetPoint(point .. "RIGHT")
        else
            edge:SetPoint("TOP" .. point)
            edge:SetPoint("BOTTOM" .. point)
        end
        edges[index] = edge
    end
    frame:Hide()
    return { frame = frame, edges = edges }
end

-- shape: the card's Shapes panel (Card.Shape): rings of that shape (the Skin's window outline) instead of the edges.
-- mode "tint": r, g, b replace the color of the theme's border and keep its opacity, as on Blizzard's own border.
function Card.PaintOutline(target, top, bottom, r, g, b, shape, mode)
    mode = mode or Setting("borderMode")
    if mode == "native" then
        if target.frame:IsShown() then target.frame:Hide() end
        return
    end
    local a = 1
    if mode == "custom" then r, g, b, a = Card.BorderColor()
    elseif mode == "tint" then a = select(4, NS.Theme.GetColor("border"))
    elseif mode ~= "title" or not r then r, g, b, a = NS.Theme.GetColor("border") end
    local width = Setting("borderWidth")
    for index, edge in ipairs(target.edges) do
        if index <= 2 then edge:SetHeight(width) else edge:SetWidth(width) end
        edge:SetColorTexture(r, g, b, a)
        edge:SetShown(not shape)
    end
    local frame, paint, level = target.frame, target.ringPaint, target.frame:GetFrameLevel()
    -- The ring is several textures: a new tooltip repaints it only when its shape, width, colour or level changed.
    if (shape or target.ring) and (not paint or paint.shape ~= shape or paint.width ~= width or paint.r ~= r
        or paint.g ~= g or paint.b ~= b or paint.a ~= a or paint.level ~= level) then
        target.ring = NS.SuiteCore().Skin.PaintRoundedWindowOutline(frame, target.ring, shape and width or 0, r, g, b,
            a, nil, level, true, true, shape)
        paint = paint or {}
        target.ringPaint = paint
        paint.shape, paint.width, paint.level, paint.r, paint.g, paint.b, paint.a = shape, width, level, r, g, b, a
    end
    if target.top ~= top or target.bottom ~= bottom then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", top, "TOPLEFT")
        frame:SetPoint("BOTTOMRIGHT", bottom, "BOTTOMRIGHT")
        target.top, target.bottom = top, bottom
    end
    frame:Show()
end

