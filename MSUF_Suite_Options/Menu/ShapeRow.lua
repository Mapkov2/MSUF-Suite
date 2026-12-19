local _, P = ...
-- The "Shape" row of a module's look page (STYLE > Shapes, Core/Shape.lua): Like everything, with a small picture
-- of the shape everything has, then Square, Rounded and Slanted. A click writes the module's own choice in one undo
-- step. While the module keeps a shape of its own, its chosen chip and a dot after the row title turn orange. A row
-- for Menu/LookPage.lua: P.ShapeRow(targetId) goes into a look page's spec.rows. A module with shapes of its own
-- (the Minimap's Circle and Wide) lists them after the four as `own`: { key, base, { name, value, picture, width,
-- height, available }, ... }; one writes key, and a family chip writes key = base back with the family in one undo step.
-- The page-wide targets (Windows and menus, Buttons and switches: keys of the shapes module, Skinning's look page)
-- get the same row under their own label.
local T, Tr = P.T, P.Tr
local Shape, Page = P.Suite.Shape, P.LookPage
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local MEDIA = "Interface\\AddOns\\MSUF_Suite\\Media\\"
local PICTURES = { square = "Interface\\Buttons\\WHITE8X8", rounded = MEDIA .. "PressRound.tga",
    slanted = MEDIA .. "Nameplates\\SlantedHealthMask.tga" }
local CHOICES = { { "Like everything" }, { "Square", "square" }, { "Rounded", "rounded" }, { "Slanted", "slanted" } }
local LIKE = 1
local OWN = { 1, 0.58, 0.16 }

local function Own() return T.colors.warning or OWN end
-- The Shapes page's Own chips and preview dots use the same orange (Pages/Shapes).
P.ShapeOwnColor = Own

-- An orange dot `size` px on `parent`: a target that keeps its own shape (row titles here, the Shapes page's preview).
function P.ShapeOwnDot(parent, size)
    local dot, color = parent:CreateTexture(nil, "OVERLAY"), Own()
    dot:SetSize(size, size)
    dot:SetTexture(PICTURES.rounded)
    dot:SetVertexColor(color[1], color[2], color[3], 1)
    return dot
end

-- Repaints the picture only when its family or lean changed; lean 2 is the mirror of lean 1.
local function Picture(chip, family, lean)
    if chip.family == family and chip.lean == lean then return end
    chip.family, chip.lean = family, lean
    chip.picture:SetTexture(PICTURES[family])
    if family == "slanted" and lean == 2 then chip.picture:SetTexCoord(1, 0, 0, 1) else chip.picture:SetTexCoord(0, 1, 0, 1) end
end
-- The Shapes page's list draws its rows' pictures the same way (Pages/Shapes/Shapes.lua).
P.ShapePicture = Picture

-- The dot after the row title, made by the first chip once the page has its rows.
local function Dot(chip)
    if chip.dot then return chip.dot end
    for _, built in ipairs(chip.page.rows) do
        if built.items[1] == chip then
            local dot = P.ShapeOwnDot(chip:GetParent(), 6)
            dot:SetPoint("LEFT", built.head.title, "RIGHT", 6, 0)
            chip.dot = dot
        end
    end
    return chip.dot
end

-- LookPage row.mark (PaintMarks): on = this chip is the saved choice.
local function PaintMark(chip, on)
    local target = Shape.Target(chip.target)
    local global, _, lean = Shape.Global()
    chip.markColor = on and chip.value ~= LIKE and Own() or nil
    Page.SetSelected(chip, on)
    if not chip.item.own then Picture(chip, chip.shape or global, lean) end
    if chip.value == LIKE then
        local dot, color = Dot(chip), Own()
        dot:SetVertexColor(color[1], color[2], color[3], 1)
        dot:SetShown(target:IsOwn())
    end
end

local function Choose(chip)
    if P.Combat() then return end
    local target, item = Shape.Target(chip.target), chip.item
    if item.own then
        P.Set(target.owner, item.own.key, chip.value)
    elseif item.reset then
        P.SetMany(target.owner, { [target.key] = chip.value, [item.reset.key] = item.reset.base })
    else
        P.Set(target.owner, target.key, chip.value)
    end
    chip.page:Refresh(true)
end

-- LookPage row.make: LookPage's chip surface with a picture and the name (FlowChips sizes it by frame.text).
local function Chip(page, parent, item)
    local chip = Page.Surface(parent)
    chip.page, chip.item, chip.target, chip.value, chip.shape = page, item, item.target, item.value, item.shape
    chip.picture = PixelLayoutRegion(chip:CreateTexture(nil, "ARTWORK"))
    chip.picture:SetSize(item.width or 16, item.height or 10)
    chip.picture:SetPoint("LEFT", chip, "LEFT", 10, 0)
    if item.own then chip.picture:SetTexture(item.picture) end
    local muted = T.colors.muted
    chip.picture:SetVertexColor(muted[1], muted[2], muted[3], 1)
    chip.text = T.Font(chip, "GameFontHighlight", "", T.colors.text)
    chip.text:SetPoint("LEFT", chip.picture, "RIGHT", 6, 0)
    P.SetTranslatedText(chip.text, Tr(item.name))
    chip:SetScript("OnClick", Choose)
    -- A module's own Shape row has its home in the module's editor registry; a page-wide target's row is its control.
    local target = Shape.Target(item.target)
    if item.value == LIKE and not target.row then
        P.M.RegisterControlMetadata(chip, P.Meta(page.spec.page, target.owner, target.key), target.label, "button")
    end
    return chip
end

function P.ShapeRow(targetId, own)
    local target = Shape.Target(targetId)
    assert(target.key, "no Shape row for " .. targetId .. ": set row = true in Catalog/Shapes.lua")
    local items = {}
    for value, choice in ipairs(CHOICES) do
        items[value] = { name = choice[1], shape = choice[2], value = value, target = targetId, reset = own,
            get = function()
                return P.Get(target.owner, target.key) == value and (not own or P.Get(target.owner, own.key) == own.base)
            end }
    end
    for _, extra in ipairs(own or {}) do
        items[#items + 1] = { name = extra.name, value = extra.value, picture = extra.picture, width = extra.width,
            height = extra.height, available = extra.available, target = targetId, own = own,
            get = function() return P.Get(target.owner, own.key) == extra.value end }
    end
    return { kind = "chips", title = target.row and "Shape" or target.label, make = Chip, mark = PaintMark,
        items = items }
end
