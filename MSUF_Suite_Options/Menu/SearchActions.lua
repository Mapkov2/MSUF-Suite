local _, P = ...
local Tr = P.Tr

-- Actions are absent from the settings catalog. These are the stable controls
-- that open an editor, preview, picker or operation on the real feature page.
-- Searching them only navigates to the control; it never runs the action.
local MODULE_ACTIONS, EDITOR_ACTIONS, BAR_ACTIONS, PLACE_ACTION_WORDS, QOL_ACTIONS
local function PrepareModuleActions()
    return {
        bags = { { "open", "Open bags" }, { "currencies", "Choose currencies" },
            { "categories", "Edit categories" } },
        buffReminders = { { "potionMap", "Add this map to the potion maps" } },
        damageMeter = { { "reset_data", "Clear combat data", { "Reset combat data" } },
            { "add_window", "Add window", { "New window" } }, { "remove_window", "Remove window", { "Close window" } } },
        minimap = { { "rescan", "Collect addon buttons again" },
            { "button_positions", "Arrange individual addon buttons" } },
        cooldownManager = { { "blizzard", "Open Blizzard's Cooldown Settings" } },
        objectives = { { "colors", "Tracker colors" } },
        announcements = { { "colors", "Announcement colors" } },
        questProgress = { { "preview", "Preview quest progress" } },
    }
end

-- module, section suffix, control key, visible label, optional classification/kind.
local function PrepareEditorActions()
    return {
        { "buffReminders", "composer", "composer.kind", "Reminder", "ephemeral", "dropdown" },
        { "buffReminders", "composer", "composer.spell", "Spell name or ID", "ephemeral", "textinput" },
        { "buffReminders", "composer", "composer.item", "Item ID", "ephemeral", "textinput" },
        { "buffReminders", "composer", "action.addReminder", "Add reminder" },
        { "actionbars", "editor", "editor.copyTo", "Copy to…", "ephemeral", "button", { "Copy To", "Copy settings to" } },
        { "actionbars", "paging_bar1", "pagingTarget", "Page bar 1 by friendly or hostile target", "setting", "dropdown" },
        { "actionbars", "paging_bar1", "pagingModifiers", "Page bar 1 with Shift, Ctrl and Alt", "setting", "dropdown" },
        { "actionbars", "editor", "editor.preset.row", "One row" },
        { "actionbars", "editor", "editor.preset.double", "Two rows" },
        { "actionbars", "editor", "editor.preset.grid", "Three rows" },
        { "actionbars", "editor", "editor.preset.column", "One column" },
        { "actionbars", "editor", "editor.find", "Find my bar", nil, nil, { "Center Screen - Find my Bar" } },
        { "actionbars", "editor", "editor.extraAbility", "Move in Blizzard's Edit Mode", nil, nil, { "Move extra action button" } },
        { "dataTexts", "gold", "action.clearGold", "Clear saved character gold" },
        { "dataTexts", "presets", "action.addBar", "Add bar" },
        { "dataTexts", "dataTexts_module", "action.deleteBars", "Delete bars" },
        { "dataTexts", "sources", "chooseSeasonStages", "Choose observed seasonal stages" },
        { "dataTexts", "sources", "chooseCrestCurrencies", "Choose crest currencies" },
        { "bags", "finance", "action.clearGold", "Clear saved character gold" },
        -- Chat's CVar and Skin rows come with its editor registry (ChatEditor HostLabels).
        { "chat", "tabs_look", "createTab", "Create new chat tab" },
        { "chat", "tabs_look", "renameTab", "Rename chat tab" },
        { "chat", "tabs_look", "deleteTabs", "Delete chat tabs" },
        { "chat", "history_save", "clearHistory", "Clear saved chat history" },
        { "cooldownManager", "cooldownManager_module", "editor.selected", "Bar to edit", "ephemeral", "dropdown" },
        { "cooldownManager", "cooldownManager_module", "editor.add", "+ Add bar" },
        { "cooldownManager", "cooldownManager_module", "editor.actions", "Bar actions" },
        { "cooldownManager", "layout", "editor.reset", "Reset this bar" },
        { "cooldownManager", "layout", "editor.copyLayout", "Copy layout to other specializations" },
        { "cooldownManager", "basics", "editor.pickFrame", "Pick a frame" },
        { "cooldownManager", "spells", "spells.add", "Add spells" },
        { "cooldownManager", "spells", "spells.actions", "List actions" },
        { "nameplates", "auraWorkspace", "action.auraSpec", "DoTs by specialization", nil, "dropdown" },
        { "nameplates", "auraWorkspace", "action.auraSuggestion", "Add a DoT from MSUF", nil, "dropdown" },
        { "nameplates", "auraWorkspace", "action.auraCustom", "Custom aura ID", nil, "textinput" },
        { "nameplates", "auraWorkspace", "action.auraSample", "Preview DoT state", nil, "dropdown" },
    }
end
local function PrepareBarActions()
    return {
        { "addPlace", "Add data" },
        { "rename", "Rename bar" },
        { "manage", "Apply preset to this bar" }, { "duplicate", "Duplicate bar" },
        { "shared", "All bars" },
    }
end
-- Each place of a bar has these in its own editor; they are found on the bar's
-- data entry, which opens that editor.
local function PrepareQoLActions()
    return {
        xpBar = { { "resetSession", "Reset session" } },
        innervateCue = { { "target", "Use current player target" } },
        loadoutReminder = { { "test", "Show the reminder now" }, { "saveCurrent", "Save current build and loot spec" },
            { "clearSaved", "Clear saved selection" }, { "dungeonAbilities", "Set required abilities for this dungeon" } },
        dungeonPortals = { { "portals", "Choose dungeon portals" } },
    }
end

-- The names of a Quality of Life feature's color rules besides its own switch,
-- in English and translated; nil when it has none. They are searched on the
-- feature's color entry: the feature row's own text is cut at the host's limit.
local function FeatureColorWords(feature, checkpoint)
    local words
    for _, section in ipairs(feature.sections) do
        for _, rule in ipairs(P.SectionRules(feature.id, section, nil, checkpoint)) do
            if rule.color and not rule.hidden and rule.key ~= feature.switch then
                words = words or {}
                words[#words + 1], words[#words + 2] = rule.label, Tr(rule.label)
            end
        end
    end
    return words
end

-- An action renamed with its button keeps its former names as search words (English and translated).
local function FormerNameWords(names)
    local words = {}
    for _, name in ipairs(names) do words[#words + 1], words[#words + 2] = name, Tr(name) end
    return words
end

local function DataTextTerms(id, key, keywords)
    if id ~= "dataTexts" then return end
    local bar = key:match("^bar(%d+)%.")
    local name = bar and P.Suite.DataTextBarName(P.S.Config(id), tonumber(bar))
    if type(name) == "string" and name ~= "" then keywords[#keywords + 1] = name end
    if key:match("%.manage$") then
        keywords[#keywords + 1], keywords[#keywords + 2] = "Antique Footer preset", Tr("Antique Footer preset")
    end
    -- A bar is deleted from the top bar's one entry; the old name still finds it.
    if key == "action.deleteBars" then
        keywords[#keywords + 1], keywords[#keywords + 2] = "Remove bar", Tr("Remove bar")
    end
end

-- Opens the picker once the page is shown (the resolver runs before the host builds the page).
local function ResolveCDMSpecialization(pageKey, target)
    local page = P.CDMPage
    if type(target) ~= "table" or target.prepareKind ~= "suiteCDMSpec" or pageKey ~= page.PAGE then return end
    if P.Combat() then return false end
    C_Timer.After(0, function()
        local ui = page.ui
        if ui and ui.openSpecialization and not P.Combat() and not (ui.targets and ui.targets:IsShown()) then
            ui.openSpecialization()
        end
    end)
    return pageKey, { sectionId = page.PREVIEW_SECTION, label = target.label }
end

-- A spell's own options (Pages/CooldownManagerPopover.lua, P.CDMPage.FIELDS) open
-- by clicking the spell in the Spells list, so their rows lead to that list.
-- Options that follow a bar setting are found by that bar setting already.
local SPELL_OPTION_KINDS = { bool = "toggle", choice = "dropdown", number = "slider", color = "color",
    sound = "dropdown", spell = "textinput", icon = "textinput", text = "textinput" }
local SPELL_ACTIONS = { "Remove from bar", "Move to bar", "Reset this spell", "Copy to all specs", "Detach" }
local function AddSpellOptionRows(rows, pagesByKey, checkpoint)
    local spec, page = P.catalog.cooldownManager, P.CDMPage
    if not (spec and page and page.FIELDS and pagesByKey[spec.page] and P.Suite.Client.HasAddOn(spec.addon)) then return end
    if not page.spellSearchRegistered then
        page.spellSearchRegistered = P.Suite.HostBridge.RegisterSearchTargetResolver(P.M,
            "MSUF_Suite.CDMSpell", P.ResolveCDMSpellSearchTarget)
        P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.CDMSpecialization", ResolveCDMSpecialization)
    end
    local shown = {}
    for _, row in ipairs(rows) do
        if checkpoint then checkpoint() end
        if row.pageKey == spec.page and row.label then shown[row.label] = true end
    end
    local function Row(label, kind, alternative, key)
        local text = Tr(label)
        if shown[text] then return end
        shown[text] = true
        local keywords = { label, text, spec.title, Tr(spec.title) }
        if alternative then keywords[#keywords + 1], keywords[#keywords + 2] = alternative, Tr(alternative) end
        if key == "requireSpell1" or key == "excludeSpell1" then
            keywords[#keywords + 1], keywords[#keywords + 2] = "Talents", Tr("Talents")
            keywords[#keywords + 1], keywords[#keywords + 2] = "Conditions", Tr("Conditions")
        end
        rows[#rows + 1] = {
            pageKey = spec.page, kind = kind, label = text, sectionId = spec.page .. "_spells",
            searchSourceLabel = label,
            suiteModuleId = "cooldownManager", section = Tr("All spells"), keywords = keywords,
            prepareKind = "suiteCDMSpell", prepareValue = key,
        }
    end
    -- Rows made on the first open or search (CooldownManagerPopoverFields.lua).
    page.CompleteFields()
    for _, field in ipairs(page.FIELDS) do
        -- Both inline comparisons have the same title. Keep its search
        -- result on Glow at stacks regardless of which tab is painted first.
        if not field.bar and field.key ~= "stackIconOp" then
            Row(field.label, SPELL_OPTION_KINDS[field.kind] or "button", field.auraLabel, field.key)
        end
    end
    for i, label in ipairs(SPELL_ACTIONS) do Row(label, "button", nil, i) end
    -- The class/specialization picker opens from the header's More menu (F06): its result opens it.
    local words = {}
    for _, word in ipairs({ "Specialization", "Edit specialization", "Edit class", "Characters in this profile" }) do
        words[#words + 1], words[#words + 2] = word, Tr(word)
    end
    rows[#rows + 1] = {
        pageKey = spec.page, kind = "button", label = Tr("Specialization"), sectionId = page.PREVIEW_SECTION,
        searchSourceLabel = "Specialization",
        suiteModuleId = "cooldownManager", section = Tr(spec.title), keywords = words, prepareKind = "suiteCDMSpec",
    }
end

-- Add(id, key, label, sectionId, classification, kind, feature, extra) below.
local function AddDataTextBarRows(Add)
    local dataTexts = P.S.Config("dataTexts")
    local placeWords = {}
    for _, word in ipairs(PLACE_ACTION_WORDS) do placeWords[#placeWords + 1], placeWords[#placeWords + 2] = word, Tr(word) end
    for _, bar in ipairs(P.Suite.DataTextBarIDs(dataTexts)) do
        -- Every bar has the same actions, so each shows its bar's name as the section.
        local name = P.Suite.DataTextBarName(dataTexts, bar)
        local section = name ~= "" and name or nil
        for _, action in ipairs(BAR_ACTIONS) do
            Add("dataTexts", "bar" .. bar .. "." .. action[1], action[2], "suite_dataTexts_bar" .. bar, nil, nil, nil,
                { section = section, words = action[1] == "addPlace" and placeWords or nil })
        end
    end
end

-- Pages that list no mover: their displays move in MSUF Edit Mode, the menu's own button.
local NO_EDIT_ENTRY = { suite_hud = true, suite_tooltips = true }
local function AddQualityOfLifeRows(Add, checkpoint)
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        local sectionId = "suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]
        -- The Quality of Life page owns which features have an Edit Mode entry and its text (the line on a host with
        -- the toolbar's Edit Mode button, else the helper's button). The Battle.net toast's entry was a Skinning
        -- preview button that is gone: its X/Y rows carry the Edit Mode words.
        if P.QualityOfLifeEditElements[feature.id] and feature.id ~= "bnetToast"
                and not NO_EDIT_ENTRY[P.QoLView.GetFeaturePage(feature)] then
            local label, kind = P.QualityOfLifeEditEntry()
            Add(feature.id, "action.edit", label, sectionId, nil, kind, feature)
        end
        for _, action in ipairs(QOL_ACTIONS[feature.id] or {}) do
            Add(feature.id, "action." .. action[1], action[2], sectionId, nil, nil, feature)
        end
        if feature.id == "dailyComfort" then
            Add("parallelWindows", "enabled", "Keep Blizzard windows open", sectionId, "setting", "toggle", feature)
            Add("parallelWindows", "windowLimit", "Blizzard window limit", sectionId, "setting", "slider", feature)
        end
        local colorWords = FeatureColorWords(feature, checkpoint)
        if colorWords then
            local text = Tr("%s Colors"):format(Tr(feature.title))
            Add(feature.id, "action.colors." .. feature.switch, ("%s Colors"):format(feature.title), sectionId,
                nil, nil, feature, { words = colorWords, text = text })
        end
    end
end

local function AddDynamicEditorActions(Add)
    -- The bar switches ("Pet bar", "Action bar 3"): the action bar adapter's
    -- TargetKey lands each on its bar's visibility switch.
    for index, title in ipairs(P.Suite.ActionBarTitles) do
        Add("actionbars", "quick.bar" .. index, title, "suite_actionbars_actionbars_module", nil, "toggle")
    end
    -- Keybind Mode is a button of the page's top bar; a pending Reload UI sits in its More menu
    -- (that hit flashes the button, control view.more). The game's names for the mode and the
    -- key bindings count too (GlobalStrings, as QuickKeybind.xml and the Settings
    -- panel's Keybindings.lua show them).
    local keybindWords = {}
    for _, text in pairs({ QUICK_KEYBIND_MODE, KEY_BINDINGS, SETTINGS_KEYBINDINGS_LABEL }) do
        if type(text) == "string" and text ~= "" then keybindWords[#keybindWords + 1] = text end
    end
    Add("actionbars", "action.keybindMode", "Keybind Mode", "suite_actionbars_actionbars_module", nil, nil, nil,
        { words = keybindWords })
    if P.ReloadRequired("minimap") then
        Add("minimap", "reload", "Reload UI", "suite_minimap_minimap_shown")
    end
    if P.ReloadRequired("actionbars") then
        Add("actionbars", "view.more", "Reload UI", "suite_actionbars_actionbars_module", "ephemeral")
    end
    local listWords = {}
    for _, label in ipairs({ "Spell list", "All spells", "Show removed spells", "Reset to Blizzard's list", "Remove all spells",
        "Copy to other specializations", "Import current Blizzard layout", "Paste Blizzard layout", "Spell overrides", "Customized spells" }) do
        listWords[#listWords + 1], listWords[#listWords + 2] = label, Tr(label)
    end
    if P.CDMPage.ShowsShamanSetup() then
        listWords[#listWords + 1], listWords[#listWords + 2] = "Shaman starter setup", Tr("Shaman starter setup")
    end
    Add("cooldownManager", "spells.actions", "List actions", "suite_cooldownManager_spells", nil, nil, nil, { words = listWords })
    local auraDraft = P.NameplatesAuraDraft
    if auraDraft and auraDraft.ShowsFlameShockSetup() then
        Add("nameplates", "action.flameShock", "Track Flame Shock", "suite_nameplates_auraWorkspace")
    end
end

-- Old search results and saved favorites use the original action identity. A rebuilt editor
-- may show that action under a different group, on its toolbar, or in a part's palette.
-- Index only the page the host is currently resolving, at menu navigation time.
local actionTargets = {}
local function ActionTargets(page)
    local targets = {}
    local function Add(id, key, section, newKey, owner, prepare, kind)
        local old = P.Meta(page, id, key, "action").controlId
        if old then targets[old] = { key = newKey or key, owner = owner or id,
            section = section and (page .. "_" .. section) or nil, prepare = prepare, kind = kind } end
    end
    local function Same(id, section, keys)
        for key in keys:gmatch("%S+") do Add(id, key, section) end
    end
    if page == "suite_actionbars" then
        Same("actionbars", "actionBar_size", "editor.preset.row editor.preset.double editor.preset.grid editor.preset.column editor.find")
        Add("actionbars", "editor.extraAbility", "special_look")
        Add("actionbars", "action.keybindMode", "actionBar_shown")
        Add("keyAudit", "action.open", "keyAudit_shown", "keyAudit.open", "actionbars")
    elseif page == "suite_buffReminders" then
        Add("buffReminders", "action.planner.preparation", "more_preparation", "view.more", nil, nil, "ephemeral")
    elseif page == "suite_dataTexts" then
        Add("dataTexts", "action.clearGold", "dataOptions_gold")
        Add("dataTexts", "action.addBar", "bar_look")
        Add("dataTexts", "action.deleteBars", "more_deleteBars", "view.more", nil, nil, "ephemeral")
        Same("dataTexts", "dataOptions_crests", "chooseSeasonStages chooseCrestCurrencies")
    elseif page == "suite_bags" then
        for id, group in pairs({ inventoryArchive = "archive", restockPlanner = "stock", craftShopping = "craftShopping",
                currencyGoals = "currencyGoals", inventoryProtection = "protect" }) do
            Add(id, "action.open", "tools_" .. group)
        end
        Add("bankTransfer", "action.open", "bankTransfer_shown", "bankTransfer.open", "bags")
    elseif page == "suite_chat" then
        for _, action in ipairs({ "createTab", "renameTab", "deleteTabs" }) do
            Add("chat", action, "more_" .. action, "view.more", nil, nil, "ephemeral")
        end
        Same("chat", "history_history", "clearHistory searchHistory")
        Add("keywordAlerts", "action.open", "keywordAlerts_keywords", "open")
    elseif page == "suite_minimap" then
        Add("minimap", "reload", "minimap_shown")
        Add("minimap", "action.reload", "minimap_shown", "reload")
        Add("minimap", "action.rescan", "drawer_kept", "rescan", nil, "drawerHide")
        Add("minimap", "action.button_positions", "drawer_kept", "button_positions", nil, "drawerHide")
    elseif page == "suite_damageMeter" then
        for _, action in ipairs({ "reset_data", "add_window", "remove_window" }) do
            Add("damageMeter", "action." .. action, "more_" .. action, "view.more", nil, nil, "ephemeral")
        end
    elseif page == "suite_hud" then
        Add("xpBar", "action.resetSession", "xpBar_module")
        for _, tab in ipairs(P.PlannerSections) do
            local action = tab.key == "characters" and "openPlanner" or "planner." .. tab.key
            Add("planningTools", "action.open." .. tab.key, "planningTools_module", "action." .. action)
        end
        for id, key in pairs({ objectives = "backgroundColor", announcements = "backgroundColor",
                xpBar = "customFill", skyriding = "thrillColor", flightTimer = "backgroundColor",
                lootToastFilter = "backgroundColor" }) do
            local old = (id == "objectives" or id == "announcements") and "action.colors" or "action.colors.enabled"
            local control = P.Meta(page, id, old, "action").controlId
            if control then targets[control] = { owner = id, color = key } end
        end
    end
    actionTargets[page] = targets
    return targets
end

-- Visited headers retain hidden buttons. Saved results can still carry the
-- original action.reload identity, before the move to the header.
function P.IsMinimapReload(control)
    if not control then return false end
    local routes = actionTargets.suite_minimap or ActionTargets("suite_minimap")
    local route = routes[control]
    return route and route.key == "reload"
end

local function ResolveMovedAction(page, target)
    if type(target) ~= "table" or type(page) ~= "string" then return end
    -- (Data Bars' own switch is the page's module switch now, Menu/ModuleSwitch.lua: its hit needs no route.)
    -- While Cooldown Manager is off its page is the off card, which keeps this switch in its own section.
    if page == "suite_cooldownManager" and P.ModuleSwitch.On(page) and target.sectionId == page .. "_nativeCooldownVisibility_module"
            and target.settingKey == "msufsuite.nativeCooldownVisibility.enabled" then
        return page, P.Meta(page, "nativeCooldownVisibility", "enabled", "setting", page .. "_cooldownManager_module")
    end
    if target.settingKey or type(target.controlId) ~= "string" or not page:match("^suite_") then return end
    if page == "suite_hud" and not actionTargets[page] and not P.LoadEditors() then return end
    local targets = actionTargets[page] or ActionTargets(page)
    local route = targets[target.controlId]
    if not route then return end
    if route.key == "reload" and not P.ReloadRequired(route.owner) then return false end
    if not P.LoadEditors() then return end
    if route.color then
        local mod = P.EditorRegistry.Modules()[route.owner]
        if not mod then return end
        local part, group = mod.registry.HomeOf(route.color)
        if not part or not group then return end
        local section = mod.registry.SectionId(part, group)
        local color = P.Meta(page, route.owner, route.color, "setting", section)
        mod.searchHost.ResolveTarget(page, color)
        return page, { sectionId = section, label = target.label, suiteRevealOwner = route.owner, suiteRevealKey = route.color }
    end
    local focus = P.Meta(page, route.owner, route.key, route.kind or "action", route.section)
    focus.label = target.label
    if route.prepare then
        focus.suiteRevealOwner, focus.suiteRevealKey = route.owner, route.prepare
        local mod = P.EditorRegistry.Module(route.owner)
        mod.searchHost.ResolveTarget(page, P.Meta(page, route.owner, route.prepare, "setting", route.section))
    elseif page == "suite_hud" then
        local dest, overflow, args = P.EditorTargets.HUDOverflowAction(page, focus)
        if dest then return dest, overflow, args end
    end
    if focus.sectionId ~= target.sectionId or focus.controlId ~= target.controlId then return page, focus end
end
P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.MovedActions", ResolveMovedAction)

-- Each tile edits one setting. Its own control ID lets a search for a
-- currently hidden slider land on the tile that makes the slider available.
function P.ShapeFamilyMeta(family)
    local meta = P.Meta("suite_shapes", "shapes", family == "square" and "family" or "family." .. family)
    meta.settingKey = "msufsuite.shapes.family"
    return meta
end

local shapeGroups = {
    ["msufsuite.shapes.roundness"] = "rounded",
    ["msufsuite.shapes.slant"] = "slanted",
    ["msufsuite.shapes.lean"] = "slanted",
}
function P.ResolveShapeTarget(page, target)
    if page ~= "suite_shapes" or not target then return end
    local family = shapeGroups[target.settingKey]
    if family and P.Suite.Shape.Global() ~= family and not P.Suite.Shape.Draws(family) then
        return page, P.ShapeFamilyMeta(family), {}
    end
end
P.Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.Shapes", P.ResolveShapeTarget)

function P.AppendSearchActionRows(rows, pagesByKey, checkpoint)
    if not MODULE_ACTIONS then
        MODULE_ACTIONS, EDITOR_ACTIONS = PrepareModuleActions(), PrepareEditorActions()
        BAR_ACTIONS, QOL_ACTIONS = PrepareBarActions(), PrepareQoLActions()
        PLACE_ACTION_WORDS = { "Remove data", "Move earlier", "Move later", "Choose data source" }
    end
    -- Keep the source label for dictionary lookup. extra supplies formatted text and optional words or section.
    local function Add(id, key, label, sectionId, classification, kind, feature, extra)
        if checkpoint then checkpoint() end
        local spec = P.catalog[id]
        local pageKey = feature and P.QoLView.GetFeaturePage(feature) or P.QoLOwners.PageFor(id) or spec and spec.page
        local extension = pageKey == "gameplay" and P.GameplayPage.registered or pageKey == "opt_misc"
        if not pageKey or not (pagesByKey[pageKey] or extension) or not P.Suite.Client.HasAddOn(spec.addon) then return end
        local meta = P.Meta(pageKey, id, key, classification or "action", sectionId)
        local text = extra and extra.text or Tr(label)
        local keywords = { label, text, spec.title, Tr(spec.title) }
        DataTextTerms(id, key, keywords)
        if feature then
            keywords[#keywords + 1] = feature.title
            keywords[#keywords + 1] = Tr(feature.title)
        end
        for _, word in ipairs(extra and extra.words or {}) do keywords[#keywords + 1] = word end
        if key == "action.edit" then
            -- These layout fields are edited only by the feature's real
            -- Edit Mode mover. Search their labels on that entry point.
            for _, positionKey in ipairs({ "point", "x", "y", "panelX", "panelY", "mainX", "mainY", "focusX", "focusY" }) do
                local rule = spec.rules[positionKey]
                if rule and rule.hidden then
                    keywords[#keywords + 1] = rule.label
                    keywords[#keywords + 1] = Tr(rule.label)
                end
            end
        end
        rows[#rows + 1] = {
            pageKey = pageKey, kind = kind or "button", label = text,
            searchSourceLabel = not meta.settingKey and label or nil,
            sectionId = sectionId, controlId = meta.controlId, settingKey = meta.settingKey,
            suiteModuleId = id, suiteFeatureSwitch = feature and feature.id == id and feature.switch or nil,
            -- The page's own title: no client tag (F15).
            section = extra and extra.section or feature and P.QoLView.FeatureTitle(feature) or Tr(spec.title), keywords = keywords,
        }
    end

    for _, id in ipairs(P.order) do
        local spec = P.catalog[id]
        for _, action in ipairs(MODULE_ACTIONS[id] or {}) do
            Add(id, "action." .. action[1], action[2], spec.page .. "_" .. id .. "_module", nil, nil, nil,
                action[3] and { words = FormerNameWords(action[3]) })
        end
    end
    for _, action in ipairs(EDITOR_ACTIONS) do
        local spec = P.catalog[action[1]]
        if spec then
            Add(action[1], action[3], action[4], spec.page .. "_" .. action[2], action[5], action[6], nil,
                action[7] and { words = FormerNameWords(action[7]) })
        end
    end
    AddDynamicEditorActions(Add)
    AddDataTextBarRows(Add)
    for _, preset in ipairs(P.Suite.DataTextPresets) do
        Add("dataTexts", "preset." .. preset.id, preset.title, "suite_dataTexts_presets")
    end
    P.AppendToolSearchActions(Add)
    AddQualityOfLifeRows(Add, checkpoint)
    AddSpellOptionRows(rows, pagesByKey, checkpoint)
    P.AppendGraphicsSearchRows(rows)
end

local function ModuleAvailable(id)
    return P.catalog[id] ~= nil and P.Available(id) == true
end

-- Which data bars exist and the values their rows' text comes from (bar names, place sources).
function P.SearchDataBarsSignature()
    if not ModuleAvailable("dataTexts") then return "" end
    local Suite, config, parts = P.Suite, P.S.Config("dataTexts"), {}
    for _, bar in ipairs(Suite.DataTextBarIDs(config)) do
        parts[#parts + 1] = bar .. "=" .. Suite.DataTextBarName(config, bar)
        for slot = 1, Suite.DataTextSlotLimit do parts[#parts + 1] = tostring(config["bar" .. bar .. "Slot" .. slot]) end
    end
    return table.concat(parts, "\031")
end

-- The host shows a separate On/Off action on every switch result. A read only returns the current state
-- (nil hides the action); a write goes the page's own way, with its undo step.
function P.SearchFeatureSwitch(row, value)
    local feature = row.suiteQoLFeature
    if P.Combat() or not ModuleAvailable(feature.id) then return end
    local current = P.QoLView.GroupEnabled(feature)
    if type(value) ~= "boolean" or value == current then return current end
    P.QoLView.SetGroupEnabled(feature, value)
    return P.QoLView.GroupEnabled(feature)
end
-- Any other switch: the page's own row for the rule (P.RuleRow and its page decorators), made on first use.
-- A "Hide ..." rule named by the line it hides is On while its value is false (EditorSearchHost.OnValue).
local function RuleSwitch(row, value)
    if P.Combat() then return end
    local id, data, on = row.suiteSwitchModule, row.suiteSwitchRow, not row.suiteSwitchInverted
    local rule = P.catalog[id].rules[row.suiteSwitchKey]
    if not ModuleAvailable(id) or not P.RuleEnabled(id, rule) then return end
    if not data then
        data = P.RuleRow(row.pageKey, id, rule, nil, row.sectionId)
        if not (data and data.kind == "toggle") then return end
        row.suiteSwitchRow = data
    end
    local current = (data.get() == true) == on
    if type(value) ~= "boolean" or value == current then return current end
    data.set(value == on)
    return (data.get() == true) == on
end
local function AddRuleSwitch(row)
    if row.kind ~= "toggle" or row.searchSwitch or not row.settingKey then return end
    local id, key = row.settingKey:match("^msufsuite%.([^.]+)%.(.+)$")
    local spec = id and P.catalog[id]
    local rule = spec and spec.rules[key]
    if rule and type(rule.default) == "boolean" and not rule.choices then
        row.searchSwitch, row.suiteSwitchModule, row.suiteSwitchKey = RuleSwitch, id, key
    end
end

-- Players' own words for a result (Menu/SearchWords.lua), indexed with its search words.
-- A missing field on P would trigger the editor loader on older hosts.
P.searchRank = P.M.Search and P.M.Search.Rank or false
P.supportsKeywordSets = P.M.Search and P.M.Search.KEYWORD_SETS or false
local function AddPlayerWords(row)
    -- Only a host that ranks words below names (8.0's Search.Rank); 7.0 would rank them above feature aliases.
    -- Without the generated SearchWords.lua the rows keep their own keywords.
    if not (P.SearchWordsFor and P.searchRank) then return end
    local words = P.SearchWordsFor(row)
    if not words then return end
    local list = row.keywords
    if type(list) == "table" then list[#list + 1] = words
    else row.keywords = list and { list, words } or { words } end
end

-- The inspector supplies context outside the control itself. Keep that context
-- in the global list too, where several controls otherwise have the same name.
local zoomLabels = { zoomInScale = "Zoom in", zoomOutScale = "Zoom out",
    drawerScale = "Addon button drawer", buttonCompartmentScale = "Addon compartment button" }
local headerLabels = { settings = "Window settings", reset = "Clear combat data", session = "Fight",
    type = "Meter", target = "Filter damage by target" }
local function NameSearchSetting(row)
    local id, key = row.suiteModuleId, row.suiteRuleKey
    if not key then return end
    local context
    if id == "characterPanel" then
        local slot = key:match("^characterBindingSlot(%d+)$")
        if slot then
            local binding = P.Suite.CharacterBindings.Slots[tonumber(slot)]
            if binding then row.label = binding.label end
        elseif key:match("BindingTab$") then
            for _, binding in ipairs(P.Suite.CharacterBindings.Native) do
                if binding.key == key then row.label = binding.label .. " - " .. row.label break end
            end
        end
    elseif id == "minimap" then
        context = zoomLabels[key]
    elseif id == "damageMeter" then
        local button = key:match("^(%l+)Offset[XY]$") or key:match("^(%l+)Size$")
        context = headerLabels[button]
    elseif id == "soundProfiles" or id == "battleRes" or id == "lootWindow" then
        local rule = P.catalog[id].rules[key]
        if rule and rule.sectionTitle and not (row.section or ""):find(Tr(rule.sectionTitle), 1, true) then
            context = rule.sectionTitle
        end
    elseif id == "actionbars" and key:match("UseGlobalVisibility$")
        or id == "nameplates" and (key:match("FadeOutOfCombat$") or key:match("FadeNotInPull$")) then
        row.label = Tr(P.catalog[id].rules[key].label)
    elseif id == "questProgress" and (key == "questTitleColor" or key == "questTitleSize")
        or id == "announcements" and key == "achievementColor" then
        context = P.catalog[id].title
    end
    if context then row.label = Tr(context) .. " - " .. row.label end
end

-- Last step of every kept result: its switch action and its players' words.
function P.FinishSearchRow(row)
    NameSearchSetting(row)
    AddRuleSwitch(row)
    AddPlayerWords(row)
end
