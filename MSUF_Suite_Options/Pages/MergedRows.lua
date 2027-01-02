local _, P = ...
-- One control for settings that belong together (owner orders G1 and G7, 2026-12-01: no checkbox in front of
-- one control, no pair of rows that say one thing twice). A page registers such settings as ONE row: every
-- record of the row carries the same `control = "<id>"` and `editor = "<editor id>"` (the first record also
-- carries the row's fields below), and the page adapter lists these editors:
--   for id, build in pairs(P.MergedRows.Editors) do Adapter.Editors[id] = build end
-- The control writes the old keys in one undo step (P.SetMany), so no stored value moves and no migration is
-- needed; the row's keys are all its settings' keys, so the changed marker, the reset and every search hit
-- (each key keeps its own search entry) reach the one row. Rows marked basics reuse the same editor in both inspector views.
-- Editors, by the fields of the row's first record:
--   choice     one dropdown over positions of the row's keys. choices = { { "Label", v1, v2 }, ... }: choice i
--              writes v1 to the row's first key, v2 to its second ...; the first choice whose values all equal
--              the profile's is shown (fallback = its index, default 1); label names the row.
--              readChoice(id, keys) and choiceValues(id, keys, choice) can apply the module's own precedence and resume rules.
--              reapply = true: a pick writes more than the row shows, so picking the shown choice again counts.
--   numberOff  one number for a switch and its number, keys = { switch, number }: `off` (default 0) is the
--              number that means off (say it in the label), any other number turns the switch on; label.
--   pickOrOff  a font or texture dropdown whose first choice (first = "Same as ...") replaces the switch in
--              front of it, keys = { switch, value }; label.
--   mirror     one control whose value is written to every key of the row (the first key's rule gives its
--              kind: switch, choice, number); label.
--   aggregate  switches of several bars or sources as one dropdown: On / Off, and Mixed while they differ.
-- showWhen (any record): "key=value" (value | value), "key!=value", ";" between conditions, "@key" the scope's
-- key: the row shows only while they hold (hidden, not greyed). A page sets Adapter.RowShown = MR.RowShown(id)
-- and calls MR.Watch(ctx, id) when it builds, so a row comes and goes right after the write that decides it.
local M, W, Tr = P.M, P.W, P.Tr
local MR = {}
P.MergedRows = MR
local Editors = {}
MR.Editors = Editors

-- Same 116 x 92 pad and contrast as the Core bar editor. Legacy bar
-- settings have four search targets. New surfaces use one direction mask.
local litColor = { .04, .06, .10, 1 }
local arms = {
    { 4, "^", 0, -30, "Gradient up", "Up" }, { 1, "<", -30, 0, "Gradient left", "Left" },
    { 2, ">", 30, 0, "Gradient right", "Right" }, { 8, "v", 0, 30, "Gradient down", "Down" },
}
local function Selected(mask, bit) return mask % (2 * bit) >= bit end

function MR.DirectionPad(ctx, body, x, y, width, binding)
    local read, write, enabled = binding.read, binding.write, binding.enabled
    local meta, widgets, single = binding.meta, binding.widgets, binding.single
    local theme = P.T
    local pad = theme.Panel(body, nil, theme.colors.panel2, theme.colors.borderSoft)
    pad:SetPoint("TOPLEFT", body, "TOPLEFT", x, y)
    pad:SetSize(116, 92)
    local buttons = {}
    local function Refresh()
        local available, active = enabled(), read()
        pad:SetAlpha(available and 1 or .45)
        for bit, button in pairs(buttons) do
            local lit = Selected(active, bit)
            if button.suiteLit ~= lit then
                button.suiteLit = lit
                button._msuf2LabelColor = lit and litColor or nil
                button:SetActive(lit)
            end
            W.SetControlEnabled(button, available == true)
        end
    end
    for _, arm in ipairs(arms) do
        local bit, label = arm[1], arm[5]
        local button = theme.Button(pad, arm[2], 28, 24)
        button:SetPoint("CENTER", pad, "CENTER", arm[3], -arm[4])
        if theme.CenterButtonLabel then theme.CenterButtonLabel(button) end
        buttons[bit] = button
        if widgets then widgets[#widgets + 1] = button end
        button:SetScript("OnClick", function()
            if P.Combat() or not enabled() then return end
            local current = read()
            if current == bit then return end
            write(single and bit or current + (Selected(current, bit) and -bit or bit), bit, arm[6])
            Refresh()
        end)
        if W.SetControlDisabledReason then W.SetControlDisabledReason(button, function() return select(2, enabled(true)) end) end
        if M.AddTooltip then M.AddTooltip(button, Tr(label), Tr("The gradient color is strongest at this edge."), { hook = true }) end
        meta(button, arm[6], label)
    end
    local hint = single and Tr("Gradient direction") or Tr("The color is strongest at the selected edges. At least one edge stays active.")
    local compact = width < 245
    if compact and not single then hint = Tr("Select one or more edges. At least one direction stays active.") end
    local caption = P.Text(body, hint, compact and x or x + 126, y - (compact and 98 or 4), compact and width or width - 126)
    M.TrackRefresh(ctx, Refresh)
    Refresh()
    return pad, math.max(92, math.ceil(caption:GetStringHeight()) + (compact and 100 or 6))
end

function MR.BarDirections(ctx, body, x, y, width, binding)
    local id, page, section, prefix, value = binding.id, binding.page, binding.section, binding.prefix, binding.value
    local function Key(suffix) return prefix .. "Dir" .. suffix end
    local function Read()
        local bits = 0
        for _, arm in ipairs(arms) do if value(Key(arm[6])) then bits = bits + arm[1] end end
        return bits > 0 and bits or 2
    end
    local function Write(mask, bit, suffix) P.Set(id, Key(suffix), Selected(mask, bit)) end
    local function Enabled(explain) return P.RuleEnabled(id, P.catalog[id].rules[Key("Right")], nil, explain) end
    local function Meta(button, suffix, label)
        if M.RegisterControlMetadata then
            M.RegisterControlMetadata(button, P.Meta(page, id, Key(suffix), "setting", section), label, "button")
        end
    end
    return MR.DirectionPad(ctx, body, x, y, width, {
        read = Read, write = Write, enabled = Enabled, meta = Meta, widgets = binding.widgets,
    })
end

-- The clipboard contains visual values, never a module, config or frame.
-- Resolve the per-bar scope from the edited key, not the last tab visited.
local clipboard
local function BarKeys(key)
    local bar = key:match("^bar(%d+)")
    return function(k) return bar and P.Suite.DataTextBarStyleKey(bar, k) or k end
end

local function CopyBar(key)
    local K = BarKeys(key)
    local function Get(field) return P.Get("dataTexts", K(field)) end
    local class
    local function Color(name)
        if Get(name .. "ClassColor") then
            class = class or P.DataTextsPreviewData.PlayerClassHex()
            if class then return class end
        end
        return Get(name .. "Color")
    end
    return {
        opacity = Get("backgroundEnabled") and Get("backgroundOpacity") or 0, color = Color("background"),
        strength = Get("backgroundGradient") and Get("surfaceGradient") or 0,
        tint = Get("backgroundFadeColor"), direction = Get("surfaceDirection"),
        line = Get("accentEnabled") and (Get("accentPosition") == 2 and 3 or 4) or 2, accent = Color("accent"),
        width = Get("borderEnabled") and Get("borderSize") or 0, border = Color("border"),
    }
end

local function PasteBar(key, style)
    local K, values = BarKeys(key), {}
    -- Switching from the look palette to custom colors must leave text and dividers unchanged.
    if not P.Get("dataTexts", K("customColors")) then
        for color in pairs(P.Suite.DataTextPaletteColors) do values[K(color)] = P.Get("dataTexts", K(color)) end
    end
    values[K("customColors")], values[K("backgroundEnabled")] = true, true
    values[K("backgroundColor")], values[K("backgroundOpacity")] = style.color, style.opacity
    values[K("backgroundGradient")], values[K("backgroundFadeColor")] = style.strength > 0, style.tint
    values[K("surfaceDirection")] = style.direction
    if style.strength > 0 then values[K("surfaceGradient")] = style.strength end
    values[K("accentEnabled")], values[K("accentPosition")] = style.line >= 3, style.line == 3 and 2 or 1
    values[K("accentColor")], values[K("borderColor")] = style.accent, style.border
    values[K("borderEnabled")] = style.width > 0
    if style.width > 0 then values[K("borderSize")] = style.width end
    for _, name in ipairs({ "background", "accent", "border" }) do values[K(name .. "ClassColor")] = false end
    return values
end

local function CopyHeader(id, prefix)
    local function Get(field) return P.Get(id, prefix .. field) end
    local opacity = Get(id == "damageMeter" and "Alpha" or "Opacity")
    local tint, line, accent = Get("Tint"), Get("Line"), Get("AccentColor")
    if line == 1 then
        line = 2
        if id == "objectives" and prefix == "header" and opacity > 0 and Get("Accent") then line = 4
        elseif prefix == "groupHeader" and P.Get(id, "groupUnderlines") then line, accent = 4, P.Get(id, "dividerColor")
        elseif id == "damageMeter" and P.Get(id, "headerSeparator") then line, accent = 4, P.Get(id, "separatorColor")
        elseif id == "chat" and P.Get(id, "tabAccent") then line, accent = 4, P.Get(id, "accentColor") end
    end
    return { color = Get("Color"), opacity = opacity, strength = Get("Gradient"), direction = Get("Direction"),
        tint = tint ~= "" and tint or accent, line = line, accent = accent, width = Get("BorderSize"), border = Get("BorderColor") }
end

local function PasteHeader(id, prefix, style)
    return {
        [prefix .. (id == "damageMeter" and "Alpha" or "Opacity")] = style.opacity, [prefix .. "Color"] = style.color,
        [prefix .. "Gradient"] = style.strength, [prefix .. "Direction"] = style.direction, [prefix .. "Tint"] = style.tint,
        [prefix .. "Line"] = style.line, [prefix .. "AccentColor"] = style.accent,
        [prefix .. "BorderSize"] = style.width, [prefix .. "BorderColor"] = style.border,
    }
end

local function StyleButtons(env, row, id, key, bottom)
    local bar = id == "dataTexts"
    if not bar and id ~= "damageMeter" and id ~= "chat" and id ~= "objectives" then return bottom end
    local prefix = key:match("^(.*)Direction$")
    local half = math.floor((env.controlWidth - 8) / 2)
    local function Copy()
        clipboard = bar and CopyBar(key) or CopyHeader(id, prefix)
        if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Style copied"), "ok", 1.5) end
    end
    local function Paste()
        if not clipboard then return end
        local values = bar and PasteBar(key, clipboard) or PasteHeader(id, prefix, clipboard)
        P.SetMany(id, values, Tr("Paste style"))
    end
    local function CanPaste() return clipboard ~= nil and P.Get(id, "enabled") end
    local opts = { wrap = true }
    local copy = P.Button(env.ctx, row.frame, "Copy style", 16, bottom, half, Copy, nil, nil, opts)
    local paste = P.Button(env.ctx, row.frame, "Paste style", half + 24, bottom, half, Paste, CanPaste, nil, opts)
    row.widgets[#row.widgets + 1] = copy
    row.widgets[#row.widgets + 1] = paste
    return bottom - 6 - math.max(copy:GetHeight(), paste:GetHeight())
end

function Editors.surfaceDirection(env, row, spec)
    local mod, key = env.ui.mod, spec.keys[1]
    local id, rule = mod.id, mod.rows.Rule(key)
    local function Read() return P.Get(id, key) or 8 end
    local function Write(mask) P.Set(id, key, mask) end
    local function Enabled(explain)
        local on, reason = P.RuleEnabled(id, rule, mod.adapter.KeyFn, explain)
        if not on then return false, reason end
        if (P.Get(id, (key:gsub("Direction$", "Gradient"))) or 0) <= 0 then return false, Tr("Gradient strength (%)") end
        return true
    end
    local function Meta(button, suffix)
        if suffix == "Up" and M.RegisterControlMetadata then
            M.RegisterControlMetadata(button, P.Meta(mod.page, id, key, "setting", env.sectionId), rule.label, "button")
        end
    end
    P.Text(row.frame, "Gradient direction", 16, -3, env.controlWidth)
    local _, height = MR.DirectionPad(env.ctx, row.frame, 16, -24, env.controlWidth, {
        read = Read, write = Write, enabled = Enabled, meta = Meta, widgets = row.widgets,
    })
    return StyleButtons(env, row, id, key, -30 - height)
end

local OFF_CHOICE, OWN_CHOICE = "__OFF__", "__OWN__"
local function Effective(id, key)
    if P.LinkedText then return P.LinkedText.Get(id, key) end
    return P.Get(id, key)
end
local ALL_ON, ALL_OFF, MIXED = 1, 2, 3

------------------------------------------------------------------ shared steps
-- The rule that gates the row once its own switch is not a gate any more: the value rule with its
-- enableKey skipped when that is the merged switch (the number or dropdown must stay usable while off).
local function Ungated(mod, rule, switch)
    local proxy = mod.rows.Proxy(rule)
    if switch and rule.enableKey == switch then
        local switchRule = mod.rows.Rule(switch)
        proxy.enableKey = switchRule and switchRule.enableKey or false
    end
    return proxy
end

-- The row's data from the first key's rule (label, identity, gate), given the record's label.
local function Data(env, spec, proxy)
    local mod = env.ui.mod
    local data = P.RuleRow(mod.page, mod.id, proxy, mod.adapter.KeyFn, env.sectionId)
    if data and spec.record.label then data.label = Tr(spec.record.label) end
    return data
end

-- Builds the row's control from its data and remembers its widgets for the search.
local function Finish(env, row, spec, proxy, data)
    local mod = env.ui.mod
    local built = { rows = { data }, pending = { proxy }, strings = {} }
    local y, entries = P.RuleGrid(env.ctx, row.frame, mod.page, mod.id, { proxy }, 0, env.controlWidth, mod.adapter.KeyFn,
        env.sectionId, 1, built)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y
end

------------------------------------------------------------------ choice
local function Matches(id, keys, choice)
    for position = 2, #choice do
        if P.Get(id, keys[position - 1]) ~= choice[position] then return false end
    end
    return true
end

-- The index of the choice the profile holds now (record = the row's first record).
function MR.Selected(id, keys, record)
    if record.readChoice then return record.readChoice(id, keys) end
    for index, choice in ipairs(record.choices) do
        if Matches(id, keys, choice) then return index end
    end
    return record.fallback or 1
end

-- The same expansion drives the private sample and the one undoable write.
local function ChoiceEdits(id, keys, record, index)
    local choice = record.choices[tonumber(index)]
    if not choice then return end
    if record.choiceValues then return record.choiceValues(id, keys, choice) end
    local values = {}
    for position = 2, #choice do values[keys[position - 1]] = choice[position] end
    return values
end

function MR.Choose(id, keys, record, index, label)
    local values = ChoiceEdits(id, keys, record, index)
    if values then return P.SetMany(id, values, label) end
end

-- record.reapply: the host's binding takes a pick of the shown choice for no change (MSUF 7.0 always), so the row
-- writes that one itself. Every other pick, and the refusal in combat, stay with the binding.
local function TakeRepeatedPick(id, spec, data, widget)
    local pass, key = widget._msuf2OnValueChanged, spec.keys[1]
    widget:SetOnValueChanged(function(value)
        if value ~= data.get() or P.Combat() then return pass(value) end
        MR.Choose(id, spec.keys, spec.record, value,
            M.HistoryStepLabel and P.RuleStepLabel(id, key) or P.catalog[id].rules[key].label)
    end)
end

function Editors.choice(env, row, spec)
    local mod, record, keys = env.ui.mod, spec.record, spec.keys
    local rule = mod.rows.Rule(keys[1])
    local proxy = rule and mod.rows.Proxy(rule)
    local data = proxy and Data(env, spec, proxy)
    if not data then return 0 end
    local values = {}
    for index, choice in ipairs(record.choices) do values[index] = { value = index, text = Tr(choice[1]) } end
    data.kind, data.values = "dropdown", values
    -- MSUF 8.0 samples the shown choice on hover only with this.
    data.reapplySelection = record.reapply
    P.MapDropdown(data, mod.id, keys[1], function(value) return ChoiceEdits(mod.id, keys, record, value) end)
    data.get = function() return MR.Selected(mod.id, keys, record) end
    local y = Finish(env, row, spec, proxy, data)
    if record.reapply then TakeRepeatedPick(mod.id, spec, data, row.widgets[1]) end
    return y
end

------------------------------------------------------------------ number with an off value
local function Meta(widget, mod, key, sectionId, label, kind)
    if M.RegisterControlMetadata then
        M.RegisterControlMetadata(widget, P.Meta(mod.page, mod.id, key, "setting", sectionId), label, kind)
    end
end

function Editors.numberOff(env, row, spec, read, edits)
    local mod = env.ui.mod
    local switch, valueKey = spec.keys[1], spec.keys[2]
    local rule = mod.rows.Rule(valueKey)
    if not rule then return 0 end
    local proxy, record = Ungated(mod, rule, switch), spec.record
    local function Get(key)
        if read then return read(key) end
        return P.Get(mod.id, key)
    end
    local off = record.off or 0
    local label = Tr(record.label or rule.label)
    local offLabel = Tr(record.offLabel or "Off")
    local function Enabled(explain) return P.RuleEnabled(mod.id, proxy, mod.adapter.KeyFn, explain) end
    local y = mod.rows.NumberField(env, row, { label = label, min = math.min(off, rule.min or off),
        max = math.max(off, rule.max or off), step = rule.step or 1, off = off, offLabel = offLabel,
        isOff = function() return not Get(switch) end,
        enabled = function() return Enabled() == true end,
        get = function() return Get(switch) and Get(valueKey) or off end,
        set = function(value)
            if value == off then
                if not Get(switch) then return end
                if edits then return P.SetMany(mod.id, edits(switch, { [switch] = false })) end
                return P.Set(mod.id, switch, false)
            end
            local clamped = math.max(rule.min or value, math.min(rule.max or value, value))
            local values = { [switch] = true, [valueKey] = clamped }
            return P.SetMany(mod.id, edits and edits(switch, values) or values)
        end })
    Meta(row.box, mod, valueKey, env.sectionId, label, "textinput")
    P.EditorChips.BindNumberReason(row, mod, proxy, mod.adapter.KeyFn)
    return y
end

-- Place Off one native step below the first valid value, including sliders for which zero is meaningful.
-- Disabling releases the override but retains the last custom value. Either storage key reveals this row.
function MR.OffSlider(data, id, switch, rule, enabledValue, disabledValue)
    local step = P.SliderStep(rule.min, rule.max, rule.default, rule.step)
    local off = rule.min - step
    data.kind, data.min, data.max, data.step = "slider", off, rule.max, step
    data.roundStep = step >= 1
    data.get = function()
        if P.Get(id, switch) ~= enabledValue then return off end
        return P.Get(id, rule.key)
    end
    data.set = function(value)
        value = tonumber(value)
        if not value or P.Combat() then return end
        if value <= off then return P.Set(id, switch, disabledValue) end
        return P.SetMany(id, { [switch] = enabledValue, [rule.key] = math.max(rule.min, math.min(rule.max, value)) })
    end
    data.offStep = off
end

function MR.FormatOffStep(widget, step)
    if not (widget and widget.SetValueFormatter) then return end
    local off = Tr("Off")
    widget:SetValueFormatter(function(value) if value == step then return off end end)
    if widget.SetValueParser then
        widget:SetValueParser(function(text) return text == off and step or tonumber(text) end)
    end
end

function Editors.sliderOff(env, row, spec)
    local mod, switch, valueKey = env.ui.mod, spec.keys[1], spec.keys[2]
    local rule = mod.rows.Rule(valueKey)
    if not rule then return 0 end
    local proxy = Ungated(mod, rule, switch)
    if rule.requiresChoice and rule.requiresChoice.key == switch then proxy.requiresChoice = false end
    local data = Data(env, spec, proxy)
    if not data then return 0 end
    local enabledValue, disabledValue = true, false
    if spec.mode then enabledValue, disabledValue = 2, 1 end
    MR.OffSlider(data, mod.id, switch, rule, enabledValue, disabledValue)
    return Finish(env, row, spec, proxy, data)
end

------------------------------------------------------------------ font or texture, or "off"
-- Picking the first choice turns the switch off and keeps the value; any other choice turns the switch on
-- with it, as one undo step.
function Editors.pickOrOff(env, row, spec)
    local mod = env.ui.mod
    local switch, valueKey = spec.keys[1], spec.keys[2]
    local rule = mod.rows.Rule(valueKey)
    if not rule then return 0 end
    local proxy = Ungated(mod, rule, switch)
    local data = Data(env, spec, proxy)
    if not data then return 0 end
    local list = data.values
    local link = P.LinkedText and P.LinkedText.Find(mod.id, valueKey)
    data.values = function()
        local values = { { value = OFF_CHOICE, text = Tr(spec.record.first) } }
        if link and not link:Own() then values[#values + 1] = { value = OWN_CHOICE, text = Tr("Own style") } end
        for _, entry in ipairs(list()) do values[#values + 1] = entry end
        return values
    end
    data.get = function()
        if not P.Get(mod.id, switch) then return OFF_CHOICE end
        return P.Get(mod.id, valueKey)
    end
    P.MapDropdown(data, mod.id, valueKey, function(value)
        if link then
            if value == OFF_CHOICE then return link:Edits(switch, false) end
            if value == OWN_CHOICE then return link:Edits(switch, true, true) end
            return link:Edits(valueKey, value or "")
        end
        if value == OFF_CHOICE then return { [switch] = false }, switch end
        return { [switch] = true, [valueKey] = value or "" }
    end)
    return Finish(env, row, spec, proxy, data)
end

------------------------------------------------------------------ one value for several keys
-- The stored value of a control's value, as the rule's own row would write it.
local function Stored(rule, value)
    if type(rule.default) == "boolean" then
        if rule.choices then return tonumber(value) == 2 end
        return value == true
    end
    if rule.font or rule.texture or rule.border then return value or "" end
    return tonumber(value) or rule.default
end

function Editors.mirror(env, row, spec)
    local mod = env.ui.mod
    local rule = mod.rows.Rule(spec.keys[1])
    local proxy = rule and mod.rows.Proxy(rule)
    local data = proxy and Data(env, spec, proxy)
    if not data then return 0 end
    local function Edits(value)
        local written, stored = {}, Stored(rule, value)
        for _, key in ipairs(spec.keys) do written[key] = stored end
        return written
    end
    if data.kind == "dropdown" then P.MapDropdown(data, mod.id, spec.keys[1], Edits)
    else data.set = function(value) P.SetMany(mod.id, Edits(value)) end end
    return Finish(env, row, spec, proxy, data)
end

function Editors.aggregate(env, row, spec)
    local mod = env.ui.mod
    local rule = mod.rows.Rule(spec.keys[1])
    local proxy = rule and mod.rows.Proxy(rule)
    local data = proxy and Data(env, spec, proxy)
    if not data then return 0 end
    local keys = spec.keys
    data.kind = "dropdown"
    data.values = { { value = ALL_ON, text = Tr("On") }, { value = ALL_OFF, text = Tr("Off") },
        { value = MIXED, text = Tr("Mixed"), disabled = true } }
    data.get = function()
        local on, off = false, false
        for _, key in ipairs(keys) do
            if P.Get(mod.id, key) then on = true else off = true end
        end
        if on and off then return MIXED end
        return on and ALL_ON or ALL_OFF
    end
    P.MapDropdown(data, mod.id, keys[1], function(value)
        if value ~= ALL_ON and value ~= ALL_OFF then return end
        local written = {}
        for _, key in ipairs(keys) do written[key] = value == ALL_ON end
        return written
    end)
    return Finish(env, row, spec, proxy, data)
end

------------------------------------------------------------------ rows that come and go
-- One condition of showWhen against the profile ("key=a|b", "key!=a"); "@" stands for the scope.
local function Holds(id, condition, scope)
    local key, operator, wanted = condition:match("^%s*([^=!]+)(!?=)(.-)%s*$")
    if not key then return true end
    key = key:gsub("^@", scope or "")
    local rule = P.catalog[id].rules[key]
    if not rule then return true end
    local current = tostring(Effective(id, key))
    local found = false
    for value in wanted:gmatch("[^|]+") do
        if value == current then found = true end
    end
    return found == (operator == "="), key
end

local function ShownWhen(id, showWhen, scope)
    for condition in showWhen:gmatch("[^;]+") do
        local holds, key = Holds(id, condition, scope)
        if not holds then return false, key end
    end
    return true
end

-- adapter.RowShown for a module (a row with showWhen shows only while it holds; others always).
-- A hidden dependent setting's search result lands on the control that makes it available.
function MR.HiddenBy(id, record, key, scope)
    if not (record and record.showWhen) then return end
    local prefix = scope or key:match("^(bar%d+)") or ""
    local suffix = key:match("^bar(%d+)") or (scope or ""):match("^bar(%d+)$") or ""
    local _, blocker = ShownWhen(id, record.showWhen:gsub("%*", suffix), prefix)
    return blocker
end

function MR.RowShown(id)
    return function(spec, scope)
        local showWhen = spec.record and spec.record.showWhen
        if showWhen then return ShownWhen(id, showWhen, scope) end
        return nil
    end
end

local function Signature(mod, panel)
    local hook, scope, parts = mod.adapter.RowShown, panel.kind, {}
    local planKey = tostring(scope) .. (panel.suiteFont and ":suite" or "")
    local plans = panel.plans[planKey] or {}
    local homes = panel.part.home and P.EditorHomes.Of(mod)
    local groups = homes and homes.Sections(panel.part, scope, panel.suiteFont, panel.focus)
        or mod.registry.ShownGroupsFor(panel.part, scope)
    for _, group in ipairs(groups) do
        for _, spec in ipairs(group.plan or plans[group.id] or {}) do
            if spec.record and spec.record.showWhen then parts[#parts + 1] = hook(spec, scope) == false and "0" or "1" end
        end
    end
    return tostring(scope) .. ":" .. table.concat(parts)
end

-- Page build: after each write the shown panel lays out again when a showWhen row came or went.
function MR.Watch(ctx, id)
    local mod = P.EditorRegistry.Module(id)
    M.TrackRefresh(ctx, function()
        local ui = mod.nav and mod.nav.ui
        local panel = ui and mod.allSettings.Current(ui)
        if not (panel and panel.frame:IsShown()) then return end
        local signature = Signature(mod, panel)
        if panel.shownSignature == signature then return end
        mod.allSettings.Layout(ui, panel)
        panel.shownSignature = signature
    end)
end
