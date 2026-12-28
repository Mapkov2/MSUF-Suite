local _, P = ...
-- The DataTexts rows the generic editor rows do not draw (registry flag editor = id; the shell's
-- rows.EDITORS): a bar's own style switch and position, a place's data (the actions of a bar and a
-- place are header chips: DataTextsShellChips.lua), the crest menus, the supplies picker and the
-- "Hide when" conditions, and the rows of several settings in one control (Pages/MergedRows.lua:
-- choice, ...). Rows build once per stored key when their group first opens; the
-- refreshers they add run only while the row shows (EditorSettingRows.Capture).
local M, T, Tr, W = P.M, P.T, P.Tr, P.W
local ID, PAGE = "dataTexts", "suite_dataTexts"
local Editors = {}
P.DataTextsShellEditors = Editors
local Registry = P.DataTextsRegistry
local HALF_GAP = 8

local function Rules() return P.catalog[ID].rules end
local function Width(env) return env.controlWidth end
-- A button row's content height: the row ends as far under its button as under any control.
local function ButtonLine() return P.EditorSettingRows.BUTTON_LINE end

-- Two buttons side by side (left and right half of the row), at y.
local function Pair(env, row, y, first, second)
    local half = (Width(env) - HALF_GAP) / 2
    local a = P.Button(env.ctx, row.frame, first[1], 16, y, half, first[2], first[3], first[4])
    row.widgets[#row.widgets + 1] = a
    if second then
        local b = P.Button(env.ctx, row.frame, second[1], 16 + half + HALF_GAP, y, half, second[2], second[3], second[4])
        row.widgets[#row.widgets + 1] = b
        return y - ButtonLine(), a, b
    end
    return y - ButtonLine(), a
end

local function Meta(key, sectionId) return P.Meta(PAGE, ID, key, "action", sectionId) end
local function Ready() return not P.Combat() end

------------------------------------------------------------------ a bar
-- Own style: switching on copies the current shared style into the bar in one undo step; it is the
-- bar's only switch row (the parts list's switch is Show bar).
function Editors.OwnStyleRow(bar, sectionId)
    local rule = Rules()["bar" .. bar .. "StyleOverride"]
    if not rule then return nil end
    local row = P.RuleRow(PAGE, ID, rule, nil, sectionId)
    if not row then return nil end
    row.set = function(value)
        local values = { [rule.key] = value == true }
        if value and not P.Get(ID, rule.key) then
            for _, key in ipairs(P.Suite.DataTextStyleKeys) do
                values[P.Suite.DataTextBarStyleKey(bar, key)] = P.Get(ID, key)
            end
        end
        P.SetMany(ID, values)
    end
    return row
end

-- A place's data name ("FPS", "Time") as one switch. It shows what the place shows now; a click
-- stores Show or Hide for this place alone, whatever the bar's Labels say.
local function PlaceName(env, row, spec)
    local key = spec.keys[1]
    local rule = Rules()[key]
    local _, bar = Registry.TemplateOf(key)
    local block = key:match("^(bar%d+Slot%d+)")
    local entry = rule and bar and block and P.RuleRow(PAGE, ID, rule, nil, env.sectionId)
    if not entry then return 0 end
    local Suite, modes = P.Suite, P.Suite.DataTextPlaceLabelMode
    entry.kind, entry.values, entry.anchorGrid, entry.label = "toggle", nil, nil, Tr("Show data name")
    entry.get = function()
        local config = P.S.Config(ID)
        local source = Suite.DataTextSourceKeys[config[block] or Rules()[block].default]
        if not Suite.DataTextSourceSupportsName(source) then return false end
        return Suite.DataTextPlaceShowsName(Suite.DataTextEffectiveStyle(config, bar), config, block, source)
    end
    entry.isEnabled = function(explain) return P.RuleEnabled(ID, rule, nil, explain) end
    entry.set = function(value)
        if entry.isEnabled() then P.Set(ID, key, value and modes.SHOW or modes.HIDE) end
    end
    local grid = W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = Width(env), columns = 1, rows = { entry } })
    for _, widget in ipairs(grid.list) do row.widgets[#row.widgets + 1] = widget end
    return grid.bottomY - 6
end

local function OwnStyle(env, row, spec)
    local _, bar = Registry.TemplateOf(spec.keys[1])
    local own = bar and Editors.OwnStyleRow(bar, env.sectionId)
    if not own then return 0 end
    local grid = W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = Width(env), columns = 1, rows = { own } })
    for _, widget in ipairs(grid.list) do row.widgets[#row.widgets + 1] = widget end
    return grid.bottomY - 6
end

-- Position: where the bar sits, as one choice. Free, Top, Bottom, Left and Right are the bar's Dock;
-- the last choice attaches it below the minimap (MinimapDock on, Dock as it was).
local BELOW_MAP = 6

local function PositionData(bar, sectionId)
    local dockKey, mapKey = "bar" .. bar .. "Dock", "bar" .. bar .. "MinimapDock"
    local rule = Rules()[dockKey]
    local data = rule and P.RuleRow(PAGE, ID, rule, nil, sectionId)
    if not data then return nil end
    local values = {}
    for index, text in ipairs(rule.choices) do values[index] = { value = index, text = Tr(text) } end
    values[BELOW_MAP] = { value = BELOW_MAP, text = Tr("Below the minimap") }
    data.label, data.values = Tr("Position"), values
    data.get = function() return P.Get(ID, mapKey) and BELOW_MAP or P.Get(ID, dockKey) end
    P.MapDropdown(data, ID, dockKey, function(value)
        local choice = tonumber(value)
        if choice == BELOW_MAP then return { [mapKey] = true }, mapKey end
        if not choice then return end
        local written = P.ChoiceEdits(ID, dockKey, choice) or { [dockKey] = choice }
        written[mapKey] = false
        return written
    end)
    return data, rule
end

local function Position(env, row, spec)
    local _, bar = Registry.TemplateOf(spec.keys[1])
    if not bar then return 0 end
    local data, rule = PositionData(bar, env.sectionId)
    if not data then return 0 end
    local built = { rows = { data }, pending = { rule }, strings = {} }
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { rule }, 0, Width(env), nil, env.sectionId, 1, built)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y
end

------------------------------------------------------------------ a place
local function MoveSlot(bar, from, to)
    local values = P.Suite.DataTextMoveSlotValues(P.S.Config(ID), bar, from, to)
    if values and P.SetMany(ID, values) then P.DataTextsShell.SelectPlace(to) end
end
Editors.MoveSlot = MoveSlot

------------------------------------------------------------------ module data options
local function MenuButton(env, row, label, key, open)
    local button
    button = P.Button(env.ctx, row.frame, label, 16, -34, Width(env), function() open(button) end, Ready,
        Meta(key, env.sectionId))
    row.widgets[#row.widgets + 1] = button
    return button
end

local function WithCatalogRow(env, row, spec, label, key, open)
    local y = P.EditorShell.Module(ID).rows.CatalogRow(env, row, spec) or 0
    local button = MenuButton(env, row, label, key, open)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", row.frame, "TOPLEFT", T.indent, y - T.spacing.xs)
    return y - T.spacing.xs - ButtonLine()
end

local function CrestCurrencies(env, row, spec)
    return WithCatalogRow(env, row, spec, "Choose crest currencies", "chooseCrestCurrencies",
        function(button) P.DataTextEditors.CrestCurrencyMenu(button) end)
end

local function SeasonStages(env, row, spec)
    return WithCatalogRow(env, row, spec, "Choose observed seasonal stages", "chooseSeasonStages",
        function(button) P.DataTextEditors.SeasonStagesMenu(button) end)
end

local function Supplies(env, row)
    local y, choose
    y, choose = Pair(env, row, 0,
        { "Choose supplies from bags", function() P.ComfortItemMenu(choose, ID, "suppliesItems", "supplies", true) end,
            Ready, Meta("action.supplies", env.sectionId) },
        { "Forget remembered supplies", function()
            local saved = P.Suite.CharacterData("supplies")
            if saved then saved.items = {} end
            P.S.Apply(ID)
        end, Ready, Meta("action.forgetSupplies", env.sectionId) })
    return y
end

-- Gold across characters, then "Clear saved character gold".
local function Gold(env, row, spec)
    local y = P.EditorShell.Module(ID).rows.CatalogRow(env, row, spec) or 0
    local button = P.Button(env.ctx, row.frame, "Clear saved character gold", 16, y - 4, Width(env), P.ClearCharacterGold,
        function() return type(P.Suite.RootDB) == "table" end, Meta("action.clearGold", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    return y - T.spacing.xs - ButtonLine()
end

function Editors.Decided(key)
    local prefix, suffix = key:match("^(bar%d+)LoadCond(%w+)$")
    if not prefix then return false end
    local visibility = prefix .. "Visibility"
    local decided = P.Suite.DataTextDecidedConditions[P.Get(ID, visibility)]
    if decided and decided[suffix] then return true, visibility, "choice" end
    if P.Suite.DataTextInjuryConditions[suffix] then
        local health = prefix .. "LoadCondShowWhenInjured"
        if P.Get(ID, health) then return true, health, true end
    end
    return false
end

-- Every "Hide when" condition of the bar in one block of checkboxes (two columns) under its "Hide when" heading.
-- The note names the settings responsible for the greyed boxes.
local function HideWhen(env, row, spec)
    local heading = P.Text(row.frame, "Hide when", 16, 0, Width(env), nil, "editorLabel")
    local top = -math.ceil(heading:GetStringHeight() or 14) - T.spacing.xs
    local rules, prefix = {}, spec.keys[1]:match("^(bar%d+)")
    for _, key in ipairs(spec.keys) do rules[#rules + 1] = Rules()[key] end
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, rules, top, Width(env), nil, env.sectionId, 2)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    local note = P.Text(row.frame, "", 16, y - T.spacing.xs, Width(env), T.colors.muted)
    local modeKey, healthKey = prefix .. "Visibility", prefix .. "LoadCondShowWhenInjured"
    local lastMode, lastHealth, noteHeight, pending = false, false, 14, false
    M.TrackRefresh(env.ctx, function()
        local byMode = P.Suite.DataTextDecidedConditions[P.Get(ID, modeKey)] ~= nil
        local injured = P.Get(ID, healthKey) == true
        if byMode ~= lastMode or injured ~= lastHealth then
            local label = byMode and Tr("Visibility")
            if injured then
                local health = Tr("Show only below 100% health")
                label = label and label .. " / " .. health or health
            end
            P.SetTranslatedText(note, label and Tr("Greyed boxes are set in \"%s\"."):format(label) or "")
            lastMode, lastHealth = byMode, injured
        elseif not pending then
            return
        end
        local height = 14
        if byMode or injured then
            local measured = note:GetStringHeight()
            pending = P.Suite.IsSecret(measured)
            if pending then return end
            height = math.max(14, math.ceil(measured or 14))
        else
            pending = false
        end
        -- TrackRefresh can run before the editor assigns the initial row height.
        if row.height and height ~= noteHeight then
            row.height = row.height + height - noteHeight
            row.frame:SetHeight(row.height)
        end
        noteHeight = height
    end)
    return y - T.spacing.xs - noteHeight
end

Editors.EDITORS = {
    ownStyle = OwnStyle, position = Position, sourcePicker = P.DataTextsPlaces.Build,
    crestCurrencyMenu = CrestCurrencies, seasonStagesMenu = SeasonStages, suppliesPicker = Supplies, hideWhen = HideWhen,
    goldRow = Gold, placeName = PlaceName,
}
-- The rows of several settings in one control (choice: Text shadow, Bar length; the Basics tab uses the same editor).
for id, build in pairs(P.MergedRows.Editors) do Editors.EDITORS[id] = build end

-- Basics rows of editor settings (W.SettingsRows rows). The bar's position and own style switch are supplied together.
local function BarBasics()
    local bar = Registry.Bar()
    local rows = {}
    if not bar then return rows end
    rows[#rows + 1] = PositionData(bar, PAGE .. "_bar_size")
    rows[#rows + 1] = Editors.OwnStyleRow(bar, PAGE .. "_bar_look")
    return rows
end
Editors.BASICS = { position = BarBasics, ownStyle = BarBasics }
