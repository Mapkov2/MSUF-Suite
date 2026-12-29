local _, P = ...
-- The Action bars page (editor pattern v2): the shared editor shell
-- (P.EditorShell.Attach) with the bar tabs, the parts list, the inspector and
-- the true preview. The tabs: All bars (the shared settings, always first),
-- then Bar 1 .. Bar 10, Stance and Pet (each bar's own settings). The registry
-- (ActionBarsRegistry*.lua) holds every setting's part, group and tab, the
-- adapter (ActionBarsAdapter.lua) the hooks and inline editors. This file
-- builds the page, its top bar (Copy To on a bar tab, Keybind Mode, the More menu, the module switch; bars move in
-- MSUF Edit Mode, the menu's own Edit Mode button, top right) and keeps the per-bar copy, reset and gate rules.
local Suite, S, M, T, Tr, HM = P.Suite, P.S, P.M, P.T, P.Tr, P.HM
local PAGE, ID = "suite_actionbars", "actionbars"
local COUNT = Suite.ActionBarCount
local NEVER = Suite.ActionBarEnum.VISIBILITY.NEVER
local Adapter = P.ActionBarsAdapter
local Available = Adapter.Available

-- Per-bar settings the copy carries, by topic; position (Point/X/Y) is never copied.
local COPY_GROUPS = {
    visibility = { "UseGlobalVisibility", "Visibility", "CondCombine", "CondCombat", "CondMounted", "CondTarget", "CondMouseover",
        "CondFocus", "CondFlying", "CondGroup", "CondCasting", "CondSkyriding", "CondInstance", "CondHousing", "HideGamepad",
        "GroupOnly", "Alpha", "FadeAlpha", "FadeDuration", "ClickThrough", "Tooltip" },
    layout = { "Buttons", "Rows", "Size", "RoundButtons", "HeightPercent", "Spacing", "Vertical", "Start", "ShowEmpty", "FlyoutDirection",
        "Layer", "Point", "X", "Y" },
    text = { "Keybind", "KeybindSize", "Macro", "MacroSize", "CountSize", "CooldownSize", "CooldownAutoSize", "KeybindPoint",
        "KeybindX", "KeybindY", "MacroPoint", "MacroX", "MacroY", "CountPoint", "CountX", "CountY", "CooldownPoint", "CooldownX",
        "CooldownY" },
    ornaments = { "LeftEndcap", "LeftEndcapSize", "LeftEndcapX", "LeftEndcapY", "RightEndcap", "RightEndcapSize", "RightEndcapX",
        "RightEndcapY" },
    background = { "Background", "BackgroundShape", "BackgroundColor", "BackgroundAlpha", "BackgroundPadding", "BackgroundPaddingX",
        "BackgroundPaddingY", "BackgroundX", "BackgroundY", "BackgroundBorder" },
}
local COPY_ORDER = { "visibility", "layout", "text", "ornaments", "background" }
local POSITION = { Point = true, X = true, Y = true }
local COPY_CATEGORIES = {
    { key = "visibility", label = "Visibility", default = true,
      description = "Copies when the bar is shown, its opacity, fade, tooltips and click-through." },
    { key = "layout", label = "Layout", default = true,
      description = "Copies buttons, rows, size, spacing, growth direction, empty slots and flyout direction. Position is never copied." },
    { key = "text", label = "Text", default = true,
      description = "Copies keybind and macro name visibility and every text size." },
    { key = "ornaments", label = "Endcaps", default = true, description = "Copies both endcaps, their sizes and positions." },
    { key = "background", label = "Background", default = true,
      description = "Copies the bar background with its color, opacity and space around the buttons." },
}
local copyScopes = {}
for _, category in ipairs(COPY_CATEGORIES) do copyScopes[category.key] = category.default end
-- The Copy To choices last for the session, like the Unit and Group pages.
local copyDestinations
-- Single settings use the very same targets and write batch. Only offer independent values.
local SINGLES = { "Size", "Spacing", "HeightPercent", "Rows", "Vertical", "Start", "ShowEmpty", "FlyoutDirection",
    "Alpha", "FadeAlpha", "FadeDuration", "ClickThrough", "Tooltip", "KeybindSize", "MacroSize", "CountSize",
    "CooldownSize", "LeftEndcapSize", "RightEndcapSize", "BackgroundAlpha", "BackgroundPadding" }

local function Rule(key) return P.catalog[ID].rules[key] end
-- The bar's name as its tab says it (Bar 1, Stance, Pet): one name per bar on the page.
local function BarTitle(index) return P.ActionBarsScopeLabel("bar" .. index) end

local function Supports(index, field)
    if not field then return true end
    local rule = Rule("bar" .. index .. field)
    return rule and not rule.hidden and not POSITION[field] or false
end

-- Adds what bar `to` needs to match bar `from` in the chosen groups. A
-- setting either bar does not have (hidden, such as macro names on the
-- Stance and Pet bars) is not copied.
local function CopyValues(values, from, to, groups)
    if groups.field then
        local key, target = "bar" .. from .. groups.field, "bar" .. to .. groups.field
        if Supports(from, groups.field) and Supports(to, groups.field) then
            local value = P.Get(ID, key)
            if value ~= P.Get(ID, target) then values[target] = value end
        end
        -- "Fit cooldown text to button" caps the size, so it travels with it.
        if groups.field == "CooldownSize" then CopyValues(values, from, to, { field = "CooldownAutoSize" }) end
        return
    end
    for _, id in ipairs(COPY_ORDER) do
        if groups[id] then
            for _, suffix in ipairs(COPY_GROUPS[id]) do
                local rule, source = Rule("bar" .. to .. suffix), Rule("bar" .. from .. suffix)
                if not POSITION[suffix] and rule and not rule.hidden and source and not source.hidden then
                    values["bar" .. to .. suffix] = P.Get(ID, "bar" .. from .. suffix)
                end
            end
            if id == "visibility" then
                local mode = P.Get(ID, "bar" .. from .. "Visibility")
                values["bar" .. to .. "ResumeVisibility"] = mode == NEVER
                    and P.Get(ID, "bar" .. from .. "ResumeVisibility") or mode
            end
        end
    end
end
-- The cooldown size and its automatic cap travel together, even when the number itself already matches.
local function SingleValue(index, suffix)
    if not Supports(index, suffix) then return end
    local key = "bar" .. index .. suffix
    local text = P.StepValue(ID, Rule(key), P.Get(ID, key))
    if text and suffix == "CooldownSize" and P.Get(ID, "bar" .. index .. "CooldownAutoSize") then
        return text .. " · " .. Tr("Auto")
    end
    return text
end
-- Preserve each destination's own value for Undo, including different starting sizes and clamped rows.
local function CopyPairs(keys, names, field)
    local firstOld, firstNew, mixedOld, mixedNew
    local forward, reverse = {}, {}
    for i, item in ipairs(keys) do
        local old, new = item.before, SingleValue(item.index, field)
        if i == 1 then firstOld, firstNew = old, new end
        if firstOld ~= old then mixedOld = true end
        if firstNew ~= new then mixedNew = true end
        if i <= 6 and old and new then
            forward[#forward + 1] = names[i] .. " · " .. old .. " -> " .. new
            reverse[#reverse + 1] = names[i] .. " · " .. new .. " -> " .. old
        end
    end
    if not mixedOld and not mixedNew then
        local all = #names > 3 and table.concat(names, ", ") or nil
        return firstNew, firstOld, all
    end
    if #keys > 6 then
        local rest = Tr("%d more"):format(#keys - 6)
        forward[#forward + 1], reverse[#reverse + 1] = rest, rest
    end
    return not mixedNew and firstNew or nil, nil, table.concat(forward, "\n"), table.concat(reverse, "\n")
end

-- A selection can include bars already equal to the source. Name only the bars the store changes,
-- in tab order. Checking the destination's range does not modify the write batch.
local function CopyHistory(values, targets, field)
    local changed, bars = {}, {}
    for key, value in pairs(values) do
        if S.CheckProfileValue(Rule(key), value) ~= P.Get(ID, key) then
            changed[key] = value
            bars[tonumber(key:match("^bar(%d+)"))] = true
        end
    end
    if not next(changed) then return Tr("Copy Bar Settings") end
    local names, keys = {}, {}
    for _, index in ipairs(targets) do
        if bars[index] then
            names[#names + 1] = BarTitle(index)
            if field then
                keys[#keys + 1] = { index = index, before = SingleValue(index, field) }
            end
        end
    end
    local target = P.StepTargets(names)
    if #keys == 0 or #keys == 1 and field ~= "CooldownSize" then return P.CopyStepLabel(ID, changed, target) end
    return M.HistoryStepLabel(function() return target end, Tr(Rule("bar" .. keys[1].index .. field).label),
        nil, function() return CopyPairs(keys, names, field) end)
end

-- One undo step, named like the Unit and Group copies, for any number of bars.
local function CopyBars(label, from, targets, groups)
    if P.Combat() then return false end
    local values = {}
    for _, to in ipairs(targets) do
        if to ~= from then CopyValues(values, from, to, groups) end
    end
    for key, value in pairs(values) do
        if P.Get(ID, key) == value then values[key] = nil end
    end
    if not next(values) then return false end
    if M.HistoryStepLabel then label = CopyHistory(values, targets, groups.field) end
    return P.WithHistory(label, "suite:" .. ID .. ".copy", function()
        return P.SetMany(ID, values) == true
    end) == true
end

------------------------------------------------------------------ Copy To
-- Reuse the shared Copy To popup with independently selectable destinations.
-- The chosen groups still form one undo step across all destination bars.
local TARGET_WIDTHS = { [10] = 32, [11] = 56, [12] = 40, all = 38 }
local function ShortBarLabel(index)
    local title = Suite.ActionBarTitles[index]
    return title:match("^Action bar (%d+)$") or (title:gsub(" bar$", ""))
end
local function CopyTargets(source)
    local targets = {}
    for index = 1, COUNT do
        if index ~= source and Available(index) then targets[#targets + 1] = index end
    end
    return targets
end
local function CopyDestination(source)
    if not copyDestinations then
        copyDestinations = {}
        local first = CopyTargets(source)[1]
        if first then copyDestinations[first] = true end
    end
    local all, any = true, false
    for index = 1, COUNT do
        if index == source or not Available(index) then copyDestinations[index] = nil
        else
            any = true
            if not copyDestinations[index] then all = false end
        end
    end
    copyDestinations.all = any and all or false
    return copyDestinations
end
local function SelectCopyDestination(key)
    local targets = CopyDestination(Adapter.Bar())
    if key == "all" then
        local on = not targets.all
        for _, index in ipairs(CopyTargets(Adapter.Bar())) do targets[index] = on or nil end
    else
        targets[key] = not targets[key] or nil
    end
end
local function ConfirmCopyAll(run)
    P.Confirm("copy-bars",
        Tr("Copy these settings to ALL action bars?\n\nThis overwrites the chosen settings on every other bar. Positions stay as they are."),
        run)
end
local function RunCopyTo(popup, api)
    if P.Combat() then return false end
    local function Feedback(text, kind) if M.ShowStatusFeedback then M.ShowStatusFeedback(text, kind, 1.8) end end
    local groups, any = {}, false
    for key, on in pairs(copyScopes) do
        groups[key] = on == true
        any = any or on == true
    end
    if popup.singleField then groups, any = { field = popup.singleField }, true end
    if not any then return Feedback(Tr("No copy categories selected."), "warning") end
    local source, choices = Adapter.Bar(), CopyDestination(Adapter.Bar())
    if api and api.from then
        if api.target ~= source or not api.source or not Available(api.source) then return false end
        source, choices = api.source, { [api.target] = true }
    end
    if not Supports(source, groups.field) then return false end
    local targets, labels = {}, {}
    for _, index in ipairs(CopyTargets(source)) do
        if choices[index] and Supports(index, groups.field) then
            targets[#targets + 1], labels[#labels + 1] = index, BarTitle(index)
        end
    end
    if #targets == 0 then return Feedback(Tr("Select at least one destination bar."), "warning") end
    local all = choices.all and #targets == #CopyTargets(source)
    -- P.Confirm binds the profile. Clicking its modal closes the picker
    -- before the answer, so validate the bar independently of popup visibility.
    local owner = Adapter.Bar()
    local function Run()
        if owner ~= Adapter.Bar() or Adapter.AllBars() then return false end
        if CopyBars("Copy Bar Settings", source, targets, groups) then
            Feedback(string.format(Tr("Copied to %s"), all and Tr("All") or table.concat(labels, ", ")), "ok")
            popup:Hide()
            P.Refresh()
        else
            Feedback(Tr("Nothing was copied."), "warning")
        end
    end
    if all then return ConfirmCopyAll(Run) end
    return Run()
end
local function CopyChoices(source, target, from)
    local choices = {}
    -- Keep the fixed bar's field list stable while direction or peer changes.
    local fixed = from and target or source
    for _, suffix in ipairs(SINGLES) do
        if Supports(fixed, suffix) then
            local rule = Rule("bar" .. fixed .. suffix)
            local label = SingleValue(source, suffix) or "-"
            choices[#choices + 1] = { value = suffix, text = Tr(rule.label), translate = false, display = label }
        end
    end
    return choices
end
-- Compatibility with the 7.0 host, which provides the earlier scope popup.
local function RefreshCopySummary(popup)
    local targets, categories, source = {}, {}, Adapter.Bar()
    for _, index in ipairs(CopyTargets(source)) do
        if CopyDestination(source)[index] and Supports(index, popup.singleField) then targets[#targets + 1] = BarTitle(index) end
    end
    for _, category in ipairs(COPY_CATEGORIES) do
        if copyScopes[category.key] then categories[#categories + 1] = Tr(category.label) end
    end
    if popup.singleField then
        local key = "bar" .. source .. popup.singleField
        local rule = Rule(key)
        local label = SingleValue(source, popup.singleField) or "-"
        categories = { Tr(rule.label) .. "  " .. label }
    end
    P.SetTranslatedText(popup.suiteCopySummary, Tr("Copy %s to %s.\nSettings: %s.\nPositions stay as they are."):format(
        BarTitle(source), #targets > 0 and table.concat(targets, ", ") or Tr("None"),
        #categories > 0 and table.concat(categories, ", ") or Tr("None")))
    local top = popup.compactCopy and 150 or 246
    popup:SetHeight(top + math.max(128, 58 + (popup.suiteCopySummary:GetStringHeight() or 42)))
end

local function BuildCopySummary(popup, api)
    local picker = P.W.Dropdown(popup, "", {}, 284)
    P.W.MoveWidget(picker, popup, 180, -90, 284)
    HM.SkipHistoryCheckpoint(picker)
    popup.suiteCopySummary = P.Text(popup, "", 16, -246, 448, T.colors.text)
    local function Mode(field)
        if field == "categories" then field = nil end
        popup.singleField = field
        if api.SetCategoriesShown then
            popup.compactCopy = field ~= nil
            api.SetCategoriesShown(not field)
            popup.suiteCopySummary:ClearAllPoints()
            popup.suiteCopySummary:SetPoint("TOPLEFT", popup, "TOPLEFT", 16, field and -150 or -246)
        end
        picker:SetValue(field or "categories")
        api.Refresh()
        RefreshCopySummary(popup)
    end
    picker:SetOnValueChanged(function(value)
        if not P.Combat() then Mode(value) end
    end)
    local function Fill()
        local prefix = "bar" .. Adapter.Bar()
        local values = { { value = "categories", text = Tr("Categories") } }
        for _, suffix in ipairs(SINGLES) do
            local rule = Rule(prefix .. suffix)
            if rule and not rule.hidden then values[#values + 1] = { value = suffix, text = Tr(rule.label) } end
        end
        picker:SetValues(values)
        Mode(nil)
    end
    popup:HookScript("OnShow", Fill)
    Fill()
    for _, child in ipairs({ popup:GetChildren() }) do
        if child:IsObjectType("Button") then
            child:HookScript("OnClick", function() RefreshCopySummary(popup) end)
        end
    end
end

-- Uses MSUF's own Copy To popup, so the chrome is the same on every page.
local function AttachCopyTo(head, copy)
    local Shared = M.UnitSectionsShared
    if not (Shared and Shared.MakeScopeCopyPopup) then return nil end
    HM.AllowCombatClick(copy)
    HM.SkipHistoryCheckpoint(copy)
    local targets = {}
    for index = 1, COUNT do targets[index] = { value = index, text = ShortBarLabel(index) } end
    targets[#targets + 1] = { value = "all", text = "All" }
    local api
    api = Shared.MakeScopeCopyPopup(copy, {
        controlDomain = "suite", controlPageKey = PAGE, controlPath = "actionbars.copy",
        copyTitle = Tr("Action Bars"), multiple = "Copy to %d bars", singleChoices = CopyChoices, singleValue = SingleValue,
        note = "Positions stay unchanged.",
        width = 480, height = 374, categoryRowsPerColumn = 3, categoryY = -144,
        categoryLabel = Tr("Settings"), categoryLabelY = -100,
        isCategoryAvailable = function() return not api.GetPopup().singleField end,
        onPopupCreated = function(popup) BuildCopySummary(popup, api) end,
        categories = COPY_CATEGORIES, scopes = copyScopes,
        targets = targets, targetWidths = TARGET_WIDTHS, targetWidth = 26,
        sourceKey = function() return Adapter.Bar() end,
        sourceLabel = BarTitle,
        selectedTarget = CopyDestination, isTargetAvailable = Supports,
        isTargetVisible = function(key, source) return key == "all" or (key ~= source and Available(key)) end,
        onTargetClick = SelectCopyDestination,
        targetLabel = Tr("Destination bars (select one or more)"),
        runLabel = "Copy selected", runWidth = 128,
        onRun = function(dialog, popup) return RunCopyTo(popup, dialog) end,
    })
    copy:SetScript("OnClick", function(self) api.Show(self) end)
    head:HookScript("OnHide", function() api.Hide() end)
    return api
end

function Suite.Menu.FocusActionBar(index)
    if P.Combat() or type(index) ~= "number" or index < 1 or index > COUNT or not Available(index) then return false end
    return P.EditorRegistry.Module(ID).nav.SelectPart("actionBar", { kind = "bar" .. index, tab = "all", view = true })
end

------------------------------------------------------------------ top bar
-- Left to right as on every page: the page's own buttons, the More menu (overflow only), the module switch.
local function OpenKeybinds() if not P.Combat() and S.OpenQuickKeybind then S.OpenQuickKeybind() end end

-- More: what is only overflow (Reload UI while a change needs one, the account setups, the bar switches' reset).
-- The resets change many settings: they ask first and name what goes back (N10; the 4th argument is the
-- accept button's verb). The bar's reset is the "Reset Bar 1" button of a bar tab.
local function AskReset(key, text, run)
    if P.Combat() then return end
    P.Confirm(key, text, function() if not P.Combat() then run() end end, Tr("Reset"))
end
local function ResetShownBar()
    if Adapter.AllBars() then return end -- All bars has no bar of its own to reset
    local bar = Adapter.Bar()
    AskReset("actionbars-reset-bar", Tr("Reset %s?\n\nEvery setting of this bar returns to its default. "
        .. "Whether the bar is shown stays as it is."):format(BarTitle(bar)), function() Adapter.ResetBar(bar) end)
end
function Adapter.PaintReset(button) P.SetButtonText(button, Tr("Reset %s"):format(BarTitle(Adapter.Bar()))) end
local function MoreMenu(menu)
    if not Adapter.AllBars() then
        local prefix = "bar" .. Adapter.Bar()
        local key = string.format("bar%dRows", Adapter.Bar())
        local rows = menu:CreateButton(Tr("Rows"))
        for n = Rule(key).min, Rule(key).max do
            rows:CreateRadio(tostring(n), function() return P.Get(ID, key) == n end, function()
                if not P.Combat() then P.Set(ID, key, n) end
            end)
        end
        for _, entry in ipairs({ { "Empty slots", "ShowEmpty" }, { "Button size", "Size" } }) do
            menu:CreateButton(Tr(entry[1]), function()
                if not P.Combat() then P.EditorRegistry.Module(ID).nav.Reveal(prefix .. entry[2]) end
            end)
        end
    end
    if S.states[ID] and S.states[ID].reloadRequired ~= nil then menu:CreateButton(Tr("Reload UI"), function() ReloadUI() end) end
    if M.SelectPage then
        menu:CreateButton(Tr("Account setups"), function()
            if not P.Combat() then M.SelectPage("suite_actionbar_setups") end
        end)
    end
    menu:CreateButton(Tr("Reset bar switches"), function()
        AskReset("actionbars-reset-switches", Tr("Reset bar switches?\n\nEvery bar's switch and the Action Bars switch "
            .. "return to their defaults."), Adapter.ResetQuick)
    end)
end

-- The copy button names the shown bar tab ("Copy Bar 1 to…"); All bars has no copy button. It is as wide
-- as its widest caption.
function Adapter.PaintCopy(button)
    local bar = not Adapter.AllBars() and P.ActionBarsScopeLabel("bar" .. Adapter.Bar()) or nil
    P.SetButtonText(button, P.EditorTopBar.CopyCaption(bar))
end

local function CopyLabels()
    local labels = {}
    for index = 1, COUNT do labels[index] = P.ActionBarsScopeLabel("bar" .. index) end
    return labels
end
-- The reset button keeps the width of its widest caption ("Reset Stance"), so the tabs' room never changes.
local function ResetWidest()
    local widest, most = "", 0
    for _, label in ipairs(CopyLabels()) do
        local caption = Tr("Reset %s"):format(label)
        local width = P.EditorTopBar.TextWidth(caption)
        if width > most then widest, most = caption, width end
    end
    return widest
end

-- Copy To copies one bar's own settings: a bar tab only (All bars has nothing of its own to copy, so the
-- button is not there). head and shell are nil while only the row's width is asked (EditorTopBar.Room).
local function TopSpec(head, shell)
    local section = PAGE .. "_actionBar_shown"
    return { page = PAGE, module = ID, more = MoreMenu,
        buttons = {
            { id = "reset", label = ResetWidest(), role = "destructive", click = ResetShownBar,
              shown = function() return not Adapter.AllBars() end,
              meta = P.Meta(PAGE, ID, "editor.resetBar", "action", "suite_actionbars_editor"),
              after = function(button) if shell then shell.reset = button end Adapter.PaintReset(button) end },
            { id = "copy", label = P.EditorTopBar.CopyWidest(CopyLabels()), role = "success",
              shown = function() return not Adapter.AllBars() end,
              meta = P.Meta(PAGE, ID, "editor.copyTo", "ephemeral", "suite_actionbars_editor"),
              after = function(button)
                  if head then shell.copyPopup = AttachCopyTo(head, button) end
                  Adapter.PaintCopy(button)
              end },
            { id = "keybinds", label = "Keybind Mode", click = OpenKeybinds,
              enabled = function() return S.OpenQuickKeybind ~= nil end,
              meta = P.Meta(PAGE, ID, "action.keybindMode", "action", section) },
        },
        switch = { page = PAGE, shown = Adapter.AllBars, meta = P.Meta(PAGE, ID, "enabled", "setting", section) } }
end

------------------------------------------------------------------ gates
-- The bars take a button height only for square buttons (Bars.lua AB.ButtonMetrics): round ones and those with a
-- shape from Shapes ignore it. The Button shape itself is the catalog's requiresChoice.
local function HeightGate(round)
    if P.Get(ID, round) then
        return false, Tr("Turn off \"%s\" to change this."):format(Tr(Rule(round).label)), round, true
    end
    if Suite.ActionBarButtonShape(P.Get(ID, "buttonShape")) ~= "RECTANGLE" then
        return false, Tr("Choose %s for \"%s\"."):format(Tr("Square"), Tr(Rule("uiShape").label)), "uiShape", "choice", Tr("Square")
    end
    return true
end

-- Per-bar controls follow the selected bar; bars missing on this client and
-- options that do not exist for a bar (macro names on stance/pet) are disabled.
P.Gates[ID] = function(_, key)
    if key == "masque" and not Suite.Client.IsAddOnLoaded("Masque") then return false, "Masque is not loaded." end
    local index = tonumber(key:match("^bar(%d+)"))
    if not index then return true end
    local live = Rule(key)
    if not live or live.hidden or not Available(index) then return false end
    if key:find("HeightPercent", 1, true) then return HeightGate("bar" .. index .. "RoundButtons") end
    return true
end

-- A bar fades by the mode in effect: the shared one while it follows All bars.
P.ChoiceKeys[ID] = function(rule, key)
    local index = tonumber(rule.key:match("^bar(%d+)Fade"))
    return index and Suite.ActionBarVisibilityPrefix(S.Config(ID), index) .. "Visibility" or key
end

-- An exact search hit shows its tab first: a bar's own setting that bar's tab,
-- a shared setting All bars.
P.SearchPreparers[ID] = function(rule)
    local mod = P.EditorRegistry.Module(ID)
    if not (mod.adapter.SetScope and mod.registry) then return end
    local index = tonumber(rule.key:match("^bar(%d+)"))
    if index and Available(index) and mod.registry.Bit("bar" .. index) then
        mod.adapter.SetScope("bar" .. index)
    elseif not index and mod.registry.Setting(rule.key) then
        local _, bits = mod.registry.Setting(rule.key)
        if mod.registry.HasScope(bits, "all") then mod.adapter.SetScope("all") end
    end
end

------------------------------------------------------------------ page
-- The editor parts exist from load on, so MSUF's search finds every setting
-- before the page was opened (EditorSearchHost feeds it from the registry).
do
    local mod = P.EditorShell.Ensure(P.EditorRegistry.Module(ID))
    for name, value in pairs(Adapter) do mod.adapter[name] = value end
    for id, build in pairs(Adapter.Editors) do mod.rows.EDITORS[id] = build end
end

local function Build(ctx)
    local ui = P.EditorShell.Attach(ctx, { module = ID, oneRow = true, previewMinimum = 320, title = "Action Bars", height = 660, adapter = Adapter,
        room = function(width) return P.EditorTopBar.Room(width, TopSpec()) end,
        preview = function(ui, parent) return P.ActionBarsPreviewHost(ctx, ui, parent) end,
        actions = function(head, shell)
            P.EditorTopBar.Actions(ctx, head, shell, TopSpec(head, shell))
            shell.copy = shell.topActions.copy
        end })
    P.MergedRows.Watch(ctx, ID)
    if ui then P.ActionBarsLooks.Attach(ctx, ui) end
end

P.RegisterPage({ key = PAGE, label = "Action Bars", title = "Action Bars", build = Build, icon = { 2, 2 },
    nav = "interface", navOrder = 1,
    aliases = { "actionbars", "action_bars", "bars_suite" } })
