local _, P = ...
-- The "Shape" row of a module's look page (STYLE > Shapes, Core/Shape.lua): Like everything, with a small picture
-- of the shape everything has, then Square, Rounded and Slanted. A click writes the module's own choice in one undo
-- step. While the module keeps a shape of its own, its chosen chip and a dot after the row title turn orange. A row
-- for Menu/LookPage.lua: P.ShapeRow(targetId) goes into a look page's spec.rows. A module with shapes of its own
-- (the Minimap's Circle and Wide) lists them at load with P.ShapeOwnShapes; they follow the four. The Shapes page's
-- dropdowns and the Shape setting's settings row (an inspector, a Quality of Life section) offer the same choices
-- (P.ShapeChoices, P.ShapeValues), show the same (P.ShapeValue) and write them the same way (P.ShapePick).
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
local owns, choices = {}, {}

local function Own() return T.colors.warning or OWN end
-- The Shapes page's dropdowns and preview dots use the same orange (Pages/Shapes).
P.ShapeOwnColor = Own

-- An orange dot `size` px on `parent`: a target that keeps its own shape (row titles here, the Shapes page).
function P.ShapeOwnDot(parent, size)
    local dot, color = parent:CreateTexture(nil, "OVERLAY"), Own()
    dot:SetSize(size, size)
    dot:SetTexture(PICTURES.rounded)
    dot:SetVertexColor(color[1], color[2], color[3], 1)
    return dot
end

-- A module's shapes of its own, after the four: { key, { name, value, picture, width, height, available }, ... }.
-- One of them writes key; a family puts key back at its default (the module's old shape setting: Shape Entry:Pick).
function P.ShapeOwnShapes(targetId, own) owns[targetId] = own end

-- The choice the target shows (its chip, its dropdown on the Shapes page): one of its module's own shapes that its
-- setting holds, else Like everything while it follows the page, else the family its own shape is named (an old
-- setting's too: Rounded health bars show Rounded); nil for a shape no choice names (Mixed, an action bar's Circle).
function P.ShapeShown(target, items)
    for index = #CHOICES + 1, #items do
        local item = items[index]
        if P.Get(target.owner, item.own.key) == item.value then return item end
    end
    if not target:IsOwn() then return items[LIKE] end
    local label = target:OwnLabel()
    for index = LIKE + 1, #CHOICES do
        if items[index].name == label then return items[index] end
    end
end

-- The target's choices, made once: Like everything, Square, Rounded, Slanted (value 1-4; shape and picture: the
-- family's), then its module's own shapes (own: their table, value: its key's). index: the choice's place here;
-- get: the choice is the one shown.
function P.ShapeChoices(target)
    local items = choices[target.id]
    if items then return items end
    items = {}
    for value, choice in ipairs(CHOICES) do
        items[value] = { name = choice[1], shape = choice[2], picture = PICTURES[choice[2]], value = value,
            target = target.id }
    end
    local own = owns[target.id]
    for _, extra in ipairs(own or {}) do
        items[#items + 1] = { name = extra.name, value = extra.value, picture = extra.picture, width = extra.width,
            height = extra.height, available = extra.available, target = target.id, own = own }
    end
    for index, item in ipairs(items) do
        item.index = index
        item.get = function() return P.ShapeShown(target, items) == item end
    end
    choices[target.id] = items
    return items
end

-- Fills `values` with a dropdown's list for the target (the Shapes page's, a settings row's): the choices its page
-- offers now (an own shape only while the module can draw it, read again at each fill), the module's own after a
-- heading. Each list entry is made once in `entries` (the caller's); its value is the choice's index.
function P.ShapeValues(target, values, entries)
    local count, headed = 0, false
    for index, choice in ipairs(P.ShapeChoices(target)) do
        if not choice.available or choice.available() then
            if choice.own and not headed then
                entries.own = entries.own or { header = true, dividerBefore = true,
                    text = Tr("%s's own shapes"):format(Tr(target.label)) }
                headed, count = true, count + 1
                values[count] = entries.own
            end
            entries[index] = entries[index] or { value = index, text = choice.name, icon = choice.picture, choice = choice }
            count = count + 1
            values[count] = entries[index]
        end
    end
    for index = #values, count + 1, -1 do values[index] = nil end
    return values
end

-- The value a dropdown for the target shows: the index of the choice shown, else "Own: <shape>" for a shape no
-- choice names.
function P.ShapeValue(target)
    local shown = P.ShapeShown(target, P.ShapeChoices(target))
    return shown and shown.index or Tr("Own: %s"):format(Tr(target:OwnLabel()))
end

-- A pick in one undo step: the target's choice, and its module's old shape settings back at their defaults so the
-- module draws what was picked (Shape Entry:Pick); one of its own shapes writes its key with the choice Like
-- everything. A single setting goes through P.Set, which names the step after it.
local function ShapeEdits(target, item)
    local own = item.own
    local values = target:Pick(own and LIKE or item.value)
    if own then values[own.key] = item.value end
    return values
end

function P.ShapePick(target, item)
    if P.Combat() then return false end
    local values = ShapeEdits(target, item)
    local key, value = next(values)
    if next(values, key) == nil then return P.Set(target.owner, key, value) end
    return P.SetMany(target.owner, values)
end

-- A target's Shape setting in a settings row (an editor's inspector, a Quality of Life section) is the same control
-- as its Shape row and the Shapes page's dropdown: their list and value, a pick through P.ShapePick, and the value
-- orange while the target keeps a shape of its own (Controls.lua stateColor).
local byKey
local function TargetOf(id, key)
    if not byKey then
        byKey = {}
        for _, target in ipairs(Shape.Targets()) do
            if target.key then byKey[target.owner .. "." .. target.key] = target end
        end
    end
    return byKey[id .. "." .. key]
end

local RuleRow = P.RuleRow
function P.RuleRow(pageKey, id, rule, keyFn, sectionId)
    local row = RuleRow(pageKey, id, rule, keyFn, sectionId)
    local target = row and row.kind == "dropdown" and TargetOf(id, rule.key)
    if not target then return row end
    local items, list, entries = P.ShapeChoices(target), {}, {}
    row.values = function() return P.ShapeValues(target, list, entries) end
    row.get = function() return P.ShapeValue(target) end
    row.previewValues = function(value)
        local item = items[tonumber(value)]
        if item then return ShapeEdits(target, item) end
    end
    row.set = function(value)
        local item = items[tonumber(value)]
        if item then return P.ShapePick(target, item) end
    end
    row.stateColor = function() return target:IsOwn() and Own() or T.colors.text end
    return row
end

-- Repaints the picture only when its family or lean changed; lean 2 is the mirror of lean 1.
local function Picture(chip, family, lean)
    if chip.family == family and chip.lean == lean then return end
    chip.family, chip.lean = family, lean
    chip.picture:SetTexture(PICTURES[family])
    if family == "slanted" and lean == 2 then chip.picture:SetTexCoord(1, 0, 0, 1) else chip.picture:SetTexCoord(0, 1, 0, 1) end
end

-- The built row (LookPage page.rows) whose first chip is `chip`.
local function Built(chip)
    for _, built in ipairs(chip.page.rows) do
        if built.items[1] == chip then return built end
    end
end

-- The dot after the row title, made by the first chip once the page has its rows.
local function Dot(chip)
    if chip.dot then return chip.dot end
    local dot = P.ShapeOwnDot(chip:GetParent(), 6)
    dot:SetPoint("LEFT", Built(chip).head.title, "RIGHT", 6, 0)
    chip.dot = dot
    return dot
end

-- A landing on the row (the Shapes page's ›, the search's exact path): the look column scrolls to its title.
local function Reveal(chip)
    local _, _, _, _, y = Built(chip).head.title:GetPoint(1)
    local holder = chip.page.holder
    P.BasicsPanel.Scroll(holder, -(y or 0) - 8)
    P.BasicsPanel.Thumb(holder, holder.clip, holder.contentHeight or 0, holder.offset or 0)
    return true
end

-- LookPage row.mark (PaintMarks): on = this chip is the choice shown.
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
    P.ShapePick(Shape.Target(chip.target), chip.item)
    chip.page:Refresh(true)
end

-- LookPage row.make: LookPage's chip surface with a picture and the name (FlowChips sizes it by frame.text).
local function Chip(page, parent, item)
    local chip = Page.Surface(parent)
    chip.page, chip.item, chip.target, chip.value, chip.shape = page, item, item.target, item.value, item.shape
    chip.choice = true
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
    -- A module's own Shape row has its home in the module's editor registry; a page-wide target's row is its control,
    -- and a landing on it (the Shapes page's ›) scrolls the look column to it.
    local target = Shape.Target(item.target)
    if item.value == LIKE and not target.row then
        P.M.RegisterControlMetadata(chip, P.Meta(page.spec.page, target.owner, target.key), target.label, "button")
        P.HM.SetSearchTargetPrepare(chip, function() return Reveal(chip) end)
    end
    return chip
end

function P.ShapeRow(targetId)
    local target = Shape.Target(targetId)
    assert(target.key, "no Shape row for " .. targetId .. ": set row = true in Catalog/Shapes.lua")
    return { kind = "chips", title = target.row and "Shape" or target.label, make = Chip, mark = PaintMark,
        items = P.ShapeChoices(target) }
end
