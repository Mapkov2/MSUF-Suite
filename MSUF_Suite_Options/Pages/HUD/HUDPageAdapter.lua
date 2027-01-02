local _, P = ...
-- The HUD tabs' shell adapters and preview columns (HUDPage.lua attaches them per tab).
--   P.HUDPageAdapter.For(tab) -> adapter: search words, SelectInPreview (the tab's preview shows the
--     part's element: the HUD sample of that feature, the character window, the experience bar or the
--     Skyriding HUD); on the tabs whose colors paint only with the Custom style (Tracker, Result card,
--     Banner: colorStyle; Experience bar: its Custom style) the "Use <that choice>" chip and the :::
--     note while they wait for it (CONSISTENCY 8: one click, one undo step, nothing flips silently);
--     on Quest Progress the card colors (border, bar background) are unused in the Text only style: the
--     "Use Card style" chip and the ::: note; on the Experience bar what holds its Visibility part (Blocker).
--   P.HUDPagePreview.For(ui, tab) -> spec.preview builder: each HUD feature tab its HUD sample, the
--     Character Panel, the experience bar and the Skyriding HUD their own previews; built on the tab's
--     first visit (ui.hudPreview is the shown HUD sample).
--   P.HUDPageScope.Build(ui, head, anchor): the Character Panel's Own character | Inspect segment in the
--     top bar (CONSISTENCY N8), shown only on that tab.
local Tr = P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Adapter, Preview, Scope = {}, {}, {}
P.HUDPageAdapter, P.HUDPagePreview, P.HUDPageScope = Adapter, Preview, Scope
local HUD_FEATURES = { objectives = true, announcements = true, questProgress = true, afkScreen = true }
local WORDS = {
    afkScreen = "AFK layout clock character sheet armory panorama travel journal corner window timer dimming guild professions equipment",
    objectives = "objective tracker quests mythic plus m+ raid encounter",
    xpBar = "experience bar exp bar xp bar erfahrungsleiste rested",
    characterPanel = "character panel paperdoll inspect reputation currency",
    skyriding = "skyriding dragonriding vigor speed",
    flightTimer = "flight timer taxi route",
    lootToastFilter = "loot notice filtered loot toast",
    hudVisibility = "HUD dimming all dimmed displays",
}

-- Global and cross-tab searches can index HUD settings before any tab has built its shell; a tab's full name
-- (its label before the short tab labels) stays a search word.
for _, tab in ipairs(P.HUDRegistryTabs) do
    local mod = P.EditorRegistry.Modules()[tab.registry]
    local words = (WORDS[tab.registry] and WORDS[tab.registry] .. " " or "") .. tab.name:lower()
    if mod then mod.adapter.Words = function() return words end end
end
------------------------------------------------------------------ previews
local function PreviewWidth(ui)
    local width = math.floor(ui.body:GetWidth() or 0)
    if width < 200 then width = (ui.builder.width or 900) - 24 end
    return math.max(1, P.EditorShell.Columns(width, true).preview)
end

local function Hud(ui, tab, holder, onHeight)
    local id = tab.registry
    local container = PixelLayoutRegion(CreateFrame("Frame", nil, holder))
    container:SetPoint("TOPLEFT", holder)
    container:SetPoint("TOPRIGHT", holder)
    container:SetHeight(262)
    local function Fit(height)
        container:SetHeight(height)
        onHeight(height + (id == "afkScreen" and 218 or 0))
    end
    local preview = P.HUDPreview.Build(ui.ctx, container, math.max(1, PreviewWidth(ui) - 32), id, Fit)
    local shared = { container = container, preview = preview }
    ui.hudPreviews = ui.hudPreviews or {}
    ui.hudPreviews[id] = shared
    local function Show()
        ui.hudPreview = shared
        preview:Select(id)
    end
    holder:SetScript("OnShow", Show)
    Fit(preview.height or 262)
    Show()
end

local function Character(ui, _, holder, onHeight)
    local host = P.CharacterPanelEditor.Build(ui.ctx, holder, onHeight, { scopeOwned = true, initialWidth = PreviewWidth(ui) - 32 })
    ui.characterPreview = host
    host:Show()
    local mod = P.EditorRegistry.Modules().characterPanel
    local scope = mod and P.EditorRegistry.Scope(mod)
    if scope and scope ~= "own" then host:ChooseMode(scope) end
    host:HookScript("OnShow", function() mod.adapter.OnScope(P.EditorRegistry.Scope(mod), ui) end)
end

local function Indicator(ui, tab, holder, onHeight)
    local id = tab.registry
    ui.indicatorPreviews = ui.indicatorPreviews or {}
    local preview = P.HUDIndicatorPreview.Build(ui.ctx, holder, id, PreviewWidth(ui), onHeight)
    ui.indicatorPreviews[id] = preview
    if id == "xpBar" then
        P.LookPage.Stone(preview.stage)
        P.HUDPreview.Tools.SnapDrag(preview.xpEditor.kit, preview.stage)
        preview.snap = P.HUDPreview.Tools.SnapButton(preview.stage)
        preview.snap:SetPoint("BOTTOMRIGHT", -8, 8)
        local hint = P.T.Font(preview.stage, "GameFontNormal", "Click a part to change it", P.T.colors.title, P.T.EditorRole("editorSection"))
        hint:SetPoint("TOPLEFT", 8, -8)
    end
end

local function Feature(ui, tab, holder, onHeight)
    local id = tab.registry
    local mod = P.EditorRegistry.Modules()[id]
    local function Select(key, setting)
        local part = mod.registry.Part(key)
        if not part then return end
        local opts = { show = false, tab = part.checklistParent and "all" or nil }
        if setting then
            local _, home = P.EditorHomes.Of(mod).Place(part, setting)
            opts.listHome = home
        end
        mod.nav.SelectPart(key, opts)
    end
    local preview = P.HUDFeaturePreview.Build(ui.ctx, holder, id, PreviewWidth(ui), Select, onHeight)
    ui.featurePreviews = ui.featurePreviews or {}
    ui.featurePreviews[id] = preview
    holder:HookScript("OnSizeChanged", function(_, width)
        if width and width > 0 then preview:Resize(width) end
    end)
end

local BUILD = { characterPanel = Character, xpBar = Indicator, skyriding = Indicator,
    planningTools = Feature, hudVisibility = Feature, flightTimer = Feature, lootToastFilter = Feature }

function Preview.For(ui, tab)
    local build = HUD_FEATURES[tab.registry] and Hud or BUILD[tab.registry]
    if not build then return nil end
    return function(shell, parent)
        local holder = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
        holder:SetClipsChildren(true)
        build(ui, tab, holder, function(height) P.EditorShell.PreviewHeight(shell, height) end)
        if tab.registry == "announcements" or tab.registry == "objectives" then
            local preview = ui.hudPreviews[tab.registry].preview
            preview.bannerColumn = parent
            P.LookPage.Stone(preview.host)
            preview.hint = P.T.Font(preview.host, "GameFontNormal", "Click a part to change it", P.T.colors.title, P.T.EditorRole("editorSection"))
            preview.hint:SetPoint("TOPLEFT", preview.host, "TOPLEFT", 8, -8)
            local function Resize()
                if preview.host:IsVisible() and not P.Combat() then preview:Layout() end
            end
            parent:HookScript("OnSizeChanged", Resize)
            holder:HookScript("OnShow", Resize)
            Resize()
        end
        if tab.registry == "xpBar" then
            local xp = ui.indicatorPreviews.xpBar
            local function Resize()
                if not xp.stage:IsVisible() or P.Combat() then return end
                local height = math.max(160, math.floor(parent:GetHeight()) - (xp.contentHeight or 0) + xp.height)
                if xp.contentHeight and height ~= xp.height then
                    xp.height, xp.viewport.height = height, height
                    xp.stage:SetHeight(height)
                    xp.toolbar.viewFooter:Layout()
                    xp.Paint()
                end
            end
            parent:HookScript("OnSizeChanged", Resize)
            holder:HookScript("OnShow", Resize)
            Resize()
        end
        return { frame = holder }
    end
end

------------------------------------------------------------------ Custom style
-- The style a tab's colors need: its catalog Look whose other choice paints the skin's colors instead
-- (skinSource: Tracker, Result card, Banner), else the Experience bar's Custom style (its registry gates
-- those colors with requires "look=4"). A Look that writes its preset into the colors (Skyriding) needs
-- none: they paint in every style.
-- The chip names the choice it picks (Tracker and Banner: "Custom colors"; the Experience bar: its Custom style).
local OWN_STYLES = { xpBar = { key = "look", custom = 4, name = "Custom style" } }
local function CustomStyle(id)
    local look = P.catalog[id] and P.catalog[id].look
    if look and look.skinSource then
        local rule = P.catalog[id].rules[look.key]
        local name = rule and rule.choices and rule.choices[look.custom] or "Custom style"
        return { key = look.key, custom = look.custom, keys = look.visualKeys, name = name }
    end
    return OWN_STYLES[id]
end

local function Bound(mod, style, rule)
    if style.keys then return style.keys[rule.key] == true end
    local record = mod.registry.Setting(rule.key)
    local requires = ";" .. (record and record.requires or "") .. ";"
    return requires:find(";" .. style.key .. "=" .. style.custom .. ";", 1, true) ~= nil
end

-- Whether the part's ::: colors wait for the Custom style now (the style is another one).
local function Waiting(id, style, part, scope)
    if P.Get(id, style.key) == style.custom then return false end
    local mod = P.EditorRegistry.Modules()[id]
    for _, rule in ipairs(P.EditorChips.DefaultColors(mod, part, scope) or {}) do
        if Bound(mod, style, rule) then return true end
    end
    return false
end

local function CustomNeed(id)
    local style = CustomStyle(id)
    if not style then return nil end
    local label, note = Tr("Use %s"):format(Tr(style.name)), Tr("Only %s paints these colors."):format(Tr(style.name))
    return { id = "customStyle", label = label, note = note, key = style.key, value = style.custom,
        waiting = function(part, scope) return Waiting(id, style, part, scope) end }
end

------------------------------------------------------------------ Card style
-- Quest Progress: the card colors (background, border, bar background) paint only in the Card and Compact
-- styles; Text only leaves them unused. The catalog rules say so themselves (requiresChoice, Catalog/HUD.lua).
local CARD_STYLE_KEY, CARD_STYLE, TEXT_ONLY = "cardStyle", 1, 3
local CARD_NOT_USED = "Card or Compact shows the background, border, and progress bar track."

-- Whole notice includes both a card background and text accents, which remain visible in Text only.
local function CardColorsUnused(id, part, scope)
    if P.Get(id, CARD_STYLE_KEY) ~= TEXT_ONLY then return false end
    local rules = P.EditorChips.DefaultColors(P.EditorRegistry.Modules()[id], part, scope)
    for _, rule in ipairs(rules or {}) do
        local needs = rule.requiresChoice
        if needs and needs.key == CARD_STYLE_KEY and not needs.values[TEXT_ONLY] then return true end
    end
    return false
end

local function CardNeed(id)
    if id ~= "questProgress" then return nil end
    return { id = "cardStyle", label = "Use Card style", note = CARD_NOT_USED, key = CARD_STYLE_KEY, value = CARD_STYLE,
        waiting = function(part, scope) return CardColorsUnused(id, part, scope) end }
end

------------------------------------------------------------------ style chip
-- The chip that switches to the style the part's colors need, and the ::: note while they wait for it.
local function StyleHooks(adapter, id)
    local need = CustomNeed(id) or CardNeed(id)
    if not need then return end
    local inMore = id == "objectives" or id == "announcements"
    function adapter.Actions(part, scope)
        if not need.waiting(part, scope) then return nil end
        return { { id = need.id, inMore = inMore, label = need.label, tooltip = { need.label, need.note },
            click = function() P.Set(id, need.key, need.value) end, enabled = function() return not P.Combat() end } }
    end
    function adapter.ColorsNote(part, scope) return need.waiting(part, scope) and need.note or nil end
end

------------------------------------------------------------------ adapter
-- A search hit on a geometry key: the tab's preview shows that feature's sample, on the key's element.
local function SelectInPreview(tab)
    return function(partKey, settingKey)
        if P.Combat() or not tab.preview then return false end
        local ui = P.HUDMenu.ui
        local shared = ui.hudPreviews and ui.hudPreviews[tab.registry]
        if HUD_FEATURES[tab.registry] and shared then
            -- The sample that shows the part, its element selected (exact: the handle that edits the key).
            shared.preview.Select(shared.preview, tab.registry)
            return P.HUDPreview.Tools.Show(shared.preview, partKey, settingKey)
        end
        local character = tab.registry == "characterPanel" and ui.characterPreview
        if character then
            if character.Focus then character:Focus(partKey, settingKey) end
            return true
        end
        local feature = ui.featurePreviews and ui.featurePreviews[tab.registry]
        if feature then
            if settingKey and feature:RevealKey(settingKey) then return true end
            return feature:SelectPart(partKey)
        end
        local indicator = ui.indicatorPreviews and ui.indicatorPreviews[tab.registry]
        if indicator and indicator.Focus then indicator.Focus(settingKey, partKey) end
        return indicator ~= nil
    end
end

-- A part row under the pointer marks the part's hit targets with the preview's own hover outline (HUDPreviewGeometry
-- Enter, HUDFeaturePreview tip); leaving clears it. The selected element keeps its selection outline.
local function MarkGeometry(geo, visible, partKey, on)
    if not geo or on and not visible then return end
    for id, button in pairs(geo.buttons) do
        if button.entry and button.entry.part == partKey and id ~= geo.selected and (button:IsShown() or not on) then
            P.PreviewInteraction.Outline(button, on, 1)
        end
    end
end

local function Hover(tab)
    return function(_, partKey, entering)
        local ui, on = P.HUDMenu.ui, entering == true
        local shared = ui and ui.hudPreviews and ui.hudPreviews[tab.registry]
        local indicator = ui and ui.indicatorPreviews and ui.indicatorPreviews[tab.registry]
        local feature = ui and ui.featurePreviews and ui.featurePreviews[tab.registry]
        if shared then return MarkGeometry(shared.preview.geo, shared.preview.host:IsVisible(), partKey, on) end
        if indicator then return MarkGeometry(indicator.geo, indicator.stage:IsVisible(), partKey, on) end
        local target = feature and feature.targets[partKey]
        if target and target ~= feature.handles:Selected() and (target:IsVisible() or not on) then
            P.PreviewInteraction.Outline(target, on)
        end
    end
end

-- The Character Panel's rows of other stores: the skin engine's character rows (AppearanceKit) and the
-- reputation bar's catalog rules, built with their own identity.
local EDITORS = {}
function EDITORS.skin(mod, env, row, spec)
    local data = P.SkinPageKit.CharacterRow(spec.keys[1]:gsub("^skin:", ""))
    if not data then return 0 end
    return mod.rows.PlainRows(env, row, { data }, spec.keys)
end
function EDITORS.foreign(mod, env, row, spec)
    local id, key = spec.keys[1]:match("^(%a+):(.+)$")
    local rule = id and P.catalog[id] and P.catalog[id].rules[key]
    if not rule then return 0 end
    local y, entries = P.RuleGrid(env.ctx, row.frame, mod.page, id, { rule }, 0, env.controlWidth, nil, env.sectionId, 1)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y
end

local function Editors()
    local mod = P.EditorRegistry.Modules().characterPanel
    local list = {}
    for id, build in pairs(EDITORS) do list[id] = function(env, row, spec) return build(mod, env, row, spec) end end
    return list
end

-- The parts list's search finds every HUD tab's settings: the shown tab's hits as usual, then the other tabs'
-- parts and settings under "Other HUD tabs" (path led by the tab; each opens through its own module's
-- navigation, which selects that tab first).
local function OtherTabHit(hit, mod, other)
    local copy = {}
    for key, value in pairs(hit) do copy[key] = value end
    local path = { other.label }
    for _, step in ipairs(type(hit.path) == "table" and hit.path or {}) do path[#path + 1] = step end
    copy.path, copy.hudModule = path, mod
    return copy
end

local function PageSearch(tab)
    local api, modules = {}, P.EditorRegistry.Modules
    function api.Query(text, scope)
        local result = modules()[tab.registry].search.Query(text, scope)
        result.otherKinds = result.otherKinds or {}
        for _, other in ipairs(P.HUDMenu.Tabs()) do
            local mod = other.registry ~= tab.registry and modules()[other.registry]
            local found = mod and mod.search and mod.search.Query(text, P.EditorRegistry.Scope(mod)) or {}
            for _, group in ipairs({ "parts", "settings" }) do
                for _, hit in ipairs(found[group] or {}) do
                    result.otherKinds[#result.otherKinds + 1] = OtherTabHit(hit, mod, other)
                end
            end
        end
        return result
    end
    function api.Open(result)
        local mod = result and result.hudModule or modules()[tab.registry]
        return mod.search.Open(result)
    end
    return api
end

-- Rows that work only in one state say so instead of hiding (UX12 E8, E39).
local function StateHooks(adapter, id)
    if id == "objectives" then
        adapter.PickerArt = P.HUDPreview.Tools.TrackerArt
        local names = { important = "Important", regular = "Quests", scenario = "Scenario, delve",
            endeavors = "Housing", recipes = "Recipes" }
        adapter.PartLabel = function(part) return names[part.key] end
        local labels = { groupQuestsByZone = "Grouped by zone", showQuestLevel = "Show quest level",
            questIconStyle = "Symbols for the quest type", dungeonQuestsOnly = "Dungeon quests only in dungeons",
            groupQuestsByHeader = "Group by zone and dungeon" }
        adapter.Proxy = function(proxy, rule) proxy.label = labels[rule.key] or proxy.label end
    elseif id == "announcements" then
        adapter.tileHeading = "Artwork"
        adapter.GroupHandle = function(_, partKey)
            local ui = P.HUDMenu.ui
            local shared = ui and ui.hudPreviews and ui.hudPreviews.announcements
            local preview = shared and shared.preview
            if preview and preview.handles and preview.texts then return preview.handles, preview.texts[partKey] end
        end
        adapter.Proxy = function(proxy, rule)
            if rule.key == "bannerGleam" then proxy.label = "Moving light beam"
            elseif rule.key == "artOpacity" then proxy.label = "Opacity" end
        end
    elseif id == "skyriding" then
        -- Vigor gem scale sizes Blizzard's gems only: greyed while Vigor appearance is Bars (registry requires).
        adapter.Proxy = function(proxy, rule)
            if rule.key == "gemScale" then proxy.requiresChoice = { key = "vigorDisplay", values = { [2] = true } } end
        end
    elseif id == "flightTimer" then
        -- The plain card is the only layout without a progress bar.
        adapter.Blocker = function(_, part)
            if part.key == "flightBar" and P.Get("flightTimer", "displayStyle") == 1 then return "displayStyle" end
        end
    elseif id == "lootToastFilter" then
        -- Minimum item quality names the qualities in Basics too (HUDLootLists.QualityRow).
        adapter.BasicsRows = { quality = function(key, record)
            return { (P.HUDLootLists.QualityRow(key, record[3])) }
        end }
    end
end

local function AttachCharacterPanelAdapter(adapter)
    adapter.GroupHandle = function(_, partKey)
        local ui = P.HUDMenu.ui
        local handles = ui and P.CharacterPreviewHandles.Of(ui.characterPreview)
        if handles then return handles:GroupHandle(partKey) end
    end
    adapter.shortGlobalLabel = "Whole window"
    P.CharacterPanelFlagRows(P.EditorRegistry.Get("characterPanel"))
    function adapter.HostColor(key)
        local name = key:match("^reputationBar:(.+)$")
        local rule = name and P.catalog.reputationBar.rules[name]
        if rule and rule.color then return P.RuleColorTarget("reputationBar", rule) end
    end
    adapter.Overlays, adapter.Editors = { keyBindings = P.CharacterPanelBindings.Overlay }, Editors()
    for id, build in pairs(P.CharacterPanelEditors.For(P.EditorRegistry.Modules().characterPanel)) do
        adapter.Editors[id] = build
    end
    P.CharacterPanelEditors.Presence(adapter)
    adapter.OnScope = function(scope, page)
        local ui = page or P.HUDMenu.ui
        if ui.characterPreview and ui.characterPreview.ChooseMode then ui.characterPreview:ChooseMode(scope) end
        if ui.scopeBar then ui.scopeBar:Refresh() end
    end
    adapter.Select = function(shell, part, show)
        if P.CharacterPanelLooks.IsActive(shell) then
            P.CharacterPanelLooks.SetActive(shell, false)
        end
        if show and part then adapter.SelectInPreview(part.key) end
        return false
    end
end

-- Every hook reads the HUD page copy on screen (P.HUDMenu.ui): Maximize builds a second copy of the page.
function Adapter.For(tab)
    local search = PageSearch(tab)
    local adapter = { tabLabel = tab.label, SelectInPreview = SelectInPreview(tab), Hover = Hover(tab),
        SearchApi = function() return search end }
    function adapter.Select(_, part, show)
        if show and part then adapter.SelectInPreview(part.key) end
        return false
    end
    -- The view onto a list pick or a search hit (EditorNav opts.view) on the sample tabs (zoom tools and a pan).
    if HUD_FEATURES[tab.registry] then
        function adapter.Focus(_, part)
            local ui = P.HUDMenu.ui
            local shared = ui.hudPreviews and ui.hudPreviews[tab.registry]
            if shared then P.HUDPreview.Tools.Focus(shared.preview, part and part.key) end
        end
    end
    if P.catalog[tab.registry].rules.fontShadowDistance and tab.registry ~= "characterPanel" then
        adapter.Editors = { choice = P.MergedRows.Editors.choice, numberOff = P.MergedRows.Editors.numberOff,
            sliderOff = P.MergedRows.Editors.sliderOff }
        adapter.RowShown = P.MergedRows.RowShown(tab.registry)
    end
    if P.catalog[tab.registry].rules.surfaceDirection or tab.registry == "objectives" then
        adapter.Editors = adapter.Editors or {}
        adapter.Editors.surfaceDirection = P.MergedRows.Editors.surfaceDirection
    end
    StyleHooks(adapter, tab.registry)
    StateHooks(adapter, tab.registry)
    if tab.registry == "xpBar" then
        adapter.GroupHandle = function(_, partKey)
            local ui = P.HUDMenu.ui
            local preview = ui and ui.indicatorPreviews and ui.indicatorPreviews.xpBar
            if preview and preview.xpEditor then return preview.xpEditor.kit, preview.targets[partKey] end
        end
        -- The inspector's Layer chip selects the bar, then opens MSUF's layer overview for it (owner rule 6).
        adapter.LayerOptions = function()
            local ui = P.HUDMenu.ui
            local preview = ui.indicatorPreviews and ui.indicatorPreviews.xpBar
            return preview ~= nil and preview.LayerOptions() or nil
        end
        adapter.OpenLayer = function(_, anchor)
            local ui = P.HUDMenu.ui
            local preview = ui.indicatorPreviews and ui.indicatorPreviews.xpBar
            return preview ~= nil and preview.OpenLayer(anchor)
        end
        -- Visibility holds "Hide at maximum level", which needs Track on Experience (a setting of the whole bar):
        -- the inspector says "Off because: Track ›" and links there.
        adapter.Blocker = function(_, part)
            if part.key == "visibility" and P.Get("xpBar", "track") ~= 1 then return "track" end
        end
    end
    if tab.registry == "characterPanel" then AttachCharacterPanelAdapter(adapter) end
    return adapter
end

------------------------------------------------------------------ Character Panel scope
local SCOPES = { { "own", "Own character" }, { "inspect", "Inspect" } }

function Scope.Build(ui, head, anchor)
    local mod = P.EditorRegistry.Modules().characterPanel
    if not (mod and mod.registry) then return nil end
    local bar = { buttons = {} }
    local previous = anchor
    for index = #SCOPES, 1, -1 do
        local scope, label = SCOPES[index][1], SCOPES[index][2]
        local button = P.T.Button(head, label, 42, 22)
        P.PreviewCanvas.FitToolbarButton(button)
        button:SetPoint("TOPRIGHT", previous, "TOPLEFT", -4, 0)
        P.HM.SkipHistoryCheckpoint(button)
        button:SetScript("OnClick", function()
            if P.Combat() then return end
            mod.adapter.SetScope(scope)
            bar:Refresh()
        end)
        bar.buttons[scope], previous = button, button
    end
    local presets = P.T.Button(head, "Presets", 42, 22)
    P.PreviewCanvas.FitToolbarButton(presets)
    presets:SetPoint("TOPRIGHT", previous, "TOPLEFT", -8, 0)
    P.HM.SkipHistoryCheckpoint(presets)
    presets:SetScript("OnClick", function()
        if P.Combat() then return end
        local shell = ui.shells and ui.shells.characterPanel
        if shell then P.CharacterPanelLooks.SetActive(shell, not P.CharacterPanelLooks.IsActive(shell)) end
    end)
    bar.presets = presets
    function bar:Refresh()
        local shown = ui.selected == "characterPanel"
        local current = P.EditorRegistry.Scope(mod) or "own"
        for scope, button in pairs(self.buttons) do
            button:SetShown(shown)
            if button.SetSelected then button:SetSelected(scope == current) end
            button:SetAlpha(scope == current and 1 or .7)
        end
        local shell = ui.shells and ui.shells.characterPanel
        local looksOn = P.CharacterPanelLooks.IsActive(shell)
        self.presets:SetShown(shown)
        if self.presets.SetSelected then self.presets:SetSelected(looksOn) end
        self.presets:SetAlpha(looksOn and 1 or .7)
    end
    bar:Refresh()
    return bar
end
