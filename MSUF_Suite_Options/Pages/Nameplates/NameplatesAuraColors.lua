local _, P = ...
local Tr, M, W = P.Tr, P.M, P.W
local A, D = P.Suite.NameplateAuraColors, P.NameplatesAuraDraft
local PAGE, ID, SECTION = "suite_nameplates", "nameplates", "suite_nameplates_auraWorkspace"
local UI = {}
P.NameplatesAuraUI = UI
local HELP = P.Help("The all-DoTs color wins over individual and role colors.")
local CUSTOM_HELP = P.Help("Choose DoTs for this specialization; disabled entries keep their position.")
local CUSTOM_NOTE = "Custom IDs stay selected until disabled; a valid ID does not confirm a target aura."
-- The first plate type with DoT colors keeps the control ids of the old single set; the others add their type.
local FIRST_SCOPE = "enemy"

local function Name(id)
    local name = C_Spell.GetSpellName(id)
    if P.Suite.Public(name) and type(name) == "string" then return name end
    return string.format(Tr("Unknown aura %d: check the ID"), id)
end

local function Icon(id)
    local icon = C_Spell.GetSpellTexture(id)
    return P.Suite.Public(icon) and icon or 134400
end

local function Meta(key, scope)
    local action = key:match("^action%.")
    if action and scope and scope ~= FIRST_SCOPE then key = key .. "." .. scope end
    return P.Meta(PAGE, ID, key, action and "action" or "setting", SECTION)
end

-- The status line about a mistyped custom ID (UI.invalidID: the plate type it was typed for) lasts until the next
-- action on the page or until the panel closes.
local function DraftButton(ctx, parent, label, x, y, width, callback, key, glyph, scope)
    local button = P.T.Button(parent, glyph or label, width, 26)
    button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    button:SetScript("OnClick", function()
        UI.invalidID = nil
        callback()
        P.Refresh()
    end)
    M.RegisterControlMetadata(button, Meta(key, scope), label, "button")
    if glyph then M.AddTooltip(button, Tr(label), nil, { hook = true }) end
    return button
end

local function LabelRow(key, label, kind, scope)
    local row = Meta(key, scope)
    row.id, row.label, row.kind = key, Tr(label), kind
    row.get = function() return D.Get(key) end
    row.set = function(value) D.Set(key, value) end
    return row
end

-- The shared host bindings block combat before calling setters. These
-- owned controls edit only D's draft; native/profile writes stay deferred.
local function DraftRows(ctx, parent, spec)
    local grid = W.SettingsRows(ctx, parent, spec)
    for _, row in ipairs(spec.rows) do
        local widget = grid.controls[row.id]
        if row.kind == "toggle" then
            widget:SetScript("OnClick", function()
                UI.invalidID = nil
                row.set(not row.get())
                widget:SetChecked(row.get())
                P.Refresh()
            end)
        elseif row.kind == "dropdown" then
            widget:SetOnValueChanged(function(value)
                UI.invalidID = nil
                row.set(value)
                widget:SetValue(row.get())
                P.Refresh()
            end)
        end
    end
    return grid
end

local function SpecValues()
    local values = {}
    local count = GetNumSpecializations()
    if not P.Suite.Public(count) or type(count) ~= "number" then return values end
    for i = 1, math.min(count, 6) do
        local id, name, _, icon = C_SpecializationInfo.GetSpecializationInfo(i)
        if A.ID(id) and P.Suite.Public(name) and type(name) == "string" then
            values[#values + 1] = { value = id, text = name, icon = P.Suite.Public(icon) and icon or nil }
        end
    end
    return values
end

local function SpecRow(scope)
    local row = Meta("action.auraSpec", scope)
    row.id, row.label, row.kind = "spec", Tr("DoTs by specialization"), "dropdown"
    row.values, row.get = SpecValues, D.Spec
    row.set = function(value)
        D.selected = value
        P.Refresh()
    end
    return row
end

local function Suggestions()
    local values = {}
    UI.suggestions = A.Suggestions()
    for i, row in ipairs(UI.suggestions) do
        local label = string.format(Tr("%s (Aura %d)"), Name(row.id), row.id)
        if A.Paused(row) then label = string.format(Tr("%s (not learned)"), label) end
        values[#values + 1] = { value = i, text = label, icon = Icon(row.id) }
    end
    return values
end

local function Picker(ctx, body, y, width, scope)
    local row = Meta("action.auraSuggestion", scope)
    row.id, row.label, row.kind = "action.auraSuggestion", Tr("Add a DoT from MSUF"), "dropdown"
    row.values, row.get = Suggestions, function() return nil end
    row.set = function(value)
        local entry = UI.suggestions and UI.suggestions[value]
        if entry then D.Add(entry, scope) end
    end
    local grid = DraftRows(ctx, body, { x = 16, y = y, width = width, columns = 1, rows = { row } })
    y = grid.bottomY - 6
    local function Commit(value)
        local id = A.ID(tonumber(value))
        UI.invalidID = not id and scope or nil
        if id then D.Add({ id = id, ids = { id }, color = A.DEFAULT_COLOR }, scope) end
        P.Refresh()
    end
    local input = M.BindTextInputAt(ctx, body, Tr("Custom aura ID"), 16, y, width,
        function() return "" end, Commit, true, Meta("action.auraCustom", scope))
    input:SetOnValueCommitted(Commit)
    input:SetMaxLetters(10)
    M.AddTooltip(input, Tr("Custom aura ID"), Tr(CUSTOM_NOTE), { hook = true })
    return y - 64
end

local function Entry(index, scope)
    return D.Rows(scope)[index]
end

local function Change(index, callback, scope)
    D.Edit(function(rows) if rows[index] then callback(rows, rows[index]) end end, scope)
end

local function EntryRow(index, scope)
    local row = Meta("action.auraEntry" .. index, scope)
    row.id, row.label, row.kind = "enabled", Tr("Track DoT"), "toggle"
    row.get = function() return (Entry(index, scope) or {}).enabled ~= false end
    row.set = function(value) Change(index, function(_, entry) entry.enabled = value end, scope) end
    return row
end

local function ColorTarget(key, label, entry, scope)
    local get, set = D.BindColor(key, entry, scope)
    return { label = label, sourceSettingKey = "msufsuite.nameplates." .. key,
        settingKey = "msufsuite.nameplates." .. key,
        get = function() return P.RGB(get()) end,
        set = function(r, g, b)
            local hex = string.format("%02x%02x%02x", math.floor(r * 255 + .5),
                math.floor(g * 255 + .5), math.floor(b * 255 + .5))
            set(hex)
        end,
    }
end

-- The section's three-dot colour shortcut, where the host's widgets offer
-- one (older hosts do not, like the skin sections in Menu/Controls.lua).
function UI.ColorTargets(scope)
    scope = D.Scope(scope)
    local targets = { ColorTarget(D.Key("auraColorsAll", scope), Tr("All selected DoTs"), nil, scope),
        ColorTarget(D.Key("auraColorsNone", scope), Tr("No selected DoT"), nil, scope) }
    for _, entry in ipairs(D.Rows(scope)) do
        targets[#targets + 1] = ColorTarget(D.Key("auraColorsData", scope), Name(entry.id), entry, scope)
    end
    return targets
end

local function Actions(ctx, parent, index, scope)
    local up = DraftButton(ctx, parent, "Move up", 0, -52, 28, function()
        Change(index, function(rows) if index > 1 then rows[index], rows[index - 1] = rows[index - 1], rows[index] end end, scope)
    end, "action.auraUp" .. index, "", scope)
    P.ArrowIcon(up, "up")
    local down = DraftButton(ctx, parent, "Move down", 34, -52, 28, function()
        Change(index, function(rows) if index < #rows then rows[index], rows[index + 1] = rows[index + 1], rows[index] end end, scope)
    end, "action.auraDown" .. index, "", scope)
    P.ArrowIcon(down, "down")
    DraftButton(ctx, parent, "Remove", 68, -52, 28, function()
        D.Edit(function(rows) table.remove(rows, index) end, scope)
    end, "action.auraRemove" .. index, "×", scope)
    DraftButton(ctx, parent, "Show in preview", 104, -52, 128, function()
        local row = Entry(index, scope)
        if row then
            D.sample = "custom"
            D.present[row.id] = not D.present[row.id]
        end
    end, "action.auraPresent" .. index, nil, scope)
    return up, down
end

local function BuildEntry(ctx, list, index, width, scope)
    local body = CreateFrame("Frame", nil, list)
    body:SetSize(width, 90)
    local row = EntryRow(index, scope)
    row.label = ""
    local grid = DraftRows(ctx, body, { x = 0, y = -2, width = 1, columns = 1, rows = { row } })
    local toggle = grid.controls.enabled
    M.AddTooltip(toggle, Tr("Track DoT"), nil, { hook = true })
    local icon = body:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", body, "TOPLEFT", 34, -5)
    local swatch = body:CreateTexture(nil, "ARTWORK")
    swatch:SetSize(14, 14)
    swatch:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -8)
    local label = P.Text(body, "", 60, -7, width - 82)
    label:SetWordWrap(false)
    local detail = P.Text(body, "", 34, -29, width - 34)
    detail:SetWordWrap(false)
    local up, down = Actions(ctx, body, index, scope)
    return { body = body, icon = icon, swatch = swatch, label = label, detail = detail,
        up = up, down = down, height = 90 }
end

local function RefreshList(pool, list, y, status, scope)
    local rows, offset = D.Rows(scope), 0
    for i, ui in ipairs(pool) do
        local row = rows[i]
        ui.body:SetShown(row ~= nil)
        if row then
            ui.body:ClearAllPoints()
            ui.body:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -offset)
            ui.icon:SetTexture(Icon(row.id))
            ui.swatch:SetColorTexture(P.RGB(row.color))
            P.SetTranslatedText(ui.label, Name(row.id))
            local paused = D.Spec() == A.Spec() and A.Paused(row)
            local detail = paused and Tr("Paused: not learned in this specialization")
                or row.cooldown and Tr("Blizzard talent mapping: %d") or row.curated and Tr("MSUF DoT aura ID: %d")
                or Tr("Manual aura ID (unconfirmed): %d")
            P.SetTranslatedText(ui.detail, paused and detail or string.format(detail, row.id))
            ui.up:SetEnabled(i > 1)
            ui.down:SetEnabled(i < #rows)
            offset = offset + ui.height
        end
    end
    list:SetHeight(math.max(1, offset))
    local text = D.Pending() and Tr("Changes will apply after combat")
        or #rows == 0 and Tr("Choose at least one DoT to enable aura colors")
        or #rows >= A.LIMIT and Tr("Maximum of 8 DoTs per specialization") or Tr("Preview uses simulated DoTs")
    if P.Get(ID, D.Key("look", scope)) == 2 then text = Tr("Choose a nameplate skin to show DoT health colors") end
    if UI.invalidID == scope then text = Tr("Enter a valid numeric aura ID") end
    P.SetTranslatedText(status, text)
    return y - offset - 12
end

local function PreviewRows(scope)
    local row = Meta("action.auraSample", scope)
    row.id, row.label, row.kind = "sample", Tr("Preview DoT state"), "dropdown"
    row.values = { { value = "none", text = Tr("No DoTs") }, { value = "partial", text = Tr("Some DoTs") },
        { value = "all", text = Tr("All DoTs") }, { value = "custom", text = Tr("Choose preview DoTs") } }
    row.get = function() return D.sample end
    row.set = function(value)
        D.sample = value
        P.Refresh()
    end
    return row
end

-- scope: the plate type whose DoT colors the page edits (default: the page's current type).
function UI.Build(ctx, body, width, resize, scope)
    scope = D.Scope(scope)
    local help = P.Description(body, HELP, 16, -12, width, Tr("DoT health colors"))
    local y = -24 - math.max(14, math.ceil(help:GetStringHeight() or 14))
    local settings = { SpecRow(scope),
        LabelRow(D.Key("auraColorsEnabled", scope), "Color health by your DoTs", "toggle", scope),
        LabelRow(D.Key("auraColorsNoneEnabled", scope), "Warn when no selected DoT is active", "toggle", scope),
        LabelRow(D.Key("auraColorsIndividual", scope), "Use individual DoT colors in list order", "toggle", scope),
        PreviewRows(scope) }
    local grid = DraftRows(ctx, body, { x = 16, y = y, width = width, columns = width >= 560 and 2 or 1, rows = settings })
    y = grid.bottomY - 8
    local status = P.Text(body, "", 16, y, width)
    y = y - 26
    local discard = DraftButton(ctx, body, "Discard pending changes", 16, y, 232, D.Discard, "action.auraDiscard", nil, scope)
    M.TrackRefresh(ctx, function() discard:SetShown(D.Pending()) end)
    discard:SetShown(D.Pending())
    y = y - 34
    local note = P.Description(body, CUSTOM_HELP, 16, y, width, Tr("DoT health colors"))
    y = y - math.max(14, math.ceil(note:GetStringHeight() or 14)) - 12
    y = Picker(ctx, body, y, width, scope)
    if D.ShowsFlameShockSetup() then
        local setup = DraftButton(ctx, body, "Track Flame Shock", 16, y, width,
            function() D.TrackFlameShock(scope) end, "action.flameShock", nil, scope)
        local function PaintSetup() setup:SetEnabled(D.CanTrackFlameShock(scope)) end
        M.TrackRefresh(ctx, PaintSetup)
        PaintSetup()
        y = y - 34
    end
    local list, pool = CreateFrame("Frame", nil, body), {}
    list:SetSize(width, 1)
    list:SetPoint("TOPLEFT", body, "TOPLEFT", 16, y)
    -- The overlay keeps this panel and only runs its refreshers when it opens again (EditorOverlay.lua Special).
    list:SetScript("OnHide", function() if UI.invalidID == scope then UI.invalidID = nil end end)
    for i = 1, A.LIMIT do pool[i] = BuildEntry(ctx, list, i, width, scope) end
    local last = RefreshList(pool, list, y, status, scope)
    M.TrackRefresh(ctx, function()
        local bottom = RefreshList(pool, list, y, status, scope)
        if bottom ~= last then
            last = bottom
            resize(bottom)
        end
    end)
    return last
end

UI.ResetColors = D.ResetColors

function P.BuildNameplatesAuraSamples(editor)
    local bar = CreateFrame("Frame", nil, editor.canvas)
    P.Suite.PixelLayoutRegion(bar)
    bar:SetSize(234, 26)
    bar:SetPoint("BOTTOMLEFT", editor.canvas, "BOTTOMLEFT", 6, 4)
    for i, spec in ipairs({ { "none", "No DoTs" }, { "partial", "Some DoTs" }, { "all", "All DoTs" } }) do
        DraftButton(editor.ctx, bar, spec[2], (i - 1) * 78, 0, 74, function()
            D.sample = spec[1]
            editor:Paint()
        end, "action.auraSample." .. spec[1])
    end
    local function Refresh()
        bar:SetShown(D.Enabled(editor.scope or P.NameplatesWorkspace.Kind()))
    end
    editor.auraSamplesBar, editor.RefreshAuraSamples = bar, Refresh
    M.TrackRefresh(editor.ctx, Refresh)
    editor.renderers[#editor.renderers + 1] = Refresh
    Refresh()
end
