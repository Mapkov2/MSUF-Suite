local _, P = ...
-- Exact sizes and grip specs of the Quality of Life accordion previews that
-- use the current preview UX (loot roll window, minimal loot window,
-- navigation). Owner rule 3: a size whose frame the preview shows has no
-- slider; it is edited with the shared resize grips (Menu/PreviewResize.lua)
-- and typed in number fields under the preview's selection bar. Each
-- selectable element owns one set of fields; the sets are built once with the
-- accordion (search finds every field) and only the selected set shows.
--   Fields.Build(owner, spec) -> y
--     owner   the preview editor (holds sizeViews, sizeShown; Menu/PreviewFields.lua
--             draws the fields)
--     spec    ctx, id (catalog module), page, section, parent, y, width,
--             sets = { { key = set id, keys = { rule keys } }, ... },
--             prepare(setId) -> function: search reveals the feature and
--             selects that element before it focuses the field,
--             auto(setId, key) -> the drawn size while 0 keeps it automatic
--             (optional; the field shows "Auto")
--   Fields.Show(owner, setId)   the selected element's set (nil: none)
--   Fields.Clamp(value, rule, floor) -> value, atLimit
--   Fields.Uniform(id, key, label, drawn) -> a uniform grip spec for one size
--     (drawn() resolves an automatic 0 to the drawn size)
local Fields = {}
P.QoLPreviewFields = Fields
local Tr = P.Tr
local FIELD_W, LABEL_X = 290, 32

-- A field with its own search identity (these settings have no inspector row).
local function Data(spec, key, setId)
    local rule = P.catalog[spec.id].rules[key]
    local data = P.PreviewFields.Rule(spec.id, key, {
        unit = not key:lower():find("font", 1, true) and P.PreviewFields.PX or nil,
        enabled = function() return P.RuleEnabled(spec.id, rule, nil, false, true) ~= false end,
        auto = spec.auto and function() return spec.auto(setId, key) end })
    data.search = { page = spec.page, module = spec.id, key = key, section = spec.section,
        keywords = { rule.label, Tr(rule.label) }, prepare = spec.prepare(setId) }
    return data
end

-- One bar per set. Its searchable fields keep the same frames across resizes.
local function BuildSet(owner, spec, set)
    local bar = P.PreviewFields.New(spec.ctx, owner.sizePanel, { width = FIELD_W, indent = LABEL_X, columns = P.PreviewFields.Columns })
    bar:SetPoint("TOPLEFT", owner.sizePanel, "TOPLEFT", 0, 0)
    for _, key in ipairs(set.keys) do owner.sizeBoxes[key] = bar:Field(key, Data(spec, key, set.key)).box end
    owner.sizeViews[set.key] = bar
end

function Fields.Build(owner, spec)
    local panel = CreateFrame("Frame", nil, spec.parent)
    owner.sizeViews, owner.sizeBoxes, owner.sizeShown, owner.sizePanel = {}, {}, nil, panel
    owner.sizeSets = spec.sets
    for _, set in ipairs(spec.sets) do BuildSet(owner, spec, set) end
    return Fields.Layout(owner, spec.y, spec.width)
end

function Fields.Layout(owner, y, width)
    local panel, height = owner.sizePanel, 0
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", panel:GetParent(), "TOPLEFT", 0, y)
    for _, set in ipairs(owner.sizeSets) do
        local bar = owner.sizeViews[set.key]
        height = math.max(height, bar:ShowFields(set.keys, width))
        bar:SetShown(owner.sizeShown == set.key)
    end
    panel:SetSize(width + 32, math.max(1, height))
    return y - height - 4
end

function Fields.Show(owner, setId)
    local views = owner.sizeViews
    if not views or owner.sizeShown == setId then return end
    owner.sizeShown = setId
    for key, body in pairs(views) do body:SetShown(key == setId) end
end

function Fields.Clamp(value, rule, floor)
    local step = rule.step or 1
    local rounded = math.floor((value or 0) / step + .5) * step
    local clamped = math.max(floor or rule.min, math.min(rule.max, rounded))
    return clamped, clamped ~= rounded
end

function Fields.Uniform(id, key, label, drawn)
    local rule = P.catalog[id].rules[key]
    local spec = { mode = "uniform" }
    function spec.read()
        local value = P.Get(id, key)
        if tonumber(value) and value > 0 then return value end
        return drawn and drawn() or nil
    end
    function spec.clamp(value)
        local clamped, limit = Fields.Clamp(value, rule, math.max(1, rule.min or 1))
        return clamped, nil, limit, false
    end
    function spec.text(value) return ("%s %d"):format(Tr(label), value or 0) end
    function spec.write(value) return P.Set(id, key, value) end
    return spec
end
