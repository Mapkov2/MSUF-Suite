local _, P = ...
-- The inspector right of the nameplate preview: the selected element (or
-- the whole plate when nothing is selected), where it shows, and its basics
-- (NameplatesBasics.lua). The basics are the sections' own rows: the same
-- getters, setters, gates and undo, without a second search identity, so
-- search and exact jumps keep leading to the section. "Open in all settings"
-- shows the complete section.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
-- Every region the inspector creates joins MSUF's pixel-perfect layout.
local PixelLayoutRegion = P.Suite and P.Suite.PixelLayoutRegion or function(region) return region end
local Elements, Basics = P.NameplatesElements, P.NameplatesBasics
local PAGE, ID = "suite_nameplates", "nameplates"
local Inspector = {}
P.NameplatesInspector = Inspector
local PAD, FACTS_TOP, GAP, LABEL, FOOTER = 12, 52, 10, 20, 36
local WHEEL_STEP = 40
local PLATE_HELP = "Pick a part of the preview or a row under Elements to change it. These basics apply to the whole plate."
local EMPTY_HELP = "No basics for this element. Its settings are in all settings."
local ALL_HELP = "Shows every section below the preview and opens this one."
local IDENTITY = { controlId = true, identityKey = true, controlPath = true, classification = true,
    settingKey = true, sectionId = true, historyMode = true, pageKey = true }

local Current = Elements.Current

local function Describe(ui, def, handle)
    local lines = {}
    if not def then return lines, false end
    local key, on = Elements.Presence(ui, def)
    local active = Elements.On(ui, def)
    local locked = Elements.Locked(ui, def)
    local layerOn = ui:LayerOn(def.key)
    local inactive = active and layerOn and (not ui:LayerActive(def.key) or handle and not handle:IsVisible())
    if not active then
        lines[#lines + 1] = Tr("Not on your nameplates. Its settings are kept.")
    elseif not layerOn then
        lines[#lines + 1] = Tr(on and "Hidden in the preview only. Your nameplates still show it." or "Hidden")
    elseif inactive then
        lines[#lines + 1] = Tr("Not shown in this sample.")
    end
    if not key and def.presence then
        lines[#lines + 1] = Tr("A Blizzard setting decides whether it shows. Its settings can take over.")
    end
    if type(locked) == "string" then lines[#lines + 1] = locked end
    local canReveal = inactive and (def.context or def.status or def.highlight)
        and not P.NameplatesEditorLayers.Blocked(ui, def.key)
    return lines, canReveal == true
end

-- The rules as the inspector edits them: a setting that needs an override
-- (a Bars page texture or outline, a font) turns it on itself
-- (rule.autoOverride, NameplateBarTextures / NameplateFonts), so its control
-- is not held back by that override's switch.
local function AutoOverride(rules)
    local proxies = {}
    for index, rule in ipairs(rules) do
        local proxy = setmetatable({ autoOverride = true }, { __index = rule })
        if P.NameplateFonts.TurnsOnItself(rule.key) then proxy.enableKey = false end
        proxies[index] = proxy
    end
    return proxies
end

-- The sections' rows without their search identity.
local function Rows(rules)
    local built = P.RuleRows(PAGE, ID, rules)
    for index, row in ipairs(built.rows) do
        local copy = { catalog = false }
        for field, value in pairs(row) do
            if not IDENTITY[field] then copy[field] = value end
        end
        built.rows[index] = copy
    end
    built.strings = {}
    return built
end

local function Scroll(inspector, offset)
    local visible = inspector.clip:GetHeight() or 0
    local limit = math.max(0, (inspector.contentHeight or 0) - visible)
    inspector.offset = math.max(0, math.min(limit, offset))
    inspector.content:ClearAllPoints()
    inspector.content:SetPoint("TOPLEFT", inspector.clip, "TOPLEFT", 0, inspector.offset)
    inspector.content:SetPoint("TOPRIGHT", inspector.clip, "TOPRIGHT", 0, inspector.offset)
    inspector.content:SetHeight(math.max(1, inspector.contentHeight or 1))
end

-- One panel per list of settings; elements with the same basics share it.
-- Its controls show their values at once (as the Minimap and DataTexts views
-- do): the refreshers the build added to the page run right away, and with
-- every page refresh after that.
local function BuildPanel(ui, rules, hostRows)
    local inspector, ctx = ui.inspector, ui.ctx
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, inspector.content))
    local width = math.max(120, (inspector.clip:GetWidth() or 0) - 26)
    local refreshers = ctx.refreshers or ctx.entry and ctx.entry.refreshers
    local first = refreshers and #refreshers + 1
    rules = AutoOverride(rules)
    local bottom, widgets = -2, {}
    if #rules > 0 then
        local entries
        bottom, entries = P.RuleGrid(ctx, panel, PAGE, ID, rules, -2, width, nil, nil, 1, Rows(rules))
        for _, entry in ipairs(entries) do widgets[#widgets + 1] = entry.widget end
    end
    if hostRows then
        -- MSUF's nameplate font (NameplateFonts.HostRows): host values, no catalog rule.
        local grid = P.W.SettingsRows(ctx, panel, { x = 16, y = bottom, width = width, columns = 1, rows = hostRows })
        for _, widget in ipairs(grid.list) do widgets[#widgets + 1] = widget end
        bottom = grid.bottomY
    end
    -- The panel keeps its own refreshers: a page refresh runs only the shown
    -- panel's (RefreshCurrent), however many element panels were built.
    local own = {}
    if refreshers then
        for index = #refreshers, first, -1 do table.insert(own, 1, table.remove(refreshers, index)) end
        if not inspector.refreshTracked then
            inspector.refreshTracked = true
            local refreshCurrent = function() Inspector.RefreshCurrent(ui) end
            if M.AddRefresher then M.AddRefresher(ctx, refreshCurrent) else refreshers[#refreshers + 1] = refreshCurrent end
        end
    end
    panel.refreshers = own
    for _, refresh in ipairs(own) do refresh() end
    for _, widget in ipairs(widgets) do HM.ExcludeFromSearch(widget, inspector) end
    panel.height = math.ceil(-bottom + 8)
    panel:SetHeight(panel.height)
    return panel
end

local function ShowPanel(ui, rules, signature, hostRows)
    local inspector = ui.inspector
    local panel = signature ~= "" and inspector.panels[signature] or nil
    local built
    if signature ~= "" and not panel and not P.Combat() then
        panel, built = BuildPanel(ui, rules, hostRows), true
        inspector.panels[signature] = panel
    end
    if inspector.current ~= panel then
        if inspector.current then inspector.current:Hide() end
        inspector.current, inspector.offset = panel, 0
        -- A cached panel missed the page refreshes while hidden.
        if panel and not built then Inspector.RefreshCurrent(ui) end
    end
    if panel then
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", inspector.content, "TOPLEFT", 0, 0)
        panel:SetPoint("TOPRIGHT", inspector.content, "TOPRIGHT", 0, 0)
        panel:Show()
    end
    inspector.empty:SetShown(signature == "")
    inspector.contentHeight = panel and panel.height or 0
    Scroll(inspector, inspector.offset or 0)
end

-- The way to the complete section. The selected element's pill on the
-- canvas drops its own Settings button while this one shows.
local function BuildFooter(ui, inspector)
    local button = T.Button(inspector, "Open in all settings", 150, 22)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        if P.Combat() then return end
        -- The first basic setting's exact control; without basics the
        -- element's section (the cast shield has no setting of its own).
        local def, handle = Current(ui)
        -- The whole plate: every section of this plate kind, without leaving it.
        if not def and not handle and ui.workspace then return P.NameplatesWorkspace.Reveal(ui.workspace) end
        local first = inspector.rules and inspector.rules[1]
        if first then
            -- Status settings: this plate kind's own Status icons section.
            if P.OpenNameplateStatusItem(ui.sampleKind, first.key, ui.scope) then return end
            -- A setting only another plate kind's section lists: the element's own
            -- way to its settings below knows this kind's section where it has one.
            if P.NameplatesWorkspace.Lists(ui.workspace, (P.NameplateSearchTarget(first)))
                and P.OpenNameplateSetting(first.key) then return end
        end
        if def and def.key == "castShield" then return P.OpenNameplateCastDetail(ui.sampleKind, "general") end
        if def or handle then return Elements.OpenSettings(ui) end
        P.OpenNameplateSetting("look")
    end)
    button:SetPoint("BOTTOMLEFT", inspector, "BOTTOMLEFT", PAD, 8)
    button:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -PAD, 8)
    if M.AddTooltip then M.AddTooltip(button, "Open in all settings", ALL_HELP, { hook = true }) end
    inspector.allSettings = button
end

local function BuildBasics(inspector)
    inspector.basicsTitle = T.Font(inspector, "GameFontDisableSmall", "", T.colors.muted)
    P.SetTranslatedText(inspector.basicsTitle, Tr("Basics"))
    inspector.basicsTitle:SetJustifyH("LEFT")
    inspector.clip = PixelLayoutRegion(CreateFrame("Frame", nil, inspector))
    inspector.clip:SetClipsChildren(true)
    inspector.clip:EnableMouseWheel(true)
    inspector.clip:SetScript("OnMouseWheel", function(_, delta)
        Scroll(inspector, (inspector.offset or 0) - delta * WHEEL_STEP)
    end)
    inspector.content = PixelLayoutRegion(CreateFrame("Frame", nil, inspector.clip))
    inspector.empty = T.Font(inspector.content, "GameFontDisableSmall", "", T.colors.muted)
    P.SetTranslatedText(inspector.empty, Tr(EMPTY_HELP))
    inspector.empty:SetPoint("TOPLEFT", inspector.content, "TOPLEFT", PAD - 1, -4)
    inspector.empty:SetPoint("TOPRIGHT", inspector.content, "TOPRIGHT", -PAD, -4)
    inspector.empty:SetJustifyH("LEFT")
    inspector.panels = {}
end

function Inspector.Build(ui)
    local inspector = PixelLayoutRegion(CreateFrame("Frame", nil, ui.body, "BackdropTemplate"))
    ui.inspector = inspector
    local chrome = M.PreviewHelpers
    if chrome and chrome.ApplyPreviewChrome then chrome.ApplyPreviewChrome(inspector, "sidebar", T) end
    inspector.swatch = inspector:CreateTexture(nil, "ARTWORK")
    inspector.swatch:SetSize(10, 10)
    inspector.swatch:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD, -14)
    inspector.title = T.Font(inspector, "GameFontNormal", "", T.colors.text, "card")
    inspector.title:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD + 16, -11)
    inspector.title:SetJustifyH("LEFT")
    inspector.title:SetWordWrap(false)
    inspector.group = T.Font(inspector, "GameFontDisableSmall", "", T.colors.muted)
    inspector.group:SetPoint("TOPLEFT", inspector.title, "BOTTOMLEFT", 0, -3)
    inspector.facts = T.Font(inspector, "GameFontHighlightSmall", "", T.colors.text)
    inspector.facts:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD, -FACTS_TOP)
    inspector.facts:SetJustifyH("LEFT")
    inspector.facts:SetSpacing(3)
    inspector.show = T.Button(inspector, "Show in the preview", 120, 22)
    HM.SkipHistoryCheckpoint(inspector.show)
    inspector.show:SetScript("OnClick", function()
        if P.Combat() then return end
        local def, handle = Current(ui)
        local _, canReveal = Describe(ui, def, handle)
        if canReveal then Elements.Inspect(ui, def, true) end
    end)
    inspector.show:Hide()
    BuildBasics(inspector)
    BuildFooter(ui, inspector)
    return inspector
end

-- Title, group and facts; returns the y below them.
local function PaintHeader(ui, inspector, def, handle, width)
    local lines, canReveal
    if def or handle then
        local layer = def and P.NameplatesEditorLayers.Def(def.key)
        local color = layer and layer.color or { 0.3, 0.74, 1 }
        inspector.swatch:SetColorTexture(color[1], color[2], color[3], 1)
        P.SetTranslatedText(inspector.title, Tr(Elements.Label(def, handle)))
        local group = def and Elements.GROUP_TITLE[def.group]
        P.SetTranslatedText(inspector.group, group and Tr(group) or "")
        lines, canReveal = Describe(ui, def, handle)
    else
        local accent = T.colors.accent or T.colors.text
        inspector.swatch:SetColorTexture(accent[1], accent[2], accent[3], 1)
        P.SetTranslatedText(inspector.title, Tr("Whole plate"))
        P.SetTranslatedText(inspector.group, Tr(P.NameplatesWorkspace.Label(ui.scope or ui.sampleKind)))
        lines, canReveal = { Tr(PLATE_HELP) }, false
    end
    inspector.facts:SetText(table.concat(lines, "\n"))
    local y = FACTS_TOP + (#lines > 0 and math.ceil(inspector.facts:GetStringHeight() or 0) or -8)
    inspector.show:SetShown(canReveal)
    if canReveal then
        inspector.show:ClearAllPoints()
        inspector.show:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD, -(y + GAP))
        inspector.show:SetWidth(width)
        y = y + GAP + 22
    end
    return y + GAP
end

-- The shown panel's control values, after a page refresh or when it returns.
function Inspector.RefreshCurrent(ui)
    local panel = ui.inspector and ui.inspector.current
    if not panel or not panel.refreshers then return end
    for _, refresh in ipairs(panel.refreshers) do refresh() end
end

function Inspector.Refresh(ui)
    local inspector = ui.inspector
    if not inspector or not inspector:IsShown() then return end
    local width = (inspector:GetWidth() or 0) - 2 * PAD
    if width < 40 then return end
    inspector.title:SetWidth(width - 16)
    inspector.facts:SetWidth(width)
    local def, handle = Current(ui)
    local y = PaintHeader(ui, inspector, def, handle, width)
    inspector.basicsTitle:ClearAllPoints()
    inspector.basicsTitle:SetPoint("TOPLEFT", inspector, "TOPLEFT", PAD, -y)
    inspector.clip:ClearAllPoints()
    inspector.clip:SetPoint("TOPLEFT", inspector, "TOPLEFT", 1, -(y + LABEL))
    inspector.clip:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -1, FOOTER)
    local rules, signature, hostRows = {}, "", nil
    if def or not handle then
        rules, signature = Basics.Rules(ui, def)
        hostRows = Basics.HostFontRows(def)
        if hostRows then signature = signature .. "+hostFont" end
    end
    inspector.rules = rules
    ShowPanel(ui, rules, signature, hostRows)
end
