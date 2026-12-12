local _, P = ...
-- The inspector of an editor (WIDTH, NARROW_WIDTH or 360 in narrow windows; EditorShell.Columns
-- places the column): the selected part,
-- or the global part when nothing is selected.
--   Header: breadcrumb ("Enemy › Castbar", the parts' names on the scope:
--   registry.Label), no switch (the parts list's switch is the part's one),
--   "Applies to: …" (spec.appliesAll / appliesOne; cut short where the chips
--   begin), the shortcut chips (EditorChips: Colors, Outline, Layer, and the
--   module's action chips left of them) and the status line (only what no
--   control shows: why a part does not show, "Turn on <part> ›" or "Set in
--   <setting> ›", a link: P.StatusLine) with the part's Reset while a
--   setting the player changed differs from the Look.
--   A checklist item (registry part field checklist) has no inspector of its
--   own: its parent shows, on All settings, with the item's checkbox marked.
--   Tabs "Basics | All settings (N)", remembered per part (menu state).
--   Basics: up to eight rows without a search identity of their own
--   (BasicsView.Grid; registry flag basics, never a preview-edited key:
--   position and size live in the preview and its selection bar; `number`
--   keys as number fields), the part's child parts and "All settings ›".
--   All settings: EditorAllSettings. The status line counts and resets the
--   inspector's own settings (the selection bar owns position and size).
-- P.EditorInspector.New(mod) returns mod.inspector (P.NameplatesInspector).
-- Module hooks (mod.adapter, optional): InspectorScope(ui), CurrentPart(ui)
-- -> partKey, handle; BasicsRows[editorId](key, record, scope) ->
-- host rows for a basics setting with that editor. The reason line asks the parts list's model
-- (ui.elementPanel.model.On, which reads adapter.Blocker(ui, part) and ReasonText(reason)).
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EditorInspector = {}
P.EditorInspector = EditorInspector
-- PAD: the header's right inset. BORDER: the holders stand inside the inspector's outline; LEFT: their rows' label
-- edge, where the header starts too.
local PAD, BORDER, MAX_BASICS = T.spacing.lg, T.spacing.hairline, 8
local LEFT = BORDER + T.indent
-- A part shows "Basics | All settings" only when it has more rows than this
-- and some basics; every other part is one settings page (owner, 2026-12-01).
local SPLIT_ROWS = 12
local ResetQuestion
-- The header's lines stand on the 4 grid: crumbs at 12, chips at 36 (EditorChips TOP), the status line (its height:
-- one line of the reason, the reset button), the tabs with the gap under them, then the holders. A part without
-- tabs starts where they would.
local STATUS_TOP, STATUS_H, TABS_TOP, TABS_HEIGHT = -60, T.controlHeights.buttonMini, 88, T.controlHeights.tab + T.spacing.xs
local CLIP_TOP = TABS_TOP + TABS_HEIGHT
local Split
local EMPTY_HELP = "No basic settings for this part."
local Impl = {}

local function Kind(mod, ui)
    local hook = mod.adapter.InspectorScope
    if hook then return hook(ui) end
    return P.EditorRegistry.Scope(mod) or ui.scope or mod.registry.Scopes()[1]
end
-- The scope the inspector and the parts list's switches show.
function Impl.Kind(mod, ui) return Kind(mod, ui) end

local function GlobalPart(mod)
    return mod.registry.Part(mod.spec.global or "") or mod.registry.Parts()[1]
end

-- The selected part: the adapter's current element, a part picked without an
-- element (ui.inspectedKey), or the global part.
function Impl.Part(mod, ui)
    local hook = mod.adapter.CurrentPart
    local key, handle
    if hook then key, handle = hook(ui) end
    local part = key and mod.registry.Part(key)
    if not part and not handle and ui.inspectedKey then part = mod.registry.Part(ui.inspectedKey) end
    -- A checklist item selected in the preview (or by a search hit) shows its parent, the item's checkbox marked.
    local parent = part and part.checklistParent
    ui.checklistItem = parent and part or nil
    return parent or part or GlobalPart(mod)
end

function Impl.Tab(mod, ui, part)
    part = part or mod.inspector.Part(ui)
    if not Split(mod, ui.inspector, part, Kind(mod, ui)) then return "all" end
    return mod.allSettings.State().partTab[part.key] or "basics"
end

-- Shows a tab ("basics" | "all") for the selected part and remembers it.
-- A jump prepares it before the editor has laid the column out.
function Impl.ShowTab(mod, ui, tab)
    local part = mod.inspector.Part(ui)
    if tab == "basics" or tab == "all" then mod.allSettings.State().partTab[part.key] = tab ~= "basics" and tab or nil end
    mod.inspector.Refresh(ui, true)
end

------------------------------------------------------------------ header
local function ScopeLabel(mod, scope)
    local labels = mod.spec.scopeLabels
    if type(labels) == "function" then return labels(scope) end
    return labels and labels[scope] or nil
end

local function Crumb(mod, inspector, index)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, inspector))
    button:SetHeight(20)
    button.text = T.Font(button, index == 3 and "GameFontNormal" or "GameFontHighlightSmall", "",
        index == 3 and T.colors.text or T.colors.muted, "card")
    button.text:SetPoint("LEFT", button, "LEFT", 0, 0)
    button.text:SetWordWrap(false)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function(self)
        if self.target then mod.nav.SelectPart(self.target) end
    end)
    return button
end

-- The reason line (PaintReason): where the status line is, a link when the reason is a setting.
local function BuildReason(mod, inspector)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, inspector))
    button:SetHeight(STATUS_H)
    -- Centred on the status line: a reason longer than its room wraps to a second line between the chips and the tabs.
    button:SetPoint("LEFT", inspector, "TOPLEFT", LEFT, STATUS_TOP - STATUS_H / 2)
    button.text = T.Font(button, "GameFontHighlightSmall", "", T.colors.text)
    button.text:SetPoint("LEFT", button, "LEFT", 0, 0)
    button.text:SetJustifyH("LEFT")
    HM.SkipHistoryCheckpoint(button)
    HM.ExcludeFromSearch(button, inspector)
    button:SetScript("OnClick", function(self)
        if P.Combat() then return end
        if self.turnOnDef then
            local ui = inspector.ui
            local model = ui and ui.elementPanel and ui.elementPanel.model
            if model and model.SetPresence then
                model.SetPresence(ui, self.turnOnDef, true)
                mod.inspector.Refresh(ui, true)
            end
            return
        end
        if self.target then mod.nav.Reveal(self.target) end
    end)
    button:Hide()
    inspector.reason = button
end

local function BuildHeader(mod, ui, inspector)
    inspector.crumbs, inspector.separators = {}, {}
    for index = 1, 3 do inspector.crumbs[index] = Crumb(mod, inspector, index) end
    for index = 1, 2 do inspector.separators[index] = T.Font(inspector, "GameFontDisableSmall", "\226\128\186", T.colors.muted) end
    inspector.title = inspector.crumbs[3].text
    local chip = PixelLayoutRegion(CreateFrame("Frame", nil, inspector))
    chip:SetPoint("TOPLEFT", inspector, "TOPLEFT", LEFT, P.EditorChips.TOP)
    chip:SetHeight(P.EditorChips.SIZE)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints(chip)
    local accent = T.colors.accent or T.colors.text
    chip.fill:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
    chip.text = T.Font(chip, "GameFontHighlightSmall", "", T.colors.text)
    chip.text:SetPoint("LEFT", chip, "LEFT", 6, 0)
    chip.text:SetJustifyH("LEFT")
    chip.text:SetWordWrap(false)
    inspector.chip = chip
    inspector.status = T.Font(inspector, "GameFontDisableSmall", "", T.colors.muted)
    inspector.status:SetPoint("LEFT", inspector, "TOPLEFT", LEFT, STATUS_TOP - STATUS_H / 2)
    inspector.status:SetJustifyH("LEFT")
    inspector.status:SetWordWrap(false)
    BuildReason(mod, inspector)
    local reset = T.Button(inspector, "Reset", 60, STATUS_H)
    reset:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", -PAD, STATUS_TOP)
    HM.SkipHistoryCheckpoint(reset)
    local hasLook = mod.id == "nameplates"
    reset:SetScript("OnClick", function()
        if P.Combat() then return end
        local part, kind = inspector.part, inspector.kind
        local keys = mod.inspector.ChangedKeys(part, kind)
        if #keys == 0 then return end
        P.Confirm("editor-reset-part", ResetQuestion(mod, part, kind, keys), function() mod.rows.Reset(keys) end,
            Tr("Reset"), Tr("Cancel"))
    end)
    M.AddTooltip(reset, hasLook and "Reset to Look" or "Reset to default",
        "Resets every changed setting of this part.")
    inspector.statusReset = reset
    P.EditorChips.Attach(mod, ui, inspector, reset)
end

local function PlaceCrumbs(inspector, width)
    local x = LEFT
    for index, button in ipairs(inspector.crumbs) do
        local shown = button.label ~= nil
        button:SetShown(shown)
        if shown then
            P.SetTranslatedText(button.text, Tr(button.label))
            local textWidth = math.min(math.ceil(button.text:GetStringWidth() or 40), math.max(40, width - x))
            button.text:SetWidth(textWidth)
            button:SetWidth(textWidth + 2)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", inspector, "TOPLEFT", x, -12)
            x = x + textWidth + 4
            local separator = inspector.separators[index]
            local next = inspector.crumbs[index + 1]
            if separator then
                separator:SetShown(next ~= nil and next.label ~= nil)
                separator:ClearAllPoints()
                separator:SetPoint("LEFT", button, "RIGHT", 2, 0)
                if separator:IsShown() then x = x + 12 end
            end
        elseif inspector.separators[index] then
            inspector.separators[index]:Hide()
        end
    end
end

local function Breadcrumb(mod, inspector, part, kind, width)
    local crumbs, global, registry = inspector.crumbs, GlobalPart(mod), mod.registry
    crumbs[1].label = ScopeLabel(mod, kind)
    crumbs[1].target = crumbs[1].label and part ~= global and global.key or nil
    local parent = part.parent and registry.Part(part.parent)
    local label = registry.Label(part, kind)
    inspector.crumbLabel = label
    crumbs[2].label, crumbs[2].target = parent and registry.Label(parent, kind) or nil, parent and parent.key or nil
    crumbs[3].label, crumbs[3].target = label, nil
    if not parent then crumbs[2].label, crumbs[3].label = label, nil end
    PlaceCrumbs(inspector, width)
    inspector.title = (parent and crumbs[3] or crumbs[2]).text
    for _, crumb in ipairs(crumbs) do
        local color = crumb.text == inspector.title and T.colors.text or T.colors.muted
        crumb.text:SetTextColor(color[1], color[2], color[3], 1)
    end
end

-- "Applies to": every scope when every setting of the part is shared by
-- them (spec.appliesAll), else this scope (spec.appliesOne, "%s" its label).
local function AppliesText(mod, part, kind)
    -- The module's own wording first (adapter.AppliesText(part, scope); nil = the default).
    local hook = mod.adapter.AppliesText
    local own = hook and hook(part, kind)
    if own then return own end
    local spec, registry = mod.spec, mod.registry
    if not (spec.appliesAll and spec.appliesOne) then return nil end
    local all = registry.AllBits()
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            local _, bits = registry.Setting(key)
            if bits ~= all then return Tr(spec.appliesOne):format(Tr(ScopeLabel(mod, kind) or kind)) end
        end
    end
    return Tr(spec.appliesAll)
end

-- A setting of the inspector's own (no position or size the preview edits, no switchless store key,
-- no switch of the part itself: the parts list has it).
local function Own(registry, key)
    local record = registry.Setting(key)
    return not record.noControl and not registry.PreviewEdited(record) and not registry.IsSwitch(record, key)
end

-- The part's catalog settings on this scope that differ from the Look.
function Impl.ChangedKeys(mod, part, kind)
    local keys, registry = {}, mod.registry
    if not part then return keys end
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            if Own(registry, key) and not registry.Dropped(key) and mod.rows.Changed(key) then keys[#keys + 1] = key end
        end
    end
    return keys
end

local function CountChanged(mod, part, kind)
    local count, registry = 0, mod.registry
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            if mod.rows.Changed(key) and Own(registry, key) then count = count + 1 end
        end
    end
    return count
end

------------------------------------------------------------------ reason
-- The name of a setting the page knows: the label its row shows (registry), its catalog label, or the page's label
-- of a host setting.
local function SettingLabel(mod, key)
    local record = mod.registry.Setting(key)
    if record and record.label then return Tr(record.label) end
    local rule = mod.rows.Rule(key)
    if rule and rule.label then return Tr(rule.label) end
    local labels = mod.adapter.HostLabels
    local host = labels and labels[key]
    return host and Tr(host) or nil
end

-- The part reset's question, MSUF 8.0's sentence: the part, then up to five of the changed settings by name.
function ResetQuestion(mod, part, kind, keys)
    local names = {}
    for _, key in ipairs(keys) do
        local name = #names < 5 and SettingLabel(mod, key)
        if name then names[#names + 1] = name end
    end
    local more = #keys - #names
    if more > 0 then names[#names + 1] = Tr("and %d more"):format(more) end
    local question = Tr("Reset %s to defaults?"):format(Tr(mod.registry.Label(part, kind) or part.label))
    return question .. "\n\n" .. table.concat(names, "\n")
end

-- What keeps a part off although its own switch is on, as the parts list reads it (model.On: for the
-- Shell's pages the adapter's Blocker): a setting key, a hint code or any value model.ReasonText names.
local function PartDef(model, part)
    if model.GLOBAL and model.GLOBAL.key == part.key then return model.GLOBAL end
    for _, def in ipairs(model.LIST) do
        if def.key == part.key then return def end
    end
end

local function Blocker(model, ui, part)
    local def = PartDef(model, part)
    if not def then return nil end
    local key, on = model.Presence(ui, def)
    if key ~= nil and not on then return nil, def end
    local active, hiddenBy = model.On(ui, def)
    return not active and hiddenBy or nil, nil
end

-- A part whose switch is off and cannot be turned on: the switch it waits for ("Turn on <setting> ›", a link to it)
-- or the reason its switch is locked.
local function LockedReason(mod, model, ui, def, locked, label)
    local _, _, rule = model.Presence(ui, def)
    local why, need = type(locked) == "string" and locked or nil, nil
    if rule then _, why, need = P.RuleEnabled(mod.id, rule, nil, true) end
    local name = need and mod.registry.Setting(need) and SettingLabel(mod, need)
    if name then return P.StatusLine("turnOn", name), need end
    return why or Tr("%s is off."):format(label)
end

-- Why a part does not show, as a status line (P.StatusLine): its own switch is off ("Turn on <part> ›" turns it on;
-- LockedReason when it cannot), or a setting holds it ("Set in <setting> ›", a link to it). nil: nothing holds it.
local function Reason(mod, inspector, part)
    local ui = inspector.ui
    local model = ui and ui.elementPanel and ui.elementPanel.model
    if not model then return nil end
    local blocker, offDef = Blocker(model, ui, part)
    if offDef then
        if P.Combat() then return P.StatusLine("combat") end
        local label = Tr(mod.registry.Label(part, inspector.kind) or part.label)
        local locked = model.Locked and model.Locked(ui, offDef)
        if model.SetPresence and not locked then return P.StatusLine("turnOn", label), nil, offDef end
        return LockedReason(mod, model, ui, offDef, locked, label)
    end
    if not blocker then return nil end
    local name = type(blocker) == "string" and mod.registry.Setting(blocker) and SettingLabel(mod, blocker)
    if name then return P.StatusLine("set", name), blocker end
    return model.ReasonText(blocker)
end

local function PaintReason(mod, inspector, part, room)
    local text, target, turnOnDef = Reason(mod, inspector, part)
    local button = inspector.reason
    button.target, button.turnOnDef = target, turnOnDef
    local clickable = target ~= nil or turnOnDef ~= nil
    button:SetShown(text ~= nil)
    button:EnableMouse(clickable)
    if not text then return false end
    P.SetTranslatedText(button.text, text)
    local color = clickable and (T.colors.accent or T.colors.text) or T.colors.muted
    button.text:SetTextColor(color[1], color[2], color[3], 1)
    local measure = button.text.GetUnboundedStringWidth or button.text.GetStringWidth
    local fit = math.min(math.ceil(measure(button.text) or room), room)
    button.text:SetWidth(fit)
    button:SetSize(fit + 2, math.max(STATUS_H, math.ceil(button.text:GetStringHeight() or 0)))
    return true
end

-- The status line says only what no control shows (owner, 2026-12-01): why a part that is on does not
-- show (the reason line) and a scope difference. The parts list shows On/Off and the lock, the anchor
-- its own control, and Reset that something changed.
local function RuntimeReason(mod, part)
    if part ~= GlobalPart(mod) or not (P.S.states and P.S.states[mod.id]) then return end
    local status = P.StatusText(mod.id)
    if status ~= Tr("Active") and status ~= Tr("Off") then return status end
end

local function PaintStatus(mod, inspector, part, kind, width)
    local _, _, differ = mod.rows.Presence(part, kind)
    local count = CountChanged(mod, part, kind)
    local reset = inspector.statusReset
    reset:SetShown(count > 0)
    if count > 0 then
        local label = Tr("Reset %d"):format(count)
        P.SetButtonText(reset, label)
        reset:SetWidth(math.max(60, P.EditorTopBar.TextWidth(label) + 16))
    end
    -- The reason and the status take the room the reset leaves: the whole line while nothing is changed.
    local room = math.max(60, width - (count > 0 and reset:GetWidth() + T.spacing.sm or 0))
    inspector.status:SetWidth(room)
    local reason = PaintReason(mod, inspector, part, room)
    local text = not reason and (RuntimeReason(mod, part) or differ and mod.spec.differText and Tr(mod.spec.differText))
    P.SetTranslatedText(inspector.status, text or "")
end

-- The chips (shared and the module's actions), then "Applies to" left of
-- them: it takes the room they leave and cuts its text short there.
local function PaintChips(mod, inspector, part, kind)
    P.EditorChips.Paint(mod, inspector, part, kind)
    local chip = inspector.chip
    if not chip:IsShown() then return end
    local room = (inspector.paintWidth or 0) - (inspector.chipsWidth or 0) - 8
    chip.text:SetWidth(0)
    local text = math.min(math.ceil(chip.text:GetStringWidth() or 100), math.max(28, room - 12))
    chip.text:SetWidth(text)
    chip:SetWidth(text + 12)
end

local function PaintHeader(mod, inspector, part, kind, width)
    Breadcrumb(mod, inspector, part, kind, width)
    local applies = AppliesText(mod, part, kind)
    inspector.chip:SetShown(applies ~= nil)
    inspector.chip.text:SetText(applies or "")
    PaintStatus(mod, inspector, part, kind, width)
    PaintChips(mod, inspector, part, kind)
end

------------------------------------------------------------------ tabs
local function TabButton(mod, ui, inspector, tab, previous)
    local button = T.Button(inspector, "", 130, T.controlHeights.tab)
    if previous then
        button:SetPoint("LEFT", previous, "RIGHT", T.spacing.sm, 0)
    else
        button:SetPoint("TOPLEFT", inspector, "TOPLEFT", LEFT, -TABS_TOP)
    end
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function() mod.inspector.ShowTab(ui, tab) end)
    return button
end

local function PaintTabs(mod, inspector, part, kind, tab)
    P.SetButtonText(inspector.basicsTab, Tr("Basics"))
    P.SetButtonText(inspector.allTab, Tr("Full list (%d)"):format(mod.registry.Count(part, kind, mod.rows.SuiteFont())))
    if T.FitButtonWidth then
        T.FitButtonWidth(inspector.basicsTab, 80, 180)
        T.FitButtonWidth(inspector.allTab, 110, 220)
    end
    if inspector.basicsTab.SetActive then
        inspector.basicsTab:SetActive(tab == "basics")
        inspector.allTab:SetActive(tab == "all")
    end
end

------------------------------------------------------------------ basics
-- The editor rows of one group indexed by setting key. Basics uses the same keys and control as All settings.
local function MergedBasics(mod, part, group, scope, suiteFont)
    local merged = {}
    for _, spec in ipairs(mod.rows.Plan(part, group, scope, suiteFont)) do
        if spec.editor then
            for _, key in ipairs(spec.keys) do merged[key] = spec end
        end
    end
    return merged
end

-- Some adapters provide several Basics controls from one editor. Keep each widget once even when several keys
-- contribute it (for example Data Texts position and own style).
local function AddExtra(basics, data, key)
    local id = data.controlId or data.settingKey or data.id or data.label
    if id and basics.extraIds[id] then return end
    if #basics.keys == MAX_BASICS then
        local displaced = table.remove(basics.rules) or table.remove(basics.numbers)
        if not displaced then return end
        for index = #basics.keys, 1, -1 do
            if basics.keys[index] == displaced.key then table.remove(basics.keys, index) break end
        end
    end
    if id then basics.extraIds[id] = true end
    basics.hostRows[#basics.hostRows + 1], basics.keys[#basics.keys + 1] = data, key
end

-- A nil answer means the row has no visibility condition. Keep only the conditional candidates
-- to check after a write, including the ones that could not be drawn this time.
local function BasicsShown(basics, hook, spec, record, key, scope)
    if not hook then return true end
    spec = spec or { record = record, keys = { key } }
    local shown = hook(spec, scope)
    if shown ~= nil then
        basics.conditions = basics.conditions or {}
        basics.conditions[spec] = shown ~= false
    end
    return shown ~= false
end

local function BasicsRules(mod, part, kind)
    local basics = { rules = {}, numbers = {}, keys = {}, hostRows = {}, merged = {}, extraIds = {} }
    local suiteFont, registry = mod.rows.SuiteFont(), mod.registry
    local available = P.EditorRegistry.Catalog(mod).controlAvailable
    local extra, own = mod.adapter.BasicsRows or {}, mod.adapter.BasicsRow
    local seen, shared = {}, P.MergedRows.Editors or {}
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        local merged
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            local record = registry.Setting(key)
            local fits = record.basics and not record.color and not registry.PreviewEdited(record) and not registry.Dropped(key)
                and not registry.IsSwitch(record, key) and (record.font ~= "shared" or not suiteFont)
                and (record.font ~= "suite" or suiteFont)
            local provider, spec = extra[record.editor], nil
            if fits and not provider and shared[record.editor] and mod.rows.EDITORS[record.editor] == shared[record.editor] then
                merged = merged or MergedBasics(mod, part, group, kind, suiteFont)
                spec = merged[key]
                fits = spec ~= nil
            end
            if fits and BasicsShown(basics, mod.adapter.RowShown, spec, record, key, kind) then
                if provider then
                    for _, data in ipairs(provider(key, record, kind) or {}) do
                        AddExtra(basics, data, key)
                    end
                elseif spec then
                    if not seen[spec] and #basics.keys < MAX_BASICS then
                        seen[spec] = true
                        basics.merged[#basics.merged + 1], basics.keys[#basics.keys + 1] = spec, table.concat(spec.keys, "|")
                    end
                elseif #basics.keys < MAX_BASICS then
                    local rule = mod.rows.Rule(key)
                    if rule and not rule.hidden and not rule.color and (not available or available(rule)) then
                        local list = record.number and basics.numbers or basics.rules
                        list[#list + 1], basics.keys[#basics.keys + 1] = mod.rows.Proxy(rule), key
                    elseif not rule and own then
                        local data = own(key, record)
                        if data then AddExtra(basics, data, key) end
                    end
                end
            end
        end
    end
    return basics
end

-- Whether a part shows the Basics | All settings tabs (many rows and some
-- basics); kept per part, scope and font mode.
function Split(mod, inspector, part, kind)
    local suiteFont = mod.rows.SuiteFont()
    local cacheKey = part.key .. ":" .. tostring(kind) .. (suiteFont and ":suite" or "")
    local cache = inspector and inspector.splitCache
    if cache and cache[cacheKey] ~= nil then return cache[cacheKey] end
    local split = false
    if mod.registry.Count(part, kind, suiteFont) > SPLIT_ROWS then
        local basics = BasicsRules(mod, part, kind)
        split = #basics.keys > 0
    end
    if cache then cache[cacheKey] = split end
    return split
end
function Impl.Split(mod, ui, part, kind) return Split(mod, ui.inspector, part, kind or Kind(mod, ui)) end

local function NumberRows(mod, ui, panel, numbers, y, width, room)
    for _, rule in ipairs(numbers) do
        local data = P.RuleRow(mod.page, mod.id, rule)
        if data and data.set then
            local frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
            frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
            frame:SetSize(width, 26)
            local row = { frame = frame, widgets = {} }
            mod.rows.NumberField({ ctx = ui.ctx, controlWidth = room }, row, { label = data.label, get = data.get,
                set = data.set, min = rule.min, max = rule.max, step = rule.step or 1,
                enabled = function() return P.RuleEnabled(mod.id, rule) == true end })
            y = y - 28
        end
    end
    return y
end

local function MergedRows(mod, ui, inspector, panel, part, kind, specs, y, width)
    for _, spec in ipairs(specs) do
        local section = mod.rows.SectionId(part, part.groupById[spec.group])
        local row = mod.rows.Build({ ctx = ui.ctx, ui = ui, part = part, scope = kind, parent = panel,
            width = width, sectionId = section }, spec)
        row.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
        for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, inspector) end
        M.TrackRefresh(ui.ctx, function() mod.rows.Refresh(row) end)
        y = y - row.height
    end
    return y
end

-- `width` is the panel's room right of the content inset (BasicsPanel). A row is as wide as the full list's
-- (EditorAllSettings NewPanel) and its controls take the same room (EditorSettingRows Build: the row less its reset
-- slot and the content inset): both tabs share their left and right edge.
local function BuildBasics(mod, ui, inspector, kind, panel, width, basics)
    width = math.floor(width + T.indent)
    local part, y, room = inspector.part, -T.spacing.xs, width - P.EditorSettingRows.RESET_SLOT - T.indent
    if #basics.rules > 0 then
        y = P.BasicsView.Grid(ui.ctx, panel, mod.page, mod.id, basics.rules, y, room, inspector, { columns = 1 })
    end
    y = NumberRows(mod, ui, panel, basics.numbers, y, width, room)
    y = MergedRows(mod, ui, inspector, panel, part, kind, basics.merged, y, width)
    if #basics.hostRows > 0 then
        local grid = P.W.SettingsRows(ui.ctx, panel, { x = T.indent, y = y, width = room, columns = 1, rows = basics.hostRows })
        for _, widget in ipairs(grid.list) do HM.ExcludeFromSearch(widget, inspector) end
        y = grid.bottomY
    end
    panel.rowCount = #basics.keys
    if panel.rowCount == 0 then
        local empty = P.Text(panel, EMPTY_HELP, T.indent, y - 4, room, T.colors.muted)
        y = y - 8 - math.ceil(empty:GetStringHeight() or 14)
    end
    -- The module's link rows of this part (the old page's buttons), adapter.BasicsLinks.
    local links = mod.adapter.BasicsLinks
    if links then y = links(ui, panel, part, kind, y, room) or y end
    return y - 12
end

local function ShowBasics(mod, ui, inspector, part, kind)
    local basics = BasicsRules(mod, part, kind)
    inspector.rules, inspector.basicsConditions = basics.rules, basics.conditions
    local signature = part.key .. ":" .. tostring(kind) .. ":" .. table.concat(basics.keys, ",")
    P.BasicsPanel.Show(inspector, ui.ctx, signature, function(panel, width)
        return BuildBasics(mod, ui, inspector, kind, panel, width, basics)
    end)
end

------------------------------------------------------------------ build
function Impl.Build(mod, ui)
    local inspector = PixelLayoutRegion(CreateFrame("Frame", nil, ui.body, "BackdropTemplate"))
    ui.inspector, inspector.ui = inspector, ui
    P.BasicsPanel.Surface(inspector)
    BuildHeader(mod, ui, inspector)
    inspector.basicsTab = TabButton(mod, ui, inspector, "basics")
    inspector.allTab = TabButton(mod, ui, inspector, "all", inspector.basicsTab)
    inspector.splitCache = {}
    P.BasicsPanel.Attach(inspector, Tr(EMPTY_HELP))
    mod.allSettings.Attach(ui, inspector)
    for _, area in ipairs({ inspector.clip, inspector.allHolder }) do
        area:ClearAllPoints()
        area:SetPoint("TOPLEFT", inspector, "TOPLEFT", BORDER, -CLIP_TOP)
        area:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -BORDER, T.spacing.sm)
    end
    -- After a write, repaint the active Basics panel only when a conditional field came or went.
    M.TrackRefresh(ui.ctx, function()
        local part, kind = inspector.part, inspector.kind
        if not (part and inspector:IsVisible()) then return end
        if inspector.tab == "basics" and inspector.basicsConditions then
            for spec, shown in pairs(inspector.basicsConditions) do
                if (mod.adapter.RowShown(spec, kind) ~= false) ~= shown then
                    ShowBasics(mod, ui, inspector, part, kind)
                    break
                end
            end
        end
        if mod.registry.Label(part, kind) ~= inspector.crumbLabel then
            Breadcrumb(mod, inspector, part, kind, inspector.paintWidth or 0)
        end
        PaintStatus(mod, inspector, part, kind, inspector.paintWidth or 0)
        PaintChips(mod, inspector, part, kind)
    end)
    -- Shown again (expander, menu width): repaint, values may have changed.
    inspector:HookScript("OnShow", function() inspector.part = nil end)
    return inspector
end

-- Enter in the parts list: the keys move to the shown tab's first control
-- that takes text (a value box). Searched only on that key press.
local function FirstBox(frame, depth)
    if depth > 6 then return nil end
    for _, child in ipairs({ frame:GetChildren() }) do
        if child:IsVisible() then
            if child:GetObjectType() == "EditBox" then return child end
            local box = FirstBox(child, depth + 1)
            if box then return box end
        end
    end
end

function Impl.Focus(mod, ui)
    local inspector = ui.inspector
    if not (inspector and inspector:IsVisible()) or P.Combat() then return false end
    local all = inspector.tab == "all" and mod.allSettings.Current(ui)
    local frame = all and all.frame or inspector.current
    local box = frame and FirstBox(frame, 1)
    if not box then return false end
    box:SetFocus()
    return true
end

-- The panels are built at the inspector's width (WIDTH, NARROW_WIDTH or 360, as
-- EditorShell.Columns gives it). A new width drops them: the shown one builds again at
-- once, the others when they next show (All settings rows leave the search
-- first, so each setting keeps one identity). In combat the cached ones stay.
local function FitPanels(mod, ui, inspector)
    local width = math.floor((inspector:GetWidth() or 0) + 0.5)
    if width < 200 or inspector.panelWidth == width or P.Combat() then return end
    inspector.panelWidth = width
    for _, panel in pairs(inspector.panels) do panel:Hide() end
    inspector.panels, inspector.current = {}, nil
    mod.allSettings.Discard(ui)
end

-- The shown tab's control values, after a page refresh or when it returns.
function Impl.RefreshCurrent(mod, ui)
    P.BasicsPanel.RefreshCurrent(ui.inspector)
    mod.allSettings.Refresh(ui)
end

-- The checklist item the preview selected (nil: none) gets its checkbox marked on All settings, which
-- the parent opens on at once; a change of the item repaints.
local function SelectItem(mod, ui, inspector, part, kind)
    local item = ui.checklistItem
    if item == inspector.item then return end
    inspector.item = item
    local keys = item and mod.registry.PresenceFor(item, kind)
    if keys and keys[1] then mod.allSettings.State().partTab[part.key] = "all" end
    inspector.itemKey = keys and keys[1] or nil
end

function Impl.Refresh(mod, ui, force)
    local inspector = ui.inspector
    if not inspector or not (force or inspector:IsShown()) then return end
    FitPanels(mod, ui, inspector)
    local width = math.floor(inspector:GetWidth() or 0) - LEFT - PAD
    if force and width < 40 then width = mod.inspector.WIDTH - LEFT - PAD end
    if width < 40 then return end
    local part, kind = mod.inspector.Part(ui), Kind(mod, ui)
    if not part then return end
    local marked = ui.checklistItem ~= inspector.item
    if marked then SelectItem(mod, ui, inspector, part, kind) end
    local tab, suiteFont = mod.inspector.Tab(ui, part), mod.rows.SuiteFont()
    -- Paints (every preview paint calls this) change nothing when the part,
    -- scope, tab, width and font mode stay: the page refreshers paint values.
    if not (force or marked) and inspector.part == part and inspector.kind == kind and inspector.tab == tab
        and inspector.paintWidth == width and inspector.suiteFont == suiteFont then return end
    inspector.part, inspector.kind, inspector.tab, inspector.paintWidth, inspector.suiteFont = part, kind, tab, width, suiteFont
    PaintHeader(mod, inspector, part, kind, width)
    local split = Split(mod, inspector, part, kind)
    inspector.basicsTab:SetShown(split)
    inspector.allTab:SetShown(split)
    if inspector.split ~= split then
        inspector.split = split
        local top = split and CLIP_TOP or CLIP_TOP - TABS_HEIGHT
        for _, area in ipairs({ inspector.clip, inspector.allHolder }) do
            area:SetPoint("TOPLEFT", inspector, "TOPLEFT", BORDER, -top)
        end
    end
    if split then PaintTabs(mod, inspector, part, kind, tab) end
    inspector.clip:SetShown(tab == "basics")
    inspector.allHolder:SetShown(tab == "all")
    if tab == "all" then mod.allSettings.Show(ui, part, kind) else ShowBasics(mod, ui, inspector, part, kind) end
    if marked or inspector.itemKey and not mod.allSettings.Marked(ui) then mod.allSettings.Mark(ui, inspector.itemKey) end
end

function EditorInspector.New(mod)
    local inspector = P.EditorRegistry.Bind(Impl, mod)
    inspector.WIDTH, inspector.NARROW_WIDTH = 432, 400
    mod.inspector = inspector
    return inspector
end
