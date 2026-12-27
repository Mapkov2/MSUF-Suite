-- The Suite's menu pages play MSUF 8.0's menu motion through the host's own helpers, on the host's real Menu2:
--   * a fold caret turns (T.ApplyCollapseRotation), as 8.0's rail and editor carets do;
--   * a parts-list group opens and closes with 8.0's fold (W.CreateLayoutMotion + W.PlayLayoutMotion, 150 ms): its
--     rows show as the fold passes them, what follows slides, at rest the list stands as laid out;
--   * the Suite's own segment rows (Workspace.WrappingTabs, the preview toolbar's view switch) slide their pill
--     (W.AttachSelectionMotion), as 8.0's segments do;
--   * the styled list opens at full opacity, including when motion is enabled.
-- Under "Reduce menu motion" every frame is in its final state at once; a host without a helper moves nothing and
-- raises nothing.
-- usage: lua suite_menu_motion_contract.lua <root> [flavor] [host]
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS" })
local env, world = mw.env, mw.world
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.InCombatLockdown = function() return false end
env.UnitAffectingCombat = function() return false end
env.IsShiftKeyDown, env.IsControlKeyDown = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end, IsAddOnLoaded = function() return true, true end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a")
    file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
Load("MSUF_Suite", {})
assert(env.MSUFSuite.Database.Initialize(nil))
local P = {}
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
assert(P.PreviewToolbar and P.ElementList and P.BasicsPanel and P.MenuWorkspace, "the editor content is not loaded")
local T, W, HB = env.MSUF2.Theme, env.MSUF2.Widgets, env.MSUFSuite.HostBridge
env.MSUF_DB = env.MSUF_DB or {}
env.MSUF_DB.general = env.MSUF_DB.general or {}

local checks = 0
local function Check(ok, message)
    assert(ok, message)
    checks = checks + 1
end
-- "Reduce menu motion" (Misc), the profile field Menu2 reads.
local function Reduced(on)
    env.MSUF_DB.general.reduceMotion = on or nil
    Check(HB.MenuReducedMotion() == (on == true), "the host does not read Reduce menu motion")
end
-- Records the calls of a host helper; the helper still runs.
local function Spy(owner, name)
    local real, calls = owner[name], {}
    assert(type(real) == "function", "the host has no " .. name)
    owner[name] = function(...)
        local call = { ... }
        call.result = real(...)
        calls[#calls + 1] = call
        return call.result
    end
    return calls, function() owner[name] = real end
end
-- Runs body on a host without the helper.
local function Without(owner, name, body)
    local real = owner[name]
    owner[name] = nil
    body()
    owner[name] = real
end
local function Near(a, b) return math.abs(a - b) < 1e-6 end
-- The client replaces a region's anchor of the same name; this world appends it, so the last one counts.
local function Top(region) return -select(5, region:GetPoint(region:GetNumPoints())) end
local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(600, 400)

------------------------------------------------------------------ 1. fold carets
do
    local arrow = parent:CreateTexture()
    local turns, restore = Spy(T, "ApplyCollapseRotation")
    Check(HB.MenuArrow(arrow, true, "nav") and Near(arrow.rotation, math.pi * 0.5), "caret: the first paint is not at rest")
    Check(#turns == 1 and turns[1][1] == arrow and turns[1][2] == true, "caret: the nav caret skips Menu2's fold motion")
    HB.MenuArrow(arrow, false, "nav")
    Check(#turns == 2 and turns[2][2] == false and not Near(arrow.rotation, 0), "caret: a nav caret snapped instead of turning")
    Reduced(true)
    HB.MenuArrow(arrow, true, "nav")
    Check(Near(arrow.rotation, math.pi * 0.5), "caret: Reduce menu motion did not leave the caret at rest at once")
    Reduced(false)
    restore()
    local plain = parent:CreateTexture()
    Without(T, "ApplyCollapseRotation", function()
        Check(HB.MenuArrow(plain, true, "nav") and Near(plain.rotation, math.pi * 0.5), "caret: an older host lost the caret")
        HB.MenuArrow(plain, false, "nav")
        Check(Near(plain.rotation, 0), "caret: an older host's caret did not snap")
    end)
end

------------------------------------------------------------------ 2. parts-list folds
do
    local List, Panel = P.ElementList, P.BasicsPanel
    local holder = env.CreateFrame("Frame", nil, parent)
    holder:SetSize(240, 300)
    Panel.AttachScroll(holder)
    holder.clip:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    holder.clip:SetSize(240, 300)
    local function Region(height)
        local region = env.CreateFrame("Frame", nil, holder.content)
        region:SetHeight(height)
        return region
    end
    -- One folding group (header, two rows), the next group's header under it: the list's own layout through List.Place.
    local header, first, second, below = Region(20), Region(24), Region(24), Region(20)
    holder.options, holder.foldClosed, holder.headers = { fold = true }, { group = true }, { group = header }
    local layouts, shift = 0, 0
    local listLayout = List.Layout
    List.Layout = function(panel)
        layouts = layouts + 1
        local y = List.Place(header, panel.content, shift, 200)
        if panel.foldClosed.group then
            first:Hide()
            second:Hide()
        else
            y = List.Place(second, panel.content, List.Place(first, panel.content, y, 200), 200)
        end
        panel.contentHeight = List.Place(below, panel.content, y, 200)
        Panel.Scroll(panel, panel.offset or 0, true)
    end
    List.Layout(holder)
    local makes, restoreMake = Spy(W, "CreateLayoutMotion")
    local plays, restorePlay = Spy(W, "PlayLayoutMotion")

    List.ToggleFold(holder, "group")
    Check(layouts == 2 and #makes == 1 and makes[1][1] == holder, "fold: the parts list skips Menu2's fold motion")
    local driver, paint = makes[1].result, makes[1][2]
    Check(#plays == 1 and plays[1][1] == driver and not plays[1][2], "fold: the fold did not play")
    Check(not first:IsShown() and not second:IsShown() and Near(Top(below), 20) and Near(holder.contentHeight, 40),
        "fold: an opening group did not start closed")
    driver.channels[1].value = 0.5
    paint(driver)
    Check(first:IsShown() and not second:IsShown() and Near(Top(below), 44), "fold: the rows do not show as the fold passes")
    driver:Stop()
    Check(first:IsShown() and second:IsShown() and Near(Top(below), 68) and Near(holder.contentHeight, 88)
        and driver:GetScript("OnUpdate") == nil, "fold: an opened group does not stand as laid out at rest")

    List.ToggleFold(holder, "group")
    Check(#plays == 2 and first:IsShown() and second:IsShown() and Near(Top(below), 68), "fold: a closing group did not start open")
    driver.channels[1].value = 0.5
    paint(driver)
    Check(first:IsShown() and not second:IsShown() and Near(Top(below), 44), "fold: a closing group does not take its rows")
    driver:Stop()
    Check(not first:IsShown() and not second:IsShown() and Near(Top(below), 20) and Near(holder.contentHeight, 40),
        "fold: a closed group does not stand as laid out at rest")

    -- A layout while the fold moves (a refresh) places the list anew: the fold ends there.
    List.ToggleFold(holder, "group")
    shift = 6
    List.Layout(holder)
    paint(driver)
    Check(driver:GetScript("OnUpdate") == nil and Near(Top(header), 6) and Near(Top(below), 74) and second:IsShown(),
        "fold: a fold painted over a newer layout")
    shift = 0
    List.Layout(holder)

    Reduced(true)
    List.ToggleFold(holder, "group")
    Check(#plays == 3 and not first:IsShown() and Near(Top(below), 20) and Near(holder.contentHeight, 40),
        "fold: Reduce menu motion did not close the group at once")
    List.ToggleFold(holder, "group")
    Check(#plays == 3 and second:IsShown() and Near(Top(below), 68), "fold: Reduce menu motion did not open the group at once")
    Reduced(false)
    restoreMake()
    restorePlay()
    Without(W, "PlayLayoutMotion", function()
        List.ToggleFold(holder, "group")
        Check(not first:IsShown() and Near(Top(below), 20), "fold: an older host did not close the group at once")
        List.ToggleFold(holder, "group")
        Check(second:IsShown() and Near(Top(below), 68), "fold: an older host did not open the group at once")
    end)
    List.Layout = listLayout
end

------------------------------------------------------------------ 3. segment pills
do
    local M = P.M
    local track, register = M.TrackRefresh, M.RegisterControlMetadata
    M.TrackRefresh, M.RegisterControlMetadata = function(_, refresh) refresh() end, nil
    local function Tabs()
        local header = env.CreateFrame("Frame", nil, parent)
        header:SetSize(400, 60)
        local ui = { header = header, width = 400, selected = "a", ctx = {}, spec = { page = "suite_test", module = "test" } }
        local row, choose = P.MenuWorkspace.WrappingTabs(ui, { { value = "a", text = "Alpha" }, { value = "b", text = "Beta" } },
            function(id) ui.selected = id return true end)
        return row, choose, ui
    end
    local attached, restoreAttach = Spy(W, "AttachSelectionMotion")
    local refreshed, restoreRefresh = Spy(W, "RefreshSelectionMotion")
    local row = Tabs()
    local call = attached[1]
    Check(#attached == 1 and call[1] == row and #call[2] == 2 and call[2][1] == row.items[1].button
        and call[2][2] == row.items[2].button and call[3] == false, "tabs: the Suite's tab row has no sliding pill")
    local relaid = false
    for _, seen in ipairs(refreshed) do relaid = relaid or seen[1] == row end
    Check(relaid, "tabs: a laid-out tab row left its pill behind")

    local views = { { id = "window", label = "Window" }, { id = "screen", label = "Screen" } }
    local state = { view = "window" }
    local bar = P.PreviewToolbar.New(parent, { views = views, view = function() return state.view end,
        setView = function(id) state.view = id end })
    call = attached[2]
    Check(#attached == 2 and call[1] == bar and #call[2] == 2 and call[2][1] == bar.views.window
        and call[2][2] == bar.views.screen and call[3] == false, "toolbar: the view switch has no sliding pill")
    P.PreviewToolbar.New(parent, { views = { views[1] }, view = function() return "window" end, setView = function() end })
    Check(#attached == 2, "toolbar: a single view, which never shows, got a pill")
    restoreAttach()
    restoreRefresh()
    Without(W, "AttachSelectionMotion", function()
        Without(W, "RefreshSelectionMotion", function()
            local plain, choose, ui = Tabs()
            Check(choose("b") and ui.selected == "b" and #plain.items == 2, "tabs: an older host lost the tab row")
            local older = P.PreviewToolbar.New(parent, { views = views, view = function() return state.view end,
                setView = function(id) state.view = id end })
            older:Refresh()
            Check(older:ChooseView("screen") and state.view == "screen", "toolbar: an older host lost the view switch")
        end)
    end)
    M.TrackRefresh, M.RegisterControlMetadata = track, register
end

------------------------------------------------------------------ 4. styled menus
do
    local S = P.S
    local confirm, styled = S.Confirm, S.StyledContextMenu
    local list, pad = env.CreateFrame("Frame", nil, env.UIParent), env.CreateFrame("Frame", nil, env.UIParent)
    local answer = list
    S.Confirm = confirm or function() end
    -- As MSUF_Suite_Modules/Dialogs.lua: the Suite's list keeps the palette; a pad or Blizzard menu stands in under a gamepad.
    S.StyledContextMenu = function(_, palette)
        if answer == list then list.palette = palette end
        answer:SetAlpha(1)
        answer:Show()
        return answer
    end
    local owner = env.CreateFrame("Button", nil, parent)
    local fades, restore = Spy(T, "PlayMotion")
    Check(P.AnchoredContextMenu(owner, function() end) == list and #fades == 0 and list:GetAlpha() == 1,
        "menu: the list must open at full opacity without flashing")
    answer = pad
    Check(P.AnchoredContextMenu(owner, function() end) == pad and #fades == 0, "menu: a stand-in menu got the Suite's fade")
    answer = list
    Reduced(true)
    Check(P.AnchoredContextMenu(owner, function() end) == list and #fades == 0 and list:GetAlpha() == 1,
        "menu: Reduce menu motion did not show the list at once")
    Reduced(false)
    restore()
    Without(T, "PlayMotion", function()
        Check(P.AnchoredContextMenu(owner, function() end) == list and list:GetAlpha() == 1, "menu: an older host lost the list")
    end)
    S.Confirm, S.StyledContextMenu = confirm, styled
end

-- Paired QoL editors switch both horizontally and vertically without saving a hover.
if P.HM.EditorShell and P.HM.EditorShell.PreviewFirst then
    for _, width in ipairs({ 980, 600 }) do
        local state = mw.M.GetPersistentMenuStateTable("editorView")
        local saved, previous = state.order, state.beforePreview
        state.order = "right"
        local details = env.CreateFrame("Frame", nil, parent)
        details:SetSize(width, 500)
        local preview, settings, ui = nil, nil, {}
        P.QoLColumns.Build({}, details, width, nil, {
            preview = function(frame) preview = frame return -180, ui end,
            settings = function(frame) settings = frame return -220 end,
        })
        local button, open, current = assert(ui.layoutButton), W.OpenDropdown, W.IsDropdownOpen
        local pick, rows
        W.OpenDropdown = function(_, items, _, choose) rows, pick = items, choose end
        W.IsDropdownOpen = function(owner) return owner == button end
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        Check(#rows == 2, "paired editor offered an absent parts column")
        local focus = assert(button._msuf2DropdownFocus, "paired layout has no hover")
        local drivers, restore = Spy(W, "CreateLayoutMotion")
        focus(rows[2])
        mw:RunTimers()
        local driver = assert(drivers[1]).result
        driver.foldClock.GetSmoothProgress = function() return 0.5 end
        MenuWorld.FireScript(driver, "OnUpdate", 0)
        local _, _, _, x, y = preview:GetPoint(1)
        Check(width == 980 and x == 180 and y == 0 or width == 600 and x == 0 and y == -110, "pair midpoint")
        Check(state.order == "right" and state.beforePreview == previous, "a hover saved a pair layout")
        focus(nil)
        driver:Stop()
        Check(select(2, preview:GetPoint(1)) == settings, "pair close did not restore settings first")
        Reduced(true)
        pick("center")
        Check(select(2, settings:GetPoint(1)) == preview and not driver:GetScript("OnUpdate"), "pair reduced motion")
        Reduced(false)
        W.OpenDropdown, W.IsDropdownOpen = open, current
        state.order, state.beforePreview = saved, previous
        restore()
    end
end

------------------------------------------------------------------ 5. styled scrollbars skip duplicate thumb
do
    local Panel, style = P.BasicsPanel, T.StyleScrollFrame
    local styled = env.CreateFrame("Frame", nil, parent)
    styled:SetSize(240, 200)
    local fakeBar = env.CreateFrame("Frame", nil, styled)
    T.StyleScrollFrame = function() return fakeBar end
    Panel.AttachScroll(styled)
    styled.clip:SetSize(240, 200)
    Panel.Thumb(styled, styled.clip, 600, 0)
    Check(styled.scrollThumb == nil, "scroll: a styled ScrollFrame got a duplicate scrollThumb")
    local stale = env.CreateFrame("Frame", nil, styled):CreateTexture()
    styled.scrollThumb = stale
    stale:Show()
    Panel.Thumb(styled, styled.clip, 600, 40)
    Check(not stale:IsShown(), "scroll: a styled ScrollFrame did not hide an existing scrollThumb")
    T.StyleScrollFrame = nil
    local legacy = env.CreateFrame("Frame", nil, parent)
    legacy:SetSize(240, 200)
    Panel.AttachScroll(legacy)
    legacy.clip:SetSize(0, 200)
    legacy:SetWidth(0)
    Panel.Scroll(legacy, 0)
    Check(legacy.content:GetWidth() == parent:GetWidth() - 2, "scroll: lost parent width before first layout")
    legacy:SetParent(nil)
    Panel.Scroll(legacy, 0)
    Check(legacy.content:GetWidth() == 1, "scroll: detached holder needs the minimum width")
    legacy:SetParent(parent)
    legacy:SetWidth(240)
    legacy.clip:SetSize(240, 200)
    Panel.Scroll(legacy, 0)
    Check(legacy.content:GetWidth() == 240, "scroll: a measured clip must take precedence")
    Panel.Thumb(legacy, legacy.clip, 600, 0)
    Check(legacy.scrollThumb ~= nil and legacy.scrollThumb:IsShown(), "scroll: an older host lost its fallback scrollThumb")
    local preview = env.CreateFrame("Frame", nil, parent)
    preview:SetSize(240, 200)
    Panel.Thumb(preview, preview, 600, 0)
    Check(preview.scrollThumb ~= nil and preview.scrollThumb:IsShown(), "scroll: a plain preview frame lost its scrollThumb")
    T.StyleScrollFrame = style
end

-- A blocked first click never created the host's pooled dropdown list.
Without(env, "MSUF2NativeDropdownScroll", function()
    P.HM.FollowDropdownRows({ _msuf2DropdownFocus = function() error("focused a row before the list opened") end })
end)

-- Try a choice through the actual host grid. The display changes, the value and the
-- live module do not. Older hosts retain the ordinary click path.
if W.BindDropdownPreview then
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    parent:SetSize(400, 400)
    local id, key = "actionbars", "bar2Start"
    local saved = P.S.Config(id)
    local previous = saved[key]
    local row = P.RuleRow("suite_actionbars", id, P.catalog[id].rules[key])
    local ctx = { key = "suite_actionbars", refreshers = {} }
    local grid = P.W.SettingsRows(ctx, parent, { x = 0, y = 0, width = 300, columns = 1, rows = { row } })
    local field = assert(grid.controls[key])
    local shown
    local function Draw()
        shown = P.PreviewConfig(id, parent, Draw)[key]
    end
    Draw()
    field:SetValue(previous)
    field:Click("LeftButton")
    local over
    for _, entry in ipairs(world.widgets.frames) do
        if entry._msuf2Owner == field and entry._msuf2Value ~= previous and entry:IsVisible() then over = entry break end
    end
    assert(over, "missing bar corner choice")
    MenuWorld.FireScript(over, "OnEnter")
    mw:RunTimers()
    Check(shown == over._msuf2Value and field:GetValue() == previous, "preview did not follow the focused corner")
    Check(P.S.Config(id) == saved and saved[key] == previous and row.get() == previous, "hover wrote the corner")
    W.CloseDropdown(true)
    mw:RunTimers()
    Check(shown == previous and P.PreviewConfig(id) == saved, "closed list kept the sample corner")
    local look = P.catalog[id].look
    local nextLook, changed
    for index, preset in pairs(look.presets) do
        if index ~= saved[look.key] then
            for setting, value in pairs(preset) do
                if saved[setting] ~= value then nextLook, changed = index, setting break end
            end
        end
        if changed then break end
    end
    local before = saved[assert(changed)]
    local presetRow = P.RuleRow("suite_actionbars", id, P.catalog[id].rules[look.key])
    local presetGrid = P.W.SettingsRows(ctx, parent, { x = 0, y = 0, width = 300, columns = 1, rows = { presetRow } })
    local selector = assert(presetGrid.controls[look.key])
    selector:SetValue(saved[look.key])
    selector:Click("LeftButton")
    local entry
    for _, item in ipairs(world.widgets.frames) do
        if item._msuf2Owner == selector and item._msuf2Value == nextLook and item:IsVisible() then entry = item break end
    end
    MenuWorld.FireScript(assert(entry, "no look choice"), "OnEnter")
    mw:RunTimers()
    local draft = P.PreviewConfig(id)
    Check(draft[look.key] == nextLook and draft[changed] == look.presets[nextLook][changed], "hover did not expand the look")
    Check(saved[changed] == before and P.Get(id, changed) == before, "preview wrote the preset")
    W.CloseDropdown()
    Check(P.PreviewConfig(id) == saved, "preset survived close")
end

-- Coupled fields must remain private, including centering a free data bar.
-- Commit through the real dropdown and verify one complete keyboard history step.
if W.BindDropdownPreview then
    local M, id = mw.M, "dataTexts"
    world.widgets.Methods.GetUnboundedStringWidth = world.widgets.Methods.GetStringWidth
    world.widgets.Methods.SetMotionScriptsWhileDisabled = function() end
    assert(P.LoadEditors())
    assert(M.SyncExternalHistoryState())
    assert(M.SelectPage("suite_dataTexts"))
    local before = { bar1Dock = 3, bar1MinimapDock = false, bar1Point = 9, bar1X = 61, bar1Y = -47 }
    local free = { bar1Dock = P.Suite.DataTextDock.FREE, bar1MinimapDock = false, bar1Point = 5, bar1X = 0, bar1Y = 0 }
    assert(P.SetMany(id, before))
    assert(M.SyncExternalHistoryState())
    local registry = P.DataTextsRegistry
    local bar = registry.Bar
    registry.Bar = function() return 1 end
    local row = assert(P.DataTextsShellEditors.BASICS.position()[1])
    registry.Bar = bar
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    parent:SetSize(500, 500)
    local grid = P.W.SettingsRows({ key = "suite_dataTexts", refreshers = {} }, parent,
        { x = 0, y = 0, width = 350, columns = 1, rows = { row } })
    local field = assert(grid.controls.bar1Dock)
    local function Match(config, expected)
        for key, value in pairs(expected) do Check(config[key] == value, "wrong data bar value " .. key) end
    end
    local paints = 0
    P.PreviewChoice(id, parent, function() paints = paints + 1 end)
    field:SetValue(row.get())
    field:Click("LeftButton")
    local entries = {}
    for _, entry in ipairs(world.widgets.frames) do
        if entry._msuf2Owner == field and entry:IsVisible() then entries[entry._msuf2Value] = entry end
    end
    local target = assert(entries[free.bar1Dock])
    for _ = 1, 15 do
        MenuWorld.FireScript(entries[6], "OnEnter")
        MenuWorld.FireScript(entries[6], "OnLeave")
        MenuWorld.FireScript(target, "OnEnter")
    end
    mw:RunTimers()
    Match(P.PreviewConfig(id), free)
    Match(P.S.Config(id), before)
    Check(paints == 1, "more than one paint in a tick")
    MenuWorld.FireScript(target, "OnClick")
    Match(P.S.Config(id), free)
    Check(P.PreviewConfig(id) == P.S.Config(id), "stale data bar sample")
    local function Press(key, shift, expected)
        env.IsControlKeyDown = function() return true end
        env.IsShiftKeyDown = function() return shift end
        MenuWorld.FireScript(M.frame, "OnKeyDown", key)
        MenuWorld.FireScript(M.frame, "OnKeyUp", key)
        Match(P.S.Config(id), expected)
    end
    Press("Z", false, before)
    Press("Y", false, free)
    Press("Z", false, before)
    Press("Z", true, free)
end

print(("menu motion contract passed (%s, %d checks)"):format(flavor, checks))
