local _, P = ...
-- Rows for MSUF's menu search. Every Suite page with its aliases and the words
-- players use for it, and every catalog setting and section, so a Suite
-- setting is found before its page was ever opened. MSUF calls the provider
-- on the first search (and again after a language change), never at load.
-- An MSUF build without the provider hook simply gets no rows.
-- Classic MSUF asks the provider whether its context changed and can drop one
-- provider's cached rows; Main MSUF keeps the rows until the provider
-- registers again, so P.InvalidateSearch registers it again there.
local Suite, M, Tr = P.Suite, P.M, P.Tr
if type(M.RegisterSearchProvider) ~= "function" then return end

-- Words for a page that its title and aliases miss, matched as typed.
-- "minimap" alone also finds MSUF's own minimap icon; Suite pages carry the
-- word "suite" and a "MSUF Suite" breadcrumb so both results read apart.
local SUITE_WORDS = { "suite", "msuf suite", "suite module", "suite modules" }
local PAGE_WORDS = {
    suite_minimap = "minimap|mini map|map|minimap module|map border|map buttons",
    suite_nameplates = "nameplate|nameplates|name plate|name plates|plates|enemy nameplates|friendly nameplates",
    suite_cooldownManager = "cooldown manager|cooldowns|cdm|cooldown bars|cooldown icons|buff bars|tracked buffs",
    suite_buffReminders = "buff reminder|buff reminders|missing buffs|consumables|flask|food|augment rune",
    suite_chat = "chat|chat frame|chat window|chat tabs|chat font",
    suite_bags = "bags|bag|inventory|backpack|reagent bag|item level",
    suite_actionbars = "action bar|action bars|actionbar|actionbars|hotbar|hotbars|keybinds|stance bar|pet bar",
    suite_damageMeter = "damage meter|damage meters|meter|meters|dps meter|healing meter",
    suite_dataTexts = "data text|data texts|datatext|datatexts|info bar|info texts",
    suite_skin = "skin|skins|skinning|window skin|blizzard windows",
    suite_tooltips = "tooltips|item tooltip|hover tooltip|compare tooltip|unit tooltip",
    suite_qualityOfLife = "quality of life|qualityoflife|quality_of_life|qol|comfort|helpers",
    suite_hud = "hud",
}
-- Words players use for a page in their own language: each English word is
-- searchable in English and, through the locale packs, as its translation.
local PAGE_TRANSLATED_WORDS = {
    suite_cooldownManager = { "received buffs" },
    suite_damageMeter = { "damage meter" },
    suite_dataTexts = { "data text", "data texts", "info bar", "info bars" },
}
local HUD_MODULE_WORDS = {
    objectives = "objective tracker|quest tracker|questtracker|objectives",
    announcements = "announcements|events",
    afkScreen = "afk screen|afk",
}
-- Questions MSUF's own help also answers ("minimap" is its icon too). Each
-- answer names the Suite page, so the two answers read apart.
local FAQ = {
    { page = "suite_minimap", label = "Where are the Suite minimap settings?",
        help = "The Suite Minimap page styles the minimap itself: size, shape, border, zoom, buttons and info texts. MSUF's own minimap icon is under Miscellaneous.",
        words = "minimap|minimap settings|enable minimap|turn on minimap|minimap shape|square minimap|minimap size|minimap buttons" },
    { page = "suite_nameplates", label = "Where are the nameplate settings?",
        help = "The Suite Nameplates page styles Blizzard's enemy and friendly nameplates. MSUF's aura filters only decide whether nameplate-only auras show on MSUF frames.",
        words = "nameplate|nameplates|enable nameplates|nameplate size|nameplate castbar|plates" },
    { page = "suite_cooldownManager", label = "Where is the Cooldown Manager?",
        help = "The Suite Cooldown manager page (CDM) shows Blizzard's tracked cooldowns and buffs as bars you arrange and style freely.",
        words = "cdm|cooldown manager|cooldowns|essential cooldowns|utility cooldowns|tracked buffs|enable cooldown manager" },
}
-- Construct the vocabulary on the first provider build. Only English and the
-- active menu translation enter the index, including on older hosts.
local FEATURE_QUERIES, FEATURE_WORDS
local function PrepareFeatureWords()
    if FEATURE_QUERIES then return end
    FEATURE_QUERIES = {
        groupDeathAlert = {
            "Alert when a group member dies",
            "Which party or raid member just died",
            "Who died in my group",
            "Tell me when someone in my party is dead",
            "Notify me about player deaths in the group",
        },
        battleRes = {
            "How many battle res charges are left",
            "Remaining battle rez charges for the group",
            "Do we still have a combat res available",
            "Can we resurrect someone during the fight",
            "When can we brez",
            "Combat resurrection",
        },
        groupBloodlust = {
            "When is Heroism available again",
            "When can we use Bloodlust or Time Warp again",
            "How long until the Sated or Exhaustion debuff ends",
            "When can we lust again",
            "When can we lust",
        },
        cursorEffects = {
            "I keep losing my mouse cursor in combat",
            "Lost the mouse pointer and cannot find it in a fight",
            "Ring around the mouse cursor",
            "Circle around the pointer so it is easier to see",
            "Where is my mouse",
            "Find my mouse pointer",
        },
        actionTracker = {
            "Show the spells I just cast",
            "My own recently used abilities in the order I cast them",
            "What did I cast",
            "Last spells",
            "Which spells did I just cast",
        },
    }
    FEATURE_WORDS = {
        glimmer = { "Quest item sparkle", "Quest objects", "Ore", "Herbs", "Sparkles" },
        dungeonPortals = { "dungeonportal", "dungeon portal", "dungeon portals" },
        characterExtras = { "character window" },
        flightTimer = { "flight time" },
        popupAttention = { "dialog window", "loot notice" },
    }
end

local KIND_OF = { font = "dropdown", texture = "dropdown", choices = "dropdown" }
local EMPTY_ROWS = {}
local TRIM_CHECKPOINT_ROWS = 64

-- Search describes what this client can use, including settings of features
-- that the player has turned off. Opening a result never turns a feature on.
local function ModuleAvailable(id)
    return P.catalog[id] ~= nil and P.Available(id) == true
end

local function SkinAvailable()
    return Suite.Client.AddOnEnabled("MSUF_Suite_Skin") == true
end

-- Page rows and FAQ answers: some module of the page can run here.
local function PageAvailable(pageKey)
    if pageKey == "suite_devMode" or pageKey == "suite_shapes" then return true end
    if pageKey == "suite_skin" and SkinAvailable() then return true end
    for _, id in ipairs(P.order) do
        if (P.QoLOwners.PageFor(id) or P.catalog[id].page) == pageKey and ModuleAvailable(id) then return true end
    end
    return false
end

local function RuleKind(rule)
    if rule.color then return "color" end
    for field, kind in pairs(KIND_OF) do
        if rule[field] then return kind end
    end
    local value = type(rule.default)
    if value == "boolean" then return "toggle" end
    if value == "number" then return "slider" end
    if value == "string" then return "textinput" end
end

local AddWords = P.AddSearchWords

-- The navigation group title a page row sits under.
local function GroupTitle(pageKey)
    local items, groupId = M.navItems, nil
    if type(items) ~= "table" then return nil end
    for _, item in ipairs(items) do
        if item.key == pageKey then
            groupId = item.group
            break
        end
    end
    for _, item in ipairs(items) do
        if groupId and item.title and item.id == groupId then return Tr(item.title) end
    end
end

-- Modules that can run on this client, per page, in catalog order.
local function ModulesByPage()
    local byPage = {}
    for _, id in ipairs(P.order) do
        local spec = P.catalog[id]
        if spec.page and ModuleAvailable(id) then
            byPage[spec.page] = byPage[spec.page] or {}
            table.insert(byPage[spec.page], spec)
        end
    end
    return byPage
end

local function PageRow(page, modules)
    local keywords = {}
    for _, word in ipairs(SUITE_WORDS) do keywords[#keywords + 1] = word end
    for word in (PAGE_WORDS[page.key] or ""):gmatch("[^|]+") do keywords[#keywords + 1] = word end
    for _, word in ipairs(PAGE_TRANSLATED_WORDS[page.key] or EMPTY_ROWS) do AddWords(keywords, word) end
    -- Quality of Life aliases name features of both clients. Each feature
    -- this client offers carries its own words on its switch row instead.
    if page.key ~= "suite_qualityOfLife" then
        for _, alias in ipairs(page.aliases or {}) do keywords[#keywords + 1] = alias end
    end
    AddWords(keywords, page.label)
    if page.key ~= "suite_qualityOfLife" then
        for _, spec in ipairs(modules) do
            AddWords(keywords, spec.title)
            for word in (HUD_MODULE_WORDS[spec.id] or ""):gmatch("[^|]+") do AddWords(keywords, word) end
        end
    end
    local group, label = GroupTitle(page.key), Tr(page.label or page.title or page.key)
    return {
        pageKey = page.key, kind = "page", keywords = keywords,
        help = page.key ~= "suite_qualityOfLife" and #modules == 1 and Tr(modules[1].description) or nil,
        hint = Tr("MSUF Suite") .. " > " .. (group and (group .. " > ") or "") .. label,
    }
end

-- Only explicit template rules share a widget across instances. A digit in
-- an ordinary setting key does not make it a template (each configured
-- DataText bar has its own accordion and slot settings).
local function TemplateKey(rule)
    if rule.suffix then return "#" .. rule.suffix end
    if rule.slot or rule.bar or rule.window then return (rule.key:gsub("%d+", "#")) end
end

local function VisibilityTarget(pageKey, module, key)
    if module == "damageMeter" and (key == "visibility" or key == "windowEntrance" or key == "windowEntranceSpeed") then
        return pageKey .. "_globalVisibility", "Shared visibility rules"
    end
end

-- Shared editors use their first instance's stable widget identity. Other
-- numbered controls (DataTexts bars and slots) have their own real widgets.
local function RuleTarget(page, spec, rule)
    -- Shapes registers its tiles and sliders directly on one plain page.
    if spec.id == "shapes" then return nil end
    if spec.id == "nativeCooldownVisibility" then return page.key .. "_cooldownManager_module" end
    local section = rule.section
    if page.key == "suite_tooltips" and P.TooltipLayoutOwnsRule(spec.id, rule.key) then
        return P.TooltipLayoutSection, "Layout", true
    end
    if P.OwnedTools[spec.id] then return page.key .. "_" .. spec.id .. "_module" end
    if spec.id == "planningTools" then return P.PlanningRuleTarget(rule.key) end
    if rule.key == "enabled" then return page.key .. "_" .. spec.id .. "_module" end
    if rule.previewOnly then
        return page.key .. "_preview", nil, false
    end
    if spec.id == "cooldownManager" then
        if rule.suffix then
            for _, group in ipairs(P.CDMPage.PrepareSections()) do
                for _, suffix in ipairs(group.suffixes) do
                    if suffix == rule.suffix then return page.key .. "_" .. group.id, group.title end
                end
            end
        end
        return page.key .. (section == "text" and "_text" or "_cooldownManager_module")
    end
    local visibilitySection, visibilityTitle = VisibilityTarget(page.key, spec.id, rule.key)
    if visibilitySection then return visibilitySection, visibilityTitle end
    if spec.id == "damageMeter" then
        if rule.loadCondition then return page.key .. "_loadConditions", "Load conditions" end
        if rule.key == "iconBorder" then return page.key .. "_iconBorder", "Icon border styling" end
        if rule.key == "targetSelector" then return page.key .. "_button_target", "Filter damage by target" end
    end
    if rule.window then return page.key .. "_windows", "Window settings" end
    if spec.id == "dataTexts" and section then
        return P.DataTextSearchTarget(rule)
    elseif page.key == "suite_hud" then
        if rule.key == "enabled" or not section then return page.key .. "_" .. spec.id .. "_module" end
        if spec.id ~= "characterPanel" and (rule.color or section:find("Colors$") or section == "colors") then section = "type" end
        return page.key .. "_" .. spec.id .. "_" .. section
    end
    return section and page.key .. "_" .. section or nil
end

local function RuleRow(page, spec, rule, template, feature, category, config)
    local kind = RuleKind(rule)
    if not kind then return nil end
    if spec.id == "damageMeter" and rule.previewOnly then kind = "textinput" end
    if spec.id == "shapes" then
        if rule.key == "roundness" or rule.key == "slant" then kind = "slider"
        elseif rule.key == "family" or rule.key == "lean" then kind = "button" end
    end
    local keywords = {}
    AddWords(keywords, spec.title)
    AddWords(keywords, rule.label)
    AddWords(keywords, rule.help)
    local bar = spec.id == "dataTexts" and rule.key:match("^bar(%d+)")
    if bar and config then AddWords(keywords, Suite.DataTextBarName(config, tonumber(bar))) end
    if bar and rule.key == "bar" .. bar .. "Enabled" then
        keywords[#keywords + 1], keywords[#keywords + 2] = "Hide bar", Tr("Hide bar")
    end
    if feature then
        AddWords(keywords, feature.title)
        for _, word in ipairs(feature.keywords or {}) do keywords[#keywords + 1] = word end
    end
    if category then AddWords(keywords, category.title) end
    for _, choice in ipairs(rule.choices or {}) do AddWords(keywords, choice) end
    -- A rule without a section (the module switch) names its module when the
    -- page holds several.
    local sectionId, targetTitle, targetExact = RuleTarget(page, spec, rule)
    if spec.id == "chat" and rule.key:match("[XY]$") then sectionId = page.key .. "_preview" end
    local section = sectionId == P.TooltipLayoutSection and Tr("Layout")
        or feature and category and (Tr(category.title) .. " > " .. P.QoLView.FeatureTitle(feature))
        or targetTitle and Tr(targetTitle)
        or not template and (rule.sectionTitle and Tr(rule.sectionTitle)
        or (spec.title ~= page.title and Tr(spec.title))) or nil
    if spec.id == "damageMeter" and rule.previewOnly then section = Tr("Preview") .. " > " .. section end
    if rule.searchSection then
        AddWords(keywords, rule.searchSection)
        section = section and (section .. " > " .. Tr(rule.searchSection)) or Tr(rule.searchSection)
    end
    local source = rule.key == "enabled" and spec.title ~= page.title and spec.title or rule.label
    local exact = targetExact == true or kind ~= "color" and targetExact ~= false
    local controlId
    if exact and not template and (P.OwnedTools[spec.id] or spec.id == "planningTools") then
        controlId = P.Meta(page.key, spec.id, rule.key, "setting", sectionId).controlId
    end
    return {
        pageKey = page.key, kind = kind, controlId = controlId,
        label = Tr(source), searchSourceLabel = not exact and source or nil,
        suiteModuleId = spec.id, suiteFeatureSwitch = feature and feature.switch or nil, suiteRuleKey = rule.key,
        section = section, keywords = keywords, choiceLabels = P.SearchChoiceLabels(rule.choices), help = rule.help and Tr(rule.help) or nil,
        settingKey = exact and "msufsuite." .. spec.id .. "." .. rule.key or nil,
        sectionId = sectionId == P.TooltipLayoutSection and sectionId
            or feature and ("suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]) or sectionId,
        anchorText = kind == "color" and (feature and P.QoLView.FeatureTitle(feature) or section) or nil,
    }
end

local function SectionRow(page, spec, title, sectionId, ruleKey)
    local keywords = {}
    AddWords(keywords, spec.title)
    AddWords(keywords, title)
    return { pageKey = page.key, kind = "section", label = Tr(title), keywords = keywords,
        suiteModuleId = spec.id, sectionId = sectionId, suiteRuleKey = ruleKey }
end

local function SearchableRule(spec, rule, config)
    if spec.controlAvailable and not spec.controlAvailable(rule, config) then return false end
    if spec.id == "dataTexts" and rule.key:match("^bar%d+Slot%d+MenuLabel$") then
        return rule.requiresChoice.values[config[rule.requiresChoice.key]] == true
    end
    -- A rule this client cannot use has no control: its page skips the section
    -- (Buff Reminders' Mainline consumables on WoW Forever).
    if rule.requires and P.Requires[rule.requires] and not P.Requires[rule.requires]() then return false end
    if spec.id == "damageMeter" and rule.previewOnly then return true end
    if not rule.hidden then return true end
    -- These rules are hidden only from the generic settings grid. The page
    -- owns a switch, preview or direction pad for them instead.
    return spec.id == "dataTexts" and rule.key:match("^bar%d+Enabled$") ~= nil
        or spec.id == "dataTexts" and rule.key:match("^bar%d+StyleOverride$") ~= nil
        or spec.id == "damageMeter" and rule.key:match("^gradientDir") ~= nil
end

local function FaqRow(entry)
    local keywords = {}
    for word in entry.words:gmatch("[^|]+") do keywords[#keywords + 1] = word end
    AddWords(keywords, entry.label)
    return { pageKey = entry.page, kind = "faq", label = Tr(entry.label), help = Tr(entry.help), keywords = keywords }
end

-- Instance section names ("Pet bar", "Window 2", "Essential cooldowns") are
-- not page sections; they become words of the page row instead.
local function ModuleRows(rows, page, spec, instanceTitles, checkpoint)
    -- Character's editor owns every movable reputation bar setting except the module switch.
    -- Generic color and section rows have no setting key, so deduplication cannot remove them.
    if spec.id == "reputationBar" then
        rows[#rows + 1] = RuleRow(page, spec, spec.rules.enabled)
        return
    end
    local seenRules, seenSections = {}, {}
    local config = Suite.Suite.Config(spec.id)
    local controls = spec.getControls and spec.getControls(config, checkpoint) or spec.controls
    for _, sourceRule in ipairs(controls) do
        if checkpoint then checkpoint() end
        local rule = sourceRule
        if TemplateKey(sourceRule) and sourceRule.sectionTitle and not seenSections["instance:" .. sourceRule.sectionTitle] then
            seenSections["instance:" .. sourceRule.sectionTitle] = true
            instanceTitles[#instanceTitles + 1] = sourceRule.sectionTitle
        end
        if rule.suffix then
            rule = spec.rules[Suite.CDM.KEYS.c1[rule.suffix]] or rule
        end
        local template = TemplateKey(rule)
        local sectionKey = rule.sectionTitle and ((template and "#" or "") .. rule.sectionTitle)
        if sectionKey and not seenSections[sectionKey] then
            seenSections[sectionKey] = true
        end
        if SearchableRule(spec, rule, config) and not seenRules[template or rule.key] then
            seenRules[template or rule.key] = true
            rows[#rows + 1] = RuleRow(page, spec, rule, template, nil, nil, config)
            if sectionKey and not template and not seenSections["row:" .. sectionKey] then
                seenSections["row:" .. sectionKey] = true
                local bar = spec.id == "dataTexts" and rule.key:match("^bar(%d+)")
                local title = bar and rule.section == "bar" .. bar and Suite.DataTextBarName(config, tonumber(bar)) or rule.sectionTitle
                if type(title) ~= "string" or title == "" then title = rule.sectionTitle end
                rows[#rows + 1] = SectionRow(page, spec, title, RuleTarget(page, spec, rule), rule.key)
            end
        end
    end
end

-- Both views share feature metadata and stable section IDs. The active host
-- decides whether combat helpers live on Gameplay or remain in Quality of Life.
local function FeatureOwner(feature, page, category)
    local destination = P.QoLView.GetFeaturePage(feature)
    local owner = M.pages[destination]
    return { key = destination, title = owner and owner.title or page.title },
        { title = P.QoLOwners.Title(feature.id) or category.title }
end

local function FeatureKeywords(feature, category, spec, particles)
    local keywords = {}
    -- Host control records cap their indexed text. Put localized names before the
    -- long English alias list so a short translation remains searchable.
    for _, word in ipairs(FEATURE_WORDS[feature.id] or EMPTY_ROWS) do AddWords(keywords, word) end
    AddWords(keywords, feature.title)
    AddWords(keywords, category.title)
    AddWords(keywords, spec.title)
    for _, word in ipairs(feature.aliases or {}) do keywords[#keywords + 1] = word end
    for _, word in ipairs(feature.keywords or {}) do keywords[#keywords + 1] = word end
    local phrases, queries, concepts = FEATURE_QUERIES[feature.id]
    if phrases then
        queries = {}
        for _, phrase in ipairs(phrases) do AddWords(queries, phrase) end
        for _, query in ipairs(queries) do keywords[#keywords + 1] = query end
        if particles then
            local groups = rawget(Suite.L, "msufsuite.search." .. feature.id)
            if groups then
                concepts = { particles }
                for group in groups:gmatch("[^;]+") do concepts[#concepts + 1] = group end
            end
        end
    end
    return keywords, queries, concepts
end

local function QualityOfLifeRows(rows, page, modules, pageRow, checkpoint)
    local categories, features = P.QualityOfLifeCategories, P.QualityOfLifeSearchFeatures
    if type(categories) ~= "table" or type(features) ~= "table" then return false end
    -- Keep cold search row ordering identical without sorting an unseen page
    -- during ADDON_LOADED.
    if not P.qualityOfLifeSorted then P.SortQualityOfLifeCategories() end
    PrepareFeatureWords()
    local particles = Suite.L and rawget(Suite.L, "msufsuite.search.particles")
    local installed, byCategory = {}, {}
    for _, spec in ipairs(modules) do installed[spec.id] = spec end
    for _, category in ipairs(categories) do
        byCategory[category.id] = category
    end
    byCategory.gameplay = P.QoLView.GameplayCategory
    for _, feature in ipairs(features) do
        if checkpoint then checkpoint() end
        local spec, category = installed[feature.id], byCategory[feature.category]
        if spec and category then
            local featurePage, visibleCategory = FeatureOwner(feature, page, category)
            local sectionId = "suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]
            local keywords, queries, concepts = FeatureKeywords(feature, category, spec, particles)
            -- Index colors on the feature row because its shortcut opens their pickers.
            local ruleRows, seen = {}, {}
            for _, sectionKey in ipairs(feature.sections) do
                for _, rule in ipairs(P.SectionRules(feature.id, sectionKey, nil, checkpoint)) do
                    if checkpoint then checkpoint() end
                    if rule.key ~= feature.switch and not rule.hidden and not seen[rule.key] then
                        seen[rule.key] = true
                        if rule.color then AddWords(keywords, rule.label) end
                        -- A color's row leads to the feature, whose ::: holds the picker.
                        local row = RuleRow(featurePage, spec, rule, nil, feature, visibleCategory)
                        if row then ruleRows[#ruleRows + 1] = row end
                    end
                end
            end
            rows[#rows + 1] = {
                pageKey = featurePage.key, kind = "toggle",
                label = feature.id == "glimmer" and (Tr("Sparkles") .. " - " .. Tr(feature.title)) or P.QoLView.FeatureTitle(feature),
                suiteModuleId = spec.id, suiteFeatureSwitch = feature.switch, suiteModuleSwitch = true,
                qolFeatureId = feature.id, queryPhrases = queries or feature.exactAliases and feature.aliases, queryConcepts = concepts,
                searchSwitch = P.SearchFeatureSwitch, suiteQoLFeature = feature,
                -- "Sammelobjekte" is also a German HUD heading. Its exact match can otherwise hide the Glimmer switch.
                queryAliases = feature.id == "glimmer"
                    and { "gathering", "quest glow", "questhelp", "quest help", "questhelper", "sammelobjekte", Tr("Sparkles") } or nil,
                section = Tr(visibleCategory.title), keywords = keywords,
                settingKey = "msufsuite." .. feature.id .. "." .. feature.switch,
                sectionId = sectionId,
            }
            for _, row in ipairs(ruleRows) do rows[#rows + 1] = row end
        end
    end
    for _, category in ipairs(P.QoLView.GetCategories()) do
        local enabled = false
        for _, feature in ipairs(features) do
            if feature.category == category.id and installed[feature.id] then
                enabled = true
                break
            end
        end
        if enabled then
            AddWords(pageRow.keywords, category.title)
            local keywords = {}
            AddWords(keywords, category.title)
            rows[#rows + 1] = {
                pageKey = page.key, kind = "section", label = Tr(category.title),
                keywords = keywords, sectionId = page.key .. "_category_" .. category.id,
            }
        end
    end
    return true
end

local function AppendMythicSearchRows(rows, page, pageRow)
    -- The timer and result card share this page with ordinary objectives.
    -- Give a plain Mythic+ search an explicit route to each real section.
    local objectives = P.catalog.objectives
    if objectives and objectives.rules.showMythicPlus then
        rows[#rows + 1] = {
            pageKey = page.key, kind = "section", label = Tr("Mythic+ settings"),
            suiteModuleId = "objectives", suiteRuleKey = "showMythicPlus",
            settingKey = "msufsuite.objectives.showMythicPlus",
            hint = pageRow.hint .. " > " .. Tr("Mythic+ timer") .. " > " .. Tr("What to track"),
            sectionId = "suite_hud_objectives_content", anchorText = Tr("What to track"),
            keywords = { "mythic plus", "m+", "mythic plus timer", "mythic plus objective tracker" },
        }
    end
end

-- Produce the visible rows in the collector's private array.
function P.SearchRows(checkpoint, appendEditorRows)
    appendEditorRows = appendEditorRows or P.LoadEditorSearchRows()
    if not appendEditorRows then return EMPTY_ROWS end
    P.ForgetAvailability()
    local rows, byPage, pagesByKey = {}, ModulesByPage(), {}
    for _, page in ipairs(P.pages) do
        if checkpoint then checkpoint() end
        if PageAvailable(page.key) then
            local modules, instanceTitles = byPage[page.key] or {}, {}
            local pageRow = PageRow(page, modules)
            rows[#rows + 1] = pageRow
            if page.key == "suite_qualityOfLife" then
                -- Make the short page name searchable alongside third-party addon names.
                rows[#rows + 1] = { pageKey = page.key, kind = "button", label = Tr("QoL"), searchSourceLabel = "QoL", hint = pageRow.hint }
            end
            if page.key == "suite_hud" then AppendMythicSearchRows(rows, page, pageRow) end
            if page.key ~= "suite_qualityOfLife" or not QualityOfLifeRows(rows, page, modules, pageRow, checkpoint) then
                for _, spec in ipairs(modules) do
                    if not appendEditorRows(rows, page, spec, checkpoint) then ModuleRows(rows, page, spec, instanceTitles, checkpoint) end
                end
            end
            for _, title in ipairs(instanceTitles) do AddWords(pageRow.keywords, title) end
            pagesByKey[page.key] = page
        end
    end
    for _, entry in ipairs(FAQ) do
        if pagesByKey[entry.page] then rows[#rows + 1] = FaqRow(entry) end
    end
    -- Skinning rows are gated per row below; its maintenance actions are
    -- found also while the Skin addon is off.
    for _, row in ipairs(P.SkinSearchRows(checkpoint)) do rows[#rows + 1] = row end
    P.AppendSearchActionRows(rows, pagesByKey, checkpoint)
    P.PlayerAurasPage.AppendSearchRows(rows, RuleRow, checkpoint)
    P.AppendSpellSearchRows(rows, pagesByKey, checkpoint)
    -- One result per setting and page: an editor shows the setting's real place, so its row wins over
    -- an older feature or tool row of the same setting (sections keep their own routes).
    local owners = {}
    for index, row in ipairs(rows) do
        local id = row.settingKey and row.kind ~= "section" and (row.pageKey .. "\031" .. row.settingKey)
        local held = id and owners[id]
        if not held or row.suiteEditorRow and not rows[held].suiteEditorRow then
            if id then owners[id] = index end
        end
        if checkpoint and index % TRIM_CHECKPOINT_ROWS == 0 then checkpoint() end
    end
    local write = 0
    for read, row in ipairs(rows) do
        if checkpoint then checkpoint() end
        local id = row.settingKey and row.kind ~= "section" and (row.pageKey .. "\031" .. row.settingKey)
        local available, inactive = false, nil
        if not id or owners[id] == read then available, inactive = P.SearchRowAvailable(row.pageKey, row.settingKey, row) end
        if available then
            if inactive then
                row.inactive = true
                row.section = Tr("Off") .. (row.section and (" > " .. row.section) or "")
                if row.hint then row.hint = row.hint .. " > " .. Tr("Off") end
            end
            P.FinishSearchRow(row)
            write = write + 1
            if write ~= read then rows[write] = row end
        end
    end
    for index = #rows, write + 1, -1 do
        rows[index] = nil
        if checkpoint and index % TRIM_CHECKPOINT_ROWS == 0 then checkpoint() end
    end
    return rows
end

-- Classic MSUF asks before each search whether the provider's context
-- changed. Blizzard's AddOn list can switch a Suite addon off while the menu
-- is open, so availability is read again; a settings change rebuilds through
-- P.Refresh only when it changes what exists.
-- QoL sorts its feature list by translated title on first use. Compare
-- switches by module and setting so a display reorder cannot restart a build.
local lastContext, spareContext, lastCount, lastSkin
local function SearchContextChanged()
    local appendEditorRows = P.LoadEditorSearchRows()
    if not appendEditorRows then return end
    P.ForgetAvailability()
    local current, previous = spareContext or {}, lastContext
    local features = P.QualityOfLifeSearchFeatures or EMPTY_ROWS
    local count = #P.order + #features
    local changed = count ~= lastCount
    for _, id in ipairs(P.order) do
        local value = not ModuleAvailable(id) and -1 or P.S.Config(id).enabled == true and 1 or 0
        if not previous or previous[id] ~= value then changed = true end
        current[id] = value
    end
    for _, feature in ipairs(features) do
        local key = feature.id .. "." .. feature.switch
        local enabled = P.S.Config(feature.id)[feature.switch] == true
        if not previous or previous[key] ~= enabled then changed = true end
        current[key] = enabled
    end
    local skin = not SkinAvailable() and -1 or P.SkinningEnabled() == true and 1 or 0
    if lastSkin ~= skin then changed = true end
    current.minimapReload = P.ReloadRequired("minimap")
    if previous and previous.minimapReload ~= current.minimapReload then changed = true end
    if P.SpellSearchContextChanged() then changed = true end
    -- Data bars: which exist and their names and place sources (row labels, paths and folds show them).
    current.dataBars = P.SearchDataBarsSignature()
    if previous and previous.dataBars ~= current.dataBars then changed = true end
    if previous then wipe(previous) end
    lastContext, spareContext, lastCount, lastSkin = current, previous, count, skin
    return changed, appendEditorRows
end
P.RegisterSuiteSearch(SearchContextChanged)
-- A write that changes only values keeps the rows (the host reads switch states when it paints the list);
-- only a change of what exists rebuilds them. Before the host's first ask there is nothing to rebuild. In
-- combat or with the menu closed nothing is read: the host only marks the rows for its next build.
function P.SearchValuesWritten()
    if P.Combat() or not (M.frame and M.frame:IsShown()) then P.InvalidateSearch()
    elseif lastContext and SearchContextChanged() then P.InvalidateSearch() end
end

-- Search records from visited pages and the cold provider share this gate.
-- Supported details remain discoverable while a module is off. Unavailable
-- clients, disabled AddOns and removed dynamic controls still leave the index.
local function ModuleForRecord(pageKey, settingKey, record)
    local row = record.providerRow or record
    local id, key
    if type(settingKey) == "string" then id, key = settingKey:match("^msufsuite%.([^.]+)%.(.+)$") end
    id = row.suiteModuleId or id
    local sectionId = row.sectionId or record.sectionId
    if not id and type(sectionId) == "string" then
        for _, moduleId in ipairs(P.order) do
            if sectionId:sub(1, #pageKey + #moduleId + 2) == pageKey .. "_" .. moduleId .. "_" then
                id = moduleId
                break
            end
        end
    end
    if not id then
        for _, moduleId in ipairs(P.order) do
            if P.catalog[moduleId].page == pageKey then
                if id then return nil end -- aggregate pages have no one owner
                id = moduleId
            end
        end
    end
    return id, key, row
end

local function SkinSearchRowAvailable(pageKey, sectionId, settingKey)
    if sectionId == "suite_skin_unit_tooltips" and
        not (settingKey and settingKey:match("^msufsuite%.skin%.theme%.tooltipLayout%.unit")) then
        return P.Suite.HostBridge.UnitFrameTooltipAPI() ~= nil
    end
    if pageKey == "suite_tooltips" then
        return ModuleAvailable("tooltipAppearance"), not P.Get("tooltipAppearance", "enabled")
    end
    if not SkinAvailable() then return false end
    if settingKey == "msufsuite.skin.enabled" then return true end
    if sectionId == "suite_skin_hud" and P.S.OwnsBlizzardSurface("damageMeter") then
        return false
    end
    return true, P.SkinningEnabled() ~= true
end

function P.SearchRowAvailable(pageKey, settingKey, record)
    if type(pageKey) ~= "string" then return true end
    record = record or {}
    local row = record.providerRow or record
    local owner = type(settingKey) == "string" and settingKey:match("^msufsuite%.([^.]+)%.")
    owner = owner or row.suiteModuleId or (row.sectionId or record.sectionId or ""):match("^suite_qualityOfLife_([^_]+)_")
    if owner == "skin" and (row.sectionId or record.sectionId) == "suite_hud_characterPanel_equipment" then
        return P.Suite.Client.AddOnEnabled("MSUF_Suite_Skin") and ModuleAvailable("characterPanel")
    end
    if owner == "skin" and pageKey ~= "suite_tooltips" then pageKey = "suite_skin"
    elseif owner and P.catalog[owner] then pageKey = P.QoLOwners.PageFor(owner) or P.catalog[owner].page or pageKey end
    if pageKey:sub(1, 6) ~= "suite_" then return true end
    if record.kind == "page" or row.kind == "page" or record.kind == "faq" or row.kind == "faq" then
        return PageAvailable(pageKey)
    end
    -- Actions built in every state of their page (Pages/Appearance.lua).
    if row.suiteAlways or record.suiteAlways then return true end
    if (pageKey == "suite_skin" or pageKey == "suite_tooltips") and (not owner or owner == "skin") then
        return SkinSearchRowAvailable(pageKey, row.sectionId or record.sectionId, settingKey)
    end
    local id, key = ModuleForRecord(pageKey, settingKey, record)
    if not id then
        local categoryId = (row.sectionId or record.sectionId or ""):match("^suite_qualityOfLife_category_(.+)$")
        if categoryId then
            for _, feature in ipairs(P.QualityOfLifeSearchFeatures or EMPTY_ROWS) do
                if feature.category == categoryId and ModuleAvailable(feature.id) then return true end
            end
            return false
        end
        return PageAvailable(pageKey)
    end
    if not ModuleAvailable(id) then return false end
    if key == "enabled" or row.suiteModuleSwitch then return true end
    if id == "minimap" and not settingKey then
        local control = row.controlId or record.controlId or (record.exactTarget and record.exactTarget.controlId)
        if P.IsMinimapReload(control) then return P.ReloadRequired(id) end
    end
    local featureSwitch = row.suiteFeatureSwitch
    if pageKey == "suite_qualityOfLife" then
        for _, feature in ipairs(P.QualityOfLifeSearchFeatures or EMPTY_ROWS) do
            if feature.id == id then
                if key == feature.switch then return true end
                local sectionId = row.sectionId or record.sectionId
                for _, section in ipairs(feature.sections) do
                    if sectionId == pageKey .. "_" .. id .. "_" .. section then
                        featureSwitch = feature.switch
                        break
                    end
                end
                if featureSwitch then break end
            end
        end
    end
    local config = P.S.Config(id)
    local spec, controlKey = P.catalog[id], key or row.suiteRuleKey
    -- Live actions and section rows carry no setting key. Removed dynamic
    -- bars must leave the visited index as well as the cold provider.
    local bar = id == "dataTexts" and (row.sectionId or record.sectionId or ""):match("^suite_dataTexts_bar(%d+)")
    if bar then
        local barRule = spec.rules["bar" .. bar .. "Enabled"]
        if not barRule or not spec.controlAvailable(barRule, config) then return false end
    end
    if controlKey and spec.controlAvailable then
        local rule = spec.rules[controlKey]
        if not rule or not spec.controlAvailable(rule, config) then return false end
    end
    -- A settings-only module (Shapes) never turns on: its settings are no "Off" results.
    if spec.settingsOnly then return true end
    return true, config.enabled ~= true or (featureSwitch and config[featureSwitch] ~= true)
end

-- Saved Suite artwork favourites now open the native MSUF controls.
local artworkLinks
local function FormerArtworkKey(controlId)
    if not controlId then return end
    if not artworkLinks then
        artworkLinks = {}
        for _, page in ipairs({ "suite_qualityOfLife", "opt_castbar" }) do
            local section = page == "opt_castbar" and "opt_castbar_castbarArt_module"
                or "suite_qualityOfLife_castbarArt_castbar_art"
            for _, key in ipairs({ "enabled", "namePanel", "action.settings.enabled", "action.reset.enabled" }) do
                local kind = key:match("^action%.") and "action" or "setting"
                artworkLinks[P.Meta(page, "castbarArt", key, kind, section).controlId] = key
            end
        end
    end
    return artworkLinks[controlId]
end
local function ResolveFormerArtwork(_, target)
    if not target then return end
    local key = (target.settingKey or ""):match("^msufsuite%.castbarArt%.(.+)$") or FormerArtworkKey(target.controlId)
    if not key and target.sectionId ~= "suite_qualityOfLife_castbarArt_castbar_art"
        and target.sectionId ~= "opt_castbar_castbarArt_module" then return end
    local copy = {}
    for field, value in pairs(target) do copy[field] = value end
    copy.pageKey, copy.sectionId = "opt_castbar", "castbar_textures"
    copy.controlId, copy.controlPath, copy.identityKey, copy.actionKey = nil, nil, nil, nil
    copy.settingKey = key == "enabled" and "general.castbarArtworkEnabled"
        or key == "namePanel" and "general.castbarArtworkNamePanel" or nil
    return "opt_castbar", copy, {}
end
Suite.HostBridge.RegisterSearchTargetResolver(M, "MSUF_Suite.FormerCastbarArtwork", ResolveFormerArtwork)

local legacyChatBehavior
local chatBehaviorSection = "suite_chat_chatComfort_module"
local function FormerChatKey(controlId)
    if not controlId then return end
    if not legacyChatBehavior then
        legacyChatBehavior = {}
        for _, rule in ipairs(P.SectionRules("chatComfort", "chatComfort_module")) do
            local old = P.Meta("suite_qualityOfLife", "dailyComfort", rule.key, "setting",
                "suite_qualityOfLife_dailyComfort_daily_comfort")
            if old.controlId then legacyChatBehavior[old.controlId] = rule.key end
        end
    end
    return legacyChatBehavior[controlId]
end

local function ResolveFormerChatBehavior(_, target)
    if not target then return end
    local key = (target.settingKey or ""):match("^msufsuite%.dailyComfort%.(.+)$") or FormerChatKey(target.controlId)
    if not key or key == "enabled" or not P.catalog.chatComfort.rules[key] then return end
    local section = VisibilityTarget("suite_chat", "chatComfort", key) or chatBehaviorSection
    local copy = P.Meta("suite_chat", "chatComfort", key, "setting", section)
    copy.pageKey = "suite_chat"
    return "suite_chat", copy, {}
end
Suite.HostBridge.RegisterSearchTargetResolver(M, "MSUF_Suite.FormerChatBehavior", ResolveFormerChatBehavior)

local function ResolveFormerVisibility(page, target)
    if not target or (page ~= "suite_chat" and page ~= "suite_damageMeter") then return end
    local module, key = (target.settingKey or ""):match("^msufsuite%.([^.]+)%.(.+)$")
    local section = VisibilityTarget(page, module, key)
    if not section or section == target.sectionId then return end
    local spec = P.catalog[module]
    if not spec or spec.page ~= page then return end
    return page, P.Meta(page, module, key, "setting", section), {}
end
Suite.HostBridge.RegisterSearchTargetResolver(M, "MSUF_Suite.FormerVisibility", ResolveFormerVisibility)

if M.RegisterSearchAvailability then M.RegisterSearchAvailability("MSUF_Suite", P.SearchRowAvailable) end
P.listeners[P.SearchRows] = function(_, domain)
    if domain == "profile" then
        P.ForgetAvailability()
        P.InvalidateSearch()
    end
end
