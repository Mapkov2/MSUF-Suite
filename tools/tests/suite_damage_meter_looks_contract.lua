-- Real-host contract of the damage meter's All windows tab (DamageMeterLooks.lua on Menu/LookPage.lua): the page
-- opens on the looks; every look card writes its look in one undo step, is marked, and Undo brings the values back;
-- Current look restores what was set before the first pick; MSUF Blizzard's card shows the setup preset's colors;
-- "How many windows" writes the count in one step and keeps the hidden windows' settings, More offers the counts above
-- three; "For all windows" shows the settings of the All windows tab and the tab brings the looks back; a window in the
-- preview opens its tab; a jump to a setting leaves the looks; Show me drives the sample; combat refuses every click.
-- A global Shapes edit and the parts of MSUF's frames it moves are one undo step.
-- usage: lua suite_damage_meter_looks_contract.lua <root> <flavor> <host>
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local ID = "damageMeter"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local Emulator = assert(loadfile(host .. "/tools/tests/encoding_util_emulator.lua"))()
-- This world's Enum makes up every value it is asked for; the codec needs the real compression enums.
local function RealEnums(env)
    if rawget(env.Enum, "CompressionMethod") == Emulator.CompressionMethod then return end
    env.Enum = setmetatable({ CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel },
        { __index = env.Enum })
end
local function InstallLineMethods(world)
    -- MSUF's offline C_EncodingUtil before the core captures it: MSUF Blizzard's preset decodes as in the game.
    world.env.C_EncodingUtil = Emulator.New()
    RealEnums(world.env)
    -- The client's number formatters and power API: the meter sample prints amounts, Undo applies the host's frames.
    MenuWorld.InstallNativeUnitInputs(world)
    -- Retail sends public preview amounts through a formatter object. Keep the host's finite-number check.
    world.env.C_StringUtil = {
        CreateAbbreviatedNumberFormatter = function()
            return {
                SetBreakpoints = function(self, points) self.ready = #points > 0 end,
                FormatNumber = function(self, value)
                    assert(self.ready, "preview formatter has no breakpoints")
                    return world.env.AbbreviateNumbers(value)
                end,
            }
        end,
    }
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
RealEnums(env)
local methods = world.widgets.Methods
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.GetOwner = methods.GetOwner or function(self) return self.owner end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function(self, value) self.propagate = value end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local combat = false
env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return combat end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
local Load
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = (name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil) and name ~= "MSUF_Suite_Presets"
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end,
    LoadAddOn = function(name)
        if name == "MSUF_Suite_Presets" then Load(name, {}) return true end
        return false, "MISSING"
    end,
    GetNumAddOns = function() return 0 end,
}
Load = function(addon, namespace)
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
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config(ID).enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
-- The meter's runtime draws the windows beside the looks (S.DamageMeterDrawMenuPreview). This world answers
-- unknown globals with stub tables; the sample's names need the plain client answers.
env.issecretvalue, env.Ambiguate = function() return false end, function(name) return name end
local private = {}
Load("MSUF_Suite_Modules", {})
Load("MSUF_Suite_DamageMeter", private)
private.DamageMeter.M.config = Suite.Suite.Config(ID)
-- Previewing dark header buttons must start from a different saved style.
assert(P.SetMany(ID, { windowCount = 2, headerButtonStyle = 1 }))

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local function Click(button, name)
    -- The handler and its hooks, as a click runs them.
    if Check(button ~= nil, "missing button: " .. tostring(name)) then MenuWorld.FireScript(button, "OnClick", "LeftButton") end
end
local Looks, Window = P.DamageMeterLooks, P.DamageMeterWindow
local mod = assert(P.EditorRegistry.Modules()[ID], "damageMeter is not registered on the editor shell")
-- The homes (Menu/EditorHomes.lua on DamageMeterHomesData.lua): every setting in exactly one home and section.
for _, text in ipairs(dofile(root .. "/tools/tests/suite_homes_support.lua").Check(P, ID)) do Check(false, "homes: " .. text) end
Check(P.EditorHomes.Of(mod) ~= nil, "the page does not use its homes")
-- A narrow window can keep a wider page canvas. The widget fixture does not resolve opposing anchors.
M.frame:SetWidth(1059)
M.scrollFrame:SetWidth(800)
M.GetContentMetrics = function() return 1000, 720 end
local readModule, reads = Suite.ProfileIO.RawModule, 0
Suite.ProfileIO.RawModule = function(...)
    reads = reads + 1
    return readModule(...)
end
assert(M.SelectPage(mod.page), "the damage meter page did not open")
mw:RunTimers(1000)
local ui = assert(mod.nav.ui, "the page did not attach the editor")
local _, _, _, headerX = ui.head:GetPoint()
Check(headerX + ui.head:GetWidth() <= M.scrollFrame:GetWidth(), "the right-aligned actions extend past the viewport")
Check(ui.body:GetParent():GetWidth() + ui.builder.x <= M.scrollFrame:GetWidth(), "the board column extends past the viewport")
local function Resize(width)
    M.scrollFrame:SetWidth(width)
    for _, resize in ipairs(ui.ctx.entry.resizeCallbacks) do resize(width, 720) end
    Check(headerX + ui.head:GetWidth() <= width and ui.builder.x + ui.body:GetParent():GetWidth() <= width,
        "the retained editor exceeds the resized viewport")
    local rows = {}
    local switchHit = ui.enableSwitch and ui.enableSwitch._msuf2LabelHit
    for _, button in ipairs({ ui.head:GetChildren() }) do
        if button:IsShown() and button:GetObjectType() == "Button" and button ~= ui.layoutButton and button ~= switchHit then
            local point, parent, anchor, x, y = button:GetPoint()
            Check(parent == ui.head and anchor == "TOPLEFT", "header control does not follow the visible area")
            local left = point == "RIGHT" and x - button:GetWidth() or x
            local right = left + button:GetWidth()
            if button == ui.addWindow and ui.layoutButton then left = left - ui.layoutButton:GetWidth() - 6 end
            Check(left >= 0 and right + headerX <= width and -y + button:GetHeight() / 2 <= ui.head:GetHeight(),
                "header control outside the visible header")
            rows[y] = rows[y] or {}
            for _, other in ipairs(rows[y]) do Check(left >= other[2] or right <= other[1], "overlapping header controls") end
            rows[y][#rows[y] + 1] = { left, right }
        end
    end
end
Resize(670)
Resize(800)
-- A host tab layout can expose every configured button before the next page refresh.
for _, button in ipairs(ui.selector.buttons) do button:Show() end
ui.fitMeter()
Check(not ui.selector.buttons[4]:IsShown() and ui.head:GetHeight() == 56,
    "unused windows reserve an empty second tab row")
Resize(800)
ui.body:SetSize(1500, 700)
ui:Layout()
mw:RunTimers(200)

-- 1. The first visit opens on the looks: list and settings step aside, every window beside them.
local page, board = Looks.Page()
assert(page and board, "no look page")
-- The simulated host does not run OnShow on Show.
MenuWorld.FireScript(page.frame, "OnShow")
MenuWorld.FireScript(board, "OnShow")
Suite.ProfileIO.RawModule = readModule
Check(reads == 0, "the first look decoded the full installer profile")
Check(Looks.Active() and P.EditorRegistry.Scope(mod) == Window.ALL, "the page did not open on the looks")
Check(not ui.elementPanel:IsShown() and not ui.inspector:IsShown(), "the list or the settings show beside the looks")
Check(board:IsShown() and board.slots[1] and board.slots[2] and board.slots[2]:IsShown(), "the preview does not show both windows")
assert(page.built, "the look page did not show: " .. table.concat(failures, "; "))
-- A window's click target lies over its drawn window: above every frame of it that takes the mouse, not under them.
local function MouseLevel(frame, top)
    if frame:IsMouseEnabled() then top = math.max(top, frame:GetFrameLevel() or 0) end
    for _, child in ipairs({ frame:GetChildren() }) do top = MouseLevel(child, top) end
    return top
end
for index = 1, 2 do
    local slot = board.slots[index]
    Check(slot and slot.hit and slot.hit:GetParent() == slot and slot.hit:GetFrameLevel() > MouseLevel(slot.stage, 0),
        "window " .. index .. " in the preview has no click target above its drawn window")
end

local function CheckBoard(width, count)
    board:SetWidth(width)
    MenuWorld.FireScript(board, "OnSizeChanged", width, board:GetHeight())
    Check(board.hint:GetWidth() <= width, "the board hint exceeds the column")
    local right, row = 0, nil
    for i = 1, count do
        local slot = board.slots[i]
        local _, _, _, x, y = slot:GetPoint()
        Check(y ~= row or x >= right, "window labels overlap")
        right, row = x + math.max(slot:GetWidth(), slot.label:GetWidth()), y
        local fits = x >= -0.01 and right <= width + 0.01
        -- Manual zoom may exceed the clip. Both edges must be reachable by
        -- panning the actual stage, while Fit must show the entire window.
        if not fits and board.zoom.hand and board.zoom.current > 1 then
            local pan = board.zoom.input
            local offset = (slot:GetWidth() - width) / 2
            assert(pan:Move(offset, 0))
            local left = x + select(4, board.origin:GetPoint())
            assert(pan:Move(-offset, 0))
            local edge = right + select(4, board.origin:GetPoint())
            assert(pan:Move(0, 0))
            fits = math.abs(left) < .01 and math.abs(edge - width) < .01
        end
        Check(fits and -y + slot:GetHeight() <= board.contentHeight, "window " .. i .. " is clipped")
    end
end
if flavor == "Forever" then
    CheckBoard(450, 2)
    Check(board.slots[1].stage:GetScale() >= .8, "F-3 overview shrinks row text too far")
end
CheckBoard(150, 2)
CheckBoard(ui.previewColumn:GetWidth(), 2)

-- 2. Every look card: one undo step, marked, Undo restores.
local keys = page.spec.keys()
local function Snapshot()
    local values = {}
    for _, key in ipairs(keys) do values[key] = P.Get(ID, key) end
    return values
end
local function Same(a, b)
    for _, key in ipairs(keys) do if a[key] ~= b[key] then return false, key end end
    return true
end
-- Current look is what the look keys held when the look page first showed (LookPage Snapshot): that is the start.
local caption = assert(page.rows[1].head.caption)
Check(caption._msuf2FontRole == "caption" and caption.textColor[1] == P.T.colors.muted[1],
    "How many windows caption is not muted Regular")
Check(page.cards[1].note._msuf2FontRole == "caption", "a look caption has card weight")
do
    local mini = page.cards[1].picture.mini
    Check(mini.rows[1].icon and mini.rows[1].icon.texture, "missing class icon")
    Check(mini.rows[1].name:GetText() == "1. Mapko", "missing sample name")
    Check((select(2, mini.rows[1].name:GetFont()) or 0) >= 12, "tiny card player text")
    Check(page.cards[1].name._msuf2FontRole == "card", "regular meter caption")
    Check(board.zoomIn and board.zoomOut and board.fit and board.help, "missing overview tools")
    Check(board.animate and board.snap, "missing motion or snapping")
    if board.zoomIn then
        local before = board.slots[1]:GetWidth()
        Click(board.zoomOut)
        Check(board.slots[1]:GetWidth() < before, "zoom out had no effect")
        Click(board.fit)
        Check(board.slots[1]:GetWidth() == before, "fit did not restore scale")
        Click(board.animate)
        Check(board.motion.armed, "motion did not start")
        local first = board.slots[1].stage.damageMeterMenuPreview.sampleFight
        local second = board.slots[2].stage.damageMeterMenuPreview.sampleFight
        local a, b = first.totalAmount, second.totalAmount
        board.motion.movers.windows(10)
        Check(first.totalAmount > a and second.totalAmount > b, "Animate left a window's rows frozen")
        a, b = first.totalAmount, second.totalAmount
        board.motion.movers.windows(.001)
        Check(first.totalAmount == a and second.totalAmount == b, "Animate bypassed the refresh interval")
        Click(board.animate)
        Check(not board.motion.armed, "motion did not stop")
    end
end
local start = Snapshot()
-- A color of its own first: no card holds the saved values, so every pick writes.
assert(P.SetMany(ID, { bgColor = "123456" }))
page:Refresh(true)
local cards, blizzard = 0, false
for _, frame in ipairs(page.cards) do
    local card = frame.card
    if card.key ~= P.LookPage.CURRENT then
        cards = cards + 1
        blizzard = blizzard or card.key == "blizzard"
        local before, steps = Snapshot(), #M.historyUndo
        M.Refresh(ui.ctx)
        local title = board.slots[1].stage.damageMeterMenuPreview.title
        local original = title.textColor[1]
        Click(frame)
        M.Refresh(ui.ctx)
        local picked = title.textColor[1]
        local values = P.LookPage.CardValues(page, card.key)
        for key, value in pairs(values) do Check(P.Get(ID, key) == value, card.name .. " did not write " .. key) end
        Check(#M.historyUndo == steps + 1, card.name .. " was not one undo step")
        local step = M.historyUndo[#M.historyUndo]
        Check(step and step.label == P.Tr("%s, Look: %s"):format(P.Tr("All windows"), P.Tr(card.name)),
            card.name .. ": the undo step is labelled " .. tostring(step and step.label))
        page:Refresh(true)
        Check(P.LookPage.Selected(page) == card.key and frame.selected, card.name .. " is not marked")
        Check(M.Undo() == true, card.name .. ": Undo failed")
        M.Refresh(ui.ctx)
        Check(title.textColor[1] == original, card.name .. ": Undo left the wrong title color on the board")
        if card.key == "blizzard" then
            Check(picked ~= original and M.Redo(), "the Blizzard title did not change or Redo failed")
            M.Refresh(ui.ctx)
            Check(title.textColor[1] == picked, "Redo did not repaint the Blizzard title")
            assert(M.Undo())
            M.Refresh(ui.ctx)
        end
        local same, key = Same(Snapshot(), before)
        Check(same, card.name .. ": Undo did not restore " .. tostring(key))
    end
end
-- Undo also queues the host's full frame apply, which this world's unit frames cannot run; it is not under test.
world.widgets:ClearTimers()
Check(cards == 6, "expected six look cards, got " .. cards)
Check(blizzard, "the MSUF Blizzard card is missing")
local values = P.LookPage.CardValues(page, "blizzard")
Check(values and values.borderColor == "ad8542" and values.barColor == "ffd15d", "the Blizzard card is not MSUF Blizzard's meter")
-- The card reads only the meter's table; it holds what the installer's full path (Installer.lua FactoryProfile) installs.
local blizzardText = Suite.Presets.Layout("blizzard", "Module")
local profile = assert(Suite.ProfileIO.PrepareProfile(blizzardText, false))
local installed = Suite.Presets.SetupProfile(profile, "blizzard").suite.modules[ID]
for key in pairs(P.catalog[ID].look.visualKeys) do
    Check(values and values[key] == installed[key], ("the Blizzard card's %s is %s, MSUF Blizzard installs %s"):format(key,
        tostring(values and values[key]), tostring(installed[key])))
end
-- Keep the generic preset reader independent of the two look cards. Its second
-- module must still reuse the first decode and return an isolated copy.
assert(Suite.ProfileIO.RawModule(blizzardText, ID))
do
    local storageCodec, codecCalls = Suite.ProfileIO.StorageCodec, 0
    Suite.ProfileIO.StorageCodec = function(...)
        codecCalls = codecCalls + 1
        return storageCodec(...)
    end
    local rawMinimap = assert(Suite.ProfileIO.RawModule, "missing shared ProfileIO.RawModule")(blizzardText, "minimap")
    Suite.ProfileIO.StorageCodec = storageCodec
    Check(type(rawMinimap) == "table" and codecCalls == 0,
        "RawModule re-decoded the Blizzard preset (" .. codecCalls .. " codec calls)")
    local origShape = rawMinimap.shape
    rawMinimap.shape = -999
    local rawMinimap2 = Suite.ProfileIO.RawModule(blizzardText, "minimap")
    Check(rawMinimap2.shape == origShape, "mutating a RawModule result corrupted the cache")
    local rawModules = { minimap = rawMinimap2 }
    local fullModules = { minimap = Suite.CopyValue(profile.suite.modules.minimap) }
    Suite.Presets.ApplyLayout(rawModules, { layout = "blizzard" })
    Suite.Presets.ApplyLayout(fullModules, { layout = "blizzard" })
    local mapLook, mapRules = P.catalog.minimap.look, P.catalog.minimap.rules
    for key in pairs(mapLook.visualKeys) do
        local rawVal = rawModules.minimap[key]
        local effective = rawVal == nil and mapRules[key].default or rawVal
        Check(effective == fullModules.minimap[key],
            ("raw minimap Blizzard %s=%s differed from PrepareProfile %s"):format(key,
                tostring(rawVal), tostring(fullModules.minimap[key])))
    end
    Check(rawModules.minimap[mapLook.key] == fullModules.minimap[mapLook.key],
        "raw minimap Blizzard stylePreset differed from PrepareProfile")
end
for _, id in ipairs({ ID, "minimap" }) do
    local raw = assert(Suite.ProfileIO.RawModule(blizzardText, id))
    local card = assert(P.LookPage.BlizzardModule(blizzardText, id))
    local look = P.catalog[id].look
    for key in pairs(look.visualKeys) do
        Check(card[key] == raw[key], id .. " Blizzard projection drifted at " .. key)
    end
    Check(card[look.key] == raw[look.key], id .. " Blizzard look key drifted")
    card[look.key] = -999
    Check(P.LookPage.BlizzardModule(blizzardText, id)[look.key] == raw[look.key], id .. " shared a mutable look")
end
-- Current look brings back what was set before the first pick.
Click(page.cards[1])
Check(Same(Snapshot(), start), "Current look did not restore the look of the page's opening")
page:Refresh(true)
Check(page.cards[1].selected, "Current look is not marked after its restore")
-- Class-colored names and values: the card pictures color them per player, each on its own (Rows.lua).
local function TextColor(text) local c = text.textColor or {} return c[1] end
for _, case in ipairs({ { true, false }, { false, true } }) do
    assert(P.SetMany(ID, { leftClassColor = case[1], rightClassColor = case[2] }))
    page:Refresh(true)
    local row = page.cards[2].picture.mini.rows[1]
    local warrior = 0.78
    Check((TextColor(row.name) == warrior) == case[1] and (TextColor(row.value) == warrior) == case[2],
        ("a card's names/values ignore the class colors (%s/%s)"):format(tostring(case[1]), tostring(case[2])))
end
assert(P.SetMany(ID, { leftClassColor = false, rightClassColor = false }))

-- 3. How many windows: one step each, the hidden window keeps its settings; More offers 4 and 5.
local tiles = page.rows[1].items
for _, tile in ipairs(tiles) do page.rows[1].row.paint(tile.item, tile.picture) end
local function Marked(tile) return tile.choiceTint ~= nil and tile.choiceTint:IsShown() end
Check(tiles[2].selected and Marked(tiles[2]) and not Marked(tiles[1]), "window count lacks a visible mark")
Check(tiles[1].picture.glyphs[1]:GetHeight() >= 36, "window glyph too small")
assert(P.SetMany(ID, { w2Type = 3, w2Width = 333 }))
Click(tiles[1])
Check(P.Get(ID, "windowCount") == 1 and P.Get(ID, "w2Type") == 3 and P.Get(ID, "w2Width") == 333,
    "one window lost window 2's settings")
local step = M.historyUndo[#M.historyUndo]
Check(step and step.label == P.Tr("%s: %s"):format(P.Tr("How many windows"), P.Tr("1 window")), "the count tile's undo label")
M.Refresh(ui.ctx)
Check(Marked(tiles[1]) and not Marked(tiles[2]), "selection mark stayed on two windows")
Check(not board.slots[2]:IsShown(), "one window left the second sample visible")
assert(M.Undo())
M.Refresh(ui.ctx)
Check(board.slots[2]:IsShown() and ui.selector.buttons[3]:IsShown(), "Undo did not restore window 2 on both board and tabs")
assert(M.Redo())
M.Refresh(ui.ctx)
Check(not board.slots[2]:IsShown() and not ui.selector.buttons[3]:IsShown(), "Redo did not remove window 2 on both board and tabs")
world.widgets:ClearTimers()
Click(tiles[3])
Check(P.Get(ID, "windowCount") == 3, "3 windows did not write")
local menu, anchored, previousMenu = nil, false, P.AnchoredContextMenu
P.AnchoredContextMenu = function(owner, generator)
    anchored = owner == tiles[4]
    P.ContextMenu(owner, generator)
end
P.ContextMenu = function(_, generator)
    menu = { buttons = {} }
    function menu:CreateButton(text, run) self.buttons[#self.buttons + 1] = { text = text, run = run } end
    generator(nil, menu)
end
Click(tiles[4])
P.AnchoredContextMenu = previousMenu
Check(anchored, "More must use the outside-dismiss menu on its tile")
Check(menu and #menu.buttons == Suite.DamageMeterMaxWindows - 3, "More did not offer the counts above three")
Check(P.Get(ID, "windowCount") == 3, "More wrote without a choice")
menu.buttons[#menu.buttons].run()
Check(P.Get(ID, "windowCount") == Suite.DamageMeterMaxWindows, "More's choice did not write")
-- The menu's refreshers run on its own timer; here at once.
M.Refresh(ui.ctx)
Check(tiles[4].selected and not tiles[3].selected, "More is not marked for five windows")
Check(board.slots[5] and board.slots[5]:IsShown(), "the preview does not show the fifth window")
CheckBoard(260, 5)
Click(board.fit)
local fitted = board.slots[1]:GetWidth()
Click(board.zoomIn)
Check(board.slots[1]:GetWidth() > fitted, "zoom in did not enlarge a stacked window")
CheckBoard(260, 5)
Click(board.fit)
CheckBoard(ui.previewColumn:GetWidth(), 5)
assert(P.SetMany(ID, { windowCount = 2 }))
M.Refresh(ui.ctx)
do
    local original = { w1Scale = P.Get(ID, "w1Scale"), w2Scale = P.Get(ID, "w2Scale") }
    assert(P.SetMany(ID, { w1Width = 900, w1Scale = 200, w2Width = 150, w2Scale = 50 }))
    CheckBoard(260, 2)
    Click(board.fit)
    local large, small = board.slots[1], board.slots[2]
    local before = small:GetWidth()
    Click(board.zoomIn)
    local after = small:GetWidth()
    CheckBoard(260, 2)
    Click(board.zoomOut)
    Check(before >= 70 and after > before and small:GetWidth() < after and large:GetWidth() <= 260.01,
        "stacked windows lost independent fit or zoom")
    assert(P.SetMany(ID, { w2Width = 900, w2Scale = 200 }))
    Click(board.fit)
    local row = large:GetWidth()
    Click(board.zoomIn)
    Check(large:GetWidth() > row, "zooming into a stack shrank the windows")
    for i = 1, 6 do Click(board.zoomIn) end
    local capped = large:GetWidth()
    Click(board.zoomOut)
    Check(large:GetWidth() < capped, "zoom out stalled at the column width")
    Click(board.fit)
    assert(P.SetMany(ID, original))
end
-- The overview replaces the ordinary header. Its title must still end before the changing clock.
do
    local settings = { w1Type = 9, w1Session = 2, w1Width = 150, titleSize = 14, headerTimerSize = 40,
        headerVisible = true, showTitle = true, combatTime = true, headerTimer = true, w1HideHeaderTimer = false }
    local restore = {}
    for key in pairs(settings) do restore[key] = P.Get(ID, key) end
    assert(P.SetMany(ID, settings))
    M.Refresh(ui.ctx)
    local win = board.slots[1].stage.damageMeterMenuPreview
    local function CheckTitle()
        local side, relative, edge, gap = win.title:GetPoint(2)
        Check(side == "RIGHT" and relative == win.timer and edge == "LEFT" and gap < 0,
            "overview title can overlap the sample clock")
    end
    Check(win.overall and win.title:IsShown() and win.timer:GetText() == "2:34", "missing overall sample header")
    CheckTitle()
    assert(P.SetMany(ID, { w1Session = 1 }))
    M.Refresh(ui.ctx)
    P.S.DamageMeterTickMenuPreview(win, 3599, 3504)
    Check(win.timer:GetText():find("59:59", 1, true), "overview clock did not grow")
    CheckTitle()
    assert(P.SetMany(ID, { showTitle = false, headerVisible = false }))
    M.Refresh(ui.ctx)
    Check(not win.title:IsShown() and not win.header:IsShown(), "overview restored a hidden title or header")
    assert(P.SetMany(ID, restore))
end
-- A window taller than the column: the board declares its whole height and scrolls with the column's wheel.
assert(P.SetMany(ID, { w1Height = 900, w1Width = 150, w2Width = 150 }))
ui.body:SetSize(1500, 400)
ui:Layout()
M.Refresh(ui.ctx)
local win1 = board.slots[1].stage.damageMeterMenuPreview
Check(win1 and board.slots[1].stage:GetHeight() == (win1.previewHeight or win1.frame:GetHeight()),
    "window 1's stage is not as tall as all it draws")
Check(ui.previewContentHeight == board.contentHeight and board.contentHeight > ui.columns.visible,
    "the tall board does not declare its height to the column")
MenuWorld.FireScript(ui.previewColumn, "OnMouseWheel", -1)
local _, _, _, _, boardY = board:GetPoint(1)
Check((ui.previewOffset or 0) > 0 and boardY == ui.previewOffset, ("the wheel does not scroll the board (%s, %s, %s, %s)"):format(
    tostring(ui.previewOffset), tostring(boardY), tostring(ui.previewContentHeight), tostring(ui.columns.visible)))
assert(P.SetMany(ID, { w1Height = 170, w1Width = 260, w2Width = 333 }))
ui.body:SetSize(1500, 700)
ui:Layout()
M.Refresh(ui.ctx)

-- 4. For all windows: the settings of the All windows tab; the tab brings the looks back.
Click(page.wide)
Check(not Looks.Active() and P.EditorRegistry.Scope(mod) == Window.ALL and ui.elementPanel:IsShown(),
    "For all windows did not show the shared settings")
if M.PageNavigation then
    Click(ui.selector.buttons[2])
    Check(P.EditorRegistry.Scope(mod) == "w1", "fixture did not open window 1")
    Click(ui.selector.buttons[1])
    Check(Looks.Active() and M.GoBackPage() and P.EditorRegistry.Scope(mod) == "w1", "Back hit intermediate All windows settings")
    Check(M.GoBackPage() and P.EditorRegistry.Scope(mod) == Window.ALL and not Looks.Active(), "Back lost shared window settings")
end
Click(ui.selector.buttons[1])
Check(Looks.Active(), "the All windows tab did not bring the looks back")

-- 5. A window in the preview opens its tab; a jump to a setting leaves the looks.
Click(board.slots[2].hit, "window 2 in the preview")
Check(P.EditorRegistry.Scope(mod) == "w2" and Window.Selected() == 2 and not Looks.Active(), "window 2 did not open its tab")
M.Refresh(ui.ctx)
Check(ui.topActions.more and not ui.topActions.clearData:IsShown(), "extra actions not grouped")
do
    local open, entries = P.AnchoredContextMenu, {}
    P.AnchoredContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, title, click) entries[title] = click end })
    end
    Click(ui.topActions.more)
    P.AnchoredContextMenu = open
    Check(entries["Add window"] and entries["Remove window"] and entries["Clear combat data"], "More lost a window action")
end
Check(ui.topActions.resetWindow and P.HM.GetControlLabel(ui.topActions.resetWindow):GetText() == "Reset Window 2", "wrong reset caption")
Check(ui.topActions.copy and ui.topActions.copy.short:GetText() == "Copy...", "missing compact copy")
Check(ui.elementPanel.title:GetText() == "Window 2" and ui.elementPanel.find.hint:GetText() == "Find in Window 2", "parts heading")
do
    local model = ui.elementPanel.model
    for _, def in ipairs(model.LIST) do
        if def.home.switch then Check(def.sub == "Applies to all windows", "DM-4 shared switch " .. def.key) end
        if def.home.key == "icons" then Check(model.PresenceLabel(ui, def) == "Spec", "missing icon style") end
        if def.home.key == "shown" then Check(model.PresenceLabel(ui, def) == "Always", "missing effective visibility") end
        if def.home.key == "bars" then Check(model.PresenceLabel(ui, def) == "", "unwanted switch count") end
    end
end
Check(mod.rows.Format("w2RaidRows", 0) == "Fit window" and mod.rows.Format("font", "") == "Global font", "raw inherited values")
Check(mod.rows.Format("trackAlpha", 42) == "42%" and mod.rows.Format("barAlpha", 100) == "100%", "opacity units")
do
    local previous, run = P.Confirm
    P.Confirm = function(_, _, callback) run = callback end
    local width, other, height = P.Get(ID, "w2Width"), P.Get(ID, "w1Width"), P.Get(ID, "barHeight")
    Click(ui.topActions.resetWindow)
    P.Confirm = previous
    if Check(run, "no confirmation for reset") then
        run()
        Check(P.Get(ID, "w2Width") == P.catalog[ID].rules.w2Width.default and P.Get(ID, "w1Width") == other
            and P.Get(ID, "barHeight") == height, "reset changed another window or shared style")
        Check(M.Undo() and P.Get(ID, "w2Width") == width, "window reset undo")
        world.widgets:ClearTimers()
    end
end
Resize(540)
Resize(800)
do
    ui.body:Hide()
    M.scrollFrame:SetWidth(660)
    for _, resize in ipairs(ui.ctx.entry.resizeCallbacks) do resize(660, 720) end
    ui.body:Show()
    MenuWorld.FireScript(ui.body, "OnShow")
    Check(select(4, ui.topActions.clearData:GetPoint()) + headerX <= 660, "hidden resize left Clear outside the menu")
    assert(P.SetMany(ID, { windowCount = 5 }))
    M.Refresh(ui.ctx)
    Resize(800)
    local selector = ui.selector
    local function CheckTabs(event)
        local _, _, _, x, y = ui.addWindow:GetPoint()
        local limit = x - ui.addWindow:GetWidth() - (ui.layoutButton and ui.layoutButton:GetWidth() + 6 or 0)
        for _, button in ipairs(selector.buttons) do
            local _, _, _, left, top = button:GetPoint()
            Check(top ~= y or left + button:GetWidth() <= limit, event .. " moved a tab over the actions")
        end
    end
    MenuWorld.FireScript(selector, "OnShow")
    CheckTabs("show")
    selector._msuf2TabLayoutRefresh(selector)
    CheckTabs("zoom")
    local physical, scale, logical = env.GetPhysicalScreenSize, ui.body.GetEffectiveScale, env.UIParent.GetWidth
    env.GetPhysicalScreenSize = function() return 3840, 2160 end
    env.UIParent.GetWidth = function() return 1920 end
    ui.body.GetEffectiveScale = function() return 1.5 * env.UIParent:GetEffectiveScale() end
    Resize(704)
    ui.body:SetSize(ui.body:GetParent():GetWidth() - 24, 600)
    ui:Layout()
    Check(ui.columns.preview >= 200, "high zoom clipped the meter controls at " .. ui.columns.preview)
    env.GetPhysicalScreenSize, ui.body.GetEffectiveScale, env.UIParent.GetWidth = physical, scale, logical
    Resize(660)
    ui.body:SetSize(ui.body:GetParent():GetWidth() - 24, 600)
    ui:Layout()
    Check(ui.columns.stacked and ui.columns.preview >= 200, "narrow meter preview clips the controls")
    Resize(800)
    ui.body:SetSize(ui.body:GetParent():GetWidth() - 24, 600)
    ui:Layout()
    Check(not ui.columns.stacked, "wide meter stayed stacked")
    assert(P.SetMany(ID, { windowCount = 2 }))
    M.Refresh(ui.ctx)
end
Click(ui.selector.buttons[1])
Check(Looks.Active(), "the looks did not come back")
Check(mod.nav.Reveal("barTexture", { quiet = true }) and not Looks.Active(), "a search hit stayed on the looks")

-- 6. Show me: the chips pick the sample.
mod.adapter.SetScope("w1")
mw:RunTimers(200)
local preview = P.DamageMeterPreviewNav.preview
preview.paint()
local controls = ui.previewContentHeight - math.ceil(preview.height)
Check(preview.stage:GetPoint() == "CENTER" and preview.viewport:GetHeight() + controls == ui.columns.visible
    and preview.viewport:GetHeight() > preview.height, "DM-3 sample board leaves unused column space")
local fields = P.MeterPreviewProperties.Fields(preview, { metaId = "barHit" })
Check(fields[2] and fields[2].key == "barSpacing" and fields[2].label == "Space", "missing bar space field")
P.MeterPreviewEditor.Select(preview, preview.targets.rows[1].barHit)
Check(preview.properties.resetSize and preview.properties.resetSize:IsShown(), "missing Reset size")
local snapBefore = P.PreviewSnap.Enabled()
Click(preview.showMe.snap, "Snap")
Check(preview.snapper and preview.kit.opts.snap and P.PreviewSnap.Enabled() ~= snapBefore, "meter drag snap switch")
Click(preview.showMe.snap)
local chips = preview.showMeChips
Check(#chips == 1 + #P.DamageMeterPreviewMeta.SAMPLES, "Show me has not every sample")
for index = #chips, 1, -1 do
    Click(chips[index])
    Check(preview.sample == chips[index].sample, "a Show me chip did not pick its sample")
end
Check(preview.sample == nil, "Normal did not clear the sample")
-- Exercise real popup events through the window editor, including two choices in one open list.
if P.supportsDropdownPreview then
    local config = P.S.Config(ID)
    local function Open(key)
        assert(mod.nav.Reveal(key, { quiet = true }), key)
        mw:RunTimers(200)
        for _, field in ipairs(world.widgets.frames) do
            local row = field._msufSuiteEditorRow
            if row and row.id == key and field:IsVisible() and field._msuf2DropdownField then
                assert(field._msuf2DropdownPaint, key)
                field:Click("LeftButton")
                local entries = {}
                for _, item in ipairs(world.widgets.frames) do
                    if item._msuf2Owner == field and item:IsVisible() then
                        entries[item._msuf2Value] = item
                    end
                end
                return entries, field
            end
        end
        error(key)
    end
    local win = preview.win
    local function Hover(items, value)
        local entry = assert(items[value], "missing choice " .. tostring(value))
        MenuWorld.FireScript(entry, "OnEnter")
        mw:RunTimers(100)
        MenuWorld.FireScript(entry, "OnLeave")
    end
    local original = win.rows[1].nameText:GetFont()
    local items, field = Open("font")
    local saved = config.font
    for _, value in ipairs({ "Fonts\\ARIALN.TTF", "Fonts\\2002B.TTF" }) do
        Hover(items, value)
        assert(win.rows[1].nameText:GetFont() == value and win.title:GetFont() == value, "font trial " .. value)
        assert(field:GetValue() == saved and config.font == saved)
    end
    P.W.CloseDropdown()
    assert(win.rows[1].nameText:GetFont() == original and not win.menuStyle)
    items = Open("namesFont")
    local title = win.title:GetFont()
    Hover(items, "Fonts\\ARIALN.TTF")
    assert(win.rows[1].nameText:GetFont() == "Fonts\\ARIALN.TTF", "name font did not override the meter")
    assert(win.title:GetFont() == title and not config.namesFontCustom)
    P.W.CloseDropdown()
    items = Open("iconStyle")
    local selected = preview.viewport._selectedHandle
    Hover(items, 1)
    assert(not win.rows[1].icon:IsShown() and not preview.targets.rows[1].icon:IsShown())
    Hover(items, 3)
    assert(win.rows[1].icon:IsShown() and win.rows[1].iconKey == win.rows[1].class)
    P.W.CloseDropdown()
    assert(preview.viewport._selectedHandle == selected and type(win.rows[1].iconKey) == "number")
    -- Clearing the selected part also hides its editor. Hover while the dropdown still has a visible owner.
    items, field = Open("headerButtonStyle")
    assert(field:IsVisible() and items[2]:IsVisible())
    Hover(items, 2)
    assert(win.buttons.settings:IsShown() and win.buttons.settings.darkGlyph)
    assert(win.menuKey == "headerButtonStyle" and config.headerButtonStyle == 1)
    P.W.CloseDropdown()
    assert(not win.menuStyle and not win.buttons.settings.darkGlyph)
    P.MeterPreviewLayers.Reveal(preview, nil)
    P.MeterPreviewEditor.Select(preview, nil)
    assert(not win.buttons.settings.darkGlyph and win.buttons.settings:IsShown() == (not config.headerMouseover))
    items = Open("w1Type")
    local stored = config.w1Type
    Hover(items, 1)
    assert(win.meterType == 0)
    Hover(items, 2)
    assert(win.meterType == 1 and config.w1Type == stored)
    MenuWorld.FireScript(items[2], "OnClick")
    mw:RunTimers(200)
    assert(config.w1Type == 2 and win.meterType == 1 and not win.menuStyle)
    assert(M.Undo())
    mw:RunTimers(200)
    assert(P.Get(ID, "w1Type") == stored and win.meterType == stored - 1)
end

-- A narrow editor: the chips wrap inside the column and the sample's height counts every line.
ui.body:SetSize(800, 700)
ui:Layout()
preview.paint()
local row, width = preview.showMe, preview.availableWidth
local lines = 0
for _, chip in ipairs(chips) do
    local _, _, _, x, y = chip:GetPoint(1)
    Check(x + chip:GetWidth() <= width, ("a Show me chip ends at %d, the column is %d wide"):format(x + chip:GetWidth(), width))
    lines = math.max(lines, 1 + math.floor(-y / 28 + 0.5))
end
Check(row:GetHeight() >= lines * 24 and ui.previewContentHeight >= row:GetHeight(), "Show me's lines are not counted")
ui.body:SetSize(1500, 700)
ui:Layout()

-- 7. Combat refuses the looks and the counts.
Click(ui.selector.buttons[1])
combat = true
local count, look = P.Get(ID, "windowCount"), P.Get(ID, "look")
Click(tiles[1])
Click(page.cards[2])
Click(board.slots[1].hit)
Check(P.Get(ID, "windowCount") == count and P.Get(ID, "look") == look and Looks.Active(), "a click in combat wrote")
combat = false

-- 8. Maximize builds a second copy of the page and Restore shows the first again: the looks, the windows beside them
-- and the meter preview follow the copy on screen, so a window tab picked there leaves its looks.
do
    local windowState = M.frame._msuf2WindowState
    local function Reopen(to)
        M.frame._msuf2WindowState = to
        assert(M.SelectPage("home") and M.SelectPage(mod.page), "could not reopen the page " .. to)
        mw:RunTimers(200)
    end
    -- The client fires OnShow down the shown copy's frames; this world does not.
    local function FireShown(frame)
        MenuWorld.FireScript(frame, "OnShow")
        for _, child in ipairs({ frame:GetChildren() }) do
            if child:IsShown() then FireShown(child) end
        end
    end
    local meter = P.DamageMeterPreviewNav.preview
    Reopen("maximized")
    local copy = mod.nav.ui
    if Check(copy ~= ui, "fixture: maximize did not build its own copy of the page") then
        FireShown(copy.body)
        Click(copy.selector.buttons[1])
        Check(Looks.Page() ~= page and Looks.Active(), "the maximized copy does not show looks of its own")
        Reopen("normal")
        FireShown(ui.body)
        Check(mod.nav.ui == ui and Looks.Page() == page and P.DamageMeterPreviewNav.preview == meter,
            "after Restore the looks or the preview drive the hidden maximized copy")
        Click(ui.selector.buttons[2])
        Check(P.EditorRegistry.Scope(mod) == "w1" and not page.active and not board:IsShown() and ui.inspector:IsShown(),
            "after Restore Window 1 left the looks open over its settings")
    end
    M.frame._msuf2WindowState = windowState
end

do
    assert(P.SetMany(ID, { windowCount = 2 }))
    M.Refresh(ui.ctx)
    local open, entries, opened, actions = P.AnchoredContextMenu, nil, nil, {}
    P.AnchoredContextMenu = function(anchor, build)
        opened = opened + 1
        Check(anchor == ui.topActions.more and anchor:IsVisible(), "search opened a hidden window action")
        build(nil, { CreateButton = function(_, title, click)
            actions[title] = click
            entries[title] = true
            return { SetEnabled = function(_, enabled) entries[title] = enabled end }
        end })
    end
    local function Search(key, title, enabled)
        Click(ui.selector.buttons[1])
        entries, opened = {}, 0
        local count = P.Get(ID, "windowCount")
        local link = P.Meta(mod.page, ID, "action." .. key, "action", mod.page .. "_damageMeter_module")
        M.SearchBridge.OpenSearchTarget(mod.page, title, nil, nil, nil, link)
        mw:RunTimers(200)
        Check(opened == 1 and entries[title] == enabled and P.Get(ID, "windowCount") == count,
            "search did not reveal " .. title .. " once in More with the right availability")
    end
    Search("add_window", "Add window", true)
    local confirm, prepare, accept = P.Confirm, P.S.DamageMeterPrepareCloseWindow
    P.Confirm = function(_, _, callback) accept = callback end
    P.S.DamageMeterPrepareCloseWindow = function(index)
        assert(index == 2)
        return function() return P.S.SetMany(ID, { windowCount = 1, w2Width = 250 }) end
    end
    assert(P.SetMany(ID, { w1Width = 411, w2Width = 377 }))
    Search("remove_window", "Remove window", true)
    actions["Remove window"]()
    assert(accept and P.Get(ID, "windowCount") == 2)
    accept()
    assert(P.Get(ID, "windowCount") == 1)
    Check(M.Undo() and P.Get(ID, "windowCount") == 2 and P.Get(ID, "w2Width") == 377
        and P.Get(ID, "w1Width") == 411, "Undo skipped removal and reversed the previous width edit")
    world.widgets:ClearTimers()
    P.S.DamageMeterPrepareCloseWindow = prepare
    local dialog, meter, prompts, resets = P.S.Confirm, env.C_DamageMeter, 0, 0
    P.S.Confirm = function() prompts = prompts + 1 end
    env.C_DamageMeter = { ResetAllCombatSessions = function() resets = resets + 1 end }
    accept = nil
    Search("reset_data", "Clear combat data", true)
    actions["Clear combat data"]()
    assert(accept and resets == 0 and P.Get(ID, "confirmReset"))
    accept()
    Check(prompts == 0 and resets == 1, "clearing combat data asked again after confirmation")
    P.Confirm, P.S.Confirm, env.C_DamageMeter = confirm, dialog, meter
    assert(P.Set(ID, "windowCount", 1))
    Search("remove_window", "Remove window", false)
    assert(P.Set(ID, "windowCount", Suite.DamageMeterMaxWindows))
    Search("add_window", "Add window", false)
    P.AnchoredContextMenu = open
end
-- 9. STYLE > Shapes: a global edit and the parts of MSUF's frames it moves are one undo step. The core's Set
-- (MSUF_FrameShapes.lua) writes in its own RunWithHistory, which nests in the Suite's unscoped step; a write that
-- moves no part keeps the Suite's scoped step.
do
    local calls = 0
    -- An open menu holds a history session (scoped steps diff only their addon there).
    M.StartHistorySession("menu")
    M.RunWithHistory("Shape probe", "test:shape-probe", function()
        env.MSUF_DB.bars.suiteShapeProbe = { unitFrames = "square", castbars = "square", power = "slanted" }
        return true
    end)
    local frames = {
        Parts = function() return { "unitFrames", "castbars", "power" } end,
        Get = function(part) return env.MSUF_DB.bars.suiteShapeProbe[part], 2, nil end,
        Set = function(part, family)
            calls = calls + 1
            return M.RunWithHistory("Frame shapes", "hostapi:frame-shapes", function()
                env.MSUF_DB.bars.suiteShapeProbe[part] = family
                return true
            end) == true
        end,
    }
    local bridge = Suite.HostBridge.FrameShapes
    Suite.HostBridge.FrameShapes = function() return frames end
    -- The login pass (S.ApplyAll) takes the Shapes values in the game; this world never starts the Suite.
    P.S.ApplyAll()
    local steps = #M.historyUndo
    assert(P.Set("shapes", "family", 2))
    local probe = env.MSUF_DB.bars.suiteShapeProbe
    Check(calls == 2 and probe.unitFrames == "rounded" and probe.castbars == "rounded" and probe.power == "slanted",
        "a global shape edit did not move the square MSUF parts only: " .. calls)
    Check(#M.historyUndo == steps + 1, "a global shape edit and MSUF's parts took more than one undo step")
    Check(M.Undo() and P.Get("shapes", "family") == 1 and env.MSUF_DB.bars.suiteShapeProbe.unitFrames == "square"
        and env.MSUF_DB.bars.suiteShapeProbe.castbars == "square", "one Undo did not bring back the Suite's and MSUF's shapes")
    -- A windows choice moves none of MSUF's parts: its step keeps the Suite's own scope (the cheaper diff).
    steps = #M.historyUndo
    assert(P.Set("shapes", "windowsShape", 3))
    Check(calls == 2 and #M.historyUndo == steps + 1, "a windows choice moved MSUF's parts or took more than one step")
    Check(M.Undo() and P.Get("shapes", "windowsShape") == 1, "one Undo did not bring the windows choice back")
    world.widgets:ClearTimers()
    Suite.HostBridge.FrameShapes = bridge
    assert(M.Undo() and env.MSUF_DB.bars.suiteShapeProbe == nil)
    world.widgets:ClearTimers()
end
if #failures > 0 then
    for index = 1, math.min(#failures, 40) do print("FAIL " .. failures[index]) end
    error(("%d failures"):format(#failures))
end
print(("ok damage meter looks (%s): %d look cards, %d count tiles, %d Show me chips"):format(flavor, cards, #tiles, #chips))
