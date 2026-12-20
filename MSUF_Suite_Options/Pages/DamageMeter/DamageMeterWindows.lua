local _, P = ...
-- The meter windows as the page's window tabs (after All windows, which holds what they share), the
-- way Action Bars lists its bars: a window tab picks the window the preview draws, and "Copy Window 1 to…"
-- hands one window's own settings to another. Copying never touches a window's screen position or its
-- anchor, which would stack two windows, and never the styling, which every window shares.
local M, HM, Tr = P.M, P.HM, P.Tr
local ID, PAGE = "damageMeter", "suite_damageMeter"
local Windows = {}
P.MeterWindows = Windows

-- A template key of window 1 ("w1Width") resolved to the selected window.
function Windows.KeyFn(selected)
    return function(key)
        local suffix = key:match("^w%d+(.+)$")
        return suffix and ("w" .. selected() .. suffix) or key
    end
end

-- The categories of the Copy popup: the per-window settings each one hands over,
-- by their name after "w1". The rest of a window's keys are excluded on purpose.
Windows.CATEGORIES = {
    { key = "meter", label = "Meter and fight", suffixes = { "Type", "Session", "HideHeaderTimer", "AutoCurrent", "SyncSession",
        "MythicSwap", "MythicType", "RoleTank", "RoleHealer", "RoleDamager", "CombatType", "WipeType", "OwnSpells" } },
    { key = "size", label = "Size", suffixes = { "Width", "Height", "RaidRows", "Scale" } },
    { key = "behavior", label = "Window behavior", suffixes = { "Layer", "Locked", "ClickThrough" } },
    { key = "visibility", label = "Visibility", suffixes = { "LoadVisibility", "GroupCondition", "RequireTarget",
        "HideDungeon", "HideDelve", "HideRaid", "HidePvP", "HideWorld" } },
}
-- Where a window sits: copying these would put two windows in one place.
Windows.EXCLUDED = { "X", "Y", "AnchorWindow", "AnchorSide", "AnchorGap" }

-- Whether `from` can hand its value to `to` (same kind and range), and that value.
local function Copyable(from, to)
    local rules = P.catalog[ID].rules
    local source, target = rules[from], rules[to]
    if not (source and target) or source.hidden or target.hidden or source.previewOnly or target.previewOnly then return false end
    local value = P.Get(ID, from)
    if type(value) ~= type(target.default) then return false end
    if type(value) == "number" and (target.min and value < target.min or target.max and value > target.max) then return false end
    return true, value
end

-- The values window `target` takes from window `source` for the selected
-- categories (a set of keys) and the categories that have anything to copy.
function Windows.CopyValues(source, target, selected)
    local values, available = {}, {}
    if source == target then return values, available end
    for _, category in ipairs(Windows.CATEGORIES) do
        for _, suffix in ipairs(category.suffixes) do
            local ok, value = Copyable("w" .. source .. suffix, "w" .. target .. suffix)
            if ok then
                available[category.key] = true
                if selected[category.key] then values["w" .. target .. suffix] = value end
            end
        end
    end
    return values, available
end

local function WindowCount() return P.Get(ID, "windowCount") end

-- A window above the count keeps its settings but is not one of the windows now.
local function InCount(index) return index >= 1 and index <= WindowCount() end

local function WindowLabel(index) return Tr("Window %d"):format(index) end

-- Applies the copy in one undo step; says so when nothing differs or a window is
-- above the count.
function Windows.Copy(source, target, selected)
    if P.Combat() or source == target then return false end
    local values = InCount(source) and InCount(target) and Windows.CopyValues(source, target, selected) or {}
    for key, value in pairs(values) do
        if P.Get(ID, key) == value then values[key] = nil end
    end
    if not next(values) then
        if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Nothing was copied."), "warning", 2) end
        return false
    end
    local label = M.HistoryStepLabel and P.CopyStepLabel(ID, values, WindowLabel(target))
    return P.SetMany(ID, values, label) ~= false
end

-- Wires the button to the shared Copy popup and returns the popup (nil on a
-- host without one: the button then offers a menu of windows).
local function CopyPopup(ctx, head, button, access)
    HM.SkipHistoryCheckpoint(button)
    local shared = M.UnitSectionsShared
    local selected, all, state = {}, {}, {}
    local targets = {}
    for index = 1, P.Suite.DamageMeterMaxWindows do targets[index] = index end
    for _, category in ipairs(Windows.CATEGORIES) do selected[category.key], all[category.key] = true, true end
    local function Target(source)
        local count = WindowCount()
        if state.target and state.target ~= source and state.target <= count then return state.target end
        state.target = source == 1 and 2 or 1
        return state.target
    end
    local function Aim(key)
        state.target = key
        state.available = select(2, Windows.CopyValues(access.selected(), key, all))
    end
    if not (shared and shared.MakeScopeCopyPopup) then
        button:SetScript("OnClick", function(anchor)
            local from = access.selected()
            if P.Combat() then return end
            P.ContextMenu(anchor, function(_, menu)
                for index = 1, WindowCount() do
                    if index ~= from then
                        menu:CreateButton(WindowLabel(index), function() Windows.Copy(from, index, all) end)
                    end
                end
            end)
        end)
        return
    end
    local popup = shared.MakeScopeCopyPopup(button, {
        controlDomain = "suite", controlPageKey = ctx.key, controlPath = "damageMeter.copy", width = 430,
        targetWidth = 84, categoryWidth = 170, categoryColumnWidth = 205,
        copyTitle = Tr("Damage Meter"), note = "Positions stay unchanged.",
        onPair = function(from, to) state.available = select(2, Windows.CopyValues(from, to, all)) end,
        categories = Windows.CATEGORIES, scopes = selected, targets = targets,
        sourceKey = access.selected, sourceLabel = WindowLabel, targetLabelText = WindowLabel,
        selectedTarget = function() return state.target end, onTargetClick = Aim,
        isTargetVisible = function(key, from) return key ~= from and key <= WindowCount() end,
        isCategoryAvailable = function(key) return state.available and state.available[key] == true end,
        runLabel = "Copy selected", runWidth = 128,
        onRun = function(api, panel)
            local from, to = access.selected(), state.target
            if api and api.from then from, to = api.source, api.target end
            if to and Windows.Copy(from, to, selected) then
                if M.ShowStatusFeedback then M.ShowStatusFeedback(Tr("Copied to %s"):format(WindowLabel(to)), "ok", 1.8) end
                panel:Hide()
            end
        end,
    })
    button:SetScript("OnClick", function(anchor)
        if P.Combat() or WindowCount() < 2 then return end
        Aim(Target(access.selected()))
        popup.Show(anchor)
    end)
    head:HookScript("OnHide", popup.Hide)
    return popup
end

-- Every window's tab label, for the copy button's widest caption.
function Windows.Labels()
    local labels = {}
    for index = 1, P.Suite.DamageMeterMaxWindows do labels[index] = WindowLabel(index) end
    return labels
end

-- "Copy Window 1 to…" in the editor's top bar (right edge of `head`): the shared Copy popup
-- from the selected window to another configured one. access = { selected = fn -> index,
-- select = fn(index), own = fn -> true on a window tab }. Shown on a window tab while there are two
-- windows or more (All windows has no window to copy from). Returns the button.
function Windows.CopyAction(ctx, head, access)
    local copy = P.EditorTopBar.CopyButton(head, Windows.Labels())
    -- Keep the full source window name for the tooltip and command label.
    local source = P.HM.GetControlLabel(copy)
    if source then source:Hide() end
    copy.short = P.T.Font(copy, "GameFontNormal", "Copy...", P.T.colors.text, "card")
    copy.short:SetPoint("CENTER")
    copy:SetWidth(120)
    M.AddTooltip(copy, function() return P.EditorTopBar.CopyCaption(WindowLabel(access.selected())) end, nil, { hook = true })
    local shownCount
    M.TrackRefresh(ctx, function()
        local count = WindowCount()
        copy:SetShown(count > 1 and access.own() == true)
        P.SetButtonText(copy, source and P.EditorTopBar.CopyCaption(access.own() and WindowLabel(access.selected()) or nil) or P.Tr("Copy..."))
        if shownCount ~= count and Windows.popup then Windows.popup.Hide() end
        shownCount = count
    end)
    Windows.popup = CopyPopup(ctx, head, copy, access)
    return copy
end
