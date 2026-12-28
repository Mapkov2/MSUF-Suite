-- Action Bars Looks tab and arrangement tiles on the real Suite menu (fixture of suite_menu_geometry_contract.lua):
--   1. the page opens on the Looks tab (All bars): look cards, the parts list and settings hidden, every bar that is
--      on drawn in the overview, a click on a bar opens its tab;
--   2. every look card writes the look and its visual keys as one undo step "All bars, Look: <card>", is marked
--      and undoes;
--   3. "On every button" chips are mixed while bars differ, a click sets every bar in one undo step; "Bars on my
--      screen" switches a bar off and on;
--   4. the wide button shows the shared settings, a click on the All bars tab brings the looks back, a search hit
--      (adapter Expand) opens the settings;
--   5. the arrangement tiles write the bar's rows for its button count (1-4 rows, 2 columns, 1 column), one undo
--      step each, the matching tile marked; combat refuses every click.
-- usage: lua suite_actionbars_looks_contract.lua <root> <Mainline|Forever> <host>
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local M, P, MenuWorld = F.M, F.P, F.MenuWorld
local ID = "actionbars"
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
-- Base handler and hooks, as the client runs a click.
local function Click(button) F.MenuWorld.FireScript(button, "OnClick", "LeftButton") end
local methods = F.world.widgets.Methods
-- The cooldown methods the bar preview needs (as the geometry contract adds them after its fixture return).
methods.SetDrawBling = methods.SetDrawBling or function() end
methods.SetSwipeColor = methods.SetSwipeColor or function() end
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    if not self.countdownFont then self.countdownFont = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownFont
end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
assert(M.SyncExternalHistoryState(), "no undo baseline")
P.S.Config(ID).enabled = true

assert(M.SelectPage("suite_actionbars"), "suite_actionbars did not open")
F.mw:RunTimers(1000)
local mod = P.EditorRegistry.Module(ID)
local ui = assert(mod.nav.ui, "no editor shell")
local page = assert(ui.actionBarLooks, "the Looks tab was not attached")
local Adapter = P.ActionBarsAdapter
-- The homes on the real registry and client (every shown setting in one home and section, the data's names known).
local homeFailures = dofile(root .. "/tools/tests/suite_homes_support.lua").Check(P, ID)
Check(#homeFailures == 0, table.concat(homeFailures, "\n"))
local function Show(frame)
    frame:Show()
    if not page.built then MenuWorld.FireScript(frame, "OnShow") end
end

-- 1. Looks first (the fixture lays out no anchors: the body gets a wide menu's size).
ui.body:SetSize(1240, 640)
ui:Layout()
Check(P.EditorRegistry.Scope(mod) == "all" and page.active and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(),
    "the page does not open on the Looks tab")
Show(page.frame)
page.frame.clip:SetWidth(620)
page:Layout()
page:Refresh(true)
local names = {}
for _, frame in ipairs(page.cards) do names[#names + 1] = frame.card.name end
Check(table.concat(names, ", ") == "Current look, Midnight Dark, Midnight Blue, Clean Modern, Class Style, MSUF Forever",
    "the look cards are " .. table.concat(names, ", "))
do
    local selected, steps = P.LookPage.Selected(page), #M.historyUndo
    Click(page.cards[1])
    Check(selected == page.cards[4].card.key and page.cards[4].selected and #M.historyUndo == steps,
        "AB-8 unchanged Current look displaced Clean Modern")
end
local overview = Adapter.preview and Adapter.preview.overview
Check(overview and overview:IsVisible() and not Adapter.preview.host:IsVisible(), "the overview does not replace the bar preview")
overview:SetSize(560, 600)
MenuWorld.FireScript(overview, "OnSizeChanged")
Check(overview.zoomBar and overview.zoomBar.actions.zoomFit, "overview has no Fit")
local drawn = 0
for index, bar in pairs(overview.bars) do
    if bar:IsShown() then
        drawn = drawn + 1
        Check(not Adapter.BarOff(index), "the overview draws bar " .. index .. ", which is off")
    end
end
local on = 0
for index = 1, P.Suite.ActionBarCount do
    if Adapter.Available(index) and not Adapter.BarOff(index) then on = on + 1 end
end
Check(drawn == on and on > 0, "the overview draws " .. drawn .. " of " .. on .. " bars that are on")

-- A display change can resize UIParent without resizing the preview column.
do
    local parent, fire = F.mw.env.UIParent, MenuWorld.FireScript
    local width, height = parent:GetSize()
    local columnW, columnH = overview:GetSize()
    fire(overview, "OnShow")
    Check(overview.events.DISPLAY_SIZE_CHANGED and overview.events.UI_SCALE_CHANGED, "overview misses display changes")
    local config, paints = P.PreviewConfig, 0
    P.PreviewConfig = function(id, frame, ...)
        if frame == overview then paints = paints + 1 end
        return config(id, frame, ...)
    end
    local function Matches()
        local scale = overview.zoom.current
        return math.abs(overview.screen:GetHeight() / scale - parent:GetHeight()) < .001
            and math.abs(overview.screen:GetWidth() / scale - parent:GetWidth()) < .001
    end
    fire(overview, "OnEvent", "DISPLAY_SIZE_CHANGED")
    parent:SetSize(width * 4 / 3, height * 4 / 3)
    F.mw:RunTimers(1000)
    Check(paints == 1 and Matches() and overview:GetWidth() == columnW and overview:GetHeight() == columnH,
        "same-column display change kept the old screen")
    fire(overview, "OnEvent", "UI_SCALE_CHANGED")
    F.mw:RunTimers(1000)
    Check(paints == 1, "same logical screen repainted the overview")
    parent:SetSize(width, height)
    fire(overview, "OnEvent", "UI_SCALE_CHANGED")
    fire(overview, "OnEvent", "DISPLAY_SIZE_CHANGED")
    F.mw:RunTimers(1000)
    Check(paints == 2 and Matches(), "return to the original screen did not paint exactly once")
    P.PreviewConfig = config
end

-- Ctrl-wheel, drag on empty space, and pan on a clickable bar all move just the preview.
do
    local env, fire = F.mw.env, MenuWorld.FireScript
    local ctrl, cursor, down = env.IsControlKeyDown, env.GetCursorPosition, env.IsMouseButtonDown
    local held, x, y = nil, 100, 100
    env.IsControlKeyDown = function() return true end
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function(key) return key == held end
    local zoom, undo = overview.zoom, #M.historyUndo
    local first = overview.bars[1]
    Check(overview:GetScript("OnMouseWheel"), "All bars has no Ctrl-wheel handler")
    Click(overview.zoomBar.actions.zoomOne)
    for _, surface in ipairs({ overview, first, overview, first }) do
        fire(surface, "OnMouseWheel", 1)
    end
    Check(zoom.current == 3, "wheel on the background and bars did not reach 300%")
    local function Pan(surface, key, dx, dy)
        local _, _, _, a, b = overview.screen:GetPoint(1)
        held = key
        fire(surface, "OnMouseDown", key)
        x, y = x + dx * overview:GetEffectiveScale(), y + dy * overview:GetEffectiveScale()
        fire(surface, "OnMouseUp", key)
        held = nil
        local _, _, _, u, v = overview.screen:GetPoint(1)
        assert(math.abs(u - a - dx) < .001 and math.abs(v - b - dy) < .001, "All bars lost a pan on " .. key .. " got " .. (u-a) .. "," .. (v-b))
    end
    env.IsControlKeyDown = function() return false end
    Pan(overview, "LeftButton", -61, 43)
    Pan(first, "RightButton", 20, -32)
    Check(math.abs(zoom.x + 41) < .001 and math.abs(zoom.y - 11) < .001, "pan lost its camera origin")
    Check(#M.historyUndo == undo and page.active, "pan changed the bar or the profile")
    local shift = env.IsShiftKeyDown
    local second = assert(overview.bars[2])
    env.IsShiftKeyDown = function() return true end
    Click(first)
    Click(second)
    env.IsShiftKeyDown = function() return false end
    local kit = overview.kit
    Check(kit and kit:Grouped(first) and kit:Grouped(second) and page.active, "Shift-click did not group the bars")
    Pan(first, "RightButton", 8, 10)
    Check(kit:Grouped(first) and kit:Grouped(second) and #M.historyUndo == undo, "camera drag changed multi-selection")
    local a, b = P.Get(ID, "bar1X"), P.Get(ID, "bar2X")
    held = "LeftButton"
    fire(second, "OnMouseDown", held)
    x = x + 12 * zoom.current * overview:GetEffectiveScale()
    fire(second, "OnMouseUp", held)
    fire(second, "OnClick", held)
    held = nil
    Check(P.Get(ID, "bar1X") == a + 12 and P.Get(ID, "bar2X") == b + 12 and page.active, "group drag used wrong scale")
    Check(#M.historyUndo == undo + 1 and M.Undo() and P.Get(ID, "bar1X") == a and P.Get(ID, "bar2X") == b, "group undo")
    fire(overview, "OnEvent", "PLAYER_REGEN_DISABLED")
    Check(not kit:Selected() and not kit.group, "bar selection survived combat start")
    env.IsShiftKeyDown = shift
    Click(overview.zoomBar.actions.zoomFit)
    Check(zoom.x == 0 and zoom.y == 0 and not zoom.hand, "Fit left the screen displaced")
    env.IsControlKeyDown, env.GetCursorPosition, env.IsMouseButtonDown = ctrl, cursor, down
end

-- The overview plays a sample. Its labels and hit areas stay put while only the icons disappear.
do
    local config, V = P.S.Config(ID), P.Suite.ActionBarEnum.VISIBILITY
    local old, steps = {}, #M.historyUndo
    local bridge = P.Suite.HostBridge
    local reduced = bridge.MenuReducedMotion
    bridge.MenuReducedMotion = function() return false end
    for key, value in pairs({ bar1Visibility = V.ALWAYS, bar1UseGlobalVisibility = false,
        bar2Visibility = V.MOUSEOVER, bar2UseGlobalVisibility = false, bar2Alpha = 80, bar2FadeAlpha = 0,
        bar3Visibility = V.COMBAT, bar3UseGlobalVisibility = false, mouseoverShowAll = false }) do
        old[key] = { config[key] }
        config[key] = value
    end
    MenuWorld.FireScript(overview, "OnSizeChanged")
    local one, two, three = overview.bars[1], overview.bars[2], overview.bars[3]
    assert(one and two and three and two.icons, "missing independent visibility sample")
    if P.supportsDropdownPreview then
        local owner = F.env.CreateFrame("Button", nil, overview)
        P.BindDropdownPreview(owner, P.RuleRow("suite_actionbars", ID, P.catalog[ID].rules.bar2Visibility))
        local hover = owner._msuf2DropdownPaint
        hover(V.NEVER)
        Check(not two:IsShown(), "overview ignored a hidden bar draft")
        hover(V.ALWAYS)
        Check(two:IsShown() and two.icons:GetAlpha() > 0, "overview retained the previous draft")
        hover(nil)
        Check(two:IsShown() and two.icons:GetAlpha() == 0 and config.bar2Visibility == V.MOUSEOVER, "overview did not cancel")
    end
    local function Tick()
        MenuWorld.FireScript(overview.motion.frame, "OnUpdate", 2.1)
    end
    Check(one.icons:GetAlpha() > 0 and not one.rest:IsShown(), "Always should stay visible")
    Check(two.icons:GetAlpha() == 0 and two.rest:IsShown() and two:IsShown(), "the hidden mouseover bar lost its hit area")
    Check(three.icons:GetAlpha() == 0 and three.rest:IsShown(), "combat bar visible out of combat")
    Tick()
    Check(two.icons:GetAlpha() == .8 and not two.rest:IsShown(), "mouseover sample ignores configured opacity")
    Tick()
    Tick()
    Check(three.icons:GetAlpha() > 0 and two.rest:IsShown(), "combat preview shows the wrong bars")
    MenuWorld.FireScript(two, "OnEnter")
    Check(two.icons:GetAlpha() == .8 and not two.rest:IsShown(), "manual hover did not take priority")
    MenuWorld.FireScript(two, "OnLeave")
    Check(two.rest:IsShown(), "leaving did not restore the idle state")
    config.bar1Visibility, config.bar3Visibility = V.MOUSEOVER, V.MOUSEOVER
    local preview = Adapter.preview
    preview.column:SetSize(812, 630)
    MenuWorld.FireScript(preview.column, "OnSizeChanged", 812, 630)
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Tick()
    Check(overview.demo == one, "mouseover sample started on the wrong bar")
    Check(overview.status:IsVisible() and overview.status:GetText() == one.demoLabel, "missing Bar 1 mouseover status")
    Check(not preview.showAs:IsVisible() and not preview.zoomBar:IsVisible() and not preview.fields.barLabel:IsVisible(),
        "resizing All bars exposed single-bar controls over the overview")
    Tick()
    if overview.battle then Tick() Tick() end
    Tick()
    Check(overview.demo == two and not two.rest:IsShown(), "mouseover sample only ever showed the first bar")
    local enum = P.Suite.ActionBarEnum
    old.bar3CondCombine, old.bar3CondCombat = { config.bar3CondCombine }, { config.bar3CondCombat }
    old.bar3CondMouseover = { config.bar3CondMouseover }
    config.bar1Visibility, config.bar3Visibility = V.ALWAYS, V.CUSTOM
    config.bar3CondCombine, config.bar3CondCombat, config.bar3CondMouseover = enum.COMBINE.ALL, enum.CONDITION.YES, true
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Tick()
    Tick()
    Tick()
    Check(three.rest:IsShown(), "combat without mouseover revealed a bar requiring both")
    Tick()
    Check(overview.combatDemo == three and not three.rest:IsShown(), "combined combat and hover never revealed the bar")
    config.bar3Visibility = V.COMBAT
    bridge.MenuReducedMotion = function() return true end
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Check(not overview.motion.armed and two.rest:IsShown(), "reduced motion did not hold the resting state")
    MenuWorld.FireScript(two, "OnEnter")
    Check(two.icons:GetAlpha() == .8, "reduced motion suppressed a real hover")
    MenuWorld.FireScript(two, "OnLeave")
    bridge.MenuReducedMotion = reduced
    config.bar2UseGlobalVisibility, old.globalVisibility = true, { config.globalVisibility }
    config.globalVisibility = V.ALWAYS
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Check(not two.rest:IsShown(), "shared visibility was ignored")
    config.bar2Visibility = V.NEVER
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Check(not two:IsShown(), "global visibility revived a disabled bar")
    for key, before in pairs(old) do config[key] = before[1] end
    MenuWorld.FireScript(overview, "OnSizeChanged")
    Check(#M.historyUndo == steps, "visibility sample wrote history")
end

-- 2. cards.
local KEYS = { "look" }
for key in pairs(P.catalog[ID].look.visualKeys) do KEYS[#KEYS + 1] = key end
local function Same(values)
    for _, key in ipairs(KEYS) do
        if P.Get(ID, key) ~= values[key] then return false, key end
    end
    return true
end
local before = {}
for _, key in ipairs(KEYS) do before[key] = P.Get(ID, key) end
for index = 2, #page.cards do
    local frame = page.cards[index]
    local values = { look = frame.card.key }
    for key, value in pairs(P.catalog[ID].look.presets[frame.card.key]) do values[key] = value end
    local already, steps = Same(values), #M.historyUndo
    Click(frame)
    local same, wrong = Same(values)
    Check(same, frame.card.name .. " did not write " .. tostring(wrong))
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == P.Tr("%s, Look: %s"):format(P.Tr("All bars"), P.Tr(frame.card.name)), frame.card.name .. " is not one named undo step")
    Check(P.LookPage.Selected(page) == frame.card.key and frame.selected, frame.card.name .. " is not marked")
    Check(already or M.Undo() and Same(before), frame.card.name .. " did not undo")
end

-- 3. chips.
local chips = page.rows[2].items
local keybinds = chips[1]
Check(keybinds.item.name == "Keybinds" and chips[2].item.name == "Macro names" and chips[3].item.key == "cooldownNumbers",
    "the On every button chips are not Keybinds, Macro names, Cooldown numbers")
P.Set(ID, "bar1Keybind", false)
P.Set(ID, "bar2Keybind", true)
page:Refresh()
Check(keybinds.mixed and not keybinds.tick:IsShown(), "Keybinds is not mixed while bars differ")
local steps = #M.historyUndo
Click(keybinds)
local all = true
for index = 1, P.Suite.ActionBarCount do
    local rule = P.catalog[ID].rules["bar" .. index .. "Keybind"]
    if rule and not rule.hidden and Adapter.Available(index) and not P.Get(ID, "bar" .. index .. "Keybind") then all = false end
end
Check(all and #M.historyUndo == steps + 1, "a mixed Keybinds chip did not turn every bar on in one undo step")
local barChip
for _, frame in ipairs(page.rows[1].items) do
    if frame.item.name == "3" then barChip = frame end
end
local wasOn = not Adapter.BarOff(3)
Click(barChip)
Check(Adapter.BarOff(3) == wasOn, "the bar 3 chip did not switch bar 3")
Click(barChip)
Check(Adapter.BarOff(3) ~= wasOn, "the bar 3 chip did not switch bar 3 back")
do
    -- A shared Never hides the bars that follow it: one click brings bar 3 back, and only bar 3.
    local VIS = P.Suite.ActionBarEnum.VISIBILITY
    local old = { globalVisibility = P.Get(ID, "globalVisibility"), bar3Visibility = P.Get(ID, "bar3Visibility"),
        bar3UseGlobalVisibility = P.Get(ID, "bar3UseGlobalVisibility"), bar4UseGlobalVisibility = P.Get(ID, "bar4UseGlobalVisibility") }
    P.SetMany(ID, { globalVisibility = VIS.NEVER, bar3Visibility = VIS.ALWAYS, bar3UseGlobalVisibility = true, bar4UseGlobalVisibility = true })
    page:Refresh()
    Check(Adapter.BarOff(3) and Adapter.BarOff(4), "fixture: the shared Never does not hide bars 3 and 4")
    Click(barChip)
    Check(not Adapter.BarOff(3), "the bar 3 chip did not show a bar hidden by the shared rule")
    Check(P.Get(ID, "bar3Visibility") == VIS.ALWAYS and P.Get(ID, "globalVisibility") == VIS.NEVER and Adapter.BarOff(4),
        "the bar 3 chip changed more than bar 3")
    Check(M.Undo() and Adapter.BarOff(3) and P.Get(ID, "bar3UseGlobalVisibility") == true, "Undo did not bring the shared rule back")
    Check(Adapter.ResetQuick() and not Adapter.BarOff(3) and not Adapter.BarOff(4), "Reset switches left the shared Never active")
    Check(M.Undo() and Adapter.BarOff(3) and Adapter.BarOff(4), "the shared reset was not one undo step")
    P.SetMany(ID, old)
    page:Refresh()
end

-- 4. the wide button, the tab and a search hit.
Click(page.wide)
Check(not page.active and ui.elementPanel:IsShown() and not overview:IsShown(), "For all action bars does not show the settings")
if M.NavigateMenu then
    Check(M.GoBackPage() and page.active and overview:IsShown(), "Back skipped Action Bars Looks")
    Check(M.GoForwardPage() and not page.active and ui.inspector:IsShown(), "Forward skipped the shared settings")
    Click(ui.selector.buttons[2])
    Check(P.EditorRegistry.Scope(mod) == "bar1", "fixture did not open the first bar")
    Click(ui.selector.buttons[1])
    Check(page.active and M.GoBackPage() and P.EditorRegistry.Scope(mod) == "bar1", "Back hit intermediate All bars settings")
    Check(M.GoBackPage() and P.EditorRegistry.Scope(mod) == "all" and not page.active, "Back lost shared bar settings")
end
local tab = ui.selector and ui.selector.buttons and ui.selector.buttons[1]
if tab then
    Click(tab)
    Check(page.active and overview:IsShown(), "the All bars tab does not bring the looks back")
end
mod.adapter.Expand(ui)
Check(not page.active, "a search hit on All bars stays on the looks")
P.ActionBarsLooks.Follow()

-- 1 (end). a click on a bar opens its tab.
Click(tab)
local first
for index = 1, P.Suite.ActionBarCount do
    if not first and overview.bars[index] and overview.bars[index]:IsShown() then first = index end
end
Click(overview.bars[first])
Check(P.EditorRegistry.Scope(mod) == "bar" .. first and not page.active and not overview:IsShown(),
    "a click on a bar in the overview does not open its tab")
Check(Adapter.preview.showAs:IsVisible() and Adapter.preview.zoomBar:IsVisible(), "bar toolbars did not return after Looks")

do
    local preview = Adapter.preview
    local open, active, park = P.S.OpenEditMode, M.IsMSUFEditModeActive, M.ParkMenuForEditMode
    local selected, parked
    M.IsMSUFEditModeActive = function() return selected ~= nil end
    M.ParkMenuForEditMode = function() parked = true end
    P.S.OpenEditMode = function(id, key, strict, popup)
        assert(id == ID and strict and popup, "toolbar must open only the requested mover")
        selected = key
        return true
    end
    Click(M.dashboardToolbarEditModeButton)
    Check(selected == "bar" .. first and parked, "Move & resize did not follow the active tab")
    P.S.OpenEditMode, M.IsMSUFEditModeActive, M.ParkMenuForEditMode = open, active, park
    Check(preview.fields:BoxFor("bar" .. first .. "Size") and preview.fields:BoxFor("bar" .. first .. "X")
        and preview.fields:BoxFor("bar" .. first .. "Y"), "the initial preview lacks size and position")
    for _, key in ipairs({ "highlights", "usable" }) do
        local model, found = ui.elementPanel.model
        for _, def in ipairs(model.LIST) do
            if def.home.key == key then
                found = model.Applies(ui, def) and model.Inspect(ui, def, true)
                Check(P.EditorRegistry.Scope(mod) == "all" and not page.active, key .. " missed shared settings")
                mod.adapter.SetScope("bar" .. first)
            end
        end
        Check(found, key .. " is missing on the bar tab")
    end
end

-- A bar is laid out where its visibility shows: "Rows and size" opens with the choice of "When shown", one owner for both.
do
    mod.adapter.SetScope("bar3")
    local record = mod.registry.Setting("bar3Visibility.layout")
    Check(record and record.editor and Adapter.Editors[record.editor] ~= nil, "Rows and size does not show when the bar shows")
    local holder = F.env.CreateFrame("Frame", nil, ui.body)
    holder:SetSize(320, 60)
    local shown = { frame = holder, widgets = {}, spec = { keys = { "bar3Visibility.layout" }, record = record } }
    local height = Adapter.Editors[record.editor]({ ctx = M.cache.suite_actionbars.context, controlWidth = 300,
        sectionId = "suite_actionbars_actionBar_size", ui = ui }, shown, shown.spec)
    local list = shown.widgets[1]
    Check(height < 0 and list and list.GetValue, "Rows and size has no visibility choice")
    local before = { P.Get("actionbars", "bar3UseGlobalVisibility"), P.Get("actionbars", "bar3Visibility") }
    local steps = #M.historyUndo
    list._msuf2OnValueChanged(2)
    Check(P.Get("actionbars", "bar3UseGlobalVisibility") == false and P.Get("actionbars", "bar3Visibility") == 1
        and #M.historyUndo == steps + 1, "Always is not one step on bar 3")
    assert(P.SetMany("actionbars", { bar3UseGlobalVisibility = before[1], bar3Visibility = before[2] }))
    holder:Hide()
    mod.adapter.SetScope("bar1")
end
-- 5. arrangement tiles on bar 1.
local ctx = M.cache.suite_actionbars.context
local row = { frame = F.env.CreateFrame("Frame", nil, F.env.UIParent), widgets = {} }
local record = mod.registry.Setting("bar1Rows")
Check(record and record.editor == "arrangement", "bar 1's rows have no arrangement tiles")
Adapter.Editors.arrangement({ ctx = ctx, controlWidth = 300, sectionId = "suite_actionbars_actionBar_size", ui = ui }, row,
    { keys = { "bar1Rows" }, record = record })
local tiles = {}
for _, widget in ipairs(row.widgets) do
    if widget.rows then tiles[#tiles + 1] = widget end
end
Check(#row.widgets == 6, "a second row control appears below the tiles")
Check(#tiles == 6, "the arrangement has " .. #tiles .. " tiles")
for _, n in ipairs({ 12, 8 }) do
    P.Set(ID, "bar1Buttons", n)
    for index, want in ipairs({ { 1 }, { 2 }, { 3 }, { 4 }, { math.ceil(n / 2) }, { n } }) do
        steps = #M.historyUndo
        local same = P.Get(ID, "bar1Rows") == want[1]
        Click(tiles[index])
        Check(P.Get(ID, "bar1Rows") == want[1] and (same or #M.historyUndo == steps + 1),
            ("tile %d with %d buttons wrote %s, not %d"):format(index, n, tostring(P.Get(ID, "bar1Rows")), want[1]))
        local columns, rows = P.Suite.ActionBarGrid(n, P.Get(ID, "bar1Rows"), P.Get(ID, "bar1Vertical"))
        local shapes = { { n, 1 }, { nil, 2 }, { nil, 3 }, { nil, 4 }, { 2 }, { 1 } }
        Check((not shapes[index][1] or columns == shapes[index][1]) and (not shapes[index][2] or rows == shapes[index][2]),
            ("tile %d with %d buttons lays out %dx%d"):format(index, n, columns, rows))
    end
end
local combat = P.Combat
P.Combat = function() return true end
steps = #M.historyUndo
Click(tiles[1])
Click(page.cards[2])
Check(#M.historyUndo == steps and P.Get(ID, "bar1Rows") == 8, "a click wrote in combat")
P.Combat = combat

-- 6. review findings (collected, so one run shows each that fails).
local found = {}
local function Finding(ok, message)
    checks = checks + 1
    if not ok then found[#found + 1] = message end
end
local function TrackAlpha(cell)
    local color = cell.SetColorTexture
    function cell:SetColorTexture(r, g, b, a)
        self.sampleAlpha = a
        color(self, r, g, b, a)
    end
end
do
    -- Five buttons leave a short row. The three-button row and the short one start at the chosen corner.
    for corner = 1, 4 do
        P.SetMany(ID, { bar1Buttons = 5, bar1Rows = 2, bar1Vertical = false, bar1Start = corner })
        M.Refresh(ctx)
        local cells = tiles[2].cells
        local _, _, _, x1, y1 = cells[1]:GetPoint(1)
        local _, _, _, x2 = cells[2]:GetPoint(1)
        local _, _, _, x4, y4 = cells[4]:GetPoint(1)
        Finding(x1 == x4 and (x1 > x2) == (corner % 2 == 0) and (y1 < y4) == (corner > 2),
            "two-row tile ignores the first button corner " .. corner)
    end
    -- In a full 6 x 2 grid the outline never changes. The first two buttons must show the start and fill direction.
    local cells = tiles[2].cells
    for _, cell in ipairs(cells) do TrackAlpha(cell) end
    for _, vertical in ipairs({ false, true }) do
        for _, corner in ipairs({ 1, 4 }) do
            P.SetMany(ID, { bar1Buttons = 12, bar1Rows = 2, bar1Vertical = vertical, bar1Start = corner })
            M.Refresh(ctx)
            local _, _, _, x1, y1 = cells[1]:GetPoint(1)
            local _, _, _, x2, y2 = cells[2]:GetPoint(1)
            local _, _, _, x12, y12 = cells[12]:GetPoint(1)
            Finding(cells[1].sampleAlpha > cells[2].sampleAlpha and cells[2].sampleAlpha > cells[3].sampleAlpha
                and (x1 == x2) == vertical and (y1 ~= y2) == vertical and (x1 < x12) == (corner == 1)
                and (y1 > y12) == (corner == 1), "full tile hides its first button or fill direction")
        end
    end
    P.Set(ID, "bar1Start", 1)
end
do
    -- Under the pointer *and* in combat is the only visible state. Check the miniature, not just the large preview.
    local env = { ctx = ctx, controlWidth = 340, sectionId = "suite_actionbars_actionBar_size", ui = ui }
    local frame = F.env.CreateFrame("Frame", nil, F.env.UIParent)
    local create, cells = frame.CreateTexture, {}
    function frame:CreateTexture(...)
        local cell = create(self, ...)
        TrackAlpha(cell)
        cells[#cells + 1] = cell
        return cell
    end
    local config, enum = P.S.Config(ID), P.Suite.ActionBarEnum
    local before = {}
    for key, value in pairs({ bar1Visibility = enum.VISIBILITY.CUSTOM, bar1UseGlobalVisibility = false,
        bar1CondCombine = enum.COMBINE.ALL, bar1CondCombat = enum.CONDITION.YES, bar1CondMouseover = true,
        bar1Alpha = 100, bar1FadeAlpha = 0 }) do
        before[key] = { config[key] }
        config[key] = value
    end
    local text, hover = P.Text
    function P.Text(parent, label, ...)
        local font = text(parent, label, ...)
        if parent == frame and label == "Mouseover" then hover = font end
        return font
    end
    Adapter.Editors.shownHere(env, { frame = frame, widgets = {} }, { keys = { "bar1Visibility.layout" } })
    P.Text = text
    local last = #cells
    Check(hover and last >= 18, "missing visibility miniature")
    Finding(hover:GetText():find("CombatIcon", 1, true) and hover:GetText():find(P.Tr("Mouseover"), 1, true),
        "combined mouseover sample lacks the combat indicator or its translated label")
    Finding(cells[last].sampleAlpha > cells[last - 6].sampleAlpha and cells[last].sampleAlpha > cells[last - 12].sampleAlpha,
        "all three miniature bars are dark when combat and mouseover are both required")
    config.bar1CondMouseover = false
    M.Refresh(ctx)
    Finding(cells[last].sampleAlpha < cells[last - 6].sampleAlpha, "ordinary combat leaked into the mouseover sample")
    Finding(hover:GetText() == P.Tr("Mouseover"), "ordinary mouseover kept the combat indicator")
    for key, undo in pairs(before) do config[key] = undo[1] end
end
-- A tile whose shape the button count cannot make is off and writes nothing; one tile is marked.
P.SetMany(ID, { bar1Buttons = 9, bar1Vertical = false, bar1Rows = 3 })
M.Refresh(ctx)
local marked = 0
for _, tile in ipairs(tiles) do if tile.marked then marked = marked + 1 end end
Click(tiles[4])
Finding(not tiles[4]:IsEnabled() and P.Get(ID, "bar1Rows") == 3, "4 rows of 9 buttons (a 3x3 grid) is offered")
Finding(marked == 1, marked .. " arrangement tiles are marked")
-- Reset and Copy belong to a bar tab; Reset on All bars resets nothing.
local confirm, asked = P.Confirm, false
P.Confirm = function() asked = true end
mod.adapter.SetScope("all")
Finding(not ui.reset:IsShown() and not ui.copy:IsShown(), "Reset and Copy show on All bars")
MenuWorld.FireScript(ui.reset, "OnClick", "LeftButton")
Finding(not asked, "Reset on All bars asks to reset a bar")
P.Confirm = confirm
if ui.fitHeader then ui.fitHeader() end
mod.adapter.SetScope("bar1")
if ui.layoutButton and ui.fitHeader then
    local _, _, _, x, y = ui.layoutButton:GetPoint(1)
    local _, _, _, left, top = ui.reset:GetPoint(1)
    Check(y ~= top or x < left - ui.reset:GetWidth(), "Layout overlaps bar actions after leaving All bars")
end
Finding(ui.reset:IsShown() and ui.copy:IsShown(), "Reset and Copy stay hidden on a bar tab")
-- Direction and field are transient. Selecting another bar must not edit that bar,
-- and changing direction must retain the outgoing set.
if M.CopyDialog then
    local rules = P.catalog[ID].rules
    Check(P.StepValue(ID, rules.bar1CooldownAutoSize, true) == P.Tr("On")
        and P.StepValue(ID, rules.bar1LeftEndcapSize, 20) == "20 px"
        and P.StepValue(ID, rules.bar1HeightPercent, 75) == "75", "pixel units applied to the wrong field")
    local old, x = P.Get(ID, "bar1Size"), P.Get(ID, "bar1X")
    local nextSize = old == 41 and 42 or 41
    P.Set(ID, "bar2Size", nextSize)
    local before = #M.historyUndo
    Click(ui.copy)
    local box = assert(ui.copyPopup.GetPopup())
    Click(box.none)
    Check(not box.run._msuf2DesiredEnabled, "empty bar copy became active")
    Click(box._targetBtns[2])
    Click(box._targetBtns[3])
    Click(box.modes.single)
    Check(box.singleField == "Size" and box.picker:IsShown() and not box._checks[1]:IsShown(), "mixed field and categories")
    if M.CopyDialog.Comparison then
        Check(box.comparison:GetText():find("Bar 2  " .. nextSize .. " px -> " .. old .. " px", 1, true), "wrong bar preview")
        Click(box._targetBtns[2])
        Check(not box.comparison:GetText():find("Bar 2", 1, true), "removed bar stayed in the preview")
        Click(box._targetBtns[2])
    end
    Click(box.from)
    Click(box._targetBtns[2])
    if M.CopyDialog.Comparison then
        Check(box.comparison:GetText():find("Bar 1  " .. old .. " px -> " .. nextSize .. " px", 1, true), "wrong reverse bar preview")
    end
    Check(ui.copyPopup.source == 2 and ui.copyPopup.target == 1 and #M.historyUndo == before, "source changed the profile")
    Click(box.to)
    local picked = ui.copyPopup.target
    Check(picked[2] and picked[3], "Copy from lost outgoing targets")
    Click(box.from)
    Click(box.run)
    Check(P.Get(ID, "bar1Size") == nextSize and P.Get(ID, "bar1X") == x and #M.historyUndo == before + 1,
        "the single value did not copy from Bar 2 in one step")
    local state = M.GetHistoryState()
    Check(state.undoLabel:find("Bar 1", 1, true) and state.undoLabel:find("Button size", 1, true)
        and not state.undoLabel:find("Bar 2", 1, true), "Copy from history names the wrong target or field")
    if state.undoChange then
        Check(state.undoChange:find(old .. " px -> " .. nextSize .. " px", 1, true), "missing copy change")
    end
    M.Undo()
    Check(P.Get(ID, "bar1Size") == old, "Copy from undo failed")
    if state.undoChange then Check(M.GetHistoryState().redoChange == state.undoChange, "redo lost the copy label") end
    M.Undo()
end
if M.CopyDialog then
    local config = P.S.Config(ID)
    local old = { config.bar1Size, config.bar2Size, config.bar3Size, config.bar4Size }
    for _, size in ipairs({ 40, 38 }) do
        config = P.S.Config(ID) -- Undo restored the Suite config table
        config.bar1Size, config.bar2Size, config.bar3Size, config.bar4Size = 42, 42, 40, size
        M.SyncExternalHistoryState()
        Click(ui.copy)
        local box = ui.copyPopup.GetPopup()
        Click(box.none)
        Click(box.modes.single)
        for i = 2, 4 do Click(box._targetBtns[i]) end
        Click(box.run)
        local state = M.GetHistoryState()
        Check(state.undoLabel:find("Bar 3, Bar 4", 1, true) == 1 and not state.undoLabel:find("Bar 2", 1, true),
            "unchanged destination or unsorted bars in history: " .. state.undoLabel)
        if state.undoChange and size == 40 then
            Check(state.undoChange:find("40 px -> 42 px", 1, true), "uniform copy lost the common change")
        elseif state.undoChange then
            Check(state.undoDetails:find("Bar 3 · 42 px -> 40 px", 1, true)
                and state.undoDetails:find("Bar 4 · 42 px -> 38 px", 1, true), "mixed Undo detail")
        end
        Check(M.Undo() and P.Get(ID, "bar3Size") == 40 and P.Get(ID, "bar4Size") == size, "multi-bar Undo")
        if state.undoChange and size ~= 40 then
            local redo = M.GetHistoryState().redoDetails
            Check(redo:find("Bar 3 · 40 px -> 42 px", 1, true) and redo:find("Bar 4 · 38 px -> 42 px", 1, true), "mixed Redo detail")
        end
        Check(M.Redo() and P.Get(ID, "bar3Size") == 42 and P.Get(ID, "bar4Size") == 42 and M.Undo(), "multi-bar Redo")
    end
    config = P.S.Config(ID)
    config.bar1Size, config.bar2Size, config.bar3Size, config.bar4Size = unpack(old, 1, 4)
    M.SyncExternalHistoryState()
end
-- Switching direction or selecting a bar without macro names must never
-- change the chosen field to the first one (button size).
if M.CopyDialog then
    local config = P.S.Config(ID)
    local old = { config.bar1MacroSize, config.bar2MacroSize, config.bar11Size }
    config.bar1MacroSize, config.bar2MacroSize, config.bar11Size = 15, 12, 25
    local size, before = P.Get(ID, "bar1Size"), #M.historyUndo
    M.SyncExternalHistoryState()
    Click(ui.copy)
    local box = ui.copyPopup.GetPopup()
    Click(box.none)
    Click(box._targetBtns[11])
    Click(box.modes.single)
    box.picker._msuf2OnValueChanged("MacroSize")
    Check(not box._targetBtns[11]:IsEnabled() and not ui.copyPopup.ready, "Stance accepted a macro name size")
    Click(box._targetBtns[2])
    Check(box.run:GetText() == "Copy to Bar 2", "incompatible destination was counted")
    Click(box.run)
    Check(P.Get(ID, "bar2MacroSize") == 15 and P.Get(ID, "bar11Size") == 25 and M.Undo(), "mixed destinations")
    Click(ui.copy)
    Click(box.from)
    Click(box._targetBtns[11])
    Click(box.modes.single)
    Check(box.singleField == "MacroSize" and not ui.copyPopup.ready, "source change silently chose Size")
    Click(box.run)
    Check(P.Get(ID, "bar1Size") == size and #M.historyUndo == before, "invalid source changed the bar")
    Click(box._targetBtns[2])
    Click(box.run)
    Check(P.Get(ID, "bar1MacroSize") == 12 and P.Get(ID, "bar1Size") == size and M.Undo(), "macro size reverse copy")
    local confirm, hide, accept = P.S.Confirm, P.S.HideQuestion
    P.S.Confirm = function(_, question) accept = question.callback end
    P.S.HideQuestion = function() end
    Click(ui.copy)
    Click(box.all)
    Click(box.modes.single)
    box.picker._msuf2OnValueChanged("Size")
    Click(box.run)
    Check(accept and #M.historyUndo == before, "All bypassed the question")
    mod.adapter.SetScope("bar3")
    mod.adapter.SetScope("bar1")
    accept()
    P.S.Confirm, P.S.HideQuestion = confirm, hide
    Check(not box:IsShown() and #M.historyUndo == before, "delayed All overwrote bars after a tab change")
    config = P.S.Config(ID)
    config.bar1MacroSize, config.bar2MacroSize, config.bar11Size = unpack(old, 1, 3)
    M.SyncExternalHistoryState()
end
-- The exact fields of the whole bar come back on the next bar tab after All bars.
Click(tab)
mod.adapter.SetScope("bar1")
Adapter.SelectInPreview("actionBar", "bar1X")
local fields = Adapter.preview.fields
local view = Adapter.preview
Check(view.showAs and view.showAs.views.pressed, "missing action button samples")
local function SizeColumn(width)
    ui.columns.preview = width
    view.column:SetSize(width, 630)
    MenuWorld.FireScript(view.column, "OnSizeChanged", width, 630)
end
SizeColumn(812)
Adapter.SelectInPreview("actionBar", "bar1X")
local wideHeight = view.fieldsHeight
local wide = fields.resetBar:IsShown() and fields:GetWidth() == 796 and fields.barLabel:IsShown()
SizeColumn(464)
local narrow = fields:GetWidth() == 448 and fields.resetBar:IsShown() and fields.barLabel:IsShown()
    and view.fieldsHeight > wideHeight and select(5, view.showAs:GetPoint()) == view.fieldsHeight + 16
SizeColumn(812)
Finding(wide and narrow and fields.resetBar:IsShown() and view.fieldsHeight == wideHeight,
    "resizing the column left the whole bar fields or Reset outside the preview")
-- A missing sample explains its prerequisite, then reveals that row without enabling it.
do
    local config, enum = P.S.Config(ID), P.Suite.ActionBarEnum
    local note = assert(view.sampleNote)
    local cases = {
        { "range", "rangeColoring", false, "usable" },
        { "alert", "procGlow", enum.PROC_GLOW.NONE, "procGlow" },
        { "pressed", "pushedStyle", enum.HIGHLIGHT.NONE, "highlights" },
        { "range", "bar1Keybind", false, "keybind", rangeColoring = true, rangeIndicator = 2 },
        { "cooldown", "swipeAlpha", 0, "cooldowns", cooldownNumbers = false },
        { "normal", "bar1Visibility", enum.VISIBILITY.NEVER, "actionBar" },
    }
    for _, case in ipairs(cases) do
        mod.adapter.SetScope("bar1")
        local key, old, steps = case[2], {}, #M.historyUndo
        for field, value in pairs(case) do
            if type(field) == "string" then old[field], config[field] = config[field], value end
        end
        old[key], config[key] = config[key], case[3]
        M.SyncExternalHistoryState()
        Click(view.showAs.views[case[1]])
        Check(note:IsVisible() and note.key == key and note.label:GetText() ~= "", "no explanation for " .. key)
        local before, inCombat = ui.inspectedKey, P.Combat
        P.Combat = function() return true end
        Click(note.button)
        P.Combat = inCombat
        Check(ui.inspectedKey == before and not Adapter.AllBars(), "combat opened " .. key)
        Click(note.button)
        local scope, part = mod.nav.Current()
        Check(part == case[4] and not page.active, "wrong destination for " .. key .. ": " .. tostring(part))
        Check(scope == (key:match("^bar1") and "bar1" or "all"), "wrong scope for " .. key)
        Check(config[key] == case[3] and #M.historyUndo == steps, "opening " .. key .. " edited settings")
        for field, value in pairs(old) do config[field] = value end
        view.Paint()
        Check(not note:IsShown(), "restoring the setting kept the hint for " .. key)
        view.showAs:ChooseView("default")
    end
    M.SyncExternalHistoryState()
    mod.adapter.SetScope("bar1")
    Adapter.SelectInPreview("actionBar", "bar1X")
end
-- Two pages of the same part must not collapse into one when visiting another bar.
do
    local steps = #M.historyUndo
    assert(mod.nav.Reveal("bar1Visibility"))
    local shown = assert(ui.inspector.home)
    Check(shown.key == "shown", "visibility reveal opened the wrong home")
    mod.adapter.SetScope("bar2")
    assert(mod.nav.SelectPart("macro"))
    mod.adapter.SetScope("bar1")
    Check(ui.inspector.home == shown and ui.inspectedKey == "actionBar", "lost Bar 1 visibility")
    mod.adapter.SetScope("bar2")
    Check(ui.inspectedKey == "macro" and view.selectedHandle == "name", "Bar 2 lost its macro name")
    mod.adapter.SetScope("bar1")
    assert(mod.nav.SelectPart("actionBar"))
    Check(#M.historyUndo == steps, "bar navigation wrote an undo step")
end
local initial = view.showAs.spec.view()
local sampleSteps = #M.historyUndo
for _, id in ipairs({ "normal", "cooldown", "range", "alert", "pressed" }) do
    Click(view.showAs.views[id])
    Check(view.sampleState == id and #M.historyUndo == sampleSteps, "preview wrote settings or missed " .. id)
end
local restored = view.showAs:ChooseView("default")
Finding(initial == "default" and restored and not view.sampleState and view.showAs.views.default.toolbarLit
    and P.ActionBarPreview.RechargeSample(view) and (P.Suite.Client.isForever or view.assist and view.assist:IsShown())
    and #M.historyUndo == sampleSteps,
    "the initial samples cannot be restored after choosing a button state")
Check(fields.visibleFields[1].id == "bar1Size" and fields.visibleFields[3].id == "bar1Y", "whole bar needs Size, X, Y")
Check(fields.barLabel and fields.resetBar, "whole bar needs a label and reset")
-- X and Y count from the bar's screen anchor: the reset puts all three back, in one undo step.
do
    local config, rules = P.S.Config(ID), P.catalog[ID].rules
    local place = { bar1Point = 5, bar1X = 0, bar1Y = -480 }
    local old = { bar1Point = config.bar1Point, bar1X = config.bar1X, bar1Y = config.bar1Y }
    Check(rules.bar1Point.default ~= place.bar1Point and P.SetMany(ID, place), "fixture: bar 1 did not leave its default place")
    local count = #M.historyUndo
    Click(fields.resetBar)
    for key in pairs(place) do
        Check(P.Get(ID, key) == rules[key].default, "Reset size and position left " .. key .. " at " .. tostring(P.Get(ID, key)))
    end
    Check(#M.historyUndo == count + 1 and M.Undo(), "Reset size and position is not one undo step")
    for key, value in pairs(place) do Check(P.Get(ID, key) == value, "Undo did not bring back " .. key) end
    Check(P.SetMany(ID, old), "fixture: bar 1 did not return")
end
Check(fields:IsShown(), "the whole bar's exact fields do not show on Bar 1")
Click(tab)
Check(P.Suite.Menu.FocusActionBar(2) and Adapter.Bar() == 2 and fields:BoxFor("bar2Size")
    and not fields:BoxFor("bar1Size") and fields.barLabel:GetText() == P.ActionBarsScopeLabel("bar2"),
    "Edit Mode did not open the selected bar's size and position")
Finding(fields:IsShown(), "the exact fields are gone on Bar 2 after All bars")
Click(tab)
Click(page.wide)
assert(mod.nav.SelectPart("flyouts"))
local flyoutWidth = fields:GetWidth()
Click(tab)
ui.body:SetWidth(980)
ui:Layout()
MenuWorld.FireScript(view.column, "OnSizeChanged")
Click(page.wide)
Finding(fields:IsShown() and fields:BoxFor("flyoutButtonScale") and fields:GetWidth() < flyoutWidth
    and fields:GetWidth() == view.column:GetWidth() - 16, "the shared flyout size field kept the old width after resizing All bars")
ui.body:SetWidth(1240)
ui:Layout()
mod.adapter.SetScope("bar2")
do
    local config, enum = P.S.Config(ID), P.Suite.ActionBarEnum
    local pushed, proc = config.pushedStyle, config.procGlow
    config.pushedStyle, config.procGlow = enum.HIGHLIGHT.BORDER, enum.PROC_GLOW.BLIZZARD
    F.env.GetNumShapeshiftForms = function() return 1 end
    F.env.GetShapeshiftFormInfo = function() return 132355 end
    F.env.GetPetActionInfo = function() return "Bite", 132355 end
    F.env.GetShapeshiftFormCooldown = function() return 0, 0, 0 end
    F.env.GetPetActionCooldown = F.env.GetShapeshiftFormCooldown
    for _, bar in ipairs({ enum.BAR.STANCE, enum.BAR.PET }) do
        mod.adapter.SetScope("bar1")
        assert(view.showAs:ChooseView("alert"))
        mod.adapter.SetScope("bar" .. bar)
        local tile = view.displayed[1]
        local gated = not tile.glow and not view.sampleState and not view.showAs:ChooseView("alert")
            and not view.showAs:ChooseView("range")
        assert(view.showAs:ChooseView("pressed"))
        Finding(gated and tile.press and tile.press:IsShown() and not (tile.pressEdges and tile.pressEdges[1]:IsShown()),
            "bar " .. bar .. " offers action-only states or draws a pressed border")
    end
    mod.adapter.SetScope("bar2")
    Finding(view.showAs.views.range.toolbarShown and view.showAs.views.alert.toolbarShown
        and view.displayed[1].pressEdges[1]:IsShown(), "an action bar lost its samples or pressed border")
    config.pushedStyle, config.procGlow = pushed, proc
    view.showAs:ChooseView("default")
end
-- Flyouts opens its sample. A bar that holds no flyouts drops the part and the sample, also for the bar after it;
-- a bar left on Flyouts opens it again.
do
    local bars = P.Suite.ActionBarEnum.BAR
    for _, bar in ipairs({ bars.STANCE, bars.PET }) do
        ui.barPlaces = nil
        mod.adapter.SetScope("all")
        assert(mod.nav.SelectPart("flyouts") and view.flyout:IsShown(), "Flyouts drew no open sample")
        mod.adapter.SetScope("bar" .. bar)
        mod.adapter.SetScope("bar1")
        local _, part = mod.nav.Current()
        Finding(part == "actionBar" and not view.flyout:IsShown(), "an open flyout stayed drawn on Bar 1 after bar " .. bar)
    end
    assert(mod.nav.SelectPart("flyouts"))
    mod.adapter.SetScope("bar" .. bars.STANCE)
    mod.adapter.SetScope("bar1")
    Finding(ui.inspectedKey == "flyouts" and view.flyout:IsShown(), "Bar 1 lost the Flyouts part it was left on")
    ui.barPlaces = nil
    mod.adapter.SetScope("bar2")
end
-- Bar 10's own actions show their icons.
local virtualIcon = P.S.ActionBarPreviewVirtualIcon
P.S.ActionBarPreviewVirtualIcon = function(ordinal) return "icon" .. ordinal, true end
local icon, filled = P.ActionBarPreview.Icon(10, 2)
Finding(filled and icon == "icon2", "Bar 10 shows no icons in the pictures")
P.S.ActionBarPreviewVirtualIcon = virtualIcon
-- Square buttons at half height are drawn half as high in the overview.
P.SetMany(ID, { buttonShape = P.Suite.ActionBarEnum.BUTTON_SHAPE.SQUARE, bar1RoundButtons = false, bar1HeightPercent = 50 })
Click(tab)
MenuWorld.FireScript(overview, "OnSizeChanged")
local edge = overview.bars[1] and overview.bars[1].cells[1] and overview.bars[1].cells[1].edge
Finding(edge and math.abs(edge:GetHeight() - edge:GetWidth() / 2) < 0.6, "the overview ignores the button height percent")
do
    local c, old = P.S.Config(ID), {}
    for key, value in pairs({ bar1Buttons = 2, bar1Rows = 2, bar1Size = 20, bar1Spacing = -10, bar1Start = 1, bar1ShowEmpty = true }) do
        old[key] = { c[key] }
        c[key] = value
    end
    MenuWorld.FireScript(overview, "OnSizeChanged")
    local bar = overview.bars[1]
    local _, _, _, _, secondY = bar.cells[2].edge:GetPoint()
    Finding(secondY < 0 and math.abs(bar:GetHeight() - bar.cells[2].edge:GetHeight() + secondY) < .001,
        "the overview collapsed overlapping rows or clipped the last button")
    local function CheckViewport()
        local env, fire, host = F.env, MenuWorld.FireScript, overview.kit.host
        local parent, timers = env.UIParent, F.world.widgets.timers
        local original, scale, config = rawget(env, "PixelUtil"), parent:GetScale(), P.PreviewConfig
        local preview, unit = P.ActionBarPreview, P.ActionBarPreview.PixelUnit
        local physicalHeight, reads, paints = 1080, 0, 0
        -- The world's unknown API proxy drops field writes. Supply a real pixel source for this display.
        env.PixelUtil = setmetatable({ GetPixelToUIUnitFactor = function()
            if physicalHeight then return 768 / physicalHeight end
        end }, { __index = env.PixelUtil })
        preview.PixelUnit = function()
            reads = reads + 1
            return unit()
        end
        parent:SetScale(768 / 1080)
        P.PreviewConfig = function(id, frame, ...)
            if frame == overview then paints = paints + 1 end
            return config(id, frame, ...)
        end
        local function Display(height, step, expectedPaints, expectedReads, burst)
            physicalHeight, paints, reads = height, 0, 0
            fire(overview, "OnEvent", "DISPLAY_SIZE_CHANGED")
            if burst then fire(overview, "OnEvent", "UI_SCALE_CHANGED") end
            local pos
            for i, entry in ipairs(timers) do
                if entry.callback == host.flush then
                    Check(not pos and entry.delay == 0, "duplicate overview callback")
                    pos = i
                end
            end
            assert(pos, "missing overview callback")
            table.remove(timers, pos).callback()
            local y = select(5, bar.cells[2].edge:GetPoint())
            Check(math.abs(y / overview.zoom.current + step) < .001 and math.abs(bar:GetHeight() / overview.zoom.current - 10 - step) < .001,
                "same logical viewport kept old action bar row pitch")
            Check(paints == expectedPaints and reads == expectedReads, "unexpected overview paints or pixel reads")
        end
        fire(overview, "OnShow")
        Display(2160, .5, 1, 1)
        Display(2160, .5, 0, 1, true)
        Display(nil, 1, 1, 1, true)
        Display(nil, 1, 0, 1)
        Display(2160, .5, 1, 1)
        c.bar1Spacing, c.bar2Spacing, reads = -4, -4, 0
        fire(overview, "OnSizeChanged")
        Check(overview.bars[2]:IsShown() and reads == 1, "overlapping bars must share one pixel sample")
        c.bar1Spacing, c.bar2Spacing, reads = 2, 2, 0
        fire(overview, "OnSizeChanged")
        Check(reads == 0, "unaffected bars queried the pixel grid")
        Display(1080, 12, 0, 0)
        env.PixelUtil, P.PreviewConfig, preview.PixelUnit = original, config, unit
        parent:SetScale(scale)
    end
    for key, value in pairs({ bar2Buttons = 2, bar2Rows = 2, bar2Size = 20, bar2RoundButtons = false, bar2HeightPercent = 50,
        bar2Spacing = -10, bar2Visibility = P.Suite.ActionBarEnum.VISIBILITY.ALWAYS, bar2UseGlobalVisibility = false }) do
        old[key] = { c[key] }
        c[key] = value
    end
    for i = 3, 10 do
        local key = "bar" .. i .. "Spacing"
        old[key] = { c[key] }
        c[key] = 2
    end
    CheckViewport()
    for key, value in pairs(old) do c[key] = value[1] end
end
-- The Stance bar is as wide as the class's forms until it shows empty buttons, as on the screen.
do
    local config, bar = P.S.Config(ID), P.Suite.ActionBarEnum.BAR.STANCE
    local forms, old = F.env.GetNumShapeshiftForms, {}
    for key, value in pairs({ bar11Buttons = 10, bar11Rows = 1, bar11Size = 30, bar11Spacing = 2, bar11ShowEmpty = false,
        bar11Vertical = false, bar11Visibility = P.Suite.ActionBarEnum.VISIBILITY.ALWAYS, bar11UseGlobalVisibility = false }) do
        old[key] = { config[key] }
        config[key] = value
    end
    local function Width(count, empty)
        F.env.GetNumShapeshiftForms = function() return count end
        config.bar11ShowEmpty = empty
        MenuWorld.FireScript(overview, "OnSizeChanged")
        local box = overview.bars[bar].screenBox
        return math.floor(box.w / overview.zoom.current + .5), box
    end
    local w, box = Width(3, false)
    Finding(w == 94 and math.abs(box.left + box.w / 2 - overview.screen:GetWidth() / 2 - box.x) < .001,
        "three stances are drawn " .. w .. " wide, not 94 around the bar's place")
    Finding(Width(10, false) == 318 and Width(12, false) == 318, "the Stance bar grew past its Buttons setting")
    Finding(Width(0, false) == 30, "a class without forms draws a wide Stance bar")
    Finding(Width(3, true) == 318, "shown empty stance buttons are missing from the bar's width")
    for key, value in pairs(old) do config[key] = value[1] end
    F.env.GetNumShapeshiftForms = forms
end
-- A saved place off this screen's edge (a fresh profile on a small screen) still draws the bar inside the picture.
P.SetMany(ID, { bar1Point = 5, bar1Y = -700, bar2Point = 8, bar2X = 1220 })
MenuWorld.FireScript(overview, "OnSizeChanged")
local screen = overview.screen
-- Bar tags and wide bars stay in the preview box (orders 5 and 6 put the settings beside it).
Finding(overview:DoesClipChildren(), "the overview does not clip its bars to the preview box")
for _, index in ipairs({ 1, 2 }) do
    local bar = overview.bars[index]
    local _, _, _, left, top = bar:GetPoint()
    Finding(bar:IsShown() and left >= 0 and -top >= 0 and left + bar:GetWidth() <= screen:GetWidth() + 0.5
        and -top + bar:GetHeight() <= screen:GetHeight() + 0.5, "the overview draws bar " .. index .. " outside its box")
end
P.SetMany(ID, { bar2Point = 5, bar2X = 0, bar2Y = -660 })
MenuWorld.FireScript(overview, "OnSizeChanged")
local _, _, _, _, y1 = overview.bars[1]:GetPoint()
local _, _, _, _, y2 = overview.bars[2]:GetPoint()
Finding(y2 >= y1 + overview.bars[2]:GetHeight(), "offscreen bars overlap")
-- Fit frames the bars, not the whole screen: two small bars side by side at the bottom (a preset's 2x2 block) draw
-- larger than a whole-screen fit, and the right bar's tag takes its free right side instead of covering the left bar.
do
    local others = {}
    for index = 3, P.Suite.ActionBarCount do
        if Adapter.Available(index) and not Adapter.BarOff(index) then
            others[#others + 1] = index
            Adapter.SetBarOn(index, false)
        end
    end
    P.SetMany(ID, { bar1Point = 8, bar1X = -138, bar1Y = 25, bar1Size = 22, bar2Point = 8, bar2X = 138, bar2Y = 25, bar2Size = 22 })
    MenuWorld.FireScript(overview, "OnSizeChanged")
    local screenFit = (overview:GetWidth() - 32) / F.env.UIParent:GetWidth()
    Finding(overview.zoom.current > 1.5 * screenFit, "the overview's Fit shows the whole screen, not the bars")
    local point, _, relative = overview.bars[2].tag:GetPoint()
    Finding(point == "LEFT" and relative == "RIGHT", "bar 2's name tag covers bar 1")
    for _, index in ipairs(others) do Adapter.SetBarOn(index, true) end
end
Finding(page.spec.stone, "missing card background")
Finding(not Adapter.preview.showAs:IsVisible(), "the bar sample chooser leaked onto Looks")
local pic = page.cards[2].picture
pic:SetSize(250, 118)
local icon = P.ActionBarPreview.Icon
P.ActionBarPreview.Icon = function() end
page.spec.paint(page.cards[2].card, pic, page.spec.values(page.cards[2].card.key))
local focus = pic.cells[3]
Finding(focus.highlight and focus.highlight:IsShown(), "Dark needs its soft highlight")
page.spec.paint(page.cards[3].card, pic, page.spec.values(page.cards[3].card.key))
Finding(focus.highlight and not focus.highlight:IsShown() and focus.icon:GetWidth() < pic.cells[2].icon:GetWidth(),
    "Blue needs a highlighted border instead of Dark's fill")
do
    local current = page.cards[1]
    local picture = current.picture
    picture:SetSize(250, 118)
    local values = { interactionClassColor = true, interactionColor = "ff0000", borderClassColor = false,
        highlightStyle = P.Suite.ActionBarEnum.HIGHLIGHT.FILL }
    local _, class = F.env.UnitClass("player")
    local palette = F.env.CUSTOM_CLASS_COLORS
    F.env.CUSTOM_CLASS_COLORS = { [class] = { r = 0, g = 1, b = 0 } }
    page.spec.paint(current.card, picture, values)
    local glow = picture.cells[3].highlight
    local color, set = nil, glow.SetColorTexture
    glow.SetColorTexture = function(_, r, g, b) color = { r, g, b } end
    page.spec.paint(current.card, picture, values)
    glow.SetColorTexture, F.env.CUSTOM_CLASS_COLORS = set, palette
    Finding(color[1] == 0 and color[2] == 1 and color[3] == 0, "Current look ignored class-colored highlights")
end
P.ActionBarPreview.Icon = icon
Finding(pic.cells[1].icon.texture == 132355 and pic.cells[11].icon.texture == 134951, "empty bars hide look samples")
-- A bar tab's rows show a setting's value, not a count of switches.
mod.adapter.SetScope("bar1")
P.ElementList.BuildRest(ui.elementPanel)
for _, row in ipairs(ui.elementPanel.order) do
    local text = ui.elementPanel.model.PresenceLabel(ui, row.def)
    if row.def.home.key == "rows" or row.def.home.key == "sideArt" then
        Finding(text == "", row.def.label .. " has a stray value")
    end
    Finding(row.def.home.key == "sideArt" or not tostring(text):find(" on$"), row.def.label .. " shows " .. tostring(text))
end
-- A refined query keeps the original offset. Shared rows round-trip to that same local list.
do
    local panel, list = ui.elementPanel, P.ElementList
    local height = panel.clip:GetHeight()
    panel.clip:SetHeight(130)
    list.Layout(panel)
    list.Scroll(panel, 64)
    local box = panel.find.box
    local function Type(text)
        box:SetText(text)
        F.MenuWorld.FireScript(box, "OnTextChanged", true)
    end
    for _, action in ipairs({ "clear", "escape" }) do
        Type("ro")
        Type("rows")
        Check(panel.find.clear:IsShown(), "search has no clear button")
        if action == "clear" then Click(panel.find.clear) else F.MenuWorld.FireScript(box, "OnEscapePressed") end
        F.MenuWorld.FireScript(box, "OnTextChanged", false)
        Check(not panel.query and not panel.find.clear:IsShown() and panel.offset == 64, action .. " lost list position")
    end
    local byHome = {}
    for _, row in ipairs(panel.order) do byHome[row.def.home.key] = row end
    Check(byHome.highlights.shared and byHome.sideArt.label == "Bar decorations", "missing shared link or bar decorations")
    Click(byHome.highlights)
    Check(P.EditorRegistry.Scope(mod) == "all" and panel.sharedBack:IsShown(), "no return from shared highlights")
    Click(panel.sharedBack)
    Check(P.EditorRegistry.Scope(mod) == "bar1" and not panel.sharedBack:IsShown() and panel.offset == 64, "return lost bar")
    -- The arrow keys pass a shared row, a link to another tab, and stay on this bar.
    Click(byHome.sideArt)
    for _, step in ipairs({ { "DOWN", "cooldowns" }, { "UP", "sideArt" } }) do
        F.MenuWorld.FireScript(panel.keys, "OnArrowPressed", step[1])
        local def = panel.model.Current(ui)
        Check(P.EditorRegistry.Scope(mod) == "bar1" and def and def.home.key == step[2],
            step[1] .. " went to " .. tostring(P.EditorRegistry.Scope(mod)) .. " " .. tostring(def and def.home.key))
    end
    list.Scroll(panel, 64)
    panel.clip:SetHeight(height)
    local key = "bar1Visibility"
    local saved, baseline = P.Get("actionbars", key), mod.rows.LookValue(key)
    local other = baseline == 1 and 2 or 1
    P.Set("actionbars", key, other)
    list.Layout(panel)
    local row = byHome.shown
    local help = row.changedKeys and panel.model.ChangeHelp(row.changedKeys)
    Check(row.hasDot and help and help:find(mod.rows.Format(key, baseline) .. " -> " .. mod.rows.Format(key, other), 1, true),
        "visibility change lost its marker or comparison")
    P.Set("actionbars", key, baseline)
    list.Layout(panel)
    for _, changed in ipairs(row.changedKeys or {}) do Check(changed ~= key, "reset visibility still marked") end
    P.Set("actionbars", key, saved)
    list.Layout(panel)
end
-- Maximize builds a second copy of the page, Restore shows the first again: a tab picked in the maximized copy is
-- the tab of the restored one too, so its looks give way to its settings (else a search there shows no inspector).
Click(tab)
local first, firstPreview = ui, Adapter.preview
local function Reopen(state)
    M.frame._msuf2WindowState = state
    Check(M.SelectPage("home") and M.SelectPage("suite_actionbars"), "could not reopen the page " .. state)
end
local function ShowCopy(preview)
    -- The client shows the preview column before its editor body.
    MenuWorld.FireScript(preview.column, "OnShow")
    MenuWorld.FireScript(preview.shell.body, "OnShow")
end
Check(page.active, "fixture: the Looks tab is not shown before Maximize")
mod.adapter.SetScope("bar1")
Reopen("maximized")
Check(mod.nav.ui ~= first and Adapter.preview ~= firstPreview, "fixture: Maximize did not build its own copy of the page")
local second = Adapter.preview
ShowCopy(second)
Finding(second.fields:BoxFor("bar1Size"), "Maximize lost the bar size field")
mod.adapter.SetScope("bar3")
Reopen("normal")
ShowCopy(firstPreview)
local reset = P.HM.GetControlLabel(first.reset) or first.reset
Finding(reset:GetText() == P.Tr("Reset %s"):format(P.ActionBarsScopeLabel("bar3")), "Restore left a stale Reset caption")
Click(tab)
Check(page.active, "the Looks tab did not reopen")
Reopen("maximized")
ShowCopy(second)
mod.adapter.SetScope("bar1")
Reopen("normal")
ShowCopy(firstPreview)
Finding(Adapter.preview == firstPreview and not page.active and first.elementPanel:IsShown() and first.inspector:IsShown(),
    "after Restore the first copy keeps its Looks on Bar 1")
-- The outer home switch owns the history scope and label, even when its setter also records history.
local panel, keybind = ui.elementPanel
for _, def in ipairs(panel.model.LIST) do
    if def.key == "keybind" then keybind = def break end
end
for _, bar in ipairs({ "bar1", "bar2" }) do
    mod.adapter.SetScope(bar)
    assert(keybind and M.SyncExternalHistoryState())
    local steps, run = #M.historyUndo, M.RunWithHistory
    M.RunWithHistory = function(label, source, write, scope)
        M.RunWithHistory = run
        Finding(scope == "provider:MSUF_Suite", "Keybind captured the whole profile")
        return run(label, source, write, scope)
    end
    assert(P.ElementList.TogglePresence(panel, keybind) and M.RunWithHistory == run and #M.historyUndo == steps + 1)
    local label = M.historyUndo[#M.historyUndo].label
    Finding(label:find(P.Tr(mod.search.KindLabel(bar)) .. ", " .. P.Tr(keybind.label), 1, true),
        bar .. " missing from " .. label)
end
Check(#found == 0, table.concat(found, "\n"))
print(("PASS action bars looks %s %d checks"):format(arg[2] or "Mainline", checks))
