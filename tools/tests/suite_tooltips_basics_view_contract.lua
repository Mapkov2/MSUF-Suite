-- Real-host Tooltips page on the shared editor (pattern v2, Menu/EditorShell.lua): Parts |
-- Preview | Inspector, the tooltip kinds as the top bar's scopes and Copy Items to… next to the
-- page search. The list, fold, filter, live state, chips, geometry rows, reveal and both searches
-- are suite_editor_shell_contract.lua's (run for tooltipAppearance); this contract keeps what is
-- the Tooltips page's own: the true preview, the kind <-> sample link, the preview selection <->
-- inspected part link, the part switches of card and module settings, Copy Items to… (only
-- what the profile stores per kind, one undo step), the copy popup's widths, the lines the game
-- adds while they are on, a drag that repaints the editor once, when it ends, the shared resize
-- grips (bars, whole tooltip scale), Move earlier / later on a selected line, the true-preview
-- gaps (border color, hide rules, ID extras, cursor, hover outline, Edit Mode link), the colors on
-- the ::: only, and a click on every element that selects its part.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true })
local env, M, world = mw.env, mw.M, mw.world
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
world.widgets.Methods.IsForbidden = function() return false end
world.widgets.Methods.GetUnboundedStringWidth = function(self) return #(self:GetText() or "") * 7 end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function() return true, true end,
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
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
-- The parts | inspector engine of a page without homes: the Tooltips homes (TooltipsHomesData.lua) are checked by
-- suite_tooltips_looks_contract.lua on the real page, so this keeps the part-level checks with the homes turned off.
P.EditorShell.Module("tooltipAppearance").spec.homes = nil
Load("MSUF_Suite_Modules", {})
Load("MSUF_Suite_Tooltips", {})
local details = Suite.Suite.Config("tooltipDetails")
local layout = Suite.Suite.Config("tooltipAppearance")
local retail = Suite.Client.modernEquipment == true

local mod = assert(P.EditorRegistry.Modules().tooltipAppearance, "the Tooltips editor is not registered")
local Registry, Rows, Nav, adapter = mod.registry, mod.rows, mod.nav, mod.adapter

-- The page is built, and the role of the Copy button is noted.
local roles = {}
local RoleButton = assert(P.W.RoleButton, "the host has no role buttons")
P.W.RoleButton = function(parent, label, role, ...)
    local button = RoleButton(parent, label, role, ...)
    roles[button] = role
    return button
end
details.enabled = true
assert(M.SelectPage("suite_tooltips"))
mw:RunTimers(1000)
P.W.RoleButton = RoleButton
local Page = P.TooltipsPage
local ui = assert(Page.ui, "the Tooltips page is not the editor shell")
assert(Nav.ui == ui, "the editor navigation is not on the Tooltips page")
local preview = assert(Page.preview, "the Tooltips page has no preview")
local Preview, Copy, Kinds = P.TooltipPreview, P.TooltipKinds, P.TooltipKinds
ui.body:SetSize(1500, 700)
ui:Layout()
assert(P.TooltipsKeys.Card().Preset() == "compact" and P.LookPage.Selected(Page.looks.page) == "default",
    "the inherited Default look is not marked on open")
local function Refresh()
    P.Refresh()
    mw:RunTimers(1000)
end
local function Kind(id)
    adapter.SetScope(id)
    mw:RunTimers(1000)
end
local function Current()
    local _, part = Nav.Current()
    return part
end
local function RowShown(key)
    for _, setting in pairs(preview.rowSettings) do
        if setting == key then return true end
    end
    return false
end

-- 1. The shell: Parts | Preview | Inspector, no accordion page, the copy button is the green page action.
assert(ui.elementPanel and ui.inspector and ui.preview and ui.preview.frame == preview.ui.header,
    "the page is not Parts | Preview | Inspector")
assert(ui.columns and ui.columns.preview > 0, "the preview column has no room")
assert((M.cache.suite_tooltips or {}).suiteWorkspace == nil and P.TooltipBasics == nil and P.TooltipElements == nil and P.TooltipInspector == nil,
    "the old accordion page or its element list and inspector are still loaded")
assert(Copy.button and roles[Copy.button] == "success", "the copy button is not the green page action")
assert(ui.searchBar == nil and ui.elementPanel.find and ui.elementPanel.find.box, "the parts list has no search field")
-- True preview (pattern v2): no caption, no layer rail, no preview-only flags, no label buttons on the canvas.
assert(preview.toolbar and preview.sampleSelector == nil and preview.stateSelector == nil
    and preview.chips and #preview.chips == #P.TooltipPreview.UnitChoices
    and preview.caption == nil and preview.layers == nil,
    "the preview still has a caption, a layer rail or preview-only layer flags")
assert(preview.anchorButton == nil and preview.scaleButton and preview.scaleButton.grip == nil
    and not preview.scaleButton:IsMouseEnabled(),
    "the canvas still has the Tooltip anchor / Scale caption buttons, or the scale's box takes the parts' clicks")
assert(preview.handles.healthSize == nil and preview.handles.powerSize == nil,
    "the bars still have their own size grips instead of the shared resize grips")
assert(preview.sourceSelector == nil and preview.directionSelector == nil and preview.sideSelector == nil,
    "the preview still has the position source / direction / side dropdowns (they are parts and settings now)")

local inherited = P.CaptureHistoryState()
do
    Kind("unit")
    local health = Registry.Part("health")
    local configured = layout.configured
    local power = Registry.Part("power")
    assert(layout.tooltipLayout.unitPower == nil and not select(2, Rows.Presence(power, "unit")))
    assert(Rows.SetPresence(power, "unit", true) and preview.card.Setting("unitPower") == true)
    assert(Rows.SetPresence(power, "unit", false) and layout.tooltipLayout.unitPower == nil
        and layout.tooltipLayout.preset == nil and layout.configured == configured,
        "the resource switch saved an inherited value or changed the look")
    assert(Rows.SetPresence(health, "unit", false) and Rows.SetPresence(power, "unit", true))
    assert(Rows.SetPresence(health, "unit", true) and Rows.SetPresence(power, "unit", false)
        and layout.tooltipLayout.unitPower == nil and layout.configured == configured,
        "overlapping bar changes lost the inherited layout")
    assert(not P.Edited("tooltipAppearance", "tooltipLayout"))
    assert(layout.tooltipLayout.unitHealth == nil and layout.tooltipLayout.preset == nil)
    assert(Rows.SetPresence(health, "unit", false) and preview.card.Setting("unitHealth") == "hide")
    local hidden = P.CaptureHistoryState()
    assert(Rows.SetPresence(health, "unit", true) and layout.tooltipLayout.unitHealth == nil
        and layout.tooltipLayout.preset == nil and layout.configured == configured
        and not P.Edited("tooltipAppearance", "tooltipLayout"), "the health switch saved a default mode or changed the look")
    assert(P.RestoreHistoryState(hidden))
    layout, details = P.S.Config("tooltipAppearance"), P.S.Config("tooltipDetails")
    assert(preview.card.Setting("unitHealth") == "hide")
    assert(Rows.SetPresence(health, "unit", true) and layout.tooltipLayout.unitHealth == nil
        and layout.configured == configured, "Undo lost the inherited health bar mode")
end

-- 2. The kind is the scope: a tab shows its sample; All tooltips (the first tab) keeps the shown one.
assert(Registry.Scopes()[1] == "all", "All tooltips is not the first tab")
for kind, sample in pairs(Preview.KIND_SAMPLES) do
    Kind(kind)
    assert(Preview.KindOf(Preview.SAMPLES[preview.selected]) == kind and preview.selected == sample,
        kind .. " did not show its sample")
end
Kind("spell")
Kind("all")
assert(preview.selected == Preview.KIND_SAMPLES.spell, "the All tooltips tab changed the sample")
Kind("item")

-- 3. Selection: a part selects its element, an element is the inspected part, the empty canvas the whole tooltip.
do
    local card = preview.card
    card.SetTypeStyle("item", "custom")
    Refresh()
    for _, key in ipairs({ "title", "header", "background" }) do
        assert(Nav.SelectPart(key), key .. " cannot be selected")
        local handle = preview.kit:Selected()
        assert(handle and handle:IsVisible() and Current() == key, key .. " did not select its element in the preview")
    end
    preview.kit:Release()
    Refresh()
    assert(Current() == mod.spec.global, "the empty canvas does not inspect the whole tooltip")
    local function Try(row, value)
        local panel = env.CreateFrame("Frame", nil, env.UIParent)
        panel:SetSize(400, 300)
        local grid = P.W.SettingsRows({ key = mod.page, refreshers = {} }, panel,
            { x = 0, y = 0, width = 300, columns = 1, rows = { row } })
        local widget = assert(grid.controls[row.id])
        widget:SetValue(row.get())
        widget:Click("LeftButton")
        for _, entry in ipairs(world.widgets.frames) do
            if entry._msuf2Owner == widget and entry._msuf2Value == value and entry:IsVisible() then
                MenuWorld.FireScript(entry, "OnEnter")
                mw:RunTimers()
                return
            end
        end
        error("no tooltip sample choice " .. tostring(value))
    end
    if P.supportsDropdownPreview then
        local style = P.TooltipRows.Card(preview.skin, "itemStyle")
        local visible = preview.handles.header:IsShown()
        Try(style, "suite")
        assert(visible and preview.handles.header:IsShown(), "hover hid the inspector handle")
        assert(not preview.header.frame:IsShown() and card.TypeStyle("item") == "custom", "item style hover changed the wrong card")
        M.Widgets.CloseDropdown()
        assert(preview.header.frame:IsShown(), "item style sample survived close")
        local saved = card.PresetChoice()
        Try(P.TooltipRows.Preset(preview.skin), "minimal")
        assert(not preview.header.icon:IsShown() and card.PresetChoice() == saved, "preset hover missing or saved")
        M.Widgets.CloseDropdown()
        assert(preview.header.icon:IsShown(), "preset hover survived close")
        Kind("unit")
        Try(P.TooltipRows.Card(preview.skin, "unitHealth"), "show")
        assert(preview.vitals.health:IsShown() and card.Setting("unitHealth") ~= "show", "custom health trial missed")
        M.Widgets.CloseDropdown()
        Try(P.TooltipRows.Card(preview.skin, "unitHealth"), "hide")
        assert(not preview.vitals.health:IsShown() and card.Setting("unitHealth") ~= "hide", "hidden health trial missed")
        M.Widgets.CloseDropdown()
        assert(preview.vitals.health:IsShown(), "health trial survived close")
        Kind("item")
    end
    -- A Position part: its source, the frame as the anchor's handle.
    assert(Nav.Reveal("tooltipDetails:worldUnitAnchor", { kind = "unit", quiet = true }))
    assert(preview.positionSource == "worldUnit" and Current() == "position", "a Position part did not show its source")
    if P.supportsDropdownPreview then
        local before, mode, selected = details.worldUnitAnchor, preview.anchorMode, preview.kit:Selected()
        local value = mode == 2 and 4 or 3
        Try(P.RuleRow(mod.page, "tooltipDetails", P.catalog.tooltipDetails.rules.worldUnitAnchor), value)
        assert(preview.anchorMode == value - 1 and details.worldUnitAnchor == before, "source hover wrote or missed the anchor")
        assert(P.TooltipPositionPreview.Mode(preview) == mode, "the anchor write guard read the trial")
        assert(not P.TooltipPositionPreview.Write(preview, 13, 14), "the preview enabled editing a different anchor")
        M.Widgets.CloseDropdown()
        assert(preview.anchorMode == mode and preview.kit:Selected() == selected, "hover moved the tooltip selection")
    end
    Kind("item")
    -- A geometry key selects the element and lands on the part's All settings.
    assert(Nav.Reveal("skin:theme.tooltipLayout.x", { quiet = true }) and Current() == "title",
        "the title offset did not select the title")
    -- A line: selecting its part selects its row in the kind's sample (the sample that has it).
    if retail then
        details.maxStack = true
        Refresh()
        Kind("item")
        Page.RevealLine("maxStack")
        local stackHandle
        for index, field in pairs(preview.rowSettings) do
            if field == "maxStack" then stackHandle = preview.detailHandles[index] end
        end
        assert(Current() == "lines" and stackHandle and stackHandle:IsVisible()
            and Preview.KindOf(Preview.SAMPLES[preview.selected]) == "item", "stack size cannot be selected in an item sample")
        preview.kit:Select(stackHandle)
        assert(preview.kit:Selected() == stackHandle and Current() == "lines", "the stack-size row selected the wrong part")
        Kind("item")
    end
    -- A handle's settings open the part's All settings; the health text opens its menu.
    assert(preview.ui.OpenHandle({ "rule", "Accent line", "rule" }) and Current() == "header"
        and select(3, Nav.Current()) == "all", "the accent line's settings did not open its part")
end

-- 4. Switches: a card part writes the kind's style or its field; a module's line never switches the module on.
do
    local card = preview.card
    Kind("spell")
    local styleKey = "skin:theme.tooltipLayout.spellStyle"
    assert(Nav.Reveal(styleKey, { quiet = true }) and Current() == mod.spec.global)
    assert(P.TooltipsKeys.Write({ [styleKey] = "suite" }) and card.TypeStyle("spell") == "suite",
        "the spell style control did not select the Suite card")
    assert(P.TooltipsKeys.Write({ [styleKey] = "custom" }) and card.TypeStyle("spell") == "custom",
        "the spell style control did not select the custom card")
    Kind("unit")
    local health = Registry.Part("health")
    card.Set("unitHealth", "native")
    assert(Rows.SetPresence(health, "unit", false) and card.Setting("unitHealth") == "hide", "the health bar switch did not hide it")
    assert(Rows.SetPresence(health, "unit", true) and card.Setting("unitHealth") == "native", "the health bar did not come back as it was")
    local mode = P.TooltipRows.Card(preview.skin, "unitHealth")
    for _, value in ipairs({ "native", "show" }) do
        if mode.get() ~= value then mode.set(value) end
        mode.set("hide")
        assert(mode.get() == "hide" and Rows.SetPresence(health, "unit", true) and mode.get() == value,
            "Disabled lost the previous health mode " .. value)
    end
    mode.set("native")
    local counts = Suite.Suite.Config("itemCounts")
    counts.enabled = false
    Kind("item")
    local function LineControl(key)
        local part, group = Registry.PartOf(key)
        assert(part.key == "lines" and Nav.Reveal(key, { quiet = true }), key .. " is unreachable")
        local owner, field = key:match("^([^:]+):(.+)$")
        local _, target = M.RuntimeControlCatalog.ResolveExactTarget(mod.page,
            P.Meta(mod.page, owner, field, "setting", Registry.SectionId(part, group)))
        return assert(target, "missing Lines control " .. key)
    end
    ui.body:SetSize(604, 700)
    ui:Layout()
    local ids = Suite.Suite.Config("tooltipIDs")
    local wasEnabled = ids.enabled
    ids.enabled = false
    Refresh()
    for _, key in ipairs({ "tooltipIDs:showTempEnchant", "itemCounts:byLocation", retail and "tooltipIDs:showAccountCurrency" or nil }) do
        assert(Nav.Reveal(key, { quiet = true }))
        local row = assert(mod.allSettings.Current(ui).rowByKey[key])
        local hint = assert(row.needsLink)
        local _, _, _, _, y = hint:GetPoint(1)
        assert(hint:IsShown() and y <= -20 and -y + hint:GetHeight() <= row.height
            and hint:GetWidth() >= hint.text:GetUnboundedStringWidth(), key .. " hint overlaps its label or is cut")
    end
    ids.enabled = wasEnabled
    ui.body:SetSize(1500, 700)
    ui:Layout()
    Refresh()
    Kind("unit")
    details.target = true
    Refresh()
    local target = LineControl("tooltipDetails:target")
    Refresh()
    assert(RowShown("target"), "Target is ticked but missing")
    target:GetScript("OnClick")(target)
    assert(not details.target and not RowShown("target"), "Target remained after a Lines click")
    target:GetScript("OnClick")(target)
    assert(details.target and RowShown("target"), "Target did not return after a Lines click")
    Kind("item")
    local toggle = LineControl("itemCounts:enabled")
    assert(not P.TooltipsAdapter.LineOn("itemCounts:enabled") and toggle:IsEnabled(),
        "the Item counts switch did not reflect the disabled module")
    assert(P.TooltipsAdapter.WriteLine("itemCounts:enabled", true) and counts.enabled,
        "the Item counts switch did not turn its module on")
    details.enabled = false
    Kind("unit")
    local locked = LineControl("tooltipDetails:target")
    assert(not locked:IsEnabled() and RowShown("target") and not details.enabled, "locked Lines lost their sample")
    for index, key in pairs(preview.rowSettings) do
        if key == "target" then preview.kit:Select(preview.detailHandles[index]) end
    end
    local order = details.unitContentOrder
    P.TooltipLineOrder.Refresh(preview)
    preview.orderButtons.later:GetScript("OnClick")(preview.orderButtons.later)
    assert(details.unitContentOrder == order and not preview.orderButtons.later:IsShown()
        and not preview.orderButtons.earlier:IsShown(), "locked Lines allowed reordering")
    assert(Nav.SelectPart("title") and not RowShown("target"), "Title kept locked details")
    assert(Nav.SelectPart("lines") and RowShown("target"), "Lines lost Target after Title")
    locked = LineControl("tooltipDetails:target")
    Refresh()
    local lines = mod.allSettings.Current(ui).rowByKey["tooltipDetails:target"]
    local enable = lines.enableDetails
    assert(not locked.tick:IsShown() and enable and enable:IsShown() and enable:IsEnabled(),
        "locked Lines look active or lack a way to turn on Tooltip details")
    enable:GetScript("OnClick")(enable)
    Refresh()
    assert(details.enabled and locked:IsEnabled() and locked.tick:IsShown() and details.target,
        "enabling Tooltip details did not unlock the saved lines")
    details.enabled = false
    Refresh()
    preview.kit:Select(preview.handles.title)
    assert(preview.kit:Selected() == preview.handles.title and not RowShown("target"),
        "selecting Title directly kept locked Lines")
    assert(Nav.SelectPart("health") and not RowShown("target"), "Health bar kept locked Lines")
    Kind("item")
    Refresh()
    if retail then
        Kind("unit")
        ui.body:SetSize(745, 700)
        ui:Layout()
        assert(Nav.Reveal("tooltipDetails:borderColor", { quiet = true }))
        local border = assert(mod.allSettings.Current(ui).rowByKey["tooltipDetails:borderColor"])
        local link = border.needsLink
        assert(border.hint and (not link or not link:IsShown() or link:GetWidth() >= link.text:GetUnboundedStringWidth()),
            "a clipped second requirement covers the border caption")
        -- The costly inspect says so on its row: the "Costs performance" tag above its one-line reason.
        assert(Nav.Reveal("tooltipDetails:inspectHovered", { quiet = true }))
        local inspect = assert(mod.allSettings.Current(ui).rowByKey["tooltipDetails:inspectHovered"])
        assert(inspect.costTag and inspect.costTag:GetText() == "Costs performance" and inspect.hint
            and inspect.hint:GetText():find("hovered player's gear", 1, true), "the costly inspect row does not say what it costs")
        ui.body:SetSize(1500, 700)
        ui:Layout()
        Kind("item")
        local stack = LineControl("tooltipDetails:maxStack")
        assert(not stack:IsEnabled() and not details.enabled, "a detail can be edited while its module is off")
    end
    details.enabled = true
    Refresh()
end

-- 4b. Sizes in the preview (never a slider, suite_editor_shell_contract (f)): the header, the icon and the
-- health text have grips that write their card field once, within the field's range.
do
    local card, Grips = preview.card, P.TooltipsPreviewGrips
    Kind("item")
    card.SetTypeStyle("item", "custom")
    Refresh()
    assert(Nav.SelectPart("header") and preview.grips, "the preview has no resize grips")
    local header = assert(Grips.Spec(preview, preview.handles.header), "the header has no grip")
    local _, height = header.read()
    local low, high = card.Range("height")
    assert(select(2, header.clamp(nil, high + 50)) == high and select(2, header.clamp(nil, low - 50)) == low,
        "the header grip is not clamped to its range")
    local entries, history = 0, M.RunWithHistory
    M.RunWithHistory = function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return history(label, source, fn)
    end
    header.write(nil, low)
    M.RunWithHistory = history
    assert(card.Setting("height") == low and entries == 1, "the header grip did not write its height once")
    header.write(nil, height)
    Refresh()
    -- The mouse on the header's lower grip: a plain press writes nothing, a drag writes the height once.
    local bottom
    for _, grip in ipairs(preview.grips.grips) do if grip:IsShown() and grip.gy == 0 then bottom = grip end end
    assert(bottom and preview.grips.handle == preview.handles.header, "the header has no height grip")
    local y, cursor, down = 200, env.GetCursorPosition, env.IsMouseButtonDown
    env.GetCursorPosition = function() return 200, y end
    env.IsMouseButtonDown = function() return true end
    entries, M.RunWithHistory = 0, function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return history(label, source, fn)
    end
    local function Drag(distance)
        bottom:GetScript("OnMouseDown")(bottom, "LeftButton")
        y = y - distance
        bottom:GetScript("OnUpdate")(bottom, 0.016)
        bottom:GetScript("OnMouseUp")(bottom, "LeftButton")
    end
    Drag(0)
    assert(card.Setting("height") == height and entries == 0, "a press on the header grip changed the height")
    Drag(height < high and 2 or -2)
    assert(card.Setting("height") ~= height and entries == 1, "dragging the header grip did not write the height once")
    M.RunWithHistory, env.GetCursorPosition, env.IsMouseButtonDown = history, cursor, down
    header.write(nil, height)
    Refresh()
    local icon =assert(Grips.Spec(preview, preview.handles.icon), "the icon has no grip")
    local size = icon.read()
    icon.write(24)
    assert(card.Setting("iconSize") == 24, "the icon grip did not write the icon size")
    icon.write(size)
    Kind("unit")
    card.Set("unitHealth", "show")
    card.Set("unitHealthTextFormat", "value")
    Refresh()
    local text = assert(Grips.Spec(preview, preview.handles.healthText), "the health text has no font size grip")
    -- Automatic (0): the drag starts from the drawn size; an own size starts from itself.
    local label, stored = preview.vitals.healthText, card.Setting("unitHealthTextSize")
    local path, _, flags = label:GetFont()
    label:SetFont(path, 16, flags)
    assert(stored == 0 and text.read() == 16, "the health text grip does not start from the drawn size: " .. tostring(text.read()))
    assert(text.clamp(2) == 6, "the health text grip goes below a readable size")
    text.write(14)
    assert(card.Setting("unitHealthTextSize") == 14 and text.read() == 14, "the health text grip did not write the font size")
    assert(card.Set("unitHealthTextOutline", 4) and card.Set("unitHealthTextRendering", 2))
    assert(card.Set("unitHealthTextShadow", 2) and card.Set("unitHealthTextShadowOpacity", 45)
        and card.Set("unitHealthTextShadowDistance", 2))
    Refresh()
    local style = preview.vitals.textStyle
    assert(style and style.outline == 4 and style.rendering == 2 and style.shadow == 2 and style.opacity == 45 and style.distance == 2,
        "tooltip health text lost its own style")
    assert(not card.Set("unitHealthTextShadow", 4) and not card.Set("unitHealthTextRendering", 0))
    assert(card.Set("unitPower", true) and card.Set("unitValueText", true))
    assert(card.Set("unitPowerTextOutline", 2) and card.Set("unitPowerTextRendering", 3))
    assert(card.SetUnitBarColor("unitPowerTextColor", .1, .2, .3, .4))
    assert(card.SetUnitBarOffsets("unitPowerText", 7, -1))
    Refresh()
    local power = assert(Grips.Spec(preview, preview.handles.powerText))
    power.write(13)
    Refresh()
    local shape = preview.vitals.powerShape
    assert(power.read() == 13 and shape.textX == 7 and shape.textY == -1 and shape.textStyle.color[4] == .4)
    assert(shape.textStyle.rendering == 3 and shape.textStyle.outline == 2 and preview.vitals.textStyle.rendering == 2,
        "resource text must not replace the health text settings")
    assert(card.Set("unitPower", false) and card.Set("unitValueText", false))
    assert(card.Set("unitHealthTextShadow", 1) and card.Set("unitHealthTextRendering", 1) and card.Set("unitHealthTextOutline", 1))
    Kind("item")
end

-- 5. Copy settings to: only what the profile stores per kind, never the shared look, in one undo step.
do
    Kind("item")
    local card = preview.card
    local look = layout.tooltipLayout
    local function Snapshot()
        local copy, settings = {}, {}
        for key, value in pairs(layout.tooltipLayout) do copy[key] = value end
        for key, value in pairs(details) do settings[key] = value end
        return copy, settings
    end
    local function Changed(before, after)
        local keys = {}
        for key, value in pairs(after) do if before[key] ~= value and type(value) ~= "table" then keys[#keys + 1] = key end end
        for key, value in pairs(before) do if after[key] == nil and type(value) ~= "table" then keys[#keys + 1] = key end end
        table.sort(keys)
        return table.concat(keys, ",")
    end
    assert(#Copy.CATEGORIES == 2 and Copy.CATEGORIES[1].key == "style" and Copy.CATEGORIES[2].key == "order",
        "the copy categories changed")
    local entries = 0
    local copyHistory = M.RunWithHistory
    M.RunWithHistory = function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return copyHistory(label, source, fn)
    end
    look.palette, look.borderMode, look.headerColor = true, "custom", { .1, .2, .3, 1 }
    look.itemStyle, look.spellStyle = "custom", "suite"
    local look0, settings0 = Snapshot()
    local all = { style = true, order = true }
    local _, available = Copy.Plan(preview, "item", "spell", all)
    assert(available.style and not available.order, "item to spell offers other categories")
    assert(Copy.Apply(preview, "item", "spell", all), "the style copy did nothing")
    assert(entries == 1, "the copy is not one undo step: " .. entries)
    local look1, settings1 = Snapshot()
    assert(card.TypeStyle("spell") == "custom" and look.spellStyle == "custom", "the copy did not hand over the resolved style")
    assert(Changed(look0, look1) == "preset,spellStyle" or Changed(look0, look1) == "spellStyle",
        "the copy wrote the shared look: " .. Changed(look0, look1))
    assert(Changed(settings0, settings1) == "", "the style copy wrote a detail setting")
    assert(look.palette == true and look.borderMode == "custom" and look.headerColor[3] == .3, "the copy changed the shared look")
    -- A target that already resolves to the value keeps its own setting.
    look.questStyle, look.unitStyle = nil, "custom"
    assert(card.TypeStyle("quest") == "custom" and Copy.Plan(preview, "unit", "quest", all).styles.quest == nil,
        "the copy planned a style the target already has")
    assert(not Copy.Apply(preview, "unit", "quest", all) and look.questStyle == nil, "the copy wrote an inherited style")
    -- Unit and creature share a style: no style category between them or to a creature.
    assert(not select(2, Copy.Plan(preview, "unit", "creature", all)).style
        and not select(2, Copy.Plan(preview, "item", "creature", all)).style, "a creature has a style of its own")
    -- The content order: unit to creature, creature to unit.
    details.unitContentOrder, details.creatureContentOrder = "threat,target,guild,location,watchers", ""
    local look2, details0 = Snapshot()
    entries = 0
    assert(Copy.Apply(preview, "unit", "creature", all), "the order copy did nothing")
    local look3, details1 = Snapshot()
    assert(details.creatureContentOrder == "threat,target,watchers", "the unit order did not reach the creature")
    assert(Changed(details0, details1) == "creatureContentOrder", "the order copy wrote more than creatureContentOrder: "
        .. Changed(details0, details1))
    assert(Changed(look2, look3) == "", "the order copy wrote the look")
    assert(entries == 1, "the order copy is not one undo step: " .. entries)
    details.creatureContentOrder = "watchers,threat,target"
    assert(Copy.Apply(preview, "creature", "unit", { order = true }), "the creature order did not reach the unit")
    assert(details.unitContentOrder == "watchers,threat,target,guild,location", "the creature order is not the unit's now: "
        .. tostring(details.unitContentOrder))
    -- A creature that follows the unit has nothing to hand over; neither has a copy to the same kind.
    details.creatureContentOrder = ""
    assert(not select(2, Copy.Plan(preview, "creature", "unit", all)).order, "an empty creature order is offered")
    assert(not Copy.Apply(preview, "creature", "unit", all) and not Copy.Apply(preview, "item", "item", all),
        "a copy that changes nothing wrote")
    M.RunWithHistory = copyHistory
    -- Both categories in one copy are one undo step too.
    look.spellStyle, look.itemStyle = "suite", "custom"
    entries = 0
    M.RunWithHistory = function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return copyHistory(label, source, fn)
    end
    assert(Copy.Apply(preview, "item", "spell", all) and entries == 1, "a style copy is not one undo step")
    M.RunWithHistory = copyHistory
    -- The button opens the shared popup, and choosing another kind closes it.
    local popup = assert(Copy.popup, "the copy button built no popup")
    local copyButton = Copy.button
    assert(copyButton and copyButton:IsShown(), "the copy button is missing")
    copyButton:GetScript("OnClick")(copyButton)
    assert(popup.GetPopup() and popup.GetPopup():IsShown(), "the copy popup did not open")
    Kind("loot")
    assert(not popup.GetPopup():IsShown(), "the copy popup stayed open for another kind")
    assert(copyButton:GetText() == P.Tr("Copy %s to…"):format(P.Tr("Loot")),
        "the copy button does not name the Loot tab: " .. tostring(copyButton:GetText()))
    copyButton:GetScript("OnClick")(copyButton)
    assert(popup.GetPopup():IsShown(), "the copy popup did not reopen")
    popup.Hide()
    assert(not popup.GetPopup():IsShown(), "the copy popup did not close")
end
-- 6. The copy popup holds all five targets, at German name lengths too.
do
    local function Fits(names)
        local widths, width = Copy.PopupLayout(names, function(text) return #text * 7 + 22 end)
        local list = {}
        for _, name in ipairs(names) do list[#list + 1] = widths[name.id] end
        table.sort(list, function(a, b) return a > b end)
        local row = 0
        for index = 1, #list - 1 do row = row + list[index] end
        return row + (#list - 2) * 6 + 32 <= width and width <= 720, width
    end
    local function Names(texts)
        local names = {}
        for index, text in ipairs(texts) do names[index] = { id = Kinds.KINDS[index].id, text = text } end
        return names
    end
    local fits, width = Fits(Names({ "Gegenstaende", "Zauber", "Einheiten", "Feindliche Einheit", "Aufgaben", "Beute" }))
    assert(fits and width > 430, "German kind names do not fit the copy popup: " .. width)
    assert(Fits(Names({ "Items", "Spells", "Units", "Enemy unit", "Quests", "Loot" })), "the English names do not fit")
    local long = {}
    for index = 1, 6 do long[index] = ("Kind %d with a very long translated name"):format(index) end
    fits, width = Fits(Names(long))
    assert(fits and width == 720, "names beyond the largest popup do not shrink to fit")
    -- The opened popup: for every source kind the five targets sit inside the panel.
    local copyButton, popup = Copy.button, Copy.popup
    for _, kind in ipairs(Kinds.KINDS) do
        Kind(kind.id)
        copyButton:GetScript("OnClick")(copyButton)
        local panel, targets = popup.GetPopup(), 0
        for key, button in pairs(panel._targetBtns) do
            if button:IsShown() then
                local _, _, _, x = button:GetPoint()
                targets = targets + 1
                assert(x >= 16 and x + button:GetWidth() <= panel:GetWidth() - 16,
                    key .. " sticks out of the copy popup for " .. kind.id)
            end
        end
        assert(targets == #Kinds.KINDS - 1, "the copy popup shows " .. targets .. " targets for " .. kind.id)
        popup.Hide()
    end
end

-- 7. Lines the game adds while they are on (true preview).
do
    details.enabled = true
    for _, module in ipairs({ "tooltipIDs", "itemCounts", "tooltipVisibility" }) do Suite.Suite.Config(module).enabled = true end
    P.Refresh()
    end
    -- Lines the game adds while they are on (true preview): the spell icon ID of Tooltip IDs, the item
    -- icon after a Suite-style item name.
    local idConfig, visibility = Suite.Suite.Config("tooltipIDs"), Suite.Suite.Config("tooltipVisibility")
    local iconID, showSpellIcon = details.iconID, idConfig.showSpellIcon
    details.iconID, idConfig.showSpellIcon = false, true
    Kind("spell")
    Refresh()
    local spellIcon = false
    for index, setting in pairs(preview.rowSettings) do
        if setting == "tooltipIDs" and preview.rows[index][1]:GetText() == P.Tr("Spell icon ID") then spellIcon = true end
    end
    assert(spellIcon, "Show spell icon ID is on but the Spells sample has no spell icon ID line")
    details.iconID, idConfig.showSpellIcon = iconID, showSpellIcon
    Kind("item")
    local itemStyle, headerIcon = preview.card.TypeStyle("item"), visibility.itemHeaderIcon
    preview.card.SetTypeStyle("item", "suite")
    visibility.enabled, visibility.itemHeaderIcon = true, true
    P.Refresh()
    Refresh()
    assert((preview.compact:GetText() or ""):find("|T", 1, true), "the item header icon is on but the Suite-style name has none")
    visibility.itemHeaderIcon = false
    P.Refresh()
    Refresh()
    assert(not (preview.compact:GetText() or ""):find("|T", 1, true), "the item header icon is off but the name still has it")
    visibility.itemHeaderIcon = headerIcon
    preview.card.SetTypeStyle("item", itemStyle)
    P.Refresh()
    if retail then
end

-- 8. A drag paints every frame; the list and the inspector follow once, when it ends.
do
    Kind("unit")
    preview.card.Set("unitHealth", "show")
    Suite.Suite.Config("tooltipVisibility").enabled = true
    P.Refresh()
    Refresh()
    local scale = assert(preview.handles.health, "the preview has no health bar handle")
    assert(scale:IsShown(), "the health bar handle is not shown")
    local refreshed, paint = 0, ui.Paint
    ui.Paint = function(...)
        refreshed = refreshed + 1
        return paint(...)
    end
    local x = 100
    env.GetCursorPosition = function() return x, 100 end
    env.IsMouseButtonDown = function() return true end
    scale:GetScript("OnMouseDown")(scale, "LeftButton")
    refreshed = 0
    local frames = 0
    for step = 1, 40 do
        x = 100 + step * 3
        local update = scale:GetScript("OnUpdate")
        if update then
            update(scale, 0.016)
            frames = frames + 1
        end
    end
    assert(frames > 0 and preview.kit.drag and preview.kit.drag.moving, "the bar drag did not follow the cursor")
    assert(refreshed == 0, "the list and the inspector refreshed " .. refreshed .. " times during a drag")
    env.IsMouseButtonDown = function() return false end
    scale:GetScript("OnMouseUp")(scale, "LeftButton")
    mw:RunTimers(1000)
    assert(not preview.kit.drag and refreshed <= 3,
        "the list and the inspector refreshed " .. refreshed .. " times when the drag ended")
    ui.Paint = paint
    Kind("item")
end

-- 9. Select in preview: the key's own selection-bar field takes the focus; the whole tooltip's
-- scale selects the scale grip (a plain click on the whole tooltip selects nothing).
do
    Kind("item")
    preview.card.SetTypeStyle("item", "custom")
    Suite.Suite.Config("tooltipVisibility").enabled = true
    P.Refresh()
    Refresh()
    local bar = assert(preview.selection, "the preview has no selection bar")
    local focused
    local function Spy(box, name)
        assert(box and box.GetObjectType and box:GetObjectType() == "EditBox", "the selection bar's " .. name .. " is no EditBox")
        box.SetFocus = function() focused = name end
    end
    Spy(bar.editX, "x")
    Spy(bar.editY, "y")
    local function Check(part, key, want, label)
        focused = nil
        assert(adapter.SelectInPreview(part, key, ui), label .. " cannot be selected in the preview")
        assert(focused == want, label .. " focused " .. tostring(focused) .. ", not " .. want)
    end
    Check("title", "skin:theme.tooltipLayout.x", "x", "the title's X")
    Check("title", "skin:theme.tooltipLayout.y", "y", "the title's Y")
    Check("header", "skin:theme.tooltipLayout.height", "x", "the header height")
    Check(mod.spec.global, "tooltipVisibility:scale", "x", "the whole tooltip's scale")
    assert(preview.kit:Selected() == preview.scaleButton, "the scale key did not select the scale grip")
    assert(Nav.SelectPart(mod.spec.global) and preview.kit:Selected() == nil,
        "a plain click on the whole tooltip selected an element")
    bar.editX.SetFocus, bar.editY.SetFocus = nil, nil
end
-- 10. Sizes through the shared resize grips: the bars (width in percent, height; no width grip
-- while the bars fit the tooltip) and the whole tooltip's scale on the frame's corners, written once
-- on release, the list and the inspector untouched during the gesture.
do
    local card, Grips = preview.card, P.TooltipsPreviewGrips
    Kind("unit")
    card.Set("unitHealth", "show")
    card.Set("unitBarsFit", false)
    Suite.Suite.Config("tooltipVisibility").enabled = true
    P.Refresh()
    Refresh()
    assert(Nav.SelectPart("health") and preview.kit:Selected() == preview.handles.health, "the health bar is not selected")
    local bar = assert(Grips.Spec(preview, preview.handles.health), "the health bar has no resize grips")
    assert(bar.axes == "xy", "the health bar's width has no grip")
    local unit = (preview.frame:GetWidth() - 4) / 100
    local a, b = bar.clamp(999 * unit, 999)
    local _, wMax = card.Range("unitHealthWidth")
    local _, hMax = card.Range("unitHealthHeight")
    assert(math.abs(a / unit - wMax) < .01 and b == hMax, "the bar grips are not clamped to the width and height ranges")
    bar.write(50 * unit, 9)
    assert(card.Setting("unitHealthWidth") == 50 and card.Setting("unitHealthHeight") == 9, "the bar grips did not write width and height")
    card.Set("unitBarsFit", true)
    Refresh()
    assert(Grips.Spec(preview, preview.handles.health).axes == "y", "a fitted bar still has a width grip")
    card.Set("unitBarsFit", false)
    -- A gesture on the bar's bottom grip: one write on release, the list and the inspector untouched.
    Refresh()
    local grips = assert(preview.grips, "the preview has no resize grips")
    assert(grips.handle == preview.handles.health and grips.spec and grips.spec.mode == "wh", "the health bar shows no grips")
    -- A bar thinner than the grips' minimum keeps one corner grip (the body stays draggable).
    local bottom
    for _, grip in ipairs(grips.grips) do if grip:IsShown() and grip.gy == 0 then bottom = grip end end
    assert(bottom, "the health bar has no height grip")
    local height, refreshed, paint, entries, history = card.Setting("unitHealthHeight"), 0, ui.Paint, 0, M.RunWithHistory
    ui.Paint = function(...)
        refreshed = refreshed + 1
        return paint(...)
    end
    M.RunWithHistory = function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return history(label, source, fn)
    end
    local x, y = 200, 200
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return true end
    bottom:GetScript("OnMouseDown")(bottom, "LeftButton")
    assert(grips.active, "the height grip did not start a gesture")
    for step = 1, 4 do
        y = 200 - step
        bottom:GetScript("OnUpdate")(bottom, 0.016)
    end
    assert(refreshed == 0 and entries == 0, "the list, the inspector or the history moved during a resize")
    bottom:GetScript("OnMouseUp")(bottom, "LeftButton")
    ui.Paint, M.RunWithHistory = paint, history
    assert(card.Setting("unitHealthHeight") > height and entries == 1, "the height grip did not write the height once")
    card.Set("unitHealthHeight", height)
    -- The whole tooltip: nothing selected, the grips sit on the frame's corners for its scale.
    Kind("item")
    Kind("all") -- The whole card shares its scale across tooltip kinds.
    local before = Suite.Suite.Config("tooltipVisibility").scale
    assert(Nav.SelectPart(mod.spec.global) and preview.kit:Selected() == nil, "the whole tooltip selected an element")
    Refresh()
    assert(grips.handle == preview.scaleButton and grips.spec and grips.spec.mode == "uniform",
        "the whole tooltip shows no scale grips on its frame")
    local corner
    for _, grip in ipairs(grips.grips) do if grip:IsShown() and grip.point == "BOTTOMRIGHT" then corner = grip end end
    assert(corner, "the frame has no bottom-right scale grip")
    local scale = grips.spec
    assert(scale.read() == before and scale.clamp(9999) == P.TooltipPositionPreview.ClampScale(9999), "the scale grip reads or clamps wrong")
    scale.write(before + 10)
    assert(Suite.Suite.Config("tooltipVisibility").scale == before + 10, "the scale grip did not write the scale")
    Suite.Suite.Config("tooltipVisibility").scale = before
    env.IsMouseButtonDown = function() return false end
    P.Refresh()
    Kind("item")
end

-- 10b. The bars' exact width and height (P.PreviewFields under the selection bar): shown for the
-- selected bar (the width only while the bars do not fit the tooltip), found by their registry key,
-- one undo step per typed value, the reset back to the layout default, none in combat.
do
    local card = preview.card
    Kind("unit")
    card.Set("unitHealth", "show")
    card.Set("unitBarsFit", false)
    P.Refresh()
    Refresh()
    assert(Nav.SelectPart("health") and preview.kit:Selected() == preview.handles.health, "the health bar is not selected")
    Refresh()
    local fields = assert(preview.sizeFields, "the tooltip preview has no exact size fields")
    local width = fields:BoxFor("unitHealthWidth")
    local box, field = P.PreviewFields.Reveal("skin:theme.tooltipLayout.unitHealthHeight")
    assert(width and box == fields:BoxFor("unitHealthHeight") and fields:IsShown(),
        "the health bar has no exact W and H fields under the selection bar")
    local entries, history = 0, M.RunWithHistory
    M.RunWithHistory = function(label, source, fn)
        if not (M.IsHistoryCapturing and M.IsHistoryCapturing()) then entries = entries + 1 end
        return history(label, source, fn)
    end
    local low, high = card.Range("unitHealthHeight")
    local height = card.Setting("unitHealthHeight")
    local typed = height < high and height + 1 or height - 1
    MenuWorld.FireScript(box, "OnEditFocusGained")
    box:SetText(tostring(typed))
    MenuWorld.FireScript(box, "OnTextChanged", true)
    MenuWorld.FireScript(box, "OnEditFocusLost")
    assert(card.Setting("unitHealthHeight") == typed and entries == 1, "a typed bar height is not one undo step")
    MenuWorld.FireScript(box, "OnEditFocusGained")
    box:SetText(tostring(high + 50))
    MenuWorld.FireScript(box, "OnTextChanged", true)
    MenuWorld.FireScript(box, "OnEditFocusLost")
    assert(card.Setting("unitHealthHeight") == high and low < high, "the bar height field ignores its limit")
    P.Refresh()
    Refresh()
    assert(field.resetButton:IsShown(), "a changed bar height shows no reset")
    entries = 0
    field.resetButton:GetScript("OnClick")(field.resetButton)
    assert(entries == 1 and card.Setting("unitHealthHeight") == preview.skin.Defaults.theme.tooltipLayout.unitHealthHeight,
        "the reset did not return the bar height to its default in one step")
    local lockdown = env.InCombatLockdown
    MenuWorld.FireScript(box, "OnEditFocusGained")
    env.InCombatLockdown = function() return true end
    entries = 0
    fields:PaintFields()
    assert(not box:IsMouseEnabled(), "combat did not lock the bar height box")
    local now = card.Setting("unitHealthHeight")
    box:SetText(tostring(now < high and now + 1 or now - 1))
    MenuWorld.FireScript(box, "OnTextChanged", true)
    MenuWorld.FireScript(box, "OnEditFocusLost")
    env.InCombatLockdown = lockdown
    M.RunWithHistory = history
    assert(entries == 0 and card.Setting("unitHealthHeight") == now, "combat did not lock the bar height field")
    card.Set("unitBarsFit", true)
    P.Refresh()
    Refresh()
    assert(not fields:BoxFor("unitHealthWidth") and fields:BoxFor("unitHealthHeight"), "a fitted bar still has a width field")
    card.Set("unitBarsFit", false)
    card.Set("unitHealthHeight", height)
    Refresh()
end

-- 11. Move earlier / later on a line selected in the preview (the bar under the preview).
do
    details.enabled, details.target, details.unitLocation, details.unitContentOrder = true, true, true, ""
    Kind("unit")
    Preview.SelectSample(preview, Preview.KIND_SAMPLES.unit, true)
    Refresh()
    local handle
    for index, key in pairs(preview.rowSettings) do
        if key == "target" and preview.detailHandles[index] then handle = preview.detailHandles[index] end
    end
    assert(handle and handle:IsShown(), "the Units sample has no Target line")
    preview.kit:Select(handle)
    Refresh()
    local buttons = assert(preview.orderButtons, "the preview has no line order buttons")
    assert(buttons.earlier:IsShown() and buttons.later:IsShown(), "a selected line shows no Move earlier / later")
    assert(preview.bar:IsShown() and not preview.bar.button:IsShown(), "the bar under the preview shows Open settings")
    local row = P.TooltipLineOrder.Place("unit", "target")
    buttons.later:GetScript("OnClick")(buttons.later)
    assert(M.historyUndo[#M.historyUndo].label == P.Tr("Order"), "moving a line lost its history label")
    assert(P.TooltipLineOrder.Place("unit", "target") == row + 1 and details.unitContentOrder ~= "",
        "Move later did not move the line")
    local selected = preview.kit:Selected()
    assert(selected and selected.spec[3] == "target", "the selection did not follow the moved line")
    buttons.earlier:GetScript("OnClick")(buttons.earlier)
    assert(P.TooltipLineOrder.Place("unit", "target") == row, "Move earlier did not move the line back")
    preview.kit:Select(preview.handles.title)
    Refresh()
    assert(not buttons.earlier:IsShown(), "Move earlier shows for an element that is no line")
    -- An untouched order: the sample and the Order list show what the game draws (Guild rank first), so Move
    -- earlier on Target swaps the two lines everywhere.
    local guildRank = details.guildRank
    details.guildRank, details.unitContentOrder = true, ""
    assert(Nav.Reveal("tooltipDetails:target", { quiet = true }))
    local function Orders()
        Refresh()
        local sample, list, places = {}, {}, {}
        for index = 1, 40 do
            local key = preview.rowSettings[index]
            if key == "target" or key == "guildRank" then sample[#sample + 1] = key end
        end
        local names = { [P.Tr("Target")] = "target", [P.Tr("Guild rank")] = "guildRank" }
        for _, frame in ipairs({ mod.allSettings.Current(ui).rowByKey["tooltipDetails:target"].frame:GetChildren() }) do
            local label, up = (frame:GetRegions()), (frame:GetChildren())
            local key = label and label.GetText and names[label:GetText()]
            if key and up and up:GetWidth() == 22 then
                list[#list + 1], places[key], places[key .. "Up"] = key, select(5, frame:GetPoint(1)), up
            end
        end
        table.sort(list, function(a, b) return places[a] > places[b] end)
        local game = Suite.TooltipContent.Order("unit", details.unitContentOrder)
        return table.concat(sample, ","), table.concat(list, ","), places,
            (table.concat(game, ","):gsub(",location.*", ""):gsub("guild", "guildRank"))
    end
    for _ = 1, 2 do
        local sample, list, places, game = Orders()
        assert(game == "guildRank,target" and sample == game, "the untouched sample draws " .. sample .. ", the game " .. game)
        assert(list == game, "the untouched Order list shows " .. list .. ", the game " .. game)
        assert(not places.guildRankUp:IsEnabled() and places.targetUp:IsEnabled(), "the first line can still move earlier")
        places.targetUp:GetScript("OnClick")(places.targetUp)
        sample, list, places, game = Orders()
        assert(game == "target,guildRank" and sample == game and list == game and not places.targetUp:IsEnabled(),
            "Move earlier on Target: sample " .. sample .. ", list " .. list .. ", game " .. game)
        details.unitContentOrder = ""
    end
    -- Threat belongs to Enemies only. A single move on Units crosses its saved slot.
    local order, enemy = P.TooltipLineOrder, details.creatureContentOrder
    details.creatureContentOrder = ""
    assert(order.Move("unit", "unitTargeters", -1) and details.unitContentOrder == "guild,target,watchers,threat,location",
        "Move earlier on Who targets it did not swap with Zone")
    local zone, count = order.Place("unit", "unitLocation")
    assert(zone == 4 and count == zone and not order.Move("unit", "unitLocation", 1))
    assert(not order.Place("unit", "unitThreatStatus") and details.creatureContentOrder == "")
    assert(order.Place("creature", "unitThreatStatus") == 3 and order.Place("creature", "unitThreatPercent") == 3)
    details.unitContentOrder, details.creatureContentOrder = "", "threat,target,watchers"
    assert(order.Move("unit", "unitLocation", 1) and details.unitContentOrder == "guild,target,watchers,threat,location")
    assert(order.Place("creature", "unitThreatStatus") == 1 and details.creatureContentOrder == "threat,target,watchers")
    details.unitContentOrder = "threat,watchers,target"
    assert(order.Place("unit", "unitTargeters") == 1 and not order.Move("unit", "unitTargeters", -1))
    details.unitContentOrder, details.creatureContentOrder = "", enemy
    details.guildRank = guildRank
    preview.kit:Release()
    Kind("item")
end

-- 12. True preview: Tooltip details' border color, the hide rules, the ID extras, the cursor, the hover outline.
do
    local card, visibility, ids = preview.card, Suite.Suite.Config("tooltipVisibility"), Suite.Suite.Config("tooltipIDs")
    -- The sample's painted edge. "Tooltip border color" tints Blizzard's edge in the game (TooltipChrome.lua Paint): it
    -- shows with every "Tooltip frame" of the Suite style, and on a card where no frame color of its own covers it.
    local look, edge, painted = preview.skin.DB.theme.tooltipLayout, preview.outline.edges[1], nil
    local palette, frameMode = look.palette, look.borderMode
    local SetColorTexture = edge.SetColorTexture
    edge.SetColorTexture = function(self, r, g, b, a)
        painted = { r, g, b }
        return SetColorTexture(self, r, g, b, a)
    end
    local function Edge(style, mode, choice)
        details.borderColor = choice
        card.SetTypeStyle(Preview.SAMPLES[preview.selected].id, style)
        card.Set("borderMode", mode)
        painted = nil
        Refresh()
        return preview.outline.frame:IsShown() and edge:IsShown() and painted and ("%.2f %.2f %.2f"):format(unpack(painted)) or "none"
    end
    details.enabled = true
    local theme, own = ("%.2f %.2f %.2f"):format(preview.skin.Theme.GetColor("border")), ("%.2f %.2f %.2f"):format(card.BorderColor())
    for _, case in ipairs({ { "item", "0.00 0.44 0.87", 2, 3 }, { "unit", "1.00 0.49 0.04", 3, 2 }, { "creature", "0.80 0.30 0.22", 4, 2 } }) do
        local kind, tint, choice, other = unpack(case)
        local index = Preview.KIND_SAMPLES[kind]
        local id = Preview.SAMPLES[index].id
        local saved = card.TypeStyleChoice(id)
        Kind(id)
        Preview.SelectSample(preview, index, id == "unit")
        for _, mode in ipairs({ "suite", "title", "custom", "native" }) do
            for _, palette in ipairs({ true, false }) do
                look.palette = palette
                local color = Edge("suite", mode, choice)
                assert(color == tint, kind .. ", Suite style, frame " .. mode .. ": the tinted edge is " .. color)
            end
            assert(Edge("suite", mode, other) == "none" and Edge("suite", mode, 1) == "none", kind .. " draws an edge without its tint")
        end
        assert(Edge("custom", "title", choice) == tint and Edge("custom", "native", choice) == tint, kind .. " card lost its border color")
        assert(Edge("custom", "suite", choice) == tint, kind .. " card with the Suite frame: the preview hides the border color the game shows")
        assert(Edge("custom", "custom", choice) == own, kind .. " card: the frame's own color does not win")
        assert(Edge("custom", "suite", 1) == theme and Edge("custom", "native", 1) == "none", kind .. " card: no border color changed the frame")
        card.SetTypeStyle(id, saved)
    end
    -- Only a player has a class: NPC and pet take their reaction color on the frame, on a card's title too, and class
    -- colored names leave theirs alone.
    local classColors = Suite.Suite.Config("tooltipClassColors")
    local colored, unitStyle = classColors.enabled, card.TypeStyleChoice("unit")
    Kind("unit")
    for _, choice in ipairs(Preview.UnitChoices) do
        local creature = choice[1] == "NPC" or choice[1] == "Pet"
        local wanted = creature and "0.00 0.60 0.10" or "1.00 0.49 0.04"
        Preview.SelectSample(preview, choice[2], true)
        classColors.enabled = false
        assert(Edge("suite", "suite", 3) == wanted, choice[1] .. ": wrong border color")
        local plain = ("%.2f %.2f %.2f"):format(preview.compact:GetTextColor())
        classColors.enabled = true
        Refresh()
        local name = ("%.2f %.2f %.2f"):format(preview.compact:GetTextColor())
        assert(name == (creature and plain or wanted), choice[1] .. ": class-colored names paint the name " .. name)
        Edge("custom", "suite", 1)
        name = ("%.2f %.2f %.2f"):format(preview.header.title:GetTextColor())
        assert(name == wanted, choice[1] .. ": the card's title is " .. name)
    end
    classColors.enabled = colored
    card.SetTypeStyle("unit", unitStyle)
    edge.SetColorTexture = SetColorTexture
    details.borderColor = 1
    look.palette, look.borderMode = palette, frameMode
    Kind("item")
    card.SetTypeStyle("item", "suite")
    Refresh()
    visibility.enabled, visibility.showItems, visibility.revealModifier = true, 4, 2
    P.Refresh()
    Refresh()
    assert(preview.frame:GetAlpha() < 1 and (preview.bar.hint or ""):find("Shift", 1, true),
        "a hidden item tooltip is drawn as shown")
    visibility.showItems = 5
    P.Refresh()
    Refresh()
    assert(preview.frame:GetAlpha() < 1 and preview.bar.hint and not preview.bar.hint:find("Shift", 1, true),
        "an item tooltip that never shows names a key")
    visibility.showItems = 3
    P.Refresh()
    Refresh()
    assert(preview.frame:GetAlpha() == 1 and preview.bar.hint == nil, "a tooltip hidden only in combat is dimmed out of combat")
    visibility.showItems = 1
    P.Refresh()
    Refresh()
    assert(preview.frame:GetAlpha() == 1 and preview.bar.hint == nil, "the hide rule stayed after it was turned off")
    ids.enabled, ids.showTempEnchant = true, true
    P.Refresh()
    Refresh()
    local function HasIDLine(label)
        for index, key in pairs(preview.rowSettings) do
            if key == "tooltipIDs" and preview.rows[index][1]:GetText() == P.Tr(label) then return true end
        end
        return false
    end
    assert(HasIDLine("Enchant ID"), "Show temporary enchant ID is on but the Items sample has no Enchant ID line")
    ids.showTempEnchant = false
    -- The currency line belongs to the tab that has its switch, beside the quest and currency IDs.
    ids.showAccountCurrency = true
    local _, tabs = Registry.Setting("tooltipIDs:showAccountCurrency")
    for _, kind in ipairs({ "item", "quest" }) do
        Kind(kind)
        Refresh()
        assert(HasIDLine("Known across characters") == Registry.HasScope(tabs, kind),
            kind .. ": the sample shows the currency line on another tab than its switch")
    end
    ids.showAccountCurrency = false
    Kind("item")
    -- Whether plain text tooltips of buttons follow it is asked beside the general anchor, while that moves tooltips.
    local plain = "tooltipDetails:plainAnchor"
    Kind("all")
    for anchor, usable in ipairs({ false, true, true }) do
        details.anchor = anchor
        P.Refresh()
        Refresh()
        assert(Nav.Reveal(plain, { quiet = true }), "the choice for plain text tooltips is unreachable")
        local row = assert(mod.allSettings.Current(ui).rowByKey[plain], "the choice for plain text tooltips has no row")
        assert(row.widgets[1]:IsEnabled() == usable, "general anchor " .. anchor .. ": the plain text choice is "
            .. (usable and "locked" or "open"))
    end
    Kind("item")
    -- The cursor mode draws the cursor the tooltip follows.
    details.anchor = 2
    P.Refresh()
    assert(Nav.SelectPart("anchor"), "Default position cannot be selected")
    Refresh()
    assert(preview.cursorMarker and preview.cursorMarker:IsShown(), "the cursor mode draws no cursor")
    -- The anchor point at the cursor: one row for the cursor's and the fixed corner, and the preview hangs the
    -- tooltip from that corner. An arrow press moves the tooltip that way, whichever corner it hangs from.
    local function PointRow(rule)
        return P.RuleRow(mod.page, "tooltipDetails", Rows.Rule("tooltipDetails:" .. rule), nil, "point")
    end
    assert(mod.adapter.HostLabels["tooltipDetails:growth"] == mod.adapter.HostLabels["tooltipDetails:cursorPoint"],
        "search lists the Anchor point row twice")
    for _, case in ipairs({ { "all", "default", "anchor", 2, "growth", "cursorPoint", "cursorX", "cursorY" },
        { "item", "uiElement", "uiElementAnchor", 3, "uiElementDirection", "uiElementCursorPoint", "uiElementX", "uiElementY" } }) do
        local kind, source, mode, cursor, fixed, point, xKey, yKey = unpack(case)
        local saved = Suite.CopyValue(details)
        Kind(kind)
        assert(Nav.SelectPart("position"), "the Anchor part cannot be selected")
        Refresh()
        -- A reset or an undo writes the position without its row.
        for _, value in ipairs({ cursor + 1, 1, cursor }) do
            details[mode] = value
            P.Refresh()
            Refresh()
            assert(Current() == "position", "a position " .. value .. " set elsewhere closed the Anchor part")
        end
        -- Every position choice keeps the Anchor part open, also one that takes the preview's handle away.
        local places = PointRow(mode)
        for _, value in ipairs({ cursor, cursor + 1, 1, cursor }) do
            places.set(value)
            Refresh()
            assert(Current() == "position" and preview.positionSource == source, "position " .. value .. " closed the Anchor part")
        end
        local row = PointRow(fixed)
        assert(row.label == P.Tr("Anchor point") and row.get() == 2, "the row does not show the cursor's bottom left corner")
        for choice, corner in ipairs({ { "BOTTOMRIGHT", -1, 1 }, { "BOTTOMLEFT", 1, 1 }, { "TOPRIGHT", -1, -1 }, { "TOPLEFT", 1, -1 } }) do
            row.set(choice)
            Refresh()
            assert(details[point] == choice and details[fixed] == 1, "the cursor's corner overwrote the fixed corner")
            local own, relative, at = preview.cursorMarker:GetPoint(1)
            assert(own == "TOPLEFT" and relative == preview.frame and at == corner[1], "the preview's cursor is not at " .. corner[1])
            local x, y = details[xKey], details[yKey]
            assert(preview.kit:Selected() == preview.anchorSurface and preview.kit:Nudge(3, 2) and details[xKey] == x + 3 * corner[2]
                and details[yKey] == y + 2 * corner[3], "an arrow press moved the tooltip the wrong way at " .. corner[1])
        end
        local fixedKey, pointKey = "tooltipDetails:" .. fixed, "tooltipDetails:" .. point
        assert(Registry.RowId(Registry.Setting(fixedKey), fixedKey) == Registry.RowId(Registry.Setting(pointKey), pointKey),
            "the two corners do not share one row")
        local current, default = Rows.ResetValues(pointKey)
        assert(Rows.Changed(pointKey) and current == 4 and default == 2, "the changed corner has no way back to bottom left")
        assert(Rows.Reset({ fixedKey, pointKey }) and details[point] == 2, "the reset left the cursor's corner")
        details[mode] = cursor + 1
        row.set(4)
        assert(details[fixed] == 4 and details[point] == 2, "the fixed corner overwrote the cursor's corner")
        for key, value in pairs(saved) do details[key] = value end
        P.Refresh()
    end
    -- UX12 E40: the fixed corner moves in MSUF Edit Mode (host toolbar); the preview toolbar has no own mover.
    Kind("all")
    assert(preview.toolbar.actions.move == nil, "All tooltips still has its own Move in Edit Mode")
    details.anchor = 1
    P.Refresh()
    Nav.SelectPart(mod.spec.global)
    Refresh()
    assert(not (preview.cursorMarker and preview.cursorMarker:IsShown()), "the cursor stayed without the cursor mode")
    -- Unit frames while Tooltip details is off: MSUF's own unit-frame tooltip anchor places the sample.
    local hostApi = Suite.HostBridge.UnitFrameTooltipAPI()
    if hostApi then
        local anchor = hostApi.GetUnitFrameTooltipSetting("unitTooltipAnchor")
        hostApi.SetUnitFrameTooltipSetting("unitTooltipAnchor", "CURSOR")
        details.enabled = false
        P.Refresh()
        assert(Nav.Reveal("general.unitTooltipAnchor", { kind = "unit", quiet = true }), "Unit frames cannot be selected")
        P.TooltipPositionPreview.SelectSource(preview, "unitFrame")
        Refresh()
        assert(preview.cursorMarker and preview.cursorMarker:IsShown(), "MSUF's cursor anchor for unit frames draws no cursor")
        local anchorRow = P.TooltipRows.Host(hostApi, "position", P.TooltipRows.hostSpecs[2])
        local savedProvider = hostApi.GetUnitFrameTooltipSetting("unitTooltipProvider")
        local external
        for _, item in ipairs(anchorRow.values) do
            if item.value == "EXTERNAL" then external = item end
        end
        assert(external and external.disabled, "external placement needs a provider gate")
        hostApi.SetUnitFrameTooltipSetting("unitTooltipProvider", "GAME")
        assert(external.disabled() == false, "Blizzard must allow external placement")
        do
            local mode = hostApi.GetUnitFrameTooltipSetting("unitTooltipMode")
            local modifier = hostApi.GetUnitFrameTooltipSetting("unitTooltipModifier")
            local enabled, units, reveal = visibility.enabled, visibility.showUnits, visibility.revealModifier
            local function CheckSource(source, alpha, hint)
                P.TooltipPositionPreview.SelectSource(preview, source)
                local actual, text = preview.frame:GetAlpha(), preview.bar.hint
                assert(preview.anchorEditor and preview.positionSource == source and actual == alpha and text == hint,
                    ("%s preview expected %s/%q, got %s/%q (source %s, editor %s, showUnits %s, revealModifier %s)"):format(
                        source, tostring(alpha), tostring(hint), tostring(actual), tostring(text), tostring(preview.positionSource),
                        tostring(preview.anchorEditor), tostring(visibility.showUnits), tostring(visibility.revealModifier)))
            end
            visibility.enabled, visibility.showUnits = true, 5
            assert(hostApi.SetUnitFrameTooltipSetting("unitTooltipMode", "ALWAYS"))
            Preview.SelectSample(preview, Preview.KIND_SAMPLES.unit, true)
            CheckSource("worldUnit", .35, "Hidden in the game")
            CheckSource("unitFrame", 1, nil)
            visibility.showUnits, visibility.revealModifier = 4, 2
            CheckSource("worldUnit", .35, "Hidden in the game - hold Shift")
            CheckSource("unitFrame", 1, nil)
            visibility.enabled = false
            assert(hostApi.SetUnitFrameTooltipSetting("unitTooltipModifier", "CTRL"))
            for _, provider in ipairs({ "GAME", "MSUF" }) do
                assert(hostApi.SetUnitFrameTooltipSetting("unitTooltipProvider", provider))
                assert(hostApi.SetUnitFrameTooltipSetting("unitTooltipMode", "MODIFIER"))
                CheckSource("unitFrame", .35, "Hidden in the game - hold Ctrl")
                CheckSource("worldUnit", 1, nil)
                assert(hostApi.SetUnitFrameTooltipSetting("unitTooltipMode", "NEVER"))
                CheckSource("unitFrame", .35, "Hidden in the game")
            end
            assert(not P.TooltipPreviewHidden({ positionSource = "unitFrame", anchorEditor = false }, { id = "unit" }),
                "the last position source affected a unit sample outside the position editor")
            visibility.enabled, visibility.showUnits, visibility.revealModifier = enabled, units, reveal
            hostApi.SetUnitFrameTooltipSetting("unitTooltipMode", mode or "ALWAYS")
            hostApi.SetUnitFrameTooltipSetting("unitTooltipModifier", modifier or "ALT")
        end
        hostApi.SetUnitFrameTooltipSetting("unitTooltipProvider", "MSUF")
        assert(external.disabled() and anchorRow.get() == "CURSOR", "the MSUF panel must keep its cursor anchor")
        hostApi.SetUnitFrameTooltipSetting("unitTooltipProvider", "GAME")
        assert(external.disabled() == false, "returning to Blizzard must unlock the same choice")
        hostApi.SetUnitFrameTooltipSetting("unitTooltipProvider", savedProvider or "GAME")
        if P.supportsDropdownPreview then
            anchorRow.previewSample("FIXED")
            assert(not preview.cursorMarker:IsShown() and anchorRow.get() == "CURSOR", "host anchor trial failed")
            anchorRow.previewSample(nil)
            assert(preview.cursorMarker:IsShown(), "cursor not restored on leave")
            local provider = P.TooltipRows.Host(hostApi, "position", P.TooltipRows.hostSpecs[1])
            local saved = provider.get()
            provider.previewSample("MSUF")
            assert(preview.usesPanel and provider.get() == saved)
            -- MSUF's own panel takes the class color on the name only (TooltipClassColors.lua through the panel view).
            local classColors = Suite.Suite.Config("tooltipClassColors")
            local colored = classColors.enabled
            classColors.enabled = true
            Refresh()
            local name = preview.header.title:IsShown() and preview.header.title or preview.compact
            assert(("%.2f %.2f %.2f"):format(name:GetTextColor()) == "1.00 0.49 0.04", "the MSUF panel sample hides the class color")
            classColors.enabled = colored
            Refresh()
            provider.previewSample("GAME")
            assert(not preview.usesPanel and provider.get() == saved)
            provider.previewSample(nil)
            assert(preview.usesPanel == (saved == "MSUF"))
        end
        hostApi.SetUnitFrameTooltipSetting("unitTooltipAnchor", anchor or "EXTERNAL")
        details.enabled = true
        P.Refresh()
        Nav.SelectPart(mod.spec.global)
        Kind("item")
        Refresh()
    end
    -- A part hovered in the list outlines its element.
    card.SetTypeStyle("item", "custom")
    Refresh()
    adapter.Hover(ui, "header", true)
    local edges = preview.handles.header._suitePreviewSelectionEdges
    assert(edges and edges[1]:IsShown(), "hovering the Header part does not outline it in the preview")
    adapter.Hover(ui, "header", false)
    assert(not edges[1]:IsShown(), "the hover outline stayed")
end
-- 13. Colors (owner rule 1): a card color has no row; the part's ::: opens exactly its colors with
-- a working get/set, and a search hit on the color lands on the :::.
do
    Kind("item")
    local key = "skin:theme.tooltipLayout.borderColor"
    local rule = assert(Rows.Rule(key), "the border color has no rule")
    assert(rule.color == true, "the border color is not marked as a color")
    assert(not Rows.Rule("skin:theme.tooltipLayout.tint").color, "the title color switch is marked as a color")
    assert(Registry.RowId(Registry.Setting(key), key) == nil, "the border color still has a row")
    local border = Registry.Part("border")
    local rules, _, extra = adapter.Colors(border, "all")
    assert(rules and #rules == 0 and extra, "the Border part offers no colors")
    local targets = extra()
    assert(#targets == 1 and targets[1].label == P.Tr("Tooltip frame color"), "the Border ::: does not hold exactly the frame color")
    local r, g, b = targets[1].get()
    assert(targets[1].set(.1, .2, .3, 1) ~= false, "the frame color cannot be set from the :::")
    local nr, ng, nb = targets[1].get()
    assert(math.abs(nr - .1) < .01 and math.abs(ng - .2) < .01 and math.abs(nb - .3) < .01, "the frame color did not change")
    targets[1].set(r, g, b, 1)
    local flashed, Flash = nil, P.EditorChips.Flash
    P.EditorChips.Flash = function(_, id) flashed = id return true end
    assert(Nav.Reveal(key) and Current() == "border", "a search hit on the frame color did not open the Border part")
    P.EditorChips.Flash = Flash
    assert(flashed == "colors", "a search hit on the frame color did not land on the :::")
    for _, part in ipairs(Registry.Parts()) do
        for _, kind in ipairs(Registry.KINDS) do
            for _, group in ipairs(Registry.GroupsFor(part, kind)) do
                for _, setting in ipairs(Registry.SettingsFor(part, group, kind)) do
                    local found = Rows.Rule(setting)
                    if found and found._tooltipCard and P.TooltipRows.colorFields[found._tooltipCard] then
                        assert(found.color and Registry.RowId(Registry.Setting(setting), setting) == nil, setting .. " still has a row")
                    end
                end
            end
        end
    end
end

-- 14. Every element of every sample selects its part on a click (the inspector follows; no "Open settings").
do
    details.enabled = true
    preview.card.SetTypeStyle("item", "custom")
    preview.card.SetTypeStyle("unit", "custom")
    preview.card.Set("unitHealth", "show")
    P.Refresh()
    local clicked = 0
    for _, kind in ipairs({ "item", "spell", "unit", "creature", "quest", "loot" }) do
        Kind(kind)
        Refresh()
        for _, handle in ipairs(preview.kit.list) do
            if handle:IsVisible() and handle:IsMouseEnabled() and handle ~= preview.anchorSurface then
                preview.kit:Release()
                handle:GetScript("OnClick")(handle, "LeftButton")
                mw:RunTimers(200)
                local part = Current()
                assert(part and part ~= mod.spec.global and Registry.Part(part),
                    kind .. ": a click on " .. tostring(handle.spec and handle.spec[2]) .. " selected no part")
                clicked = clicked + 1
            end
        end
    end
    assert(clicked > 20, "too few preview elements were clicked: " .. clicked)
    preview.kit:Release()
    Kind("item")
end
-- 15. Another module's setting shows its changed marker against that module's Look and resets there.
do
    local ids = Suite.Suite.Config("tooltipIDs")
    local key = "tooltipIDs:showQuestCurrency"
    local default = P.catalog.tooltipIDs.rules.showQuestCurrency.default
    ids.enabled = true
    P.Set("tooltipIDs", "showQuestCurrency", not default)
    assert(Rows.Changed(key) and Rows.LookValue(key) == default, "a changed Tooltip IDs setting shows no changed marker")
    assert(Rows.Reset({ key }) and P.Get("tooltipIDs", "showQuestCurrency") == default and not Rows.Changed(key),
        "the reset did not give the Tooltip IDs setting its Look value back")
    local entries, history = 0, M.RunWithHistory
    M.RunWithHistory = function(...)
        if not M.IsHistoryCapturing() then entries = entries + 1 end
        return history(...)
    end
    assert(Rows.Reset({ key, "tooltipDetails:target" }))
    M.RunWithHistory = history
    assert(entries == 1, "resetting a line list opened separate history steps per module")
end
-- 16. The toolbar's layer shortcut (two stacked squares, never three dots): off without a selection;
-- with one it opens the shared layer popup listing the parts stacked with it as fixed, and a row
-- selects its part.
do
    Kind("item")
    -- The title stays on Items (the frame is on every tab), so the Items sample shows (14. left another one up).
    P.TooltipPreview.SelectSample(preview, P.TooltipPreview.KIND_SAMPLES.item)
    preview.card.SetTypeStyle("item", "custom")
    Refresh()
    local layerShortcut = P.HM.LayerShortcut
    local modernBar, zoom = preview.toolbar, preview.viewZoom
    local button = assert(modernBar.actions.layer)
    if layerShortcut then
        assert(not button:IsShown(), "the modern host offers a layer editor for fixed tooltip parts")
        P.HM.LayerShortcut = nil
        P.TooltipPreviewTools.Build(preview)
        button = assert(preview.toolbar.actions.layer, "the legacy toolbar has no stack picker")
    end
    preview.kit:Release()
    Refresh()
    assert(not button:IsEnabled(), "the layer shortcut is on without a selected element")
    assert(Nav.SelectPart("title") and preview.kit:Selected() == preview.handles.title, "the title is not selected")
    Refresh()
    assert(button:IsShown() and button:IsEnabled(), "the layer shortcut is off with a selected element")
    local opened, Open = nil, P.PreviewLayerMenu.Open
    P.PreviewLayerMenu.Open = function(owner, opts) opened = { owner = owner, opts = opts } return true end
    button:GetScript("OnClick")(button, "LeftButton")
    P.PreviewLayerMenu.Open = Open
    assert(opened and opened.owner == button and opened.opts.selected == preview.handles.title,
        "the layer shortcut did not open the layer popup for the selected element")
    local plan, header = P.PreviewLayerMenu.Plan(opened.opts), false
    for _, row in ipairs(plan.rows) do
        assert(row.fixed, "a tooltip part is listed as movable in the layer popup")
        if row.handle == preview.handles.header then header = true end
    end
    assert(header and plan.front == nil and plan.back == nil, "the title's layer popup does not list the header under it")
    assert(P.PreviewLayerMenu.Open(button, opened.opts), "the shared layer popup did not open")
    opened.opts.select(preview.handles.header)
    Refresh()
    assert(Current() == "header", "a row of the layer popup did not select its part")
    if layerShortcut then
        P.HM.LayerShortcut = layerShortcut
        preview.toolbar:Hide()
        preview.toolbar, preview.viewZoom = modernBar, zoom
    end
    preview.kit:Release()
end
-- 16. Two-way selection (owner, 2026-12-01): a click on a preview element opens its part in the
-- inspector and the parts list; a list click selects the part's element (tools/tests/editor_shell_hooks.lua).
do
    local Hooks = dofile(root .. "/tools/tests/editor_shell_hooks.lua")
    local failures, panel = {}, ui.elementPanel
    local function Fail(ok, message)
        if not ok then failures[#failures + 1] = message end
        return ok
    end
    local function RowOf(key)
        for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
    end
    local registry = mod.registry
    local picked = Hooks.SyncCheck({ mod = mod, ui = ui, Nav = mod.nav, Registry = registry, P = P, mw = mw, Check = Fail,
        scopes = registry.Scopes(), global = registry.Part(mod.spec.global), RowOf = RowOf,
        SetScope = function(scope)
            Kind(scope)
            Refresh()
        end,
        Click = function(button) button:GetScript("OnClick")(button, "LeftButton") end }, Hooks.SYNC.tooltipAppearance)
    assert(#failures == 0, table.concat(failures, "\n"))
    assert(picked and picked > 20, "the two-way selection clicked too few elements")
    preview.kit:Release()
    Kind("item")
end
-- 17. Maximize, then Restore: Maximize builds a second copy of the page, Restore shows the first again. A list
-- pick selects the element in the copy on screen, not in the hidden copy.
do
    local state = M.frame._msuf2WindowState
    local function Reopen(to)
        M.frame._msuf2WindowState = to
        assert(M.SelectPage("home") and M.SelectPage("suite_tooltips"), "could not reopen the page " .. to)
        mw:RunTimers(200)
    end
    -- The client shows children before their parent.
    local function FireShown(frame)
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then FireShown(child) end
        end
        MenuWorld.FireScript(frame, "OnShow")
    end
    local function Copy(frame, other)
        local theirs = {}
        while other do
            theirs[other] = true
            other = other:GetParent()
        end
        while frame:GetParent() and not theirs[frame:GetParent()] do frame = frame:GetParent() end
        return frame
    end
    local function Picks(shown, hidden, step)
        assert(Nav.SelectPart("title", { show = true, view = true }), "the title cannot be selected after " .. step)
        assert(shown.kit:Selected() == shown.handles.title and hidden.kit:Selected() ~= hidden.handles.title,
            "after " .. step .. " a list pick does not select the title in the copy on screen")
        Nav.SelectPart(mod.spec.global)
    end
    Kind("unit")
    Reopen("maximized")
    local second = Page.preview
    assert(second and second ~= preview, "fixture: maximize did not build its own preview")
    FireShown(Copy(second.root, preview.root))
    assert(Preview.KindOf(Preview.SAMPLES[second.selected]) == "unit", "Maximize lost the Units sample")
    assert(Nav.SelectPart("health", { show = true, view = true }) and second.kit:Selected() == second.handles.health,
        "after Maximize on Units a list pick does not select the health bar")
    Kind("spell")
    Picks(second, preview, "Maximize")
    Reopen("normal")
    FireShown(Copy(preview.root, second.root))
    assert(Page.ui == ui and Page.preview == preview, "after Restore the Tooltips page drives the hidden maximized copy")
    assert(Preview.KindOf(Preview.SAMPLES[preview.selected]) == "spell", "Restore lost the Spells sample")
    Picks(preview, second, "Restore")
    Kind("item")
    M.frame._msuf2WindowState = state
end
-- UX12 (Tooltips review): E6, E13, E14, E15, E16 as the player meets them.
do
    -- E6: a row that needs another tooltip module's switch ("tooltipDetails:enabled=true") says so in a visible line
    -- (a row behind one of that module's own settings greys through its catalog's enableKey / requiresChoice).
    for _, part in ipairs(Registry.Parts()) do
        for _, kind in ipairs(Registry.KINDS) do
            for _, group in ipairs(Registry.GroupsFor(part, kind)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, kind)) do
                    local record = Registry.Setting(key)
                    if type(record.requires) == "string" and record.requires:find("^tooltip%a+:enabled=") then
                        assert(record.hint and Registry.Hint(record.hint), "E6: " .. key .. " greys without a visible reason")
                    end
                end
            end
        end
    end
    -- A placement choice that only one Position uses ("tooltipDetails:uiElementAnchor=4") greys under every other one.
    local saved, checked = Suite.CopyValue(details), 0
    details.enabled = true
    for _, part in ipairs(Registry.Parts()) do
        for _, kind in ipairs(Registry.KINDS) do
            for _, group in ipairs(Registry.GroupsFor(part, kind)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, kind)) do
                    local requires = Registry.Setting(key).requires
                    local mode, wanted = (requires or ""):match("^tooltipDetails:(%a+)=([%d|]+)$")
                    for value in ipairs(mode and P.catalog.tooltipDetails.rules[mode].choices or {}) do
                        details[mode] = value
                        assert(P.RuleEnabled("tooltipDetails", Rows.Rule(key)) == (("|" .. wanted .. "|"):find("|" .. value .. "|", 1, true) ~= nil),
                            "E6: " .. key .. " does not follow " .. requires .. " at " .. value)
                        checked = checked + 1
                    end
                end
            end
        end
    end
    assert(checked > 0, "E6: no placement choice was checked")
    for key, value in pairs(saved) do details[key] = value end
    assert(P.catalog.tooltipIDs.rules.idModifier.label == "Key for tooltip IDs",
        "E6: the ID key does not say what it reveals")
    -- E13: the Resource bar's switch is the parts list's switch only (no second "Resource bar" row in Basics).
    local power = Registry.Setting("skin:theme.tooltipLayout.unitPower")
    assert(power and power.noControl and not power.basics, "E13: the Resource bar is still a row of its own part")
    -- E14: the inherit choice of the border colors says what it follows.
    assert(P.catalog.tooltipDetails.rules.borderColor.choices[1] == "Same as Tooltip frame",
        "E14: Tooltip border color still offers a bare \"Keep\"")
    -- E15: MSUF's unit-frame tooltip position greys while Tooltip details and anchor places the tooltips.
    local anchor = Rows.Rule("general.unitTooltipAnchor")
    if anchor then
        local enabled = details.enabled
        details.enabled = true
        local open, why = P.RuleEnabled("tooltipAppearance", anchor, nil, true)
        assert(open == false and why == P.Tr("Set in \"%s\""):format(P.Tr("Position")),
            "E15: the unit-frame tooltip position stays editable while the Suite places every tooltip")
        details.enabled = false
        assert(P.RuleEnabled("tooltipAppearance", anchor, nil, true), "E15: the position greys without Tooltip details")
        details.enabled = enabled
    end
    -- E17: the key to hold greys while no choice asks for a key, and says which choice does; MSUF's own key too.
    do
        local HELD = P.Tr("Works only while a choice above asks for a held key.")
        local visibility = Suite.Suite.Config("tooltipVisibility")
        local before = {}
        for name, value in pairs(visibility) do before[name] = value end
        local revealKey = Rows.Rule("tooltipVisibility:revealModifier")
        visibility.enabled = true
        for _, shows in ipairs({ "showItems", "showSpells", "showUnits" }) do
            visibility.showItems, visibility.showSpells, visibility.showUnits = 1, 1, 1
            for choice, needsKey in ipairs({ false, false, true, true, false }) do
                visibility[shows] = choice
                local open, why = P.RuleEnabled("tooltipAppearance", revealKey, nil, true)
                assert((open == true) == needsKey, "E17: wrong key row for " .. shows .. " " .. choice)
                assert(needsKey or why == HELD, "E17: the greyed key row gives no reason")
            end
        end
        for name, value in pairs(before) do visibility[name] = value end
        -- Every choice of every kind undoes to the one before it and resets to Always.
        visibility.enabled, visibility.showItems, visibility.showSpells, visibility.showUnits = true, 1, 1, 1
        for _, shows in ipairs({ "showItems", "showSpells", "showUnits" }) do
            for choice = 2, 5 do
                local state = P.CaptureHistoryState()
                assert(P.Set("tooltipVisibility", shows, choice) and P.Get("tooltipVisibility", shows) == choice
                    and Rows.Changed("tooltipVisibility:" .. shows), "E17: the choice was not written")
                local chosen = P.CaptureHistoryState()
                assert(P.RestoreHistoryState(state) and P.Get("tooltipVisibility", shows) == 1, "E17: undo kept the choice")
                assert(P.RestoreHistoryState(chosen) and P.Get("tooltipVisibility", shows) == choice, "E17: redo lost the choice")
                assert(Rows.Reset({ "tooltipVisibility:" .. shows }) and P.Get("tooltipVisibility", shows) == 1
                    and not Rows.Changed("tooltipVisibility:" .. shows), "E17: reset did not return to Always")
            end
        end
        visibility = Suite.Suite.Config("tooltipVisibility")
        for name, value in pairs(before) do visibility[name] = value end
        details = P.S.Config("tooltipDetails")
        local host, hostKey = Suite.HostBridge.UnitFrameTooltipAPI(), Rows.Rule("general.unitTooltipModifier")
        if host then
            local mode = host.GetUnitFrameTooltipSetting("unitTooltipMode")
            local known = host.AcceptsUnitFrameTooltipSetting ~= nil
            local offered = {}
            for _, choice in ipairs(P.TooltipRows.Host(host, "position", P.TooltipRows.hostSpecs[3]).values) do
                offered[choice.value] = choice.text
            end
            assert((offered.COMBAT_MODIFIER ~= nil) == known and offered.MODIFIER and offered.NEVER and offered.OOC,
                "E17: MSUF's choices do not match the installed MSUF")
            for value, needsKey in pairs({ ALWAYS = false, OOC = false, MODIFIER = true, NEVER = false,
                COMBAT_MODIFIER = known or nil }) do
                assert(host.SetUnitFrameTooltipSetting("unitTooltipMode", value), value)
                local open, why = P.RuleEnabled("tooltipAppearance", hostKey, nil, true)
                assert((open == true) == needsKey, "E17: wrong MSUF key row for " .. value)
                assert(needsKey or why == HELD, "E17: MSUF's greyed key row gives no reason")
            end
            host.SetUnitFrameTooltipSetting("unitTooltipMode", mode)
        end
    end
    -- E16: a part whose rows reach other kinds names all of them ("Items and Spells"), not only shared ones.
    local spells, named = P.Tr(mod.spec.scopeLabels.spell), false
    for _, part in ipairs(Registry.Parts()) do
        local text = adapter.AppliesText(part, "item")
        assert(not text or not text:find(" + ", 1, true), "E16: Applies to still joins kinds with +")
        named = named or text ~= nil and text:find(spells, 1, true) ~= nil
    end
    assert(named, "E16: no Items part says its settings reach Spells too")
end
-- Player / Unit Tooltip Shift-click multi-select: grouping health + power + title,
-- rider protection for healthText on health, outlines preserved, parts-list GroupHandle,
-- arrow-key nudge, single undo step, and non-2D handles excluded.
do
    Kind("unit")
    assert(P.TooltipsKeys.SetCard("unitStyle", "custom") ~= false)
    assert(P.TooltipsKeys.SetCard("unitHealth", "show") ~= false)
    assert(P.TooltipsKeys.SetCard("unitPower", true) ~= false)
    assert(P.TooltipsKeys.SetCard("unitHealthTextFormat", "value") ~= false)
    preview.card.Set("unitBarsFit", false)
    assert(P.TooltipsKeys.SetCard("unitHealthX", 0) ~= false and P.TooltipsKeys.SetCard("unitHealthY", 0) ~= false)
    assert(P.TooltipsKeys.SetCard("unitPowerX", 0) ~= false and P.TooltipsKeys.SetCard("unitPowerY", 0) ~= false)
    assert(P.TooltipsKeys.SetCard("unitHealthTextX", 2) ~= false and P.TooltipsKeys.SetCard("unitHealthTextY", 1) ~= false)
    assert(preview.card.SetOffsets(0, 0, "unit") ~= false)
    Refresh()
    local hHealth = assert(preview.handles.health)
    local hPower = assert(preview.handles.power)
    local hText = assert(preview.handles.healthText)
    local hTitle = assert(preview.handles.title)
    local hHeader = assert(preview.handles.header)
    assert(hHealth:IsVisible() and hPower:IsVisible() and hText:IsVisible() and hTitle:IsVisible(),
        "player tooltip multi-select: expected health, power, healthText and title handles visible")
    assert(preview.groupHint and preview.groupHint:IsShown(), "player tooltip multi-select: missing multi-select hint")

    -- Parts list Shift-click hook resolves all four 2D movable handles.
    for partKey, expectedHandle in pairs({ health = hHealth, power = hPower, healthText = hText, title = hTitle }) do
        local k, h = adapter.GroupHandle(ui, partKey)
        assert(k == preview.kit and h == expectedHandle, "player tooltip multi-select: GroupHandle mismatch for " .. partKey)
    end

    -- Health + Power: both outlined, nudge moves both in one undo step.
    preview.kit:Select(hHealth)
    assert(preview.kit:Toggle(hPower), "player tooltip multi-select: failed to group health + power")
    assert(preview.kit:Grouped(hHealth) and preview.kit:Grouped(hPower), "player tooltip multi-select: health + power not grouped")
    assert(hHealth._suitePreviewSelectionEdges and hHealth._suitePreviewSelectionEdges.shown
        and hPower._suitePreviewSelectionEdges and hPower._suitePreviewSelectionEdges.shown,
        "player tooltip multi-select: outline dropped on grouped member")
    assert(M.SyncExternalHistoryState())
    assert(preview.kit:Nudge(6, -4), "player tooltip multi-select: nudge refused for health + power")
    Refresh()
    assert(preview.card.Setting("unitHealthX") == 6 and preview.card.Setting("unitHealthY") == -4
        and preview.card.Setting("unitPowerX") == 6 and preview.card.Setting("unitPowerY") == -4,
        "player tooltip multi-select: nudge did not move both health and power")

    -- Health + Health text: healthText rides on health and must NOT double-move.
    preview.kit:Ungroup()
    preview.kit:Select(hHealth)
    assert(preview.kit:Toggle(hText), "player tooltip multi-select: failed to group health + healthText")
    assert(preview.kit:Nudge(5, -3), "player tooltip multi-select: nudge refused for health + healthText")
    Refresh()
    assert(preview.card.Setting("unitHealthX") == 11 and preview.card.Setting("unitHealthY") == -7,
        "player tooltip multi-select: health did not move with rider")
    assert(preview.card.Setting("unitHealthTextX") == 2 and preview.card.Setting("unitHealthTextY") == 1,
        "player tooltip multi-select: healthText double-moved while riding on health")

    -- Title + Health + Power: all three move together via live drag; scalar header stays excluded.
    preview.kit:Ungroup()
    preview.kit:Select(hTitle)
    assert(preview.kit:Toggle(hHealth) and preview.kit:Toggle(hPower),
        "player tooltip multi-select: failed to group title + health + power")
    assert(not preview.kit:Toggle(hHeader), "player tooltip multi-select: scalar header handle should not join group")
    local startTitleX, startTitleY = preview.card.Setting("x"), preview.card.Setting("y")
    local origCursor, origDown, origSnap = env.GetCursorPosition, env.IsMouseButtonDown, P.PreviewSnap.Enabled()
    P.PreviewSnap.SetEnabled(false)
    local cx, cy, held = 200, 200, true
    env.GetCursorPosition = function() return cx, cy end
    env.IsMouseButtonDown = function() return held end
    local scale = hTitle:GetEffectiveScale()
    local _, _, _, titleStartX, titleStartY = preview.header.title:GetPoint(1)
    hTitle:GetScript("OnMouseDown")(hTitle, "LeftButton")
    cx, cy = 200 + 8 * scale, 200 + 4 * scale
    local upd = hTitle:GetScript("OnUpdate")
    if upd then upd(hTitle, 0.016) end
    local _, _, _, titleLiveX, titleLiveY = preview.header.title:GetPoint(1)
    assert(titleLiveX == (titleStartX or 0) + 8 and titleLiveY == (titleStartY or 0) + 4,
        "player tooltip multi-select: live drag did not move title target")
    held = false
    hTitle:GetScript("OnMouseUp")(hTitle, "LeftButton")
    Refresh()
    assert(preview.card.Setting("x") == startTitleX + 8 and preview.card.Setting("y") == startTitleY + 4
        and preview.card.Setting("unitHealthX") == 19 and preview.card.Setting("unitHealthY") == -3
        and preview.card.Setting("unitPowerX") == 14 and preview.card.Setting("unitPowerY") == 0,
        "player tooltip multi-select: drag did not commit title + health + power together")
    assert(preview.dragSize == nil, "player tooltip multi-select: drag state leaked")
    preview.kit:Ungroup()

    -- Fit owns the bar edges. Keep each free X through exact input, mixed moves and a drag.
    local card, kit, bar = preview.card, preview.kit, preview.selection
    local _, limit = card.Range("unitPowerX")
    card.SetUnitBarOffsets("unitPower", limit, 0)
    card.Set("unitBarsFit", true)
    Refresh()
    local function Enter(edit, value)
        MenuWorld.FireScript(edit, "OnEditFocusGained")
        edit:SetText(tostring(value))
        MenuWorld.FireScript(edit, "OnEnterPressed")
    end
    for handle, prefix in pairs({ [hHealth] = "unitHealth", [hPower] = "unitPower" }) do
        kit:Select(handle)
        local x = card.Setting(prefix .. "X")
        Enter(bar.editX, 27)
        Enter(bar.editY, -5)
        assert(card.Setting(prefix .. "X") == x and card.Setting(prefix .. "Y") == -5, prefix .. " fitted exact offsets")
        assert(not bar.editX:IsVisible() and bar.editY:IsVisible(), prefix .. " fitted axes")
        assert(not kit:Nudge(3, 0) and card.Setting(prefix .. "X") == x, prefix .. " accepted a horizontal step")
    end
    kit:Select(hTitle)
    assert(kit:Toggle(hHealth) and kit:Toggle(hPower) and kit:Toggle(hText))
    assert(bar.editX:IsVisible() and kit:Nudge(3, -1), "fitted bars blocked the other members")
    Refresh()
    assert(card.Setting("x") == startTitleX + 11 and card.Setting("unitHealthTextX") == 5
        and card.Setting("unitHealthTextY") == 1, "text must ride only the fitted health bar's Y")
    assert(card.Setting("unitHealthX") == 19 and card.Setting("unitPowerX") == limit
        and card.Setting("unitHealthY") == -6 and card.Setting("unitPowerY") == -6, "fitted group offsets")
    kit:Ungroup()
    kit:Select(hHealth)
    cx, cy, held = 200, 200, true
    scale = hHealth:GetEffectiveScale()
    MenuWorld.FireScript(hHealth, "OnMouseDown", "LeftButton")
    cx, cy = cx + 7 * scale, cy + 4 * scale
    MenuWorld.FireScript(hHealth, "OnUpdate", 0.016)
    local shape = preview.vitals.healthShape
    assert(shape.x == 19 and shape.y == -2, "fitted drag changed the free X in the preview")
    held = false
    MenuWorld.FireScript(hHealth, "OnMouseUp", "LeftButton")
    env.GetCursorPosition, env.IsMouseButtonDown = origCursor, origDown
    P.PreviewSnap.SetEnabled(origSnap)
    local combat = env.UnitAffectingCombat
    env.UnitAffectingCombat = function() return true end
    assert(not kit:Nudge(1, 1), "a fitted bar moved at combat start")
    env.UnitAffectingCombat = combat
    kit:Select(hPower)
    MenuWorld.FireScript(bar.resetButton, "OnClick")
    assert(card.Setting("unitPowerX") == limit and card.Setting("unitPowerY") == 0, "fitted reset lost the free X")
    kit:Select(hHealth)
    card.Set("unitBarsFit", false)
    Refresh()
    assert(bar.editX:IsVisible() and (shape.left + shape.right) / 2 == 19 and card.Setting("unitHealthY") == -2
        and card.Setting("unitPowerX") == limit, "Fit off did not restore the free positions")
    Enter(bar.editX, 12)
    assert(card.Setting("unitHealthX") == 12, "free X remained locked")

    -- A fitted Y edit must never normalize the saved free coordinate.
    for _, row in ipairs({ { hHealth, "unitHealth", 12.75, shape }, { hPower, "unitPower", -12.75, preview.vitals.powerShape } }) do
        local handle, prefix, saved, drawn = unpack(row)
        local x, y = prefix .. "X", prefix .. "Y"
        assert(P.TooltipsKeys.SetCard(x, saved) ~= false)
        card.Set("unitBarsFit", true)
        Refresh()
        kit:Select(handle)
        local start, top = card.Setting(y), drawn.top
        assert(card.Setting(x) == saved and kit:Nudge(0, -1))
        Refresh()
        assert(card.Setting(x) == saved and card.Setting(y) == start - 1 and drawn.top == top - 1,
            prefix .. " fitted Y step changed free X or did not repaint")
        local _, high = card.Range(y)
        Enter(bar.editY, high + 10)
        assert(card.Setting(y) == high and card.Setting(x) == saved, prefix .. " fitted Y limit")
        MenuWorld.FireScript(bar.resetButton, "OnClick")
        card.Set("unitBarsFit", false)
        Refresh()
        assert(card.Setting(y) == 0 and card.Setting(x) == saved and (drawn.left + drawn.right) / 2 == saved,
            prefix .. " lost fractional free X after reset")
    end
end
-- Undo also schedules unrelated host refreshes, so exercise its history after the preview timers.
do
    assert(P.RestoreHistoryState(inherited))
    local health, configured = Registry.Part("health"), P.S.Config("tooltipAppearance").configured
    assert(M.SyncExternalHistoryState())
    assert(Rows.SetPresence(health, "unit", false) and Rows.SetPresence(health, "unit", true))
    assert(P.TooltipsKeys.SetCard("unitHealth", "show") ~= false and preview.card.Setting("unitHealth") == "show")
    assert(Rows.SetPresence(health, "unit", false))
    assert(M.Undo() and M.Undo() and M.Undo() and preview.card.Setting("unitHealth") == "hide")
    local restored = P.S.Config("tooltipAppearance")
    assert(Rows.SetPresence(health, "unit", true) and restored.tooltipLayout.unitHealth == nil
        and restored.configured == configured, "a later Custom choice replaced the earlier hidden bar's inherited mode")
end
print("ok suite_tooltips_basics_view_contract " .. flavor)
