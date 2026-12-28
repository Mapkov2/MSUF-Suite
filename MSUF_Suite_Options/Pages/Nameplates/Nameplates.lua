local _, P = ...
local Tr, HM = P.Tr, P.HM
local PAGE, ID = "suite_nameplates", "nameplates"

-- One sentence per section or tab (the sections are specs the page reads for its search and reset keys).
local HELP = {
    neutralBasics = P.Help("A neutral creature that enters combat uses the enemy settings."),
    friendlyNpcBasics = P.Help("In instances the game may restrict styling of friendly NPC plates."),
    enemy = P.Help("Width and height change only the health bar, in pixels; 0 keeps Blizzard's size."),
    friendly = P.Help("Blizzard can forbid changes to friendly plates in instances."),
    enemyPower = P.Help("Shows mana, energy or the current resource under enemy and neutral plates."),
    roleColors = P.Help("Priority: focus, safe tank aggro, threat, tapped, quest, neutral, NPC type."),
    signals = P.Help("Blizzard owns aggro flashes, progressive highlights and soft target icons."),
    decor = P.Help("Frames join aligned bars; detached bars keep separate frames."),
    native = P.Help("Presets and the Blizzard nameplate style and size apply to every type."),
    visibility = P.Help("Set visibility for each unit type and how plates share space."),
    stacking = P.Help("Blizzard shares stacking spacing and motion speed across all nameplate types."),
    distance = P.Help("Blizzard shares distance, fading and screen margins across all nameplate types."),
}

-- Where every nameplate setting shows, in page order: one accordion per
-- entry and, in a tabbed one, one tab (Portrait and Class Resources style).
-- Keys missing on this client are skipped. Colors open from the section's
-- ::: menu; positions stay with the preview and reset with the section whose
-- catalog section `positions` names, or whose `positionElements` names the
-- element (both sides). A key names the setting of the enemy or friendly plate
-- type; NameplatesSectionsLayout.lua gives each plate type its own copy
-- (Registry.Stored). A setting placed nowhere still shows, under More settings.
local ROLE_SWITCHES, ROLE_COLORS = {}, {}
for _, role in ipairs(P.Suite.NameplateStyle.Roles) do
    if role.key ~= "TankMode" then ROLE_SWITCHES[#ROLE_SWITCHES + 1] = "enemy" .. role.key .. "Enabled" end
    ROLE_COLORS[#ROLE_COLORS + 1] = "enemy" .. role.key .. "Color"
end
local ENEMY = { key = "enemy", area = "enemies", title = "Enemy appearance", open = true, positions = "enemy",
  colors = {}, tabs = {
    { id = "bar", label = "Bar", help = "enemy", keys = { "enemyHealthWidthDelta", "enemyHealthHeightDelta",
        "enemyBackdropEnabled", "enemyBackdropAlpha", "enemyBorderEnabled", "enemyBorderSize", "enemyBorderStyle",
        "enemyNativeBorderEnabled" } },
    { id = "frame", label = "Frame and highlights", help = "decor", keys = {
        "enemyOuterFrame", "enemyOuterFrameSize", "enemyShadowEnabled", "enemyGlowEnabled", "enemyGlowMode", "enemyEffectSize" } },
    { id = "target", label = "Target arrows", keys = { "enemyTargetMarker", "enemyTargetLockPulse", "enemyTargetStyle", "enemyTargetLayout",
        "enemyTargetAnchor", "enemyTargetDirection", "enemyTargetMarkerSize", "enemyTargetLockRatio", "enemyTargetHeight",
        "enemyTargetGap", "enemyTargetOutline", "enemyTargetOutlineColor", "enemyTargetOpacity" } },
} }

local function BaseSections()
    return {
        { key = "native", area = "general", title = "Nameplate styling",
          keys = { "enemyLook", "neutralLook", "friendlyLook", "friendlyNpcLook", "nativeStyle", "nativeSize", "targetScaleEnabled", "targetScalePercent", "enemyBarGeometry",
                "enemyPlateSize", "classColors", "playerTitles", "enemyLevelAppearance" } },
        { key = "distance", area = "general", catalog = "distance" },
        ENEMY,
        { key = "castbar", area = "casts", catalog = "castbar", positions = "castbar" },
        { key = "enemyPower", area = "enemies", catalog = "enemyPower", positions = "enemyPower" },
        { key = "roleColors", area = "colors", title = "Enemy color rules", open = true, colors = ROLE_COLORS, tabs = {
            { id = "rules", label = "Rules", help = "roleColors", keys = { "enemyRoleColors", "enemyUnitFrameColors", "enemyColorsInDungeons",
                "enemyColorsOutside", "enemyQuestColors", "enemyTankMode", "enemyPreviewRole" } },
            { id = "types", label = "Types", keys = ROLE_SWITCHES },
        } },
        { key = "signals", area = "colors", title = "Blizzard indicators", positionElements = { "SoftTarget" },
          colors = { "enemyThreatFlashColor", "enemyThreatHighlightColor" }, tabs = {
            { id = "aggro", label = "Aggro", help = "signals", keys = { "threatSignalMode", "threatFlash", "threatHighlight",
                "enemyThreatFlashColorEnabled", "enemyThreatHighlightColorEnabled" } },
            { id = "soft", label = "Soft target", keys = { "softTargetEnemy", "softTargetFriend", "softTargetInteract",
                "softTargetIconGate" } },
        } },
        { key = "friendly", area = "friendly", title = "Friendly appearance", open = true, positions = "friendly",
          tabs = {
            { id = "display", label = "Display", help = "friendly", keys = { "friendlyNamesOnly", "friendlyNameClassColor",
                "friendlyRealm", "friendlyNPCs" } },
            { id = "bar", label = "Bar", keys = { "friendlyHealthWidthDelta", "friendlyHealthHeightDelta",
                "friendlyBackdropEnabled", "friendlyBackdropAlpha", "friendlyBorderEnabled", "friendlyBorderSize",
                "friendlyBorderStyle", "friendlyNativeBorderEnabled" } },
            { id = "frame", label = "Frame and highlights", help = "decor", keys = {
                "friendlyOuterFrame", "friendlyOuterFrameSize", "friendlyShadowEnabled", "friendlyGlowEnabled", "friendlyGlowMode", "friendlyEffectSize" } },
        } },
        -- Blizzard's aura settings are the Buffs and Debuffs tabs of the Auras
        -- workspace (NameplatesAdvancedAuras.lua).
    }
end

local SECTIONS = {}
P.NameplateSections = SECTIONS
local sectionsReady
local function EnsureSections()
    if sectionsReady then return end
    for _, section in ipairs(BaseSections()) do SECTIONS[#SECTIONS + 1] = section end
    P.NameplatesAdvancedAuras.Append(SECTIONS, HELP)
    P.NameplatesExtensions.Append(SECTIONS, HELP)
    P.NameplatesSectionsLayout.Arrange(SECTIONS)
    sectionsReady = true
end

local function IsPositionRule(rule)
    return P.NameplatesStatus.IsOffset(rule.key)
end

-- The catalog rules of a key list that exist on this client.
local function Rules(keys)
    local rules, catalog = {}, P.catalog[ID].rules
    local available = P.catalog[ID].controlAvailable
    for _, key in ipairs(keys or {}) do
        local rule = catalog[key]
        if rule and (not available or available(rule)) and not P.NameplateFonts.OwnsColor(rule) then
            rules[#rules + 1] = rule
        end
    end
    return rules
end

-- The offsets a section's reset restores (SECTIONS: positions, positionElements).
local function PositionKeys(spec)
    local keys = {}
    for _, rule in ipairs(spec.positions and P.SectionRules(ID, spec.positions) or {}) do
        if IsPositionRule(rule) then keys[#keys + 1] = rule.key end
        local override = rule.previewFontSizeOverride
        if override then keys[#keys + 1] = override end
    end
    for _, side in ipairs(spec.positionSide and { spec.positionSide } or { "enemy", "friendly" }) do
        for _, element in ipairs(spec.positionElements or {}) do
            keys[#keys + 1] = side .. element .. "OffsetX"
            keys[#keys + 1] = side .. element .. "OffsetY"
        end
    end
    for key in pairs(spec.statusOffsets or {}) do keys[#keys + 1] = key end
    for _, tab in ipairs(spec.tabs or {}) do
        for _, key in ipairs(tab.keys) do
            local rule = P.catalog[ID].rules[key]
            if rule and rule.previewFontSizeOverride then keys[#keys + 1] = rule.previewFontSizeOverride end
        end
    end
    return keys
end

-- The offsets of Blizzard's aura handles on one plate type (side: enemy or friendly, plate: the type, default
-- the side's own). They sit in the enemy and friendly catalog sections (Catalog/Nameplates.lua AddOffsets);
-- the Buffs and Debuffs tabs of the Auras workspace reset them.
function P.NameplateAuraPositionKeys(side, elements, plate)
    local keys = {}
    for _, element in ipairs(elements) do
        for _, axis in ipairs({ "OffsetX", "OffsetY" }) do
            keys[#keys + 1] = P.NameplatesRegistry.Stored(plate or side, side .. element .. axis)
        end
    end
    return keys
end

-- The tab each tabbed section (the Bars page's Style copies) shows.
local selectedTabs = {}
local function HasColorAction(spec)
    return P.W.OpenContextColors and (spec.styleScope or spec.textCards)
end

local function HasStyleColorsLink(spec)
    return spec.styleScope and (not spec.page or spec.page == PAGE) and HasColorAction(spec)
end

-- Placement, search targets and exact jumps moved to the parts registry
-- (NameplatesRegistry.lua) and NameplatesNav.lua.

local function NamePalette()
    local scope = P.NameplatesWorkspace.Kind()
    if scope == "friendlyNpc" then
        local fonts = P.NameplateFonts
        local color = fonts and fonts.FriendlyNPCColorTarget()
        if color then return {}, nil, function() return { color } end end
    elseif scope == "neutral" then
        return Rules({ "neutralNeutralColor" })
    elseif scope == "enemy" then
        local keys = {}
        for _, role in ipairs(P.Suite.NameplateStyle.Roles) do keys[#keys + 1] = "enemy" .. role.key .. "Color" end
        return Rules(keys)
    end
end

local function RelevantColor(rule) return P.RuleEnabled(ID, rule) end

local function ColorSettings(spec)
    local selected = selectedTabs[spec.key] or spec.tabs[1].id
    if spec.textCards and selected == "name" then return NamePalette() end
    local palette
    for _, tab in ipairs(spec.tabs) do
        if tab.id == "colors" then palette = tab.colorRules end
        if tab.id == selected and tab.colorRules then
            if tab.id == "outline" or tab.id == "textures" then return tab.colorRules, RelevantColor end
            palette = tab.colorRules
            break
        end
    end
    if spec.colors then return Rules(spec.colors) end
    local auraTargets = (spec.styleScope == "enemy" or spec.styleScope == "neutral") and P.NameplatesAuraUI.ColorTargets
    return palette, nil, auraTargets
end

local function ColorsAvailable(rules, enabled)
    if not rules then return false end
    if not enabled then return true end
    for _, rule in ipairs(rules) do
        if enabled(rule) then return true end
    end
    return false
end

local function SectionColors(spec)
    return function(popup)
        local button = P.W.TopButton(popup, "Colors", 250, 24)
        button:SetPoint("TOPLEFT", popup, "TOPLEFT", 14, -76)
        HM.SkipHistoryCheckpoint(button)
        popup:SetHeight(116)
        popup:HookScript("OnShow", function()
            local rules, enabled = ColorSettings(spec)
            button:SetShown(rules ~= nil)
            popup:SetHeight(rules and 116 or 82)
            P.W.SetControlEnabled(button, ColorsAvailable(rules, enabled))
        end)
        button:SetScript("OnClick", function()
            if P.Combat() then return end
            local rules, enabled, extra = ColorSettings(spec)
            if not rules then return end
            popup:Hide()
            P.OpenRuleColors(popup, "Colors", ID, rules, enabled, extra)
        end)
    end
end

local STYLE_COLORS_WIDTH = 118

local function AttachStyleColorsLink(body, spec, sectionId)
    local button = (P.W.TopButton or P.T.Button)(body, "Open Colors", STYLE_COLORS_WIDTH, 24)
    button:SetPoint("TOPRIGHT", body, "TOPRIGHT", -16, -12)
    HM.SkipHistoryCheckpoint(button)
    button:SetScript("OnClick", function()
        if P.Combat() then return end
        local rules, enabled, extra = ColorSettings(spec)
        if ColorsAvailable(rules, enabled) then P.OpenRuleColors(button, "Colors", ID, rules, enabled, extra) end
    end)
    local meta = P.Meta(PAGE, ID, spec.key .. ".colors", "action", sectionId)
    if P.M.RegisterControlMetadata then P.M.RegisterControlMetadata(button, meta, "Colors", "button") end
    return function()
        P.W.SetControlEnabled(button, not P.Combat() and ColorsAvailable(ColorSettings(spec)))
    end
end

-- A search hit selects the rule's lazy tab before the host looks up its control.
local TAB_BODY_TOP = 59

local function Panels(ctx, builder, body, width, spec, sectionId, tabBodyTop)
    local panels, heights, byTab = {}, {}, {}
    local selectItem
    for _, tab in ipairs(spec.tabs) do
        local panel = CreateFrame("Frame", nil, body)
        panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -tabBodyTop())
        panel:SetSize(width + 32, 100)
        panels[tab.id], byTab[tab.id] = panel, tab
    end
    local function Ensure(tabId)
        if heights[tabId] then return end
        local tab, panel = byTab[tabId], panels[tabId]
        if not tab or P.Combat() then return end
        if spec.statusItems and tab.id == "basic" then
            selectItem = P.NameplatesStatus.Basic(ctx, panel, width, spec, tab, sectionId, function(height)
                heights[tabId] = height
                panel:SetHeight(height)
                if (selectedTabs[spec.key] or spec.tabs[1].id) == tabId then
                    P.FinishBody(builder, body, -tabBodyTop() - height)
                end
            end)
            return
        end
        local y = -18
        if tab.help then
            local help = P.Description(panel, HELP[tab.help], 16, y, width, Tr(spec.title))
            y = y - math.max(14, math.ceil(help:GetStringHeight() or 14)) - 12
        end
        if tab.before then y = tab.before(ctx, panel, y, width, sectionId, spec) end
        local entries
        if spec.textCards then
            y, entries = P.NameplatesSectionsLayout.TextCards(ctx, panel, y, width, spec, tab, sectionId)
        elseif spec.castCards then
            y, entries = P.NameplatesSectionsLayout.CastCards(ctx, panel, y, width, tab, sectionId, spec.opacityCards,
                spec.kick and spec.kick(ctx))
        elseif spec.spellPicker and tab.id == "spell" then
            local rules, spellRule = {}, nil
            for _, rule in ipairs(tab.rules) do
                if rule.key == spec.spellPicker then spellRule = rule else rules[#rules + 1] = rule end
            end
            if spellRule then y, entries = P.NameplatesExtensions.RangeSpell(ctx, panel, y, width, sectionId, spellRule) end
            entries = entries or {}
            local rest
            y, rest = P.RuleGrid(ctx, panel, PAGE, ID, rules, y, width, nil, sectionId)
            for _, entry in ipairs(rest) do entries[#entries + 1] = entry end
        else
            y, entries = P.RuleGrid(ctx, panel, spec.page or PAGE, ID, tab.rules, y, width, nil, sectionId)
        end
        for _, entry in ipairs(entries or {}) do
            if entry.widget then
                local scope = P.NameplatesWorkspace.NameOptionScope(entry.rule.key)
                HM.SetSearchTargetPrepare(entry.widget, function()
                    if scope and P.NameplatesWorkspace.Kind() ~= scope then P.NameplatesWorkspace.Open(scope) end
                    spec.select(tab.id)
                end)
            end
        end
        if tab.extra then y = tab.extra(ctx, panel, y, width, sectionId, spec) end
        heights[tabId] = -y + 14
        panel:SetHeight(heights[tabId])
    end
    return panels, heights, Ensure, function(key) if selectItem then selectItem(key) end end
end

local function Tabs(ctx, builder, body, spec, sectionId)
    local width = math.max(240, (HM.GetSectionWidth(body) or builder.width or 720) - 32)
    local tabs
    local function TabBodyTop()
        return TAB_BODY_TOP + (tabs and tabs:GetHeight() - 26 or 0)
    end
    local panels, heights, ensure, selectItem = Panels(ctx, builder, body, width, spec, sectionId, TabBodyTop)
    local values = {}
    for _, tab in ipairs(spec.tabs) do
        values[#values + 1] = { value = tab.id, text = Tr(tab.label) }
    end
    local defaultTab = spec.tabs[1].id
    local function GetTab() return selectedTabs[spec.key] or defaultTab end
    local colorLink = spec.textCards and P.NameplateFonts.AttachColorLink(body, sectionId, spec.key, GetTab)
    local refreshStyleColors = HasStyleColorsLink(spec) and AttachStyleColorsLink(body, spec, sectionId)
    local reservedWidth = refreshStyleColors and STYLE_COLORS_WIDTH + 8 or colorLink and 44 or 0
    local refresh, _, selectTab
    tabs, refresh, _, selectTab = P.W.SegmentTabs(ctx, body, {
        label = "", compact = true, wrap = true, x = 16, y = -12, values = values, frames = panels,
        width = width - reservedWidth,
        defaultTab = defaultTab,
        get = GetTab,
        set = function(tab)
            selectedTabs[spec.key] = tab
            if spec.onTab then spec.onTab(tab) end
        end,
        afterRefresh = function(tab)
            ensure(tab)
            if refreshStyleColors then refreshStyleColors() end
            P.FinishBody(builder, body, -TabBodyTop() - (heights[tab] or 100))
        end,
    })
    local function LayoutPanels()
        local top = TabBodyTop()
        for _, panel in pairs(panels) do
            panel:ClearAllPoints()
            panel:SetPoint("TOPLEFT", body, "TOPLEFT", 0, -top)
        end
        P.FinishBody(builder, body, -top - (heights[selectedTabs[spec.key] or defaultTab] or 100))
    end
    tabs:HookScript("OnSizeChanged", LayoutPanels)
    LayoutPanels()
    P.HideControlTitle(tabs)
    if P.M.RegisterControlMetadata then
        P.M.RegisterControlMetadata(tabs, P.Meta(spec.page or PAGE, ID, spec.key .. ".tabs", "action", sectionId), spec.title, "segment")
    end
    return refresh, selectTab, selectItem
end

-- Tabs build on first open, including when selected by search or preview.
local function TabRules(spec)
    local all = Rules(spec.colors)
    local reset = spec.sharedColors and {} or Rules(spec.colors)
    for _, tab in ipairs(spec.tabs) do
        tab.rules = Rules(tab.keys)
        if tab.colors then
            tab.colorRules = Rules(tab.colors)
            for _, rule in ipairs(tab.colorRules) do
                if not tab.shared then reset[#reset + 1] = rule end
            end
        end
        for _, rule in ipairs(tab.rules) do
            all[#all + 1] = rule
            if (not tab.shared or rule.section == "plateHighlightPatterns") and not rule.key:match("Look$")
                and rule.key ~= spec.sharedGate and not (spec.sharedSettings and spec.sharedSettings[rule.key]) then
                reset[#reset + 1] = rule
            end
        end
    end
    return all, reset
end

local function FlatTabbedSection(ctx, builder, spec, sectionId, all, resetRules, headerSwitch)
    local displayRules = all
    for _, tab in ipairs(spec.tabs) do
        for _, rule in ipairs(tab.colorRules or {}) do displayRules[#displayRules + 1] = rule end
    end
    if spec.sharedSwitch and not headerSwitch then
        displayRules = { P.catalog[ID].rules[spec.switch], unpack(all) }
    end
    local spellRule
    if spec.spellPicker then
        displayRules = { unpack(displayRules) }
        for i, rule in ipairs(displayRules) do
            if rule.key == spec.spellPicker then spellRule = table.remove(displayRules, i) break end
        end
    end
    local function Extra(body, y, width)
        if spellRule then y = P.NameplatesExtensions.RangeSpell(ctx, body, y, width, sectionId, spellRule) end
        if spec.kick then y = spec.kick(ctx)(body, y, width, sectionId) end
        for _, tab in ipairs(spec.tabs) do
            if tab.before then y = tab.before(ctx, body, y, width, sectionId) end
            if tab.extra then y = tab.extra(ctx, body, y, width, sectionId) end
        end
        if spec.textCards then
            local colorLink = P.NameplateFonts.AttachColorLink(body, sectionId, spec.key, nil, y)
            local availableWidth = width - (colorLink and 44 or 0)
            local bottom = P.NameplatesSectionsLayout.TextShortcuts(ctx, body, y, availableWidth, sectionId)
            y = colorLink and math.min(bottom, y - 26) or bottom
        end
        return y
    end
    local reset = PositionKeys(spec)
    if spec.switch and not spec.sharedSwitch then reset[#reset + 1] = spec.switch end
    local body = P.RuleSection(ctx, builder, spec.page or PAGE, ID, sectionId, Tr(spec.title), displayRules,
        { help = HELP[spec.help or spec.tabs[1].help], open = spec.open, resetKeys = reset, resetRules = resetRules, extra = Extra,
          head = P.NameplatesSectionsLayout.Header(ctx, spec, sectionId) })
    spec.select = function() return body end
    return body
end

local function TabbedSection(ctx, builder, spec)
    local page = spec.page or PAGE
    local pageEntry = P.M.cache and P.M.cache[page]
    local sectionId = page .. "_" .. spec.key
    local all, resetRules = TabRules(spec)
    local headerSwitch = P.W.SectionSwitch
    if spec.switch and not headerSwitch then
        local rule = P.catalog[ID].rules[spec.switch]
        if rule then
            if not spec.sharedSwitch then all[#all + 1] = rule end
            table.insert(spec.tabs[1].rules, 1, rule)
        end
    end
    if type(P.W.SegmentTabs) ~= "function" then
        return FlatTabbedSection(ctx, builder, spec, sectionId, all, resetRules, headerSwitch)
    end
    local refresh, selectTab, selectItem
    return P.LazySection(builder, sectionId, Tr(spec.title), spec.open, {
        head = P.NameplatesSectionsLayout.Header(ctx, spec, sectionId),
        content = function(body)
            refresh, selectTab, selectItem = Tabs(ctx, builder, body, spec, sectionId)
            if spec.statusItems then spec.refreshStatusScope = selectItem end
            if not spec.castCards and not HasColorAction(spec) then
                P.AttachRuleColors(body, Tr(spec.title), ID, spec.statusItems and Rules(spec.colors) or all)
            end
        end,
        shell = function(body)
            spec.refreshStatusScope = nil
            spec.select = function(tab, item)
                if P.M.cache and P.M.cache[page] ~= pageEntry then return end
                if P.Combat() then return body end
                if tab then selectedTabs[spec.key] = tab end
                local entry = HM.GetSectionEntry(body)
                local reveal = entry and HM.GetSectionEnsureVisible(entry)
                if reveal then reveal() end
                if entry and entry.SetOpenImmediate and not entry.open then entry.SetOpenImmediate(true) end
                if not selectTab then P.EnsureSectionContent(body) end
                if selectTab and tab then selectTab(tab) end
                if selectItem and (item or tab == "basic") then selectItem(item) end
                return body
            end
            local keys = PositionKeys(spec)
            if spec.switch and not spec.sharedSwitch then keys[#keys + 1] = spec.switch end
            if #resetRules > 0 or #keys > 0 then
                local fontsOwnColors = spec.textCards and P.NameplatesHostOptions.registered
                local colors = not fontsOwnColors and not HasStyleColorsLink(spec)
                    and HasColorAction(spec) and SectionColors(spec)
                local more = P.AttachSectionReset(ctx, body, Tr(spec.title), function()
                    local rules = spec.textCards and P.NameplatesWorkspace.ActiveNameRules(resetRules) or resetRules
                    return P.ResetRules(ID, rules, nil, keys)
                end, nil, colors)
                if colors and more and P.M.RegisterControlMetadata then
                    local meta = P.Meta(page, ID, spec.key .. ".colors", "action", sectionId)
                    P.M.RegisterControlMetadata(more, meta, "Colors", "button")
                end
            end
        end,
        finish = function() refresh() end,
    })
end

P.NameplateStyleSections = {
    sections = SECTIONS, ensure = EnsureSections, build = TabbedSection, rules = TabRules, positionKeys = PositionKeys,
}

local function Build(ctx)
    EnsureSections()
    local builder = P.W.PageBuilder(ctx)
    local Workspace = P.NameplatesWorkspace
    local ui = Workspace.Header(ctx, builder)
    local preview = P.BuildNameplatesPreview(ctx, builder, {}, ui ~= nil)
    -- One editor: parts, inspector and preview (the shared editor shell,
    -- Menu/EditorShell.lua; the preview editor lays out its own columns). The
    -- accordion sections are no longer built; search hits and links go
    -- through NameplatesNav.lua.
    P.EditorShell.Attach(ctx, { module = ID, ui = preview })
    Workspace.Finish(ui, preview)
end

P.RegisterPage({ key = PAGE, label = "Nameplates", title = "Nameplates", build = Build, icon = { 7, 0 },
    nav = "combat", navOrder = 1, canReset = function() return not P.EditorShell.Module(ID).spec.homes end,
    aliases = { "nameplate", "plates", "enemynameplates", "friendlynameplates" } })
