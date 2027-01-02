local _, P = ...
-- The exact values under the DataTexts preview (pattern v2 item 8, owner rule 3: geometry is edited
-- in the preview, its exact numbers live in the fields under it, never in the inspector) in the
-- shared fields of every editor page (Menu/PreviewFields.lua: its columns, the unit in the label, the
-- changed mark with a reset, "Auto" for a stored -1), and the layer options of the Layer chip (the
-- bar's layer is edited in MSUF's layer overview, Menu/PreviewLayerMenu.lua):
--   Whole data bar (a bar tab)  Width, Height, X, Y (the screen position; MSUF Edit Mode moves it
--                               too), Gap below the minimap
--   a place                     Width share (Fixed width), Scale
--   Bag medallion  Size         Text  Text size
-- The fields are the registry's preview-edited settings of the selected part on the scope (one per
-- key, the rule's min/max/step, the registry's requires), built on the first selection and kept;
-- values repaint with the page refreshers. Nothing per frame.
local Tr = P.Tr
local ID = "dataTexts"
local Registry = P.DataTextsRegistry
local Fields = {}
P.DataTextsShellFields = Fields
local MARGIN, LIFT = 12, 8
local LABELS = { X = "X", Y = "Y", MinimapDockGap = "Gap", Width = "Width", Height = "Height",
    Weight = "Width share", Scale = "Scale", BagBadgeSize = "Size", bagBadgeSize = "Size", FontSize = "Text size",
    fontSize = "Text size" }
-- A share and a scale are percents.
local PERCENTS = { Weight = true, Scale = true }

local function Module() return P.EditorRegistry.Module(ID) end
local function Rule(key) return P.catalog[ID].rules[key] end

local function Suffix(key)
    local template = Registry.TemplateOf(key) or key
    return (template:gsub("^bar%*", ""):gsub("^Slot%d+", ""))
end

local function Label(key)
    local suffix, rule = Suffix(key), Rule(key)
    return LABELS[suffix] or LABELS[key] or rule and rule.label or key
end

local function Unit(key)
    return PERCENTS[Suffix(key)] and P.PreviewFields.PERCENT or P.PreviewFields.UnitOf(key)
end

-- The registry's condition of a setting ("bar*Dock=1"), on the key's bar.
local function Met(key, record)
    local requires = record and record.requires
    if not requires then return true end
    local _, bar = Registry.TemplateOf(key)
    local name, value = requires:gsub("%*", tostring(bar or "")):match("^([^=]+)=(.*)$")
    return not name or tostring(P.Get(ID, name)) == value
end

local function Data(entry)
    local key, record = entry.key, entry.record
    local rule, link = Rule(key), P.LinkedText.Find(ID, key)
    return P.PreviewFields.Rule(ID, key, { label = Tr(Label(key)), unit = Unit(key),
        get = link and function() return link:Get(key) end,
        set = function(value)
            if link then return link:Set(key, value) end
            return P.SetMany(ID, { [key] = value })
        end,
        enabled = function() return P.RuleEnabled(ID, rule) == true and Met(key, record) end })
end

-- The part's preview-edited keys on the scope (registry order) that have a rule; the layer has no field.
local function Plan(partKey, scope)
    local entries = {}
    if partKey:match("^place%d+$") and Registry.BarOf(scope) then
        for _, suffix in ipairs({ "Width", "X", "Y" }) do
            local key = scope .. suffix
            if Rule(key) then entries[#entries + 1] = { key = key, id = key, record = Module().registry.Setting(key) } end
        end
    end
    for _, entry in ipairs(P.PreviewFields.PartKeys(Module(), partKey, scope)) do
        if Rule(entry.key) and entry.kind ~= "layer" then
            entry.id = entry.key
            entries[#entries + 1] = entry
        end
    end
    return entries
end

-- Shows the exact values of the selected part; focuses the field of key (Select in preview, search).
function Fields.Show(ui, key)
    local bar, preview = ui and ui.dataTextFields, ui and ui.preview
    if not bar or not preview or P.Combat() then return end
    local partKey, scope = ui.inspectedKey or "bar", P.EditorRegistry.Scope(Module())
    local width = math.floor(preview.host:GetWidth() or 0) - 2 * MARGIN
    local height = bar:Show(Plan(partKey, scope), Data, width)
    preview:SetFooter(height > 0 and height + LIFT or 0)
    if key then bar:FocusField(key) end
end

-- After every selection change: the grips on the element, the fields of its part.
function Fields.Refresh(ui, key)
    if not (ui and ui.preview) then return end
    P.DataTextsShellPreview.Refresh(ui)
    Fields.Show(ui, key)
end

function Fields.Attach(ui)
    local preview = ui.preview
    if not preview then return end
    local bar = P.PreviewFields.New(ui.ctx, preview.host, { columns = P.PreviewFields.Columns })
    bar:SetPoint("BOTTOMLEFT", preview.host, "BOTTOMLEFT", MARGIN, LIFT)
    ui.dataTextFields = bar
    P.DataTextsShellPreview.Attach(ui)
    preview.host:HookScript("OnSizeChanged", function()
        if P.EditorShell.PageAttached(ui) then Fields.Show(ui) end
    end)
    Fields.Show(ui)
end

-- The Layer chip names the bar's layer for MSUF's layer overview, on a bar tab.
function Fields.LayerOptions(ui)
    local preview, bar = ui and ui.preview, Registry.Bar()
    local sample = preview and preview.sample
    if not (sample and bar and sample:IsShown()) then return nil end
    local key = "bar" .. bar .. "Layer"
    local rule = Rule(key)
    if not rule then return nil end
    local name = P.DataTextPage.BarName(bar)
    return {
        module = ID, selected = sample,
        candidates = function() return { sample } end,
        layer = function()
            local value = P.Get(ID, key)
            return P.PreviewLayerMenu.Number(key, value or rule.default)
        end,
        label = function() return name end,
        scope = function() return name end,
        write = function(_, value) return P.SetMany(ID, { [key] = value }) end,
        select = function() P.DataTextsShell.SelectElement("bar") end,
    }
end

-- The Suite's own layer menu (an older host): the bar's layer at the chip.
function Fields.OpenLayer(ui, anchor)
    local opts = not P.Combat() and Fields.LayerOptions(ui)
    return opts and P.PreviewLayerMenu.Open(anchor or opts.selected, opts) or false
end
