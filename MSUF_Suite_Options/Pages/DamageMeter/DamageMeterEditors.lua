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

local PAD_KEYS = { "gradientDirLeft", "gradientDirRight", "gradientDirUp", "gradientDirDown" }
local PAD = { { "^", "gradientDirUp", 41, -7 }, { "<", "gradientDirLeft", 18, -30 }, { ">", "gradientDirRight", 64, -30 },
    { "v", "gradientDirDown", 41, -53 } }

function Editors.gradientDirection(env, row)
    local body, width = row.frame, env.controlWidth
    P.Text(body, "Gradient direction", 16, -3, width)
    local pad = T.Panel(body, nil, T.colors.panel2 or { 0.014, 0.038, 0.072, 0.55 }, T.colors.borderSoft)
    pad:SetPoint("TOPLEFT", body, "TOPLEFT", 16, -24)
    pad:SetSize(104, 78)
    local center = pad:CreateTexture(nil, "ARTWORK")
    center:SetPoint("CENTER", pad, "CENTER", 0, 0)
    center:SetSize(10, 10)
    local color = T.colors.coreRim or { 0.043, 0.096, 0.150 }
    center:SetColorTexture(color[1], color[2], color[3], 0.95)
    local buttons = {}
    for _, entry in ipairs(PAD) do
        local key = entry[2]
        local button = T.Button(pad, entry[1], 22, 18)
        button:SetPoint("TOPLEFT", pad, "TOPLEFT", entry[3], entry[4])
        if T.CenterButtonLabel then T.CenterButtonLabel(button) end
        button:SetScript("OnClick", function() ToggleEdge(PAD_KEYS, key) end)
        if W.SetControlDisabledReason then
            W.SetControlDisabledReason(button, function() return select(2, P.RuleEnabled(ID, Rule(key), nil, true)) end)
        end
        Meta(button, key, env.sectionId)
        buttons[key] = button
        row.widgets[#row.widgets + 1] = button
    end
    P.Text(body, "Select one or more edges. At least one direction stays active.", 136, -30, math.max(100, width - 136))
    M.TrackRefresh(env.ctx, function()
        if not body:IsVisible() then return end
        local enabled = P.RuleEnabled(ID, Rule("gradientDirRight"))
        pad:SetAlpha(enabled and 1 or 0.45)
        for key, button in pairs(buttons) do
            button:SetActive(P.Get(ID, key) == true)
            W.SetControlEnabled(button, enabled)
        end
    end)
    return -108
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
