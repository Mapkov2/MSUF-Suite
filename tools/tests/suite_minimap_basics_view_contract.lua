-- The Minimap page on the editor shell (pattern v2, Menu/EditorShell.lua), on the real
-- host: Parts | Preview | Inspector. Basics hold at most eight settings and never a
-- preview-edited one; the list's switch edits the profile (- and +, one undo step, a
-- choice keeps its mode); a part another setting keeps off names it; the preview follows
-- the editor (selection memory, Escape, geometry keys). Replaces the accordion Basics view.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true,
    beforeCore = function(world)
        world.widgets.Methods.SetParent = function(self, parent)
            if self.parent == parent then return end
            if self.parent then
                for _, list in ipairs({ self.parent.children, self.parent.regions }) do
                    for i = #list, 1, -1 do if list[i] == self then table.remove(list, i) end end
                end
            end
            self.parent = parent
            if parent then
                local kind = self:GetObjectType()
                local list = (kind == "Texture" or kind == "FontString") and parent.regions or parent.children
                list[#list + 1] = self
            end
        end
        -- The sticky headers learn their sizes from OnSizeChanged, as in the client.
        for _, name in ipairs({ "SetSize", "SetWidth", "SetHeight" }) do
            local setter = world.widgets.Methods[name]
            world.widgets.Methods[name] = function(self, ...)
                local w, h = self:GetWidth(), self:GetHeight()
                setter(self, ...)
                if (self._msuf2ControlKind == "segment" or self._msuf2StickyPageHeaderRecord)
                    and (self:GetWidth() ~= w or self:GetHeight() ~= h) then
                    MenuWorld.FireScript(self, "OnSizeChanged", self:GetWidth(), self:GetHeight())
                end
            end
        end
    end })
local env, M, world = mw.env, mw.M, mw.world
for name, method in pairs({
    ClearTextureSlice = function(self) self.textureSliceMargins, self.textureSliceMode = nil, nil end,
    SetVertexOffset = function(self, index, x, y) self.vertexOffsets = self.vertexOffsets or {}; self.vertexOffsets[index] = { x, y } end,
    GetUnboundedStringWidth = function(self) return self:GetStringWidth() end,
    SetTextHeight = function(self, value) self.textHeight = value end,
    SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end,
    -- The artwork's turn (MinimapStyle Rotate) on the world's animations.
    SetOrigin = function(self, point, x, y) self.origin = { point, x, y } end,
    SetDegrees = function(self, degrees) self.degrees = degrees end,
}) do
    if world.widgets.Methods[name] == nil then world.widgets.Methods[name] = method end
end
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetActiveSpecGroup = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil return loaded, loaded end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
env.GameTooltip = { SetOwner = function() end, SetText = function() end, AddLine = function() end, Show = function() end,
    Hide = function() end, IsOwned = function() return false end }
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
local config = Suite.Suite.Config("minimap")
config.enabled = true
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
Support.InstallEditorLoader(env.C_AddOns, Load)
local searchContext
do
    local register = M.RegisterSearchProvider
    M.RegisterSearchProvider = function(name, collect, changed, ...)
        if name == "MSUF_Suite" then searchContext = changed end
        return register(name, collect, changed, ...)
    end
    Load("MSUF_Suite_Options", P)
    M.RegisterSearchProvider = register
end
M.GetContentMetrics = function() return 1300, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
local PAGE, ID = "suite_minimap", "minimap"
local Tr = P.Tr
-- The Basics view and the part rows are the shell of a page without homes: Minimap opens its homes and its Looks tab
-- (suite_minimap_homes_contract.lua, suite_minimap_looks_contract.lua), so this checks that engine with the homes
-- off, on the Minimap tab.
P.EditorShell.Module(ID).spec.homes = nil
Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_MinimapTab").tab = "minimap"
assert(M.SelectPage(PAGE), "could not open Minimap settings")
mw:RunTimers(1000)
local entry = assert(M.cache[PAGE], "the page was not built")
local ctx = entry.context
local mod = P.EditorRegistry.Module(ID)
local Registry, Nav = mod.registry, mod.nav
local ui = assert(Nav.ui, "the page is not on the editor shell")
local preview = assert(ctx.minimapPreview, "the page has no preview")
local panel = assert(ui.elementPanel, "the page has no parts list")
local model, retail = panel.model, flavor ~= "Forever"
assert(ctx.suiteWorkspace == nil and ctx.minimapSections == nil, "the accordion page is still built")
ui.body:SetSize(1300, 640)
ui:Layout()
local function Refresh() preview.Paint() mw:RunTimers(1000) ui:Paint() end
local function Part()
    local _, shown = Nav.Current()
    local item = Nav.ui.checklistItem
    if item then assert(item.checklistParent.key == shown) end
    return item and item.key or shown
end
local function Row(key)
    for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
end

-- 1. At most eight basic controls. The host sets the row threshold for tabs.
local splitRows = M.EditorShell and M.EditorShell.BasicLimit or 12
local splitParts = 0
for _, part in ipairs(Registry.PartsFor()) do
    local count = 0
    for _, group in ipairs(Registry.GroupsFor(part)) do
        for _, key in ipairs(Registry.SettingsFor(part, group)) do
            local record = Registry.Setting(key)
            -- A preview-edited basic shows in the Basics' geometry line, never as a control.
            if record.basics and not Registry.PreviewEdited(record) then count = count + 1 end
        end
    end
    assert(count <= 8, part.key .. " has " .. count .. " basics")
    assert(Nav.SelectPart(part.key, { tab = "basics" }), "could not select " .. part.key)
    local _, current, tab = Nav.Current()
    local shown = part.checklistParent or part
    if part.checklistParent then assert(ui.checklistItem == part, "unmarked checklist item " .. part.key) end
    local split = mod.inspector.Split(ui, shown)
    if split then splitParts = splitParts + 1 end
    assert(current == shown.key and tab == (split and "basics" or "all"), "the list did not open " .. part.key
        .. (split and " on its Basics" or " as one settings page") .. " (" .. tostring(tab) .. ")")
    assert(part.checklistParent or split == (Registry.Count(part) > splitRows and count > 0) or Registry.Count(part) > splitRows,
        part.key .. ": tabs although it has " .. Registry.Count(part) .. " rows")
end
assert(splitParts < #Registry.PartsFor(), "every part shows Basics | All settings")
-- The parts of one client list on that client only.
for key, onRetail in pairs({ folio = true, specialization = true, dayNight = false }) do
    local available = false
    for _, part in ipairs(Registry.PartsFor()) do
        if part.key == key then
            local row = Row(part.checklistParent and part.checklistParent.key or key)
            available = row ~= nil and model.Applies(ui, row.def) == true
            if part.checklistParent and available then
                assert(Nav.SelectPart(key) and ui.checklistItem == part, key .. " has no visible checklist item")
            end
        end
    end
    assert(available == (onRetail == retail), key .. " is listed on the wrong client")
end

-- 2. The switch: - takes an element off the minimap, + puts it back, as one undo step.
Refresh()
local tracking = assert(Row("tracking"), "the tracking button has no row")
do
    local withHistory, steps = P.WithHistory, {}
    P.WithHistory = function(label, id, write)
        steps[#steps + 1] = id
        return withHistory(label, id, write)
    end
    assert(model.SetPresence(ui, tracking.def, false) and config.showTracking == false, "- did not take the tracking button off")
    P.WithHistory = withHistory
    assert(#steps == 1, "- is not one undo step")
    Refresh()
    assert(tracking.switch and tracking.switch.on == false, "the row did not follow the switch")
    assert(model.SetPresence(ui, tracking.def, true) and config.showTracking == true, "+ did not put the tracking button back")
end
-- Each native button has its own row. Multiple selection highlights each row
-- and leaves the inspector on the most recent selection.
do
    assert(not Row("buttonRow"))
    for _, key in ipairs({ "mail", "crafting", "tracking", "calendar" }) do
        assert(Row(key).switch and not Row(key).def.parent, key .. " needs an independent row")
    end
    local old, day, shift = config.showCalendar, config.infoCalendarDay, env.IsShiftKeyDown
    config.showCalendar, config.infoCalendarDay = true, false
    Refresh()
    local calendar = Row("calendar")
    tracking:GetScript("OnClick")(tracking, "LeftButton")
    env.IsShiftKeyDown = function() return true end
    calendar:GetScript("OnClick")(calendar, "LeftButton")
    env.IsShiftKeyDown = shift
    Refresh()
    assert(preview.kit.group and tracking._selA > 0 and calendar._selA > 0 and Part() == "calendar", "group highlight")
    -- Only Core 8 hosts offer the shared preview contrast controls.
    if M.PreviewHelpers and M.PreviewHelpers.SmartPreview then
        local cursor, held = env.GetCursorPosition, env.IsMouseButtonDown
        local x, y = 120, 80
        env.GetCursorPosition = function() return x, y end
        env.IsMouseButtonDown = function() return true end
        local lead = P.MinimapAdapter.HandleFor(preview, "tracking")
        local second = P.MinimapAdapter.HandleFor(preview, "calendar")
        local other = P.MinimapAdapter.HandleFor(preview, "mail")
        local a, b = second:GetAlpha(), other:GetAlpha()
        local methods = {}
        for i, handle in ipairs({ lead, second, other }) do
            methods[handle] = { rect = handle.GetRect, point = handle.GetPoint }
            local left = 120 + 100 * (i - 1)
            handle.GetRect = function(self)
                local scale = self:GetEffectiveScale()
                return left / scale, 80 / scale, 18 / scale, 18 / scale
            end
            handle.GetPoint = function(self, index) return unpack(self.points[index or 1]) end
        end
        lead:GetScript("OnMouseDown")(lead, "LeftButton")
        x = x + 24
        lead:GetScript("OnUpdate")(lead, .016)
        local state = assert(preview.kit._smartPreview, "no contrast on group drag")
        assert(state.active == lead and second:GetAlpha() == a, "moving selection faded")
        assert(other:GetAlpha() < b, "unrelated button was not dimmed")
        preview.kit:Cancel()
        assert(not state.active and other:GetAlpha() == b, "cancel left an element faded")
        local grips = { opts = {} }
        P.PreviewInteraction.BeginResize(grips, lead)
        assert(grips.smartOwner == preview.kit)
        grips.smart.Update(grips.smartOwner, 0, 0, true)
        assert(other:GetAlpha() < b, "resize did not use the same contrast")
        grips.smart.End(grips.smartOwner)
        assert(other:GetAlpha() == b, "resize lost the original alpha")
        -- The upper button still receives mouse events when the user has
        -- explicitly picked the lower button from the overlap menu.
        calendar:GetScript("OnClick")(calendar, "LeftButton")
        Refresh()
        second.GetRect = lead.GetRect
        local modifier = env.IsModifierKeyDown
        env.IsModifierKeyDown = function() return false end
        local menu, choices = P.AnchoredContextMenu, {}
        P.AnchoredContextMenu = function(owner, build)
            for _, entry in ipairs(Support.ReadOverlapMenu(owner, build)) do
                choices[entry.label] = entry.choose
            end
        end
        local function Fire(button, script) button:GetScript(script)(button, "LeftButton") end
        local function Exercise(source, picked, part)
            x, y, choices = 124, 84, {}
            Fire(source, "OnMouseDown")
            Fire(source, "OnMouseUp")
            Fire(source, "OnClick")
            assert(choices[Tr(picked._label)], "missing stacked " .. part)()
            Refresh()
            assert(Part() == part and preview.kit:Selected() == picked, "wrong inspector " .. part)
            local first, second = preview.kit.entries[source], preview.kit.entries[picked]
            local ax, ay = first.read()
            local bx = second.read()
            local write = second.write
            second.write = nil
            Fire(source, "OnMouseDown")
            assert(not preview.kit.drag, "read-only selection moved its neighbour")
            Fire(source, "OnMouseUp")
            second.write = write
            Fire(source, "OnMouseDown")
            assert(preview.kit.drag.entry.region == picked, "upper button intercepted " .. part)
            x = x + 24
            picked:GetScript("OnUpdate")(picked, .016)
            Fire(source, "OnMouseUp")
            Fire(source, "OnClick")
            Refresh()
            local sx, sy = first.read()
            assert(sx == ax and sy == ay and second.read() ~= bx, "wrong button moved")
            assert(not preview.kit.drag and not preview.kit.pickedDrag, "drag survived mouse up")
            assert(Part() == part and preview.kit:Selected() == picked, "trailing click stole selection")
        end
        Exercise(lead, second, "calendar")
        Exercise(second, lead, "tracking")
        P.AnchoredContextMenu, env.IsModifierKeyDown = menu, modifier

        for handle, saved in pairs(methods) do handle.GetRect, handle.GetPoint = saved.rect, saved.point end
        env.GetCursorPosition, env.IsMouseButtonDown = cursor, held
    end
    calendar:GetScript("OnClick")(calendar, "LeftButton")
    Refresh()
    assert(not preview.kit.group and tracking._selA == 0 and calendar._selA > 0, "return to one button")
    config.showCalendar, config.infoCalendarDay = old, day
    preview.ClearSelection()
end
-- A choice remembers its mode: Artwork back on returns to the style it had; the zoom buttons to their mode.
config.styleTexture = Suite.MinimapStyleTexture.ARCANE_RING
Refresh()
assert(model.SetPresence(ui, Row("artwork").def, false) and config.styleTexture == Suite.MinimapStyleTexture.NONE,
    "- did not take the artwork off")
Refresh()
assert(model.SetPresence(ui, Row("artwork").def, true) and config.styleTexture == Suite.MinimapStyleTexture.ARCANE_RING,
    "+ did not bring the artwork back with its old style")
config.styleTexture, config.zoomButtons = Suite.MinimapStyleTexture.NONE, Suite.MinimapZoomButtons.ALWAYS
Refresh()
assert(model.SetPresence(ui, Row("zoom").def, false) and config.zoomButtons == Suite.MinimapZoomButtons.HIDE,
    "- did not hide the zoom buttons")
Refresh()
assert(model.SetPresence(ui, Row("zoom").def, true) and config.zoomButtons == Suite.MinimapZoomButtons.ALWAYS,
    "+ did not return to the zoom mode it had")

-- 3. Another setting keeps a part off: the row says which.
local function Reason(key, text)
    Refresh()
    local row = assert(Row(key), "no row for " .. key)
    local on, blocker = model.On(ui, row.def)
    local said = not on and model.ReasonText(blocker) or nil
    assert(said == text, key .. " says " .. tostring(said) .. ", not " .. text)
end
local function Hidden(key) return Tr("Off because: %s"):format(Tr(P.catalog[ID].rules[key].label)) end
config.iconSkin, config.shadowSize = "SHADOW1", 8
Reason("shadow", Hidden("iconSkin"))
config.iconSkin = "CUSTOM"
-- The shadow's switch (E19): size 0 reads as off and names no size; + gives it a size, - keeps the size.
config.shadowSize, config.shadowShown = 0, true
Refresh()
do
    local shadow = assert(Row("shadow"), "the shadow has no row")
    local on, blocker = model.On(ui, shadow.def)
    assert(on == false and shadow.switch and shadow.switch.on == false, "a shadow of size 0 does not read as off")
    assert(not blocker or model.ReasonText(blocker) ~= Hidden("shadowSize"), "the shadow is off because of its size")
    assert(model.SetPresence(ui, shadow.def, true) and config.shadowShown == true and config.shadowSize == 8,
        "+ did not give the shadow a visible size")
    Refresh()
    assert(model.SetPresence(ui, shadow.def, false) and config.shadowShown == false and config.shadowSize == 8,
        "- did not keep the shadow's size")
    config.shadowShown, config.shadowSize = true, 0
end
config.queueStatusEnabled, config.queueStatusHidden = true, true
Reason("queueStatus", Hidden("queueStatusHidden"))
config.queueStatusHidden = false
assert(P.MinimapElements.ReasonText(true) == Tr("Unavailable with the current settings."), "an unnamed blocker has no reason")
config.rotate = Suite.MinimapRotate.ROTATE
config.infoCalendarDay, config.infoDifficulty, config.collectButtons, config.dungeonButton = false, false, false, false
Refresh()

-- 4. The preview follows the editor: a part selects its element, a hidden element keeps
-- the part, it is selected again when it shows, Escape returns to the whole minimap.
config.infoFPS = true
Refresh()
assert(Nav.SelectPart("fps"), "could not select FPS")
local selected = preview.body._selectedHandle
assert(selected and selected.previewKey == "infoFPS", "selecting FPS did not select its text in the preview")
config.infoFPS = false
Refresh()
assert(preview.body._selectedHandle == nil and Part() == "fps", "a hidden text lost its part or stayed selected")
-- E18: the host's bar names the inspected part that has no element on show (SB.NamePart), not "No element selected";
-- the host drops the name when a handle takes the selection.
local SB, bar = M.PreviewSelectionBar, preview.body._msuf2SelectionBar
local function Named(key) return bar.partName == (key and mod.registry.Label(key) or nil) end
assert(not SB.NamePart or Named("fps") and bar.label:GetText() == Tr(mod.registry.Label("fps")),
    "the selection bar does not name the hidden FPS part")
config.infoFPS = true
Refresh()
assert(preview.body._selectedHandle == selected and Named(nil), "the text was not selected again when it showed")
-- The shadow without a drawn ring selects the border's rim, which draws it.
config.shadowSize = 0
assert(Nav.SelectPart("shadow") and preview.body._selectedHandle and preview.body._selectedHandle.previewKey == "style"
    and Named(nil), "Shadow did not select the rim that draws it")
preview.kit.opts.escape()
assert(preview.body._selectedHandle == nil and Part() == "minimap" and Named(nil),
    "Escape did not return to the whole minimap")
-- A list pick of a part with no element on show names it as well; Escape drops the name.
config.infoFPS = false
Refresh()
assert(Nav.SelectPart("fps") and (not SB.NamePart or Named("fps")), "picking the hidden FPS part did not name it")
preview.kit.opts.escape()
assert(Part() == "minimap" and Named(nil), "Escape kept the name of the hidden part")
-- A host without SB.NamePart keeps saying "No element selected" for such a part, without an error.
do
    local namePart, idle = SB.NamePart, bar.label:GetText()
    SB.NamePart = nil
    Refresh()
    assert(Nav.SelectPart("fps") and bar.label:GetText() == idle, "a host without NamePart lost its idle text")
    SB.NamePart, config.infoFPS = namePart, true
    Refresh()
end
-- A click in the preview selects the part in the editor; a geometry setting selects its element.
preview.SelectElement(selected)
assert(Part() == "fps", "a preview click did not select the part")
config.infoClock = true
Refresh()
assert(mod.adapter.SelectInPreview("clock", "infoClockX") and preview.body._selectedHandle.previewKey == "infoClock",
    "a geometry setting did not select its element")
assert(Nav.Reveal("infoLocationY", { quiet = true }) == true or preview.body._selectedHandle ~= nil,
    "a geometry key did not land")
-- Search and the comparison both use Reveal. Select the input, not its surrounding frame.
do
    local focused, marked
    local function Check(key, edit)
        local oldFocus, oldMark = edit.SetFocus, edit.HighlightText
        function edit:SetFocus() focused = self end
        function edit:HighlightText() marked = self end
        assert(Nav.Reveal(key, { beacon = true }), key)
        edit.SetFocus, edit.HighlightText = oldFocus, oldMark
        assert(focused == edit and marked == edit, key .. " did not select the offset for typing")
        focused, marked = nil, nil
    end
    Check("infoClockX", bar.editX)
    Check("infoClockY", bar.editY)
    Check("x", bar.editX)
    Check("y", bar.editY)
end
-- 4b. The shared view onto a picked part (P.PreviewToolbar.FocusPart, MSUF 8.0's unit editor rule), through the
-- Minimap's list: a list pick zooms in and centres the part on the canvas, a part larger than the canvas zooms out
-- until it shows whole; the same part again, a pick in the preview, a breadcrumb or link (no opts.view), combat and a
-- zoom set by hand move nothing; a search hit zooms; the whole minimap and Escape go back to Fit.
do
    local state, canvas, stage, map = preview.state, preview.canvas, preview.art.stage, preview.map
    local function Tool(id)
        for _, action in ipairs(preview.toolbar.spec.actions) do if action.id == id then return action.run() end end
    end
    local function Pan() return select(4, stage:GetPoint(1)), select(5, stage:GetPoint(1)) end
    local function Pick(key)
        if key == "minimap" then return panel.model.SelectGlobal(panel.ui) end
        return panel.model.Inspect(panel.ui, { key = key }, true)
    end
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    Tool("zoomFit")
    local fit = state.zoom
    canvas:SetSize(600, 400)
    selected.left, selected.bottom = 520, 360
    assert(Pick("fps") and state.part == "fps" and state.zoom > fit, "a list pick did not zoom onto the part")
    local x, y = Pan()
    local cx, cy = selected:GetCenter()
    assert(math.abs(x + cx - 300) < 0.01 and math.abs(y + cy - 200) < 0.01, "the picked part is not centred on the canvas")
    local zoom = state.zoom
    assert(Pick("fps") and state.zoom == zoom and Pan() == x, "the same part again moved the view")
    assert(Nav.SelectPart("map") and state.part == "fps" and state.zoom == zoom, "a pick without opts.view moved the view")
    canvas:SetSize(200, 150)
    assert(Pick("map") and state.part == "map" and state.zoom < fit, "a part larger than the canvas was not zoomed out")
    assert(math.max(map:GetWidth() / 200, map:GetHeight() / 150) < 0.91, "the map does not show whole")
    preview.SelectElement(selected)
    assert(Part() == "fps" and state.part == "map", "a pick in the preview moved the view")
    assert(Pick("minimap") and state.part == nil and state.zoom == fit and Pan() == 0,
        "the whole minimap did not go back to Fit")
    canvas:SetSize(600, 400)
    assert(Nav.Reveal("infoFPS", { quiet = true }) and state.part == "fps", "a search hit did not zoom onto the part")
    assert(preview.kit.opts.keydown(preview.body, "ESCAPE") == true and state.part == nil and state.zoom == fit
        and preview.body._selectedHandle == selected, "Escape did not end the part's zoom first")
    local combat = P.Combat
    P.Combat = function() return true end
    assert(Pick("map") == false and state.part == nil and state.zoom == fit, "a pick in combat moved the view")
    P.Combat = combat
    Tool("zoomIn")
    local hand = state.zoom
    assert(Pick("map") and state.zoom == hand and state.part == nil, "a list pick changed a zoom set by hand")
    Tool("zoomFit")
    local paint, paints = preview.Paint, 0
    preview.Paint = function(...) paints = paints + 1; return paint(...) end
    Tool("zoomFit")
    preview.Paint = paint
    assert(paints == 1, "Fit on Fit did not refit the preview")
    canvas:SetSize(width, height)
    selected.left, selected.bottom = 0, 0
end

-- A spelling correction from the scoped parts field opens the matched inspector and selects its sample.
do
    local field = panel.find.box
    assert(panel.find.hint:GetText() == Tr("Search this page"))
    field:SetText("traking button")
    MenuWorld.FireScript(field, "OnTextChanged", true)
    local target
    for _, row in ipairs(panel.find.order) do
        if row.target and row.target.key == "showTracking" then target = row break end
    end
    assert(target, "a misspelling in Minimap search missed the tracking control")
    local trackingOn = config.showTracking
    config.showTracking = false
    P.ElementList.LayoutResults(panel, panel.clip:GetWidth())
    local tint = target.text.textColor
    assert(tint and tint[1] == P.T.colors.muted[1] and tint[2] == P.T.colors.muted[2] and tint[3] == P.T.colors.muted[3],
        "the off switch was highlighted like an active search setting")
    config.showTracking = trackingOn
    P.ElementList.LayoutResults(panel, panel.clip:GetWidth())
    MenuWorld.FireScript(target.frame or target, "OnClick", "LeftButton")
    mw:RunTimers(1000)
    assert(Part() == "tracking" and preview.body._selectedHandle and preview.body._selectedHandle.previewKey == "tracking",
        "the spelling result did not select Tracking in the parts list and preview")
end

-- 5. The expansion shortcuts (Retail) are the QoL module's rows on the expansion button's part;
-- the part the Suite adds itself is named "- Suite".
if retail and P.catalog.mapLandingShortcuts then
    assert(Nav.Reveal("mapLandingShortcuts:showVault", { quiet = true }) and Part() == "folio",
        "the expansion shortcuts did not reveal on the expansion button")
    assert(Row("specialization").text:GetText() == Tr("%s · Suite", true):format(Tr("Specialization")),
        "the specialization part does not say it is the Suite's")
end
-- 6. Geometry in the preview only: no geometry key has a row or control in the inspector
-- (suite_editor_shell_contract), the grips resize the selected element's size key with
-- one write, clamped to the setting, and the artwork turns only while the preview shows.
local tools = assert(preview.tools, "the preview has no shared tools")
local map
for _, handle in ipairs(preview.handles) do if handle.previewKey == "map" then map = handle end end
preview.SelectElement(map)
assert(tools.grips.handle == map and tools.grips.spec, "the map has no resize grips")
local spec, rule = tools.grips.spec, P.catalog[ID].rules.size
local writes = 0
local setMany = P.SetMany
P.SetMany = function(id, values)
    writes = writes + 1
    return setMany(id, values)
end
assert(spec.write(select(1, spec.clamp(rule.max + 500, nil, true, 0))) ~= false and writes == 1 and config.size == rule.max,
    "a resize did not write the clamped map size once")
P.SetMany = setMany
assert(P.MinimapPreviewTools.Spec(preview, map) and select(1, spec.clamp(rule.min - 50, nil, true, 0)) == rule.min,
    "the map size is not clamped to its minimum")
config.size = rule.default
for _, handle in ipairs(preview.handles) do
    if handle.previewKey == "infoClock" then
        local clock = P.MinimapPreviewTools.Spec(preview, handle)
        assert(clock and clock.text(14) == Tr("Font %d"):format(14), "the clock's grips do not change its font size")
    end
end
-- The group finder button is sized by width and height: one write in setting units.
config.dungeonButton = true
Refresh()
for _, handle in ipairs(preview.handles) do
    if handle.previewKey == "dungeon" and handle:IsShown() then
        preview.SelectElement(handle)
        local box = assert(tools.grips.spec, "the group finder button has no resize grips")
        local w, h = box.read()
        assert(box.mode == "wh" and box.write(box.clamp(w + 10 * preview.art.scale, h)) ~= false
            and config.dungeonWidth == math.min(P.catalog[ID].rules.dungeonWidth.max,
                math.floor(w / preview.art.scale + 10.5)), "the group finder button's width was not written")
    end
end
config.dungeonButton = false
Refresh()
preview.kit.opts.escape()
assert(not tools.grips.spec, "the grips stayed after Escape")
config.styleTexture, config.styleRotation = Suite.MinimapStyleTexture.ARCANE_RING, 30
Refresh()
Refresh()
local turning = tools.motion.groups.artOver or tools.motion.groups.artUnder
assert(turning, "the turning artwork is not on the motion driver")
local driver = tools.motion.frame
assert(turning:IsPlaying(), "the artwork does not turn in the preview")
driver:GetScript("OnEvent")(driver, "PLAYER_REGEN_DISABLED")
assert(not turning:IsPlaying() and not driver:GetScript("OnUpdate"), "combat did not stop the artwork's turn")
driver:GetScript("OnEvent")(driver, "PLAYER_REGEN_ENABLED")
assert(turning:IsPlaying(), "leaving combat did not resume the turn")
preview.body:Hide()
driver:GetScript("OnHide")(driver)
assert(not turning:IsPlaying() and not driver:GetScript("OnUpdate"), "the artwork kept turning while the preview is hidden")
preview.body:Show()
driver:GetScript("OnShow")(driver)
config.styleRotation = 0
Refresh()
assert(not (tools.motion.groups.artOver or tools.motion.groups.artUnder), "a still artwork stayed on the motion driver")
config.styleTexture = Suite.MinimapStyleTexture.NONE

-- Both searches find the expansion shortcuts' settings (rules of another
-- module, Retail only): by name on the page, as MSUF rows, and by that
-- module's own setting key.
do
    local Search, A = mod.search, mod.adapter
    -- The separate shortcuts box and its landing-page entry are gone (owner 2026-12-11).
    for _, name in ipairs({ "size", "offsetX", "offsetY", "look", "showLandingPage" }) do
        assert(Search.EntryFor("mapLandingShortcuts:" .. name) == nil, "the removed shortcut setting " .. name .. " is listed")
    end
    for _, name in ipairs({ "enabled", "showVault", "showJournal", "showMap" }) do
        local key = "mapLandingShortcuts:" .. name
        local found = Search.EntryFor(key)
        if retail then
            assert(found and found.partKey == "folio", "the search misses " .. key)
            local hit
            for _, item in ipairs(Search.Query(found.label, found.kindList[1]).settings) do
                if item.key == key then hit = item end
            end
            assert(hit, "the page search does not find " .. key .. " by its name")
            assert(A.TargetKey({ settingKey = "msufsuite.mapLandingShortcuts." .. name }) == key,
                "a hit on the module's own key " .. name .. " does not land")
        else
            assert(found == nil, key .. " is searchable on Forever")
        end
    end
    local rows, shortcutRows = {}, 0
    assert(P.EditorSearchHost.AppendRows(rows, { key = PAGE }, P.catalog[ID]), "MSUF's search took no minimap rows")
    for _, row in ipairs(rows) do
        if type(row.sectionId) == "string" and row.sectionId:find("folio_rightClick", 1, true) then
            shortcutRows = shortcutRows + 1
        end
    end
    assert((shortcutRows > 0) == retail, "MSUF's search has " .. shortcutRows .. " expansion shortcut rows")
end

-- 7. Owner review 2026-12-01 (P3): every size of a drawn element has a grip, every drawn element is
-- selectable, the samples and the motion, the layer popup, one sidebar row per shortcut setting.
local Extras, Tools = P.MinimapPreviewExtras, P.MinimapPreviewTools
local ran = {}
local function Handle(key)
    for _, handle in ipairs(preview.handles) do if handle.previewKey == key then return handle end end
end
local function Write(spec, a, b)
    local count, setMany = 0, P.SetMany
    P.SetMany = function(id, values) count = count + 1 return setMany(id, values) end
    local ok = spec.write(spec.clamp(a, b, true, 0)) ~= false
    P.SetMany = setMany
    return ok and count == 1
end
-- A text: the corners size its font, the sides its field width (in setting units, one write).
config.infoClock, config.infoClockWidth = true, 100
Refresh()
local clockHandle = assert(Handle("infoClock"), "no clock handle")
preview.SelectElement(clockHandle)
local clockSpec = assert(tools.grips.spec, "the clock has no grips")
local side = assert(clockSpec.edges, "the clock's sides do not size its width")
local scale = preview.art.scale
assert(side.mode == "wh" and side.axes == "x" and math.abs(side.read() - 100 * scale) < 0.01, "the clock field is not its width")
assert(Write(side, 130 * scale, nil) and config.infoClockWidth == 130, "the side grip did not write the clock width")
assert(math.abs(clockHandle:GetWidth() - 100 * scale) < 0.01 or clockHandle:GetWidth() > 0, "the clock handle has no size")
-- The mouseover sample draws the map at its mouseover size; its W/H grips write that size.
config.hoverResize, config.shape, config.hoverWidth, config.hoverHeight = true, Suite.MinimapShape.SQUARE or 1, 300, 260
Extras.SetSample(preview, "mouseover")
Refresh()
assert(preview.art.width == math.floor(300 * scale + 0.5) and preview.art.height == math.floor(260 * scale + 0.5),
    "the mouseover sample does not draw the mouseover size")
preview.SelectElement(Handle("map"))
local hover = assert(tools.grips.spec, "the map has no grips in the mouseover sample")
assert(hover.mode == "wh" and hover.axes == "xy", "the mouseover size is not W/H")
assert(Write(hover, 320 * scale, 280 * scale) and config.hoverWidth == 320 and config.hoverHeight == 280,
    "the mouseover grips did not write the mouseover size")
Extras.SetSample(preview, "default")
assert(Nav.Reveal("hoverHeight", { quiet = true }) ~= false and preview.sample == "mouseover",
    "a search hit on the mouseover height did not show the mouseover sample")
Extras.SetSample(preview, "default")
-- The search hit brought the view onto the map (4b): the sizes below are drawn at that zoom.
scale = preview.art.scale
config.hoverResize = false
do
    local shape, size = config.shape, config.size
    config.size = 190
    local function First(kind, key, value, width, height)
        config.shape, config.hoverResize, config.hoverWidth, config.hoverHeight = kind, false, 300, 300
        local writes, original = 0, P.SetMany
        P.SetMany = function(...) writes = writes + 1 return original(...) end
        assert(Tools.WriteSize(key, value))
        P.SetMany = original
        assert(config.hoverResize and config.hoverWidth == width and config.hoverHeight == height,
            "first mouseover size edit changed the untouched dimension")
        assert(writes == 1, "mouseover size was not one write")
    end
    First(Suite.MinimapShape.SQUARE, "hoverWidth", 191, 191, 190)
    First(Suite.MinimapShape.WIDE, "hoverHeight", 128, 190, 128)
    First(Suite.MinimapShape.WIDE, "hoverWidth", 191, 191, 127)
    config.size = 150
    First(Suite.MinimapShape.WIDE, "hoverWidth", 151, 151, 100)
    config.size = 149
    First(Suite.MinimapShape.WIDE, "hoverWidth", 150, 150, 99)
    config.size = 100
    First(Suite.MinimapShape.WIDE, "hoverWidth", 101, 101, 67)
    config.size, config.hoverResize, config.hoverWidth, config.hoverHeight = 120, false, 300, 300
    local w, h = hover.read()
    assert(Write(hover, w + 10 * preview.art.scale, h) and config.hoverResize and config.hoverWidth == 130 and config.hoverHeight == 80,
        "first horizontal mouseover grip changed the wide map height")
    config.size = 190
    First(Suite.MinimapShape.CIRCLE, "hoverWidth", 191, 191, 300)
    config.shape, config.size, config.hoverResize = shape, size, false
end
-- The rings: plate, glow, outer frame and shadow are drawn, selectable and (plate, glow) sized by grips.
config.styleBackdrop, config.styleBackdropAlpha, config.styleBackdropPadding = true, 80, 6
config.styleGlow, config.styleGlowAlpha, config.styleGlowScale = true, 60, 130
config.outerBorderSize, config.shadowSize, config.shadowAlpha = 2, 8, 50
Refresh()
for _, key in ipairs({ "plate", "glow", "outerBorder", "shadow" }) do
    local ring = assert(Handle(key), "no " .. key .. " ring")
    assert(ring:IsShown(), "the " .. key .. " ring is not drawn")
    preview.SelectElement(ring)
    assert(Part() == P.MinimapAdapter.PartOfHandle(key), "selecting the " .. key .. " ring did not select its part")
    -- A ring has no offsets: the selection bar's X/Y stay read-only for it.
    local editX = preview.selection and preview.selection.editX
    assert(not editX or editX:GetAlpha() < 1, "the selection bar offers X/Y for the " .. key .. " ring")
end
preview.SelectElement(Handle("map"))
assert(not preview.selection.editX or preview.selection.editX:GetAlpha() == 1, "the map's X/Y stayed read-only")
assert(preview.ringPicker:IsShown(), "no picker takes the clicks between the map and the rings")
preview.SelectElement(Handle("glow"))
local glow = assert(tools.grips.spec, "the glow has no grips")
assert(glow.mode == "uniform" and Write(glow, 150) and config.styleGlowScale == 150, "the glow grip did not write its scale")
preview.SelectElement(Handle("plate"))
local plate = assert(tools.grips.spec, "the plate has no grips")
local pw, ph = plate.read()
assert(Write(plate, pw + 8 * scale, ph) and config.styleBackdropPadding == 10, "the plate grip did not write its padding")
-- A click between the map and the rings selects the smallest ring under the cursor.
Refresh()
local glowRing = Handle("glow")
local left, bottom, width, height = P.PreviewResize.ScreenRect(glowRing)
if left and width > 0 then
    local x, y, want, area = left + 1, bottom + height / 2, nil, nil
    for _, key in ipairs({ "plate", "glow", "outerBorder", "shadow" }) do
        local ring = Handle(key)
        local l, b, w, h = P.PreviewResize.ScreenRect(ring)
        if ring:IsShown() and l and x >= l and x <= l + w and y >= b and y <= b + h and (not area or w * h < area) then
            want, area = ring, w * h
        end
    end
    local cursor = env.GetCursorPosition
    env.GetCursorPosition = function() return x, y end
    preview.ringPicker:GetScript("OnClick")(preview.ringPicker, "LeftButton")
    env.GetCursorPosition = cursor
    ran[#ran + 1] = "picker"
    assert(want and preview.body._selectedHandle == want, "a click on the rings did not select the smallest ring there")
end
config.styleBackdrop, config.styleGlow, config.outerBorderSize, config.shadowSize = false, false, 0, 0
-- The weather icon: alone it is the weather's size; beside the text it is a handle of its own.
config.infoWeather, config.infoWeatherDisplay = true, Suite.MinimapWeatherDisplay.ICON
Refresh()
preview.SelectElement(Handle("infoWeather"))
local icon = assert(tools.grips.spec, "the weather icon has no grip")
assert(icon.mode == "uniform" and icon.read() == config.infoWeatherIconSize, "the icon-only weather is not sized by its icon")
config.infoWeatherDisplay = Suite.MinimapWeatherDisplay.BOTH
Refresh()
local iconHandle = Handle("infoWeatherIcon")
if iconHandle and iconHandle:IsShown() then
    preview.SelectElement(iconHandle)
    assert(Part() == "weather", "the weather icon did not select Weather")
    local size = assert(tools.grips.spec, "the weather icon handle has no grip")
    assert(Write(size, 20) and config.infoWeatherIconSize == 20, "the weather icon grip did not write its size")
    ran[#ran + 1] = "weather icon"
end
config.infoWeather = false
-- Every drawn element selects its part: a click (or the ring picker) leads the inspector there.
Refresh()
local selectedParts = 0
for _, handle in ipairs(preview.handles) do
    if handle:IsShown() then
        local partKey = assert(P.MinimapAdapter.PartOfHandle(handle.previewKey), handle.previewKey .. " has no part")
        local click = handle:IsMouseEnabled() and handle:GetScript("OnClick")
        if click then click(handle, "LeftButton") else preview.SelectElement(handle) end
        assert(Part() == partKey, "a click on " .. handle.previewKey .. " did not select " .. partKey)
        selectedParts = selectedParts + 1
    end
end
assert(selectedParts > 5, "only " .. selectedParts .. " preview elements were checked")
ran[#ran + 1] = selectedParts .. " elements clicked"
-- The clock ticks on the motion driver; the queued sample plays the searching eye.
Refresh()
local clockMover = assert(tools.motion.movers.clock, "the clock does not tick in the preview")
assert(clockMover(1.1) == true, "the clock mover stopped while the clock shows")
do
    local paint, tick, seen = P.PreviewConfig, P.MinimapPreviewData.PaintText
    local draft = {}
    for key, value in pairs(config) do draft[key] = value end
    P.PreviewConfig = function(id) return id == ID and draft or paint(id) end
    P.MinimapPreviewData.PaintText = function(ui, c, item)
        seen = c.infoClockOutline
        return tick(ui, c, item)
    end
    for key, name in pairs({ infoClockDate = "Clock", infoLocationZone = "Location",
        infoLocationSubzone = "Location", infoLocationBelow = "Location" }) do
        assert(not Extras.TrialText(draft, name))
        draft[key] = not config[key]
        assert(Extras.TrialText(draft, name), "dropdown reused a live label for a changed " .. key)
        draft[key] = config[key]
        assert(not Extras.TrialText(draft, name), "cancel kept the trial label")
    end
    local original = config.infoClockOutline
    for _, value in ipairs({ 1, 3 }) do
        draft.infoClockOutline = value
        preview.Paint()
        clockMover(1.1)
        assert(seen == value and config.infoClockOutline == original, "the clock tick discarded the hovered outline")
    end
    draft.zoomButtons = Suite.MinimapZoomButtons.HIDE
    preview.Paint()
    assert(not preview.zoomGroup:IsShown(), "the active zoom layer ignored its hovered Off choice")
    draft.shape, draft.uiShape = Suite.MinimapShape.SQUARE, 3
    assert(Suite.MinimapStyle.MapArt(draft):find("Rounded", 1, true), "the map ignored the rounded trial")
    draft.uiShape = 4
    assert(Suite.MinimapStyle.MapArt(draft):find("Slant", 1, true), "the map ignored the slanted trial")
    P.PreviewConfig = paint
    preview.Paint()
    clockMover(1.1)
    assert(seen == original, "the clock kept a cancelled trial")
    P.MinimapPreviewData.PaintText = tick
end
config.dungeonButton, config.dungeonIcon = true, Suite.MinimapGroupFinderSymbol.BLIZZARD
Extras.SetSample(preview, "queued")
Refresh()
local eye = assert(tools.motion.movers.eye, "the queued sample does not animate the eye")
assert(eye(0.5) == true, "the eye mover stopped in the queued sample")
Extras.SetSample(preview, "default")
Refresh()
assert(not tools.motion.movers.eye, "the eye kept searching outside the queued sample")
config.dungeonButton, config.infoClock = false, false
-- The layer icon and the inspector's Layer chip open the z-order popup of the artwork.
config.styleTexture = Suite.MinimapStyleTexture.ARCANE_RING
Refresh()
preview.SelectElement(Handle("ornament"))
Refresh()
local layerButton = assert(preview.toolbar.actions.layer)
assert(layerButton:IsShown(), "the artwork shows no layer icon")
-- The sample buttons and the layer icon share one toolbar row: a second row on a narrow canvas.
assert(layerButton:GetParent() == preview.toolbar, "the layer action is not owned by the shared preview toolbar")
local opened
local open = P.PreviewLayerMenu.Open
P.PreviewLayerMenu.Open = function(anchor, opts) opened = { anchor = anchor, opts = opts } return true end
local hostOverview, invoked = M.ShowLayerOverview
M.ShowLayerOverview = function(anchor, focus) invoked = { anchor = anchor, focus = focus.resolve() } end
layerButton:GetScript("OnClick")(layerButton, "LeftButton")
M.ShowLayerOverview = hostOverview
assert(invoked and invoked.anchor == layerButton and invoked.focus, "the native layer overview lost its artwork selection")
opened = nil
assert(mod.adapter.OpenLayer(ui, ui.inspector) and opened and opened.anchor == ui.inspector,
    "the Layer chip's OpenLayer opened no popup at the chip")
local chip = ui.inspector.chips and ui.inspector.chips.layer
if chip then
    opened = nil
    Nav.SelectPart("artwork")
    Refresh()
    invoked = nil
    M.ShowLayerOverview = function(anchor, focus) invoked = { anchor = anchor, focus = focus.resolve() } end
    chip:GetScript("OnClick")(chip, "LeftButton")
    M.ShowLayerOverview = hostOverview
    assert(invoked and invoked.anchor == chip and invoked.focus, "the inspector's Layer chip did not open the selected artwork")
    ran[#ran + 1] = "layer chip"
end
P.PreviewLayerMenu.Open = open
config.styleTexture = Suite.MinimapStyleTexture.NONE
preview.kit.opts.escape()
Refresh()
-- The expansion shortcuts are a right-click on Blizzard's button: the preview draws no card for them,
-- and the outer frame is a group of the border (owner 2026-12-11).
if retail and P.Available("mapLandingShortcuts") then
    Suite.Suite.Config("mapLandingShortcuts").enabled = true
    Refresh()
    assert(Handle("landingShortcuts") == nil, "the preview still draws a shortcuts card")
    Suite.Suite.Config("mapLandingShortcuts").enabled = false
end
assert(P.MinimapAdapter.PartOfHandle("outerBorder") == "border", "the outer frame ring does not select the border")
-- The day/night ring (Forever): drawn on the rim while it is on, selectable, with the game's living sky.
if not retail and env.C_Texture.GetAtlasInfo("UI-HUD-Minimap-Frame-Cycle") then
    config.showDayNight = true
    Refresh()
    local diel = assert(Handle("dayNight"), "no day/night handle")
    assert(diel:IsShown(), "the day/night ring is not drawn")
    preview.SelectElement(diel)
    assert(Part() == "dayNight", "the day/night ring did not select its part")
    ran[#ran + 1] = "day/night"
    -- The sky is the runtime's (MSUF_Suite/Core/MinimapSky.lua, which MSUF_Suite_Minimap/DielSky.lua lays over
    -- Blizzard's ring): the same painter paints it with the game hour and the zone's weather.
    local Sky = assert(Suite.MinimapSky, "WoW Forever has no sky painter")
    local clock, weather = { 12, 0 }, { type = 0, intensity = 0 }
    local gameTime, weatherApi = env.GetGameTime, env.C_Weather
    env.GetGameTime = function() return clock[1], clock[2] end
    env.C_Weather = { GetCurrentWeather = function() return weather end }
    local painter, calls = {}, {}
    for _, name in ipairs({ "Size", "ReadWeather", "ApplyWeather", "Paint" }) do
        painter[name] = Sky[name]
        Sky[name] = function(sky, ...)
            calls[name] = sky
            return painter[name](sky, ...)
        end
    end
    local sky = assert(diel.sky, "the day/night ring has no sky")
    Refresh()
    for _, name in ipairs({ "Size", "ReadWeather", "Paint" }) do
        assert(calls[name] == sky, "the preview did not call the shared sky painter's " .. name)
    end
    assert(sky:GetParent() == diel.holder and diel.holder:GetScale() == preview.art.scale and sky:IsShown()
        and sky:GetFrameLevel() < diel:GetFrameLevel(), "the sky is not the ring's zoomed layer under its handle")
    assert(sky.ring.atlas == Sky.RING_ATLAS and sky.mask and sky.diel.size > 0, "the sky lacks the painter's layers")
    local function X(texture)
        local _, relative, _, x = texture:GetPoint(1)
        assert(relative == sky, "a body is not placed on the sky")
        return x
    end
    assert(sky.sun:IsShown() and math.abs(X(sky.sun)) < 1e-6 and not sky.moon:IsShown(), "the preview's noon sun is not centred")
    -- The minute clock is an engine timer on the preview driver: its loop repaints the hour.
    local motion = tools.motion
    assert(motion.groups.skyClock == diel.clock and diel.clock.looping == "REPEAT", "the sky's clock is not on the driver")
    clock[1], clock[2] = 0, 0
    diel.clock:GetScript("OnLoop")(diel.clock)
    assert(sky.moon:IsShown() and math.abs(X(sky.moon)) < 1e-6 and not sky.sun:IsShown(), "the minute clock did not repaint")
    -- Rain: the layers show; reduced motion (this world's default) shows them still, else the driver plays them.
    assert(Suite.HostBridge.MenuReducedMotion() == true, "the world does not reduce motion")
    weather = { type = 1, intensity = 0.5 }
    Refresh()
    assert(calls.ApplyWeather == sky and sky.near:IsShown() and sky.far:IsShown()
        and sky.near.texture:find("SkyRain", 1, true), "the preview does not show the zone's rain")
    assert(motion.groups.skyNear == nil and motion.groups.skyFar == nil and not sky.near.motion:IsPlaying(),
        "the rain moves with reduced motion")
    local reduced = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return false end
    weather = { type = 1, intensity = 0.9 }
    Refresh()
    assert(motion.groups.skyNear == sky.near.motion and motion.groups.skyFar == sky.far.motion
        and motion.groups.skyFlash == sky.flash.motion, "the storm's motion is not on the preview driver")
    assert(sky.near.motion:IsPlaying() and sky.flash.motion:IsPlaying(), "the driver does not play the storm")
    -- A hidden preview stops everything (the driver), and a ring turned off leaves the driver.
    motion:Stop()
    assert(not sky.near.motion:IsPlaying() and not diel.clock:IsPlaying(), "the stopped driver left the sky running")
    config.showDayNight = false
    Refresh()
    assert(not diel:IsShown() and not diel.holder:IsShown() and motion.groups.skyClock == nil
        and motion.groups.skyNear == nil, "the sky outlived its ring")
    M.Theme.ReducedMotionEnabled = reduced
    for name, original in pairs(painter) do Sky[name] = original end
    env.GetGameTime, env.C_Weather = gameTime, weatherApi
    ran[#ran + 1] = "sky"
end
-- Retail has no ring and no sky painter (MSUF_Suite/Core/MinimapSky.lua returns there).
if retail then
    assert(Suite.MinimapSky == nil and preview.dayNight == nil and Handle("dayNight") == nil, "Retail loaded the day/night sky")
end
-- Both searches reach every setting of this client: each registry key (not dropped, not a runtime
-- marker, not a hidden rule that only its editor shows: icon skin status, kept/hidden button lists) has
-- a page search entry on its own part; the MSUF sidebar rows come from the same entries.
local searchable = 0
for _, part in ipairs(Registry.PartsFor()) do
    for _, group in ipairs(Registry.GroupsFor(part)) do
        for _, key in ipairs(Registry.SettingsFor(part, group)) do
            local record = Registry.Setting(key)
            if not (record.noControl or record.hidden or Registry.Dropped(key)) then
                local found = mod.search.EntryFor(key)
                assert(found and found.partKey == Registry.HomeOf(key).key, "the search does not find " .. key .. " on " .. part.key)
                searchable = searchable + 1
            end
        end
    end
end
ran[#ran + 1] = searchable .. " settings searchable"
-- MSUF's sidebar builds no second row set for the shortcuts' module: the minimap registry feeds it.
if retail and P.catalog.mapLandingShortcuts then
    assert(P.EditorSearchHost.AppendRows({}, { key = PAGE }, P.catalog.mapLandingShortcuts) == true,
        "the sidebar lists the expansion shortcut settings a second time")
end
Refresh()

-- The overlay, unlike a static rule section, must change its scroll range as
-- addon buttons are kept, hidden and put back. Exercise the cached frame too.
do
    local function Button(prefix)
        for _, widget in ipairs(world.widgets.frames) do
            if widget:GetObjectType() == "Button" and widget:IsVisible() then
                local label = P.HM.GetControlLabel(widget)
                local text = label and label:GetText()
                if type(text) == "string" and text:sub(1, #prefix) == prefix then return widget end
            end
        end
        error("missing visible button " .. prefix)
    end
    local function Press(button)
        assert(button:IsVisible() and button:IsEnabled(), "button unavailable")
        MenuWorld.FireScript(button, "OnClick", "LeftButton")
        mw:RunTimers(1000)
    end
    local choices = {}
    env.MenuUtil = { CreateContextMenu = function(owner, generate)
        choices = {}
        generate(owner, { CreateTitle = function() end,
            CreateButton = function(_, label, choose) choices[label] = choose end })
    end }
    if not config.collectButtons then assert(model.SetPresence(ui, Row("drawer").def, true)) end
    assert(Nav.SelectPart("drawer", { tab = "all" }))
    -- The client's OnShow/OnHide on the inspector the overlay covers; one changed setting shows its header's Reset.
    MenuWorld.FireVisibilityScripts(ui.inspector)
    assert(P.Set(ID, "drawerButtonSize", config.drawerButtonSize + 2))
    Refresh()
    local function HeaderReset(after)
        local confirm, asked = P.Confirm, 0
        P.Confirm = function() asked = asked + 1 end
        Press(ui.inspector.statusReset)
        P.Confirm = confirm
        assert(asked == 1, "the header's Reset does nothing after " .. after)
    end
    HeaderReset("a selection")
    -- - and + step the number in the box, typed or not, and leaving the box keeps the step.
    do
        local row, focused = assert(mod.allSettings.Current(ui).rowByKey.drawerButtonSize), false
        local box = row.box
        box.HasFocus = function() return focused end
        box.SetFocus = function(self) focused = true MenuWorld.FireScript(self, "OnEditFocusGained") end
        box.ClearFocus = function(self)
            if focused then
                focused = false
                MenuWorld.FireScript(self, "OnEditFocusLost")
            end
        end
        local function Field(expected, why)
            box:ClearFocus()
            assert(config.drawerButtonSize == expected and box:GetText() == tostring(expected),
                ("%s: %s, not %s"):format(why, config.drawerButtonSize, expected))
        end
        assert(P.Set(ID, "drawerButtonSize", 24))
        Refresh()
        box:SetFocus()
        for _ = 1, 3 do Press(row.plus) end
        Field(27, "three clicks on +")
        box:SetFocus()
        box:SetText("30")
        Press(row.plus)
        Field(31, "30 typed, then +")
        box:SetFocus()
        box:SetText("29")
        Press(row.minus)
        Field(28, "29 typed, then -")
        box:SetFocus()
        box:SetText("33")
        MenuWorld.FireScript(box, "OnEscapePressed")
        Field(28, "Escape")
        box:SetFocus()
        -- A modified grip press leaves the edit box focused while the setting moves.
        assert(P.Set(ID, "drawerButtonSize", 21))
        Refresh()
        Field(21, "Alt-resize while the field holds focus")
    end
    -- Model wrapped labels in a narrow inspector. This fixture has no text layout.
    local measure = world.widgets.Methods.GetStringHeight
    world.widgets.Methods.GetStringHeight = function(region)
        local text = region:GetText()
        if text == "Arrange individual addon buttons" or text == "Choose a button to hide" then return 32 end
        return measure(region)
    end
    Press(Button("Kept and hidden buttons"))
    world.widgets.Methods.GetStringHeight = measure
    local overlay = mod.overlay.frame
    local keep, hide = Button("Choose a button to keep"), Button("Choose a button to hide")
    local arrange = Button("Arrange individual addon buttons")
    assert(arrange:GetHeight() >= 32 and hide:GetHeight() >= 32, "wrapped action text clipped")
    assert(keep:GetWidth() == arrange:GetWidth(), "addon action columns do not align")
    assert(not keep:IsEnabled() and not hide:IsEnabled())
    P.S.MinimapButtonNames = function() return { "LibDBIcon10_TestOne", "LibDBIcon10_TestTwo" } end
    P.Refresh()
    mw:RunTimers(1000)
    local height, scale = overlay.contentHeight, overlay.current.scale
    local function CheckHeight(rows)
        assert(math.abs(overlay.contentHeight - height - rows * 30 * scale) < 0.01, "wrong scroll range for " .. rows .. " addon buttons")
    end
    Press(hide)
    choices.TestOne()
    mw:RunTimers(1000)
    CheckHeight(1)
    Press(keep)
    assert(not choices.TestOne, "still offers hidden button")
    choices.TestTwo()
    mw:RunTimers(1000)
    CheckHeight(2)
    Press(overlay.back)
    assert(not mod.overlay.IsOpen() and ui.inspector:IsVisible())
    HeaderReset("Back")
    Press(Button("Kept and hidden buttons"))
    CheckHeight(2)
    -- Supply the two native ScrollFrame notifications absent in the fixture.
    local clip = overlay.clip
    clip:SetHeight(height)
    MenuWorld.FireScript(clip, "OnScrollRangeChanged", 0, overlay.contentHeight - height)
    MenuWorld.FireScript(clip, "OnMouseWheel", -2)
    MenuWorld.FireScript(clip, "OnVerticalScroll", clip:GetVerticalScroll())
    local function AtBottom()
        local limit = overlay.contentHeight - height
        assert(math.abs(overlay.offset - limit) < 0.01 and math.abs(clip:GetVerticalScroll() - limit) < 0.01,
            "last row is clipped or scroll offset did not shrink")
    end
    AtBottom()
    Press(Button("Show again: TestOne"))
    CheckHeight(1)
    AtBottom()
    Press(Button("Put back in the drawer: TestTwo"))
    CheckHeight(0)
    AtBottom()
    MenuWorld.FireScript(overlay, "OnKeyDown", "ESCAPE")
    assert(not mod.overlay.IsOpen() and ui.inspector:IsVisible())
    HeaderReset("Escape")
end
ran[#ran + 1] = "addon button overlay"

-- The preview on a 1760 px menu has room for the selection strip and one
-- row of fields. A click must leave the calendar under the cursor.
do
    preview.body:SetWidth(810)
    config.showCalendar, config.infoCalendarDay = true, false
    preview.ClearSelection()
    Refresh()
    local function Lift() return select(5, preview.selection:GetPoint(1)) end
    local idle = Lift()
    assert(not preview.fields:IsShown(), "unexpected fields without a selection")
    local calendar = assert(P.MinimapAdapter.HandleFor(preview, "calendar"))
    preview.SelectElement(calendar)
    Refresh()
    assert(Part() == "calendar" and preview.fields:BoxFor("buttonCalendarScale"), "no calendar scale")
    assert(idle == Lift(), "selecting Calendar moved the map")
    local reset = ui.inspector.statusReset
    local label = P.HM.GetControlLabel(reset)
    -- At this menu font the actual label is wider than the hidden probe.
    label.GetUnboundedStringWidth = function() return 41 end
    P.Set(ID, "calendarIcon", 4) -- Moon
    M.Refresh()
    Refresh()
    assert(config.calendarIcon == 4 and reset:IsShown() and reset:GetWidth() >= label:GetUnboundedStringWidth() + 24,
        "the inspector clipped Reset after choosing Moon")
    label.GetUnboundedStringWidth = nil
    preview.ClearSelection()
    Refresh()
    assert(not preview.fields:IsShown() and idle == Lift(), "clearing selection shifted the map")
end

-- Full list > Look in a 394 px inspector. Exercise the real host row and the
-- fallback for a host without Icon Skins separately.
do
    local rows, part = mod.rows, Registry.HomeOf("iconSkin")
    local group, spec = part.groupById.look
    for _, item in ipairs(rows.Plan(part, group, nil, rows.SuiteFont())) do
        if item.keys[1] == "iconSkin" then spec = item end
    end
    local function Build()
        return rows.Build({ ctx = ctx, ui = ui, part = part, parent = ui.inspector,
            width = 394, sectionId = rows.SectionId(part, group) }, assert(spec))
    end
    local bridge, open, value, hint = Suite.HostBridge
    local status = bridge.IconSkinStatusRow
    bridge.IconSkinStatusRow = function(...)
        local height
        height, open, value, hint = status(...)
        return height, open, value, hint
    end
    local row = Build()
    bridge.IconSkinStatusRow = function() return 0 end
    local fallback = Build()
    bridge.IconSkinStatusRow = status
    M.Refresh()
    local point, parent, edge, _, y = open:GetPoint(1)
    assert(value:IsShown() and open:IsShown() and open:GetScript("OnClick")
        and not hint:IsShown() and not row.hint, "Icon Skins repeats or hides its source")
    assert(point == "TOPLEFT" and parent == value and edge == "BOTTOMLEFT" and y < 0
        and value:GetHeight() - y + open:GetHeight() <= row.height, "Icon Skins overlaps at 394 px")
    assert(fallback.hint and fallback.hint:IsShown(), "no skin source without the host status row")
end

-- A conditional top action must be absent in the provider and visited or
-- saved records. When pending, search lands on the real button without running it.
do
    local state, button = P.S.states.minimap, ui.topActions.reload
    local former = P.Meta(PAGE, ID, "action.reload", "action", PAGE .. "_minimap_module")
    local function ReloadRow()
        local rows, found = {}
        P.AppendSearchActionRows(rows, { [PAGE] = true })
        for _, row in ipairs(rows) do
            if row.pageKey == PAGE and row.label == Tr("Reload UI") then
                assert(not found, "duplicate minimap reload")
                found = row
            end
        end
        return found
    end
    assert(not button:IsShown() and not ReloadRow() and not P.SearchRowAvailable(PAGE, nil, former),
        "Reload UI leads to a missing action")
    searchContext()
    assert(not searchContext(), "stable search context invalidates on every query")
    state.reloadRequired = "Pending"
    assert(searchContext() and not searchContext(), "pending reload did not invalidate search exactly once")
    M.Refresh()
    Refresh()
    local row = assert(ReloadRow(), "pending reload is missing")
    local exact = { controlId = row.controlId, sectionId = row.sectionId }
    assert(P.SearchRowAvailable(PAGE, nil, { providerRow = row }) and P.SearchRowAvailable(PAGE, nil, former))
    env.ReloadUI = function() error("search executed Reload UI") end
    local function Open(target)
        local called, selected, found, matched = M.SearchBridge.OpenSearchTarget(PAGE, row.label, nil, nil, nil, target)
        assert(called, "missing search bridge")
        return selected, found, matched
    end
    for _, target in ipairs({ former, exact }) do
        local selected, found, matched = Open(target)
        assert(selected and found and matched, "reload did not land on the exact button")
        mw:RunTimers(300)
    end
    local _, widget = M.RuntimeControlCatalog.ResolveExactTarget(PAGE, exact)
    assert(widget == button and button:IsVisible() and button:GetScript("OnClick"), "reload hit missed the header")
    state.reloadRequired = nil
    assert(searchContext() and not searchContext(), "cleared reload left the search cache stale")
    M.Refresh()
    Refresh()
    assert(not button:IsShown() and not ReloadRow() and not P.SearchRowAvailable(PAGE, nil, { providerRow = row })
        and not P.SearchRowAvailable(PAGE, nil, { exactTarget = exact })
        and not P.SearchRowAvailable(PAGE, nil, { exactTarget = former }), "stale minimap reload")
    for _, target in ipairs({ former, exact }) do
        assert(not Open(target), "a stale saved reload opened Whole minimap")
    end
end
-- Re-enabling a choice part without a remembered mode restores its default (even 1) unless 1 inherits Blizzard.
do
    local saved = P.Get(ID, "zoomButtons")
    -- A different profile starts with no session memory.
    local active = P.Suite.DB
    P.Suite.DB = P.Suite.CopyValue(active)
    local origConfig = P.S.Config
    local fresh = P.Suite.CopyValue(config)
    fresh.zoomButtons = 3
    P.S.Config = function(id) return id == ID and fresh or origConfig(id) end
    assert(mod.rows.SetPresence(mod.registry.Part("zoom"), nil, true))
    assert(fresh.zoomButtons == 1, "re-enabling Zoom buttons after reload wrote " .. tostring(fresh.zoomButtons) .. ", not default 1")
    fresh.zoomButtons = 2
    assert(mod.rows.SetPresence(mod.registry.Part("zoom"), nil, false) and fresh.zoomButtons == 3)
    fresh = P.Suite.CopyValue(fresh) -- Undo replaces module configs, keeping the active profile.
    assert(mod.rows.SetPresence(mod.registry.Part("zoom"), nil, true) and fresh.zoomButtons == 2,
        "remembered Zoom mode 2 was not preserved")
    P.S.Config, P.Suite.DB = origConfig, active
    assert(P.Set(ID, "zoomButtons", saved))
end
ran[#ran + 1] = "stable calendar, visible Reset, skin source and pending reload"

print("P3 checks: " .. table.concat(ran, ", "))
print(("ok minimap editor basics (%s): Basics, switches, reasons, selection memory, Escape, grips, rings, samples, motion, layer"):format(flavor))
