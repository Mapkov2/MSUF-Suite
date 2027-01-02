local _, P = ...
-- The damage meter's editor adapter (pattern v2, Menu/EditorShell.lua item 2): the hooks the
-- shared editor asks the module, loaded before DamageMeterRegistry.lua registers it.
--   scope     the top bar's tabs: All windows (the look page, DamageMeterLooks.lua; its "For all
--             windows" lists every setting) and Window 1..N (that window's own settings and the
--             styling every window shares, marked "Applies to all windows"). The preview draws
--             the window of the last window tab (Window.Selected / Window.Select)
--   presence  a part needs its own switch plus the part row's gate; the two timers read on
--             only while Show combat time is on too, and turning one on turns it on (their
--             gate); heldBy names the settings that keep a part off although its switch is on
--   chips     Outline on the four outlined parts (MSUF's Frame Outline overview); Colors and
--             Layer come from the registry (the part's color rules, its preview-edited layer)
--   editors   DamageMeterEditors.lua; preview hooks: DamageMeterPreviewNav.lua
-- Nothing here builds a frame or runs per frame.
local ID = "damageMeter"
local Tr = P.Tr
local A = {}
P.DamageMeterAdapter = A
local RowShown = P.MergedRows.RowShown(ID)
function A.RowShown(spec, scope)
    local key = spec.keys and spec.keys[1]
    if key and (key:match("[Ss]hadowOpacity$") or key:match("[Ss]hadowDistance$")) then
        return P.MeterText.ShowShadow(key)
    end
    return RowShown(spec, scope)
end

------------------------------------------------------------------ the selected window
local Window = {}
P.DamageMeterWindow = Window
-- The scope id of the All windows tab (the shared settings); a window tab is "w<N>".
Window.ALL = "all"
local selected = 1
local function Count() return P.Get(ID, "windowCount") or 1 end

function Window.Selected()
    selected = math.max(1, math.min(selected, Count()))
    return selected
end

function Window.Select(value)
    local index = tonumber(type(value) == "string" and value:match("^w?(%d+)$") or value)
    if not index or index % 1 ~= 0 or index < 1 or index > Count() then return false end
    if index == selected then return true end
    selected = index
    if P.MeterWindows.popup then P.MeterWindows.popup.Hide() end
    return true
end

local function Module() return P.EditorRegistry.Module(ID) end

function P.Suite.Menu.FocusMeterWindow(index)
    if P.Combat() then return false end
    local timer = index == "timer"
    if not timer and (type(index) ~= "number" or index < 1 or index > Count()) then return false end
    return Module().nav.SelectPart(timer and "floatingTimer" or "window",
        { kind = timer and Window.ALL or "w" .. index, tab = "all", view = true })
end

-- Whether a window's tab shows (its own settings are on it), not All windows.
function Window.OwnTab()
    local scope = P.EditorRegistry.Scope(Module())
    return scope ~= nil and scope ~= Window.ALL
end

------------------------------------------------------------------ scope
-- A window tab selects that window in the preview; All windows leaves the preview's window as it is.
-- The preview repaints either way: what it lets you edit (the window's own place and size) follows the tab.
function A.OnScope(scope)
    if scope ~= Window.ALL then Window.Select(scope) end
    P.DamageMeterLooks.OnScope(scope)
    P.Refresh()
end

-- On a window tab the pinned row holds only that window's meter and fight, and says so.
function A.PartLabel(part, scope)
    if part.key == "meter" and scope and scope ~= Window.ALL then return "Meter and fight" end
end

-- Whether a part has a setting of the window itself on a window tab (the rest of a window tab is shared styling).
local function OwnSettings(part, scope)
    local registry = Module().registry
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            if key:match("^w%d+%u") then return true end
        end
    end
    return false
end

function A.AppliesText(part, scope)
    if scope ~= Window.ALL then
        if scope and not OwnSettings(part, scope) then return Tr("Applies to all windows") end
        return
    end
    if part.key == "headerTimer" then
        local index = Window.Selected()
        if P.Get(ID, "w" .. index .. "HideHeaderTimer") then
            return Tr("All windows · Hidden in window %d"):format(index)
        end
    end
    return Tr("Applies to all windows")
end

-- The tab a part opens on when the current one lacks it: the window's own settings on the selected
-- window's tab, the shared ones on All windows.
function A.ScopeFor(part)
    if Module().registry.HasScope(part.applies, Window.ALL) then return Window.ALL end
    return "w" .. Window.Selected()
end

------------------------------------------------------------------ presence
-- The values that keep a part off: the icon's "None" style, else false.
local OFF = { iconStyle = 1 }
local function Off(key)
    local value = P.Get(ID, key)
    if OFF[key] ~= nil then return value == OFF[key] end
    return value == false
end

function A.Gate(part) return part.row and part.row.gate or nil end

-- The two timers need Show combat time as well: their switch reads on only while both are, and the
-- switch turns the gate on with the part, so the setting needs no row of its own.
local TIMER_SWITCHES = { headerTimer = "headerTimer", floatingTimer = "timer" }
function A.Presence(part)
    local key = TIMER_SWITCHES[part.key]
    if key then return P.Get(ID, key) == true and P.Get(ID, "combatTime") == true end
end

-- The setting that keeps the part off although its switch is on, or nil.
function A.Blocker(_, part)
    local held = part.row and part.row.heldBy
    if not held then return nil end
    for key in held:gmatch("%S+") do
        if Off(key) then return key end
    end
end

function A.ReasonText(reason)
    local rule = type(reason) == "string" and P.catalog[ID].rules[reason]
    return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
end

------------------------------------------------------------------ chips
-- MSUF's Frame Outline overview rows (Menu/OutlineOverview.lua:12-15).
local OUTLINE = { windowBorder = "borderSize", rowBorder = "rowBorderSize", iconBorder = "iconBorderSize",
    floatingTimer = "timerBorderSize" }
function A.Outline(part) return OUTLINE[part.key] end

------------------------------------------------------------------ search
-- Keep one sidebar entry per template, except the per-window timer overrides.
-- Their individual scope is part of the search result and the exact destination.
-- A favourite saved from the former preset buttons lands on the single Look dropdown.
local presetControls
function A.TargetKey(target)
    if not target.controlId then return end
    if not presetControls then
        presetControls = {}
        for _, index in ipairs({ 1, 2, 3, 5 }) do
            local control = P.Meta("suite_damageMeter", ID, "look." .. index, "action").controlId
            if control then presetControls[control] = true end
        end
    end
    if presetControls[target.controlId] then return "look" end
end

function A.RevealTarget(key, opts)
    local index = tonumber(key:match("^w(%d+)%u"))
    if not index or index <= Count() then return end
    local _, reason, setting = P.Gates[ID](P.catalog[ID].rules[key], key)
    if reason and not opts.quiet and P.M.ShowStatusFeedback then P.M.ShowStatusFeedback(reason, "warning", 3) end
    return setting
end

function A.SidebarSearchable(key)
    if not key:match("^w[2-5]%u") then return true end
    local timer = key:match("^w([2-5])HideHeaderTimer$")
    if not timer then return false end
    Window.indexedCount = Count()
    return tonumber(timer) <= Window.indexedCount
end

-- Catalog-hidden rules with a home here are found too: the header buttons' offsets and sizes
-- (preview handles) and the gradient directions (the direction pad).
function A.SearchHidden(_, key)
    local mod = P.EditorRegistry.Modules()[ID]
    local registry = mod and mod.registry
    local record = registry and registry.Setting(key)
    if not record or registry.Dropped(key) then return false end
    return registry.PreviewEdited(record) or record.editor ~= nil
end

-- The parts that took over a part of their own (the buttons' checklist, rank numbers) keep its words.
A.Words = {
    meter = "damage meter dps hps details skada recount", window = "frame size position scale",
    bars = "rows bar texture rank numbers", floatingTimer = "combat time clock",
    headerTimer = "combat time clock",
    buttons = "fight and meter buttons selectors filter damage by target current overall toggle",
    -- The parts list's former group title.
    name = "bar texts", value = "bar texts",
}
