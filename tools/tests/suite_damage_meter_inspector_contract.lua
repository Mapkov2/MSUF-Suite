-- Real-host contract of the damage meter inspector (pattern v2, Menu/EditorShell.lua):
--   every mapped setting is revealable on every window it applies to (Mainline and Forever), and a
--   window setting switches the top bar to its window first; every old section id of the page
--   (registry legacy) lands on its part and group; the adapter: a timer part turns Show combat
--   time on with it (gate), a part held off by another setting says so (Blocker, ReasonText), Outline chips on
--   the outlined parts; the page's own rows (gradient pad, border edges) have four buttons and keep
--   one edge on; the top bar lists only the configured windows; Copy Window 1 to… hands over only a
--   window's own non-position settings, in one undo step, from the top bar's popup.
-- usage: lua suite_damage_meter_inspector_contract.lua <root> <flavor> <host>
--       sidebar search gets one row per setting and part from the registry.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local ID = "damageMeter"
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
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function(self, value) self.propagate = value end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
        return loaded, loaded
    end,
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
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config(ID).enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
assert(P.SetMany(ID, { windowCount = 5 }))

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local mod = assert(P.EditorRegistry.Modules()[ID], "damageMeter is not registered on the editor shell")
local Registry, Rows, Nav = mod.registry, mod.rows, mod.nav
assert(mod.adapter.AppliesText(Registry.Part("headerTimer"), "all") == P.Tr("Applies to all windows"),
    "combat timer does not explain its scope")
assert(not mod.adapter.AppliesText(Registry.Part("meter"), "w1"), "local settings labelled as shared")
assert(M.SelectPage(mod.page), "the damage meter page did not open")
mw:RunTimers(1000)
local ui = assert(Nav.ui, "the page did not attach the editor")
ui.body:SetSize(1500, 700)
ui:Layout()

-- 1. Every mapped setting on every window it applies to.
local count, windows = 0, 0
for _, scope in ipairs(Registry.Scopes()) do
    for _, part in ipairs(Registry.PartsFor(scope)) do
        for _, group in ipairs(Registry.GroupsFor(part, scope)) do
            for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
                local record = Registry.Setting(key)
                if (Registry.RowId(record, key, Rows.SuiteFont()) or Registry.PreviewEdited(record))
                    and not Registry.Dropped(key) then
                    count = count + 1
                    local ok = Nav.Reveal(key, { kind = scope, quiet = true })
                    local kind, partKey, tab = Nav.Current()
                    Check(ok and kind == scope and partKey == part.key and tab == "all",
                        ("Reveal %s on %s landed on %s %s %s"):format(key, scope, tostring(kind), tostring(partKey), tostring(tab)))
                    local index = tonumber(key:match("^w(%d+)%u"))
                    if index then
                        windows = windows + 1
                        Check(P.DamageMeterWindow.Selected() == index, key .. ": the top bar did not switch to window " .. index)
                    end
                end
            end
        end
    end
end
Check(count > 300 and windows > 100, ("only %d settings (%d window settings) were revealed"):format(count, windows))

-- 2. Old section ids and favourites.
local legacy = 0
for id, home in pairs(mod.spec.legacy()) do
    local partKey, groupId = home:match("^(%S+) (%S+)$")
    local part = Registry.Part(partKey)
    if part then
        legacy = legacy + 1
        Check(Nav.RevealSection(mod.prefix .. id), "old section id did not land: " .. id)
        local _, current = Nav.Current()
        Check(current == partKey, ("old section id %s landed on %s, not %s"):format(id, tostring(current), partKey))
        Check(part.groupById[groupId] ~= nil, "old section id names an unknown group: " .. id)
    else
        Check(false, "old section id names an unknown part: " .. id)
    end
end
Check(legacy > 50, "too few old section ids: " .. legacy)
-- A window tab lists the window's own Visibility; its pinned row names the meter and fight it holds there.
Check(Registry.PartOf("w2LoadVisibility") == Registry.Part("windowShown") and Registry.PartOf("w2Type") == Registry.Part("meter"),
    "a window's visibility is not a part of its own")
Check(Registry.Label("meter", "w2") == "Meter and fight" and Registry.Label("meter", "all") == "Whole meter",
    "the pinned row does not follow the tab")

-- 3. Gate: a timer part turns Show combat time on with it; Blocker names what keeps a part off.
assert(P.SetMany(ID, { combatTime = false, headerTimer = false, timer = false }))
Rows.SetPresence(Registry.Part("headerTimer"), "all", true)
Check(P.Get(ID, "headerTimer") == true and P.Get(ID, "combatTime") == true, "the header timer did not turn combat time on")
assert(P.SetMany(ID, { w2HideHeaderTimer = true }))
assert(P.DamageMeterWindow.Select(2))
Check(mod.adapter.AppliesText(Registry.Part("headerTimer"), "all") == P.Tr("All windows · Hidden in window %d"):format(2),
    "the shared clock inspector did not explain the missing preview in window 2")
assert(P.DamageMeterWindow.Select(1))
assert(P.SetMany(ID, { w2HideHeaderTimer = false }))
Rows.SetPresence(Registry.Part("floatingTimer"), "all", true)
Check(P.Get(ID, "timer") == true, "the floating timer did not turn on")
assert(P.SetMany(ID, { headerVisible = false }))
local blocker = mod.adapter.Blocker(ui, Registry.Part("title"))
local held = blocker and mod.adapter.ReasonText(blocker)
Check(type(held) == "string" and held:find(P.catalog[ID].rules.headerVisible.label, 1, true) ~= nil,
    "the title is not held by the header: " .. tostring(held))
-- The list shows homes (DamageMeterHomesData): the title's home, whose switch is the header's, lists as off.
local listModel, titleHome = ui.elementPanel.model, P.EditorHomes.Of(mod).HomeOf("title")
local titleRow
for _, def in ipairs(listModel.LIST) do if def.home == titleHome then titleRow = def end end
Check(titleRow and listModel.On(ui, titleRow) == false, "a held part lists as on")
assert(P.SetMany(ID, { headerVisible = true, iconStyle = 1 }))
Check(mod.adapter.Blocker(ui, Registry.Part("iconBorder")) == "iconStyle", "the icon border is not held by the icon style")
Check(mod.adapter.Blocker(ui, Registry.Part("title")) == nil, "the title is held although the header shows")
assert(P.SetMany(ID, { iconStyle = 2 }))
for part, key in pairs({ windowBorder = "borderSize", rowBorder = "rowBorderSize", iconBorder = "iconBorderSize",
    floatingTimer = "timerBorderSize" }) do
    Check(mod.adapter.Outline(Registry.Part(part)) == key, "no Outline chip on " .. part)
end

-- 4. The page's own rows: four buttons each; one edge always stays on.
local function RowOf(key)
    Nav.Reveal(key, { kind = "w1", quiet = true })
    local current = mod.allSettings.Current(ui)
    return current and current.rowByKey[key]
end
for _, key in ipairs({ "gradientDirLeft", "borderTop", "rowBorderLeft", "look", "iconSkin" }) do
    local row = RowOf(key)
    Check(row and row.frame:IsVisible(), "no row for " .. key)
    if row and key ~= "look" and key ~= "iconSkin" then
        Check(#row.widgets == 4, key .. ": the row has " .. #row.widgets .. " controls, not 4")
    end
end
assert(P.SetMany(ID, { rowBorderMode = 2, rowBorderTop = true, rowBorderBottom = false, rowBorderLeft = false,
    rowBorderRight = false }))
local edges = RowOf("rowBorderTop")
if Check(edges and edges.widgets[1], "no edge switches") then
    local top, bottom
    for _, widget in ipairs(edges.widgets) do
        local label = P.HM.GetControlLabel(widget)
        local text = label and label:GetText()
        if text == "Top" then top = widget elseif text == "Bottom" then bottom = widget end
    end
    if Check(top and bottom, "the edge switches are not named Top / Bottom") then
        Click(top)
        Check(P.Get(ID, "rowBorderTop") == true, "the last edge turned off")
        Click(bottom)
        Check(P.Get(ID, "rowBorderBottom") == true, "a second edge did not turn on")
    end
end

-- Reducing the visible count is reversible, unlike Remove window.
do
    local count = Registry.Setting("windowCount")
    assert(not count.noControl and count.keep and count.hint, "window count needs a non-destructive control and an explanation")
    local width = P.Get(ID, "w2Width")
    assert(P.Set(ID, "w2Width", 347))
    assert(P.Set(ID, "windowCount", 1))
    mw:RunTimers(500)
    local active, why, key = P.Gates[ID](P.catalog[ID].rules.w2Width, "w2Width")
    assert(not active and why and key == "windowCount", "missing route back to a hidden window")
    assert(P.Set(ID, "windowCount", 2) and P.Get(ID, "w2Width") == 347)
    assert(P.Set(ID, "w2Width", width))
end
-- 5. The top bar lists All windows and the configured windows only.
assert(P.SetMany(ID, { windowCount = 2 }))
mw:RunTimers(500)
local selector = ui.selector
if Check(selector and selector.buttons and #selector.buttons == 6, "the top bar has no All windows tab and five window tabs") then
    for index, button in ipairs(selector.buttons) do
        Check(button:IsShown() == (index <= 3), "tab " .. index .. " shows " .. tostring(button:IsShown()))
    end
end
Check(ui.preview and ui.preview.frame, "the page has no preview column")

local Windows, config = P.MeterWindows, P.S.Config(ID)
local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end
assert(P.SetMany(ID, { windowCount = 5 }))
mw:RunTimers(500)
mod.adapter.SetScope("w1")
-- 6. Copy Window 1 to… (kept from the accordion-era basics view contract): only the window's own non-position settings, in one undo step.
do
    local source, target = 1, 2
    local rules = P.catalog[ID].rules
    local excluded = {}
    for _, suffix in ipairs(Windows.EXCLUDED) do excluded[suffix] = true end
    local copied = {}
    for _, category in ipairs(Windows.CATEGORIES) do
        for _, suffix in ipairs(category.suffixes) do
            assert(not excluded[suffix], suffix .. " is copied and excluded")
            copied[suffix] = true
        end
    end
    -- No window setting is left undecided: a new key must be copied or excluded on purpose.
    for key, rule in pairs(rules) do
        local suffix = rule.window == 1 and key:match("^w1(.+)$")
        if suffix then assert(copied[suffix] or excluded[suffix], "w1" .. suffix .. " is neither copied nor excluded") end
    end
    -- Give window 1 distinct values in every category and window 2 its own position and anchor.
    local mark = { w1Type = 6, w1Session = 2, w1Width = 420, w1Height = 240, w1Scale = 125, w1Layer = 12,
        w1Locked = true, w1ClickThrough = 2, w1LoadVisibility = 3, w1HideRaid = true, w1RequireTarget = true,
        w1X = 777, w1Y = 333, w1AnchorGap = 44, w1AnchorSide = 3 }
    local own = { w2X = -555, w2Y = 111, w2AnchorGap = 17, w2AnchorWindow = 2, w2AnchorSide = 2, w2Type = 1, w2Width = 200,
        bgAlpha = 55, barHeight = 21 }
    for key, value in pairs(mark) do config[key] = value end
    for key, value in pairs(own) do config[key] = value end
    local writes, setMany = 0, P.SetMany
    P.SetMany = function(...) writes = writes + 1 return setMany(...) end
    local all = {}
    for _, category in ipairs(Windows.CATEGORIES) do all[category.key] = true end
    local values, available = Windows.CopyValues(source, target, all)
    for _, category in ipairs(Windows.CATEGORIES) do assert(available[category.key], category.key .. " has nothing to copy") end
    for key in pairs(values) do
        assert(key:match("^w2%u"), "the copy writes outside window 2: " .. key)
        local suffix = key:match("^w2(.+)$")
        assert(not excluded[suffix], "the copy writes a position or anchor key: " .. key)
    end
    assert(Windows.Copy(source, target, all), "the copy did nothing")
    P.SetMany = setMany
    assert(writes == 1, "the copy is not one undo step: " .. writes)
    assert(config.w2Type == 6 and config.w2Session == 2 and config.w2Width == 420 and config.w2Height == 240
        and config.w2Scale == 125 and config.w2Layer == 12 and config.w2Locked == true and config.w2ClickThrough == 2
        and config.w2LoadVisibility == 3 and config.w2HideRaid == true and config.w2RequireTarget == true,
        "the copy missed a window setting")
    assert(config.w2X == -555 and config.w2Y == 111 and config.w2AnchorGap == 17 and config.w2AnchorWindow == 2
        and config.w2AnchorSide == 2, "the copy moved a window or changed its anchor")
    assert(config.bgAlpha == 55 and config.barHeight == 21, "the copy changed the styling every window shares")
    assert(config.w1X == 777 and config.w1Width == 420, "the copy changed its source")
    -- Categories are separate: a copy of Size alone leaves the meter and the visibility alone.
    for key, value in pairs({ w3Type = 2, w3Width = 150, w3LoadVisibility = 1 }) do config[key] = value end
    assert(Windows.Copy(1, 3, { size = true }), "the size copy did nothing")
    assert(config.w3Width == 420 and config.w3Type == 2 and config.w3LoadVisibility == 1, "a category leaked into another")
    assert(not Windows.Copy(1, 1, all), "a window copied to itself")
    -- Nothing differs once everything is copied: nothing is written.
    assert(Windows.Copy(1, 3, all), "the full copy did nothing")
    writes = 0
    P.SetMany = function(...) writes = writes + 1 return setMany(...) end
    assert(not Windows.Copy(1, 3, all) and writes == 0, "a copy of identical windows wrote again")
    P.SetMany = setMany
    -- The button is there for more than one window, names the shown window tab, and opens the shared popup.
    local popup = assert(Windows.popup, "the copy button built no popup")
    local function Caption(index) return P.Tr("Copy %s to…"):format(P.Tr("Window %d"):format(index)) end
    mw:RunTimers(500)
    local copyButton
    Walk(ui.head, function(frame)
        local label = frame.GetObjectType and frame:GetObjectType() == "Button" and P.HM.GetControlLabel(frame)
        if label and label:GetText() == Caption(1) then copyButton = frame end
    end)
    assert(copyButton and copyButton:IsShown(), "the Copy Window 1 to… button is missing")
    local function Shown() return P.HM.GetControlLabel(copyButton):GetText() end
    copyButton:GetScript("OnClick")(copyButton)
    assert(popup.GetPopup() and popup.GetPopup():IsShown(), "the copy popup did not open")
    -- Choosing another window closes a popup that is aimed at the old one.
    local kinds = ui.selector.buttons
    kinds[3]:GetScript("OnClick")(kinds[3])
    assert(not popup.GetPopup():IsShown(), "the copy popup stayed open for another window")
    mw:RunTimers(500)
    assert(Shown() == Caption(2), "the copy button does not name the Window 2 tab: " .. tostring(Shown()))
    kinds[1]:GetScript("OnClick")(kinds[1])
    mw:RunTimers(500)
    assert(not copyButton:IsShown(), "All windows shows a Copy to… that has no window to copy from (E32)")
    kinds[2]:GetScript("OnClick")(kinds[2])
    mw:RunTimers(500)
    assert(copyButton:IsShown() and Shown() == Caption(1), "the copy button did not come back on the Window 1 tab")
    copyButton:GetScript("OnClick")(copyButton)
    assert(popup.GetPopup():IsShown(), "the copy popup did not reopen")
    popup.Hide()
    assert(not popup.GetPopup():IsShown(), "the copy popup did not close")
    -- The window count drops while the popup is open: it closes, and no copy reaches or leaves a window above the count.
    copyButton:GetScript("OnClick")(copyButton)
    assert(popup.GetPopup():IsShown(), "the copy popup did not reopen")
    local said, show = {}, P.M.ShowStatusFeedback
    P.M.ShowStatusFeedback = function(text) said[#said + 1] = text end
    assert(P.SetMany(ID, { windowCount = 2 }) ~= false)
    mw:RunTimers(1000)
    assert(not popup.GetPopup():IsShown(), "the copy popup stayed open after the window count changed")
    config.w1Width, config.w3Width = 420, 150
    writes = 0
    P.SetMany = function(...) writes = writes + 1 return setMany(...) end
    assert(not Windows.Copy(1, 3, all) and not Windows.Copy(3, 1, all), "a copy reached or left a window above the count")
    P.SetMany = setMany
    assert(writes == 0 and config.w3Width == 150 and config.w1Width == 420, "a refused copy wrote settings")
    assert(#said == 2 and said[1] == P.Tr("Nothing was copied.") and said[2] == said[1], "a refused copy gave no feedback")
    P.M.ShowStatusFeedback = show
    assert(P.SetMany(ID, { windowCount = 3 }) ~= false)
    mw:RunTimers(1000)
end


if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures"):format(#failures))
end
print(("ok damage meter inspector (%s): %d settings, %d window settings, %d old section ids"):format(flavor, count, windows,
    legacy))
