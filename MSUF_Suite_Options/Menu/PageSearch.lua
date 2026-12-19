local _, P = ...
-- Accordion pages supply their sections, rules and exact control identities. The editor list owns the
-- field, result rows, cursor, scroll and shortcuts. The index is built on the first query.
local M, W, Tr = P.M, P.W, P.Tr
local List, Find = P.ElementList, P.EditorSearch
local PageSearch = {}
P.PageSearch = PageSearch

local SCOPE, NONE = "page", {}
local HINT, COUNT, EMPTY = "Search this page", "%d sections \194\183 %d settings", "No setting matches."
-- The strip: its height and the field's place in it; the popup: how far it stands over the page.
local STRIP_HEIGHT, STRIP_GAP, FIELD_TOP, FIELD_HEIGHT, FIELD_INSET = 44, 4, 10, 24, 16
local POPUP_LEVEL, POPUP_GAP, POPUP_TOP, POPUP_FOOT = 300, 2, 4, 8
local POPUP_MIN, POPUP_MAX, POPUP_DEFAULT = 160, 640, 380
local TIERS = 5

------------------------------------------------------------------ index
-- A record the shared ranking reads: the name in both languages and the words it is found by.
local function Record(label, words)
    local fold, english = Find.Fold(Tr(label)), Find.Fold(label)
    local names = " " .. fold .. " " .. english .. " "
    return { fold = fold, foldEnglish = english, words = names, hay = names .. Find.Fold(words) .. " " }
end

local function SettingRecord(section, rule)
    local label = rule == section.switch and "Enable" or rule.label
    local words = { section.title, Tr(section.title), section.words or "", rule.key, rule.label, Tr(rule.label), rule.words }
    if rule.help then words[#words + 1], words[#words + 2] = rule.help, Tr(rule.help) end
    for _, choice in ipairs(rule.choices or NONE) do
        words[#words + 1], words[#words + 2] = choice, Tr(choice)
    end
    local item = Record(label, table.concat(words, " "))
    item.key, item.label, item.rule, item.section = rule.key, Tr(label), rule, section
    item.settingKey = rule.target and rule.target.settingKey or section.module and ("msufsuite." .. section.module .. "." .. rule.key)
    return item
end

local function Index(source, onReady)
    local stamp = Find.LanguageStamp()
    if source.index and source.index.stamp == stamp then return source.index end
    local sections, pending = source.Sections(onReady)
    local index = { stamp = stamp, pending = pending, sections = {}, byId = {} }
    for _, section in ipairs(sections) do
        local record = Record(section.title, section.words)
        record.id, record.title, record.group, record.settings, record.source = section.id, Tr(section.title), section.group, {}, section
        for _, rule in ipairs(section.rules) do
            record.settings[#record.settings + 1] = SettingRecord(section, rule)
        end
        index.sections[#index.sections + 1], index.byId[record.id] = record, record
    end
    source.index = index
    return index
end

------------------------------------------------------------------ query
local function PartHit(section, tier)
    return { type = "part", partKey = section.id, label = section.title, kind = SCOPE, tier = tier }
end

local function SettingHit(section, item, tier)
    return { type = "setting", key = item.key, label = item.label, partKey = section.id, partLabel = section.title,
        kind = SCOPE, tier = tier, record = item }
end

-- The matching sections and settings, best tier first, each tier in page order.
local function Query(index, text)
    local result = { parts = {}, settings = {} }
    local query = Find.Fold(text)
    if query == "" then return result end
    if index.query == text then return index.results end
    local words = Find.QueryWords(query, index, text)
    local parts, settings = {}, {}
    for tier = 1, TIERS do parts[tier], settings[tier] = {}, {} end
    for _, section in ipairs(index.sections) do
        local tier = Find.Tier(section, query, words)
        if tier then parts[tier][#parts[tier] + 1] = PartHit(section, tier) end
        for _, item in ipairs(section.settings) do
            tier = words.target and item.settingKey == words.target and 1 or Find.Tier(item, query, words)
            if tier then settings[tier][#settings[tier] + 1] = SettingHit(section, item, tier) end
        end
    end
    for tier = 1, TIERS do
        for _, hit in ipairs(parts[tier]) do result.parts[#result.parts + 1] = hit end
        for _, hit in ipairs(settings[tier]) do result.settings[#result.settings + 1] = hit end
    end
    index.query, index.results = text, result
    return result
end

------------------------------------------------------------------ landing and value
-- MSUF's own search landing: the page, the accordion opened, the control found and flashed.
local function Land(page, target)
    local bridge = M.SearchBridge
    if P.Combat() or not (bridge and bridge.OpenSearchTarget) then return false end
    local called, opened, focused = bridge.OpenSearchTarget(page, "", nil, nil, {}, target)
    return called == true and opened == true and focused == true
end

local function Open(source, hit)
    if P.Combat() then return false end
    local item = hit.record
    if item then
        local section, key = item.section, item.key
        local classification = section.classification or "setting"
        if item.rule.color and item.rule.inlineColorPage ~= source.page and section.switch then
            key, classification = "action.colors." .. section.switch.key, "action"
        end
        local target = item.rule.target or P.Meta(source.page, section.module, key, classification, section.id)
        if Land(source.page, target) then return true end
    end
    -- A host without the exact widget still has the feature's own accordion or switch row.
    if Land(source.page, { pageKey = source.page, sectionId = hit.partKey }) then return true end
    -- Older Menu2 builds can reveal the page's registered section without an exact-target search bridge.
    local entry = M.cache and M.cache[source.page]
    local resolve = entry and P.HM.GetMissingSectionResolver(entry)
    local section = resolve and resolve(hit.partKey) or entry and entry.sections and entry.sections[hit.partKey]
    if not section then return false end
    if W.FocusCollapsibleSection and P.HM.GetSectionEntry(section) then
        W.FocusCollapsibleSection(section, { flash = true })
    else
        P.EditorChips.FlashWidget(section)
    end
    return true
end

local function NewApi(source, onReady)
    local api = { hint = HINT, count = COUNT, empty = EMPTY }
    function api.Scope() return Find.LanguageStamp() end
    function api.Units(text)
        local index = Index(source, onReady)
        local host = { groupOf = function(id) return index.byId[id].group end }
        return Find.Units(host, Query(index, text))
    end
    function api.Open(hit) return Open(source, hit) end
    function api.On(unit)
        local section = Index(source, onReady).byId[unit.partKey].source
        return not section.switch or section.read(section.switch) ~= false
    end
    function api.Value(hit)
        local item = hit.record
        if item.rule.color then return Find.COLOR_MARK end
        local value = item.section.read(item.rule)
        if item.rule.target and value == nil then return end
        return P.EditorSettingRows.FormatValue(item.rule, value), value ~= false
    end
    return api
end

------------------------------------------------------------------ the strip and its popup
-- The popup covers the page under the strip down to the settings' bottom edge.
local function Fit(panel, strip)
    local scroll = M.scrollFrame
    local top, bottom = strip:GetBottom(), scroll and scroll:GetBottom()
    local height = top and bottom and top - bottom - POPUP_FOOT or POPUP_DEFAULT
    panel:SetHeight(math.max(POPUP_MIN, math.min(POPUP_MAX, height)))
end

-- The results while the field holds text; the page itself otherwise.
local function Relayout(panel, strip, source)
    if not panel.query then
        -- Closing the menu can cancel the host's pending callback. Retry on the next search.
        if source.index and source.index.pending then source.index = nil end
        panel.laidClipWidth = nil
        List.LeaveResults(panel)
        panel:Hide()
        return
    end
    local width = panel.clip:GetWidth()
    if not width or width < 1 then width = strip:GetWidth() - 2 end
    panel.laidClipWidth = width >= 1 and width or nil
    Fit(panel, strip)
    -- Docking rebases the strip's children. Within the page's strata the scroll child can
    -- still draw over the popup background, even at a lower frame level.
    local wasShown = panel:IsShown()
    if not wasShown then
        panel:SetFrameStrata("FULLSCREEN_DIALOG")
        panel:SetFrameLevel(strip:GetFrameLevel() + POPUP_LEVEL)
    end
    panel:Show()
    local settled = panel.clip:GetWidth()
    if not wasShown and settled and settled >= 1 and settled ~= width and panel.laidClipWidth == settled then return end
    if settled and settled >= 1 then width = settled end
    panel.laidClipWidth = width >= 1 and width or nil
    List.LayoutResults(panel, width)
end

local function BuildPopup(strip, source)
    local panel = CreateFrame("Frame", nil, strip, "BackdropTemplate")
    panel:SetPoint("TOPLEFT", strip, "BOTTOMLEFT", 0, -POPUP_GAP)
    panel:SetPoint("TOPRIGHT", strip, "BOTTOMRIGHT", 0, -POPUP_GAP)
    panel:SetHeight(POPUP_DEFAULT)
    panel:EnableMouse(true)
    panel:Hide()
    P.BasicsPanel.Surface(panel)
    panel.texts, panel.options = { title = source.title }, NONE
    panel.rows, panel.headers, panel.positions, panel.rowByKey = {}, {}, {}, {}
    local function RefreshIndex()
        source.index, panel.find.view = nil, nil
        if panel.query and strip:IsVisible() then panel.relayout() end
    end
    panel.model = { SEARCH = NewApi(source, RefreshIndex), GROUPS = source.groups }
    panel.relayout = function() Relayout(panel, strip, source) end
    List.BuildClip(panel, POPUP_TOP)
    List.BuildSearch(panel, FIELD_TOP, FIELD_HEIGHT, { parent = strip, inset = FIELD_INSET, popup = true })
end

-- Older hosts keep the field in the page flow when they lack sticky headers.
function PageSearch.Attach(ctx, builder, source)
    if not builder.Section then return end
    local strip = builder:Section(Tr(source.title), STRIP_HEIGHT)
    if strip.title then strip.title:Hide() end
    local dock = { ctx = ctx, builder = builder, gap = STRIP_GAP }
    local flow = builder.layoutEntries
    if flow and flow[#flow] and flow[#flow].frame == strip then
        -- A host extension runs after the native accordions. Keep the search above them on both layouts.
        local entry = table.remove(flow)
        if W.AttachStickyPageHeader then dock.builder, dock.top = nil, 0
        else table.insert(flow, 1, entry) end
        builder:RelayoutCollapsibles()
    end
    if W.AttachStickyPageHeader then W.AttachStickyPageHeader(strip, dock) end
    BuildPopup(strip, source)
end
