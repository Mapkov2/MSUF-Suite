local _, P = ...
-- The registry's editor ids (NameplatesRegistry.lua, setting flag `editor`)
-- and the builders that already exist for them, hosted as rows of the
-- inspector's All settings (NameplatesSettingRows.lua, the shared
-- Menu/EditorSettingRows.lua). Overlay editors ("overlay:<id>") open
-- NameplatesOverlay.lua instead. The aggro border row keeps its link to MSUF's
-- shared aggro border and the interrupt row its link to the shared castbar
-- settings (the old page's links, restored).
local M, Tr, HM = P.M, P.Tr, P.HM
local Rows = P.NameplatesSettingRows
local PAGE, ID = Rows.PAGE, Rows.ID
local Editors = { choice = P.MergedRows.Editors.choice, numberOff = P.MergedRows.Editors.numberOff,
    sliderOff = P.MergedRows.Editors.sliderOff }
Rows.EDITORS = Editors

-- Blizzard owns the aura scale override per CVar. Zero releases it and keeps the stored custom percentage.
function Editors.auraSize(env, row, spec)
    local modeKey, valueKey = spec.keys[1], spec.keys[2]
    local rule, mode = Rows.Rule(valueKey), Rows.Rule(modeKey)
    if not (rule and mode) then return Rows.CatalogRow(env, row, spec) end
    local y = Rows.NumberField(env, row, { label = Tr("Aura icon size (%, 0 = Blizzard)"), min = 0, max = rule.max,
        step = rule.step, enabled = function() return P.RuleEnabled(ID, mode) end,
        get = function() return P.Get(ID, modeKey) == 2 and P.Get(ID, valueKey) or 0 end,
        set = function(value)
            if value == 0 then return P.Set(ID, modeKey, 1) end
            return P.SetMany(ID, { [modeKey] = 2, [valueKey] = math.max(rule.min, math.min(rule.max, value)) })
        end })
    if row.box and M.RegisterControlMetadata then
        M.RegisterControlMetadata(row.box, P.Meta(PAGE, ID, valueKey, "setting", env.sectionId), rule.label, "textinput")
    end
    return y
end

local function Textures() return P.NameplateBarTextures.Editors end

-- A row of host values (no catalog rule): no second search identity, as the
-- host's own Fonts page keeps the real control.
local function HostRows(env, row, data, keys)
    P.BasicsView.Anonymous(data)
    local bottom = Rows.PlainRows(env, row, data, keys)
    for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, row.frame) end
    return bottom
end

-- The four edge buttons of a health or power gradient (NameplateBarTextures).
function Editors.gradientDirection(env, row, spec)
    local prefix = spec.keys[1]:gsub("Dir%a+$", "")
    row.label = P.Text(row.frame, "Gradient direction", 16, -2, env.controlWidth)
    local editors = Textures()
    if not editors then return -20 end
    local before = select("#", row.frame:GetChildren())
    editors.gradient(env.ctx, row.frame, prefix, 16, -20, PAGE, env.sectionId)
    for index, child in ipairs({ row.frame:GetChildren() }) do
        if index > before then
            for _, button in ipairs({ child:GetChildren() }) do row.widgets[#row.widgets + 1] = button end
        end
    end
    return -102
end

-- Shared / On / Off for the aggro border (NameplateBarTextures AggroModeRow).
function Editors.aggroMode(env, row)
    local rule = Rows.Proxy(Rows.Rule(P.NameplatesRegistry.Stored(P.NameplatesWorkspace.Kind(), "highlightAggro")))
    local built = P.RuleRows(PAGE, ID, { rule }, nil, env.sectionId)
    local editors = Textures()
    if editors then editors.aggro(built) end
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { rule }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    for _, entry in ipairs(entries) do row.widgets[#row.widgets + 1] = entry.widget end
    -- Only where MSUF has the shared aggro border (the Shared choice above).
    if P.Suite.HostBridge.SharedAggroBorderEnabled() ~= nil then
        local button = P.Button(env.ctx, row.frame, "Edit Shared Aggro border", 16, y, math.min(env.controlWidth, 240),
            function() if not P.Combat() then P.Suite.HostBridge.OpenSharedAggroBorder(M) end end, nil,
            P.Meta(PAGE, ID, "action.sharedAggro", "action", env.sectionId))
        row.widgets[#row.widgets + 1] = button
        y = y - 34
    end
    return y
end

-- The drag rows that order the highlight borders.
function Editors.highlightPriorityRows(env, row)
    local editors = Textures()
    if not editors then return 0 end
    local before = select("#", row.frame:GetChildren())
    local y = editors.priority(env.ctx, row.frame, env.controlWidth, nil, 0, true)
    for index, child in ipairs({ row.frame:GetChildren() }) do
        if index > before then row.widgets[#row.widgets + 1] = child end
    end
    return y
end

-- The bar look of a plate type as one dropdown: its first choice is the bar look of MSUF's unit frames (the type's own
-- look switch off), the others are the fill textures of its own look; a texture turns the own look on. data: the
-- data row of the type's fill texture, overrideRow: the one of its own look switch.
local FOLLOW = "__msuf_bar_look__"
function Rows.BarLook(data, overrideRow, overrideKey)
    local shared, textures, get, set = P.Suite.HostBridge.SharedNameplateBars, data.values, data.get, data.set
    local function Available() return shared and shared() ~= nil end
    data.label = Tr("Health bar look")
    data.values = function()
        local values = {}
        if Available() then values[1] = { value = FOLLOW, text = Tr("MSUF unit frames' bar look") } end
        for _, entry in ipairs(textures()) do values[#values + 1] = entry end
        return values
    end
    data.get = function()
        if Available() and not P.Get(ID, overrideKey) then return FOLLOW end
        return get()
    end
    data.set = function(value)
        if value == FOLLOW then return overrideRow.set(false) end
        return set(value)
    end
end

-- The own look switch and the fill texture of a plate type share this row (registry control barLook).
function Editors.barLook(env, row, spec)
    local fillKey, overrideKey
    for _, key in ipairs(spec.keys) do
        if key:match("BarsOverride$") then overrideKey = key else fillKey = key end
    end
    local fill, override = Rows.Rule(fillKey), Rows.Rule(overrideKey)
    if not (fill and override) then return Rows.CatalogRow(env, row, spec) end
    local proxy = Rows.Proxy(fill)
    local built = P.RuleRows(PAGE, ID, { proxy }, nil, env.sectionId)
    if not built.rows[1] then return Rows.CatalogRow(env, row, spec) end
    Rows.BarLook(built.rows[1], P.RuleRow(PAGE, ID, Rows.Proxy(override), nil, env.sectionId), overrideKey)
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { proxy }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    for _, entry in ipairs(entries) do row.widgets[#row.widgets + 1] = entry.widget end
    return y
end

-- A shape setting of a plate type, and under it the same setting for every plate type. MSUF's Bars page had one
-- Nameplates switch and one cut direction that wrote every type at once; the keys and values are the same
-- (NameplateBarTextures.EveryType). The switch reads on while every type has the shape on.
local function EveryPlateType(legacy, isSwitch)
    return function(env, row, spec)
        local textures = P.NameplateBarTextures
        local keys, y = textures.Expand({ legacy }), Rows.CatalogRow(env, row, spec)
        local rule = Rows.Rule(keys[1])
        if not rule or #keys < 2 then return y end
        local data = { id = "every." .. legacy, kind = isSwitch and "toggle" or "dropdown",
            label = Tr(isSwitch and "On for every plate type" or "Cut direction for every plate type") }
        if isSwitch then
            data.get = function() return textures.AllOn(keys) end
            data.set = function(value) textures.EveryType(keys, value == true) end
        else
            data.values = function()
                local values = {}
                for index, choice in ipairs(rule.choices) do values[index] = { value = index, text = Tr(choice) } end
                return values
            end
            data.get = function() return P.Get(ID, keys[1]) end
            data.set = function(value) textures.EveryType(keys, tonumber(value) or rule.default) end
        end
        local frame = CreateFrame("Frame", nil, row.frame)
        frame:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, y)
        frame:SetSize(env.width, 30)
        local grid = P.W.SettingsRows(env.ctx, frame, { x = 16, y = 0, width = env.controlWidth, columns = 1, rows = { data } })
        for _, widget in ipairs(grid.list) do row.widgets[#row.widgets + 1] = widget end
        local control = grid.controls[data.id]
        M.TrackRefresh(env.ctx, function() control:SetEnabled(not P.Combat() and P.RuleEnabled(ID, rule) == true) end)
        return y + grid.bottomY
    end
end
Editors.slantedAll = EveryPlateType("enemySlantedHealth", true)
Editors.roundedAll = EveryPlateType("roundedHealth", true)
-- The slanted bar's cut direction: its own (hidden) choice rule.
Editors.slantedCut = EveryPlateType("slantedDirection", false)

-- MSUF's interrupt-ready glow: a host setting, shown with the way there,
-- and the way to MSUF's shared castbar settings (interrupt shake and look).
function Editors.kickReadyLink(env, row, spec)
    -- No menu path in the note: MSUF 7 has the setting under Cast Bars, MSUF 8 under Frame Defaults; "Open" leads there.
    local text = P.Suite.HostBridge.KickReady() and "Set in MSUF's castbar settings." or "Needs MSUF's interrupt ready indicator."
    local bottom = Rows.LinkRow(env, row, spec.keys[1], "Open")
    local note = P.Text(row.frame, "", 16, bottom, env.controlWidth, P.T.colors.muted)
    P.SetTranslatedText(note, Tr(text, true))
    bottom = bottom - math.ceil(note:GetStringHeight() or 12) - 6
    local shared = P.Button(env.ctx, row.frame, "Open shared castbar settings", 16, bottom, math.min(env.controlWidth, 300),
        function()
            if P.Combat() then return end
            P.Suite.HostBridge.OpenExactMenuSetting(M, "opt_castbar", "castbar_behavior", "general.castbarInterruptShake")
        end, nil, P.Meta(PAGE, ID, "action.sharedCastbars", "action", env.sectionId))
    row.widgets[#row.widgets + 1] = shared
    return bottom - 30
end

-- MSUF's nameplate font face and outline (NameplateFonts.HostRows) and the player and NPC name colors
-- (NameplateFonts.NameColorRows, `source`). Without MSUF's nameplate font scope the name color rows are the keys' own
-- host rows (the toggles of NameplatesHostOptions), else the link.
local function FontRow(id, source)
    return function(env, row, spec)
        for _, data in ipairs(P.NameplateFonts[source or "HostRows"]() or {}) do
            if data.id == id then return HostRows(env, row, { data }, spec.keys) end
        end
        local host = source and P.NameplatesHostOptions
        for _, key in ipairs(host and host.HostRow and spec.keys or {}) do
            if host.HostRow(key, {}) then
                return Rows.HostRow(env, row, setmetatable({ keys = { key } }, { __index = spec }))
            end
        end
        return Rows.LinkRow(env, row, spec.keys[1])
    end
end
Editors.hostNameplateFont = FontRow("hostNameplateFont")
Editors.hostNameplateOutline = FontRow("hostNameplateOutline")
Editors.hostPlayerNameColor = FontRow("hostPlayerNameColor", "NameColorRows")
Editors.hostNpcNameColor = FontRow("hostNpcNameColor", "NameColorRows")

-- A host nameplate setting (MSUF_DB.nameplates) through MSUF's portable
-- settings (NameplatesHostOptions), or the link to the page that owns it.
-- A host value flagged `number` (text baseline, shadow distance) is a number
-- field, never a slider.
function Rows.HostRow(env, row, spec)
    local host = P.NameplatesHostOptions
    local state = {}
    local data = host and host.HostRow and host.HostRow(spec.keys[1], state)
    if not data then return Rows.LinkRow(env, row, spec.keys[1]) end
    M.TrackRefresh(env.ctx, function() state.shared = nil end)
    if spec.number and data.kind == "slider" and data.get and data.set then
        row.hostKeys = spec.keys
        return Rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = data.min,
            max = data.max, step = data.step or 1 })
    end
    return HostRows(env, row, { data }, spec.keys)
end
