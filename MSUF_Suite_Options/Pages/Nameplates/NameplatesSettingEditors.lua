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
local Editors = { choice = P.MergedRows.Editors.choice, sliderOff = P.MergedRows.Editors.sliderOff }
function Editors.numberOff(env, row, spec)
    local bars = P.NameplateBarTextures
    local key = spec.keys[1]
    if key:match("FadeOutOfCombat$") or key:match("FadeNotInPull$") then
        local function Edits(switch, values)
            P.NameplatesEditorTools.OpacitySample(env.ui, switch)
            return values
        end
        return P.MergedRows.Editors.numberOff(env, row, spec, nil, Edits)
    end
    return P.MergedRows.Editors.numberOff(env, row, spec, bars.Value, bars.BarEdits)
end
Rows.EDITORS = Editors

-- One checkbox row with a swatch. Opening the picker binds its cancel/undo state to the current profile.
function Editors.healthTint(env, row, spec)
    local toggle, color = Rows.Proxy(Rows.Rule(spec.keys[1])), Rows.Proxy(Rows.Rule(spec.keys[2]))
    if toggle.color then toggle, color = color, toggle end
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { toggle }, 0, env.controlWidth - 36, nil, env.sectionId, 1)
    local function Enabled() return P.RuleEnabled(ID, color) == true end
    color.pickerEnabled = Enabled
    local swatch
    swatch = P.Button(env.ctx, row.frame, "", 16 + env.controlWidth - 22, -3, 22, function()
        if Enabled() then P.OpenRuleColors(swatch, color.label, ID, { color }, Enabled) end
    end, Enabled, P.Meta(PAGE, ID, color.key, "setting", env.sectionId), { height = 22 })
    local fill = swatch:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", swatch, "TOPLEFT", 3, -3)
    fill:SetPoint("BOTTOMRIGHT", swatch, "BOTTOMRIGHT", -3, 3)
    M.TrackRefresh(env.ctx, function() fill:SetColorTexture(P.RGB(P.Get(ID, color.key))) end)
    M.AddTooltip(swatch, Tr(color.label), Tr(toggle.label), { hook = true })
    row.widgets[1], row.widgets[2] = entries[1].widget, swatch
    return y
end

local function AggroButton(env, row, label, y, action, callback)
    local button = P.Button(env.ctx, row.frame, label, 16, y, env.controlWidth, callback, nil,
        P.Meta(PAGE, ID, action, "action", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    M.TrackRefresh(env.ctx, function() button:SetEnabled(not P.Combat()) end)
    return y - 34
end

function Editors.aggroLink(env, row, spec)
    return AggroButton(env, row, Tr("Aggro color and flash"), 0, "action.aggroLink", function()
        if not P.Combat() then P.NameplatesNav.Reveal(spec.scope .. "AggroFillEnabled", { kind = spec.scope }) end
    end)
end

-- Copy only the health rule. The other type keeps its look, role palette and native signals.
local HEALTH_RULE = { "BaseFillEnabled", "BaseFillColor", "AggroFillEnabled", "AggroFillColor", "AggroPulse" }
function Editors.aggroPulse(env, row, spec)
    local y = Rows.CatalogRow(env, row, spec)
    local source = P.NameplatesRegistry.ScopeOf(spec.keys[1])
    local other = source == "enemy" and "neutral" or "enemy"
    local label = source == "enemy" and Tr("Copy colors and flash to Neutral") or Tr("Copy colors and flash to Enemy")
    return AggroButton(env, row, label, y, "action.copyAggro", function()
        if P.Combat() then return end
        local values = {}
        for _, suffix in ipairs(HEALTH_RULE) do values[other .. suffix] = P.Get(ID, source .. suffix) end
        P.SetMany(ID, values, label)
    end)
end

function Editors.friendlyLocations(env, row, spec)
    local data = {}
    for _, item in ipairs(spec.locations) do
        local proxy = Rows.Proxy(Rows.Rule(item[1]))
        proxy.label = item[2]
        data[#data + 1] = proxy
    end
    local bottom, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, data, 0, env.controlWidth, nil, env.sectionId, 1)
    for _, entry in ipairs(entries) do row.widgets[#row.widgets + 1] = entry.widget end
    return bottom
end

-- nameplateAuraScale takes tenths, as Blizzard's own slider sends them: the percent the game gets
-- (MSUF_Suite_Nameplates/CVars.lua Auras formats it the same way).
local function SentAuraScale(percent)
    return math.floor(tonumber(("%.1f"):format(percent / 100)) * 100 + 0.5)
end

-- Blizzard owns the aura scale override per CVar. Zero releases it and keeps the stored custom percentage.
function Editors.auraSize(env, row, spec)
    local modeKey, valueKey = spec.keys[1], spec.keys[2]
    local rule, mode = Rows.Rule(valueKey), Rows.Rule(modeKey)
    if not (rule and mode) then return Rows.CatalogRow(env, row, spec) end
    local function Shown() return P.Get(ID, modeKey) == 2 and SentAuraScale(P.Get(ID, valueKey)) or 0 end
    local y = Rows.NumberField(env, row, { label = Tr("Aura icon size (%)"), min = 0, max = rule.max, step = rule.step,
        off = 0, offLabel = Tr("Blizzard"), isOff = function() return P.Get(ID, modeKey) ~= 2 end,
        enabled = function() return P.RuleEnabled(ID, mode) end,
        get = Shown,
        set = function(value)
            if value == 0 then return P.Set(ID, modeKey, 1) end
            value = SentAuraScale(math.max(rule.min, math.min(rule.max, value)))
            if value ~= Shown() then return P.SetMany(ID, { [modeKey] = 2, [valueKey] = value }) end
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
    local _, height = editors.gradient(env.ctx, row.frame, prefix, 16, -20, PAGE, env.sectionId, env.controlWidth, row.widgets)
    return -26 - height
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

-- The drag rows that order the highlight borders and the health colors.
local function PriorityRows(name)
    return function(env, row)
        local editors = Textures()
        if not editors then return 0 end
        local before = select("#", row.frame:GetChildren())
        local y = editors[name](env.ctx, row.frame, env.controlWidth, nil, 0, true)
        for index, child in ipairs({ row.frame:GetChildren() }) do
            if index > before then row.widgets[#row.widgets + 1] = child end
        end
        return y
    end
end
Editors.highlightPriorityRows, Editors.healthPriorityRows = PriorityRows("priority"), PriorityRows("healthPriority")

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
    local edits = data.previewValues
    data.previewValues = function(value)
        if value == FOLLOW then return { [overrideKey] = false } end
        if edits then return edits(value) end
        return { [data.id] = value }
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

-- Keep the separator with Cut direction. Friendly types only have Rounded.
local function ShapeDivider(frame, width, y)
    local color = P.T.colors.accent or P.T.colors.text
    local gap = 5
    local count = math.max(1, math.floor((width + gap) / 20))
    local step = (width + gap) / count
    for i = 1, count do
        local left = math.floor((i - 1) * step)
        local dash = frame:CreateTexture(nil, "BORDER")
        dash:SetPoint("TOPLEFT", frame, "TOPLEFT", 16 + left, y)
        dash:SetSize(math.max(1, math.floor(i * step) - left - gap), 1)
        dash:SetColorTexture(color[1], color[2], color[3], 0.48)
    end
end

-- A shape setting of a plate type, and under it an action that gives every plate type this type's value. MSUF's Bars
-- page had one Nameplates switch and one cut direction that wrote every type at once; the keys and values are the
-- same (NameplateBarTextures.EveryType). It overwrites the other types' own choice, so it asks first.
local function EveryPlateType(legacy)
    return function(env, row, spec)
        local textures = P.NameplateBarTextures
        local keys, y = textures.Expand({ legacy }), Rows.CatalogRow(env, row, spec)
        local key = spec.keys[1]
        local rule = Rows.Rule(key)
        if not rule or #keys < 2 then return y end
        local function Ask()
            if P.Combat() then return end
            P.Confirm("nameplates-every-" .. legacy, Tr("Use this \"%s\" on all plate types? Their own choice is replaced."):format(Tr(rule.label)),
                function() textures.EveryType(keys, P.Get(ID, key)) end, Tr("Apply"), Tr("Cancel"))
        end
        local button = P.Button(env.ctx, row.frame, "Apply to all plate types", 16, y, math.min(env.controlWidth, 240), Ask, nil,
            P.Meta(PAGE, ID, "action.every." .. legacy, "action", env.sectionId))
        row.widgets[#row.widgets + 1] = button
        M.TrackRefresh(env.ctx, function() button:SetEnabled(not P.Combat() and P.RuleEnabled(ID, rule) == true) end)
        if legacy == "slantedDirection" then
            ShapeDivider(row.frame, env.controlWidth, y - 36)
            return y - 46
        end
        return y - 34
    end
end
Editors.slantedAll = EveryPlateType("enemySlantedHealth")
Editors.roundedAll = EveryPlateType("roundedHealth")
-- The slanted bar's cut direction: its own (hidden) choice rule.
Editors.slantedCut = EveryPlateType("slantedDirection")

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
            if data.id == id then
                if id == "hostPlayerNameColor" and P.W.PickEditorTextColor then
                    local set = data.set
                    data.set = function(value)
                        if value ~= "CUSTOM" then return set(value) end
                        return P.W.PickEditorTextColor(row.widgets[1] or row.frame, "nameplates", nil, "name",
                            { title = data.label, historySource = "suite:nameplates.hostColor" }, function() P.Refresh() end)
                    end
                end
                return HostRows(env, row, { data }, spec.keys)
            end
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
Editors.hostNameplateRendering = FontRow("hostNameplateRendering")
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
            max = data.max, step = data.step or 1, enabled = data.enabled })
    end
    -- A slider writes once, when the drag ends: every write applies the whole nameplate module.
    local edit = data.kind == "slider" and host.DeferredRow(data)
    local bottom = HostRows(env, row, { data }, spec.keys)
    if edit then edit.isActive = HM.TrackControlInteraction(row.widgets[1], data.kind, edit.Begin, edit.Finish) end
    return bottom
end
