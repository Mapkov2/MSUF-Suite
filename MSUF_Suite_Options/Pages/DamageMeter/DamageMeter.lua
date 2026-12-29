local _, P = ...
-- The damage meter page (pattern v2): the shared editor (Menu/EditorShell.lua) with the
-- meter's parts, the inspector and the true preview of the selected window. The top bar's scope
-- tabs are All windows (the look page with every window beside it, DamageMeterLooks.lua) and the
-- configured windows (each one's own settings with the shared styling); the top bar also holds + Add window, Remove window, Clear combat data and
-- "Copy Window 1 to…". Windows move in MSUF Edit Mode (the menu's own Edit Mode button, top right).
-- The registry, adapter and editors are in DamageMeterRegistry*.lua, DamageMeterAdapter.lua and
-- DamageMeterEditors.lua; the preview column in DamageMeterPreviewNav.lua.
local Suite, S, M, Tr = P.Suite, P.S, P.M, P.Tr
local PAGE, ID = "suite_damageMeter", "damageMeter"
local Window = P.DamageMeterWindow
-- The top bar's actions land where the module's own section does (the legacy damageMeter_module id).
local ACTIONS_SECTION = PAGE .. "_meter_shown"

-- The window settings threat has no use for (D.WantsOwnSpells, D.AutoCurrent), with the reason.
local NO_FIGHTS = "Threat windows do not use fights."
local THREAT_REASONS = { Session = NO_FIGHTS, SyncSession = NO_FIGHTS, AutoCurrent = NO_FIGHTS,
    OwnSpells = "Threat windows do not list spells." }
-- The picks that can show another meter in a window (Navigation.lua); choice 1 keeps the window's own.
local METER_PICKS = { "CombatType", "WipeType", "RoleTank", "RoleHealer", "RoleDamager" }
-- The text roles with a font of their own (their Font dropdown's first choice is the meter's).
local FONT_ROLES = { names = true, values = true, header = true, details = true, timer = true }

-- A new window takes the next slot (its settings kept from before) and opens on its tab.
local function AddWindow(shell)
    local count = P.Get(ID, "windowCount")
    if count < Suite.DamageMeterMaxWindows and P.Set(ID, "windowCount", count + 1) ~= false then
        shell.mod.adapter.SetScope("w" .. (count + 1))
    end
end

local function WindowTabIndex(shell)
    local scope = P.EditorRegistry.Scope(shell.mod)
    return tonumber(type(scope) == "string" and scope:match("^w(%d+)$"))
end

-- Window 1 stays, as in the meter's own menu. The runtime shifts the later windows' settings down.
local function RemovableWindow(shell)
    local index = WindowTabIndex(shell)
    if index and index > 1 and index <= P.Get(ID, "windowCount")
        and S.DamageMeterPrepareCloseWindow and P.Get(ID, "enabled") then return index end
end

local function RemoveWindow(shell)
    local index = RemovableWindow(shell)
    local close = index and S.DamageMeterPrepareCloseWindow(index)
    if not close then return end
    P.Confirm("damage-meter-remove-window",
        Tr("Remove Window %d? Its own settings are deleted and the windows after it move up one place."):format(index),
        function()
            if P.WithHistory(Tr("Remove window"), "suite:" .. ID .. ".removeWindow", close, "provider:MSUF_Suite") then
                shell.mod.adapter.SetScope("w" .. (index - 1))
            end
        end)
end

-- A window may anchor to the windows before it (and the screen) only.
local ANCHOR_GATES = {}
for index = 1, Suite.DamageMeterMaxWindows do
    ANCHOR_GATES["w" .. index .. "AnchorWindow"] = function(value) return value <= index end
end
P.ChoiceGates[ID] = ANCHOR_GATES

-- Whether a window never shows a meter other than threat, which only WoW Forever has.
local function ThreatOnly(prefix)
    local threat = Suite.DamageMeterThreatType
    if not threat or P.Get(ID, prefix .. "Type") ~= threat + 1 then return false end
    for _, name in ipairs(METER_PICKS) do
        local pick = P.Get(ID, prefix .. name)
        if pick > 1 and pick ~= threat + 2 then return false end
    end
    return true
end

local function ClearCombatData()
    if not (S.DamageMeterReset and P.Get(ID, "enabled")) then return end
    P.Confirm("damage-meter-clear-data", Tr("Clear all recorded combat data?"), function()
        if S.DamageMeterReset then S.DamageMeterReset(true) end
    end)
end

-- All windows, then the configured windows are the tabs; a window above the count keeps its
-- settings but has no tab, and a profile with fewer windows moves its tab to All windows.
local function PaintTabs(shell)
    local count = P.Get(ID, "windowCount")
    if Window.indexedCount and count ~= Window.indexedCount then
        Window.indexedCount = nil
        P.InvalidateSearch()
    end
    local index = WindowTabIndex(shell)
    if index and index > count then shell.mod.adapter.SetScope(Window.ALL) end
end

-- The canvas can be wider than the viewport, including after a resize of a retained page.
local function FitEditor(shell, actions)
    if not shell.body or not shell.body:IsVisible() or P.Combat() then return end
    local head, width = shell.head, shell.head:GetWidth()
    -- Work from the visible right edge. The host anchors Layout to the left of Add window.
    if shell.enableSwitch then P.W.SetControlShown(shell.enableSwitch, WindowTabIndex(shell) == nil) end
    local limit, y = width - 12, -28
    for _, button in ipairs(actions) do
        if button:IsShown() then
            local room = button:GetWidth()
            if button == shell.addWindow and shell.layoutButton then room = room + shell.layoutButton:GetWidth() + 6 end
            if button == shell.enableSwitch then room = room + P.ModuleSwitch.LABEL_GAP + button.text:GetWidth() end
            if limit - room < 12 then limit, y = width - 12, y - 32 end
            button:ClearAllPoints()
            button:SetPoint("RIGHT", head, "TOPLEFT", limit, y)
            limit = limit - room - 6
        end
    end
    -- A host remeasure can show the unused tabs again before the page refreshes.
    local count = P.Get(ID, "windowCount")
    local x = 16
    for index, choice in ipairs(shell.selector.buttons) do
        choice:SetShown(index <= count + 1)
        if choice:IsShown() then
            if x + choice:GetWidth() > limit then x, y, limit = 16, y - 32, width - 12 end
            choice:ClearAllPoints()
            choice:SetPoint("LEFT", head, "TOPLEFT", x, y)
            x = x + choice:GetWidth() + 8
        end
    end
    local height = 28 - y
    P.HM.SetFixedPreviewHeight(head, height)
    if head:GetHeight() ~= height then
        head:SetHeight(height)
        if M.scrollFrame then M.RelayoutPageHeaderHost() end
    end
end

local function ResetWindow(shell)
    local index, current = WindowTabIndex(shell), P.ProfileGuard()
    if not index or P.Combat() then return end
    local name = Tr("Window %d"):format(index)
    P.Confirm("damage-meter-reset-window", Tr("Reset %s to defaults?"):format(name), function()
        if current() and WindowTabIndex(shell) == index and index <= P.Get(ID, "windowCount") then
            P.ResetPrefix(ID, "w" .. index)
        end
    end, Tr("Reset"))
end
local function Actions(ctx, head, shell)
    local function MoreMenu(menu, action)
        local count, enabled = P.Get(ID, "windowCount"), P.Get(ID, "enabled")
        if action == "remove_window" and enabled and count > 1 and not RemovableWindow(shell) then
            shell.mod.adapter.SetScope("w" .. math.max(2, Window.Selected()))
        end
        local function Entry(key, title, available, run)
            if not available and action ~= key then return end
            local item = menu:CreateButton(Tr(title), function() if available and not P.Combat() then run(shell) end end)
            if not available then item:SetEnabled(false) end
        end
        Entry("add_window", "Add window", count < Suite.DamageMeterMaxWindows, AddWindow)
        Entry("remove_window", "Remove window", RemovableWindow(shell), RemoveWindow)
        Entry("reset_data", "Clear combat data", S.DamageMeterReset and enabled, ClearCombatData)
    end
    local function ShowSwitch() return WindowTabIndex(shell) == nil end
    P.EditorTopBar.Actions(ctx, head, shell, { page = PAGE, module = ID, searchMore = true, more = MoreMenu,
        buttons = {
            { id = "resetWindow", label = "Reset Window 1", role = "destructive", click = function() ResetWindow(shell) end,
                meta = P.Meta(PAGE, ID, "action.reset_window", "action", ACTIONS_SECTION) },
            { id = "clearData", label = "Clear combat data", click = ClearCombatData,
                enabled = function() return S.DamageMeterReset ~= nil and P.Get(ID, "enabled") == true and not P.Combat() end,
                meta = P.Meta(PAGE, ID, "action.reset_data", "action", ACTIONS_SECTION) },
        },
        switch = { page = PAGE, shown = ShowSwitch,
            reveal = function() if shell.enableSwitch then P.W.SetControlShown(shell.enableSwitch, ShowSwitch()) end end,
            meta = P.Meta(PAGE, ID, "enabled", "setting", ACTIONS_SECTION) },
    })
    local clear = shell.topActions and shell.topActions.clearData
    local copy = P.MeterWindows.CopyAction(ctx, head, { selected = Window.Selected, select = Window.Select, own = Window.OwnTab })
    local remove = P.Button(ctx, head, "Remove window", 0, 0, 60, function() RemoveWindow(shell) end,
        function() return RemovableWindow(shell) end,
        P.Meta(PAGE, ID, "action.remove_window", "action", ACTIONS_SECTION), { role = "destructive", height = 24 })
    local add = P.Button(ctx, head, "+ " .. Tr("Add window"), 0, 0, 60, function() AddWindow(shell) end,
        function() return P.Get(ID, "windowCount") < Suite.DamageMeterMaxWindows end,
        P.Meta(PAGE, ID, "action.add_window", "action", ACTIONS_SECTION), { role = "success", height = 24 })
    local reset, more = shell.topActions.resetWindow, shell.topActions.more
    shell.addWindow, shell.topActions.copy = more, copy
    local actions = { copy, reset, more }
    if shell.enableSwitch then table.insert(actions, 1, shell.enableSwitch) end
    for _, action in ipairs({ add, remove, clear }) do
        action:ClearAllPoints()
        action:SetPoint("RIGHT", head, "TOPLEFT", 12, -28)
        action:Hide()
    end
    local function UpdateReset()
        local index = WindowTabIndex(shell)
        reset:SetShown(index ~= nil)
        if index then P.SetButtonText(reset, Tr("Reset %s"):format(Tr("Window %d"):format(index))) end
    end
    UpdateReset()
    local function LayoutRightActions() FitEditor(shell, actions) end
    copy:SetShown(P.Get(ID, "windowCount") > 1 and Window.OwnTab() == true)
    head:SetHeight(56)
    shell.fitMeter, shell.fitHeader = LayoutRightActions, LayoutRightActions
    local selector = shell.selector
    selector:HookScript("OnShow", LayoutRightActions)
    if selector._msuf2TabLayoutRefresh then hooksecurefunc(selector, "_msuf2TabLayoutRefresh", LayoutRightActions) end
    M.TrackRefresh(ctx, function()
        PaintTabs(shell)
        UpdateReset()
        copy:SetEnabled(Window.OwnTab() and not P.Combat())
        copy:SetShown(P.Get(ID, "windowCount") > 1 and Window.OwnTab() == true)
        LayoutRightActions()
    end)
end

-- A text whose own font draws a shadow, whatever the meter's font does.
local function ShadowRole()
    local shadowed = P.catalog[ID].rules.shadowOpacity.requiresChoice.values
    for role in pairs(FONT_ROLES) do
        if P.Get(ID, role .. "FontCustom") and shadowed[P.Get(ID, role .. "Outline")]
            and P.Get(ID, role .. "Rendering") ~= Suite.FontRendering.SLUG then return role end
    end
end

-- The shadow settings serve every text, so one text with a shadow of its own opens them.
P.ChoiceKeys[ID] = function(_, key)
    local role = key == "outline" and ShadowRole()
    return role and role .. "Outline" or key
end

-- Windows above the configured count keep their settings but stay hidden.
local function Gate(rule, key)
    if rule.key == "glossEnabled" or rule.key == "glossStrength" then
        return Suite.GlossMaterial.Available(), "This look requires MSUF 7.0."
    end
    if rule.key == "nameEllipsis" then
        if P.Get(ID, "nameMaxChars") <= 0 then
            return false, Tr('Choose a value above 0 for "%s".'):format(Tr("Shorten names after (characters)")),
                "nameMaxChars", "choice"
        end
        return true
    end
    if rule.key == "shadowOpacity" or rule.key == "shadowDistance" then
        if P.Get(ID, "rendering") == Suite.FontRendering.SLUG and not ShadowRole() then
            return false, Tr("Choose %s for \"%s\"."):format(
                Tr("Smooth") .. " / " .. Tr("Sharp / pixel"), Tr("Font rendering")), "rendering", "choice"
        end
        return true
    end
    if key == "timerWindow" then
        if P.Get(ID, "timerAnchor") == 1 then
            return false, Tr("Choose %s for \"%s\"."):format(Tr("Top left") .. " / " .. Tr("Top right")
                .. " / " .. Tr("Bottom left") .. " / " .. Tr("Bottom right"), Tr("Timer anchor")),
                "timerAnchor", "choice"
        end
        return true
    end
    -- A text style of its own needs a font of its own: "Same as meter" uses the meter's.
    local role = key:match("^(%l+)Outline$") or key:match("^(%l+)Rendering$")
    if FONT_ROLES[role] and not P.Get(ID, role .. "FontCustom") then
        return false, "Choose a font other than \"Same as meter\".", role .. "FontCustom", false
    end
    if key:match("^iconBorder") and key ~= "iconBorder" and not P.Get(ID, "iconBorder") then
        return false, Tr("Turn on \"%s\" to change this."):format(Tr("Separate icon border")), "iconBorder", false
    end
    local index = tonumber(key:match("^w(%d+)"))
    if not index then return true end
    if index > P.Get(ID, "windowCount") then
        return false, Tr("Set the number of windows to at least %d."):format(index), "windowCount", "choice"
    end
    if key:match("^w%d+ClickThrough$") then
        local mode = Suite.DamageMeterWindowVisibility(S.Config(ID), "w" .. index .. "LoadVisibility")
        if mode == Suite.DamageMeterVisibility.MOUSEOVER then
            return false, Tr("Mouseover windows cannot be click-through."),
                "w" .. index .. "LoadVisibility", "choice"
        end
        return true
    end
    local threatReason = THREAT_REASONS[key:match("^w%d+(.+)$")]
    if threatReason and ThreatOnly("w" .. index) then return false, threatReason, "w" .. index .. "Type", "choice" end
    return true
end
P.Gates[ID] = Gate

-- The settings headings use the first row's formatted value.
local function MeterValues(rows)
    if rows.meterValues then return end
    rows.meterValues = true
    local format = rows.Format
    function rows.Format(key, value)
        if value == nil then value = P.Get(ID, key) end
        if key:match("^w%d+RaidRows$") and value == 0 then return Tr("Fit window") end
        if key == "font" and value == "" then return Tr("Global font") end
        if key == "barAlpha" or key == "trackAlpha" then return format(key, value) .. "%" end
        return format(key, value)
    end
end

local function Build(ctx)
    -- The adapter again: its preview hooks (DamageMeterPreviewNav.lua) load after the registry.
    P.MergedRows.Watch(ctx, ID)
    local shell = P.EditorShell.Attach(ctx, { module = ID, previewMinimum = 200, title = "Damage Meter", height = 640, adapter = P.DamageMeterAdapter,
        preview = function(shell, parent) return P.DamageMeterPreviewNav.Build(shell, parent) end,
        actions = function(head, shell) Actions(ctx, head, shell) end })
    MeterValues(shell.mod.rows)
    local model = shell.elementPanel.model
    local label = model.PresenceLabel
    function model.PresenceLabel(ui, def)
        local home = def.home and def.home.key
        if home == "bars" then return "" end
        if home == "icons" and P.Get(ID, "iconStyle") == Suite.DamageMeterIconStyle.SPEC then return Tr("Spec") end
        if home == "shown" then
            local visibility = Suite.DamageMeterWindowVisibility(S.Config(ID), "w" .. Window.Selected() .. "LoadVisibility")
            return shell.mod.rows.Format("visibility", Window.OwnTab() and visibility or P.Get(ID, "visibility"))
        end
        return label(ui, def)
    end
    -- All windows is the look page (DamageMeterLooks.lua); its "For all windows" holds the shared settings.
    P.DamageMeterLooks.Attach(ctx, shell)
end

P.RegisterPage({ key = PAGE, label = "Damage Meter", title = "Damage Meter", build = Build, icon = { 7, 0 },
    nav = "interface", navOrder = 3,
    aliases = { "damage_meter", "damagemeter", "meter", "dps", "details", "skada", "recount" } })
