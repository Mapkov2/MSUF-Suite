local _, P = ...
-- The damage meter's own setting rows on the shared editor (registry flag editor = "<id>"):
--   attachment  screen, or a side of an earlier window, in one dropdown
--   gradientDirection  the four-way pad: one or more edges, at least one stays on
--   iconSkinStatus     MSUF's icon skin status line (read only)
--   edgeSwitches       a border's four edges in one row (borderEdges, rowBorderEdges); at least
--                      one edge stays on, as with the gradient pad
-- builder(env, row, spec) -> y (negative height); env.ctx, env.controlWidth, env.sectionId.
-- Each control registers its setting's search identity, so search and links land on it.
local ID, PAGE = "damageMeter", "suite_damageMeter"
local M, T, W, Tr = P.M, P.T, P.W, P.Tr
local A = P.DamageMeterAdapter
local Editors = {}
A.Editors = Editors
Editors.pickOrOff = P.MergedRows.Editors.pickOrOff
Editors.numberOff = P.MergedRows.Editors.numberOff

local function Rule(key) return P.catalog[ID].rules[key] end

function Editors.textColorMode(env, row, spec)
    local key = spec.keys[1]
    local data = P.MeterText.ColorMode(key ~= "leftClassColor", key)
    local write = data.set
    local holder
    data.id = key
    data.set = function(value) return write(value, holder) end
    for name, value in pairs(P.Meta(PAGE, ID, key, "setting", env.sectionId)) do data[name] = value end
    local y = env.ui.mod.rows.PlainRows(env, row, { data }, spec.keys)
    holder = row.widgets[#row.widgets]
    -- Fixed opens the picker. It becomes selected only when that picker applies
    -- a color, so closing it untouched leaves Class / Gradient selected.
    holder.buttons[1]:SetScript("OnClick", function()
        if data.enabled() then write("fixed", holder) end
    end)
    P.GateControls(env.ctx, ID, { { widget = holder, rule = Rule(key) } })
    return y
end

-- One catalog setting stores both choices. Keep one search result and one undo record.
function Editors.textEdge(env, row, spec)
    local key = spec.keys[1]
    local rule = env.ui.mod.rows.Proxy(Rule(key))
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { rule }, 0, env.controlWidth, nil, env.sectionId, 1)
    for _, entry in ipairs(entries) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    local shadow = P.MeterText.ShadowField(key)
    local switch = W.SwitchAt(row.frame, shadow.label, 16, y - 4, math.max(20, env.controlWidth - 48))
    switch:SetScript("OnClick", function(self)
        if shadow.enabled() then shadow.set(not shadow.get(), self) end
        self:SetChecked(shadow.get())
    end)
    M.TrackRefresh(env.ctx, function()
        if not row.frame:IsShown() then return end
        switch:SetChecked(shadow.get())
        W.SetControlEnabled(switch, shadow.enabled())
    end)
    row.widgets[#row.widgets + 1] = switch
    return y - 34
end
Editors.choice = P.MergedRows.Editors.choice

local function Meta(widget, key, sectionId, label, kind)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(widget, P.Meta(PAGE, ID, key, "setting", sectionId), label or Rule(key).label, kind or "button")
    end
end

-- Turns one of several edge keys on or off; the last one that is on stays on.
local function ToggleEdge(keys, key)
    if P.Combat() or not P.RuleEnabled(ID, Rule(key)) then return end
    local active = P.Get(ID, key) == true
    if active then
        local others = false
        for _, other in ipairs(keys) do
            if other ~= key and P.Get(ID, other) then others = true end
        end
        if not others then return end
    end
    P.Set(ID, key, not active)
end

local SIDES = { "Below window %d", "Above window %d", "Right of window %d", "Left of window %d" }
function Editors.attachment(env, row, spec)
    local window = tonumber(spec.keys[1]:match("^w(%d+)"))
    local choices = { { "Screen", 1 } }
    for target = 1, window - 1 do
        for side, label in ipairs(SIDES) do
            choices[#choices + 1] = { Tr(label):format(target), target + 1, side }
        end
    end
    return Editors.choice(env, row, { keys = spec.keys, record = { label = "Attach window", choices = choices } })
end

Editors.surfaceDirection = P.MergedRows.Editors.surfaceDirection
function Editors.gradientDirection(env, row)
    P.Text(row.frame, "Gradient direction", 16, -3, env.controlWidth)
    local _, height = P.MergedRows.BarDirections(env.ctx, row.frame, 16, -24, env.controlWidth, {
        id = ID, page = PAGE, section = env.sectionId, prefix = "gradient", widgets = row.widgets,
        value = function(key) return P.Get(ID, key) end,
    })
    return -30 - height
end

function Editors.iconSkinStatus(env, row) return P.EditorSettingRows.IconSkinStatus(env, row, ID) end

local EDGE_LABELS = { Top = "Top", Bottom = "Bottom", Left = "Left", Right = "Right" }

function Editors.edgeSwitches(env, row, spec)
    local body, keys = row.frame, spec.keys
    P.Text(body, "Edges", 16, -4, 80)
    local cell = math.floor((env.controlWidth - 96) / #keys)
    local buttons = {}
    for index, key in ipairs(keys) do
        local edge = key:match("(%u%l+)$") or key
        local button = T.Button(body, EDGE_LABELS[edge] or edge, cell - T.spacing.xs, T.controlHeights.buttonCompact)
        -- A cell is narrower than a padded caption ("Bottom"): the caption is centred, without the side padding.
        if T.CenterButtonLabel then T.CenterButtonLabel(button) end
        button:SetPoint("TOPLEFT", body, "TOPLEFT", 96 + (index - 1) * cell, 0)
        button:SetScript("OnClick", function() ToggleEdge(keys, key) end)
        if W.SetControlDisabledReason then
            W.SetControlDisabledReason(button, function() return select(2, P.RuleEnabled(ID, Rule(key), nil, true)) end)
        end
        Meta(button, key, env.sectionId)
        buttons[key] = button
        row.widgets[#row.widgets + 1] = button
    end
    M.TrackRefresh(env.ctx, function()
        if not body:IsVisible() then return end
        for key, button in pairs(buttons) do
            button:SetActive(P.Get(ID, key) == true)
            W.SetControlEnabled(button, P.RuleEnabled(ID, Rule(key)) == true)
        end
    end)
    return -30
end
