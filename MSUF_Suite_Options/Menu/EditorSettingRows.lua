local _, P = ...
-- Shared editor and overlay rows. Hooks belong to mod.adapter, row builders to mod.rows.
-- Keep the same search identity across scopes and let the parts list own presence switches.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EditorRows = { RESET_SLOT = 24 }
P.EditorSettingRows = EditorRows
-- A hint stands right under its controls' cell and HINT_BELOW above the row's end: nearer its own row than the next.
local HINT_BELOW, ROW_GAP, BOX_WIDTH = T.spacing.xs, T.spacing.xs, 52
-- Width of both step buttons, their gaps and the value box.
local MINI, FIELD_H, STEP_GAP = T.controlHeights.buttonMini, T.controlHeights.inputCompact, T.spacing.optical
local PLUS_ROOM = STEP_GAP + MINI
-- A one-line field's content height: with the row's own gap, fields stand a box and one md gap apart. A button
-- row's: the row ends md under its button, as under a switch or a slider.
local FIELD_LINE, BUTTON_LINE = FIELD_H + T.spacing.md - ROW_GAP, T.controlHeights.button + T.spacing.md - ROW_GAP
EditorRows.BUTTON_LINE = BUTTON_LINE
EditorRows.STEPPER_ROOM = 2 * PLUS_ROOM
EditorRows.FIELD_ROOM = EditorRows.RESET_SLOT + EditorRows.STEPPER_ROOM + BOX_WIDTH
local Impl = {}

local function Rule(mod, key) return P.EditorRegistry.Catalog(mod).rules[key] end

function Impl.SectionId(mod, part, group) return mod.registry.SectionId(part, group) end
function Impl.Rule(mod, key) return Rule(mod, key) end

-- Whether the module's own text settings show instead of a host's shared font.
function Impl.SuiteFont(mod)
    local hook = mod.adapter.SuiteFont
    return hook ~= nil and hook() == true
end

------------------------------------------------------------------ values
-- No Look governs an editor's own catalog (Skinning's).
function Impl.LookValue(mod, key)
    local rule = Rule(mod, key)
    if rule and P.catalog[mod.id] then return P.LookValue(mod.id, key) end
    return rule and rule.default
end

-- Hex colors and media paths are the same in any letter case, typed text ("%M" and "%m") is not.
function EditorRows.SameValue(a, b, rule)
    if type(a) == "string" and type(b) == "string" and rule and (rule.color or rule.font or rule.texture or rule.border) then return a:lower() == b:lower() end
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0001 end
    return a == b
end

-- Changed: a catalog setting the player changed in the options (P.Edited) whose value now differs from the active Look.
-- What a fresh, installed or imported profile ships is never "changed", however far it is from its default or the Look.
function Impl.Changed(mod, key)
    local look = P.EditorRegistry.Catalog(mod).look
    local lookKey = look and P.LookKeyOf(look, key)
    if key == (lookKey or "look") or not Rule(mod, key) or not P.Edited(mod.id, key) then return false end
    return not EditorRows.SameValue(P.Get(mod.id, key), Impl.LookValue(mod, key), Rule(mod, key))
end

local function FileName(path)
    local name = tostring(path):match("([^\\/]+)$") or tostring(path)
    return (name:gsub("%.%a+$", ""))
end

-- A short, translated text for a setting's value (summaries and the reset's tooltip).
function EditorRows.FormatValue(rule, value)
    if rule.choices then
        local index = type(value) == "boolean" and (value and 2 or 1) or tonumber(value)
        local choice = index and rule.choices[index]
        if choice then return Tr(choice) end
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) == "number" then return tostring(math.floor(value * 100 + 0.5) / 100) end
    if value == "" or value == nil then return Tr(rule.border and rule.defaultLabel or "None") end
    if rule.color then return "#" .. tostring(value) end
    if rule.font or rule.texture then return FileName(value) end
    return rule.border == "style" and P.RuleValueText(nil, rule, value) or tostring(value)
end

function Impl.Format(mod, key, value)
    local rule = Rule(mod, key)
    if not rule then return "" end
    if value == nil then value = P.Get(mod.id, key) end
    return EditorRows.FormatValue(rule, value)
end

------------------------------------------------------------------ presence
local function GateHolds(mod, gate, scope)
    if not gate then return true end
    local key, wanted = gate:match("^([^=]+)=(.+)$")
    if not key then return true end
    key = key:gsub("^@", scope or "")
    if not Rule(mod, key) then return false end
    local value = P.Get(mod.id, key)
    if wanted == "true" or wanted == "false" then return value == (wanted == "true") end
    return tostring(value) == wanted
end

local function OffValue(record)
    if record.off == nil then return false end
    return record.off
end
EditorRows.OffValue = OffValue

local function PresenceOn(mod, key, record, scope)
    local hook = mod.adapter.PresenceOn
    if hook then
        local on = hook(key, record, scope)
        if on ~= nil then return on end
    end
    return P.Get(mod.id, key) ~= OffValue(record)
end

-- Cache registry records only. Re-evaluate the gates and switch states on every call.
function Impl.Presence(mod, part, scope)
    local cache = mod.presenceCache
    if not cache or cache.index ~= mod.index then
        cache = { index = mod.index, records = {} }
        mod.presenceCache = cache
    end
    local id = part.key .. ":" .. tostring(scope)
    local entry = cache[id]
    if not entry then
        entry = { list = mod.registry.PresenceFor(part, scope), active = {} }
        for _, key in ipairs(entry.list) do cache.records[key] = mod.registry.Setting(key) end
        cache[id] = entry
    end
    local keys, on, differ, count = entry.active, nil, false, 0
    for _, key in ipairs(entry.list) do
        local record = cache.records[key]
        if record and Rule(mod, key) and GateHolds(mod, record.gate, scope) then count = count + 1 keys[count] = key end
    end
    for index = #keys, count + 1, -1 do keys[index] = nil end
    for index, key in ipairs(keys) do
        local state = PresenceOn(mod, key, cache.records[key], scope)
        if index == 1 then on = state elseif state ~= on then differ, on = true, on or state end
    end
    local hook = mod.adapter.Presence
    local own = hook and hook(part, scope)
    if own ~= nil then on, differ = own == true, false end
    return keys, on, differ
end

-- A choice switch remembers the mode it had for the session (per profile),
-- so off and on again keeps it; never "Keep Blizzard setting", which may
-- keep the part off.
local modes = setmetatable({}, { __mode = "k" })
local function Inherits(mod, key)
    local first = Rule(mod, key).choices and Rule(mod, key).choices[1]
    return first == "Keep Blizzard setting" or first == "Keep Blizzard settings"
end

local function OnValue(mod, key, record)
    if record.on ~= nil then return record.on end
    local off, default = OffValue(record), Rule(mod, key).default
    if off == false then return true end
    if default ~= off and not (default == 1 and Inherits(mod, key)) then return default end
    return 2
end

function Impl.SwitchValue(mod, key, on)
    local record = mod.registry.Setting(key)
    local off, profile = OffValue(record), P.Suite.DB
    local modules = modes[profile]
    local remembered = modules and modules[mod.id]
    if on then
        local mode = remembered and remembered[key]
        if mode ~= nil and mode ~= off and not (mode == 1 and Inherits(mod, key)) then return mode end
        return OnValue(mod, key, record)
    end
    local current = P.Get(mod.id, key)
    if type(off) == "number" and current ~= off then
        remembered = remembered or {}
        modules = modules or {}
        modes[profile], modules[mod.id], remembered[key] = modules, remembered, current
    end
    return off
end

-- The setting a part needs on besides its own switch (adapter.Gate), or nil.
-- The part's switch turns it on with the part and never waits for it.
function Impl.Gate(mod, part, scope)
    local hook = mod.adapter.Gate
    local gate = hook and part and hook(part, scope)
    return gate and Rule(mod, gate) and gate or nil
end

-- Writes the part's switch: both settings of a two-key part, and the gate
-- when the part goes on (switching off leaves the gate), one undo step named "<scope>, <part>: On".
function Impl.SetPresence(mod, part, scope, on)
    if P.Combat() then return false end
    local keys = mod.rows.Presence(part, scope)
    -- SetPresence is REGISTRY_FORMAT's name for the same hook.
    local hook = mod.adapter.WritePresence or mod.adapter.SetPresence
    if hook then
        local result = hook(part, scope, on, keys)
        if result ~= nil then return result end
    end
    local values = {}
    for _, key in ipairs(keys) do values[key] = Impl.SwitchValue(mod, key, on) end
    if not next(values) then return false end
    local gate = on and mod.rows.Gate(part, scope)
    if gate and not P.Get(mod.id, gate) then values[gate] = true end
    local name, kind = P.EditorRegistry.DisplayLabel(mod, part, scope), mod.adapter.tabLabel or scope and mod.search.KindLabel(scope)
    return P.SetMany(mod.id, values, ("%s: %s"):format(kind and Tr(kind) .. ", " .. name or name, Tr(on and "On" or "Off")))
end

------------------------------------------------------------------ plan
-- The checkboxes of a checklist group: one row per item, its switch settings as the row's keys.
local function ChecklistPlan(registry, part, group, scope)
    local rows = {}
    for _, item in ipairs(registry.Checklist(part, scope)) do
        local keys = registry.PresenceFor(item, scope)
        rows[#rows + 1] = { id = "checklist:" .. item.key, keys = keys, record = registry.Setting(keys[1]), checklist = item,
            group = group.id }
    end
    return rows
end

-- The hint or requirement a row says (nil for a tag, which every row says for itself).
local function Said(registry, record, id)
    if record.hint then
        local text, kind = registry.Hint(record.hint)
        return kind ~= "tag" and text or nil
    end
    return id and record.requires or nil
end

local EMPTY_KEYS = {}

-- The rows of one group on one scope, in registry order: { id, keys = { ... },
-- record, overlay = id?, editor = id?, number = true?, note = true?, sameNote = true?, checklist = item? }
-- (note: the hint of a setting without a row, a preview-edited one or a part's own switch, as plain text;
-- sameNote: an earlier row of the group already shows this hint or requirement; checklist: the item
-- whose checkbox the row is). Second: the placed keys without a row (nil for a checklist).
function Impl.Plan(mod, part, group, scope, variant)
    local registry = mod.registry
    if group.checklist then return ChecklistPlan(registry, part, group, scope) end
    local rows, byId, notes, rowless = {}, {}, {}, nil
    for _, key in ipairs(registry.RowKeys(part, group, scope)) do
        local record = registry.Setting(key)
        local dropped = not record or registry.Dropped(key)
        local id = not dropped and registry.RowId(record, key, variant)
        local note = not dropped and not id and registry.NoteId(record, variant, key)
        if not dropped and not id then
            rowless = rowless or {}
            rowless[#rowless + 1] = key
        end
        if id or note then
            -- A hint or requirement several rows share shows once per group, under the first of them; a tag
            -- (where the setting applies) shows on every row.
            local said = Said(registry, record, id)
            local row = byId[id or note]
            if row then
                row.keys[#row.keys + 1] = key
            elseif not (note and notes[said]) then
                local overlay = id and record.editor and record.editor:match("^overlay:(.+)$") or nil
                row = { id = id or note, keys = { key }, record = record, overlay = overlay, note = note and true or nil,
                    editor = id and not overlay and record.editor or nil, number = id and record.number or nil,
                    group = group.id, sameNote = id and said and notes[said] or nil }
                byId[row.id], rows[#rows + 1] = row, row
            end
            if said then notes[said] = true end
        end
    end
    return rows, rowless or EMPTY_KEYS
end

-- The overlay's own settings of one part on one scope (every group).
function Impl.OverlayKeys(mod, part, overlay, scope)
    local keys, editor, registry = {}, "overlay:" .. overlay, mod.registry
    for _, group in ipairs(registry.ShownGroupsFor(part, scope)) do
        for _, key in ipairs(registry.RowKeys(part, group, scope)) do
            local record = registry.Setting(key)
            if record and record.editor == editor and not registry.Dropped(key) then keys[#keys + 1] = key end
        end
    end
    return keys
end

------------------------------------------------------------------ build
-- Runs build(...) and moves the refreshers it added to the page into a list of
-- its own (BasicsPanel's pattern): a page refresh runs only shown rows.
function Impl.Capture(_, ctx, build, ...)
    local list = ctx.refreshers or ctx.entry and ctx.entry.refreshers
    local first = list and #list + 1
    local a, b = build(...)
    local own = {}
    if list then
        for index = first, #list do own[#own + 1], list[index] = list[index], nil end
    end
    return own, a, b
end

-- The proxy a row edits: settings that turn their override on themselves
-- (rule.autoOverride). Colors are never inline (MSUF's ::: in the header).
function Impl.Proxy(mod, rule)
    local proxy = setmetatable({ autoOverride = mod.adapter.autoOverride ~= false, inlineColorPage = false },
        { __index = rule })
    local hook = mod.adapter.Proxy
    if hook then hook(proxy, rule) end
    return proxy
end

function EditorRows.Remember(row, entries, grid)
    if grid and row.group then row.resizeCell, row.baseHeight = grid.resizeCell, grid.baseHeight end
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
end

function Impl.CatalogRow(mod, env, row, spec)
    local rule = Rule(mod, spec.keys[1])
    if not rule then return 0 end
    local proxy = mod.rows.Proxy(rule)
    local keyFn, built = mod.adapter.KeyFn, nil
    if rule.hidden then
        -- A hidden rule with an editor of its own (a cut direction): its plain row.
        local data = P.RuleRow(mod.page, mod.id, proxy, keyFn, env.sectionId)
        if not data then return 0 end
        built = { rows = { data }, pending = { proxy }, strings = {} }
    end
    -- A part row's editWhileOff (registry) keeps its controls editable while the module is off.
    local editWhileOff = env.part and env.part.row and env.part.row.editWhileOff or nil
    local y, entries, grid = P.RuleGrid(env.ctx, row.frame, mod.page, mod.id, { proxy }, 0, env.controlWidth, keyFn,
        env.sectionId, 1, built, editWhileOff)
    EditorRows.Remember(row, entries, grid)
    if not grid and #entries == 1 then row.inputBottom = y end
    return y
end

-- A row of an editor or host setting that has no catalog rule: plain rows.
function Impl.PlainRows(_, env, row, data, keys)
    local grid = P.W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = env.controlWidth, columns = 1, rows = data })
    for _, widget in ipairs(grid.list) do row.widgets[#row.widgets + 1] = widget end
    for _, spec in ipairs(data) do
        local widget = spec.kind == "toggle" and grid.controls[spec.id]
        local label = widget and HM.GetControlLabel(widget)
        if label and spec.get then M.TrackRefresh(env.ctx, function() P.PaintSettingState(label, spec) end) end
    end
    if row.spec and (row.spec.presencePart or row.spec.checklist) then row.resizeCell, row.baseHeight = grid.resizeCell, grid.baseHeight end
    row.hostKeys = keys
    return grid.bottomY
end

-- A setting another menu owns: its name and the way there.
function Impl.LinkRow(mod, env, row, key, text)
    local labels = mod.adapter.LinkLabels or {}
    local label = P.Text(row.frame, labels[key] or key, 16, -4, env.controlWidth - 96)
    local _, _, section = mod.registry.Setting(key)
    local page, target = (section or ""):match("^([^:]+):(.+)$")
    local button = P.Button(env.ctx, row.frame, text or "Open", env.controlWidth - 72, 0, 88, function()
        if not page or P.Combat() then return end
        local open = mod.adapter.OpenHostLink
        if open and open(page, target, key) then return end
        P.Suite.HostBridge.OpenExactMenuSetting(M, page, target, key)
    end, function() return page ~= nil end, P.Meta(mod.page, mod.id, "link." .. key, "action", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    row.label = label
    return -BUTTON_LINE
end

-- A host setting without a catalog rule: the link to the page that owns it.
function Impl.HostRow(mod, env, row, spec) return mod.rows.LinkRow(env, row, spec.keys[1]) end

-- An overlay's name: the page's (OVERLAY_TITLES), else the title of the group its settings stand in; never its id
-- (a contract keeps every overlay named).
function Impl.OverlayTitle(mod, overlay, record)
    local title = mod.rows.OVERLAY_TITLES[overlay] or record and record.group and record.group.title
    return title and Tr(title) or ""
end

-- Standard overlays refresh their own rows on open without writing any settings.
local OPEN_ONLY = { navigationOnly = true }
local function OverlayRow(mod, env, row, spec)
    local title = mod.rows.OverlayTitle(spec.overlay, spec.record)
    local specials = mod.adapter.Overlays
    local options = not (specials and specials[spec.overlay]) and OPEN_ONLY or nil
    local button = P.Button(env.ctx, row.frame, title .. "  \226\128\186", 16, 0, env.controlWidth, function()
        mod.overlay.Open(env.ui, spec.overlay, env.part, nil)
    end, nil, P.Meta(mod.page, mod.id, "overlay." .. spec.overlay .. "." .. env.part.key, "action", env.sectionId), options)
    row.widgets[#row.widgets + 1] = button
    row.overlayButton = button
    return -BUTTON_LINE
end

------------------------------------------------------------------ number fields
-- What a field shows and saves: whole numbers for a whole step, else hundredths. Edit Mode, grips and sliders save
-- values between two steps, so the step itself is only what - and + add.
local function Exact(value, data)
    local scale = (tonumber(data.step) or 1) >= 1 and 1 or 100
    value = math.floor(value * scale + 0.5) / scale
    return math.max(data.min or value, math.min(data.max or value, value))
end

-- A "-" or "+" step button (side: -1 left of the box, 1 right) as MSUF draws them beside a slider: the control font,
-- centered (T.Button's padding clips one character). A click leaves the box first: its text is written, then stepped.
local function FieldButton(frame, text, side, box, commit)
    local button = T.Button(frame, text, MINI, MINI, { noSearch = true, history = false })
    local label = HM.GetControlLabel(button)
    if T.ApplyMenuFont and label then T.ApplyMenuFont(label, 0, "control") end
    if T.CenterButtonLabel then T.CenterButtonLabel(button) end
    button:SetPoint(side < 0 and "RIGHT" or "LEFT", box, side < 0 and "LEFT" or "RIGHT", side * STEP_GAP, 0)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() box:ClearFocus() commit() end)
    return button
end

-- Editable numeric setting with step buttons.
function Impl.NumberField(_, env, row, data)
    local frame = row.frame
    local boxWidth = BOX_WIDTH
    row.label = P.Text(frame, data.label or "", 16, -6, math.max(60, env.controlWidth - 120))
    if data.offLabel then
        P.SetTranslatedText(row.label, data.offLabel)
        boxWidth = math.max(boxWidth, math.ceil(row.label:GetStringWidth() or 0) + 18)
        P.SetTranslatedText(row.label, data.label)
        row.label:SetWidth(math.max(60, env.controlWidth - 68 - boxWidth))
    end
    local box = PixelLayoutRegion(CreateFrame("EditBox", nil, frame, "InputBoxTemplate"))
    box:SetSize(boxWidth, FIELD_H)
    -- Where the box stands from the row's top right corner (PreviewFields moves it under a label that takes the line).
    row.boxX, row.boxY = -(EditorRows.RESET_SLOT + PLUS_ROOM), -STEP_GAP
    box:SetPoint("TOPRIGHT", frame, "TOPRIGHT", row.boxX, row.boxY)
    box:SetAutoFocus(false)
    if not data.offLabel then box:SetMaxLetters(8) end
    -- First-click selection was added to the 8.0 host.
    local bar = M.PreviewSelectionBar
    if bar and bar.BindNumberSelection then bar.BindNumberSelection(box) end
    if T.SkinEditBox then T.SkinEditBox(box) end
    local function Paint()
        local enabled = not data.enabled or data.enabled()
        local off = data.isOff and data.isOff()
        if not box:HasFocus() then
            local value = Exact(tonumber(data.get()) or 0, data)
            box:SetText(value == data.off and off and data.offLabel or tostring(value))
        end
        P.EditorChips.SetNumberEnabled(row, box, enabled)
        frame:SetAlpha(enabled and not off and 1 or 0.55)
    end
    local function Commit(value, typed)
        value = data.offLabel and value == data.offLabel and data.off or tonumber(value)
        if value and not P.Combat() and (not data.enabled or data.enabled()) then
            value = Exact(value, data)
            if value ~= tonumber(data.get()) or typed and data.drawn and data.drawn() then data.set(value) end
        end
        Paint()
    end
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() end)
    local initial, profile, text, typed
    local function BindBoxScript(script, handler)
        if box:GetScript(script) then box:HookScript(script, handler) else box:SetScript(script, handler) end
    end
    BindBoxScript("OnEditFocusGained", function(self)
        local drawn = data.drawn and data.drawn()
        if drawn then self:SetText(tostring(drawn)) self:HighlightText() end
        initial, profile, text, typed = data.get(), P.Suite.DB, self:GetText(), false
    end)
    BindBoxScript("OnTextChanged", function(_, userInput) if userInput then typed = true end end)
    BindBoxScript("OnEditFocusLost", function(self)
        local value = self:GetText()
        if (typed or value ~= text) and profile == P.Suite.DB and initial == data.get() then
            Commit(value, typed)
        else
            Paint()
        end
        initial, profile, text, typed = nil, nil, nil, nil
    end)
    local step = tonumber(data.step) or 1
    row.minus = FieldButton(frame, "-", -1, box, function() Commit((tonumber(data.get()) or 0) - step) end)
    row.plus = FieldButton(frame, "+", 1, box, function() Commit((tonumber(data.get()) or 0) + step) end)
    box.editBox, row.box = box, box
    row.widgets[#row.widgets + 1] = box
    M.TrackRefresh(env.ctx, Paint)
    row.label:SetWordWrap(true)
    return -math.max(FIELD_LINE, math.ceil(row.label:GetStringHeight() or 12) + 10)
end

-- A catalog setting flagged `number`: its RuleRow's getter, setter and gate,
-- shown as a number field with its search identity on the value box.
local function NumberRow(mod, env, row, spec)
    local rule = Rule(mod, spec.keys[1])
    if not rule then return 0 end
    local proxy = mod.rows.Proxy(rule)
    local data = P.RuleRow(mod.page, mod.id, proxy, mod.adapter.KeyFn, env.sectionId)
    if not data or not data.set then return mod.rows.CatalogRow(env, row, spec) end
    local y = mod.rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = rule.min,
        max = rule.max, step = rule.step or 1, enabled = function() return P.RuleEnabled(mod.id, proxy) == true end })
    if M.RegisterControlMetadata then M.RegisterControlMetadata(row.box, data, data.label, "textinput") end
    P.EditorChips.BindNumberReason(row, mod, proxy, mod.adapter.KeyFn)
    return y
end

-- A checklist checkbox: the item's switch, named by its label on the scope (the part's own writes).
local function ChecklistRow(mod, env, row, spec)
    local item, scope = spec.checklist, env.scope
    local data = { kind = "toggle", id = "checklist." .. item.key, label = Tr(mod.registry.Label(item, scope) or item.label),
        get = function() return select(2, mod.rows.Presence(item, scope)) == true end,
        set = function(on) return mod.rows.SetPresence(item, scope, on == true) end }
    return mod.rows.PlainRows(env, row, { data }, spec.keys)
end

local function Content(mod, env, row, spec)
    if spec.note then return 0 end
    if spec.checklist then return ChecklistRow(mod, env, row, spec) end
    if spec.overlay then return OverlayRow(mod, env, row, spec) end
    if spec.editor then
        local editor = mod.rows.EDITORS[spec.editor]
        if editor then return editor(env, row, spec) end
    end
    if spec.keys[1]:find(".", 1, true) then return mod.rows.HostRow(env, row, spec) end
    if spec.number then return NumberRow(mod, env, row, spec) end
    return mod.rows.CatalogRow(env, row, spec)
end

------------------------------------------------------------------ markers
local function Accent()
    local color = T.colors.accent or T.colors.text
    return color[1], color[2], color[3]
end

-- Markers stop at the first changed key. The reset action and tooltip
-- request a list only when clicked or hovered.
function Impl.RowChanges(mod, row, keys)
    for _, key in ipairs(row.keys) do
        if mod.rows.Changed(key) then
            if not keys then return true end
            keys[#keys + 1] = key
        end
    end
    return keys or false
end

function Impl.ResetKeys(mod, row)
    return Impl.RowChanges(mod, row, {})
end

-- Every reset is one undo step: the keys return to the active Look's values.
function Impl.Reset(mod, keys)
    if P.Combat() or #keys == 0 then return false end
    return P.ResetRules(mod.id, nil, nil, keys)
end

local function LookTooltip(mod, row)
    local lines = {}
    for _, key in ipairs(Impl.ResetKeys(mod, row)) do
        local value = mod.rows.Format(key, mod.rows.LookValue(key))
        local rule = #row.keys > 1 and mod.rows.Rule(key)
        lines[#lines + 1] = rule and (Tr(rule.label) .. ": " .. value) or value
    end
    local hasLook = P.catalog[mod.id] and P.catalog[mod.id].look ~= nil
    local template = hasLook and "Look value: %s" or "Default value: %s"
    return Tr(template):format(table.concat(lines, ", "))
end

-- The reset of a changed setting, top right in frame: MSUF's undo mark (a texture, no glyph).
function EditorRows.ResetButton(frame, onClick)
    local reset = PixelLayoutRegion(CreateFrame("Button", nil, frame))
    reset:SetSize(20, 20)
    reset:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -2, -2)
    P.ResetIcon(reset, 14):SetPoint("CENTER", reset, "CENTER", 0, 0)
    local hover = reset:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(reset)
    hover:SetColorTexture(1, 1, 1, 0.08)
    HM.SkipHistoryCheckpoint(reset)
    reset:SetScript("OnClick", onClick)
    return reset
end

local function Decorate(mod, row)
    local frame = row.frame
    row.accent = frame:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    row.accent:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, ROW_GAP)
    row.accent:SetWidth(2)
    row.accent:SetColorTexture(Accent())
    -- Textures, not glyphs: the menu fonts have no circle or undo arrow.
    row.dot = PixelLayoutRegion(frame:CreateTexture(nil, "ARTWORK"))
    row.dot:SetSize(5, 5)
    row.dot:SetPoint("TOPLEFT", frame, "TOPLEFT", 6, -7)
    row.dot:SetColorTexture(Accent())
    local reset = EditorRows.ResetButton(frame, function() mod.rows.Reset(Impl.ResetKeys(mod, row)) end)
    local hasLook = P.catalog[mod.id] and P.catalog[mod.id].look ~= nil
    M.AddTooltip(reset, function() return Tr(hasLook and "Reset to Look" or "Reset to default") end,
        function() return LookTooltip(mod, row) end)
    row.reset = reset
    row.flash = frame:CreateTexture(nil, "BACKGROUND")
    row.flash:SetAllPoints(frame)
    row.flash:SetColorTexture(Accent())
    row.flash:SetAlpha(0)
end

-- The changed marker: accent bar, dot and the undo-mark reset (catalog settings only).
function Impl.Paint(mod, row)
    -- A note's settings mark their changes in the preview's selection bar.
    local changed = not row.spec.note and Impl.RowChanges(mod, row)
    row.changed = changed
    row.accent:SetShown(changed)
    row.dot:SetShown(changed)
    row.reset:SetShown(changed)
    return changed
end

function Impl.Refresh(mod, row)
    for _, refresh in ipairs(row.refreshers) do refresh() end
    mod.rows.Paint(row)
    P.EditorChips.RefreshNeedsLink(mod, row)
end

-- The checklist item the preview selected: a quiet accent fill on its row (on = false clears it).
function Impl.Mark(_, row, on)
    if not row then return end
    if on and not row.mark then
        row.mark = row.frame:CreateTexture(nil, "BACKGROUND")
        row.mark:SetAllPoints(row.frame)
        row.mark:SetColorTexture(Accent())
        row.mark:SetAlpha(0.16)
    end
    if row.mark then row.mark:SetShown(on == true) end
end

-- A requirement whose setting stands in another part: "Set in <that part> ›" under its line, a link there.
local function HintLink(mod, env, row, key, text, y)
    local link = PixelLayoutRegion(CreateFrame("Button", nil, row.frame))
    link.text = P.Text(link, "", 0, 0, env.controlWidth, T.colors.accent or T.colors.text)
    P.SetTranslatedText(link.text, text)
    local height = math.ceil(link.text:GetStringHeight() or 12)
    link:SetPoint("TOPLEFT", row.frame, "TOPLEFT", T.indent, y)
    link:SetSize(env.controlWidth, height)
    HM.SkipHistoryCheckpoint(link)
    link:SetScript("OnClick", function() if not P.Combat() then mod.nav.Reveal(key) end end)
    row.hintLink = link
    return y - height
end

local function Line(env, row, text, y)
    local line = P.Text(row.frame, "", T.indent, y, env.controlWidth, T.colors.muted)
    P.SetTranslatedText(line, text)
    line:SetWordWrap(true)
    return line, y - math.ceil(line:GetStringHeight() or 12)
end

-- The lines under a row: its hint, else its requirement ("Works only while …", with HintLink when its setting stands
-- elsewhere); then for a shared setting "Applies to: <parts>" (registry.AppliesTo, row.applies). A tag line alone
-- (a scope hint, or that "Applies to") is the row's tag: a group whose rows all say it names it once (PlaceGroup).
local function Hint(mod, env, row, y)
    local record, text, kind, link, where = row.spec.record
    if not row.spec.sameNote then
        if record.hint and not row.hasSkinStatus then text, kind = mod.registry.Hint(record.hint) end
        text = text and Tr(text)
        if not text and record.requires then text, link, where = mod.registry.RequiresText(record.requires, env.part, env.scope) end
    end
    local applies = mod.registry.AppliesTo(row.keys[1], env.scope)
    if text then
        row.hint, y = Line(env, row, text, kind == "cost" and P.Costly.Tag(row, y) or y)
        if link then y = HintLink(mod, env, row, link, where, y) end
    end
    if applies then row.applies, y = Line(env, row, applies, y) end
    if kind == "tag" and not applies then
        row.tag, row.tagLine = text, row.hint
    elseif applies and not text then
        row.tag, row.tagLine = applies, row.applies
    end
    if not (text or applies) then return y end
    return y - HINT_BELOW
end

-- The Suite font can wrap a title that fit when the host measured it.
function EditorRows.FitFieldCaption(row, bottom)
    if #row.widgets ~= 1 then return bottom end
    local field = row.widgets[1]
    local title = HM.GetControlTitle(field)
    if not title or not title.GetPoint or not field.GetPoint then return bottom end
    local width, measure = title:GetWidth(), title.GetUnboundedStringWidth or title.GetStringWidth
    if width <= 0 or measure(title) <= width then return bottom end
    local tp, parent, ta, tx, ty = title:GetPoint(1)
    local fp, owner, fa, fx, fy = field:GetPoint(1)
    if tp ~= "TOPLEFT" or fp ~= tp or parent ~= row.frame or owner ~= parent
        or ta ~= fa or tx ~= fx or fy >= ty then return bottom end
    if row.resizeCell or row.inputBottom then row.wrappedTitle = title end
    title:SetWordWrap(true)
    title:SetNonSpaceWrap(true)
    local _, size = title:GetFont()
    local height = math.ceil(math.max(title:GetStringHeight(), 2 * (size or 12) + 2))
    title:SetHeight(height)
    local extra = height + 4 - (ty - fy)
    if extra <= 0 then return bottom end
    if row.wrappedTitle and P.W.PlaceSettingsField then P.W.PlaceSettingsField(field, parent, tx, ty, nil, height + 4)
    else field:SetPoint(fp, owner, fa, fx, fy - extra) end
    return bottom - extra
end

-- Builds one planned row into env.parent. env: ctx, ui, part, parent, width,
-- sectionId, scope. The row's refreshers stay with it (Refresh).
function Impl.Build(mod, env, spec)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, env.parent))
    frame:SetSize(env.width, 30)
    local row = { spec = spec, id = spec.id, keys = spec.keys, frame = frame, widgets = {},
        inspector = env.ui and env.ui.inspector, part = env.part, group = env.group }
    env.controlWidth = env.width - EditorRows.RESET_SLOT - T.indent
    local y
    row.refreshers, y = mod.rows.Capture(env.ctx, Content, mod, env, row, spec)
    y = P.PreviewFields.RowShortcut(mod, env, row, EditorRows.FitFieldCaption(row, y or 0))
    local bareHeight = math.max(24, math.ceil(-y) + ROW_GAP)
    y = Hint(mod, env, row, y or 0)
    row.height = math.max(24, math.ceil(-y) + ROW_GAP)
    if row.tag then row.fullHeight, row.bareHeight = row.height, bareHeight end
    frame:SetHeight(row.height)
    Decorate(mod, row)
    -- A search hit or exact link reveals the row (the search host sets Prepare).
    local function Prepare(_, target) return mod.rows.Prepare == nil or mod.rows.Prepare(row, target) end
    for _, widget in ipairs(row.widgets) do
        widget._msufSuiteEditorRow = row
        widget._msufSuiteNameplateRow = mod.id == "nameplates" and row or nil
        HM.SetSearchTargetPrepare(widget, Prepare)
    end
    mod.rows.Refresh(row)
    return row
end

-- The host owns the current skin and the link. Keep its long explanation in the
-- button's tooltip. The registry hint is the fallback on a host without this row.
local STATUS_WIDE, STATUS_LINE = 440, 24
function EditorRows.IconSkinStatus(env, row, id)
    local top, width = -T.spacing.xs, env.controlWidth
    local height, open, value, hint = P.Suite.HostBridge.IconSkinStatusRow(M, env.ctx, row.frame, T.indent, top, width,
        P.IconSkinKey(id))
    if hint then
        row.hasSkinStatus = true
        hint:Hide()
        M.AddTooltip(open, function() return value:GetText() end, function() return hint:GetText() end, { hook = true })
        value:SetWordWrap(false)
        value:SetHeight(STATUS_LINE)
        height = math.max(STATUS_LINE, open:GetHeight() + 2)
        if width < STATUS_WIDE then
            value:SetWidth(width)
            open:ClearAllPoints()
            open:SetPoint("TOPLEFT", value, "BOTTOMLEFT", 0, -T.spacing.sm)
            open:SetWidth(math.min(width, open:GetWidth()))
            height = STATUS_LINE + T.spacing.sm + open:GetHeight()
        end
    end
    return top - height
end

-- A common scope is shown once. Adjust live row heights only by the change in link space.
function EditorRows.PlaceGroup(owner, body, rows, width, y)
    local common, maximum, counts
    for _, row in ipairs(rows) do
        if not row.tag then common = nil break end
        counts = counts or {}
        local count = (counts[row.tag] or 0) + 1
        counts[row.tag] = count
        if count > (maximum or 0) then common, maximum = row.tag, count end
    end
    if maximum == 1 then common = nil end
    if common then
        owner.scopeTag = owner.scopeTag or P.Text(body, "", 16, y, width - 32, T.colors.muted)
        local tag = owner.scopeTag
        tag:ClearAllPoints()
        tag:SetPoint("TOPLEFT", body, "TOPLEFT", 16, y)
        tag:SetWidth(math.max(32, width - 32))
        tag:SetWordWrap(true)
        P.SetTranslatedText(tag, common)
        tag:Show()
        y = y - math.ceil(tag:GetStringHeight() or 12) - 6
    elseif owner.scopeTag then
        owner.scopeTag:Hide()
    end
    for _, row in ipairs(rows) do
        local height = row.height - (row.placedLinkHeight or 0)
        if row.tag then
            row.tagLine:SetShown(row.tag ~= common)
            height = row.tag ~= common and row.fullHeight or row.bareHeight
        end
        row.placedLinkHeight, height = row.linkHeight, height + (row.linkHeight or 0)
        if height ~= row.height then row.height = height row.frame:SetHeight(height) end
        row.frame:ClearAllPoints()
        row.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
        row.top = -y
        row.frame:Show()
        y = y - row.height
    end
    return y
end

-- A short pulse on the row a search or link landed on.
function Impl.Flash(_, row)
    if not row then return end
    if T.PlayNeonFlash and row.frame and row.frame:IsVisible() then
        return T.PlayNeonFlash(row.frame, "warning", { beacon = true })
    end
    if row.flash then T.PlayAlpha(row.flash, 0.45, 0, 1.2) end
end

-- Keyboard focus on the row's control, where it takes text (a value box).
function Impl.Focus(_, row)
    if not row then return end
    local widget = row.widgets[1]
    local box = widget and (widget.editBox or widget.EditBox)
    if box and box:IsVisible() then box:SetFocus() end
end

-- A number field and the changed test without a module's rows (P.PreviewFields, the exact
-- fields under previews; also on the Quality of Life accordions, which have no editor module).
function EditorRows.NumberField(env, row, data) return Impl.NumberField(nil, env, row, data) end
local settingOwners = {}
function EditorRows.Changed(module, key)
    local owner = settingOwners[module] or { id = module, spec = {} }
    settingOwners[module] = owner
    return Impl.Changed(owner, key)
end

-- The module's rows (mod.rows).
function EditorRows.New(mod)
    local rows = P.EditorRegistry.Bind(Impl, mod)
    rows.PAGE, rows.ID, rows.RESET_SLOT = mod.page, mod.id, EditorRows.RESET_SLOT
    rows.EDITORS, rows.OVERLAY_TITLES = {}, {}
    mod.rows = rows
    return rows
end
