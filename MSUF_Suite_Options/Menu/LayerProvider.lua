local _, P = ...
-- The Suite's layers in MSUF's addon-wide 0-30 layer overview (Register.lua registers it as a layer provider).
-- Every layered part of the Suite is a row whether or not its page is open, under the id the previews and the
-- inspector's Layer button use (PreviewLayerMenu.Descriptor: suite.<module>.<key>), so a part, a search hit and
-- MSUF's own list select the one row. A row shows the part's rank on the one scale (its runtime base plus its
-- setting, 0-30; an Auto row the level Auto draws at) and edits through the Suite's history-aware setter, with
-- the same number mapping as the previews (PreviewLayerMenu.Stored). A part Blizzard orders has no row.
-- Menu2 asks for rows only while its overview is open: nothing here runs otherwise.
local Suite, S, Menu = P.Suite, P.S, P.PreviewLayerMenu
local Layers = {}
P.LayerProvider = Layers
local WINDOW_ROW, SHARED_ROWS = "Whole window", { { "barsLayer", "Bars" }, { "iconLayer", "Bar icons" },
    { "nameLayer", "Name" }, { "valueLayer", "Value" } }

-- The info of a plain number layer (the preview's layer(handle) table): Auto when the rule allows -1; nil
-- while the catalog has no such rule.
local function NumberInfo(spec)
    local rule = P.catalog[spec.module].rules[spec.key]
    if not rule then return nil end
    local stored = S.Config(spec.module)[spec.key]
    if type(stored) ~= "number" then stored = rule.default end
    local capable = (rule.min or 0) < 0
    local info = { key = spec.key, base = 0, min = rule.min, max = rule.max,
        value = capable and stored < 0 and (spec.autoRank or 0) or stored }
    if capable then info.auto = stored < 0 end
    return info
end

local function Add(sink, spec, info, write)
    sink:Layer(Menu.Descriptor({
        module = spec.module, scope = spec.scope, label = spec.label, info = info,
        enabled = spec.enabled and true or false,
        write = write or function(value) return P.SetMany(spec.module, { [spec.key] = value }) end,
    }))
end

-- The Minimap artwork is two states: above the map (rank 1) or behind it (rank 0).
local function PlacementRow(sink)
    local layer = P.MinimapPreviewMeta.HANDLES.ornament.layer
    local info = { key = layer[1], value = P.Get("minimap", layer[1]) == layer.front, base = 0, toggle = true, on = 1 }
    Add(sink, { module = "minimap", key = layer[1], scope = "Minimap", label = "Artwork",
        enabled = S.Config("minimap").enabled }, info, function(value)
            return P.SetMany("minimap", { [layer[1]] = value and layer.front or layer.back })
        end)
end

local function AddNumber(sink, spec)
    local info = NumberInfo(spec)
    if info then Add(sink, spec, info) end
end

-- A bar, and its countdown and stacks texts: on Auto a text shows the bar's rank (it draws with the bar).
local function CooldownRows(sink)
    local cooldown = S.Config("cooldownManager")
    for _, slot in ipairs(Suite.CDM.SLOTS) do
        local keys = Suite.CDM.KEYS[slot.key]
        local on, bar = cooldown.enabled and cooldown[keys.on], tonumber(cooldown[keys.layer]) or -1
        AddNumber(sink, { module = "cooldownManager", key = keys.layer, scope = slot.title, label = "Whole bar", enabled = on })
        AddNumber(sink, { module = "cooldownManager", key = keys.cdLayer, scope = slot.title, label = "Countdown",
            autoRank = math.max(0, bar), enabled = on and cooldown[keys.cdText] })
        AddNumber(sink, { module = "cooldownManager", key = keys.stackLayer, scope = slot.title, label = "Charges and stacks",
            autoRank = math.max(0, bar), enabled = on and cooldown[keys.stackText] })
    end
end

local function DataTextRows(sink)
    local data = S.Config("dataTexts")
    for _, id in ipairs(Suite.DataTextBarIDs(data)) do
        local prefix = "bar" .. id
        local name = data[prefix .. "Name"]
        if type(name) ~= "string" or name == "" then name = P.Tr("Bar %d"):format(id) end
        AddNumber(sink, { module = "dataTexts", key = prefix .. "Layer", scope = name, label = "Whole bar",
            enabled = data.enabled and data[prefix .. "Enabled"] })
    end
end

-- A window's own layer, and the layers of the row parts that every window shares.
local function MeterRows(sink)
    local meter = S.Config("damageMeter")
    for i = 1, Suite.DamageMeterMaxWindows do
        AddNumber(sink, { module = "damageMeter", key = "w" .. i .. "Layer", scope = P.Tr("Window %d"):format(i),
            label = WINDOW_ROW, enabled = meter.enabled and i <= meter.windowCount })
    end
    for _, row in ipairs(SHARED_ROWS) do
        AddNumber(sink, { module = "damageMeter", key = row[1], scope = "All windows", label = row[2],
            autoRank = P.DamageMeterPreviewGeometry.AUTO[row[1]], enabled = meter.enabled })
    end
end

local function ActionBarRows(sink)
    local actions = S.Config("actionbars")
    for i = 1, Suite.ActionBarCount do
        AddNumber(sink, { module = "actionbars", key = "bar" .. i .. "Layer", scope = Suite.ActionBarTitles[i],
            label = "Whole bar", enabled = actions.enabled
                and actions["bar" .. i .. "Visibility"] ~= Suite.ActionBarEnum.VISIBILITY.NEVER })
    end
end

local function PlateRows(sink)
    local plates = S.Config("nameplates")
    P.NameplatesLayerRows.Each(function(kind, label, info)
        local rule = P.catalog.nameplates.rules[info.key]
        local on = plates.enabled and P.NameplatesPreviewState.Setting(kind, "look") ~= 2 and (not rule.enableKey or plates[rule.enableKey])
        Add(sink, { module = "nameplates", scope = P.NameplatesEditorGeometry.PlateLabel(kind), label = label,
            key = info.key, enabled = on }, info)
    end)
end

-- The provider function (sink:Layer(descriptor), MSUF_Menu2_LayerOverview.lua).
function Layers.Rows(sink)
    if not P.LoadEditors() then return end
    CooldownRows(sink)
    DataTextRows(sink)
    MeterRows(sink)
    ActionBarRows(sink)
    AddNumber(sink, { module = "xpBar", key = "layer", scope = "Experience", label = "Experience bar",
        enabled = S.Config("xpBar").enabled })
    PlacementRow(sink)
    PlateRows(sink)
end
