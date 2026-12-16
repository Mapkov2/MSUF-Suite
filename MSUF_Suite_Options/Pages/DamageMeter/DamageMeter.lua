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

-- The window settings that choose a fight: a threat window has none.
local FIGHT_KEYS = { Session = true, SyncSession = true }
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
            if close() then shell.mod.adapter.SetScope("w" .. (index - 1)) end
        end)
end

-- A window may anchor to the windows before it (and the screen) only.
local ANCHOR_GATES = {}
for index = 1, Suite.DamageMeterMaxWindows do
    ANCHOR_GATES["w" .. index .. "AnchorWindow"] = function(value) return value <= index end
end
P.ChoiceGates[ID] = ANCHOR_GATES

local function ClearCombatData()
    if not (S.DamageMeterReset and P.Get(ID, "enabled")) then return end
    P.Confirm("damage-meter-clear-data", Tr("Clear all recorded combat data?"), function()
        if S.DamageMeterReset then S.DamageMeterReset() end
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
    local selector = shell.selector
    for index, choice in ipairs(selector and selector.buttons or {}) do choice:SetShown(index == 1 or index - 1 <= count) end
    local index = WindowTabIndex(shell)
    if index and index > count then shell.mod.adapter.SetScope(Window.ALL) end
end

-- The canvas can be wider than the viewport, including after a resize of a retained page.
local function FitEditor(shell, actions)
    if not shell.body or not shell.body:IsVisible() or P.Combat() then return end
    local head, builder, section = shell.head, shell.builder, shell.body:GetParent()
    local visible = M.scrollFrame and M.scrollFrame:GetWidth()
    local width = builder.width
    if visible and visible >= 480 then width = math.min(width, visible - 2 * builder.x) end
    -- Work from the visible right edge. The host anchors Layout to the left of Add window.
    local limit, y = width - 12, -28
    for _, button in ipairs(actions) do
        if button:IsShown() then
            local room = button:GetWidth()
            if button == shell.addWindow and shell.layoutButton then room = room + shell.layoutButton:GetWidth() + 6 end
            if limit - room < 12 then limit, y = width - 12, y - 32 end
            button:ClearAllPoints()
            button:SetPoint("RIGHT", head, "TOPLEFT", limit, y)
            limit = limit - room - 6
        end
    end
    local x = 16
    for _, choice in ipairs(shell.selector.buttons) do
        if choice:IsShown() then
            if x + choice:GetWidth() > limit then x, y, limit = 16, y - 32, width - 12 end
            choice:ClearAllPoints()
            choice:SetPoint("LEFT", head, "TOPLEFT", x, y)
            x = x + choice:GetWidth() + 8
        end
    end
    local height = 28 - y
    if head:GetHeight() ~= height then
        P.HM.SetFixedPreviewHeight(head, height)
        head:SetHeight(height)
        if M.scrollFrame then M.RelayoutPageHeaderHost() end
    end
    if head:GetWidth() ~= width then head:SetWidth(width) end
    -- The section insets the body by 12 on each side. Its toolbar and fields need 200 units.
    shell.stackPreview = P.EditorShell.Columns(width - 24, true, nil, shell.body).preview < 200
    local noStack = not shell.stackPreview or (shell.lookPage and shell.lookPage.active) == true
    local changed = shell.noStack ~= noStack
    shell.noStack = noStack
    if section:GetWidth() ~= width then section:SetWidth(width) end
    if changed then shell:Layout() end
end

-- Top bar controls right of the tabs: + Add window, Remove window, optional Copy Window X to…,
-- and Clear combat data, always flush against the right edge with no gap when Copy is hidden.
local function Actions(ctx, head, shell)
    P.EditorTopBar.Actions(ctx, head, shell, {
        page = PAGE, module = ID,
        buttons = {
            { id = "clearData", label = "Clear combat data", click = ClearCombatData,
                enabled = function() return S.DamageMeterReset ~= nil and P.Get(ID, "enabled") == true and not P.Combat() end,
                meta = P.Meta(PAGE, ID, "action.reset_data", "action", ACTIONS_SECTION) },
        },
    })
    local clear = shell.topActions and shell.topActions.clearData
    local copy = P.MeterWindows.CopyAction(ctx, head, { selected = Window.Selected, select = Window.Select,
        own = Window.OwnTab })
    local remove = P.Button(ctx, head, "Remove window", 0, 0, 60, function() RemoveWindow(shell) end,
        function() return RemovableWindow(shell) end,
        P.Meta(PAGE, ID, "action.remove_window", "action", ACTIONS_SECTION), { role = "destructive", height = 24 })
    local add = P.Button(ctx, head, "+ " .. Tr("Add window"), 0, 0, 60, function() AddWindow(shell) end,
        function() return P.Get(ID, "windowCount") < Suite.DamageMeterMaxWindows end,
        P.Meta(PAGE, ID, "action.add_window", "action", ACTIONS_SECTION), { role = "success", height = 24 })
    shell.addWindow = add
    P.PreviewCanvas.FitToolbarButton(remove)
    P.PreviewCanvas.FitToolbarButton(add)
    local actions = { clear, copy, remove, add }
    local function LayoutRightActions() FitEditor(shell, actions) end
    copy:SetShown(P.Get(ID, "windowCount") > 1 and Window.OwnTab() == true)
    shell.fitMeter = LayoutRightActions
    -- The host measures the tabs again on show and zoom, replacing their anchors.
    local selector = shell.selector
    selector:HookScript("OnShow", LayoutRightActions)
    if selector._msuf2TabLayoutRefresh then hooksecurefunc(selector, "_msuf2TabLayoutRefresh", LayoutRightActions) end
    if M.scrollFrame then ctx:AddResizeCallback(LayoutRightActions) end
    M.TrackRefresh(ctx, function()
        PaintTabs(shell)
        copy:SetEnabled(Window.OwnTab() and not P.Combat())
        copy:SetShown(P.Get(ID, "windowCount") > 1 and Window.OwnTab() == true)
        LayoutRightActions()
    end)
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
        if P.Get(ID, "rendering") == P.Suite.FontRendering.SLUG then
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
    -- Only WoW Forever has a threat meter.
    local threat = Suite.DamageMeterThreatType
    if threat and FIGHT_KEYS[key:match("^w%d+(.+)$")] and P.Get(ID, "w" .. index .. "Type") == threat + 1 then
        return false, "Threat windows do not use fights.", "w" .. index .. "Type", "choice"
    end
    return true
end
P.Gates[ID] = Gate

local function Build(ctx)
    -- The adapter again: its preview hooks (DamageMeterPreviewNav.lua) load after the registry.
    P.MergedRows.Watch(ctx, ID)
    local shell = P.EditorShell.Attach(ctx, { module = ID, title = "Damage Meter", height = 640, adapter = P.DamageMeterAdapter,
        preview = function(shell, parent) return P.DamageMeterPreviewNav.Build(shell, parent) end,
        actions = function(head, shell) Actions(ctx, head, shell) end })
    shell.body:HookScript("OnShow", shell.fitMeter)
    -- All windows is the look page (DamageMeterLooks.lua); its "For all windows" holds the shared settings.
    P.DamageMeterLooks.Attach(ctx, shell)
end

P.RegisterPage({ key = PAGE, label = "Damage Meter", title = "Damage Meter", build = Build, icon = { 7, 0 },
    nav = "interface", navOrder = 3,
    aliases = { "damage_meter", "damagemeter", "meter", "dps", "details", "skada", "recount" } })
