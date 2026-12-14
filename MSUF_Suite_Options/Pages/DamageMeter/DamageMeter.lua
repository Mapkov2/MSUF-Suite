local _, P = ...
-- The damage meter page (pattern v2): the shared editor (Menu/EditorShell.lua) with the
-- meter's parts, the inspector and the true preview of the selected window. The top bar's scope
-- tabs are All windows (the settings every window shares) and the configured windows (each
-- one's own settings); the top bar also holds + Add window, Remove window, Clear combat data and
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

local function HeaderRoom(width)
    return P.EditorTopBar.Room(width, {
        buttons = {
            { label = "+ " .. Tr("Add window") },
            { label = "Remove window" },
            { label = P.EditorTopBar.CopyWidest(P.MeterWindows.Labels()) },
            { label = "Clear combat data" },
        },
    })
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
    local function LayoutRightActions()
        if clear then
            copy:ClearAllPoints()
            copy:SetPoint("RIGHT", clear, "LEFT", -6, 0)
        end
        local anchor = (copy:IsShown() and copy) or clear
        if anchor then
            remove:ClearAllPoints()
            remove:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
        end
        add:ClearAllPoints()
        add:SetPoint("RIGHT", remove, "LEFT", -6, 0)
    end
    copy:SetShown(P.Get(ID, "windowCount") > 1 and Window.OwnTab() == true)
    LayoutRightActions()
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
    P.EditorShell.Attach(ctx, { module = ID, title = "Damage Meter", height = 640, adapter = P.DamageMeterAdapter,
        preview = function(shell, parent) return P.DamageMeterPreviewNav.Build(shell, parent) end,
        room = HeaderRoom,
        actions = function(head, shell) Actions(ctx, head, shell) end })
end

P.RegisterPage({ key = PAGE, label = "Damage Meter", title = "Damage Meter", build = Build, icon = { 7, 0 },
    nav = "interface", navOrder = 3,
    aliases = { "damage_meter", "damagemeter", "meter", "dps", "details", "skada", "recount" } })
