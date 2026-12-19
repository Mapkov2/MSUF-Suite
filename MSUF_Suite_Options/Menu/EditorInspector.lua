local _, P = ...
-- The inspector shares the parts list's selection and remembers each part's tab.
-- Basics shows up to eight catalog rows and the child parts. EditorAllSettings
-- owns the full list and highlights a selected checklist item on its parent.
-- The selection bar owns preview geometry, the parts list owns visibility.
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
local SPLIT_ROWS = HM.EditorShell and HM.EditorShell.BasicLimit or 12
local ResetQuestion
-- Header layout: row 1 at HEADER_TOP holds the breadcrumb (left) and Reset + shortcut chips (right);
-- optional sub-row at SUB_TOP holds "Applies to" / reason / status (collapses to 0 when empty),
-- followed by the optional Basics | Full list tabs and the settings holders.
local HEADER_TOP, SUB_TOP = -8, T.editorType and -42 or -34
local STATUS_H, TABS_HEIGHT = T.controlHeights.buttonMini, T.controlHeights.tab + T.spacing.xs
local BASE_TOP = T.editorType and 44 or (-HEADER_TOP) + STATUS_H + 6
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
    local view = HM.EditorShell
    return mod.allSettings.State().partTab[part.key] or (view and view.DefaultMode and view.DefaultMode()) or "basics"
end

-- Shows a tab ("basics" | "all") for the selected part and remembers it.
-- A jump prepares it before the editor has laid the column out.
function Impl.ShowTab(mod, ui, tab)
    local part = mod.inspector.Part(ui)
    if tab == "basics" or tab == "all" then mod.allSettings.State().partTab[part.key] = (HM.PageNavigation or tab == "all") and tab or nil end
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
    button:SetPoint("LEFT", inspector, "TOPLEFT", LEFT, SUB_TOP - STATUS_H / 2)
    button.text = T.Font(button, "GameFontHighlightSmall", "", T.colors.text)
    button.text:SetPoint("LEFT", button, "LEFT", 0, 0)
    button.text:SetJustifyH("LEFT")
    HM.SkipHistoryCheckpoint(button)
    HM.ExcludeFromSearch(button, inspector)
    button:SetScript("OnClick", function(self)
        if P.Combat() then return end
        if self.turnOnDef then
            local ui = inspector.ui
            local model = P.EditorChips.PartsModel(ui)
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

local SettingLabel
local function ResetTooltipBody(mod, inspector)
    local keys = mod.inspector.ChangedKeys(inspector.part, inspector.kind, inspector.ui)
    if #keys == 0 then return Tr("Resets every changed setting of this part.") end
    local lines, limit = {}, math.min(#keys, 10)
    for index = 1, limit do lines[#lines + 1] = "- " .. (SettingLabel(mod, keys[index]) or keys[index]) end
    if #keys > limit then lines[#lines + 1] = Tr("and %d more"):format(#keys - limit) end
    return table.concat(lines, "\n")
end

local function HighlightReset(mod, ui, inspector, on)
    if not (mod.allSettings and mod.allSettings.HighlightReset) then return end
    local keys = on and mod.inspector.ChangedKeys(inspector.part, inspector.kind, inspector.ui) or nil
    mod.allSettings.HighlightReset(ui, keys, inspector.current)
end

local function BuildHeader(mod, ui, inspector)
    inspector.crumbs, inspector.separators = {}, {}
    for index = 1, 3 do inspector.crumbs[index] = Crumb(mod, inspector, index) end
    for index = 1, 2 do inspector.separators[index] = T.Font(inspector, "GameFontDisableSmall", "\226\128\186", T.colors.muted) end
    inspector.title = inspector.crumbs[3].text
    local chip = PixelLayoutRegion(CreateFrame("Frame", nil, inspector))
    chip:SetPoint("TOPLEFT", inspector, "TOPLEFT", LEFT, SUB_TOP)
    chip.fill = chip:CreateTexture(nil, "BACKGROUND")
    chip.fill:SetAllPoints(chip)
    local accent = T.colors.accent or T.colors.text
    chip.fill:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
    chip.text = T.Font(chip, "GameFontHighlightSmall", "", T.colors.text)
    chip.text:SetPoint("LEFT", chip, "LEFT", 6, 0)
    chip.text:SetJustifyH("LEFT")
    chip.text:SetWordWrap(true)
    inspector.chip = chip
    inspector.status = T.Font(inspector, "GameFontDisableSmall", "", T.colors.muted)
    inspector.status:SetPoint("LEFT", inspector, "TOPLEFT", LEFT, SUB_TOP - STATUS_H / 2)
    inspector.status:SetJustifyH("LEFT")
    inspector.status:SetWordWrap(false)
    BuildReason(mod, inspector)
    local reset = T.Button(inspector, "Reset", 60, STATUS_H)
    reset:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", -PAD, HEADER_TOP)
    local resetLabel = HM.GetControlLabel(reset)
    if resetLabel then resetLabel:SetWordWrap(false) end
    HM.SkipHistoryCheckpoint(reset)
    local hasLook = P.catalog[mod.id] and P.catalog[mod.id].look ~= nil
    reset:SetScript("OnClick", function()
        HighlightReset(mod, ui, inspector, false)
        if P.Combat() then return end
        local part, kind = inspector.part, inspector.kind
        local keys = mod.inspector.ChangedKeys(part, kind, ui)
        if #keys == 0 then return end
        -- One undo step, also when the keys belong to two modules (Chat's Messages: chat and chatComfort).
        P.Confirm("editor-reset-part", ResetQuestion(mod, part, kind, keys, ui), function()
            P.WithHistory("Reset settings", "suite:" .. mod.id .. ".part-reset", function() return mod.rows.Reset(keys) end)
        end, Tr("Reset"), Tr("Cancel"))
    end)
    reset:HookScript("OnEnter", function() HighlightReset(mod, ui, inspector, true) end)
    reset:HookScript("OnLeave", function() HighlightReset(mod, ui, inspector, false) end)
    reset:HookScript("OnHide", function() HighlightReset(mod, ui, inspector, false) end)
    M.AddTooltip(reset, function() return Tr(hasLook and "Reset to Look" or "Reset to default") end,
        function() return ResetTooltipBody(mod, inspector) end, { hook = true })
    inspector.statusReset = reset
    P.EditorChips.Attach(mod, ui, inspector, reset)
    P.EditorChips.AttachOffCover(inspector)
end

local function PlaceCrumbs(inspector, width)
    local room = math.max(60, width)
    local active = {}
    for index, button in ipairs(inspector.crumbs) do
        if not inspector.hideBreadcrumb and button.label ~= nil then
            P.SetTranslatedText(button.text, Tr(button.label))
            local measure = button.text.GetUnboundedStringWidth or button.text.GetStringWidth
            local w = math.ceil(measure(button.text) or 40)
            active[#active + 1] = { index = index, button = button, width = w }
        end
    end
    -- Drop leading ancestor crumbs when space is tight so the selected part's title stays visible.
    local start = 1
    while start < #active do
        local total = 0
        for i = start, #active do
            total = total + active[i].width + (i < #active and 16 or 4)
        end
        if total <= room then break end
        start = start + 1
    end
    for index, button in ipairs(inspector.crumbs) do
        button:Hide()
        if inspector.separators[index] then inspector.separators[index]:Hide() end
    end
    local x, limit = LEFT, LEFT + room
    for i = start, #active do
        local entry = active[i]
        local button, isLast = entry.button, i == #active
        local textWidth = math.min(entry.width, math.max(24, limit - x))
        button:Show()
        button.text:SetWidth(textWidth)
        button:SetWidth(textWidth + 2)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", inspector, "TOPLEFT", x, HEADER_TOP - 1)
        x = x + textWidth + 4
        local separator = inspector.separators[entry.index]
        if separator and not isLast and x + 12 < limit then
            separator:Show()
            separator:ClearAllPoints()
            separator:SetPoint("LEFT", button, "RIGHT", 2, 0)
            x = x + 12
        end
    end
end

local function Breadcrumb(mod, inspector, part, kind, width)
    local crumbs, global, registry, homes = inspector.crumbs, GlobalPart(mod), mod.registry, P.EditorHomes.Of(mod)
    crumbs[1].label = ScopeLabel(mod, kind)
    crumbs[1].target = crumbs[1].label and part ~= global and global.key or nil
    local parent = not homes and part.parent and registry.Part(part.parent) -- a homes page names its shown home
    local label = homes and homes.Label(part, inspector.ui) or registry.Label(part, kind)
    inspector.crumbLabel = label
    crumbs[2].label, crumbs[2].target = parent and registry.Label(parent, kind) or nil, parent and parent.key or nil
    crumbs[3].label, crumbs[3].target = label, nil
    if not parent then crumbs[2].label, crumbs[3].label = label, nil end
    if T.editorType then P.EditorHomesList.StyleCrumbs(crumbs, parent) end
    PlaceCrumbs(inspector, width)
    inspector.title = (parent and crumbs[3] or crumbs[2]).text
    for _, crumb in ipairs(crumbs) do
        local color = crumb.text == inspector.title and T.colors.text or T.colors.muted
        crumb.text:SetTextColor(color[1], color[2], color[3], 1)
    end
end

-- "Applies to": the module's own wording (adapter.AppliesText(part, scope); nil = the default), else every scope
-- when every setting of the part is shared by them (spec.appliesAll), else this scope (spec.appliesOne, "%s" its label).
local function AppliesText(mod, part, kind)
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

local function Resettable(mod, key)
    if not mod.rows.Changed(key) then return false end
    local registry = mod.registry
    local record = registry.Setting(key)
    return not record.noControl and not registry.PreviewEdited(record) and not registry.IsSwitch(record, key) and not registry.Dropped(key)
end

-- Painting the reset button needs only the first match. Its tooltip and action collect every matching key, using
-- the same scope and exclusions. A homes page (`ui` given) resets the sections of the home its column shows.
local function PartChanges(mod, part, kind, keys, ui)
    if not part then return keys or false end
    local registry, homes = mod.registry, P.EditorHomes.Of(mod)
    for _, group in ipairs(homes and homes.Sections(homes.Shown(ui, part).panel, kind, mod.rows.SuiteFont(), part) or registry.GroupsFor(part, kind)) do
        for _, key in ipairs(homes and group.keys or registry.SettingsFor(part, group, kind)) do
            if Resettable(mod, key) then
                if not keys then return true end
                keys[#keys + 1] = key
            end
        end
    end
    return keys or false
end

function Impl.ChangedKeys(mod, part, kind, ui)
    return PartChanges(mod, part, kind, {}, ui)
end

------------------------------------------------------------------ reason
-- The name of a setting the page knows: the label its row shows (registry), its catalog label, or a host setting's label.
function SettingLabel(mod, key)
    local record = mod.registry.Setting(key)
    if record and record.label then return Tr(record.label) end
    local rule = mod.rows.Rule(key)
    if rule and rule.label then return Tr(rule.label) end
    local labels = mod.adapter.HostLabels
    local host = labels and labels[key]
    return host and Tr(host) or nil
end

-- The part reset's question, MSUF 8.0's sentence: the home (a picker home resets the picked part: that part), then up to five changed settings by name.
function ResetQuestion(mod, part, kind, keys, ui)
    local names = {}
    for _, key in ipairs(keys) do
        local name = #names < 5 and SettingLabel(mod, key)
        if name then names[#names + 1] = name end
    end
    local more = #keys - #names
    if more > 0 then names[#names + 1] = Tr("and %d more"):format(more) end
    local home = P.EditorHomes.Of(mod) and P.EditorHomes.Of(mod).Shown(ui, part)
    local name = home and not home.picker and Tr(home.label) or Tr(mod.registry.Label(part, kind) or part.label)
    return Tr("Reset %s to defaults?"):format(name) .. "\n\n" .. table.concat(names, "\n")
end

-- A part whose switch is off and cannot be turned on: the switch it waits for ("Turn on <setting> ›", a link to it)
local function LockedReason(mod, model, ui, def, locked, label)
    local _, _, rule = model.Presence(ui, def)
    local why, need = type(locked) == "string" and locked or nil, nil
    local off
    if rule then _, why, need, off = P.RuleEnabled(mod.id, rule, nil, true) end
    local name = need and mod.registry.Setting(need) and SettingLabel(mod, need)
    if name then return off and why or P.StatusLine("turnOn", name), need end
    return why or Tr("%s is off."):format(label)
end

-- A picker already offers its own switch on the tile, inside the scrolling column.
local function Reason(mod, inspector, part, offDef, offPart)
    local ui = inspector.ui
    local model = P.EditorChips.PartsModel(ui)
    if not model then return nil end
    if offDef then
        if P.Combat() then return P.StatusLine("combat") end
        local targetPart = offPart or part
        local label = Tr(mod.registry.Label(targetPart, inspector.kind) or targetPart.label)
        local locked = model.Locked(ui, offDef)
        if locked or not model.SetPresence then return LockedReason(mod, model, ui, offDef, locked, label) end
        local home = offPart == part and mod.homes and mod.homes.Shown(ui, part)
        if home and home.picker then return nil end
        return P.StatusLine("turnOn", home and home.label and Tr(home.label) or label), nil, offDef
    end
    local def = P.EditorChips.PartDef(model, part)
    if not def then return nil end
    local active, blocker = model.On(ui, def)
    if active or not blocker then return nil end
    local name = type(blocker) == "string" and mod.registry.Setting(blocker) and SettingLabel(mod, blocker)
    if name then return P.StatusLine("set", name), blocker end
    return model.ReasonText(blocker)
end

local function PaintReason(mod, inspector, part, offDef, offPart, rx, ry, room)
    local text, target, turnOnDef = Reason(mod, inspector, part, offDef, offPart)
    local button = inspector.reason
    button.target, button.turnOnDef = target, turnOnDef
    local clickable = target ~= nil or turnOnDef ~= nil
    button:SetShown(text ~= nil)
    button:EnableMouse(clickable)
    if not text then return false, 0 end
    P.SetTranslatedText(button.text, text)
    local color = clickable and (T.colors.accent or T.colors.text) or T.colors.muted
    button.text:SetTextColor(color[1], color[2], color[3], 1)
    local measure = button.text.GetUnboundedStringWidth or button.text.GetStringWidth
    local fit = math.min(math.ceil(measure(button.text) or room), room)
    button.text:SetWidth(fit)
    local height = math.max(STATUS_H, math.ceil(button.text:GetStringHeight() or 0))
    button:SetSize(fit + 2, height)
    button:ClearAllPoints()
    button:SetPoint("LEFT", inspector, "TOPLEFT", rx, ry - height / 2)
    return true, height
end

local function RuntimeReason(mod, part)
    if part ~= GlobalPart(mod) or not (P.S.states and P.S.states[mod.id]) then return end
    local status = P.StatusText(mod.id)
    if status ~= Tr("Active") and status ~= Tr("Off") then return status end
end

-- Paints the top row (breadcrumb + Reset + chips), optional sub-row ("Applies to" + reason/status),
-- dynamically shifts tabs/content top, and updates the off-part lock overlay.
local function PaintHeader(mod, inspector, part, kind, width)
    local changed, reset = PartChanges(mod, part, kind, nil, inspector.ui), inspector.statusReset
    reset:SetShown(changed)
    local resetW = 0
    if changed then
        local label = Tr("Reset")
        P.SetButtonText(reset, label)
        if T.FitButtonWidth then
            T.FitButtonWidth(reset, 60)
            resetW = reset:GetWidth()
        else
            -- T.Button reserves 12 px on each side of its caption.
            resetW = math.max(60, P.EditorTopBar.TextWidth(label) + 26)
            reset:SetWidth(resetW)
        end
    end
    local chipsStart = -(PAD + (resetW > 0 and resetW + T.spacing.xs or 0))
    P.EditorChips.Paint(mod, inspector, part, kind, chipsStart)
    local chipsW = inspector.chipsWidth or 0
    local toolsW = resetW + (chipsW > 0 and ((resetW > 0 and T.spacing.xs or 0) + chipsW) or 0)
    local crumbRoom = math.max(60, width - toolsW - (toolsW > 0 and T.spacing.sm or 0))
    Breadcrumb(mod, inspector, part, kind, crumbRoom)
    local applies, chip = AppliesText(mod, part, kind), inspector.chip
    chip:SetShown(applies ~= nil)
    local chipW, chipH = 0, STATUS_H
    if applies then
        chip.text:SetWidth(0)
        chip.text:SetText(applies)
        local textW = math.min(math.ceil(chip.text:GetStringWidth() or 100), math.max(28, width - 12))
        chip.text:SetWidth(textW)
        chipW = textW + 12
        chipH = math.max(STATUS_H, math.ceil(chip.text:GetStringHeight() or 0) + 4)
        chip:SetSize(chipW, chipH)
    end
    local rx, ry, room = LEFT, SUB_TOP, width
    if chipW > 0 then
        local side = width - chipW - T.spacing.sm
        if side >= 130 then rx, room = LEFT + chipW + T.spacing.sm, side else ry = SUB_TOP - chipH - T.spacing.xs end
    end
    local offDef, offPart = P.EditorChips.OffSource(mod, inspector.ui, part, GlobalPart(mod))
    local hasReason, reasonH = PaintReason(mod, inspector, part, offDef, offPart, rx, ry, room)
    local _, _, differ = mod.rows.Presence(part, kind)
    local text = not hasReason and (RuntimeReason(mod, part) or differ and mod.spec.differText and Tr(mod.spec.differText)) or ""
    inspector.status:ClearAllPoints()
    inspector.status:SetPoint("LEFT", inspector, "TOPLEFT", rx, ry - STATUS_H / 2)
    inspector.status:SetWidth(room)
    P.SetTranslatedText(inspector.status, text)
    local hasStatus, subH = hasReason or text ~= "", 0
    if chipW > 0 or hasStatus then
        local rowH = hasReason and reasonH or STATUS_H
        subH = (hasStatus and ry < SUB_TOP and (SUB_TOP - ry + rowH) or math.max(chipH, rowH)) + T.spacing.xs
    end
    P.EditorChips.UpdateOffCover(mod, inspector, offDef, offPart, BASE_TOP, subH, TABS_HEIGHT, LEFT, BORDER)
end

------------------------------------------------------------------ tabs
local function TabButton(mod, ui, inspector, tab, previous)
    local button = T.Button(inspector, "", 130, T.controlHeights.tab)
    if previous then
        button:SetPoint("LEFT", previous, "RIGHT", T.spacing.sm, 0)
    else
        button:SetPoint("TOPLEFT", inspector, "TOPLEFT", LEFT, -BASE_TOP)
    end
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        local view = HM.EditorShell
        if view and view.RememberMode then view.RememberMode(tab) end
        HM.Navigate(mod.inspector.ShowTab, ui, tab)
    end)
    return button
end

local function PaintTabs(mod, inspector, part, kind, tab)
    P.SetButtonText(inspector.basicsTab, Tr("Basics"))
    P.SetButtonText(inspector.allTab, Tr("Full list"))
    if T.FitButtonWidth then
        T.FitButtonWidth(inspector.basicsTab, 80, 180)
        T.FitButtonWidth(inspector.allTab, 80, 180)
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
    if P.EditorHomes.Of(mod) then return false end -- A homes page shows every home whole (EditorHomes).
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

local function NumberRows(mod, ui, panel, numbers, y, width, room, marks)
    for _, rule in ipairs(numbers) do
        local data = P.RuleRow(mod.page, mod.id, rule)
        if data and data.set then
            local frame = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
            frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
            frame:SetSize(width, 26)
            local row = { frame = frame, widgets = {}, inspector = ui.inspector, part = ui.inspector and ui.inspector.part }
            mod.rows.NumberField({ ctx = ui.ctx, controlWidth = room }, row, { label = data.label, get = data.get,
                set = data.set, min = rule.min, max = rule.max, step = rule.step or 1,
                enabled = function() return P.RuleEnabled(mod.id, rule) == true end })
            P.EditorChips.BindNumberReason(row, mod, rule)
            M.TrackRefresh(ui.ctx, function() P.EditorChips.RefreshNeedsLink(mod, row) end)
            marks[#marks + 1] = { frame = frame, keys = { rule.key } }
            y = y - 28
        end
    end
    return y
end

local function MergedRows(mod, ui, inspector, panel, part, kind, specs, y, width, marks)
    for _, spec in ipairs(specs) do
        local section = mod.rows.SectionId(part, part.groupById[spec.group])
        local row = mod.rows.Build({ ctx = ui.ctx, ui = ui, part = part, scope = kind, parent = panel,
            width = width, sectionId = section }, spec)
        row.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
        for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, inspector) end
        M.TrackRefresh(ui.ctx, function() mod.rows.Refresh(row) end)
        marks[#marks + 1] = { frame = row.frame, keys = spec.keys }
        y = y - row.height
    end
    return y
end

-- `width` is the panel's room right of the content inset (BasicsPanel). A row is as wide as the full list's
-- (EditorAllSettings NewPanel) and its controls take the same room (EditorSettingRows Build: the row less its reset
-- slot and the content inset): both tabs share their left and right edge.
local function HasPreviewEdited(mod, part, kind)
    local registry = mod.registry
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            local record = registry.Setting(key)
            if record and not record.noControl and registry.PreviewEdited(record) then return true end
        end
    end
    return false
end

local function BuildBasics(mod, ui, inspector, kind, panel, width, basics)
    width = math.floor(width + T.indent)
    local part, y, room, marks = inspector.part, -T.spacing.xs, width - P.EditorSettingRows.RESET_SLOT - T.indent, {}
    if #basics.rules > 0 then
        local widgets
        y, widgets = P.BasicsView.Grid(ui.ctx, panel, mod.page, mod.id, basics.rules, y, room, inspector, { columns = 1 })
        for index, widget in ipairs(widgets or {}) do
            local key = widget._msufSuiteKey or (basics.rules[index] and basics.rules[index].key)
            if key then marks[#marks + 1] = { frame = widget, keys = { key } } end
        end
        if widgets and #widgets > 0 then
            M.TrackRefresh(ui.ctx, function() P.EditorChips.RefreshBasicsLinks(mod, inspector, part, widgets) end)
        end
    end
    y = NumberRows(mod, ui, panel, basics.numbers, y, width, room, marks)
    y = MergedRows(mod, ui, inspector, panel, part, kind, basics.merged, y, width, marks)
    if #basics.hostRows > 0 then
        local grid = P.W.SettingsRows(ui.ctx, panel, { x = T.indent, y = y, width = room, columns = 1, rows = basics.hostRows })
        for index, widget in ipairs(grid.list) do
            HM.ExcludeFromSearch(widget, inspector)
            local data = basics.hostRows[index]
            local key = data and (data.registryKey or data.id and ("skin:" .. data.id))
            if key then marks[#marks + 1] = { frame = widget, keys = { key } } end
        end
        y = grid.bottomY
    end
    panel.resetMarks = marks
    panel.rowCount = #basics.keys
    if panel.rowCount == 0 then
        local empty = P.Text(panel, EMPTY_HELP, T.indent, y - 4, room, T.colors.muted)
        y = y - 8 - math.ceil(empty:GetStringHeight() or 14)
    end
    -- The module's link rows of this part (the old page's buttons), adapter.BasicsLinks.
    local links = mod.adapter.BasicsLinks
    if links then y = links(ui, panel, part, kind, y, room) or y end
    if part.row.previewLink then y = P.PreviewFields.Shortcut(mod, panel, part, kind, y, room) end
    if not panel.previewLink and HasPreviewEdited(mod, part, kind) then
        local hint = HM.EditorShell and M.Tr("Position and size are edited in the preview bar.") or "Position and size are edited in the preview above."
        local note = P.Text(panel, hint, T.indent, y - 4, room, T.colors.muted)
        y = y - 8 - math.ceil(note:GetStringHeight() or 14)
    end
    local view = HM.EditorShell
    if view and view.MoreButton then
        local more = view.MoreButton(panel, function() HM.Navigate(mod.inspector.ShowTab, ui, "all") end)
        more:SetPoint("TOPLEFT", panel, "TOPLEFT", T.indent, y - 4)
        y = y - more:GetHeight() - 8
    end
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
        area:SetPoint("TOPLEFT", inspector, "TOPLEFT", BORDER, -BASE_TOP)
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
        local wasOff = inspector.partOff
        PaintHeader(mod, inspector, part, kind, inspector.paintWidth or 0)
        if inspector.partOff ~= wasOff then mod.inspector.RefreshCurrent(ui) end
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
    if inspector.partOff then
        inspector.NotifyPartOff()
        return false
    end
    local all = inspector.tab == "all" and mod.allSettings.Current(ui)
    local frame = all and all.frame or inspector.current
    local box = frame and FirstBox(frame, 1)
    if not box then return false end
    box:SetFocus()
    return true
end

-- The panels are built at the inspector's width (WIDTH, NARROW_WIDTH or 360, as EditorShell.Columns gives it, or
-- a page tab's own). A new width builds the shown one again; the last width's panels stay for a switch back
-- (BasicsPanel.Fit, EditorAllSettings Fit: one search identity per setting). In combat the cached ones stay.
local function FitPanels(mod, ui, inspector)
    local width = math.floor((inspector:GetWidth() or 0) + 0.5)
    if width < 200 or inspector.panelWidth == width or P.Combat() then return end
    P.BasicsPanel.Fit(inspector, width)
    mod.allSettings.Fit(ui, width)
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
    -- Paints (every preview paint calls this) change nothing when the part, scope, tab, width,
    -- font mode and shown home (a reveal can show another home of the part) stay.
    local homes = P.EditorHomes.Of(mod)
    local home = homes and homes.Shown(ui, part)
    if not (force or marked) and inspector.part == part and inspector.kind == kind and inspector.tab == tab
        and inspector.paintWidth == width and inspector.suiteFont == suiteFont and inspector.home == home then return end
    inspector.part, inspector.kind, inspector.tab, inspector.home = part, kind, tab, home
    inspector.paintWidth, inspector.suiteFont = width, suiteFont
    local split = Split(mod, inspector, part, kind)
    inspector.split = split
    inspector.basicsTab:SetShown(split)
    inspector.allTab:SetShown(split)
    if inspector.foldButton then inspector.foldButton:Hide() end
    PaintHeader(mod, inspector, part, kind, width)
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
