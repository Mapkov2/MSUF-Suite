local _, P = ...
-- The damage meter page (pattern v2): the shared editor (Menu/EditorShell.lua) with the
-- meter's parts, the inspector and the true preview of the selected window. The top bar's scope
-- tabs are All windows (the settings every window shares) and the configured windows (each
-- one's own settings); the top bar also holds Copy settings to and Move in Edit Mode (a window
-- tab's) and Clear combat data. The registry, adapter and editors are in
-- DamageMeterRegistry*.lua, DamageMeterAdapter.lua and DamageMeterEditors.lua; the preview
-- column in DamageMeterPreviewNav.lua.
local Suite, S, M, T = P.Suite, P.S, P.M, P.T
local PAGE, ID = "suite_damageMeter", "damageMeter"
local Window = P.DamageMeterWindow
-- The widest a top bar button grows to fit its label.
local BUTTON_WIDTH, BUTTON_MAX = 132, 220

-- The window settings that choose a fight: a threat window has none.
local FIGHT_KEYS = { Session = true, SyncSession = true }
-- The text roles with a font of their own (their Font dropdown's first choice is the meter's).
local FONT_ROLES = { names = true, values = true, header = true, details = true, timer = true }

-- An anchored window moves with MSUF Edit Mode; an unanchored one in the Screen view.
local function MoveSelectedWindow()
    local index = Window.Selected()
    if Window.Anchored(index) then
        P.MoveOnScreen(ID, "window" .. index, true)
        return
    end
    local preview = P.DamageMeterPreviewNav.preview
    if preview then preview.showScreen(true, preview.screen.window) end
end

-- A window may anchor to the windows before it (and the screen) only.
local ANCHOR_GATES = {}
for index = 1, Suite.DamageMeterMaxWindows do
    ANCHOR_GATES["w" .. index .. "AnchorWindow"] = function(value) return value <= index end
end
P.ChoiceGates[ID] = ANCHOR_GATES

local function FitButton(button)
    if T.FitButtonWidth then T.FitButtonWidth(button, BUTTON_WIDTH, BUTTON_MAX) end
end

-- All windows, then the configured windows are the tabs; a window above the count keeps its
-- settings but has no tab, and a profile with fewer windows moves its tab to All windows.
local function PaintTabs(shell)
    local count = P.Get(ID, "windowCount")
    local selector = shell.selector
    for index, choice in ipairs(selector and selector.buttons or {}) do choice:SetShown(index == 1 or index - 1 <= count) end
    local scope = P.EditorRegistry.Scope(shell.mod)
    local index = tonumber(type(scope) == "string" and scope:match("^w(%d+)$"))
    if index and index > count then shell.mod.adapter.SetScope(Window.ALL) end
end

-- Top bar buttons right of the tabs: Move, Clear combat data, Copy settings to. The copy and the
-- move are one window's: they work on a window tab.
local function Actions(ctx, head, shell)
    local copy = P.MeterWindows.CopyAction(ctx, head, { selected = Window.Selected, select = Window.Select })
    local reset = P.Button(ctx, head, "Clear combat data", 0, 0, BUTTON_WIDTH,
        function() if S.DamageMeterReset then S.DamageMeterReset() end end,
        function() return S.DamageMeterReset ~= nil and P.Get(ID, "enabled") end,
        P.Meta(PAGE, ID, "action.reset_data", "action", PAGE .. "_meter_shown"))
    local move = P.Button(ctx, head, "Move in Edit Mode", 0, 0, BUTTON_WIDTH, MoveSelectedWindow,
        function()
            return P.Get(ID, "enabled") and Window.OwnTab() and (not Window.Anchored(Window.Selected()) or P.EditModeReady())
        end,
        P.Meta(PAGE, ID, "action.move", "action", PAGE .. "_window_size"))
    FitButton(reset)
    FitButton(move)
    reset:ClearAllPoints()
    reset:SetPoint("RIGHT", copy, "LEFT", -6, 0)
    move:ClearAllPoints()
    move:SetPoint("RIGHT", reset, "LEFT", -6, 0)
    M.TrackRefresh(ctx, function()
        PaintTabs(shell)
        copy:SetEnabled(Window.OwnTab() and not P.Combat())
    end)
end

-- Windows above the configured count keep their settings but stay hidden.
local function Gate(rule, key)
    if rule.key == "glossEnabled" or rule.key == "glossStrength" then
        return Suite.GlossMaterial.Available(), "This look requires MSUF 7.0."
    end
    if rule.key == "nameEllipsis" then return P.Get(ID, "nameMaxChars") > 0 end
    if rule.key == "shadowOpacity" or rule.key == "shadowDistance" then
        return P.Get(ID, "rendering") ~= P.Suite.FontRendering.SLUG
    end
    if key == "timerWindow" then return P.Get(ID, "timerAnchor") ~= 1 end
    -- A text style of its own needs a font of its own: "Same as meter" uses the meter's.
    local role = key:match("^(%l+)Outline$") or key:match("^(%l+)Rendering$")
    if FONT_ROLES[role] and not P.Get(ID, role .. "FontCustom") then return false, "Choose a font other than \"Same as meter\"." end
    if key:match("^iconBorder") and key ~= "iconBorder" then return P.Get(ID, "iconBorder") end
    local index = tonumber(key:match("^w(%d+)"))
    if not index then return true end
    if index > P.Get(ID, "windowCount") then return false end
    if key:match("^w%d+ClickThrough$") then
        local mode = Suite.DamageMeterWindowVisibility(S.Config(ID), "w" .. index .. "LoadVisibility")
        return mode ~= Suite.DamageMeterVisibility.MOUSEOVER
    end
    -- Only WoW Forever has a threat meter.
    local threat = Suite.DamageMeterThreatType
    if threat and FIGHT_KEYS[key:match("^w%d+(.+)$")] and P.Get(ID, "w" .. index .. "Type") == threat + 1 then
        return false, "Threat windows do not use fights."
    end
    return true
end
P.Gates[ID] = Gate

local function Build(ctx)
    -- The adapter again: its preview hooks (DamageMeterPreviewNav.lua) load after the registry.
    P.MergedRows.Watch(ctx, ID)
    P.EditorShell.Attach(ctx, { module = ID, title = "Damage meter", height = 640, adapter = P.DamageMeterAdapter,
        preview = function(shell, parent) return P.DamageMeterPreviewNav.Build(shell, parent) end,
        room = function(width) return math.min(math.floor(width * 0.62), 700) end,
        actions = function(head, shell) Actions(ctx, head, shell) end })
end

P.RegisterPage({ key = PAGE, label = "Damage meter", title = "Damage meter", build = Build, icon = { 7, 0 },
    nav = "interface", navOrder = 3,
    aliases = { "damage_meter", "damagemeter", "meter", "dps", "details", "skada", "recount" } })
