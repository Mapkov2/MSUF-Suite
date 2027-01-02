local _, P = ...
local W, Tr, HM = P.W, P.Tr, P.HM

function P.AttachSectionColors(ctx, body, title, id, rules)
    -- Match the feature grid: settings can be edited while off, subject to their own dependencies.
    local function Enabled(rule) return P.RuleEnabled(id, rule, nil, false, true) end
    local shortcut = P.AttachRuleColors(body, title, id, rules, nil, Enabled)
    if shortcut then
        local function Usable(explain)
            local why
            for _, rule in ipairs(rules) do
                if rule.color and not rule.hidden then
                    local on, reason = P.RuleEnabled(id, rule, nil, explain, true)
                    if on then return true end
                    why = why or reason
                end
            end
            return false, why
        end
        if W.SetControlDisabledReason then
            W.SetControlDisabledReason(shortcut, function() return select(2, Usable(true)) end)
        end
        local function Refresh() W.SetControlEnabled(shortcut, (Usable())) end
        P.M.TrackRefresh(ctx, Refresh)
        Refresh()
    end
    return shortcut
end

-- Cancel reverses the picker write, including the style it selected and the edit marks ResetKeys clears.
function P.BindColorState(target, id, key, enableKey, current)
    target.captureState = function()
        if P.Combat() or not current() then return end
        local spec, config, records = P.catalog[id], P.S.Config(id), P.Suite.DB.suite.moduleLooks
        local values = { [key] = P.Get(id, key) }
        local placeMode = id == "dataTexts" and P.DataTextPlaceModeKey(key)
        local lookKey = not placeMode and spec.look and P.LookKeyOf(spec.look, key)
        if lookKey then values[lookKey] = P.Get(id, lookKey) end
        if spec.rules.classStyle then values.classStyle = P.Get(id, "classStyle") end
        local modeKey = enableKey or placeMode or id == "minimap" and key:match("^(info%a+Box)Color$")
            or id == "announcements" and key == "frameColor" and "frameColorSource"
        if modeKey then values[modeKey] = P.Get(id, modeKey) end
        -- A first Data Bars color turns on its style's own colors and stores the look's over all of them (P.Set).
        local K = id == "dataTexts" and P.DataTextColorKeys(key)
        if K then
            local customKey = K("customColors")
            values[customKey] = P.Get(id, customKey)
            for color in pairs(P.Suite.DataTextPaletteColors) do
                local colorKey = K(color)
                values[colorKey] = config[colorKey] or spec.rules[colorKey].default
            end
        end
        local link = P.LinkedText and P.LinkedText.Find(id, key)
        if link and link.Capture then link:Capture(values, key) end
        local state = P.S.ModuleState(id, false)
        local edited, marks = state and state.edited, {}
        if edited then
            for name in pairs(values) do marks[name] = edited[name] end
        end
        return { values = values, marks = marks, hadEdits = edited ~= nil,
            hadRecords = records ~= nil, record = records and records[id] }
    end
    target.restoreState = function(saved)
        if P.Combat() or not current() or not P.S.ResetKeys(id, saved.values) then return end
        local db, state = P.Suite.DB.suite, P.S.ModuleState(id, false)
        if db.moduleLooks then
            db.moduleLooks[id] = saved.record
            if not saved.hadRecords and not next(db.moduleLooks) then db.moduleLooks = nil end
        end
        if state and state.edited then
            for name, mark in pairs(saved.marks) do state.edited[name] = mark end
            if not saved.hadEdits and not next(state.edited) then state.edited = nil end
        end
        P.Refresh()
    end
end

-- A swatch's Cancel, for the setting it edits as the picker opens.
function P.BindSwatchState(swatch, id, rule, keyFn)
    HM.SetColorState(swatch, function()
        local target = P.RuleColorTarget(id, rule, keyFn)
        local saved = target.captureState()
        return saved and { saved, target.restoreState }
    end, function(_, state) state[2](state[1]) end)
end

function P.SkinColorTarget(skin, row, colorKey)
    local getEpoch = skin.Database and skin.Database.GetHistoryEpoch or P.ColorHistoryEpoch
    local profile, epoch = skin.DB, getEpoch()
    local r, g, b, a = row.get()
    local function Current() return skin.DB == profile and getEpoch() == epoch and not P.Combat() end
    local function Get()
        if Current() then return row.get() end
        return r, g, b, a
    end
    local target = { label = row.label, get = Get,
        set = function(...)
            if Current() then return row.set(...) end
            return false
        end,
        settingKey = row.settingKey, hasOpacity = true,
        getOpacity = function() return select(4, Get()) end }
    if not colorKey and row.id and row.settingKey == "msufsuite.skin.color." .. row.id then colorKey = row.id end
    if colorKey then
        target.skinEngine, target.skinRole = skin, colorKey
        local path = "color." .. colorKey
        target.captureState = function()
            local theme, micro = profile.theme, profile.icons and profile.icons.microMenu
            -- Micro Menu presets mask Custom colors. DetachLook can also clear a pending style.
            local original = skin.MicroColorSources and skin.MicroColorSources[colorKey]
                and { unpack(theme.colors[colorKey]) } or nil
            local priorBar = skin.Theme.MicroPresetBeforeClassColor()
            return { color = { Get() }, original = original, priorBar = priorBar,
                preset = theme.preset, look = theme.look, micro = micro and micro.preset,
                classColor = theme.classColors and theme.classColors[colorKey] == true or false,
                hadEdits = profile.menuEdits ~= nil, edited = profile.menuEdits and profile.menuEdits[path] }
        end
        target.restoreState = function(saved)
            if not Current() then return end
            local c = saved.original or saved.color
            if not skin.Theme.RestoreColor(colorKey, c[1], c[2], c[3], c[4], saved.preset, saved.look, saved.micro,
                saved.classColor, saved.priorBar) then return end
            if profile.menuEdits then
                profile.menuEdits[path] = saved.edited
                if not saved.hadEdits and not next(profile.menuEdits) then profile.menuEdits = nil end
            end
            P.Refresh()
        end
    end
    return target
end

function P.AttachSkinColors(body, title, rows, getEngine)
    getEngine = getEngine or P.SkinPageKit.Engine
    local colorRows = {}
    for _, row in ipairs(rows) do
        if row.kind == "color" then colorRows[#colorRows + 1] = row end
    end
    if #colorRows == 0 or not W.AttachContextColorShortcut then return end
    local shortcut = W.AttachContextColorShortcut(body, {
        title = Tr(title),
        maxTargets = #colorRows,
        getTargets = function()
            local targets, engine = {}, getEngine()
            if not engine then return targets end
            for _, row in ipairs(colorRows) do
                targets[#targets + 1] = P.SkinColorTarget(engine, row)
            end
            return targets
        end,
    })
    if shortcut then
        HM.ReleaseColorShortcut(shortcut)
        for _, row in ipairs(colorRows) do
            if P.Suite.HostBridge.ConsiderOutlineColorShortcut(shortcut, row.settingKey, row.searchLabel or row.label, function()
                local engine = getEngine()
                return engine and P.SkinColorTarget(engine, row)
            end) then break end
        end
    end
end

local function AttachColorDefault(ctx, widget, row)
    if not (widget and row and row.isModified and row.resetDefault) or widget._suiteDefaultHooked then return end
    widget._suiteDefaultHooked = true
    local marker = widget:CreateTexture(nil, "OVERLAY")
    if marker then
        marker:SetColorTexture(0.98, 0.74, 0.26, 1)
        marker:SetWidth(3)
        marker:SetPoint("TOPLEFT", widget, "TOPLEFT", 1, -1)
        marker:SetPoint("BOTTOMLEFT", widget, "BOTTOMLEFT", 1, 1)
    end
    local function Paint() if marker then marker:SetShown(row.isModified() == true) end end
    widget:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local baseClick = widget:GetScript("OnClick")
    widget:SetScript("OnClick", function(self, button, ...)
        if button == "RightButton" then
            if P.Combat() or self.IsEnabled and not self:IsEnabled() then return end
            row.resetDefault()
            Paint()
            return
        end
        if baseClick then baseClick(self, button, ...) end
    end)
    if P.M.AddTooltip and row.label then
        P.M.AddTooltip(widget, row.label, "Right-click resets this color to its default.", { hook = true })
    end
    if ctx then P.M.TrackRefresh(ctx, Paint) end
    Paint()
end

function P.LayoutColorRows(parent, controls, rows, y, width, columns, ctx)
    local gap, height, rowY = 18, 34, {}
    local function Place(i, rowWidth)
        local widget = controls[rows[i].id]
        local label = widget and HM.GetControlTitle(widget)
        if not label then return 0 end
        local cell = math.floor((rowWidth - gap * (columns - 1)) / columns)
        local x = 16 + (i - 1) % columns * (cell + gap)
        label:SetWidth(math.max(36, cell - widget:GetWidth() - 12))
        label:SetJustifyH("LEFT")
        label:ClearAllPoints()
        label:SetPoint("TOPLEFT", parent, "TOPLEFT", x, rowY[i])
        widget:ClearAllPoints()
        widget:SetPoint("TOPRIGHT", parent, "TOPLEFT", x + cell, rowY[i] + 2)
        return math.ceil(label:GetStringHeight() or 0)
    end
    for i, row in ipairs(rows) do
        AttachColorDefault(ctx, controls[row.id], row)
        rowY[i] = y
        height = math.max(height, Place(i, width))
        if i % columns == 0 or i == #rows then
            y, height = y - height - 6, 34
        end
    end
    if ctx and ctx.AddResizeCallback then -- a resize first puts every widget back where the settings grid had placed it
        ctx:AddResizeCallback(function() for i = 1, #rows do Place(i, parent:GetWidth() - 32) end end)
    end
    return y
end

------------------------------------------------------------------ MSUF Colors > Suite
-- Editors expose each color once through the inspector's ::: shortcut, so search finds a single control.
-- The Colors page keeps a note and link for each such module, including Suite skin (colors_suite_skin).
local function PageTitle(pageKey)
    for _, page in ipairs(P.pages) do
        if page.key == pageKey then return page.title end
    end
    return pageKey
end

-- A cached editor can be hidden. Open its page before choosing the first part with colors.
local function EditIn(id)
    if P.Combat() then return false end
    local mod = P.EditorShell.Ensure(P.EditorRegistry.Module(id))
    if P.M.activeKey ~= mod.page and not P.M.SelectPage(mod.page) then return false end
    local ui = mod.nav.Ui(true)
    if not (ui and ui.inspector) then return false end
    -- A homes page: the first section with colors opens, its heading's ::: (or its color row) flashing.
    local homes = P.EditorHomes.Of(mod)
    for _, scope in ipairs(homes and mod.registry.Scopes() or {}) do
        for _, home in ipairs(homes.List()) do
            for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont())) do
                local key = group.dotColors and group.dotColors.keys[1]
                for _, spec in ipairs(key and {} or group.plan) do
                    if spec.editor == "homeColor" and spec.keys[1] then key = key or spec.keys[1] end
                end
                if key then return mod.nav.Reveal(key, { kind = scope }) end
            end
        end
    end
    for _, scope in ipairs(homes and {} or mod.registry.Scopes()) do
        for _, part in ipairs(mod.registry.PartsFor(scope)) do
            if P.EditorChips.Offer(mod, ui.inspector, part, scope).colors then
                mod.nav.SelectPart(part.key, { kind = scope })
                return P.EditorChips.Flash(ui.inspector, "colors")
            end
        end
    end
    return mod.nav.SelectPart(nil)
end

-- reset: the section's Reset (its "..."), as the color section had it.
function P.EditorColorsNote(ctx, b, id, sectionId, title, reset, open)
    local page = PageTitle(P.EditorRegistry.Module(id).page)
    title = Tr(title or P.catalog[id].title)
    -- The button's search identity keeps the old notes' ids (action.editInChat, action.editInDamageMeter).
    local action = "action.editIn" .. page:gsub("(%a)(%w*)", function(first, rest) return first:upper() .. rest end):gsub("%s", "")
    P.LazySection(b, sectionId, title, open or false, {
        content = function(body)
            local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
            local note = P.Text(body, "", 16, -18, width)
            P.SetTranslatedText(note,
                Tr("These colors are with their parts on the %s page: select a part, then the three dots (:::) in its header.")
                    :format(Tr(page)))
            local y = -18 - math.max(14, math.ceil(note:GetStringHeight() or 14)) - 14
            local button = P.Button(ctx, body, "", 16, y, math.min(width, 240), function() EditIn(id) end, nil,
                P.Meta("colors", id, action, "action", sectionId))
            P.SetButtonText(button, Tr("Edit in %s"):format(Tr(page)))
            return y - 40
        end,
        shell = reset and function(section) P.AttachSectionReset(ctx, section, title, reset) end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

-- The Skin palette's reset: the engine loads on demand (never in combat); one undo step.
local function ResetSkinColors()
    local Kit = P.SkinPageKit
    local skin = Kit and Kit.Engine and Kit.Engine()
    if not skin then return false end
    return Kit.Change(skin, "Reset Suite skin colors", "colors.reset", function()
        skin.Theme.ResetColors()
        return true
    end)
end

local function SkinColorsProvider()
    local Kit = P.SkinPageKit
    local skin = Kit and Kit.Engine and Kit.Engine()
    if not skin and not P.Combat() then
        P.Suite.Skin.EnsureEngine()
        skin = Kit and Kit.Engine and Kit.Engine()
    end
    if not (skin and skin.addonName == "MSUF_Suite_Skin" and skin.Theme and skin.ColorOrder) then return nil end
    return skin
end

local function SkinColorRow(skin, entry)
    local key = entry[1]
    local label = skin.SourceText(entry[2])
    local Kit = P.SkinPageKit
    local row = {
        id = "skin." .. key, skinRole = key,
        kind = "color",
        label = Tr(label),
        hasOpacity = true,
        get = function()
            local color = skin.Theme.GetColorTable(key)
            return color[1], color[2], color[3], color[4]
        end,
        set = function(r, g, blue, alpha)
            if Kit and Kit.Change then
                Kit.Change(skin, label, "color." .. key, function()
                    return skin.Theme.SetColor(key, r, g, blue, alpha)
                end)
                return
            end
            skin.Theme.SetColor(key, r, g, blue, alpha)
            P.Refresh()
        end,
        settingKey = "msufsuite.skin." .. key,
        sectionId = "colors_suite_skin",
    }
    row.getColorTargets = function() return { P.SkinColorTarget(skin, row) } end
    return row
end

local function AddPreviewLink(ctx, parent, editorId, sectionId, y, width, tabReset)
    local x, nextY = 16, y
    local spec = editorId == "skinning" and P.EditorRegistry.Module("skinning") or P.EditorRegistry.Get(editorId)
    if spec then
        local page = PageTitle(spec.page)
        local action = "action.editIn"
            .. page:gsub("(%a)(%w*)", function(first, rest) return first:upper() .. rest end):gsub("%s", "")
        local btnW = math.min(tabReset and math.floor((width - 8) / 2) or width, 240)
        local button = P.Button(ctx, parent, "", x, y - 4, btnW, function() EditIn(editorId) end, nil,
            P.Meta("colors", editorId, action, "action", sectionId), { height = 24 })
        P.SetButtonText(button, Tr("Open %s preview"):format(Tr(page)))
        button._msufSuitePreviewEditor = editorId
        x = x + btnW + 8
        nextY = y - 34
    end
    if tabReset then
        local resetW = math.min(width - (x - 16), 180)
        if resetW < 110 then x, nextY, resetW = 16, nextY - 4, math.min(width, 180) end
        local resetBtn = P.Button(ctx, parent, "Reset this tab", x, (nextY == y and y or nextY + 34) - 4, resetW, function()
            if P.Combat() then return end
            P.Confirm("colors-reset-tab-" .. tabReset.key, tabReset.question, tabReset.run, Tr("Reset"), Tr("Cancel"))
        end, nil, nil, { height = 24 })
        if resetBtn and P.M.AddTooltip then
            P.M.AddTooltip(resetBtn, "Reset this tab", tabReset.question, { hook = true })
        end
        nextY = math.min(nextY, y - 34)
    end
    return nextY
end

local function AddModuleJumpLink(ctx, parent, id, y, width)
    local label = Tr("Open %s"):format(Tr(P.catalog[id].title))
    local btn = P.Button(ctx, parent, "", 16, y - 2, math.min(width, 240), function()
        if not P.Combat() then P.Suite.Menu.FocusQualityOfLifeModule(id) end
    end, nil, nil, { height = 22 })
    P.SetButtonText(btn, label)
    return y - 30
end

-- MSUF Colors > Suite skin: live RGBA palette synced with the Skinning editor; loads the engine on open.
function P.BuildSkinColors(ctx, b, open)
    local title = Tr("Suite skin")
    P.LazySection(b, "colors_suite_skin", title, open or false, {
        content = function(body)
            local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
            local skin = SkinColorsProvider()
            if not skin then
                local note = P.Text(body, "", 16, -16, width, P.T.colors and P.T.colors.muted)
                P.SetTranslatedText(note, Tr("Turn on the Skinning add-on to edit Suite skin colors."))
                local y = -16 - math.max(14, math.ceil(note:GetStringHeight() or 14)) - 12
                return AddPreviewLink(ctx, body, "skinning", "colors_suite_skin", y, width)
            end
            local rows = {}
            for _, entry in ipairs(skin.ColorOrder) do rows[#rows + 1] = SkinColorRow(skin, entry) end
            local cols = width >= 560 and 2 or 1
            local grid = W.SettingsRows(ctx, body, { x = 16, y = -16, width = width, columns = cols, rows = rows })
            for _, row in ipairs(rows) do
                local key, widget = row.skinRole, grid.controls[row.id]
                if widget then
                    P.SkinColorFocus.Bind(widget, skin, key, row.label)
                    widget:SetScript("OnClick", function(self)
                        if P.Combat() or not self:IsEnabled() then return end
                        local target = P.SkinColorTarget(skin, row, key)
                        P.SkinColorFocus.Open(self, { title = row.label, maxTargets = 1 }, { target })
                    end)
                end
            end
            local y = P.LayoutColorRows(body, grid.controls, rows, -16, width, cols, ctx)
            return AddPreviewLink(ctx, body, "skinning", "colors_suite_skin", y - 4, width)
        end,
        shell = function(section) P.AttachSectionReset(ctx, section, title, ResetSkinColors) end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

local PRIMARY_MODULES = {
    "actionbars", "minimap", "nameplates", "chat", "damageMeter",
    "bags", "dataTexts", "cooldownManager", "buffReminders",
}
local HUD_MODULES = {
    "characterPanel", "objectives", "announcements", "xpBar",
    "skyriding", "flightTimer", "questProgress",
}
local QOL_GROUPS = {
    { id = "combat", label = "Combat text and alerts",
        modules = { "floatingCombatText", "selfCombatText", "procAlerts", "castEnhancements" } },
    { id = "indicators", label = "Tracking and indicators",
        modules = { "combatStatsHUD", "enemyCastStack", "actionTracker", "playerAuras", "targetDistance", "glimmer" } },
    { id = "navigation", label = "Navigation and cursor",
        modules = { "navigation", "navigationHUD", "cursorEffects" } },
}
local CLAIMED_MODULES = {}
for _, id in ipairs(PRIMARY_MODULES) do CLAIMED_MODULES[id] = true end
for _, id in ipairs(HUD_MODULES) do CLAIMED_MODULES[id] = true end
for _, group in ipairs(QOL_GROUPS) do
    for _, id in ipairs(group.modules) do CLAIMED_MODULES[id] = true end
end

local function ModuleAvailable(id)
    if not P.catalog[id] then return false end
    return not P.Available or P.Available(id) == true
end

local function HasStaticColors(id)
    local spec = P.catalog[id]
    for _, rule in ipairs(spec and spec.controls or {}) do
        if rule.color and not rule.hidden then return true end
    end
    return false
end

local function ModuleColorRules(id)
    local colors = {}
    for _, rule in ipairs(P.ModuleControls(id)) do
        if rule.color and not rule.hidden then colors[#colors + 1] = P.Suite.CopyRule(rule) end
    end
    return colors
end

local function ResetModuleColors(id)
    local colors = ModuleColorRules(id)
    if #colors == 0 then return false end
    return P.ResetRules(id, colors)
end

local function ResetColorModules(sectionId, moduleIds)
    if P.Combat() then return false end
    local changed = false
    local ok = P.WithHistory("Reset section", "suite:" .. sectionId .. ".section-reset", function()
        for _, id in ipairs(moduleIds) do
            local values = P.CollectResetValues(id, ModuleColorRules(id))
            if next(values) and P.S.ResetKeys(id, values) then changed = true end
        end
        return changed
    end)
    if ok then P.Refresh() end
    return ok == true
end

local function AddSubheading(parent, text, y, width, divider)
    if divider and parent.CreateTexture then
        local line = parent:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 1, 1, 0.08)
        line:SetHeight(1)
        line:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y - 2)
        line:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -16, y - 2)
        y = y - 14
    end
    local accent = P.T.colors and (P.T.colors.accent or P.T.colors.text)
    local heading = P.Text(parent, "", 16, y, width, accent, "section")
    P.SetTranslatedText(heading, text)
    return y - math.max(18, math.ceil(heading:GetStringHeight() or 18)) - 6
end

local function GroupBySection(rules, defaultTitle)
    local order, buckets = {}, {}
    for _, rule in ipairs(rules) do
        local name = rule.sectionTitle or defaultTitle or ""
        if name == "bubbles" then name = "Speech bubbles" end
        if not buckets[name] then
            order[#order + 1] = name
            buckets[name] = {}
        end
        buckets[name][#buckets[name] + 1] = rule
    end
    return order, buckets
end

local function RenderRuleBuckets(ctx, parent, id, rules, sectionId, y, width, showSingleHeading)
    local order, buckets = GroupBySection(rules, P.catalog[id].title)
    local titled = showSingleHeading or #order > 1
    for index, name in ipairs(order) do
        if titled and name ~= "" then
            y = AddSubheading(parent, Tr(name), y, width, index > 1)
        end
        y = P.RuleGrid(ctx, parent, "colors", id, buckets[name], y, width, nil, sectionId) - 6
    end
    return y
end

-- Tabbed body inside a lazy accordion: each sub-tab builds lazily on its first visit and auto-sizes the card.
local function BuildTabbedBody(ctx, b, body, tabs, state)
    local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
    if #tabs == 1 or not W.SegmentTabs then
        local y = -16
        for index, tab in ipairs(tabs) do
            if index > 1 then y = AddSubheading(body, tab.translated and tab.label or Tr(tab.label), y, width, true) end
            y = tab.build(body, width, y)
        end
        return y
    end
    local panels, heights, built, values, tabById = {}, {}, {}, {}, {}
    for _, tab in ipairs(tabs) do
        local panel = CreateFrame("Frame", nil, body)
        panel:SetSize(width + 32, 60)
        panel:Hide()
        panels[tab.id], tabById[tab.id] = panel, tab
        values[#values + 1] = { value = tab.id, text = tab.translated and tab.label or Tr(tab.label) }
    end
    local segment
    local function PanelTop()
        local segH = segment and segment:GetHeight() or 26
        return -14 - math.max(26, math.ceil(segH)) - 10
    end
    local function EnsureTab(tabId)
        local tab = tabById[tabId] or tabs[1]
        local panel = panels[tab.id]
        if not built[tab.id] then
            built[tab.id] = true
            local bottomY = tab.build(panel, panel:GetWidth() - 32, -4) -- a resize may have changed it since the section was built
            heights[tab.id] = math.max(36, -bottomY + 8)
            panel:SetHeight(heights[tab.id])
        end
        return tab, panel
    end
    local function LayoutActive(tabId)
        local tab, panel = EnsureTab(tabId)
        local top = PanelTop()
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, top)
        P.FinishBody(b, body, top - heights[tab.id])
    end
    local refresh
    segment, refresh = W.SegmentTabs(ctx, body, {
        label = "", compact = true, wrap = true, values = values, width = width, frames = panels,
        defaultTab = tabs[1].id,
        get = function() return state.tab end,
        set = function(tab)
            state.tab = tab
            EnsureTab(tab)
        end,
        afterRefresh = LayoutActive,
        x = 16, y = 10,
    })
    P.HideControlTitle(segment)
    if segment and segment.HookScript then
        segment:HookScript("OnSizeChanged", function()
            LayoutActive(state.tab or tabs[1].id)
        end)
    end
    refresh()
    return PanelTop() - (heights[state.tab or tabs[1].id] or 60)
end

local function PartitionRules(rules, specs, classify)
    local buckets, out = {}, {}
    for _, rule in ipairs(rules) do
        local key = classify(rule)
        buckets[key] = buckets[key] or {}
        buckets[key][#buckets[key] + 1] = rule
    end
    for _, spec in ipairs(specs) do
        if buckets[spec.id] and #buckets[spec.id] > 0 then
            out[#out + 1] = { id = spec.id, label = spec.label, rules = buckets[spec.id] }
        end
    end
    return out
end

local MINIMAP_FRAME_SECTIONS = {
    ["Group finder"] = true, ["Shape, border and shadow"] = true, ["Decorative border"] = true,
    ["Outer glow"] = true, ["Background plate"] = true,
}

local function ModuleSubTabs(id, rules)
    if id == "actionbars" then
        return PartitionRules(rules, { { id = "general", label = "General" }, { id = "bars", label = "Bars" } },
            function(rule)
                local sec = rule.sectionTitle or ""
                return (sec == "Button appearance" or sec == "Cooldowns and states" or sec == "Text") and "general" or "bars"
            end)
    elseif id == "minimap" then
        return PartitionRules(rules, { { id = "frame", label = "Map and frame" }, { id = "texts", label = "Info texts" } },
            function(rule) return MINIMAP_FRAME_SECTIONS[rule.sectionTitle or ""] and "frame" or "texts" end)
    elseif id == "chat" then
        return PartitionRules(rules, { { id = "window", label = "Chat window" }, { id = "bubbles", label = "Speech bubbles" } },
            function(rule)
                return (rule.section == "bubbles" or rule.sectionTitle == "Speech bubbles") and "bubbles" or "window"
            end)
    elseif id == "nameplates" then
        return PartitionRules(rules, {
            { id = "shared", label = "Shared" }, { id = "enemy", label = "Enemy" },
            { id = "neutral", label = "Neutral" }, { id = "friendly", label = "Friendly" },
            { id = "friendlyNpc", label = "Friendly NPC" }, { id = "auras", label = "Auras" },
        }, function(rule)
            local sec = rule.sectionTitle or ""
            if sec == "Shared aura appearance" then return "auras" end
            if sec:sub(1, 12) == "Friendly NPC" then return "friendlyNpc" end
            if sec:sub(1, 8) == "Friendly" then return "friendly" end
            if sec:sub(1, 7) == "Neutral" then return "neutral" end
            if sec:sub(1, 5) == "Enemy" then return "enemy" end
            return "shared"
        end)
    elseif id == "cooldownManager" then
        return PartitionRules(rules, {
            { id = "general", label = "General" }, { id = "ess", label = "Essential" },
            { id = "uti", label = "Utility" }, { id = "def", label = "Defensives" },
            { id = "ext", label = "Potions" }, { id = "buf", label = "Buffs" },
            { id = "custom", label = "Custom bars" },
        }, function(rule)
            local slot = rule.slot
            if slot == "ess" or slot == "uti" or slot == "def" or slot == "ext" then return slot end
            if slot == "buf" or slot == "bar" then return "buf" end
            if slot and slot:sub(1, 1) == "c" then return "custom" end
            return "general"
        end)
    elseif id == "dataTexts" then
        local order, buckets, labels, config = {}, {}, {}, P.S.Config(id)
        local tabs = {}
        for _, rule in ipairs(rules) do
            local bar = rule.key:match("^bar(%d+)")
            local tabId = bar and ("bar" .. bar) or "shared"
            if not buckets[tabId] then
                order[#order + 1] = tabId
                buckets[tabId] = {}
                if bar then
                    local index, key = tonumber(bar), tabId .. "Name"
                    tabs[#tabs + 1] = { bar = index, key = key, name = config[key] }
                    labels[tabId] = P.Suite.DataTextBarName(config, index)
                else
                    labels[tabId] = Tr("Shared")
                end
            end
            buckets[tabId][#buckets[tabId] + 1] = rule
        end
        P.DataTextPage.colorTabs = tabs
        local out = {}
        for _, tabId in ipairs(order) do
            out[#out + 1] = { id = tabId, label = labels[tabId], translated = true, rules = buckets[tabId] }
        end
        return out
    end
end

local function BuildModuleColorSection(ctx, b, id, open)
    local sectionId, title = "colors_suite_" .. id, Tr(P.catalog[id].title)
    local state = {}
    P.LazySection(b, sectionId, title, open or false, {
        content = function(body)
            local rules = ModuleColorRules(id)
            if #rules == 0 then return -16 end
            local sub = ModuleSubTabs(id, rules)
            if sub and #sub > 1 then
                local tabs = {}
                for _, part in ipairs(sub) do
                    local partName = part.translated and part.label or Tr(part.label)
                    local tabReset = {
                        key = id .. "_" .. part.id,
                        question = Tr("Reset %s colors to defaults?"):format(partName),
                        run = function() P.ResetRules(id, part.rules) end,
                    }
                    tabs[#tabs + 1] = {
                        id = part.id, label = part.label, translated = part.translated,
                        build = function(panel, width, y)
                            y = RenderRuleBuckets(ctx, panel, id, part.rules, sectionId, y, width, false)
                            return AddPreviewLink(ctx, panel, id, sectionId, y, width, tabReset)
                        end,
                    }
                end
                return BuildTabbedBody(ctx, b, body, tabs, state)
            end
            local width = math.max(240, (HM.GetSectionWidth(body) or b.width or 720) - 32)
            local y = RenderRuleBuckets(ctx, body, id, rules, sectionId, -16, width, false)
            return AddPreviewLink(ctx, body, id, sectionId, y, width)
        end,
        shell = function(section) P.AttachSectionReset(ctx, section, title, function() return ResetModuleColors(id) end) end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

local function BuildHudColorsSection(ctx, b, moduleIds)
    local sectionId, title, state = "colors_suite_hud", Tr("HUD"), {}
    P.LazySection(b, sectionId, title, false, {
        content = function(body)
            local tabs = {}
            for _, id in ipairs(moduleIds) do
                local tabReset = {
                    key = "hud_" .. id,
                    question = Tr("Reset %s colors to defaults?"):format(Tr(P.catalog[id].title)),
                    run = function() ResetModuleColors(id) end,
                }
                tabs[#tabs + 1] = {
                    id = id, label = P.catalog[id].title,
                    build = function(panel, width, y)
                        local rules = ModuleColorRules(id)
                        y = RenderRuleBuckets(ctx, panel, id, rules, sectionId, y, width, false)
                        return AddPreviewLink(ctx, panel, id, sectionId, y, width, tabReset)
                    end,
                }
            end
            return BuildTabbedBody(ctx, b, body, tabs, state)
        end,
        shell = function(section)
            P.AttachSectionReset(ctx, section, title, function() return ResetColorModules(sectionId, moduleIds) end)
        end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

local function BuildQolColorsSection(ctx, b, groups, allIds)
    local sectionId, title, state = "colors_suite_qol", Tr("Gameplay and QoL"), {}
    P.LazySection(b, sectionId, title, false, {
        content = function(body)
            local tabs = {}
            for _, group in ipairs(groups) do
                local tabReset = {
                    key = "qol_" .. group.id,
                    question = Tr("Reset %s colors to defaults?"):format(Tr(group.label)),
                    run = function() ResetColorModules(sectionId .. "_" .. group.id, group.members) end,
                }
                tabs[#tabs + 1] = {
                    id = group.id, label = group.label,
                    build = function(panel, width, y)
                        for index, id in ipairs(group.members) do
                            local rules = ModuleColorRules(id)
                            if #rules > 0 then
                                y = AddSubheading(panel, Tr(P.catalog[id].title), y, width, index > 1)
                                y = P.RuleGrid(ctx, panel, "colors", id, rules, y, width, nil, sectionId) - 4
                                y = AddModuleJumpLink(ctx, panel, id, y, width) - 4
                            end
                        end
                        return AddPreviewLink(ctx, panel, nil, sectionId, y, width, tabReset)
                    end,
                }
            end
            return BuildTabbedBody(ctx, b, body, tabs, state)
        end,
        shell = function(section)
            P.AttachSectionReset(ctx, section, title, function() return ResetColorModules(sectionId, allIds) end)
        end,
        finish = function(section, y) P.FinishBody(b, section, y) end,
    })
end

function P.BuildColorsCategory(ctx, b, id)
    if not ctx.suiteColorsAvailabilityTracked then
        ctx.suiteColorsAvailabilityTracked = true
        P.M.TrackRefresh(ctx, P.ForgetAvailability)
    end
    if id then
        if id == "skin" then return P.BuildSkinColors(ctx, b, true) end
        if ModuleAvailable(id) and HasStaticColors(id) then BuildModuleColorSection(ctx, b, id, true) end
        return
    end
    local present, extra = {}, {}
    for _, moduleId in ipairs(P.order) do
        if ModuleAvailable(moduleId) and HasStaticColors(moduleId) then
            present[moduleId] = true
            if not CLAIMED_MODULES[moduleId] then extra[#extra + 1] = moduleId end
        end
    end
    P.BuildSkinColors(ctx, b, false)
    for _, moduleId in ipairs(PRIMARY_MODULES) do
        if present[moduleId] then BuildModuleColorSection(ctx, b, moduleId, false) end
    end
    local hudIds = {}
    for _, moduleId in ipairs(HUD_MODULES) do
        if present[moduleId] then hudIds[#hudIds + 1] = moduleId end
    end
    if #hudIds > 0 then BuildHudColorsSection(ctx, b, hudIds) end
    local qolGroups, qolIds = {}, {}
    for _, group in ipairs(QOL_GROUPS) do
        local members = {}
        for _, moduleId in ipairs(group.modules) do
            if present[moduleId] then
                members[#members + 1] = moduleId
                qolIds[#qolIds + 1] = moduleId
            end
        end
        if #members > 0 then qolGroups[#qolGroups + 1] = { id = group.id, label = group.label, members = members } end
    end
    if #qolGroups > 0 then BuildQolColorsSection(ctx, b, qolGroups, qolIds) end
    for _, moduleId in ipairs(extra) do BuildModuleColorSection(ctx, b, moduleId, false) end
end
