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
--   Fields.ForFeature(owner, ctx, id, parent, y, width, sets, select) -> y
--     Build for a feature of the Quality of Life page: a search hit reveals the
--     feature (refused in combat), then select(setId) shows its element
--   Fields.Without(rules, keys) -> the grid rules: those whose key is not in the
--     set keys (the keys a preview's fields edit; nil: all rules)
--   Fields.Write(id, values) -> ok   a drag's values clamped to their rules
--     (min, max, step); only a change is stored, with the rows' own setter
--   Fields.Drag(stage, paint, on) -> the handle controller of a static
--     preview (PreviewInteraction.Handles): no arrow keys, refused in combat,
--     an OnUpdate only while a drag runs; on.select(handle), on.click(handle,
--     button, moved)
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

function Fields.ForFeature(owner, ctx, id, parent, y, width, sets, select)
    local group = P.QoLView.FindFeature(id)
    return Fields.Build(owner, { ctx = ctx, id = id, page = P.QoLView.GetFeaturePage(group),
        section = P.QoLView.FeatureSectionId(group), parent = parent, y = y, width = width, sets = sets,
        prepare = function(set)
            return function()
                if P.Combat() or (group and group.reveal and group.reveal(true) == nil) then return false end
                select(set)
                return true
            end
        end })
end

function Fields.Without(rules, keys)
    if not keys then return rules end
    local grid = {}
    for _, rule in ipairs(rules) do
        if not keys[rule.key] then grid[#grid + 1] = rule end
    end
    return grid
end

function Fields.Write(id, values)
    if P.Combat() then return false end
    local rules, changed, count, last = P.catalog[id].rules, {}, 0, nil
    for key, value in pairs(values) do
        local clamped = Fields.Clamp(value, rules[key])
        if clamped ~= P.Get(id, key) then changed[key], count, last = clamped, count + 1, key end
    end
    if count == 0 then return false end
    if count == 1 then return P.Set(id, last, changed[last]) end
    return P.SetMany(id, changed)
end

function Fields.Drag(stage, paint, on)
    return P.PreviewInteraction.Handles({ frame = stage, Paint = paint }, {
        owner = stage, keys = false, keep = true, manualDrag = true, click = on.click, select = on.select,
        pointerHeld = IsMouseButtonDown and function() return IsMouseButtonDown("LeftButton") end,
        combat = function() return P.Combat() or not stage:IsVisible() end,
        mark = function(handle, selected) P.PreviewInteraction.Outline(handle, selected) end,
    })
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
