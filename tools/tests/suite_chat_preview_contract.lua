local root = assert(arg[1]):gsub("\\", "/")
local flavor, host = arg[2] or "Mainline", arg[3] or root .. "/../MidnightSimpleUnitFrames"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "deDE", beforeCore = function(world)
    local widgets = world.widgets.Methods
    widgets.IsProtected = widgets.IsProtected or function() return false end
    widgets.SetPassThroughButtons = widgets.SetPassThroughButtons or function(self, ...) self.fixturePassThrough = { ... } end
    -- The host window draws caption glyphs with native Line methods.
    widgets.SetThickness = widgets.SetThickness or function(self, thickness) self.fixtureThickness = thickness end
    widgets.SetStartPoint = widgets.SetStartPoint or function(self, ...) self.fixtureStartPoint = { ... } end
    widgets.SetEndPoint = widgets.SetEndPoint or function(self, ...) self.fixtureEndPoint = { ... } end
end })
local env, M, world = mw.env, mw.M, mw.world
-- The shared Forever fixture only supplies the active talent group.
env.C_SpecializationInfo.GetSpecialization = env.C_SpecializationInfo.GetSpecialization or function() return nil end
world.widgets.Methods.GetUnboundedStringWidth = function(self) return self:GetStringWidth() end
world.widgets.Methods.GetWrappedWidth = function(self) return self:GetStringWidth() end
world.widgets.Methods.SetPropagateKeyboardInput = function() end
local checks = 0
local function Check(value, text) checks = checks + 1 assert(value, text) end
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local create, combat, cursorX, cursorY = env.CreateFrame, false, 100, 100
env.CreateFrame = function(kind, name, parent, ...)
    Check(not parent or not parent:IsObjectType("FontString") and not parent:IsObjectType("Texture"), "native CreateFrame parent is not a Frame")
    return create(kind, name, parent, ...)
end
env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return false end
env.MOVING_CHATFRAME = false
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.GetCursorPosition = function() return cursorX, cursorY end
local tabSlot = true
env.FCF_CanOpenNewWindow = function() return tabSlot end
env.FCF_IsChatWindowIndexReserved = function(index) return index <= 3 end
env.FCF_IsChatWindowIndexActive = function(index)
    local frame = env["ChatFrame" .. index]
    return frame and (frame:IsShown() or frame.isDocked)
end
env.IsBuiltinChatWindow = function(frame) return frame == env.ChatFrame1 end
env.Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) local on = name:find("^MSUF") ~= nil return on, on end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
env.BNGetNumFriends = function() return 0, 3 end
env.C_FriendList = { GetNumOnlineFriends = function() return 2 end }
for _, name in ipairs({ "QuickJoinToastButton", "ChatFrameChannelButton", "TextToSpeechButton", "ChatFrameMenuButton" }) do
    env[name] = env.CreateFrame("Button", name, env.UIParent)
end
local function File(path, addon, ns)
    local mutation = arg[4]
    local patches = {
        messagePriority = { "ChatPreview.lua", "ui.addHandle(ui, line, spec, 2)", "ui.addHandle(ui, line, spec, -1)" },
        messageHover = { "ChatPreview.lua", "local highlighted = hovered or selected", "local highlighted = selected" },
        nativeDrag = { "ChatPreview.lua", "manualDrag = true, ", "" },
        clickThreshold = { "ChatPreview.lua", "pixels = true, threshold = 4", "threshold = 2" },
        follow = { "ChatPreview.lua", 'follow = handle.follow, ', '' },
        sidebarHandle = { "ChatPreview.lua", '{ id = "sidebar", control', '{ id = "sidebarBody", control' },
        previewCombat = { "MSUF_Suite_Chat/Positions.lua", 'not self.preview and C.LayoutLocked()',
            'C.LayoutLocked()', 'function C.OffsetNative(self, region, x, y)' },
        parent = { "ChatPreview.lua", 'region:IsObjectType("FontString") and region:GetParent() or region', 'region' },
        static = { "ChatPreviewPositions.lua", '    if not spec.prefix then return 0, 0 end', '' },
        clipping = { "ChatPreview.lua", 'ui.canvas:SetClipsChildren(true)', 'ui.canvas:SetClipsChildren(true) ui.viewport:SetClipsChildren(true)' },
        resize = { "ChatPreview.lua", 'if not token or token.width ~= ui.width or token.scale ~= Scale(ui, handle) then', 'if not token then' },
        origin = { "ChatPreviewPositions.lua", 'if spec.icon and not P.Get(ID, spec.prefix .. "Moved") then', 'if false then' },
        reset = { "ChatPreviewPositions.lua", 'if spec.icon then values[prefix .. "Moved"] = false end', '' },
        profile = { "ChatPreview.lua", 'token.current() and token.config == P.S.Config(ID)', 'true' },
        toolLink = { "ChatPreviewLinks.lua", '"headerToolbar", "copyMessages", "toolbarLocked"',
            '"headerToolbar", "inputHeight", "toolbarLocked"' },
        clockLink = { "ChatPreviewLinks.lua", 'handle:SetShown(region:IsShown())', '' },
        -- P3 (owner default): the unanchored window moves and takes the anchor, as in Edit Mode.
        navigationPlacement = { "ChatPreviewPositions.lua", 'spec.gate or spec.lock or spec.prefix', 'spec.gate or spec.prefix' },
        navigationEnable = { "ChatPreviewPositions.lua", 'if anchor and not fixed then', 'if spec.icon and not fixed then' },
        navigationCombat = { "ChatEditorPreview.lua", 'if chat.inCombat or P.Combat() then return false end', '' },
        partSelect = { "ChatEditorPreview.lua", 'if meta then return meta.part, handle end', 'if false then return meta.part, handle end' },
        axisProfile = { "ChatPreview.lua", 'if Valid() then return handler(...) end', 'if true then return handler(...) end' },
    }
    local patch = patches[mutation]
    if mutation == "original" and path == "MSUF_Suite_Options/Pages/Chat/Chat.lua" or patch and path:sub(-#patch[1]) == patch[1] then
        local sourcePath = mutation == "original" and assert(arg[5]) .. "/" .. path or root .. "/" .. path
        local sourceFile = assert(io.open(sourcePath, "rb"))
        local source = sourceFile:read("*a") sourceFile:close()
        if patch then
            local start = patch[4] and assert(source:find(patch[4], 1, true)) or 1
            local first, last = source:find(patch[2], start, true)
            assert(first, "mutation site missing")
            source = source:sub(1, first - 1) .. patch[3] .. source:sub(last + 1)
        end
        local chunk = assert(loadstring(source, "@" .. sourcePath))
        setfenv(chunk, env)(addon, ns)
        return
    end
    local ok, message = world:LoadFile(root .. "/" .. path, addon, ns)
    assert(ok, tostring(message))
end
local function Load(addon, ns)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a") file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then File(addon .. "/" .. line:gsub("\\", "/"), addon, ns) end
    end
end
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.CanOpenNativeWindow = function() return not combat end
local c = Suite.Suite.Config("chat")
c.enabled, c.lockWindowPosition, c.copyMessages = true, true, true
-- Real surface/font providers and Chat painters; do not enable native Chat.
File("MSUF_Suite_Modules/Runtime.lua", "MSUF_Suite_Modules", {})
File("MSUF_Suite_Modules/Surfaces.lua", "MSUF_Suite_Modules", {})
local runtime = { NS = Suite, Suite = Suite.Suite }
for _, file in ipairs({ "Shared", "HeaderClock", "InputAnimation", "Appearance", "MinimalChrome", "Unread", "Sidebar", "Copy", "Positions", "Floating", "ToolbarGeometry", "Toolbar", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    File("MSUF_Suite_Chat/" .. file .. ".lua", "MSUF_Suite_Chat", runtime)
end
if arg[4] == "positions" then return { runtime = runtime, env = env, Suite = Suite, world = world, c = c } end
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
Support.InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
-- Cold provider rows come from the Chat editor registry (pattern v2): each
-- preview X/Y key lands on its part and group (the hit selects the element),
-- and a part's row opens that part.
local mod = assert(P.EditorRegistry.Modules().chat, "Chat has no editor registry")
do
    local sections = {
        [P.Tr("Tabs")] = "suite_chat_tabs",
        [P.Tr("Input line")] = "suite_chat_input",
        [P.Tr("Messages")] = "suite_chat_messages",
    }
    local positions, found = {}, {}
    Check(not M.cache.suite_chat, "cold Chat search test started after page construction")
    for _, row in ipairs(P.SearchRows()) do
        if row.pageKey == "suite_chat" then
            local key = row.settingKey and row.settingKey:match("^msufsuite%.chat%.(.+[XY])$")
            local record = key and mod.registry.Setting(key)
            if record and record.geometry then
                local part, group = mod.registry.PartOf(key)
                Check(row.sectionId == mod.registry.SectionId(part, group), "cold Chat coordinate missed its part: " .. key)
                positions[key] = true
            elseif row.kind == "section" and sections[row.label] then
                Check(row.sectionId == sections[row.label], "Chat part search was redirected: " .. row.label)
                found[row.label] = true
            end
        end
    end
    local count = 0
    for _ in pairs(positions) do count = count + 1 end
    Check(count == 24, "cold Chat provider omitted coordinate targets")
    for label in pairs(sections) do Check(found[label], "cold Chat provider omitted part: " .. label) end
    Check(not M.cache.suite_chat, "cold Chat provider built the page")
end
Check(P.ChatPreview ~= nil, "Chat interactive preview is missing")
local ui, build = nil, P.ChatPreview.Build
P.ChatPreview.Build = function(...)
    ui = build(...)
    return ui
end
Check(M.SelectPage("suite_chat"), "Chat page cannot open")
mw:RunTimers()
local ctx, E, R = M.cache.suite_chat, P.ChatPreview, P.ChatPreviewPositions
assert(ui, "Chat page did not build its interactive preview")
local parts = ui.parts
Check(ui.kit.host == ui.host and ui.handles == ui.kit.list, "preview bypassed the shared kit")
Check(parts.visual and parts.previewOwner and not next(runtime.Chat.M.visuals), "preview owns live chat visual state")
Check(ui.messageHandles and #ui.messageHandles == #parts.messageLines, "each demo message needs its own hit target")
Check(#parts.icons == 7 and #ui.handles == 27 and #parts.messageLines == 12, "preview omitted interactive elements")
Check(ui.targets.sidebar and ui.targets.sidebar.region == parts.sidebar and not ui.targets.sidebar.canMove,
    "sidebar body is not selectable")
-- True preview (pattern v2): no layer rail, one editing hint, no caption as a chat line.
Check(ui.chips == nil and ui.layerButtons == nil and ui.layers == nil and ui.hint and ui.hint:GetText() == P.Tr("Click a part to change it"),
    "Chat preview lost its editing hint or built a layer rail")
Check(parts.text:find("Kaelith", 1, true) and not parts.text:find("stay native", 1, true),
    "the preview still shows a caption as a chat line")
Check(ui.canvas.clipsChildren ~= false, "preview art has no clip owner")
Check(not ui.viewport.clipsChildren, "selection toolbar is clipped below its own viewport")
do
    local actions = ui.zoom.actions
    actions[5].run()
    Check(ui.zoom.current == 1 and ui.stage:GetScale() == 1, "the native Chat stage ignored Real size")
    for step = 1, 3 do actions[4].run() end
    Check(ui.zoom.current == 2 and ui.stage:GetScale() == 2, "200% Chat readout does not match the painted native window")
    actions[1].run()
    local fit = ui.stage:GetScale()
    Check(math.abs(fit - ui.zoom.current) < .001 and ui.stage:GetWidth() * fit <= ui.viewport:GetWidth() + 1,
        "Fit leaves Chat outside its canvas or reports a different scale")
end
-- The column can show before the window has placed the sample, so its first paint finds no rect to fit: it fits
-- the window alone (ChatPreviewPaint Visible) and stays unmeasured. Shown again, the sample is painted and fitted.
do
    local getLeft, fit = parts.sample.GetLeft, ui.stage:GetScale()
    parts.sample.GetLeft = function() return nil end
    ui.stage:SetScale(1)
    ui.zoom.current = 1
    ui.runtimeRefresh()
    Check(parts.painter == nil and ui.stage:GetScale() ~= 1 and math.abs(ui.stage:GetScale() - ui.zoom.current) < .001,
        "a paint without a rect did not fit the window alone, or counted as measured")
    parts.sample.GetLeft = getLeft
    Check(M.SelectPage("home") and M.SelectPage("suite_chat"), "could not reopen Chat")
    -- The fixture does not dispatch OnShow to the page; the client does.
    ctx.wrapper:GetScript("OnShow")(ctx.wrapper)
    mw:RunTimers()
    Check(math.abs(ui.stage:GetScale() - fit) < .001 and math.abs(ui.zoom.current - fit) < .001,
        "the sample is not painted and fitted after the column shows")
end
local bridge = M.SearchBridge
-- A click on a preview element selects its part in the inspector (pattern v2).
local Meta = P.ChatPreviewMeta
local function PartNow()
    local _, shown = mod.nav.Current()
    local item = mod.nav.ui.checklistItem
    if item then assert(item.checklistParent.key == shown, "checklist item opened outside its parent") end
    return item and item.key or shown
end
local function HandleId(handle) return handle.spec.id or handle.spec.prefix or handle.spec.control end
for _, handle in ipairs(ui.handles) do
    if handle:IsVisible() and handle.hitVisible ~= false then
        mod.nav.SelectPart("chat")
        handle:GetScript("OnMouseDown")(handle, "LeftButton")
        handle:GetScript("OnMouseUp")(handle, "LeftButton")
        handle:GetScript("OnClick")(handle, "LeftButton")
        mw:RunTimers()
        local meta = Meta.handles[HandleId(handle)]
        Check(meta and PartNow() == meta.part, "preview click missed its part: " .. tostring(HandleId(handle)))
    end
end
-- Being unable to move an element must not prevent opening its settings.
Check(P.Set("chat", "lockWindowPosition", false), "navigation fixture could not unlock window")
E.Select(ui, ui.targets.window)
Check(ui.selection:IsShown() and ui.selection.openButton:IsEnabled(), "Open settings is disabled for the unlocked chat window")
-- Owner default (P3): like MSUF Edit Mode, moving the unanchored window takes the anchor in the same write.
Check(ui.selection.resetButton:IsEnabled() and ui.selection.axisX.minusButton:IsEnabled(), "the unanchored window refuses position edits")
-- Visiting an exact field without changing its displayed value must not take ownership of an automatic position.
local function FocusEdit(input, text)
    input:GetScript("OnEditFocusGained")(input)
    input:SetText(text)
end
local function Enter(input)
    input:GetScript("OnEnterPressed")(input)
    mw:RunTimers()
end
local function VisitAxes()
    local steps = #M.historyUndo
    local function Visit(input, action)
        input:GetScript("OnEditFocusGained")(input)
        input:GetScript(action)(input)
        mw:RunTimers()
    end
    local x = ui.selection.axisX.edit
    Visit(x, "OnEnterPressed")
    if x:GetScript("OnTabPressed") then Visit(x, "OnTabPressed") end -- Only the newer host supports Tab.
    Visit(ui.selection.axisY.edit, "OnEditFocusLost")
    Check(#M.historyUndo == steps, "unchanged X/Y created a history entry")
end
-- The selection bar rounds its display. Editing one coordinate must preserve the other as stored,
-- including a fractional offset already present on a sidebar icon whose current step is 1.
local function ChangeOneAxis(handle)
    local config, prefix = P.S.Config("chat"), handle.spec.prefix
    local x, y = prefix .. "X", prefix .. "Y"
    for _, editX in ipairs({ true, false }) do
        config[x], config[y] = editX and 12 or -12.42, editX and 34.42 or 34
        E.Select(ui, handle)
        local input = editX and ui.selection.axisX.edit or ui.selection.axisY.edit
        FocusEdit(input, editX and "13" or "35")
        Enter(input)
        Check(P.Get("chat", x) == (editX and 13 or -12.42) and P.Get("chat", y) == (editX and 34.42 or 35),
            prefix .. " edit rounded the other coordinate")
    end
end
do
    local wx, wy = P.Get("chat", "windowX"), P.Get("chat", "windowY")
    VisitAxes()
    Check(not P.Get("chat", "lockWindowPosition") and P.Get("chat", "windowX") == wx and P.Get("chat", "windowY") == wy,
        "unchanged window fields took the anchor from Blizzard")
    local input = ui.selection.axisX.edit
    local movedX = tonumber(input:GetText()) + 1
    FocusEdit(input, tostring(movedX))
    Enter(input)
    Check(P.Get("chat", "windowX") == movedX and P.Get("chat", "lockWindowPosition") == true,
        "a move of the unanchored window did not take the anchor")
    ChangeOneAxis(ui.targets.window)
    Check(P.SetMany("chat", { lockWindowPosition = false, windowX = wx, windowY = wy }), "anchor fixture restore failed")
end
-- The selected window shows where it stands on the screen: X and Y run from the bottom left corner to the window's own corner,
-- and the outline around it is the whole chat with its tabs, sidebar and input line.
do
    local map = ui.screenMap
    Check(map and map:IsShown(), "the selected chat window shows no screen map")
    local saved = { P.Get("chat", "windowX"), P.Get("chat", "windowY") }
    local function Rect(region)
        local _, relative, _, x, y = region:GetPoint(1)
        return relative == map and x, y, region:GetWidth(), region:GetHeight()
    end
    local screen, unit = env.UIParent, map:GetWidth() / env.UIParent:GetWidth()
    Check(math.abs(map:GetHeight() - screen:GetHeight() * unit) < 1, "the map has another shape than the screen")
    -- The neutral host chat stub reports a zero scale. Give the map a real window at a different scale than the screen.
    local originalChat = env.ChatFrame1
    env.ChatFrame1 = env.CreateFrame("Frame", nil, screen)
    env.ChatFrame1:SetScale(.9)
    local chat = env.ChatFrame1:GetEffectiveScale() / screen:GetEffectiveScale() * unit
    local function Inside()
        for _, piece in ipairs({ map.window, map.total, map.across, map.up }) do
            if piece:IsShown() then
                local x, y, w, h = Rect(piece)
                Check(x >= 1 and y >= 1 and x + w <= map:GetWidth() - .99 and y + h <= map:GetHeight() - .99,
                    "the window map draws over its border or outside the screen")
            end
        end
    end
    for _, at in ipairs({ { 4000, 3000 }, { -4000, -3000 }, { -14, 80 }, { 80, 70 } }) do
        Check(R.Write(ui.targets.window.spec, at[1], at[2]), "offscreen map setup failed")
        E.Select(ui, ui.targets.window)
        Inside()
        Check(P.Get("chat", "windowX") == at[1] and P.Get("chat", "windowY") == at[2], "the map clamped the stored offsets")
    end
    R.PaintMap(ui, ui.targets.window, 4000, -3000)
    Inside()
    R.PaintMap(ui, ui.targets.window, 0, 0)
    Check(map.window:IsShown() and map.across:IsShown() and map.up:IsShown() and map.total:IsShown(),
        "returning from an offscreen drag did not restore the map")
    for _, at in ipairs({ { 40, 60 }, { 40, 300 }, { 200, 300 } }) do
        Check(P.ChatPreviewPositions.Write(ui.targets.window.spec, at[1], at[2]), "the map fixture could not move the window")
        E.Select(ui, ui.targets.window)
        local x, y, width, height = Rect(map.window)
        Check(math.abs(x - at[1] * chat) < .01 and math.abs(y - at[2] * chat) < .01 and width > 0 and height > 0,
            "the map draws the window elsewhere than X/Y")
        local left, _, across, thin = Rect(map.across)
        local _, bottom, _, up = Rect(map.up)
        Check(math.abs(left + across - x) < .01 and math.abs(thin - 1) < .01 and math.abs(bottom + up - y) < .01,
            "the X and Y lines miss the window's corner")
        local tx, ty, tw, th = Rect(map.total)
        Check(tx <= x + .01 and ty <= y + .01 and tx + tw >= x + width - .01 and ty + th >= y + height - .01,
            "the whole chat is smaller than its window")
    end
    env.ChatFrame1 = originalChat
    E.Select(ui, ui.targets.tab)
    Check(not map:IsShown(), "another element kept the window's map")
    E.Select(ui, ui.targets.window)
    Check(P.SetMany("chat", { windowX = saved[1], windowY = saved[2], lockWindowPosition = false }), "map fixture restore failed")
end
mod.inspector.ShowTab(mod.nav.ui, "basics")
ui.selection.openButton:GetScript("OnClick")(ui.selection.openButton, "LeftButton")
mw:RunTimers()
local _, openedPart, openedTab = mod.nav.Current()
Check(openedPart == "window" and openedTab == "all" and not P.Get("chat", "lockWindowPosition"),
    "settings link changed window anchoring or missed its part")
Check(P.Set("chat", "lockWindowPosition", true), "navigation fixture could not restore anchoring")
-- The combat-edge flag applies to links as well as drag/position writes.
ui.viewport:GetScript("OnEvent")(ui.viewport, "PLAYER_REGEN_DISABLED")
Check(ui.viewport._msuf2SelectionDeps.OpenSettings(ui.viewport, ui.targets.tab) == false and PartNow() ~= "tabs",
    "combat edge opened preview settings")
ui.viewport:GetScript("OnEvent")(ui.viewport, "PLAYER_REGEN_ENABLED")
-- An exact jump (search, link): v2 reveals the setting in its part (Nav.Reveal);
-- a preview-edited key selects its element instead of a control.
local function Exact(key)
    Check(mod.nav.Reveal(key, { quiet = true }), "exact Chat target failed: " .. key)
    mw:RunTimers()
    local record = mod.registry.Setting(key)
    if mod.registry.PreviewEdited(record) then return nil end
    if record.presence then
        local part = mod.registry.PartOf(key)
        Check(PartNow() == part.key, "exact switch search missed the part of " .. key)
        return nil
    end
    local panel = mod.allSettings.Current(mod.nav.ui)
    local row = panel and panel.rowByKey[key]
    local widget = row and row.widgets[1]
    Check(widget and widget:IsVisible(), "exact Chat row is hidden: " .. key)
    return widget
end
do
    local old = P.Get("chat", "sidebarPanel")
    P.Set("chat", "sidebarPanel", false)
    assert(mod.nav.SelectPart("sidebar", { tab = "all", view = true }))
    mw:RunTimers()
    local panel = mod.allSettings.Current(mod.nav.ui)
    local native = assert(panel.rowByKey.hideNativeButtons)
    Check(native.frame:IsVisible() and not (native.group.offCover and native.group.offCover:IsShown()),
        "native chat buttons cannot be hidden with the sidebar off")
    P.Set("chat", "sidebarPanel", old)
end
for _, key in ipairs({ "lockWindowSize", "lockWindowPosition" }) do
    Exact(key)
    local row = mod.allSettings.Current(mod.nav.ui).rowByKey[key]
    local link = row.frame.previewLink
    Check(link and link:IsVisible(), "missing preview shortcut beside " .. key)
    local old = P.Get("chat", key)
    link:GetScript("OnClick")(link)
    mw:RunTimers()
    Check(ui.viewport._selectedHandle == ui.targets.window and PartNow() == "window" and P.Get("chat", key) == old,
        "window shortcut missed its target or changed the lock")
end
do
    local oldSection = "suite_qualityOfLife_dailyComfort_daily_comfort"
    local keys = { "chatWheel", "chatClassColors", "noChatFade", "whisperWindows" }
    local captions = { chatComfort = P.Tr("Chat behavior"), keywordAlerts = P.Tr("Chat keyword notices"),
        guildChatPrivacy = P.Tr("Guild chat privacy cover"),
        chatMessenger = P.Tr("Whisper messenger") .. " - " .. P.Tr("Enable module") }
    local sections = { chatComfort = "behavior_comfort", keywordAlerts = "keywordAlerts_keywords",
        guildChatPrivacy = "guildPrivacy_guildPrivacy", chatMessenger = "messenger_shown" }
    local seen, found = {}, {}
    for _, row in ipairs(P.SearchRows()) do
        local owner = row.settingKey and row.settingKey:match("^msufsuite%.([^.]+)%.enabled$")
        if captions[owner] then
            Check(row.label == captions[owner], "Chat search switch caption: " .. owner)
            -- One switch result: the inspector's row, or a Quality of Life feature's own result (Menu/Search.lua;
            -- the editor then adds none), which must open the same inspector part (checked below).
            if row.sectionId == "suite_chat_" .. sections[owner] or row.suiteFeatureSwitch then
                Check(not found[owner], "duplicate Chat inspector switch: " .. owner)
                found[owner] = row
            end
        end
        local legacy = row.settingKey and row.settingKey:match("^msufsuite%.dailyComfort%.(.+)$")
        for _, key in ipairs(keys) do
            Check(legacy ~= key, "moved Chat behavior remained searchable from Daily UI comforts")
            local identity = "msufsuite.chatComfort." .. key
            local inRegistry = row.pageKey == "suite_chat" and row.sectionId == "suite_chat_behavior_comfort"
            local label = P.Tr(P.catalog.chatComfort.rules[key].label)
            if row.settingKey == identity or inRegistry and row.label == label then
                Check(inRegistry and row.settingKey == identity and row.label == label,
                    "Chat behavior lost its setting identity or owning section: " .. key)
                Check(not seen[key], "duplicate Chat behavior result: " .. key)
                seen[key] = true
            end
        end
    end
    for id in pairs(captions) do
        Check((found[id] ~= nil) == P.Available(id), "Chat search switch availability: " .. id)
        local row = found[id]
        if row and row.suiteFeatureSwitch then
            local called, opened = bridge.OpenSearchTarget(row.pageKey, "", nil, nil, {}, row)
            mw:RunTimers()
            Check(called and opened and PartNow() == sections[id]:match("^[^_]+"), "Chat search switch missed its part: " .. id)
        end
    end
    for _, key in ipairs(keys) do
        Check(seen[key], "Chat behavior setting absent from search: " .. key)
        mod.nav.SelectPart("chat")
        local old = P.Meta("suite_qualityOfLife", "dailyComfort", key, "setting", oldSection)
        if key == "whisperWindows" then old.settingKey = nil end
        local called, opened = bridge.OpenSearchTarget("suite_qualityOfLife", "", nil, nil, {}, old)
        mw:RunTimers()
        Check(called and opened and PartNow() == "behavior", "legacy bookmark missed Chat behavior " .. key)
    end
    local daily = P.S.Config("dailyComfort")
    local comfort = P.S.Config("chatComfort")
    local originalMusic = daily.muteMusic
    daily.muteMusic = true
    comfort.enabled, comfort.noChatFade, comfort.whisperWindows = true, true, 3
    local part = mod.registry.Part("behavior")
    Check(mod.rows.Reset(mod.inspector.ChangedKeys(part, "all")) and comfort.enabled and not comfort.noChatFade
        and comfort.whisperWindows == 1 and daily.muteMusic, "Chat behavior reset escaped its part or its switch")
    daily.muteMusic, comfort.enabled = originalMusic, false
    -- Foreign basics rows use their own module and registry label, never "Enable module".
    local basicWheel = P.ChatEditor.adapter.BasicsRows.chatComfort("chatComfort:chatWheel", mod.registry.Setting("chatComfort:chatWheel"))
    Check(basicWheel and basicWheel[1] and basicWheel[1].settingKey == "msufsuite.chatComfort.chatWheel"
        and basicWheel[1].label == P.Tr("Scroll chat with the mouse wheel"),
        "foreign basics row lost its owning module or caption")
end
-- E24: a channel sound is picked by name over its stored kit number; a number no name holds stays and
-- shows as Custom (<number>). E23: the features part opens on Basics (its switches and the whisper sound).
do
    local savedKits = env.SOUNDKIT
    local SOUNDKIT = { RAID_WARNING = 8959, READY_CHECK = 8960, IG_QUEST_LOG_OPEN = 844, ALARM_CLOCK_WARNING_3 = 12889,
        MAP_PING = 3175, TELL_MESSAGE = 3081 }
    env.SOUNDKIT = SOUNDKIT
    local data = P.ChatEditor.adapter.BasicsRows.soundKit("partySoundKit")[1]
    local function Texts()
        local texts = {}
        for _, value in ipairs(data.values()) do texts[value.value] = value.text end
        return texts
    end
    Check(data.kind == "dropdown" and P.Set("chat", "partySoundKit", 4242), "a channel sound is still a number field")
    local texts = Texts()
    Check(texts[0] == P.Tr("Off") and texts[SOUNDKIT.RAID_WARNING] == P.Tr("Raid warning")
        and texts[4242] == P.Tr("Custom (%s)"):format(4242), "the sound list lacks Off, a named sound or the stored custom kit")
    data.set(SOUNDKIT.RAID_WARNING)
    Check(P.Get("chat", "partySoundKit") == SOUNDKIT.RAID_WARNING and Texts()[4242] == nil,
        "picking a named sound did not store its kit number")
    data.set(0)
    Check(P.Get("chat", "partySoundKit") == 0, "Off did not store 0")
    -- The last entry asks for any number in the rule's range: a non-number, a number out of range and Cancel (no
    -- answer) store nothing; a typed number is stored and listed as Custom (<number>).
    local values = data.values()
    local custom = values[#values]
    Check(custom.text == P.Tr("Custom number…"), "the sound list has no Custom number entry")
    local savedAsk, answer = P.AskText, nil
    P.AskText = function(_, _, accept) answer = accept end
    for _, typed in ipairs({ "loud", "1000001", "-1", "2.5" }) do
        data.set(custom.value)
        answer(typed)
        Check(P.Get("chat", "partySoundKit") == 0, "a bad sound kit number was stored: " .. typed)
    end
    answer = nil
    data.set(custom.value)
    Check(answer and P.Get("chat", "partySoundKit") == 0, "Custom number did not ask, or changed the sound before an answer")
    answer("123456")
    Check(P.Get("chat", "partySoundKit") == 123456 and Texts()[123456] == P.Tr("Custom (%s)"):format(123456),
        "a typed sound kit number was not stored or listed")
    P.AskText = savedAsk
    P.Set("chat", "partySoundKit", 0)
    env.SOUNDKIT = savedKits
    for _, key in ipairs({ "whisperSoundKit", "bnWhisperSoundKit", "officerSoundKit" }) do
        Check(mod.registry.Setting(key).editor == "soundKit", "a channel sound row has no named list: " .. key)
    end
    local basics = {}
    local part = mod.registry.Part("sounds")
    for _, group in ipairs(mod.registry.GroupsFor(part)) do
        for _, key in ipairs(mod.registry.SettingsFor(part, group)) do
            if mod.registry.Setting(key).basics then basics[key] = true end
        end
    end
    Check(basics.whisperSoundKit and basics.bnWhisperSoundKit and basics.partySoundKit
        and basics.raidSoundKit and basics.guildSoundKit and basics.officerSoundKit,
        "Channel sounds opens on its long Full list (missing core channel Basics)")
    -- E18: a part with no element in the preview names itself in the host's selection bar (SB.NamePart); the
    -- whole chat drops the name. A host without NamePart keeps its idle text.
    local SB, bar = M.PreviewSelectionBar, ui.viewport._msuf2SelectionBar
    mod.nav.SelectPart("behavior")
    Check(not SB.NamePart or bar.partName == mod.registry.Label("behavior"), "the selection bar does not name the Chat behavior part")
    mod.nav.SelectPart("chat")
    Check(bar.partName == nil, "the whole chat kept the name of the behavior part")
end
for key, spec in pairs(R.keys) do
    Exact(key)
    if ui.targets[spec.prefix]:IsVisible() then
        Check(ui.viewport._selectedHandle == ui.targets[spec.prefix], "exact search did not select preview target: " .. key)
    end
    Check(PartNow() == mod.registry.PartOf(key).key, "exact search missed the part of " .. key)
end
for _, handle in ipairs(ui.handles) do
    if not handle.canMove then
        handle:GetScript("OnClick")(handle, "LeftButton")
        mw:RunTimers()
        Check(ui.viewport._selectedHandle == handle, "static sample cannot be selected")
        Check(not ui.selection:IsShown(), "static element exposes invalid X/Y properties")
        -- Older selection bars query the offset callback for every selection.
        local x, y = ui.viewport._msuf2SelectionDeps.ReadOffsets(ui.viewport, handle)
        Check(x == 0 and y == 0, "static selection has invalid offset callbacks")
    end
end
local sx, sy = R.Read(ui, {})
Check(sx == 0 and sy == 0, "static offset callback is invalid")
local window = ui.targets.window
E.Select(ui, window)
local deps = ui.viewport._msuf2SelectionDeps
Check(deps ~= nil and ui.selection:IsShown(), "shared exact position bar is missing")
Check(deps.WriteOffsets(ui.viewport, window, 86, 42), "exact window write refused")
Check(c.windowX == 86 and c.windowY == 42, "exact values lost their saved identity")
local before, after = P.CaptureHistoryState(), nil
Check(deps.WriteOffsets(ui.viewport, window, -30, 0), "negative/zero positions refused")
after = P.CaptureHistoryState()
Check(P.RestoreHistoryState(before), "history restore refused")
c = P.S.Config("chat")
Check(c.windowX == 86 and c.windowY == 42, "undo lost the window position")
Check(P.RestoreHistoryState(after), "history redo refused")
c = P.S.Config("chat")
Check(c.windowX == -30 and c.windowY == 0, "redo lost negative or zero values")
mw:RunTimers()
E.Select(ui, window)
ui.stage.GetEffectiveScale = function() return .5 end
window:GetScript("OnMouseDown")(window, "LeftButton")
cursorX, cursorY = 110, 95
window:GetScript("OnMouseUp")(window, "LeftButton")
Check(c.windowX == -10 and c.windowY == -10, "drag ignored effective preview scale")
local previous = c.windowX
window:GetScript("OnMouseDown")(window, "LeftButton")
c.windowX = 300
cursorX = 120
window:GetScript("OnMouseUp")(window, "LeftButton")
Check(c.windowX == 300, "stale drag overwrote intervening settings")
local icon = ui.targets.sidebarButton1
parts.icons[1].GetCenter = function() return 210.25, 339.75 end
parts.sidebar.GetCenter = function() return 200, 300 end
c.sidebarPanel, c.sidebarButton1Moved = true, false
E.Select(ui, icon)
VisitAxes()
Check(not c.sidebarButton1Moved, "an untouched rounded coordinate detached the sidebar icon")
parts.icons[1].GetCenter = function() return 210, 340 end
local x, y = R.Read(ui, icon.spec)
Check(x == 10 and y == 40, "unmoved icon did not read its automatic position")
icon:GetScript("OnMouseDown")(icon, "LeftButton")
cursorX = cursorX + 10
icon:GetScript("OnMouseUp")(icon, "LeftButton")
Check(c.sidebarButton1Moved and c.sidebarButton1X == 30 and c.sidebarButton1Y == 40, "first icon drag jumped from zero")
ChangeOneAxis(icon)
Check(deps.ResetOffsets(ui.viewport, icon), "selected icon reset failed")
Check(not c.sidebarButton1Moved and c.sidebarButton1X == 0 and c.sidebarButton1Y == 0, "reset did not restore automatic sidebar layout")
E.Select(ui, window)
window:GetScript("OnMouseDown")(window, "LeftButton")
ui.viewport:GetScript("OnEvent")(ui.viewport, "PLAYER_REGEN_DISABLED")
cursorX = cursorX + 20
window:GetScript("OnMouseUp")(window, "LeftButton")
Check(not ui.kit.drag and c.windowX == 300, "combat edge committed a held drag")
Check(not deps.WriteOffsets(ui.viewport, window, 12, 12), "combat exact field wrote")
ui.viewport:GetScript("OnEvent")(ui.viewport, "PLAYER_REGEN_ENABLED")
E.Select(ui, window)
window:GetScript("OnMouseDown")(window, "LeftButton")
local originalProfile = Suite.DB
Suite.DB = {}
cursorX = cursorX + 20
window:GetScript("OnMouseUp")(window, "LeftButton")
Suite.DB = originalProfile
Check(c.windowX == 300, "profile switch committed a stale drag")
E.Select(ui, window)
window:GetScript("OnMouseDown")(window, "LeftButton")
Suite.Registry.NotifyListeners("profile", "preview-profile-return")
cursorX = cursorX + 20
window:GetScript("OnMouseUp")(window, "LeftButton")
Check(P.Get("chat", "windowX") == 300, "profile epoch revived a stale drag")
Check(M.SelectPage("home"), "could not leave Chat")
mw:RunTimers()
-- The fixture models ancestor visibility, but native inherited OnHide
-- dispatch is delivered explicitly, as in the meter editor contract.
ui.viewport:GetScript("OnHide")(ui.viewport)
Check(not ui.kit.drag and not env.MSUF_SuiteChatPreview_ActiveNudgeBox, "hidden preview held keyboard or drag")
Check(not deps.WriteOffsets(ui.viewport, window, 12, 12), "hidden preview wrote coordinates")
Check(M.SelectPage("suite_chat"), "could not reopen Chat")
mw:RunTimers()
Check(c.windowX == 300, "reopening preview mutated saved position")
ui.viewport:GetScript("OnShow")(ui.viewport)
E.Select(ui, window)
window:GetScript("OnMouseDown")(window, "LeftButton")
ui.header:GetScript("OnSizeChanged")(ui.header, 300)
cursorX = cursorX + 10
window:GetScript("OnMouseUp")(window, "LeftButton")
Check(c.windowX == 300, "resize during drag committed a stale position")
ui.header:GetScript("OnSizeChanged")(ui.header, 720)
for _, width in ipairs({ 240, 300, 540, 720 }) do
    ui.header:GetScript("OnSizeChanged")(ui.header, width)
    E.Select(ui, window)
    Check(ui.selection:GetWidth() == ui.width, "position bar lost responsive width")
    local _, _, _, _, by = ui.selection.axisY:GetPoint(1)
    local _, _, _, _, ry = ui.selection.resetButton:GetPoint(1)
    Check(ui.width >= 650 or -ry >= -by + ui.selection.axisY:GetHeight(), "narrow position inputs overlap actions")
end
ui.header:GetScript("OnSizeChanged")(ui.header, 720)
mod.nav.SelectPart("chat")
ui.targets.messageText:GetScript("OnClick")(ui.targets.messageText, "LeftButton")
mw:RunTimers()
Check(PartNow() == "messages", "demo message did not select the Messages part")
-- A size key has no control of its own: its hit selects the element.
Exact("tabHeight")
Check(ui.viewport._selectedHandle == ui.targets.tab and PartNow() == "tabs", "tab height search did not select the tab strip")
Check(P.SetMany("chat", { windowX = 97, windowY = -26, panelColor = "123456" }), "section setup failed")
local function ResetPart(key)
    return mod.rows.Reset(mod.inspector.ChangedKeys(mod.registry.Part(key), "all"))
end
-- Position and size reset in the preview's selection bar only (owner 2026-12-01): the part's Reset
-- resets the inspector's own settings and leaves the position to the bar's Reset.
local function ResetInBar(handle)
    E.Select(ui, handle)
    ui.selection.resetButton:GetScript("OnClick")(ui.selection.resetButton, "LeftButton")
    mw:RunTimers()
end
Check(ResetPart("window"), "window part reset failed")
c = P.S.Config("chat")
Check(c.windowX == 97 and c.windowY == -26 and c.panelColor ~= "123456", "the part's Reset reset the position too")
ResetInBar(window)
c = P.S.Config("chat")
Check(c.windowX == 12 and c.windowY == 12, "the selection bar's Reset omitted relocated coordinates")
Check(c.copyMessages, "window reset changed another section")
Check(P.SetMany("chat", { sidebarButton1Moved = true, sidebarButton1X = 50, sidebarButton1Y = 90 }), "sidebar reset setup failed")
ResetInBar(icon)
c = P.S.Config("chat")
Check(not c.sidebarButton1Moved and c.sidebarButton1X == 0 and c.sidebarButton1Y == 0, "sidebar icon reset omitted position state")
-- All native art uses the runtime painter, including texture/gradient/sidebar/input settings.
Check(P.SetMany("chat", { sidebarSide = 2, sidebarWidth = 36, inputTop = true, inputHeight = 38,
    panelGradient = true, minimalChrome = true, panelAlpha = 55, tabIndividualPanels = true }), "style write failed")
mw:RunTimers()
local point = parts.sidebar:GetPoint(1)
Check(point == "TOPLEFT" and parts.sidebar:GetWidth() == 36, "sidebar side/width absent from sample")
Check(parts.input:GetHeight() == 38 and parts.input:GetPoint(1) == "BOTTOMLEFT", "input placement/height absent from sample")
Check(parts.visual.gradientLeft:IsShown() and parts.visual.gradientLeft:GetWidth() == 50, "runtime gradient missing")
Check(P.Set("chat", "sidebarPanel", false), "sidebar off failed")
mw:RunTimers()
Check(not parts.sidebar:IsShown() and not R.Write(icon.spec, 1, 1), "hidden sidebar remains editable")
Check(not next(runtime.Chat.M.visuals) and not next(runtime.Chat.M.tabs), "sample leaked into native state")
Exact("sidebarButton1X")
Check(not P.Get("chat", "sidebarPanel"), "position search enabled the sidebar")
Check(PartNow() == "sidebar", "disabled sidebar position search missed its part")
for key, spec in pairs(R.keys) do
    local meta = P.Meta("suite_chat", "chat", key, "setting", "suite_chat_" .. spec.section)
    meta.settingKey = nil
    mod.nav.SelectPart("chat")
    local called, opened = bridge.OpenSearchTarget("suite_chat", "", nil, nil, {}, meta)
    mw:RunTimers()
    Check(called and opened and PartNow() == mod.registry.PartOf(key).key, "saved control-only position target failed: " .. key)
end
do
    local entry = mod.search.EntryFor("allTimestamps")
    local meta = P.Meta("suite_chat", "chat", "allTimestamps", "setting", entry.sectionId)
    local _, target = mod.searchHost.ResolveTarget("suite_chat", meta)
    local called, opened = bridge.OpenSearchTarget("suite_chat", "timestamp", nil, nil, {}, meta)
    mw:RunTimers()
    local shell = mod.nav.ui
    Check(called and opened and PartNow() == "timestamps" and mod.allSettings.Current(shell).rowByKey.allTimestamps
        and target and target.suiteRevealKey == "allTimestamps" and not target.controlId and not target.settingKey
        and P.HM.GetMissingSectionResolver(M.cache.suite_chat)(entry.sectionId) == shell.body,
        "timestamp search must reveal the inner row while the host targets the stationary editor")
    -- The timestamp CVar has only a section in the cold search index.
    mod.nav.SelectPart("tabs")
    local section = mod.search.EntryFor("cvar:showTimestamps").sectionId
    called, opened = bridge.OpenSearchTarget("suite_chat", "timestamp", nil, nil, {}, { sectionId = section })
    mw:RunTimers()
    Check(called and opened and PartNow() == "timestamps"
        and mod.allSettings.Current(shell).rowByKey["cvar:showTimestamps"]
        and P.HM.GetMissingSectionResolver(M.cache.suite_chat)(section) == shell.body,
        "section-only timestamp search scrolled away from the editor")
end
Exact("copyButtonX")
local input = ui.selection.axisX.edit
FocusEdit(input, "123")
Check(Suite.Database.Create("chat-preview-input", true), "input profile fixture could not be created")
Check(Suite.Database.Activate("chat-preview-input"), "input profile fixture could not be activated")
mw:RunTimers()
local preserved = P.Get("chat", "copyButtonX")
Enter(input)
Check(P.Get("chat", "copyButtonX") == preserved, "pending toolbar text wrote into another profile")
FocusEdit(input, "-17")
Enter(input)
Check(P.Get("chat", "copyButtonX") == -17, "fresh numeric input failed after profile change")
FocusEdit(input, "invalid")
Enter(input)
Check(P.Get("chat", "copyButtonX") == -17, "invalid numeric text changed settings")
Check(P.Set("chat", "lockWindowPosition", true), "axis profile fixture could not anchor window")
E.Select(ui, window)
local axis = ui.selection.axisX.edit
FocusEdit(axis, "123")
Check(Suite.Database.Create("chat-preview-axis", true), "axis profile fixture could not be created")
Check(Suite.Database.Activate("chat-preview-axis"), "axis profile fixture could not be activated")
mw:RunTimers()
preserved = P.Get("chat", "windowX")
Enter(axis)
Check(P.Get("chat", "windowX") == preserved, "pending toolbar text wrote into another profile")
E.Select(ui, window)
FocusEdit(axis, "125")
E.Select(ui, ui.targets.copyButton)
preserved = P.Get("chat", "copyButtonX")
Enter(axis)
Check(P.Get("chat", "copyButtonX") == preserved, "pending toolbar text wrote to another element")
E.Select(ui, window)
FocusEdit(axis, "28")
Enter(axis)
Check(P.Get("chat", "windowX") == 28, "fresh toolbar input failed after profile change")
-- The sidebar body has no X/Y (it follows the window side); its width is a preview resize.
for _, handle in ipairs(ui.handles) do
    Check(handle.canMove or handle == ui.targets.sidebar, "a visible Chat element remains click-only")
end
local function Point(region)
    local _, _, _, x, y = region:GetPoint(1)
    return x, y
end
for index, prefix in ipairs({ "messageText", "tab", "input" }) do
    env.GetTime = function() return 1000 + index end
    local handle = prefix == "messageText" and ui.messageHandles[2] or ui.targets[prefix]
    Check(handle and handle.canMove, "missing movable " .. prefix)
    E.Select(ui, handle)
    Check(deps.WriteOffsets(ui.viewport, handle, 19, -8), "exact write refused: " .. prefix)
    mw:RunTimers()
    Check(P.Get("chat", prefix .. "X") == 19 and P.Get("chat", prefix .. "Y") == -8, "position did not persist")
    local exactState = P.CaptureHistoryState()
    local region = handle.followRegion
    local bx, by = Point(region)
    handle:GetScript("OnMouseDown")(handle, "LeftButton")
    cursorX, cursorY = cursorX + 8, cursorY + 6
    local update = handle:GetScript("OnUpdate")
    Check(update ~= nil, "drag has no visible follow")
    update(handle)
    local dx, dy = Point(region)
    Check(dx == bx + 16 and dy == by + 12, "drag does not move visible art: " .. prefix)
    Check(P.Get("chat", prefix .. "X") == 19, "drag wrote before release")
    handle:GetScript("OnMouseUp")(handle, "LeftButton")
    mw:RunTimers()
    Check(P.Get("chat", prefix .. "X") == 35 and P.Get("chat", prefix .. "Y") == 4, "drag runtime coordinates differ")
    Check(ui.kit:Arrow(1, -1), "arrow nudge refused: " .. prefix)
    Check(P.Get("chat", prefix .. "X") == 36 and P.Get("chat", prefix .. "Y") == 3, "arrow offset did not persist: " .. prefix .. "=" .. P.Get("chat", prefix .. "X") .. "," .. P.Get("chat", prefix .. "Y"))
    local movedState = P.CaptureHistoryState()
    Check(P.RestoreHistoryState(exactState), "new element undo failed")
    Check(P.Get("chat", prefix .. "X") == 19 and P.Get("chat", prefix .. "Y") == -8, "undo lost new positions")
    Check(P.RestoreHistoryState(movedState), "new element redo failed")
    Check(P.Get("chat", prefix .. "X") == 36 and P.Get("chat", prefix .. "Y") == 3, "redo lost new positions")
    mw:RunTimers()
    Check(deps.ResetOffsets(ui.viewport, handle), "new element reset refused")
    mw:RunTimers()
    Check(P.Get("chat", prefix .. "X") == 0 and P.Get("chat", prefix .. "Y") == 0, "new reset did not restore origin")
    Check(P.SetMany("chat", { [prefix .. "X"] = 47, [prefix .. "Y"] = -11 }), "reset fixture failed")
    -- The part's Reset leaves the position to the selection bar's Reset (owner 2026-12-01).
    ResetPart(Meta.handles[prefix].part)
    Check(P.Get("chat", prefix .. "X") == 47 and P.Get("chat", prefix .. "Y") == -11, "the part's Reset reset a position")
    Check(deps.ResetOffsets(ui.viewport, handle), "new element reset refused")
    mw:RunTimers()
    Check(P.Get("chat", prefix .. "X") == 0 and P.Get("chat", prefix .. "Y") == 0, "the bar's Reset missed new positions")
end
Check(P.SetMany("chat", { messageTextX = 17, messageTextY = 12, tabX = -23, tabY = 19, inputX = 31, inputY = -13 }), "parity setup failed")
mw:RunTimers()
local tx, ty = Point(parts.lines)
Check(tx == 17 and ty == 12, "message text runtime painter omitted offsets")
tx, ty = Point(parts.tabGroup)
Check(tx == -23 and ty == 22, "tab runtime painter omitted offsets")
tx, ty = Point(parts.input)
Check(tx == 31 - P.Get("chat", "padding") and ty == -15 - P.Get("chat", "padding"), "input runtime painter omitted offsets")
Check(parts.textClip.clipsChildren, "native message clipping missing")
combat = true
P.S.ChatPaintMenuPreview(parts, P.S.Config("chat"))
tx, ty = Point(parts.lines)
Check(tx == 17 and ty == 12, "combat repaint lost the saved sample text position")
tx, ty = Point(parts.tabGroup)
Check(tx == -23 and ty == 22, "combat repaint lost the saved sample tab position")
tx, ty = Point(parts.input)
Check(tx == 31 - P.Get("chat", "padding") and ty == -15 - P.Get("chat", "padding"), "combat repaint lost the saved sample input position")
combat = false

-- No coordinate has a control or row of its own: the preview and its selection bar edit them.
for key in pairs(R.keys) do
    local record = mod.registry.Setting(key)
    Check(record and mod.registry.PreviewEdited(record) and mod.registry.RowId(record, key) == nil,
        "coordinate has a row of its own: " .. key)
end

-- Exercise the actual page/runtime preview with the appended compact look.
-- Model the native Alpha/Scale primitive instead of accepting unknown methods.
parts.input.IsProtected = function() return false end
world.widgets.Methods.CreateAnimationGroup = function(owner)
    local group = { animations = {}, plays = 0 }
    function group:SetToFinalAlpha(value) self.toFinalAlpha = value end
    function group:CreateAnimation(kind)
        local animation = { kind = kind }
        function animation:SetFromAlpha(value) self.from = value end
        function animation:SetToAlpha(value) self.to = value end
        function animation:SetScaleFrom(...) self.from = { ... } end
        function animation:SetScaleTo(...) self.to = { ... } end
        function animation:SetOrigin(...) self.origin = { ... } end
        function animation:SetSmoothing(value) self.smoothing = value end
        function animation:SetOrder(value) self.order = value end
        function animation:SetOffset(x, y) self.offsetX, self.offsetY = x, y end
        function animation:SetDuration(value) self.duration = value end
        function animation:SetStartDelay(value) self.startDelay = value end
        self.animations[#self.animations + 1] = animation
        return animation
    end
    function group:SetScript(key, fn) self[key] = fn end
    function group:Stop() self.playing = false end
    function group:Play() self.playing = true; self.plays = self.plays + 1 end
    owner.chatTestAnimation = group
    return group
end
Check(P.Set("chat", "look", 8), "compact preset failed")
mw:RunTimers()
Check(parts.toolbar and parts.toolbar:IsShown() and #parts.toolbar.buttons == 4, "compact tools missing from preview")
Check(not parts.toolbar.buttons[1]:GetScript("OnClick"), "preview tools can create live chat tabs")
local function CheckLink(region, key)
    local handle = ui.extraLinks and ui.extraLinks[region]
    Check(handle and not handle.canMove and handle.spec.control == key, "preview extra link has wrong settings identity: " .. key)
    local saved = {}
    for name in pairs(P.catalog.chat.rules) do saved[name] = P.Get("chat", name) end
    mod.nav.SelectPart("chat")
    handle:GetScript("OnClick")(handle, "LeftButton")
    mw:RunTimers()
    Check(PartNow() == Meta.handles[key].part, "preview extra link selected the wrong part: " .. key)
    Check(not ui.selection:IsShown() and not R.Allowed(handle.spec), "navigation link exposes position edits")
    for name, value in pairs(saved) do Check(P.Get("chat", name) == value, "preview link changed setting: " .. name) end
    Check(not next(runtime.Chat.M.visuals), "preview settings link activated native Chat")
end
for index, target in ipairs({
    { "headerToolbar", "tabs", "appearance" },
    { "copyMessages", "tools", "messages" }, { "toolbarLocked", "tabs", "appearance" },
    { "look", "look", "appearance" },
}) do CheckLink(parts.toolbar.buttons[index], target[1], target[2], target[3]) end
Check(not ui.extraLinks[parts.resizeGrip]:IsShown(), "locked resize grip intercepts preview clicks")
Check(not parts.copy:IsShown(), "duplicate copy control in compact preview")
local animation = parts.input.chatTestAnimation
Check(animation and animation.plays > 0 and #animation.animations == 3, "compact input animation preview missing")
local plays = animation.plays
Check(P.Set("chat", "inputAnimationDuration", 0.31), "animation duration refused")
mw:RunTimers()
Check(animation.plays == plays + 1 and animation.animations[3].duration == 0.31, "duration change did not replay native sample")
local replay
Exact("animateInput")
for _, widget in ipairs(world.widgets.frames) do
    if widget:GetText() == P.Tr("Preview input animation") and widget:GetScript("OnClick") then replay = widget end
end
Check(replay ~= nil, "input animation replay action is not available")
plays = animation.plays
replay:GetScript("OnClick")(replay)
Check(animation.plays == plays + 1, "input animation action did not replay the preview")
Check(P.Set("chat", "animateInput", false), "animation toggle refused")
mw:RunTimers()
Check(not animation.playing, "turning animation off did not stop the sample")
local pushDriver
local S = Suite.Suite
local createSuiteFrame = S.CreateFrame
S.CreateFrame = function(...)
    pushDriver = createSuiteFrame(...)
    return pushDriver
end
Check(P.Set("chat", "inputPushMessages", true), "message shift toggle refused")
mw:RunTimers()
S.CreateFrame = createSuiteFrame
local function MessageOffset()
    return select(5, parts.messageLines[1]:GetPoint(1))
end
local baseline = MessageOffset()
local step = assert(pushDriver and pushDriver:GetScript("OnUpdate"), "toggle did not start the message preview")
step(pushDriver, .14)
local halfway = MessageOffset()
step(pushDriver, .2)
local raised = MessageOffset()
Check(halfway > baseline and raised > halfway, "preview text did not slide up smoothly")
step(pushDriver, .7)
step(pushDriver, .14)
Check(MessageOffset() < raised and MessageOffset() > baseline, "preview text did not slide back smoothly")
step(pushDriver, .2)
Check(MessageOffset() == baseline and not pushDriver:GetScript("OnUpdate"), "preview left the text shifted or the animation active")
replay:GetScript("OnClick")(replay)
Check(pushDriver:GetScript("OnUpdate") ~= nil, "preview button needs the separate input fade toggle")
Check(P.Set("chat", "inputPushMessages", false), "message shift disable refused")
mw:RunTimers()
Check(MessageOffset() == baseline and not pushDriver:GetScript("OnUpdate"), "disabled preview left an animation running")
Check(P.Set("chat", "toolbarLocked", false), "unlock refused")
mw:RunTimers()
Check(parts.resizeGrip:IsShown() and not parts.toolbar.buttons[3].strokes[4]:IsShown(), "unlocked grip/state missing from preview")
CheckLink(parts.resizeGrip, "lockWindowSize", "window", "basics")
Check(P.Set("chat", "headerClock", true), "clock fixture refused")
mw:RunTimers()
CheckLink(parts.visual.headerClock, "headerClock", "tabs", "appearance")
local clockHandle = ui.extraLinks[parts.visual.headerClock]
local handleCount = #ui.handles
ui.runtimeRefresh()
Check(#ui.handles == handleCount, "preview repaint recreated navigation handles")
Check(P.Set("chat", "headerClock", false), "clock off fixture refused")
mw:RunTimers()
Check(not clockHandle:IsShown(), "hidden preview clock intercepts clicks")
Check(P.Set("chat", "look", 7), "immersive preset failed")
mw:RunTimers()
Check(not parts.toolbar:IsShown() and not parts.resizeGrip:IsShown(), "old preset retained compact controls")
for _, button in ipairs(parts.toolbar.buttons) do
    Check(not ui.extraLinks[button]:IsVisible(), "hidden preview toolbar intercepts clicks")
end
Check(not P.Get("chat", "hideNativeButtons"), "compact look left native controls hidden")

-- Old routes land on the v2 parts (the parts list replaced the topic tabs); the idle fade is the Frame group's Opacity.
for _, old in ipairs({ { "chat", "idleSeconds", "window", "opacity" }, { "chat", "messageFading", "text", "messages" },
    { "chatComfort", "noChatFade", "chatComfort_module", "behavior" } }) do
    mod.nav.SelectPart("window")
    local meta = P.Meta("suite_chat", old[1], old[2], "setting", "suite_chat_" .. old[3])
    local called, opened = bridge.OpenSearchTarget("suite_chat", "", nil, nil, {}, meta)
    mw:RunTimers()
    Check(called and opened and PartNow() == old[4], "previous Chat route missed its part: " .. old[2])
end
for _, key in ipairs({ "enabled", "party" }) do
    mod.nav.SelectPart("chat")
    local before = P.Get("keywordAlerts", "enabled")
    local meta = P.Meta("suite_chat", "keywordAlerts", key, "setting", "suite_chat_keywordAlerts_module")
    local called, opened = bridge.OpenSearchTarget("suite_chat", "", nil, nil, {}, meta)
    mw:RunTimers()
    Check(called and opened and PartNow() == "keywordAlerts", "keyword notice search missed its part: " .. key)
    Check(P.Get("keywordAlerts", "enabled") == before, "search enabled keyword notices")
end
Check(ui.chips == nil, "a Chat preview built a layer rail")

if arg[4] == "native" then return { ui = ui, P = P, env = env, runtime = runtime, Suite = Suite, R = R } end

-- A hardware click can move one or two screen pixels before release.
-- The scaled-down sample must still open the exact input row.
do
    local input = ui.targets.input
    local scale = ui.stage.GetEffectiveScale
    local x, y = P.Get("chat", "inputX"), P.Get("chat", "inputY")
    ui.stage.GetEffectiveScale = function() return .325 end
    mod.nav.SelectPart("chat")
    input:GetScript("OnMouseDown")(input, "LeftButton")
    cursorX, cursorY = cursorX + 1, cursorY + 1
    input:GetScript("OnUpdate")(input)
    input:GetScript("OnMouseUp")(input, "LeftButton")
    input:GetScript("OnClick")(input, "LeftButton")
    mw:RunTimers()
    Check(PartNow() == "input", "small-scale click did not select the input line")
    Check(P.Get("chat", "inputX") == x and P.Get("chat", "inputY") == y, "small-scale click changed the input position")
    input:GetScript("OnMouseDown")(input, "LeftButton")
    cursorX = cursorX + 8
    input:GetScript("OnUpdate")(input)
    input:GetScript("OnMouseUp")(input, "LeftButton")
    input:GetScript("OnClick")(input, "LeftButton")
    mw:RunTimers()
    Check(P.Get("chat", "inputX") == math.floor(x + 8 / .325 + .5), "real drag lost its scaled coordinate")
    Check(P.SetMany("chat", { inputX = x, inputY = y }), "input click fixture could not restore the position")
    ui.stage.GetEffectiveScale = scale
    cursorX, cursorY = 100, 100
    mw:RunTimers()
end
-- Followed handles use only their own mouse gestures. A normal click must
-- keep the rendered region and its hit target anchored until WoW sends OnClick.
do
    mod.nav.SelectPart("chat")
    local input = ui.targets.input
    local rewrites = 0
    local field, artwork = input.ClearAllPoints, parts.input.ClearAllPoints
    input.ClearAllPoints = function(frame) rewrites = rewrites + 1 return field(frame) end
    parts.input.ClearAllPoints = function(frame) rewrites = rewrites + 1 return artwork(frame) end
    input:GetScript("OnMouseDown")(input, "LeftButton")
    input:GetScript("OnMouseUp")(input, "LeftButton")
    input.ClearAllPoints, parts.input.ClearAllPoints = field, artwork
    Check(rewrites == 0, "input click rebuilt its hit target before OnClick")
    Check(not input:GetScript("OnDragStart") and not input:GetScript("OnDragStop"),
        "input click still competes with native drag")
    input:GetScript("OnClick")(input, "LeftButton")
    mw:RunTimers()
    Check(PartNow() == "input", "input click missed the Input line part")
    mod.nav.SelectPart("chat")
    local messages = ui.targets.messageText
    messages:GetScript("OnMouseDown")(messages, "LeftButton")
    messages:GetScript("OnMouseUp")(messages, "LeftButton")
    messages:GetScript("OnClick")(messages, "LeftButton")
    mw:RunTimers()
    Check(PartNow() == "messages", "demo message click missed the Messages part")
end

-- The part switches are the only truth: nothing in the preview hides a part that is on.
Check(P.ChatPreviewLayers == nil, "the preview-only layer rail is still loaded")
do
    local first, second, third = unpack(ui.messageHandles)
    local window = ui.targets.window
    local lines, sample = parts.messageLines, parts.sample
    local oldSampleRect = sample.GetRect
    local oldRects, oldWidths, oldHeights = {}, {}, {}
    local positions = { {100, 110}, {110, 130}, {105, 150} }
    local widths = {80, 60, 90}
    for i = 4, #lines do positions[i], widths[i] = {105, 150 + i * 20}, 90 end
    local oldComplete, oldHighlight = P.Get("chat", "completeMessages"), P.Get("chat", "highlightKeywords")
    -- Two sample lines (the full sample has twelve): the third hit target must stay inert.
    local SampleLines = P.ChatPreviewText.Lines
    P.ChatPreviewText.Lines = function(c) return (SampleLines(c):match("([^\n]+\n[^\n]+)$")) end
    sample.GetRect = function() return 100, 100, 300, 100 end
    for index, line in ipairs(lines) do
        oldRects[index], oldWidths[index], oldHeights[index] = line.GetRect, line.GetWrappedWidth, line.GetStringHeight
        line.GetRect = function() return positions[index][1], positions[index][2], 300, 16 end
        line.GetWrappedWidth = function() return widths[index] end
        line.GetStringHeight = function() return 14 end
    end
    Check(P.SetMany("chat", { completeMessages = false, highlightKeywords = false }), "message geometry fixture refused")
    mw:RunTimers()
    ui.runtimeRefresh()

    -- Resolve overlap from the actual hit sizes and anchors rather than
    -- invoking a preselected target's click handler.
    local function Pick(x, y)
        local left, bottom, width, height = sample:GetRect()
        local hit = x >= left and x < left + width and y >= bottom and y <= bottom + height and window or nil
        for _, row in ipairs(ui.messageHandles) do
            if row:IsVisible() and row:IsMouseEnabled() then
                local _, relative, _, dx, dy = row:GetPoint(1)
                local left, bottom, _, height = relative:GetRect()
                local top = bottom + height + dy
                left = left + dx
                if x >= left and x < left + row:GetWidth() and y <= top and y > top - row:GetHeight()
                    and (not hit or row:GetFrameLevel() > hit:GetFrameLevel()) then hit = row end
            end
        end
        return hit
    end
    local function Outlined(row)
        local edges = row._suitePreviewSelectionEdges
        return edges and edges[1]:IsShown()
    end
    Check(first:GetParent() == window:GetParent() and second:GetParent() == window:GetParent(),
        "message hits and the window do not share their stacking parent")
    Check(first:IsMouseEnabled() and second:IsMouseEnabled() and not third:IsMouseEnabled(),
        "hidden demo message is still clickable")
    Check(Pick(110, 118) == first and Pick(120, 138) == second and Pick(200, 138) == window,
        "visible demo messages do not take priority over the window")
    Check(first:GetWidth() == 80 and second:GetWidth() == 60 and second:GetHeight() == 14,
        "message hit is sized to its full row instead of rendered text")
    E.Select(ui, window)
    local hit = Pick(120, 138)
    hit:GetScript("OnEnter")(hit)
    Check(Outlined(hit) and not Outlined(first) and not Outlined(window), "hover did not highlight only its demo message")
    hit:GetScript("OnLeave")(hit)
    Check(not Outlined(hit) and Outlined(window), "leaving the message did not restore the selection cue")
    mod.nav.SelectPart("chat")
    hit:GetScript("OnMouseDown")(hit, "LeftButton")
    hit:GetScript("OnMouseUp")(hit, "LeftButton")
    hit:GetScript("OnClick")(hit, "LeftButton")
    mw:RunTimers()
    Check(ui.viewport._selectedHandle == second and PartNow() == "messages",
        "physical hit did not select the message and its part")

    do
        local x, y, menu, open = cursorX, cursorY, P.AnchoredContextMenu, ui.onOpen
        local choices, selected, saved = {}, nil, {}
        for _, region in ipairs({ window, second }) do
            saved[region] = { region.GetRect, region.GetEffectiveScale }
            region.GetRect = function() return 5000, 60, 40, 20 end
            region.GetEffectiveScale = function() return 1 end
        end
        local modifier = env.IsModifierKeyDown
        env.IsModifierKeyDown = function() return false end
        cursorX, cursorY = 5010, 70
        P.AnchoredContextMenu = function(owner, build)
            choices = Support.ReadOverlapMenu(owner, build)
        end
        ui.onOpen = function(handle) selected = handle return open(handle) end
        window:GetScript("OnClick")(window, "LeftButton")
        Check(#choices == 2 and not selected, "the chat window did not offer the covered message")
        for region, savedMethods in pairs(saved) do region.GetRect, region.GetEffectiveScale = unpack(savedMethods) end
        cursorX, cursorY, env.IsModifierKeyDown = x, y, modifier
        choices[2].enter()
        Check(Outlined(second) and not selected, "hovering the covered message should only outline it")
        choices[2].leave()
        choices[2].choose()
        mw:RunTimers()
        Check(selected == second and ui.viewport._selectedHandle == second and PartNow() == "messages",
            "the chat picker lost the chosen message while opening its settings")
        P.AnchoredContextMenu, ui.onOpen = menu, open
    end

    positions[1] = {90, 92}
    ui.runtimeRefresh()
    Check(first:GetWidth() == 70 and first:GetHeight() == 8 and Pick(100, 103) == first and Pick(102, 99) == nil,
        "message hit was not clipped at the window edge")
    lines[1]:SetTextColor(1, 1, 1, 0)
    P.ChatPreviewPaint.AnchorMessage(first)
    Check(not first:IsMouseEnabled() and Pick(100, 103) == window, "invisible message intercepts the window")
    E.Select(ui, "messageText")
    Check(ui.viewport._selectedHandle == second, "position selection did not pick the visible message")
    Exact("messageTextX")
    Check(parts.textClip:IsVisible() and Pick(120, 138) == second, "position search did not select the visible message")
    positions[1], positions[2] = {100, 220}, {110, 240}
    ui.runtimeRefresh()
    E.Select(ui, "messageText")
    Check(ui.viewport._selectedHandle == first and deps.IsPlaced(first) and not first:IsMouseEnabled(),
        "exact position editing is unavailable when all messages are clipped")
    sample.GetRect = oldSampleRect
    for index, line in ipairs(lines) do
        line.GetRect, line.GetWrappedWidth, line.GetStringHeight = oldRects[index], oldWidths[index], oldHeights[index]
    end
    P.ChatPreviewText.Lines = SampleLines
    Check(P.SetMany("chat", { completeMessages = oldComplete, highlightKeywords = oldHighlight }), "message geometry cleanup failed")
    mw:RunTimers()
    ui.runtimeRefresh()
end
local before = P.Get("chat", "inputWidth")
Check(P.Set("chat", "inputWidth", 344), "input width setter refused")
mw:RunTimers()
Check(parts.input:GetWidth() == 344, "input width did not reach the preview")
E.Select(ui, "input")
Check(parts.input:IsShown() and ui.targets.input:IsVisible() and ui.viewport._selectedHandle == ui.targets.input,
    "the input line is on but the preview does not draw or select it")
Exact("inputX")
Check(parts.input:IsShown() and ui.viewport._selectedHandle == ui.targets.input and P.Get("chat", "inputWidth") == 344,
    "position search did not select the input line")
local toolbar = P.Get("chat", "headerToolbar")
Check(P.Set("chat", "headerToolbar", true), "toolbar fixture refused")
mw:RunTimers()
Check(parts.toolbar:IsShown() and not parts.copy:IsShown(), "header tools on: the preview must draw the tools, not the copy button")
Check(P.Set("chat", "headerToolbar", false), "copy fixture refused")
mw:RunTimers()
Check(not parts.toolbar:IsShown() and parts.copy:IsShown() == (P.Get("chat", "copyMessages") == true),
    "header tools off: the preview drew art that is off")
Check(P.Set("chat", "headerToolbar", toolbar), "toolbar cleanup refused")
mw:RunTimers()
Check(ui.targets.window:IsShown() and parts.input:IsVisible(), "the chat window or its input is not drawn")
Check(P.Set("chat", "headerClock", true), "clock fixture refused")
mw:RunTimers()
local clock = parts.visual.headerClock
local clockLink = ui.extraLinks[clock]
Check(clock:IsShown() and clockLink:IsShown(), "the header clock is on but the preview does not draw it")
Check(P.Set("chat", "headerClock", false), "clock off fixture refused")
mw:RunTimers()
Check(not clock:IsShown() and not clockLink:IsShown(), "the header clock is off but the preview draws it or its hit target")
Exact("headerClock")
Check(PartNow() == "clock" and not P.Get("chat", "headerClock"),
    "the clock switch is not reachable while the clock is off")
local sidebarOn = P.Get("chat", "sidebarPanel")
Check(P.Set("chat", "sidebarPanel", true), "sidebar fixture refused")
mw:RunTimers()
Check(parts.sidebar:IsShown() == (P.Get("chat", "panelAlpha") > 0) and ui.targets.sidebar:IsShown(),
    "the sidebar is on but the preview does not draw it")
Check(P.Set("chat", "sidebarPanel", false), "sidebar off fixture refused")
mw:RunTimers()
Check(not parts.sidebar:IsShown() and not ui.targets.sidebar:IsVisible(), "the sidebar is off but its hit target is active")
Check(P.Set("chat", "sidebarPanel", sidebarOn), "sidebar cleanup refused")
mw:RunTimers()
Check(P.Set("chat", "inputWidth", before), "input width cleanup refused")
mw:RunTimers()
Check(parts.input:GetWidth() == parts.sample:GetWidth() + 2 * P.Get("chat", "padding"), "auto width does not match the padded preview")

do
    -- Exercise the real More menu and its enable states after each native change.
    local more = assert(mod.nav.ui.topActions.more)
    local rail = {}
    local function Refresh()
        ui.runtimeRefresh() P.Refresh() mw:RunTimers()
        local old, items = P.AnchoredContextMenu, {}
        P.AnchoredContextMenu = function(owner, generator)
            Check(owner == more and owner:IsVisible(), "tab actions have no visible anchor")
            generator(owner, { CreateButton = function(_, label, click)
                local item = { click = click, SetEnabled = function(self, on) self.enabled = on end,
                    SetOnEnter = function(self, enter) self.enter = enter end }
                items[label] = item
                return item
            end })
        end
        more:GetScript("OnClick")(more)
        P.AnchoredContextMenu = old
        rail.create = assert(items["|cff45dfab+ " .. P.Tr("Create new chat tab") .. "|r"], "missing green create action")
        rail.restore = items["|cff45dfab+ " .. P.Tr("Add Combat Log tab") .. "|r"]
        rail.rename = assert(items[P.Tr("Rename chat tab")], "missing rename action")
        rail.delete = assert(items["|cffff6868" .. P.Tr("Delete chat tabs") .. "|r"], "missing red delete action")
    end
    local function Detached()
        local items, oldMenu = {}, P.AnchoredContextMenu
        P.AnchoredContextMenu = function(owner, generator)
            generator(owner, { CreateTitle = function() end, CreateButton = function(_, label) items[#items + 1] = label end })
        end
        P.ChatPreviewWindows.OpenDetachedMenu(more)
        P.AnchoredContextMenu = oldMenu
        return items
    end
    Refresh()
    Check(rail.create.enabled, "preview lacks a green native tab action")
    -- The hovered row borrows the secure click that opens Blizzard's tab menu; its own click only closes the menu.
    env.FCF_OpenNewWindow = function() error("a chat tab was created from Suite code") end
    do
        local secureClick, row, secured = P.SecureClick, {}, nil
        P.SecureClick = function(button, target, hover, macro) secured = { button, hover, macro, target = target() } end
        rail.create.enter(row)
        P.SecureClick = secureClick
        Check(secured[1] == row and secured[2] and secured[3] == "/click ChatFrame1Tab RightButton" and not secured.target,
            "preview create does not open Blizzard's tab menu")
    end
    rail.create.click()
    Check(not rail.delete.enabled and not rail.rename.enabled,
        "preview tab actions are active with reserved tabs only")
    tabSlot = false
    Refresh()
    Check(not rail.create.enabled and not rail.create.enter, "preview create bypassed native tab capacity")
    tabSlot = true
    env.ChatConfigFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.ChatConfigFrame:Hide()
    env.FCF_DockUpdate = function() end

    local guild = env.CreateFrame("Frame", nil, env.UIParent)
    local loot = env.CreateFrame("Frame", nil, env.UIParent)
    guild:SetSize(440, 180)
    loot:SetSize(270, 210)
    env.ChatFrame3, env.ChatFrame4 = guild, loot
    env.GetChatWindowInfo = function(index) return index == 3 and "Guild" or "Loot" end
    local notify = ui.viewport:GetScript("OnEvent")
    notify(ui.viewport, "UPDATE_FLOATING_CHAT_WINDOWS")
    local detached = Detached()
    Check(#detached == 2 and detached[1] == "Guild  #3" and detached[2] == "Loot  #4",
        "the detached windows menu lost a window, its name or its slot")
    guild.isDocked = true
    notify(ui.viewport, "UPDATE_FLOATING_CHAT_WINDOWS")
    detached = Detached()
    Check(#detached == 1 and detached[1] == "Loot  #4", "a redocked window stayed in the detached windows menu")
    local trade = env.CreateFrame("Frame", nil, env.UIParent)
    trade.isDocked = true
    trade:Hide()
    env.ChatFrame5 = trade
    local names = { [3] = "Guild", [4] = "Loot", [5] = "Trade" }
    env.GetChatWindowInfo = function(index) return names[index] end
    do
        local actions, rename, writes = {}, nil, 0
        local oldMenu, oldAsk = P.AnchoredContextMenu, P.AskText
        local edit = env.CreateFrame("EditBox", nil, env.UIParent)
        edit.HighlightText = function(self) self.highlighted = true end
        P.AnchoredContextMenu = function(owner, generator)
            Check(owner == more, "rename list opened under the wrong button")
            generator(owner, { CreateTitle = function() end, CreateButton = function(_, label, pick) actions[label] = pick end })
        end
        P.AskText = function(key, _, onAccept, max)
            Check(key == "chat-rename-tab" and max == 31, "rename missed the chat name prompt or limit")
            rename = onAccept
            return { GetEditBox = function() return edit end }
        end
        env.FCF_SetWindowName = function(frame, name)
            local index = frame == trade and 5 or frame == loot and 4
            Check(index, "rename tried to change a built-in or temporary tab")
            names[index], writes = name, writes + 1
        end
        Refresh()
        Check(rail.rename.enabled, "the fixed rename action was disabled with custom tabs")
        rail.rename.click()
        Check(actions["Loot  #4"] and actions["Trade  #5"] and not actions["Guild  #3"] and not rename,
            "the picker did not list exactly the docked and detached custom tabs")
        actions["Trade  #5"]()
        Check(rename and edit:GetText() == "Trade" and edit.highlighted and writes == 0, "the current name was not prefilled")
        rename("Trade News")
        Check(names[5] == "Trade News" and names[4] == "Loot" and writes == 1, "the picker renamed the wrong tab")
        function trade:GetID() return 5 end
        runtime.Chat.FloatingWindowClosed(trade)
        rename = nil
        actions["Trade  #5"]()
        Check(not rename and writes == 1, "a stale chooser row opened a prompt for the reused slot")

        local tab = parts.tabs[2]
        local handle
        for _, candidate in ipairs(ui.handles) do if candidate.region == tab then handle = candidate break end end
        assert(handle, "the visible tab has no handle")
        local function RightClick()
            handle:GetScript("OnMouseDown")(handle, "RightButton")
            handle:GetScript("OnMouseUp")(handle, "RightButton")
            handle:GetScript("OnClick")(handle, "RightButton")
        end
        tab.previewTabID, tab.previewTabGeneration = 4, runtime.Chat.TabGeneration(4)
        rename = nil
        RightClick()
        Check(rename and edit:GetText() == "Loot" and ui.viewport._selectedHandle == handle,
            "right-click did not rename the exact tab directly in the preview")
        rename("Raid Loot")
        Check(names[4] == "Raid Loot" and Detached()[1] == "Raid Loot  #4" and writes == 2,
            "renaming did not immediately update the detached windows")
        tab.previewTabID, tab.previewTabGeneration = 4, runtime.Chat.TabGeneration(4) - 1
        rename = nil
        RightClick()
        Check(not rename, "a stale painted tab opened a prompt for its replacement")
        names[4], names[5] = "Loot", "Trade"
        ui.runtimeRefresh()
        P.AnchoredContextMenu, P.AskText = oldMenu, oldAsk
    end
    local popped, now = {}, env.GetTime()
    env.GetTime = function() return now end
    local context, confirmDialog, openPicker = P.ContextMenu, P.Confirm, P.OpenDeletePicker
    local popup
    P.OpenDeletePicker = function(...)
        popup = openPicker(...) or popup
    end
    P.ContextMenu = function() error("Delete chat tabs opened a Blizzard context menu") end
    P.Confirm = function() error("Delete chat tabs asked in a dialog that cannot run its macro") end
    env.FCF_GetCurrentChatFrameID = function() return 5 end
    env.FCF_PopInWindow = function() error("a chat tab was deleted from Suite code") end
    local function OpenDelete() rail.delete.click() end
    local function Press() popup.apply:GetScript("OnClick")(popup.apply) end
    -- The secure click: Blizzard closes the tabs its macro names, then the button's own pick follows.
    local function Answer(delay)
        now = now + (delay or 1)
        local macro = popup.apply.secureMacro()
        for index in (macro or ""):gmatch("/click ChatFrame(%d+)Tab MiddleButton") do
            local frame = env["ChatFrame" .. index]
            popped[#popped + 1] = frame
            frame.isDocked = false
            frame:Hide()
        end
        Press()
        return macro
    end
    Check(rail.delete.enabled and not popup, "delete popup was missing or was built eagerly")
    OpenDelete()
    assert(popup)
    local first, second = popup.rows[1].toggle, popup.rows[2].toggle
    Check(popup:IsVisible() and popup.anchor == more and #popup.snapshot == 2, "wrong menu anchor or eligible tabs")
    Check(first._msuf2QuietCheckBox and second._msuf2QuietCheckBox and popup.apply._msuf2Danger,
        "delete popup did not use Menu2 checkbox and action styles")
    Check(P.HM.GetControlLabel(first):GetText() == "Loot  #4" and P.HM.GetControlLabel(second):GetText() == "Trade  #5",
        "delete picker missed a docked or floating user tab")
    local title = popup.title:GetText()
    Press()
    Check(not popup.apply:IsEnabled() and popup.title:GetText() == title, "empty selection asked for confirmation")
    first:GetScript("OnClick")(first)
    Check(first:GetChecked() and popup.apply:IsEnabled(), "checking a row did not enable deletion")
    first:GetScript("OnClick")(first)
    Check(not first:GetChecked() and not popup.apply:IsEnabled(), "unchecking the last row left deletion enabled")
    first:GetScript("OnClick")(first)
    OpenDelete()
    Check(not popup:IsShown(), "pressing the anchor again did not close the popup")
    OpenDelete()
    Check(popup.rows[1].toggle == first and not first:GetChecked(),
        "reopening rebuilt the popup or kept its previous selection")
    local propagated
    popup.SetPropagateKeyboardInput = function(_, value) propagated = value end
    local keyDown = popup:GetScript("OnKeyDown")
    keyDown(popup, "A")
    Check(popup:IsShown() and propagated, "a regular key did not pass through the popup")
    keyDown(popup, "ESCAPE")
    Check(not popup:IsShown() and propagated == false, "Escape did not dismiss only the popup")
    OpenDelete()
    Check(propagated, "reopening retained Escape's keyboard capture")
    popup:GetScript("OnEvent")(popup, "PLAYER_REGEN_DISABLED")
    Check(not popup:IsShown(), "combat did not dismiss the popup")
    OpenDelete()
    first:GetScript("OnClick")(first)
    second:GetScript("OnClick")(second)
    Check(first:GetChecked() and second:GetChecked() and popup.apply:IsEnabled(), "multi-selection lost checked rows")
    Press()
    Check(popup:IsShown() and #popped == 0 and popup.title:GetText() == P.Tr("Delete these chat tabs?"),
        "delete did not ask before it closed the selected tabs")
    Check(not Answer(.1) and popup:IsShown(), "a double click answered the question it opened")
    Answer()
    Check(not popup:IsShown() and popped[1] == loot and popped[2] == trade and #Detached() == 0,
        "delete did not use Blizzard's close action for both selected windows")
    -- Reserved slot 2 uses a profile preference, even when no ordinary tab can be created or removed.
    local previous, active = P.S.ChatCanHideCombatLog, true
    P.S.ChatCanHideCombatLog = function() return active end
    tabSlot = false
    Refresh()
    Check(rail.delete.enabled and not rail.rename.enabled and not rail.restore, "log only enabled the wrong tab actions")
    local function PickLog()
        OpenDelete()
        Check(#popup.snapshot == 1 and P.HM.GetControlLabel(first):GetText() == P.Tr("Combat Log (hide only)"),
            "combat log is missing or presented as a destructive operation")
        first:GetScript("OnClick")(first)
        Press()
    end
    PickLog()
    active = false
    Answer()
    Check(not P.Get("chat", "hideCombatLogTab"), "stale confirmation hid a detached combat log")
    active = true
    PickLog()
    combat = true
    Answer()
    combat = false
    popup:Hide()
    Check(not P.Get("chat", "hideCombatLogTab"), "confirmation hid the log in combat")
    PickLog()
    Answer()
    Refresh()
    Check(P.Get("chat", "hideCombatLogTab") and #popped == 2 and not rail.delete.enabled and not rail.rename.enabled,
        "hide did not preserve the native combat log")
    Check(rail.restore and rail.restore.enabled and not rail.create.enabled, "full chat prevented adding the log back")
    combat = true
    rail.restore.click()
    combat = false
    Check(P.Get("chat", "hideCombatLogTab"), "combat allowed restoring the log")
    rail.restore.click()
    Refresh()
    Check(not P.Get("chat", "hideCombatLogTab") and not rail.restore and rail.delete.enabled and #popped == 2,
        "Add did not restore the reserved tab")
    trade.isDocked = true
    Refresh()
    OpenDelete()
    Check(#popup.snapshot == 2, "mixed picker omitted the log or a user tab")
    first:GetScript("OnClick")(first)
    second:GetScript("OnClick")(second)
    Press()
    Answer()
    Check(#popped == 3 and popped[3] == trade and P.Get("chat", "hideCombatLogTab"),
        "mixed selection must delete only the user tab and preserve the log")
    P.ChatPreviewWindows.RestoreLog(ui)
    P.S.ChatCanHideCombatLog, tabSlot = previous, true
    P.ContextMenu, P.Confirm, P.OpenDeletePicker = context, confirmDialog, openPicker
end

do
    assert(mod.nav.SelectPart("input", { tab = "all" }))
    local all = mod.allSettings.Current(mod.nav.ui)
    local button = all.rowByKey.animateInput.widgets[2]
    local savedAnimate, savedPush = P.Get("chat", "animateInput"), P.Get("chat", "inputPushMessages")
    P.S.SetMany("chat", { animateInput = false, inputPushMessages = false })
    P.Refresh()
    mw:RunTimers(200)
    Check(not button:IsEnabled(), "the input animation preview is active with all animation settings off")
    P.S.Set("chat", "animateInput", true)
    P.Refresh()
    mw:RunTimers(200)
    Check(button:IsEnabled(), "enabling input animation left its preview button disabled")
    P.S.SetMany("chat", { animateInput = savedAnimate, inputPushMessages = savedPush })
    mod.nav.SelectPart("chat", { tab = "basics" })
    mw:RunTimers(200)
end

-- Maximize builds a second copy of the page; Restore shows the first again. Clicks and
-- selections then reach the preview on screen, not the hidden copy.
do
    local normal = ui
    local function Reopen(state)
        M.frame._msuf2WindowState = state
        Check(M.SelectPage("home") and M.SelectPage("suite_chat"), "could not reopen Chat as " .. state)
        mw:RunTimers()
    end
    Reopen("maximized")
    Check(ui ~= normal and P.ChatEditorPreview.Current() == ui, "fixture: maximize did not build its own Chat preview")
    Reopen("normal")
    -- The fixture does not dispatch OnShow to the shown copy; the client does.
    normal.viewport:GetScript("OnShow")(normal.viewport)
    Check(P.ChatEditorPreview.Current() == normal, "after Restore the Chat page drives the hidden maximized preview")
    M.frame._msuf2WindowState, ui = nil, normal
end
print("Chat interactive preview " .. flavor .. ": " .. checks .. " checks passed")
