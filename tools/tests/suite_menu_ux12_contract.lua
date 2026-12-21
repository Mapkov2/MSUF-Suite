-- UX12 on the shared menu, as a player meets it: every question's buttons say what they do on both dialog paths
-- (the Suite's own and Blizzard's); a greyed row or part says why in one of four forms; a requirement on another
-- module's setting gets its line; a shared setting stands in every part it names with one home and one search
-- entry; no overlay shows its id; a module that is off says so with the way to turn it on (in the Suite, and in
-- the game's AddOns list); the part reset names the part and what it resets; the Quality of Life Edit Mode search
-- row reads as the page shows it, the Battle.net toast has none, and old favourites still land. The HUD tab row's
-- fixed overflow set is pinned on the real host in suite_menu_geometry_contract.lua.
-- Usage: lua suite_menu_ux12_contract.lua <Suite root> [flavor] [one section]
local root = assert(arg[1], "repository root required")
local only = arg[3]
SUITE_OPTIONS_FIXTURE = true
-- The Minimap page is an editor-shell page: its lowercase frame fields read as unset.
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
SUITE_OPTIONS_FIXTURE = nil
local P, M, S = F.optionsNS, F.M, F.S
local Tr, LINK = P.Tr, " \226\128\186"
local order, sections = {}, {}
local function Section(name, run)
    order[#order + 1], sections[name] = name, run
end
local function Context(key, width)
    local ctx = { key = key, width = width or 1100, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        entry = { sections = {} }, SetContentHeight = function() end }
    F.SetCurrent(ctx)
    return ctx
end
local function Refresh(ctx)
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
end
-- Every text the menu writes through P.SetTranslatedText while run() runs.
local function Texts(run)
    local texts, set = {}, P.SetTranslatedText
    P.SetTranslatedText = function(region, text)
        if type(text) == "string" then texts[#texts + 1] = text end
        return set(region, text)
    end
    local result = run()
    P.SetTranslatedText = set
    return texts, result
end
local function Has(texts, wanted)
    for _, text in ipairs(texts) do
        if text == wanted then return true end
    end
    return false
end
local function Saved(config)
    local copy = {}
    for key, value in pairs(config) do copy[key] = value end
    return function()
        for key in pairs(config) do config[key] = nil end
        for key, value in pairs(copy) do config[key] = value end
    end
end

-- The verb and Cancel reach the Suite's dialog (S.Confirm) and Blizzard's (StaticPopup_ShowCustomGenericConfirmation).
Section("confirm", function()
    assert(P.S == S, "probe: the options ask another Suite runtime")
    local confirm, show, hide = S.Confirm, StaticPopup_ShowCustomGenericConfirmation, StaticPopup_Hide
    local asked, shown
    S.Confirm = function(key, data) asked = { key = key, data = data } end
    P.ClearCharacterGold()
    assert(asked and asked.key == "options:clear-character-gold", "the Suite's dialog did not get the question")
    assert(asked.data.acceptText == Tr("Clear") and asked.data.cancelText == Tr("Cancel"),
        "the Suite's dialog lost the verb or Cancel: " .. tostring(asked.data.acceptText))
    S.Confirm = nil
    StaticPopup_ShowCustomGenericConfirmation = function(data) shown = data end
    StaticPopup_Hide = function() end
    P.ClearCharacterGold()
    S.Confirm, StaticPopup_ShowCustomGenericConfirmation, StaticPopup_Hide = confirm, show, hide
    assert(shown and shown.text_arg1 == asked.data.text_arg1, "Blizzard's dialog did not get the question")
    assert(shown.acceptText == Tr("Clear") and shown.cancelText == Tr("Cancel"),
        "Blizzard's dialog lost the verb or Cancel: " .. tostring(shown.acceptText))
end)

-- F01 / N12: "Set in <source> ›", "Turn on <row> ›", "Not available on this client.", "Not available in combat.".
Section("status", function()
    local rules, config = P.catalog.minimap.rules, S.Config("minimap")
    local restore, combat, available = Saved(config), P.Combat, P.Available
    config.enabled = true
    P.Combat = function() return true end
    local ok, why = P.RuleEnabled("minimap", rules.infoClock24Hour, nil, true)
    P.Combat = combat
    assert(ok == false and why == Tr("Not available in combat."), "a row greyed in combat says: " .. tostring(why))
    P.Available = function() return false end
    ok, why = P.RuleEnabled("minimap", rules.infoClock24Hour, nil, true)
    P.Available = available
    assert(ok == false and why == Tr("Not available on this client."), "a row the client lacks says: " .. tostring(why))
    -- A row waiting for a switch names it and gives its key (the inspector's line links it).
    local key, rule
    for name, candidate in pairs(rules) do
        if not rule and candidate.enableKey and rules[candidate.enableKey] and not rules[candidate.enableKey].enableKey then
            key, rule = name, candidate
        end
    end
    assert(rule, "probe: no Minimap setting waits for a switch")
    config[rule.enableKey] = false
    local need
    ok, why, need = P.RuleEnabled("minimap", rule, nil, true)
    restore()
    assert(ok == false and need == rule.enableKey, key .. " does not name the switch it waits for")
    assert(why == Tr("Turn on \"%s\" to change this."):format(Tr(rules[rule.enableKey].label)), "the switch reason changed: " .. why)
    assert(P.StatusLine("set", "Anchor") == Tr("Set in %s"):format("Anchor") .. LINK, "the Set in form changed")
    assert(P.StatusLine("turnOn", "Clock") == Tr("Turn on %s"):format("Clock") .. LINK, "the Turn on form changed")
end)

-- E36 / E35 and L20 on a built editor (Minimap): a part that is off says "Turn on <part> ›" and the line turns it
-- on; the part's Reset asks "Reset <part> to defaults?" with up to three settings and their values, then "and N more", Reset / Cancel.
Section("inspector", function()
    local mod, config = P.EditorRegistry.Module("minimap"), S.Config("minimap")
    local restore = Saved(config)
    config.enabled, config.infoWeather = true, false
    M.pages.suite_minimap.build(Context("suite_minimap"))
    local registry, ui = mod.registry, mod.nav.ui
    local part = registry.Part("weather")
    assert(mod.nav.SelectPart("weather"), "the weather part cannot be selected")
    mod.inspector.Refresh(ui, true)
    local inspector, reason = ui.inspector, ui.inspector.reason
    local label = Tr(registry.Label(part, inspector.kind) or part.label)
    local tile
    for _, row in pairs(mod.allSettings.Current(ui).groups.picker.rows) do
        for _, widget in ipairs(row.widgets) do
            if widget.part == part then tile = widget end
        end
    end
    assert(tile, "the weather tile is missing")
    assert(tile.tick:IsShown() and not reason:IsShown(), "weather needs one visible switch without a duplicate instruction")
    tile.tick:GetScript("OnClick")(tile.tick)
    assert(config.infoWeather == true, "the weather tile did not turn the part on")

    local keys = {}
    for _, group in ipairs(registry.GroupsFor(part)) do
        for _, key in ipairs(registry.SettingsFor(part, group)) do
            local rule = mod.rows.Rule(key)
            if rule and rule.label and #keys < 7 then keys[#keys + 1] = key end
        end
    end
    assert(#keys == 7, "probe: the weather part has fewer than seven named settings")
    local first = keys[1]
    local target = mod.rows.LookValue(first)
    assert(type(target) == "number", "weather text width must have a numeric target")
    config[first] = target + 1
    local changed, confirm, asked = mod.inspector.ChangedKeys, P.Confirm, nil
    mod.inspector.ChangedKeys = function() return keys end
    P.Confirm = function(key, text, _, yes, no) asked = { key = key, text = text, yes = yes, no = no } end
    inspector.statusReset:GetScript("OnClick")(inspector.statusReset)
    mod.inspector.ChangedKeys, P.Confirm = changed, confirm
    restore()
    local names = {}
    for index = 1, 3 do
        local key = keys[index]
        names[index] = Tr(registry.Setting(key).label or mod.rows.Rule(key).label)
    end
    names[1] = names[1] .. "   " .. mod.rows.Format(first, target + 1) .. " > " .. mod.rows.Format(first, target)
    local question = Tr("Reset %s to defaults?"):format(label) .. "\n\n" .. table.concat(names, "\n") .. "\n"
        .. Tr("and %d more"):format(4)
    assert(asked and asked.text == question, "the part reset asks: " .. tostring(asked and asked.text))
    assert(asked.yes == Tr("Reset") and asked.no == Tr("Cancel"), "the part reset's buttons are not Reset / Cancel")
end)

-- E12 and E6: a shared setting stands in the parts it names, keeps one home, one search entry and the switch of its
-- own part; its row says where it applies. A requirement on another module's setting (Tooltips: tooltipDetails)
-- gets its line, with "Set in <part> ›" (a link line) where that setting stands in another part.
Section("shared", function()
    assert(P.LoadEditors(), "the editors did not load")
    local mod = P.EditorShell.Ensure(P.EditorRegistry.Module("tooltipAppearance"))
    local registry, KEY = mod.registry, "tooltipDetails:enabled"
    local home = registry.Part("tooltip")
    -- Whether the part's rows (rows.Plan) show the key; own: whether the part's own settings list it.
    local function Holds(name, own)
        local part = registry.Part(name)
        for _, group in ipairs(registry.ShownGroupsFor(part, "all")) do
            for _, key in ipairs(own and registry.SettingsFor(part, group, "all") or {}) do
                if key == KEY then return true end
            end
            for _, row in ipairs(own and {} or mod.rows.Plan(part, group, "all")) do
                for _, key in ipairs(row.keys) do
                    if key == KEY then return true end
                end
            end
        end
        return false
    end
    assert(registry.HomeOf(KEY) == home, "the shared setting left its home part")
    for _, name in ipairs({ "tooltip", "position", "border" }) do assert(Holds(name), KEY .. " has no row in the part " .. name) end
    assert(not Holds("header"), KEY .. " stands in a part it does not name")
    assert(Holds("tooltip", true) and not Holds("border", true), "the shared setting became a setting of the Border part")
    for _, key in ipairs(registry.PresenceFor(registry.Part("border"), "all")) do
        assert(key ~= KEY, "the shared setting became the Border part's switch")
    end
    local entries = 0
    for _, entry in ipairs(mod.search.Entries()) do
        if entry.key == KEY then entries = entries + 1 end
    end
    assert(entries == 1, ("the shared setting has %d search entries"):format(entries))
    local names = {}
    for _, name in ipairs({ "tooltip", "lines", "position", "border" }) do
        local part = registry.Part(name)
        names[#names + 1] = Tr(registry.Label(part, "all") or part.label)
    end
    assert(registry.AppliesTo(KEY, "all") == Tr("Applies to: %s"):format(table.concat(names, ", ")),
        "the shared setting does not say where it applies: " .. tostring(registry.AppliesTo(KEY, "all")))

    local detail = Tr(P.catalog.tooltipDetails.rules.enabled.label)
    local text, away = registry.RequiresText(KEY .. "=true", registry.Part("border"), "all")
    assert(text and text:find("\"" .. detail .. "\"", 1, true) and away == nil,
        "a Tooltips row that needs " .. KEY .. " has no requirement line: " .. tostring(text))
    local where
    text, away, where = registry.RequiresText(KEY .. "=true", registry.Part("header"), "all")
    assert(text and text:find("\"" .. detail .. "\"", 1, true) and away == KEY
        and where == Tr("Set in %s"):format(Tr(registry.Label(home, "all") or home.label)) .. LINK,
        "a requirement standing in another part does not link there: " .. tostring(where))
end)

-- E38: every overlay of every editor has a name; none shows its id.
Section("overlays", function()
    assert(P.LoadEditors(), "the editors did not load")
    local named = 0
    for id, mod in pairs(P.EditorRegistry.Modules()) do
        if mod.registry and mod.spec then
            P.EditorShell.Ensure(mod)
            mod.registry.Duplicates()
            for key, record in pairs(mod.index.owner) do
                local overlay = type(record.editor) == "string" and record.editor:match("^overlay:(.+)$")
                if overlay then
                    local title = mod.rows.OverlayTitle(overlay, record)
                    assert(title ~= "" and title ~= overlay, id .. ": the overlay of " .. key .. " shows its id " .. overlay)
                    named = named + 1
                end
            end
        end
    end
    assert(named > 0, "probe: no editor has an overlay")
end)

-- SO-38: a module off in the Suite says "<Module> is off. Turn on <Module> ›" on its card (no " - Off" title suffix);
-- one off in the game's AddOns list names the module and where to turn it on, and once it is on there "Reload" asks.
Section("off", function()
    local config = S.Config("minimap")
    local restore = Saved(config)
    config.enabled = false
    local ctx = Context("suite_minimap", 720)
    local texts, body = Texts(function()
        local card = P.ModuleCard(ctx, F.W.PageBuilder(ctx), "suite_minimap", "minimap", nil, { title = "Basics" })
        Refresh(ctx)
        return card
    end)
    restore()
    local title = Tr(P.catalog.minimap.title)
    assert(Has(texts, Tr("%s is off."):format(title) .. " " .. Tr("Turn on %s"):format(title) .. LINK),
        "the card of a module that is off does not say so: " .. table.concat(texts, " | "))
    local entry = P.HM.GetSectionEntry(body)
    assert(entry and entry.label:GetText() == Tr("Basics"), "the card title carries a suffix: " .. tostring(entry and entry.label:GetText()))

    local addons, on = {}, false
    for _, id in ipairs(P.Suite.SuiteOrder) do
        if (P.QoLOwners.PageFor(id) or P.catalog[id].page) == "suite_minimap" then addons[P.catalog[id].addon] = true end
    end
    local client, button, confirm = P.Suite.Client, P.Button, P.Confirm
    local enabled, reload, asked = client.AddOnEnabled, nil, nil
    client.AddOnEnabled = function(name)
        if addons[name] then return on end
        return enabled(name)
    end
    P.Button = function(c, parent, label, ...)
        local made = button(c, parent, label, ...)
        if label == "Reload" then reload = made end
        return made
    end
    ctx = Context("suite_minimap", 720)
    ctx.wrapper = F.Widget("Frame")
    texts = Texts(function()
        M.pages.suite_minimap.build(ctx)
        Refresh(ctx)
    end)
    P.Button = button
    local name
    for _, page in ipairs(P.pages) do
        if page.key == "suite_minimap" then name = Tr(page.label) end
    end
    assert(Has(texts, Tr("%s is turned off in the game's AddOns list."):format(name) .. "\n"
        .. Tr("Turn it on there: game menu \226\128\186 AddOns.")), "the AddOns list notice changed: " .. table.concat(texts, " | "))
    assert(reload and not reload:IsShown(), "Reload shows while the module is still off in the AddOns list")
    on = true
    Refresh(ctx)
    P.Confirm = function(key, text, _, yes, no) asked = { key = key, text = text, yes = yes, no = no } end
    if reload:IsShown() then reload:GetScript("OnClick")(reload) end
    P.Confirm, client.AddOnEnabled = confirm, enabled
    assert(asked and asked.text == Tr("%s starts after a reload. Reload now?"):format(name)
        and asked.yes == Tr("Reload") and asked.no == Tr("Not now"), "Reload does not ask with Reload / Not now")
end)

-- The Quality of Life Edit Mode search row reads as the page shows it (the line beside the menu's Edit Mode button,
-- else the helper's button); the Battle.net toast's gone button has no row.
Section("search", function()
    local LINE, MOVE = "Use Move & resize (top right) to change position.", "Move / resize in Edit Mode"
    local pages = {}
    for key in pairs(M.pages) do pages[key] = true end
    local function Edit(id)
        local rows = {}
        P.AppendSearchActionRows(rows, pages)
        local found
        for _, row in ipairs(rows) do
            local edit = row.controlId and row.controlId:find("%.action%.edit$")
            assert(not (edit and row.suiteModuleId == "bnetToast"), "the Battle.net toast kept a search row to its gone button")
            if edit and row.suiteModuleId == id then found = row end
        end
        return assert(found, id .. " lost its Edit Mode search row")
    end
    local fields = { "IsMSUFEditModeActive", "IsEditModeCombatLocked", "ParkMenuForEditMode", "dashboardToolbarEditModeButton" }
    local saved = {}
    for index, field in ipairs(fields) do saved[index] = M[field] end
    M.IsMSUFEditModeActive, M.IsEditModeCombatLocked = function() return false end, function() return false end
    M.ParkMenuForEditMode, M.dashboardToolbarEditModeButton = function() end, nil
    local row = Edit("durabilityAlert")
    assert(row.label == Tr(MOVE) and row.kind == "button", "without the Edit Mode button the row reads " .. row.label)
    M.dashboardToolbarEditModeButton = CreateFrame("Button")
    row = Edit("durabilityAlert")
    for index, field in ipairs(fields) do M[field] = saved[index] end
    assert(row.label == Tr(LINE) and row.kind == "label", "beside the Edit Mode button the row reads " .. row.label)
end)

-- Old favourites to the Battle.net toast's Edit Mode button and to the micro menu's Move land without an error.
Section("favourites", function()
    local targets = {
        P.Meta("suite_skin", "bnetToast", "action.edit", "action", "suite_qualityOfLife_bnetToast_bnet_toast"),
        P.Meta("suite_skin", "skin", "micro.move", "action"),
    }
    local asked = 0
    for _, target in ipairs(targets) do
        for name, resolve in pairs(M.searchResolvers) do
            local page = resolve("suite_skin", target)
            assert(page == nil or M.pages[page], name .. " sends " .. tostring(target.controlId) .. " to " .. tostring(page))
            asked = asked + 1
        end
    end
    assert(asked > 2 * 10, "probe: the menu has too few search target resolvers")
end)

local ran = 0
for _, name in ipairs(order) do
    if not only or only == name then
        sections[name]()
        ran = ran + 1
    end
end
assert(ran > 0, "no section named " .. tostring(only))
print(("PASS menu UX12 (%d sections): dialog labels, status forms, inspector reason and reset question, shared rows,"
    .. " overlay names, off lines, Edit Mode search row, old favourites"):format(ran))
