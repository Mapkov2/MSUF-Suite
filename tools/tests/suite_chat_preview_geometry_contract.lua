-- Chat preview geometry contract (pattern v2): the Chat page's preview on the
-- editor shell edits X/Y and every visible size, never a slider.
--   (a) every registry geometry key has a preview handle that edits it
--       (ChatPreviewMeta) and is a preview-edited key (no slider);
--   (b) selection: a part with an element selects it, a part without one
--       clears the preview's selection, empty canvas selects Whole chat,
--       a geometry key selects its element (adapter.SelectInPreview);
--   (c) grips: the window's grips write windowWidth/Height once, clamped to
--       the catalog range, and turn "Keep the main chat window at a fixed
--       size" on in that write (as MSUF Edit Mode does; from the drawn size
--       while it is off); a window move turns the anchor on the same way; an
--       automatic input size (0) starts from the drawn size; a message line
--       sizes the font; the sidebar grip needs the sidebar; no grips in
--       combat; the input line's fixed corner follows "inputTop";
--   (d) a closed All settings group summary follows a setting change;
--   (e) exact W/H/Font fields under the selection bar write like the grips;
--   (f) speech bubbles and the messenger are in the preview (their view),
--       selectable, with width (bubbles: own or shared) and W/H grips;
--   (g) the true sample lines (timestamps, short channels, class and item
--       icons, URL links, keyword and name colors, a system line), the live
--       clock and the unread tab marker;
--   (h) the live samples on the shared driver: message fade, idle fade,
--       minimal chrome at rest, compressed waits, nothing tracked when off;
--   (i) the MSUF Colors page's Chat section is a note with "Edit in Chat".
-- usage: lua suite_chat_preview_geometry_contract.lua <root> <flavor> <MSUF 7.0>
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
local methods = world.widgets.Methods
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.GetWrappedWidth = methods.GetWrappedWidth or function(self) return self:GetStringWidth() end
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function() end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
-- Model the native font family inherited by ChatBubbleTemplate.String.
local createFontString = methods.CreateFontString
function methods:CreateFontString(name, layer, template)
    local text = createFontString(self, name, layer, template)
    if template == "ChatBubbleFont" then text:SetFont("NativeBubble.ttf", 13, "") end
    return text
end
local combat = false
env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) local on = name:find("^MSUF") ~= nil return on, on end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
env.C_CVar.GetCVar = function() return "1" end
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
local config = Suite.Suite.Config("chat")
config.enabled, config.lockWindowSize, config.lockWindowPosition = true, true, true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end

local mod = assert(P.EditorRegistry.Modules().chat, "Chat has no editor module")
local Registry, Meta = mod.registry, P.ChatPreviewMeta

------------------------------------------------------------------ (a) keys
local edited = {}
for id, handle in pairs(Meta.handles) do
    for _, field in ipairs({ "move", "resize" }) do
        for axis, key in pairs(handle[field] or {}) do
            if axis == "x" or axis == "y" or axis == "width" or axis == "height" or axis == "font" or axis == "shared" or axis == "sharedFont" then
                edited[key] = id
            end
        end
    end
end
local geometry = 0
for _, part in ipairs(Registry.Parts()) do
    for _, group in ipairs(Registry.GroupsFor(part)) do
        for _, key in ipairs(Registry.SettingsFor(part, group)) do
            local record = Registry.Setting(key)
            if record.geometry then
                geometry = geometry + 1
                Check(Registry.PreviewEdited(record) and Registry.RowId(record, key) == nil, key .. " is not preview-edited")
                Check(edited[key] ~= nil, key .. " has no preview handle that edits it")
            end
        end
    end
end
Check(geometry >= 45, "Chat lists " .. geometry .. " geometry keys")

------------------------------------------------------------------ (b) selection
assert(M.SelectPage("suite_chat"), "the Chat page did not open")
mw:RunTimers(1000)
local ui = assert(mod.nav.ui, "the Chat page has no editor")
-- The page opens on its Looks tab the first time: these checks are about the Chat tab.
mod.adapter.SetHomesTab(ui, "chat")
local chat = assert(P.ChatEditorPreview.Current(), "the Chat page has no preview")
ui.body:SetSize(1500, 700)
ui:Layout()
chat.header:SetSize(700, 600)
P.ChatPreview.Select(chat, nil)
local adapter = mod.adapter
local function Selected() return chat.viewport._selectedHandle end
local function Part() local _, part = mod.nav.Current() return part end
local function Click(handle)
    for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick" }) do
        local run = handle:GetScript(script)
        if run then run(handle, "LeftButton") end
    end
    mw:RunTimers()
end

-- Use the runtime band, including its reuse when the header moves off the tabs.
do
    local private = {}
    local function File(path)
        assert(world:LoadFile(root .. "/" .. path .. ".lua", "MSUF_Suite_Chat", private))
    end
    File("MSUF_Suite_Modules/Surfaces")
    for _, name in ipairs({ "Bootstrap", "Shared", "Appearance", "MinimalChrome" }) do File("MSUF_Suite_Chat/" .. name) end
    local parts, chrome, c = chat.parts, private.Chat, {}
    for key, rule in pairs(P.catalog.chat.rules) do c[key] = rule.default end
    c.headerToolbar, c.separateHeader, c.headerOpacity = true, true, 80
    chrome.StyleStrip(parts, parts.sample, parts.sample, {}, c, 24)
    P.ChatPreviewLinks.Refresh(chat)
    local strip = assert(chat.targets.headerOpacity, "the decorated chat header has no target")
    Check(strip.region == parts.activeStrip and strip:IsVisible() and not strip.canMove, "the separate header is not selectable")
    Check(strip:GetFrameLevel() < chat.targets.tab:GetFrameLevel(), "header covers the draggable tabs")
    Click(strip)
    Check(Selected() == strip and Part() == "tabs" and mod.allSettings.Current(ui).groups.Header.open,
        "the header click missed its appearance settings")
    c.separateHeader = false
    chrome.StyleStrip(parts, parts.sample, parts.sample, {}, c, 24)
    P.ChatPreviewLinks.Refresh(chat)
    Check(chat.targets.headerOpacity == strip and strip:IsVisible(), "moving the strip lost its target")
    Click(chat.targets.tab)
    Check(Selected() == chat.targets.tab and Selected().canMove, "the tab group lost its own selection")
    c.headerOpacity, c.headerBorderSize, c.headerLine = 0, 0, 1
    chrome.StyleStrip(parts, parts.sample, parts.sample, {}, c, 24)
    P.ChatPreviewLinks.Refresh(chat)
    Check(not strip:IsShown(), "an invisible header left a hit target")
end

Check(mod.nav.SelectPart("window"), "the Chat window part did not open")
Check(Selected() == chat.targets.window and Part() == "window", "a part with an element did not select it")
Check(mod.nav.SelectPart("highlight"), "Keyword highlight did not open")
Check(Selected() == nil and Part() == "highlight", "a part without an element kept a preview selection")
Check(adapter.SelectInPreview("input", "inputX"), "inputX did not select the input line")
Check(Selected() == chat.targets.input and Part() == "input", "inputX selected another element")
chat.canvas:GetScript("OnMouseUp")(chat.canvas, "LeftButton")
Check(Selected() == nil and Part() == "chat", "empty canvas did not select Whole chat")
-- A part row under the pointer marks its element with the preview's own hover outline; leaving clears it.
local function Marked()
    for _, handle in ipairs(chat.handles) do
        local edges = handle._suitePreviewSelectionEdges
        if edges and edges.shown then return handle end
    end
end
adapter.Hover(ui, "input", true)
Check(Marked() == chat.targets.input, "hovering the Input part did not mark its element")
adapter.Hover(ui, "input", false)
Check(Marked() == nil, "the hover mark stayed after leaving the row")
adapter.Hover(ui, "noSuchPart", true)
Check(Marked() == nil, "an unknown part marked an element")
-- The Chat addon cannot be loaded here: the typing state still shows, without its animation.
local showMe = chat.showMeRow.buttons
showMe.typing:Click()
Check(chat.showMe == "typing", "the typing state needs the Chat module")
showMe.normal:Click()

------------------------------------------------------------------ (c) grips
local function SpecOf(handle) return chat.grips.opts.spec(handle) end
local rules = P.catalog.chat.rules
adapter.SelectInPreview("window", "windowWidth")
local window = SpecOf(Selected())
Check(window and window.mode == "wh" and window.axes == "xy", "the window has no width and height grips")
local width, height = window.clamp(99999, 1)
Check(width == rules.windowWidth.max and height == rules.windowHeight.min, "the window grip ignores the catalog range")
Check(window.write(500, 260), "the window grip did not write")
Check(P.Get("chat", "windowWidth") == 500 and P.Get("chat", "windowHeight") == 260, "the window grip wrote other values")
assert(P.SetMany("chat", { lockWindowSize = false }))
window = SpecOf(chat.targets.window)
Check(window and window.write(520, 300), "the window grip refused while its size lock is off")
Check(P.Get("chat", "lockWindowSize") == true and P.Get("chat", "windowWidth") == 520
    and P.Get("chat", "windowHeight") == 300, "the window grip did not take the size lock in the same write")
-- A window move turns the anchor on in the same write (Edit Mode's moveValues).
assert(P.SetMany("chat", { lockWindowPosition = false }))
local R = P.ChatPreviewPositions
Check(R.Allowed(chat.targets.window.spec), "the unanchored window refuses a move")
Check(R.Write(chat.targets.window.spec, 40, 50) and P.Get("chat", "lockWindowPosition") == true
    and P.Get("chat", "windowX") == 40 and P.Get("chat", "windowY") == 50, "a window move did not take the anchor")
do
    local spec, native = chat.targets.window.spec, R.NativeWindow
    R.NativeWindow = function() return 40.25, 50.75 end
    for _, pinned in ipairs({ true, false }) do
        for _, axis in ipairs({ "X", "Y" }) do
            assert(P.SetMany("chat", { lockWindowPosition = pinned,
                windowX = pinned and 40.25 or 12, windowY = pinned and 50.75 or 12 }))
            local x, y = R.Read(chat, spec)
            Check(x == 40.25 and y == 50.75, "reading the chat anchor rounded its offsets")
            if axis == "X" then x = 61 else y = 71 end
            Check(R.Write(spec, x, y) and P.Get("chat", "lockWindowPosition")
                and P.Get("chat", "windowX") == x and P.Get("chat", "windowY") == y,
                "editing window" .. axis .. " changed the other offset")
        end
    end
    R.NativeWindow = native
end
Check(R.Reset(chat.targets.window.spec) and P.Get("chat", "lockWindowPosition") == false,
    "Reset position kept the anchor (Edit Mode's reset gives it back)")
assert(P.SetMany("chat", { lockWindowPosition = true, lockWindowSize = true, inputWidth = 0 }))
local input = SpecOf(chat.targets.input)
Check(input and input.axes == "xy", "the input line has no grips")
Check((input.read()) == math.floor(chat.targets.input:GetWidth() + 0.5), "an automatic input width did not start drawn")
Check(input.grow[1] == 0 and input.grow[2] == (P.Get("chat", "inputTop") and 0 or 1), "the input grip grows the wrong way")
assert(P.SetMany("chat", { inputTop = not P.Get("chat", "inputTop") }))
input = SpecOf(chat.targets.input)
Check(input.grow[2] == (P.Get("chat", "inputTop") and 0 or 1), "the input grip ignores the input line's side")
assert(P.SetMany("chat", { inputTop = not P.Get("chat", "inputTop") }))
local line
for _, handle in ipairs(chat.messageHandles) do if handle.hitVisible then line = handle break end end
-- An automatic font size (0) starts the corner drag from the drawn size, for a message line and a tab alike.
do
    local grips, saved, cursor, tab = chat.grips, {}, env.GetCursorPosition, nil
    env.GetCursorPosition = function() return 100, 100 end
    for _, handle in ipairs(chat.handles) do
        if handle.spec.prefix == "tab" and handle.region ~= chat.parts.tabGroup then tab = tab or handle end
    end
    for key, handle in pairs({ fontSize = assert(chat.messageHandles[1], "no message line"), tabFontSize = assert(tab, "no single tab") }) do
        saved[key] = P.Get("chat", key)
        for _, size in ipairs({ 0, 14 }) do
            assert(P.SetMany("chat", { [key] = size }))
            chat.runtimeRefresh()
            local region = P.ChatEditorPreview.FontRegion(handle)
            local path, _, flags = region:GetFont()
            region:SetFont(path, 16, flags)
            assert(grips:Attach(handle), key .. " has no grips")
            grips:Begin(grips.grips[1], "LeftButton")
            local start = grips.active and grips.active.a0
            grips:Cancel()
            Check(start == (size == 0 and 16 or size), key .. " " .. size .. " starts its drag from " .. tostring(start))
        end
    end
    env.GetCursorPosition = cursor
    assert(P.SetMany("chat", saved))
    chat.runtimeRefresh()
    grips:Attach(Selected())
end
if line then
    local font = SpecOf(line)
    Check(font and font.mode == "uniform", "a message line has no font grip")
    Check(font.write(15) and P.Get("chat", "fontSize") == 15, "the font grip did not write fontSize")
end
assert(P.SetMany("chat", { sidebarPanel = false }))
Check(SpecOf(chat.targets.sidebar) == nil, "the sidebar resizes while it is off")
combat = true
Check(SpecOf(chat.targets.window) == nil, "grips in combat")
combat = false

------------------------------------------------------------------ (d) group summary
-- Moved from suite_options_menu_contract (old accordion section summary). The
-- Tabs part is one settings page: a group of more than one row folds (as MSUF
-- 8.0's full list) and starts open, and its rows follow a change.
-- (A closed folding group's summary is checked in suite_nameplates_shell_contract.)
Check(mod.nav.SelectPart("tabs", { tab = "all" }), "the Tabs part did not open in All settings")
mw:RunTimers(1000)
local panel = assert(mod.allSettings.Current(ui), "Tabs has no All settings panel")
local tabsGroup, tabsRows = nil, 0
for _, group in ipairs(panel.order) do
    for _, spec in ipairs(group.plan or {}) do
        if spec.keys[1] == "tabPanel" then tabsGroup = group end
    end
end
for _, spec in ipairs(tabsGroup and tabsGroup.plan or {}) do
    if not spec.note then tabsRows = tabsRows + 1 end
end
if P.EditorHomes.Of(mod) then
    -- The Tabs home (ChatHomesData.lua): "+Place and size" is an open section under its title, no fold.
    Check(tabsGroup and tabsGroup.open and tabsGroup.style == "title" and not (tabsGroup.chevron and tabsGroup.chevron:IsShown()),
        "the Place and size section of the Tabs home does not start open under its title")
else
    Check(tabsGroup and tabsGroup.open and (tabsGroup.style == "fold") == (tabsRows > 1)
        and (tabsGroup.chevron ~= nil and tabsGroup.chevron:IsShown()) == (tabsRows > 1), "a group of the one-page Tabs part does not start open with its fold")
end
local tabRow = panel.rowByKey.tabPanel
Check(tabRow and tabRow.frame:IsShown(), "the Tabs group does not show its tabPanel row")
local tabPanel = P.Get("chat", "tabPanel")
local refreshed = 0
local Refresh = mod.rows.Refresh
mod.rows.Refresh = function(row, ...)
    if row == tabRow then refreshed = refreshed + 1 end
    return Refresh(row, ...)
end
assert(P.SetMany("chat", { tabPanel = not tabPanel }))
mod.allSettings.Refresh(ui)
mod.rows.Refresh = Refresh
Check(refreshed > 0, "the Tabs group's row did not follow a setting change")
assert(P.SetMany("chat", { tabPanel = tabPanel }))
mod.allSettings.Refresh(ui)
-- Moved from suite_options_menu_contract: the chat font picker (All settings row)
-- shows the inherited MSUF default first and offers Blizzard's chat font once.
local fontPart = assert(mod.registry.PartOf("font"), "the chat font has no part")
Check(mod.nav.SelectPart(fontPart.key, { tab = "all" }), "the chat font part did not open")
mw:RunTimers(1000)
mod.allSettings.Reveal(ui, "font")
mw:RunTimers(1000)
local chatFont
local fontRow = assert(mod.allSettings.Current(ui), "no All settings panel").rowByKey.font
for _, widget in ipairs(fontRow and fontRow.widgets or {}) do
    if widget._msuf2ControlKind == "dropdown" and type(widget.values) == "table" then chatFont = widget end
end
Check(chatFont and chatFont.values[1] and chatFont.values[1].text == "MSUF global font (default)",
    "chat font picker must show the inherited MSUF default")
local blizzardFonts = 0
for _, entry in ipairs(chatFont.values) do
    if entry.value == "__BLIZZARD_CHAT_FONT__" then blizzardFonts = blizzardFonts + 1 end
end
Check(blizzardFonts == 1, "chat font picker must offer Blizzard's font once")
------------------------------------------------------------------ (e) exact size fields
local Props = P.ChatPreviewProperties
assert(P.SetMany("chat", { lockWindowSize = true, windowWidth = 500, windowHeight = 260 }))
chat.runtimeRefresh()
Check(adapter.SelectInPreview("window", "windowHeight"), "windowHeight did not select the window")
local fields = Props.Fields(chat, Selected())
Check(#fields == 2 and fields[1].key == "windowWidth" and fields[2].key == "windowHeight", "the window has no W/H fields")
Check(chat.properties:IsShown(), "the size fields are hidden for the selected window")
local widthField = chat.properties.fields["windowWidth|width"]
Check(widthField and widthField.box and Props.Read(widthField.entry) == 500, "the W field shows another value")
MenuWorld.FireScript(widthField.box, "OnEditFocusGained")
widthField.box:SetText("640")
MenuWorld.FireScript(widthField.box, "OnEditFocusLost")
Check(P.Get("chat", "windowWidth") == 640, "the W field did not write windowWidth")
assert(P.SetMany("chat", { lockWindowSize = false }))
MenuWorld.FireScript(widthField.box, "OnEditFocusGained")
widthField.box:SetText("600")
MenuWorld.FireScript(widthField.box, "OnEditFocusLost")
Check(P.Get("chat", "windowWidth") == 600 and P.Get("chat", "lockWindowSize") == true,
    "the W field did not take the size lock in the same write")
Check(Props.FieldFor(chat, "windowHeight") ~= nil, "the H field is not reachable for its key")
for _, handle in ipairs(chat.messageHandles) do
    if handle.hitVisible then
        local list = Props.Fields(chat, handle)
        Check(#list == 1 and list[1].key == "fontSize", "a message line has no Font size field")
        break
    end
end

------------------------------------------------------------------ (f) bubbles and messenger
local Extras = P.ChatPreviewExtras
assert(P.SetMany("chat", { styleBubbles = false }))
chat.runtimeRefresh()
local toolbar = chat.previewToolbar
Check(not Extras.Available("bubbles") and not toolbar.views.bubbles:IsShown(), "the bubbles view shows while bubbles are off")
assert(P.SetMany("chat", { styleBubbles = true, bubbleOwnNearby = false, bubbleMaxWidth = 300 }))
chat.runtimeRefresh()
Check(Extras.Available("bubbles") and toolbar:IsShown() and (toolbar.views.bubbles:IsShown() or toolbar.viewMenu:IsShown() and toolbar.views.bubbles.toolbarShown)
    and not toolbar.views.messenger.toolbarShown, "the preview toolbar has no bubbles view")
Check(mod.nav.SelectPart("bubbles"), "the Speech bubbles part did not open")
Check(chat.view == "bubbles" and Selected() == chat.targets.bubbleNearby and Part() == "bubbles",
    "selecting the bubbles part did not select its first bubble")
Check(not chat.stage:IsShown() and chat.views.bubbles.stage:IsShown(), "the bubbles view did not replace the chat window")
if P.supportsDropdownPreview then
    local field = env.CreateFrame("Frame", nil, chat.viewport)
    local label = chat.views.bubbles.bubbles[1].text
    local saved, original, resolve = P.Get("chat", "bubbleFont"), label:GetFont(), P.Suite.ResolveFont
    P.Suite.ResolveFont = function(font)
        if font == "first" or font == "second" then return font end
        return resolve(font)
    end
    P.BindDropdownPreview(field, { previewModule = "chat", previewKey = function() return "bubbleFont" end })
    for _, font in ipairs({ "first", "second" }) do
        field._msuf2DropdownPaint(font)
        Check(label:GetFont() == font and P.Get("chat", "bubbleFont") == saved, "speech bubble missed hover " .. font)
    end
    field._msuf2DropdownPaint(nil)
    P.Suite.ResolveFont = resolve
    Check(label:GetFont() == original, "closing the font dropdown did not restore the speech bubble")
end
do
    local label = chat.views.bubbles.bubbles[1].text
    local global = P.Suite.GlobalFontPath()
    for _, key in ipairs({ "bubbleFont", "bubbleFontNearby" }) do
        local function Choose(value)
            assert(P.SetMany("chat", { bubbleOwnNearby = key == "bubbleFontNearby", [key] = value }))
            Extras.Refresh(chat)
            return label:GetFont()
        end
        -- Unknown file paths survive import but use the safe global fallback until registered.
        local missing = "Fonts/Picked.ttf"
        Check(Choose(missing) == global and P.Get("chat", key) == missing, key .. " lost the missing face or its fallback")
        local custom = 0
        for _, entry in ipairs(M.GlobalPage.FontValues(false)) do
            local actual = Choose(entry.value)
            Check(actual == P.Suite.ResolveFont(entry.value), key .. " missed registered preview " .. entry.value)
            if actual ~= global then custom = custom + 1 end
        end
        Check(custom > 0, key .. " tested no distinct custom font")
        local path, size = Choose("__BLIZZARD_CHAT_FONT__")
        Check(path == "NativeBubble.ttf" and size == Extras.Look(Extras.Sources()[1], "size"), key .. " missed Blizzard preview")
        Check(Choose("") == global, key .. " missed inherited preview")
    end
    assert(P.SetMany("chat", { bubbleOwnNearby = true, bubbleNearbyOutline = 3, bubbleNearbyRendering = 2 }))
    Extras.Refresh(chat)
    Check(select(3, label:GetFont()) == "THICKOUTLINE,MONOCHROME", "speech bubble ignored its own rendering")
    assert(P.SetMany("chat", { bubbleOwnNearby = false }))
    Extras.Refresh(chat)
end
local bubble = SpecOf(Selected())
Check(bubble and bubble.edges and bubble.edges.axes == "x" and bubble.edges.write(360) and P.Get("chat", "bubbleMaxWidth") == 360,
    "a bubble in the shared look did not size the shared width")
assert(P.SetMany("chat", { bubbleOwnNearby = true }))
chat.runtimeRefresh()
adapter.SelectInPreview("bubbleNearby", "bubbleWidthNearby")
bubble = SpecOf(Selected())
Check(bubble and bubble.edges.write(280) and P.Get("chat", "bubbleWidthNearby") == 280 and P.Get("chat", "bubbleMaxWidth") == 360,
    "a bubble in its own look did not size its own width")
Check(bubble.mode == "uniform" and bubble.edges and bubble.write(18) and P.Get("chat", "bubbleSizeNearby") == 18,
    "a bubble's corner grips do not size its own text")
Check(#P.ChatPreviewProperties.Fields(chat, Selected()) == 2, "a bubble has no W and Font size fields")
Check(adapter.SelectInPreview("bubbles", "bubbleMaxWidth") and Selected() ~= chat.targets.bubbleNearby,
    "the shared width selected a bubble in its own look")
Check(adapter.SelectInPreview("bubbles", "bubbleFontSize") and SpecOf(Selected()).write(16)
    and P.Get("chat", "bubbleFontSize") == 16, "the shared bubble text size has no grip")
mod.nav.SelectPart("window")
Check(mod.nav.Reveal("bubbleWidthYell") and chat.view == "bubbles" and Selected() == chat.targets.bubbleYell,
    "a search hit on a bubble width did not select its bubble")
Click(chat.targets.bubbleYell)
Check(Selected() == chat.targets.bubbleYell and Part() == "bubbles", "a click on a bubble did not select the bubbles part")
chat.canvas:GetScript("OnMouseUp")(chat.canvas, "LeftButton")
Check(Selected() == nil and Part() == "bubbles", "empty canvas in the bubbles view did not select Speech bubbles")
mod.nav.SelectPart("window")
assert(toolbar:ChooseView("bubbles"))
Check(chat.view == "bubbles" and Part() == "bubbles", "the toolbar's bubbles view did not select Speech bubbles")
Check(mod.nav.SelectPart("window") and chat.view == "chat" and Selected() == chat.targets.window,
    "a chat part did not bring the chat window back")
assert(P.SetMany("chat", { styleBubbles = false }))
Check(P.Available("chatMessenger"), "the messenger fixture is not available")
do
    assert(P.Set("chatMessenger", "enabled", true))
    chat.runtimeRefresh()
    Check(mod.nav.SelectPart("messenger") and chat.view == "messenger" and Selected() == chat.targets.messenger,
        "the messenger part did not select the messenger")
    mod.nav.SelectPart("window")
    assert(toolbar:ChooseView("messenger"))
    Click(chat.targets.messenger)
    Check(chat.view == "messenger" and Part() == "messenger", "a click on the messenger did not select its part")
    local messenger = SpecOf(Selected())
    Check(messenger and messenger.axes == "xy" and messenger.write(600, 400), "the messenger has no W/H grips")
    Check(P.Get("chatMessenger", "width") == 600 and P.Get("chatMessenger", "height") == 400, "messenger grips wrote other values")
    Check(adapter.SelectInPreview("messenger", "chatMessenger:fontSize") and Selected() == chat.targets.messengerText,
        "the messenger text size did not select the messenger text")
    local text = SpecOf(Selected())
    Check(text and text.mode == "uniform" and text.write(15) and P.Get("chatMessenger", "fontSize") == 15,
        "the messenger text has no font grip")
    assert(P.SetMany("chatMessenger", { fontOutline = 3, fontRendering = 2, textColor = "00ff00" }))
    Extras.Refresh(chat)
    local label = chat.views.messenger.messenger.text
    local r, g, b = label:GetTextColor()
    Check(select(3, label:GetFont()) == "THICKOUTLINE,MONOCHROME" and r == 0 and g == 1 and b == 0, "messenger text style")
    mod.nav.SelectPart("window")
    Check(mod.nav.Reveal("chatMessenger:height") and chat.view == "messenger" and Selected() == chat.targets.messenger,
        "a search hit on the messenger height did not select the messenger")
    assert(P.Set("chatMessenger", "enabled", false))
    chat.runtimeRefresh()
    Check(chat.view == "chat", "the messenger view stayed after the messenger was turned off")
end

------------------------------------------------------------------ (g) true sample lines
env.GetClassAtlas = function(class) return "classicon-" .. class:lower() end
local Text = P.ChatPreviewText
local c = P.S.Config("chat")
assert(P.SetMany("chat", { allTimestamps = true, timestampFormat = "[%H:%M]", shortenChannels = true,
    showClassIcons = true, showItemIcons = true, linkURLs = true, highlightKeywords = true, highlightWords = "pull",
    highlightColor = "ff3366", headerClock = true, headerClock24Hour = true, coloredUnreadTabs = true }))
local lines = Text.Lines(c)
local count = select(2, lines:gsub("\n", "")) + 1
Check(count == 12, "the sample has " .. count .. " lines")
local stamp = (env.date or os.date)("[%H:%M]")
Check(select(2, lines:gsub(stamp:gsub("%p", "%%%0"), "")) == 12, "a sample line has no timestamp")
Check(lines:find("[G]", 1, true) and lines:find("[P]", 1, true), "channel prefixes are not shortened")
Check(lines:find("|A:classicon-mage:12:12|a ", 1, true), "no class icon before the sender")
local function Count(text) return select(2, lines:gsub(text:gsub("%p", "%%%0"), "")) end
Check(Count("|A:classicon-") == 11, "a line with a sender has no class icon")
Check(Count("[4]") == 2 and Count("[4. Trade]") == 0, "the world channel is not shortened to its number")
Check(Count("|cffabd473" .. stamp) == 0, "the whisper's time is drawn in the sender's class color")
Check(lines:find("|TInterface\\Icons\\INV_Misc_Rune_01:0|t ", 1, true), "no item icon before the item link")
Check(lines:find("|Hmsufurl:", 1, true), "the URL is not a link")
Check(lines:find("|cffff3366pull|r", 1, true), "the keyword is not highlighted")
local header = { headerToolbar = c.headerToolbar, separateHeader = c.separateHeader }
assert(P.SetMany("chat", { channelShortcuts = "Guild=G; Trade = T", timestampFormat = "%H:%M", headerToolbar = true, separateHeader = true }))
lines = Text.Lines(c)
Check(Count("[T]") == 2, "the world channel shortcut does not show")
Check(Count("|cff" .. c.tabInactiveColor .. (env.date or os.date)("%H:%M")) == 12, "a sample line's time is not muted")
assert(P.SetMany("chat", { channelShortcuts = "", timestampFormat = "[%H:%M]", headerToolbar = header.headerToolbar,
    separateHeader = header.separateHeader }))
assert(P.SetMany("chat", { allTimestamps = false, shortenChannels = false, showClassIcons = false, showItemIcons = false,
    linkURLs = false, highlightKeywords = false, colorMentionNames = true }))
lines = Text.Lines(c)
Check(not lines:find("|A:", 1, true) and not lines:find("|T", 1, true) and not lines:find("|H", 1, true),
    "tools that are off still decorate the sample")
Check(Count("[4. Trade]") == 2, "the world channel is shortened while shortening is off")
Check(lines:find("Lyria|r", 1, true) and lines:find("has come online", 1, true), "no class colored name or system line")
if P.supportsDropdownPreview then
    local field = env.CreateFrame("Frame", nil, chat.viewport)
    local row = P.ChatRows.Timestamp("suite_chat_timestamps_text")
    local native = row.get()
    chat.runtimeRefresh()
    local before = chat.parts.text
    Check(row.previewModule == "chat", "the native timestamp dropdown has no preview")
    P.BindDropdownPreview(field, row)
    for _, format in ipairs({ "[first]", "[second]" }) do
        field._msuf2DropdownPaint(format)
        Check(chat.parts.text:find(format, 1, true) and row.get() == native, "timestamp trial did not stay in the preview")
    end
    field._msuf2DropdownPaint(nil)
    Check(chat.parts.text == before and row.get() == native, "native timestamp did not restore")
end
Check(Text.Clock(c):match("^%d%d:%d%d$"), "the 24-hour clock is not drawn as the game draws it")
local marker = Text.Unread(chat.parts, c)
Check(marker and marker:IsShown() and marker:GetParent() == chat.parts.tabs[2], "no unread marker on the other tab")
assert(P.SetMany("chat", { headerClock = false, coloredUnreadTabs = false, colorMentionNames = false }))

------------------------------------------------------------------ (h) live samples
local Motion = P.ChatPreviewMotion
assert(P.SetMany("chat", { messageFading = true, messageTimeVisible = 120, messageFadeDuration = 2,
    idleSeconds = 300, idleAlpha = 20, idleFadeDuration = 1, minimalChrome = false }))
local function Near(a, b) return math.abs(a - b) < 1e-6 end
c.idleFadeIn = .4
local _, start = Motion.Alphas(c, .8)
local _, middle = Motion.Alphas(c, 1)
local _, finish = Motion.Alphas(c, 1.21)
Check(Near(start, .2) and Near(middle, .6) and Near(finish, 1), "window fade-in preview")
c.idleFadeIn = 0
local linesAlpha, idleAlpha = Motion.Alphas(c, .8 + 2.9)
Check(linesAlpha == 1 and idleAlpha == 1, "the samples fade before the compressed wait")
linesAlpha, idleAlpha = Motion.Alphas(c, .8 + 3 + 1)
Check(Near(linesAlpha, .5) and Near(idleAlpha, .2), "the fades do not keep their real length")
chat.runtimeRefresh()
local driver = chat.motion
Check(driver and driver.movers.chat, "the live samples are not on the shared driver")
local frame = driver.frame
local tick = frame:GetScript("OnUpdate")
Check(tick ~= nil and driver.armed, "the shared driver is not armed while samples run")
do
    chat.liveTime = .8 + 3.5
    tick(frame, 1)
    Check(chat.parts.textClip:GetAlpha() < 1 and chat.parts.sample:GetAlpha() < 1, "the driver did not fade the sample")
    -- Paused (another view shows): the driver's movers wait.
    local view, time = chat.view, chat.liveTime
    chat.view = "bubbles"
    tick(frame, 1)
    Check(chat.liveTime == time, "a paused driver ran its movers")
    chat.view = view
    -- Stopped (hide, combat): the driver's rest hook shows the chat as in use again.
    driver:Stop()
    Check(chat.parts.textClip:GetAlpha() == 1 and chat.parts.sample:GetAlpha() == 1, "a stopped driver left the chat faded")
    driver:Refresh()
end
assert(P.SetMany("chat", { minimalChrome = true }))
chat.runtimeRefresh()
Check(chat.liveState and chat.liveState.chrome == 0, "Minimal chat style does not show at rest")
assert(P.SetMany("chat", { messageFading = false, idleSeconds = 0, minimalChrome = false }))
chat.runtimeRefresh()
Check(not driver.movers.chat and not driver.armed and chat.parts.sample:GetAlpha() == 1,
    "the driver still runs with every live sample off")

------------------------------------------------------------------ (i) MSUF Colors
-- The Chat colors' section on MSUF's Colors page is a note with "Edit in Chat" (one loop for every
-- editor module, Menu/Colors.lua): suite_editor_shell_contract.lua chat checks it lands on a part
-- with the colors shortcut.
Check(P.EditorRegistry.Get("chat") ~= nil and P.EditorColorsNote ~= nil, "the MSUF Colors page still lists the Chat colors")
print(("Chat preview geometry %s: %d checks"):format(flavor, checks))
