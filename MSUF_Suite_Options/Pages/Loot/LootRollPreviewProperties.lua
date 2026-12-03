local _, P = ...
-- The sizes of the loot roll preview (owner rule 3: no size sliders where the
-- preview shows the frame). The selected element's size, or the window's
-- width, row height and font size for the rows, is edited with the shared
-- resize grips and typed in the fields under the selection bar
-- (QualityOfLife/QoLPreviewFields.lua). 0 keeps an element's automatic size; a
-- grip starts from the drawn size then. Nothing runs per frame outside a drag.
local Properties = {}
P.LootRollPreviewProperties = Properties
local Fields, Tr = P.QoLPreviewFields, P.Tr
local ID = "lootRolls"
local WINDOW = { "width", "rowHeight", "fontSize" }
local IN_PREVIEW = { width = true, rowHeight = true, fontSize = true }

local function Rule(key) return P.catalog[ID].rules[key] end

-- The feature's settings grid leaves every size the preview edits out.
function Properties.GridRules(rules)
    local grid = {}
    for _, rule in ipairs(rules) do
        if not rule.lootElement and not IN_PREVIEW[rule.key] then grid[#grid + 1] = rule end
    end
    return grid
end

function Properties.Show(editor, id) Fields.Show(editor, id) end

-- Search finds a size: reveal the feature, select that element, show its set.
local function Prepare(editor, id)
    return function()
        if P.Combat() then return false end
        local group = P.QoLView.FindFeature(ID)
        if group and group.reveal and group.reveal(true) == nil then return false end
        for _, target in ipairs(editor.byElement[id] or {}) do
            if target:IsShown() and editor.kit then
                editor.kit:Select(target)
                break
            end
        end
        Fields.Show(editor, id)
        return true
    end
end

-- The rows: window width and row height, growing from the window's top left.
local function WindowSpec()
    local width, height = Rule("width"), Rule("rowHeight")
    local spec = { mode = "wh", axes = "xy", grow = { 0, 1 } }
    function spec.read() return P.Get(ID, "width"), P.Get(ID, "rowHeight") end
    function spec.clamp(a, b)
        local w, limitA = Fields.Clamp(a, width)
        local h, limitB = Fields.Clamp(b, height)
        return w, h, limitA or limitB, false
    end
    function spec.text(a, b) return ("%s %d · %s %d"):format(Tr(width.label), a or 0, Tr(height.label), b or 0) end
    function spec.write(a, b) return P.SetMany(ID, { width = a, rowHeight = b }) end
    return spec
end

-- An element's drawn size: a text's font size, else the painted height.
local function Drawn(target)
    local source = target and target.source
    if not source then return nil end
    if source.GetFont then
        local _, size = source:GetFont()
        if tonumber(size) then return math.floor(size + .5) end
    end
    local height = tonumber(source:GetHeight())
    return height and math.floor(height + .5) or nil
end

-- 0 keeps an element's automatic size: its field says "Auto" and edits from the drawn size.
local function Auto(editor, id, key)
    if id == "rows" or (tonumber(P.Get(ID, key)) or 0) > 0 then return nil end
    local target = editor.kit and editor.kit:Selected()
    return target and target.element and target.element.id == id and Drawn(target) or nil
end

local function Spec(editor, target)
    if P.Combat() or not target then return nil end
    local element = target.element
    local id = element and element.id or "rows"
    local spec = editor.specs[id]
    if not spec then
        spec = element and Fields.Uniform(ID, element.sizeKey, element.label, function() return Drawn(spec.target) end)
            or WindowSpec()
        editor.specs[id] = spec
    end
    spec.target = target
    return spec
end

-- After every selection change and paint: grips on the selected target.
function Properties.Attach(editor)
    local grips = editor.grips
    if not grips or grips.active then return end
    local selected = editor.kit and editor.kit:Selected()
    grips:Attach(selected and selected:IsShown() and not P.Combat() and selected or nil)
end

function Properties.Build(editor, parent, y, width)
    local ui = editor.ui
    local group = P.QoLView.FindFeature(ID)
    local sets = { { key = "rows", keys = WINDOW } }
    for _, element in ipairs(P.Suite.LootRollElements) do sets[#sets + 1] = { key = element.id, keys = { element.sizeKey } } end
    editor.specs = {}
    y = Fields.Build(editor, { ctx = ui.ctx, id = ID, page = P.QoLView.GetFeaturePage(group),
        section = P.QoLView.FeatureSectionId(group), parent = parent, y = y, width = width, sets = sets,
        prepare = function(id) return Prepare(editor, id) end, auto = function(id, key) return Auto(editor, id, key) end })
    editor.grips = P.PreviewResize.New({ layer = ui.stage,
        spec = function(handle) return Spec(editor, handle) end,
        begin = function() ui.resizing = true end,
        finish = function()
            ui.resizing = nil
            ui.Paint()
        end })
    Fields.Show(editor, "rows")
    return y
end
