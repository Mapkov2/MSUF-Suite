local _, P = ...
local S, M, W, T, Tr, HM = P.S, P.M, P.W, P.T, P.Tr, P.HM

-- A profile notification starts a new color history epoch.
function P.ColorHistoryEpoch() return P.Suite.Registry.profiles end

-- Skinning search reads declarations without running callbacks or building widgets.
function P.SkinSearchRow(ctx, row, section, title, help)
    if ctx.searchCheckpoint then ctx.searchCheckpoint() end
    local keywords = { "suite", "skinning", "skin", row.searchLabel or row.label, title }
    for _, value in ipairs(type(row.values) == "table" and row.values or {}) do
        keywords[#keywords + 1] = value.text
    end
    ctx.searchRows[#ctx.searchRows + 1] = {
        pageKey = row.pageKey or "suite_skin", suiteModuleId = row.suiteModuleId or "skin", label = row.label,
        kind = row.kind, section = title, keywords = keywords, help = help,
        searchSourceLabel = (row.kind == "color" or not row.settingKey) and row.searchLabel or nil,
        settingKey = row.kind ~= "color" and row.settingKey or nil,
        controlId = row.kind ~= "color" and row.controlId or nil,
        sectionId = section or row.sectionId,
        anchorText = row.kind == "color" and title or nil,
        suiteAlways = row.suiteAlways,
    }
end

function P.SkinSearchButton(ctx, parent, label, x, y, width, onClick, enabled, meta, options)
    if not ctx.searchRows then return P.Button(ctx, parent, label, x, y, width, onClick, enabled, meta, options) end
    local row = { label = Tr(label), searchLabel = label, kind = "button",
        controlId = meta and meta.controlId, sectionId = meta and meta.sectionId, suiteAlways = meta and meta.suiteAlways }
    P.SkinSearchRow(ctx, row)
end

-- The tab panels and their selector inside a skin tab accordion.
local function SkinTabs(ctx, builder, body, specs, state)
    local width = math.max(240, (HM.GetSectionWidth(body) or builder.width or 720) - 32)
    local panels, heights, values = {}, {}, {}
    local selectTab
    for _, spec in ipairs(specs) do
        local panel = CreateFrame("Frame", nil, body)
        panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -59)
        panel:SetSize(width + 32, 100)
        local hint = P.Description(panel, spec.help, 16, -18, width, spec.title)
        local y = -18 - math.max(14, math.ceil(hint:GetStringHeight() or 14)) - 12
        local grid = W.SettingsRows(ctx, panel, {
            x = 16, y = y, width = width, columns = width >= 520 and 2 or 1, rows = spec.rows,
        })
        local tab = spec.id
        local function Prepare() if selectTab then selectTab(tab) end end
        for _, row in ipairs(spec.rows) do
            local widget = grid.controls[row.id]
            if widget then HM.SetSearchTargetPrepare(widget, Prepare) end
        end
        y = grid.bottomY
        if spec.extra then y = spec.extra(panel, y, width, Prepare) or y end
        heights[tab] = -y + 14
        panel:SetHeight(heights[tab])
        panels[tab] = panel
        values[#values + 1] = { value = tab, text = Tr(spec.label) }
    end
    local tabs, refresh, _, choose = W.SegmentTabs(ctx, body, {
        label = "", compact = true, values = values, width = width, frames = panels, defaultTab = specs[1].id,
        get = function() return state.tab end,
        set = function(tab) state.tab = tab end,
        afterRefresh = function(tab) P.FinishBody(builder, body, -59 - heights[tab]) end,
        x = 16, y = -12,
    })
    P.HideControlTitle(tabs)
    selectTab = choose
    refresh()
end

-- Skin tabs share one lazy accordion. Cold search uses its declarations and exact targets reveal the corresponding panel.
function P.SkinTabbedSection(ctx, builder, sectionId, title, specs, state)
    if ctx.searchRows then
        P.SkinSearchRow(ctx, { kind = "section", label = title }, sectionId, title)
        for _, spec in ipairs(specs) do
            for _, row in ipairs(spec.rows) do
                P.SkinSearchRow(ctx, row, sectionId, Tr(spec.title), Tr(spec.help))
            end
            if spec.extra then spec.extra(nil, 0, 720) end
        end
        return
    end
    local allRows = {}
    for _, spec in ipairs(specs) do
        for _, row in ipairs(spec.rows) do allRows[#allRows + 1] = row end
    end
    local body = P.LazySection(builder, sectionId, title, true, {
        content = function(section) SkinTabs(ctx, builder, section, specs, state) end,
    })
    return body, allRows
end

-- Settings store colors as six hex digits (MSUF_Suite/Core/Platform.lua).
P.RGB = P.Suite.RGB

local function Byte(value)
    return math.floor(math.max(0, math.min(1, tonumber(value) or 0)) * 255 + 0.5)
end

local function Hex(r, g, b)
    return string.format("%02x%02x%02x", Byte(r), Byte(g), Byte(b))
end

local function RuleRGB(rule, value)
    if value == "" and rule.inheritColor then
        if rule.resolveColor then return rule.resolveColor() end
        return S.CharacterHeader.PickerColor(rule.inheritColor)
    end
    return P.RGB(value)
end

local function RuleHex(rule, r, g, b)
    local value = Hex(r, g, b)
    if rule.inheritColor and value == Hex(RuleRGB(rule, "")) then return "" end
    return value
end

-- rule.choiceOrder orders stored choices for display without renumbering saved values.
local function ChoiceValues(rule)
    if not rule._suiteMenuValues then
        local values, order = {}, rule.choiceOrder
        for i = 1, #rule.choices do
            local value = order and order[i] or i
            local label, prefix = Tr(rule.choices[value]), rule.choicePrefix and rule.choicePrefix[value]
            values[i] = { value = value, text = prefix and prefix .. label or label, icon = rule.choiceIcons and rule.choiceIcons[value] }
        end
        rule._suiteMenuValues = values
    end
    return rule._suiteMenuValues
end

-- Pages may mark single choices unavailable on this client.
local function GatedChoiceValues(base, gate)
    local values = {}
    return function()
        for i = 1, #base do
            values[i] = values[i] or { value = base[i].value }
            local enabled, caption = gate(base[i].value)
            values[i].disabled, values[i].text = not enabled, caption or base[i].text
        end
        return values
    end
end

local function DecimalFormat(value)
    if value ~= math.floor(value) then return string.format("%.2f", value) end
    return tostring(value)
end

-- Catalog summary keys are ordered by importance. Skinning supplies its own order through P.RegisterSummary.
local SUMMARY_KEYS = {}
function P.RegisterSummary(id, keys) SUMMARY_KEYS[id] = keys end

local function SummaryRanks(keys)
    local ranks, rank = {}, 0
    for key in keys:gmatch("%S+") do
        rank = rank + 1
        ranks[key] = rank
    end
    return ranks
end

function P.SummaryPriority(id, key)
    local ranks = SUMMARY_KEYS[id] or P.catalog[id] and P.catalog[id].summary
    if type(ranks) == "string" then
        ranks = SummaryRanks(ranks)
        SUMMARY_KEYS[id] = ranks
    end
    return ranks and ranks[(key or ""):gsub("^bar%d+", "bar"):gsub("^w%d+", "w")]
end

local function PopulateColorRow(row, id, rule, Key)
    row.kind = "color"
    row.get = function() return RuleRGB(rule, (P.LinkedText or P).Get(id, Key())) end
    row.set = function(r, g, b) return (P.FontEditing or P).Set(id, Key(), RuleHex(rule, r, g, b)) end
    row.isModified = function() return P.Get(id, Key()) ~= P.LookValue(id, Key()) end
    row.resetDefault = function() P.ResetRules(id, nil, nil, { Key() }) end
end

-- One Auto stop followed by manual layers 1-30. Older profiles also store
-- a numeric 0, so keep that value intact until the user actually moves away.
function P.FormatLayer(value)
    return (tonumber(value) or 0) <= 0 and Tr("Auto") or tostring(value)
end

local function LayerSlider(row, id, rule, Key)
    row.min, row.default, row.format = 0, math.max(0, rule.default), P.FormatLayer
    if id == "cooldownManager" and (rule.suffix == "cdLayer" or rule.suffix == "stackLayer") then
        row.stepBase = function()
            local barKey = Key():gsub("_[^_]+$", "_layer")
            return math.max(0, P.Get(id, barKey) or 0)
        end
    elseif id == "damageMeter" and not rule.key:match("^w%d+Layer$") then
        row.stepBase = function() return P.DamageMeterPreviewGeometry.AutoLayer(Key(), S.Config(id)) end
    end
    row.get = function() return math.max(0, P.Get(id, Key()) or rule.default) end
    row.set = function(value)
        local key = Key()
        local layer = tonumber(value)
        if not layer or layer < 0 or layer > 30 or layer ~= math.floor(layer) then return end
        if layer == 0 then
            if (P.Get(id, key) or rule.default) <= 0 then return end
            layer = rule.min
        end
        P.Set(id, key, layer)
    end
end

-- One W.SettingsRows row for a catalog rule. `keyFn` maps the template key to the live key when shared controls edit the selected bar or window.
function P.RuleRow(pageKey, id, rule, keyFn, sectionId)
    if rule.color and rule.pickerEnabled then return P.RuleColorTarget(id, rule, keyFn, rule.pickerEnabled) end
    if rule.color and pageKey ~= "colors" and not (rule.inlineColorPage and pageKey == rule.inlineColorPage) then return nil end
    local function Key() return keyFn and keyFn(rule.key) or rule.key end
    local row = P.Meta(pageKey, id, rule.key, "setting", sectionId)
    row.id, row.label = rule.key, Tr(rule.label)
    if keyFn and P.OutlineFocus(id, rule.key) then
        row.outlineFocus = function() return P.OutlineFocus(id, Key()) end
    end
    row.summary = not rule.font and not rule.texture and not rule.border and not rule.color and P.SummaryPriority(id, rule.key)
    row.summaryEnabled = function() return P.RuleEnabled(id, rule, keyFn) end
    if rule.color then
        PopulateColorRow(row, id, rule, Key)
    elseif rule.font or rule.texture or rule.border then
        row.kind, row.previewModule, row.previewKey = "dropdown", id, Key
        local list = P.MediaList(rule)
        row.values = function()
            local selected = (P.LinkedText or P).Get(id, Key())
            local values = list(selected == "__BLIZZARD_CHAT_FONT__" and "" or selected, rule.defaultLabel)
            if rule.font and id == "chat" then
                values[#values + 1] = { value = "__BLIZZARD_CHAT_FONT__", text = Tr("Blizzard chat font") }
            end
            return values
        end
        row.get = function() return P.Get(id, Key()) end
        row.set = function(value) P.Set(id, Key(), value or "") end
    elseif rule.soundPicker then -- CooldownManagerSounds.lua
        P.SoundPickerRow(row, id, Key)
    elseif rule.choices then
        row.kind, row.values, row.previewModule, row.previewKey = "dropdown", ChoiceValues(rule), id, Key
        local gate = P.ChoiceGates[id] and P.ChoiceGates[id][rule.key]
        if gate then row.values, row.dynamicChoices = GatedChoiceValues(row.values, gate), true end
        local boolean = type(rule.default) == "boolean"
        row.get = function()
            local value = P.Get(id, Key())
            return boolean and (value == true and 2 or 1) or value
        end
        row.set = function(value)
            local choice = tonumber(value) or rule.default
            if boolean then
                if choice == 1 or choice == 2 then P.Set(id, Key(), choice == 2) end
            elseif not gate or gate(choice) then P.Set(id, Key(), choice) end
        end
    elseif type(rule.default) == "boolean" then
        row.kind = "toggle"
        row.get = function() return P.Get(id, Key()) == true end
        row.set = rule.costly and P.Costly.Setter(id, rule, Key) or function(value) P.Set(id, Key(), value == true) end
    elseif type(rule.default) == "number" then
        P.NumericRuleRow(row, id, rule, Key, DecimalFormat)
        if rule.max == 30 and (rule.key == "layer" or rule.key:match("Layer$") or rule.key:match("_layer$")) then
            LayerSlider(row, id, rule, Key)
        end
    else
        return nil
    end
    return P.FontEditing and P.FontEditing.Bind(row, id, rule, keyFn, pageKey == "opt_fonts") or row
end

function P.PaintSettingState(label, data)
    local value = data.get()
    local color = data.stateColor and data.stateColor() or value and value ~= data.offStep and T.colors.text or T.colors.muted
    label:SetTextColor(color[1], color[2], color[3], 1)
end
function P.GateControls(ctx, id, entries, keyFn, editWhileOff)
    local prepare = P.SearchPreparers[id]
    if prepare then
        for _, entry in ipairs(entries) do
            if entry.widget then
                local rule = entry.rule
                HM.SetSearchTargetPrepare(entry.widget, function() prepare(rule) end)
            end
        end
    end
    if W.SetControlDisabledReason then
        for _, entry in ipairs(entries) do
            if entry.widget then
                local rule = entry.rule
                W.SetControlDisabledReason(entry.widget, function()
                    return select(2, P.RuleEnabled(id, rule, keyFn, true, editWhileOff))
                end)
            end
        end
    end
    M.TrackRefresh(ctx, function()
        for i = 1, #entries do
            local entry = entries[i]
            if entry.widget then
                local enabled = P.RuleEnabled(id, entry.rule, keyFn, false, editWhileOff)
                W.SetControlEnabled(entry.widget, enabled)
                if enabled and entry.stateLabel then P.PaintSettingState(entry.stateLabel, entry.stateRow) end
            end
        end
    end)
end

-- The W.SettingsRows rows of a rule list, the rules behind them and the text rules shown as inputs. A lazy section's header reuses them for its summary.
function P.RuleRows(pageKey, id, rules, keyFn, sectionId)
    local rows, pending, strings = {}, {}, {}
    for _, rule in ipairs(rules) do
        -- Color rows are inline on Colors and in sections that opt in.
        if not rule.hidden and (pageKey == "colors" or not rule.color or rule.inlineColorPage and pageKey == rule.inlineColorPage) then
            local row = P.RuleRow(pageKey, id, rule, keyFn, sectionId)
            if row then
                rows[#rows + 1] = row
                pending[#pending + 1] = rule
            elseif type(rule.default) == "string" then
                strings[#strings + 1] = rule
            end
        end
    end
    return { rows = rows, pending = pending, strings = strings }
end

-- Examples occupy only an empty, unfocused Suite menu field. They never enter its value or its undo history.
function P.SetTextPlaceholder(box, example)
    if not example then return end
    local hint = T.Font(box, "GameFontHighlightSmall", "", T.colors.muted)
    P.SetTranslatedText(hint, Tr(example))
    hint:SetPoint("LEFT", box, "LEFT", 6, 0)
    hint:SetPoint("RIGHT", box, "RIGHT", -6, 0)
    hint:SetJustifyH("LEFT")
    hint:SetWordWrap(false)
    local function Refresh() hint:SetShown((box:GetText() or "") == "" and not box:HasFocus()) end
    box:HookScript("OnTextChanged", Refresh)
    box:HookScript("OnEditFocusGained", Refresh)
    box:HookScript("OnEditFocusLost", Refresh)
    Refresh()
end

-- Adds a rule grid (two columns) plus full-width text inputs to `parent`, starting at y. Returns the next free y and the
-- list of {rule, widget}. `built` (P.RuleRows of the same rules) skips building the rows again.
function P.RuleGrid(ctx, parent, pageKey, id, rules, y, width, keyFn, sectionId, columns, built, editWhileOff)
    built = built or P.RuleRows(pageKey, id, rules, keyFn, sectionId)
    local rows, pending, strings = built.rows, built.pending, built.strings
    local entries, grid = {}
    if #rows > 0 then
        local cols = columns or (width >= 560 and 2 or 1)
        grid = W.SettingsRows(ctx, parent, {
            x = 16, y = y, width = width, columns = cols, rows = rows,
        })
        local layoutColors = pageKey == "colors" and P.LayoutColorRows
        if layoutColors then grid.bottomY = layoutColors(parent, grid.controls, rows, y, width, cols, ctx) end
        for index, rule in ipairs(pending) do
            local widget = grid.controls[rule.key]
            local data = rows[index]
            if widget and T.nameShorteningIcon and (id == "damageMeter" and rule.key == "nameMaxChars"
                or id == "nameplates" and (rule.key:match("[Nn]ameFormattingEnabled$") or rule.key:match("NameFormat$"))) then
                local caption = data.kind == "toggle" and HM.GetControlLabel(widget) or HM.GetControlTitle(widget)
                if caption then P.SetTranslatedText(caption, T.nameShorteningIcon .. data.label) end
            end
            if data.offStep then P.MergedRows.FormatOffStep(widget, data.offStep) end
            if data.kind == "color" and widget then P.BindSwatchState(widget, id, rule, keyFn) end
            local stateful = data.stateColor or (data.kind == "toggle" or data.offStep) and pageKey:match("^suite_")
                and pageKey ~= "suite_cooldownManager" and pageKey ~= "suite_buffReminders"
            entries[#entries + 1] = { rule = rule, widget = widget, row = id == "nameplates" and data or nil,
                stateLabel = stateful and widget and (HM.GetControlLabel(widget) or HM.GetControlTitle(widget)), stateRow = stateful and data }
            if rule.tooltip and widget then M.AddTooltip(widget, Tr(rule.label), Tr(rule.tooltip), { hook = true }) end
            if rule.soundPicker and widget then P.BindSoundPicker(widget, id, rule, keyFn and keyFn(rule.key) or rule.key) end
        end
        y = grid.bottomY
    end
    for _, rule in ipairs(strings) do
        local function Key() return keyFn and keyFn(rule.key) or rule.key end
        local input = M.BindTextInputAt(ctx, parent, Tr(rule.label), 16, y, width,
            function() return P.Get(id, Key()) end, function(value) P.Set(id, Key(), value or "") end, true,
            not built.anonymousStrings and P.Meta(pageKey, id, rule.key, "setting", sectionId) or nil)
        P.StyleMenuControl(input)
        input:SetHeight(T.controlHeights.input)
        P.SetTextPlaceholder(input, rule.placeholder)
        -- The setters count bytes (Suite.lua ValidText): a CJK or Cyrillic
        -- text the box takes is one they take. The limit counts the
        -- terminating zero byte too.
        if input.SetMaxBytes and rule.maxLength then input:SetMaxBytes(rule.maxLength + 1) end
        entries[#entries + 1] = { rule = rule, widget = input }
        y = y - 58
    end
    P.GateControls(ctx, id, entries, keyFn, editWhileOff)
    P.AttachRowsSummary(ctx, parent, rows)
    return y, entries, grid
end

-- A collapsed section still answers what it currently does. Read the same declared getters as its controls, including
-- the selected bar/window scope.
function P.AttachRowsSummary(ctx, body, rows)
    if not W.SetCollapsibleSummary or not HM.GetSectionEntry(body)
        or body._msufSuiteSummary or body._msufSuiteSkipSummary then return end
    -- A header switch can reserve its space before its lazy body has any rows.
    if not rows then
        W.SetCollapsibleSummary(body, "")
        return
    end
    local selected = {}
    for _, row in ipairs(rows) do
        if type(row.summary) == "number" and row.get then selected[#selected + 1] = row end
    end
    if #selected == 0 then return end
    table.sort(selected, function(a, b) return a.summary < b.summary end)
    body._msufSuiteSummary = true
    W.SetCollapsibleSummary(body, "")
    local previous
    M.TrackRefresh(ctx, function()
        local parts = {}
        for _, row in ipairs(selected) do
            if #parts == 2 then break end
            if not row.summaryEnabled or row.summaryEnabled() then
                local value = row.get()
                local shown = row.format and row.format(value) or tostring(value or "")
                if row.kind == "dropdown" then
                    local values = type(row.values) == "function" and row.values() or row.values
                    for _, item in ipairs(values or {}) do
                        if item.value == value then
                            shown = Tr(item.text)
                            break
                        end
                    end
                elseif row.kind == "toggle" then shown = Tr(value and "On" or "Off")
                elseif not row.format and type(value) == "number" then shown = DecimalFormat(value) end
                parts[#parts + 1] = Tr("%s: %s"):format(Tr(row.summaryLabel or row.label or ""), tostring(shown or ""))
            end
        end
        local text = table.concat(parts, " - ")
        if previous ~= text then
            W.SetCollapsibleSummary(body, text, parts[1], parts[2])
            previous = text
        end
    end)
end

function P.RuleColorTarget(id, rule, keyFn, isRelevant, getValue, activate)
    local key = keyFn and keyFn(rule.key) or rule.key
    local config, profile, epoch = S.Config(id), P.Suite.DB, P.ColorHistoryEpoch()
    local barIds = config.barIds
    local function Current()
        return epoch == P.ColorHistoryEpoch() and profile == P.Suite.DB and config == S.Config(id)
            and barIds == config.barIds and (not keyFn or keyFn(rule.key) == key)
    end
    local enableKey = activate and rule.enableKey
    local target = {
        label = Tr(rule.label),
        sourceSettingKey = "msufsuite." .. id .. "." .. rule.key,
        settingKey = "msufsuite." .. id .. "." .. key,
        isEnabled = isRelevant and function() return isRelevant(rule) end or nil,
        get = function()
            if Current() then return RuleRGB(rule, getValue and getValue(key) or (P.LinkedText or P).Get(id, key)) end
            return RuleRGB(rule, config[key])
        end,
        set = function(r, g, b)
            if isRelevant and not isRelevant(rule) then return false end
            if not Current() then return false end
            local value = RuleHex(rule, r, g, b)
            if enableKey then return P.SetMany(id, { [key] = value, [enableKey] = true }) end
            return (P.FontEditing or P).Set(id, key, value)
        end,
    }
    P.BindColorState(target, id, key, enableKey, Current)
    return target
end

function P.OpenRuleColors(anchor, title, id, rules, isRelevant, extraTargets, activate)
    if not W.OpenContextColors then return end
    local targets = extraTargets and extraTargets() or {}
    for _, rule in ipairs(rules) do
        if rule.color and not rule.hidden then
            targets[#targets + 1] = P.RuleColorTarget(id, rule, nil, isRelevant, nil, activate)
        end
    end
    local open = W.OpenContextColors
    for _, target in ipairs(targets) do if target.openPicker then open = target.openPicker break end end
    return open(anchor, { title = Tr(title), maxTargets = #targets }, targets)
end

-- Suite accordions use this shortcut as their sole color entry point.
function P.AttachRuleColors(body, title, id, rules, keyFn, isRelevant, extraTargets, extraCount, getValue)
    if not (body and W.AttachContextColorShortcut) then return end
    local colors = {}
    for _, rule in ipairs(rules or {}) do
        if rule.color and not rule.hidden then colors[#colors + 1] = rule end
    end
    if #colors == 0 and not extraTargets then return end
    local shortcut = W.AttachContextColorShortcut(body, {
        title = Tr(title),
        maxTargets = #colors + (extraCount or 0),
        getTargets = function()
            local targets = extraTargets and extraTargets() or {}
            for _, rule in ipairs(colors) do
                targets[#targets + 1] = P.RuleColorTarget(id, rule, keyFn, isRelevant, getValue)
            end
            return targets
        end,
    })
    -- Later bound swatches must not replace this complete, curated list.
    if shortcut then
        HM.ReleaseColorShortcut(shortcut)
        local bridge = P.Suite.HostBridge
        for _, rule in ipairs(colors) do
            local function Key() return keyFn and keyFn(rule.key) or rule.key end
            local setting = "msufsuite." .. id .. "." .. Key()
            local focus = P.OutlineFocus(id, Key())
                and function() return P.OutlineFocus(id, Key()) end
            if bridge.ConsiderOutlineColorShortcut(shortcut, setting, rule.label, function()
                return P.RuleColorTarget(id, rule, keyFn, isRelevant, getValue)
            end, focus) then break end
        end
    end
    return shortcut
end

-- Lazy hosts build content on first open (header, summary and actions also serve a closed section); eager hosts run
-- head, content, shell and finish at once.
function P.LazySection(b, sectionId, title, open, spec)
    if spec.eager or not b.LazyCollapsibleSection then
        local body = b:CollapsibleSection(sectionId, title, 120, open)
        if spec.head then spec.head(body) end
        local y = spec.content(body)
        if spec.shell then spec.shell(body) end
        if spec.finish then spec.finish(body, y) end
        return body
    end
    return b:LazyCollapsibleSection(sectionId, title, 120, open, function(body)
        local y = spec.content(body)
        if spec.finish then spec.finish(body, y) end
    end, { deferWhileHidden = spec.deferWhileHidden, deferOpen = spec.deferOpen, shell = function(body)
        -- In build order: the summary before "..." keeps its header place.
        if spec.head then spec.head(body) end
        if spec.summary then spec.summary(body) end
        if spec.shell then spec.shell(body) end
    end })
end

-- Build a lazy section before a resolver selects its controls. Older hosts build eagerly.
function P.EnsureSectionContent(body)
    if body and W.EnsureSectionContent and not P.Combat() then W.EnsureSectionContent(body) end
end

-- Action Bars and HUD route sections through tab panels. A hidden panel builds its open section on first show.
function P.TabLazySection(builder, routed)
    local lazy = builder.LazyCollapsibleSection
    if not lazy then return nil end
    return function(self, sectionId, title, height, open, build, opts)
        local merged = { deferWhileHidden = routed(sectionId) }
        for key, value in pairs(opts or {}) do
            if merged[key] == nil then merged[key] = value end
        end
        return lazy(self, sectionId, title, height, open, build, merged)
    end
end

-- Collapsible catalog rules, with lazy content and optional header controls.
function P.RuleSection(ctx, b, pageKey, id, sectionId, title, rules, opts)
    opts = opts or {}
    local built, entries = P.RuleRows(pageKey, id, rules, opts.keyFn, sectionId), nil
    if opts.layoutRows then opts.layoutRows(built.rows) end
    local function Content(body)
        local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
        local y = -18
        if opts.grid then
            y, entries = opts.grid(body, y, width)
        else
            y, entries = P.RuleGrid(ctx, body, pageKey, id, rules, y, width, opts.keyFn, sectionId, opts.columns, built,
                opts.editWhileOff)
        end
        if opts.extra then y = opts.extra(body, y, width) or y end
        if not opts.grid then P.AttachRuleColors(body, title, id, opts.colors or rules, opts.keyFn) end
        return y
    end
    local body = P.LazySection(b, sectionId, title, opts.open, {
        content = Content,
        head = opts.head,
        shell = function(section)
            P.AttachSectionReset(ctx, section, title, function()
                return P.ResetRules(id, opts.resetRules or rules, opts.keyFn, opts.resetKeys)
            end, opts.copy)
            local entry = HM.GetSectionEntry(section)
            if entry and opts.onEnsureVisible then HM.SetSectionEnsureVisible(entry, opts.onEnsureVisible) end
        end,
        summary = function(section) P.AttachRowsSummary(ctx, section, built.rows) end,
        finish = function(section, y)
            P.FinishBody(b, section, y)
            if opts.onBuilt then opts.onBuilt(section, entries) end
        end,
    })
    return body, entries
end

-- Resetting a look puts back its whole preset; any other setting gets the value its current look (its plate type's) gives.
-- A Data Bars style without own colors shows its look's already: its stored colors stay.
local function ApplyLookPresets(id, values)
    local look, whole, rules = P.catalog[id].look, {}, P.catalog[id].rules
    if not look then return end
    for key in pairs(values) do
        local K = id == "dataTexts" and P.DataTextColorKeys(key)
        local lookKey = K and K("look") or P.LookKeyOf(look, key)
        local choice = lookKey and values[lookKey]
        if choice ~= nil then whole[lookKey] = look.presets and look.presets[choice]
        elseif K and values[K("customColors")] == nil and not P.Get(id, K("customColors")) then values[key] = nil
        else values[key] = P.LookValue(id, key, values) end
    end
    for lookKey, preset in pairs(whole) do
        for key, value in pairs(preset) do
            if P.LookKeyOf(look, key) == lookKey then values[key] = value end
        end
    end
    local keepClass
    -- A plate reset follows the shared bars. Only an explicit tile pick opts into its own skin.
    for key in pairs(values) do
        if id == "nameplates" and (key:match("BarsOverride$") or key:match("BarsOverrideSaved$") or key:match("HighlightAggroOverride$")) then
            values[key] = rules[key].default
        elseif rules.classStyle and rules[key].color then keepClass = true end
    end
    if keepClass and P.Get(id, "classStyle") then values.classStyle = true end
end

-- Collect default/look-aware values for a catalog rule list without writing yet.
function P.CollectResetValues(id, rules, keyFn, extraKeys, adjust)
    local values = {}
    for _, rule in ipairs(rules or {}) do
        local key = rule.key
        if keyFn then key = keyFn(key) end
        local live = key and P.catalog[id].rules[key]
        if live then values[key] = live.default end
    end
    for _, key in ipairs(extraKeys or {}) do
        local live = P.catalog[id].rules[key]
        if live then values[key] = live.default end
    end
    ApplyLookPresets(id, values)
    if adjust then adjust(values) end
    return values
end

-- An accordion reset resolves its catalog keys at click time and can include dependent values.
function P.ResetRules(id, rules, keyFn, extraKeys, adjust)
    if P.Combat() then return false end
    local values = P.CollectResetValues(id, rules, keyFn, extraKeys, adjust)
    if not next(values) then return false end
    local ok = P.WithHistory("Reset section", "suite:" .. id .. ".section-reset", function()
        return S.ResetKeys(id, values)
    end)
    if ok then P.Refresh() end
    return ok
end

function P.ModuleControls(id)
    local spec = P.catalog[id]
    return spec.getControls and spec.getControls(S.Config(id)) or spec.controls
end

function P.ResetPrefix(id, prefix)
    local rules = {}
    for _, rule in ipairs(P.ModuleControls(id)) do
        if rule.key:sub(1, #prefix) == prefix
            and not rule.key:sub(#prefix + 1, #prefix + 1):match("%d") then
            rules[#rules + 1] = rule
        end
    end
    return P.ResetRules(id, rules)
end

-- Catalog rules of one section, in declaration order.
function P.SectionRules(id, section, filter, checkpoint)
    local out = {}
    for _, rule in ipairs(P.ModuleControls(id)) do
        if checkpoint then checkpoint() end
        if rule.section == section and rule.key ~= "enabled" and not rule.previewOnly
            and (not filter or filter(rule)) then
            out[#out + 1] = rule
        end
    end
    return out
end

-- A fresh keyword list invalidates older hosts' cached workspace resolvers.
function P.RegisterWorkspaceSearch(widget, identity, rule, kind, reveal, label)
    if not M.RegisterControlMetadata then return end
    local meta, original = {}, HM.GetControlSearchMeta(widget) or {}
    for key, value in pairs(original) do meta[key] = value end
    for key, value in pairs(identity) do meta[key] = value end
    meta.searchPrepareKind, meta.searchPrepareValue = kind, rule.key
    meta.prepareExactSearchTarget = reveal
    meta.keywords = { rule.label }
    for _, word in ipairs(original.keywords or {}) do meta.keywords[#meta.keywords + 1] = word end
    M.RegisterControlMetadata(widget, meta, label or rule.label)
end

-- The module card's switch, in its header: a closed card shows it.
local function ModuleSwitch(ctx, body, pageKey, id, sectionId, opts)
    local toggle = P.BindSectionSwitch(ctx, body, {
        label = Tr("Enable"), displayLabel = Tr("Enable"),
        get = function() return P.Get(id, "enabled") == true end,
        set = opts.setEnabled or function(value) P.Set(id, "enabled", value == true) end,
        meta = P.Meta(pageKey, id, "enabled", "setting", sectionId),
    })
    if opts.prepareControl then opts.prepareControl(body, toggle, "enabled", "setting", "Enable") end
    return toggle
end

-- Off in the Suite: "<Module> is off. Turn on <Module> ›" on its card; the link (built when first needed) turns it on.
local function OffLink(card, id, opts)
    if card.statusLink then return card.statusLink end
    local link = CreateFrame("Button", nil, card.status:GetParent())
    link:SetAllPoints(card.status)
    HM.SkipHistoryCheckpoint(link)
    link:SetScript("OnClick", function()
        if P.Combat() then return end
        if opts.setEnabled then opts.setEnabled(true) else P.Set(id, "enabled", true) end
    end)
    card.statusLink = link
    return link
end

local function RefreshModuleStatus(card, id, available, opts)
    local status, colors = card.status, T.colors
    local off = available and not P.feedback[id] and not P.Get(id, "enabled")
    local title = Tr(P.catalog[id].title)
    P.SetTranslatedText(status, off and Tr("%s is off."):format(title) .. " " .. P.StatusLine("turnOn", title) or P.StatusText(id))
    if off or card.statusLink then OffLink(card, id, opts):SetShown(off) end
    local inactive = not P.feedback[id] and not available
    local c = off and (colors.accent or colors.text) or inactive and (colors.disabled or colors.dim or colors.muted) or colors.text
    if c and c[1] and T.StyleFontString then T.StyleFontString(status, c, nil, "card") end
    if inactive then
        local gray = c and c[1] and (c[1] * 0.2126 + c[2] * 0.7152 + c[3] * 0.0722) or 0.635
        status:SetTextColor(gray, gray, gray, c and c[4] or 1)
    elseif c and c[1] then
        status:SetTextColor(c[1], c[2], c[3], c[4] or 1)
    end
end

-- Descriptions go in the installer's tooltip and search text.
local function ModuleBody(ctx, b, body, pageKey, id, actions, opts, card)
    local sectionId = pageKey .. "_" .. id .. "_module"
    local title = opts.title or "Basics"
    local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
    card.status = P.Text(body, "", 16, -18, width, T.colors.text)
    local y = -42
    local columns = width >= 560 and 3 or 2
    local buttonWidth = math.floor((width - (columns - 1) * 12) / columns)
    for i, action in ipairs(actions or {}) do
        local column = (i - 1) % columns
        if column == 0 and i > 1 then y = y - 34 end
        local button = P.Button(ctx, body, action[1], 16 + column * (buttonWidth + 12), y, buttonWidth, action[2],
            action[3] or function() return P.Available(id) and P.Get(id, "enabled") end,
            P.Meta(pageKey, id, "action." .. (action.key or i), "action", sectionId))
        if opts.prepareControl then opts.prepareControl(body, button, "action." .. (action.key or i), "action", action[1]) end
    end
    if actions and #actions > 0 then y = y - 38 end
    if opts.rules then
        y = P.RuleGrid(ctx, body, pageKey, id, opts.rules, y, width, nil, sectionId, nil, card.built)
        P.AttachRuleColors(body, title, id, opts.rules)
    end
    -- Built after the header (lazy host): its refresher ran without the line.
    if card.header then RefreshModuleStatus(card, id, P.Available(id), opts) end
    return y
end

-- Only an available module can start. Its switch stays editable.
local function ModuleHeader(ctx, body, id, opts, card)
    local title = opts.title or "Basics"
    card.header = true
    M.TrackRefresh(ctx, function()
        local ok, why = P.Available(id)
        W.SetControlEnabled(card.toggle, not P.Combat())
        if card.status then RefreshModuleStatus(card, id, ok, opts) end
        local entry = HM.GetSectionEntry(body)
        if entry and entry.label then
            local suffix = not ok and (" - " .. P.Suite.StatusText(why or "Unavailable on this client", Tr)) or ""
            P.SetTranslatedText(entry.label, Tr(title) .. suffix)
        end
    end)
    P.AttachSectionReset(ctx, body, title, opts.reset or function()
        return P.ResetRules(id, opts.rules or {}, nil, { "enabled" })
    end)
end

-- Module card with switch and actions. Its body builds lazily unless the page sets opts.eager.
function P.ModuleCard(ctx, b, pageKey, id, actions, opts)
    opts = opts or {}
    local sectionId = pageKey .. "_" .. id .. "_module"
    if actions and P.MoveToolbar() then
        actions = P.PageMoveActions(ctx.wrapper, pageKey, id, sectionId, actions)
    end
    local card = { built = opts.rules and P.RuleRows(pageKey, id, opts.rules, nil, sectionId) }
    return P.LazySection(b, sectionId, Tr(opts.title or "Basics"), opts.open ~= false, {
        eager = opts.eager,
        deferOpen = opts.deferOpen,
        head = function(body) card.toggle = ModuleSwitch(ctx, body, pageKey, id, sectionId, opts) end,
        content = opts.content or function(body) return ModuleBody(ctx, b, body, pageKey, id, actions, opts, card) end,
        shell = function(body) ModuleHeader(ctx, body, id, opts, card) end,
        summary = card.built and function(body) P.AttachRowsSummary(ctx, body, card.built.rows) end or nil,
        finish = function(body, y)
            local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
            if opts.buildBody then y = opts.buildBody(body, y, width) end
            P.FinishBody(b, body, y)
            for _, section in ipairs(opts.colorSections or {}) do
                P.AttachRuleColors(body, section.title, id, section.rules)
            end
        end,
    })
end
