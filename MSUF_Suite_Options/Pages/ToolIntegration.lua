local _, P = ...
local S = P.S
P.OwnedTools = {
    keyAudit = "Review actions and keys", currencyGoals = "Manage currency goals",
    keywordAlerts = "Manage keyword alerts", inventoryArchive = "Open inventory tool",
    restockPlanner = "Open inventory tool", craftShopping = "Open inventory tool", bankTransfer = "Open inventory tool",
}
local QOL_CATEGORY = {
    inventoryProtection = "merchants", mailTemplates = "everydayAutomation", mailReceipts = "interfaceChat",
    waypointLists = "mapTravel",
    soundProfiles = "everydayAutomation", notificationHistory = "interfaceChat",
}
function P.ExtendQoLTools(groups, categories)
    for _, group in ipairs(P.QoLComfortGroups) do groups[#groups + 1] = group end
    for _, source in ipairs({ P.InventoryToolGroups, P.EverydayToolGroups }) do
        for _, group in ipairs(source) do
            if QOL_CATEGORY[group.id] then groups[#groups + 1] = group end
        end
    end
    for _, category in ipairs(categories) do
        for _, target in ipairs(category.tabs or { category }) do
            for id, owner in pairs(QOL_CATEGORY) do
                if target.id == owner then target.keys[#target.keys + 1] = id .. ".enabled" end
            end
        end
    end
end

local function NativeZoneMapControl(ctx, details, page, id, section, y, width)
    local cvar, label = "showBattlefieldMinimap", P.Tr("Show Blizzard's small zone map")
    local function Shown()
        local value = C_CVar.GetCVar(cvar)
        if P.Suite.Public(value) and type(value) == "string" then return value == "1" end
    end
    local function CanToggle()
        local blocked = DISALLOW_FRAME_TOGGLING
        return not P.Combat() and P.Suite.Public(blocked) and not blocked
    end
    local row = P.Meta(page, id, "action.zoneMap", "action", section)
    row.id, row.label, row.kind, row.get = "nativeZoneMap", label, "toggle", Shown
    row.set = function(wanted)
        if not CanToggle() then return end
        local current = Shown()
        if current ~= nil and current ~= wanted then ToggleBattlefieldMap() end
    end
    local grid = P.W.SettingsRows(ctx, details, { x = 16, y = y, width = width, columns = 1, rows = { row } })
    local toggle = grid.controls.nativeZoneMap
    P.M.RegisterControlMetadata(toggle, row, label, "toggle")
    local function Refresh()
        local shown = Shown()
        toggle:SetChecked(shown == true)
        P.W.SetControlEnabled(toggle, shown ~= nil and CanToggle())
    end
    local function OnShow()
        toggle:RegisterEvent("CVAR_UPDATE")
        Refresh()
    end
    toggle:SetScript("OnEvent", function(_, _, name)
        local key = P.Suite.PublicText(name)
        if key and key:lower() == "showbattlefieldminimap" then Refresh() end
    end)
    toggle:HookScript("OnShow", OnShow)
    toggle:HookScript("OnHide", function() toggle:UnregisterEvent("CVAR_UPDATE") end)
    if toggle:IsVisible() then OnShow() else Refresh() end
    P.M.TrackRefresh(ctx, Refresh)
    return grid.bottomY
end

local function NavigationHUDActions(ctx, details, id, section, y, width)
    local page, Text, PublicText = "suite_qualityOfLife", P.Tr, P.Suite.PublicText
    local command, defaultKey = "MSUFSUITE_TOGGLE_MAP_OVERLAY", "SHIFT-M"
    local function Ready() return S.Status(id) == "Active" end
    local function HasMover(element)
        return Ready() and S.HasOwnedMover(id, element)
    end
    P.Button(ctx, details, "Toggle map overlay", 16, y, width, function() P.Suite.ToggleMapOverlay() end,
        Ready, P.Meta(page, id, "action.toggleMap", "action", section))
    local keys = P.Button(ctx, details, "Open Blizzard key bindings", 16, y - 34, width, function()
        Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID, "MSUF Suite")
    end, nil,
        P.Meta(page, id, "action.mapShortcut", "action", section), { wrap = true })
    local function UpdateKeyLabel()
        local key = GetBindingKey and PublicText((GetBindingKey(command)))
        if Ready() and PublicText(GetBindingAction(defaultKey, true)) == command then
            key = defaultKey
        end
        local label = key and GetBindingText and PublicText(GetBindingText(key)) or key or Text("No shortcut assigned")
        local text = Text("Map overlay shortcut (%s)"):format(label)
        if keys.mapShortcutLabel ~= text then
            P.SetButtonText(keys, text)
            keys.mapShortcutLabel = text
        end
    end
    local function KeyRowShown()
        keys:RegisterEvent("UPDATE_BINDINGS")
        UpdateKeyLabel()
    end
    keys:SetScript("OnEvent", UpdateKeyLabel)
    keys:HookScript("OnShow", KeyRowShown)
    keys:HookScript("OnHide", function() keys:UnregisterEvent("UPDATE_BINDINGS") end)
    if keys:IsVisible() then KeyRowShown() else UpdateKeyLabel() end
    P.M.TrackRefresh(ctx, UpdateKeyLabel)
    y = NativeZoneMapControl(ctx, details, page, id, section, y - 44 - keys:GetHeight(), width) - 8
    P.Button(ctx, details, "Move map overlay", 16, y, width, function() P.MoveOnScreen(id, "map", true) end,
        function() return HasMover("map") end, P.Meta(page, id, "action.moveMap", "action", section))
    P.Button(ctx, details, "Move compass", 16, y - 34, width, function() P.MoveOnScreen(id, "compass", true) end,
        function() return P.Get(id, "showCompass") and HasMover("compass") end,
        P.Meta(page, id, "action.moveCompass", "action", section))
    return y - 74
end

function P.BuildNewToolActions(ctx, details, id, section, y, width)
    if id == "navigationHUD" then return NavigationHUDActions(ctx, details, id, section, y, width) end
    if id == "manualRolls" then
        P.Button(ctx, details, "Open manual rolls", 16, y, width,
            function() S.instances.manualRolls:Open() end,
            function() return not P.Combat() and S.Status(id) == "Active" end,
            P.Meta("suite_qualityOfLife", id, "action.open", "action", section))
        return y - 38
    end
    if id == "autoUprank" then
        local function Running()
            local helper = S.instances.autoUprank
            return helper ~= nil and helper.active == true
        end
        local page = P.QoLOwners.PageFor(id) or "suite_qualityOfLife"
        local help = P.Description(details,
            [[Updates eligible placed ranks to your highest learned rank.
Turn on Also replace deliberately lower ranks to include ranks you placed on purpose. Exceptions always apply.]],
            16, y, width)
        y = y - math.max(14, help:GetStringHeight() or 14) - 12
        P.Button(ctx, details, "Update placed spell ranks now", 16, y, width,
            function() if Running() then S.instances.autoUprank:UpdatePlacedRanks() end end, Running,
            P.Meta(page, id, "action.updateRanks", "action", section))
        return y - 38
    end
    if id == "macroBuilder" then
        P.Button(ctx, details, "Open macro workshop", 16, y, width,
            function() P.Suite.Menu.Open("suite_macros") end, nil,
            P.Meta("suite_qualityOfLife", id, "action.open", "action", section))
        return y - 38
    end
    y = P.BuildQoLComfortActions(ctx, details, id, section, y, width)
    y = P.BuildInventoryToolActions(ctx, details, id, section, y, width)
    y = P.BuildPlanningToolsActions(ctx, details, id, section, y, width)
    return P.BuildEverydayToolActions(ctx, details, id, section, y, width)
end

local function Prepare(body, widget, page, id, key, kind, label, reveal)
    if key == "enabled" then label = P.catalog[id].title end
    local entry = { widget = widget, rule = { key = key, label = label },
        meta = P.Meta(page, id, key, kind, page .. "_" .. id .. "_module") }
    if reveal then
        P.HM.SetSearchTargetPrepare(widget, reveal)
        P.RegisterWorkspaceSearch(widget, entry.meta, entry.rule, "suiteWorkspace", reveal, label)
    elseif page == "suite_actionbars" then P.ActionBarMenu.Prepare(body, { entry })
    elseif body._suiteWorkspace then P.MenuWorkspace.Prepare(body, { entry })
    else P.RegisterWorkspaceSearch(widget, entry.meta, entry.rule) end
end

-- Helpers keep their own switch and reset even when the page's styling is off.
function P.BuildOwnedTool(ctx, builder, id, reveal)
    if not P.Available(id) then return end
    local spec, rules = P.catalog[id], {}
    for _, rule in ipairs(spec.controls) do
        if rule.key ~= "enabled" and not rule.hidden then rules[#rules + 1] = rule end
    end
    local page, section = spec.page, spec.page .. "_" .. id .. "_module"
    local function Ready() return not P.Combat() and S.instances[id] and S.instances[id].active == true end
    P.ModuleCard(ctx, builder, page, id, {
        { P.OwnedTools[id], function() if Ready() then S.instances[id]:Open() end end, Ready, key = "open" },
    }, { title = spec.title, open = false,
        -- The switch stays the player's choice; a tool without settings has nothing to reset.
        reset = function() return #rules == 0 or P.ResetRules(id, rules) end,
        prepareControl = function(body, widget, key, kind, label) Prepare(body, widget, page, id, key, kind, label, reveal) end,
        buildBody = function(body, y, width)
            local bottom, entries = P.RuleGrid(ctx, body, page, id, rules, y, width, nil, section)
            for _, entry in ipairs(entries) do
                entry.meta = P.Meta(page, id, entry.rule.key, "setting", section)
            end
            if page == "suite_actionbars" then P.ActionBarMenu.Prepare(body, entries)
            else P.MenuWorkspace.Prepare(body, entries) end
            return bottom
        end,
    })
end

function P.Suite.Menu.FocusSection(page, section)
    local called, opened, focused = P.M.SearchBridge.OpenSearchTarget(page, "", nil, nil, {},
        { pageKey = page, sectionId = section })
    return called == true and opened == true and focused == true
end

function P.Suite.Menu.FocusOwnedTool(id)
    local spec = P.catalog[id]
    if not spec or not (P.OwnedTools[id] or id == "planningTools" or id == "questProgress") then return true end
    return P.Suite.Menu.FocusSection(spec.page, spec.page .. "_" .. id .. "_module")
end

function P.AppendToolSearchActions(Add)
    local legacyWords = {
        characters = { "Characters", P.Tr("Characters"), "Planning & Collections", P.Tr("Planning & Collections") },
        goals = { "Goals", P.Tr("Goals") }, lfg = { "LFG", P.Tr("LFG") },
        loadouts = { "Loadouts", P.Tr("Loadouts") }, notes = { "Notes", P.Tr("Notes") },
        raid = { "Raid night", P.Tr("Raid night") }, runs = { "Runs", P.Tr("Runs") },
    }
    for _, id in ipairs(P.order) do
        local label, spec = P.OwnedTools[id], P.catalog[id]
        if label then Add(id, "action.open", label, spec.page .. "_" .. id .. "_module") end
    end
    for _, section in ipairs(P.PlannerSections) do
        if not section.hidden and (not section.retail or not P.Suite.Client.isForever) then
            local words = { section.title, P.Tr(section.title) }
            for _, word in ipairs(legacyWords[section.key] or {}) do words[#words + 1] = word end
            Add("planningTools", "action.open." .. section.key, "Open Adventure planner",
                P.PlannerSectionID(section.key), nil, nil, nil, { section = P.Tr(section.title), words = words })
        end
    end
    Add("buffReminders", "action.planner.preparation", "Preparation", "suite_buffReminders_buffReminders_module")
    Add("objectives", "action.planner.raid", "Raid attempts", "suite_hud_objectives_module")
    if not P.Suite.Client.isForever then
        Add("runSummary", "action.planner.runs", "Mythic+ archive", "suite_hud_runSummary_module")
        Add("loadoutReminder", "action.planner.loadouts", "Instance loadouts", "suite_qualityOfLife_loadoutReminder_loadout_reminder")
        Add("groupFinderTools", "action.planner.lfg", "Group finder workspaces", "suite_qualityOfLife_groupFinderTools_group_finder_tools")
    end
    if P.Suite.Client.isForever then
        Add("autoUprank", "action.updateRanks", "Update placed spell ranks now", "suite_qualityOfLife_autoUprank_auto_uprank")
    end
    Add("chat", "searchHistory", "Search saved chat", "suite_chat_tools")
    Add("inventoryProtection", "action.open", "Open inventory tool", "suite_qualityOfLife_inventoryProtection_inventoryProtection")
    Add("mailTemplates", "action.open", "Open inventory tool", "suite_qualityOfLife_mailTemplates_mailTemplates")
    Add("mailReceipts", "action.open", "Recently sent mail", "suite_qualityOfLife_mailReceipts_mailReceipts")
    Add("waypointLists", "action.open", "Open saved waypoint lists", "suite_qualityOfLife_waypointLists_saved_waypoints")
    Add("notificationHistory", "action.open", "Open notice history", "suite_qualityOfLife_notificationHistory_notice_history")
    Add("manualRolls", "action.open", "Open manual rolls", "suite_qualityOfLife_manualRolls_manual_rolls")
    Add("worldQuestTab", "action.open", "Open world quests", "suite_qualityOfLife_worldQuestTab_world_quest_tab")
end
