local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, NS, S = F.optionsNS, F.Suite, F.S
local ctx = { key = "suite_hud", width = 1150, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
F.SetCurrent(ctx)
local private = { NS = NS, Suite = S }
local inventory, timerCount, combat, zoneReads = 0, 0, false, 0
local function Load(name)
    assert(loadfile(root .. "/MSUF_Suite_HUD/" .. name .. ".lua"))("MSUF_Suite_HUD", private)
end
NS.InCombat = function() return combat end
S.CreateFrame = CreateFrame
S.CreateTexture = function(parent) return parent:CreateTexture() end
S.CreateFontString = function(parent) return parent:CreateFontString() end
S.PrepareIconTexture = NS.PrepareIconTexture
S.Public, S.Number, S.PublicText = NS.Public, NS.Number, NS.PublicText
S.SetFont = function() end
S.BlizzardText = function(_, fallback) return fallback end
S.Text = function(s) return s end
UnitLevel = function() return 53 end
UnitRace = function() return "Human" end
UnitClass = function() return "Priest" end
UnitXP = function() return 90 end
UnitXPMax = function() return 100 end
GetXPExhaustion = function() return 126 end
GetZoneText = function() zoneReads = zoneReads + 1 return "Darnassus" end
GetGuildInfo = function() return "Test" end
GetProfessions = function() return 1, 2 end
GetProfessionInfo = function() return "Alchemy", nil, 300 end
SetPortraitTexture = function() end
GetInventoryItemTexture = function() inventory = inventory + 1 return 134400 end
UnitUsesAmmo = function() return true end
date, time = os.date, function() return 121 end
local function NewTimer(delay, cb)
    timerCount = timerCount + 1
    return { delay = delay, fire = cb, Cancel = function(self) self.cancelled = true end }
end
Load("AFKView")
Load("AFKLayouts")
Load("AFKVariants")
S.Install = function(id) assert(id == "afkScreen") end
Load("AFKScreen")
local A = NS.AFKView
local Page = P.HUDMenu
local originalSwitch = P.W.SwitchAt
P.W.SwitchAt = function(parent, label, x, y, width, side)
    local control = originalSwitch(parent, label, x, y, width, side)
    control.proxy = side ~= "HIDDEN"
    function control:SetHitRectInsets(...) self.insets = { ... } end
    return control
end
P.supportsDropdownPreview = true
P.M.Widgets.BindDropdownPreview = function(widget, paint) widget.trial = paint end
F.M.pages.suite_hud.build(ctx)
local ui = assert(Page.ui)
Page.Choose(ui, "afkScreen")
local ed = assert(ui.shells.afkScreen.afkEditor)
assert(ed.input.maxLetters == 44 and ed.input.maxBytes == 177, "AFK message lost its character or byte limit")
local testButton = ui.actionBars.afkScreen.topActions.testAFK
local point = testButton.points[1]
assert(point[1] == "RIGHT" and point[2] == ed.enabled and point[3] == "LEFT")
assert(not ed.enabled.proxy and ed.enabled.insets[1] > point[4] + 4)
for _, toggle in ipairs(ed.fields) do
    assert(not toggle.proxy and toggle.insets[1] < -164 and toggle.insets[2] == -3)
end
local resolve = assert(P.HM.GetMissingSectionResolver(ctx.entry))
assert(resolve("suite_hud_afkScreen_afk_shown") == ed.list)
local resultPage, layoutHit = P.EditorTargets.HUDOverflowAction("suite_hud", { settingKey = "msufsuite.afkScreen.layout" })
assert(resultPage == "suite_hud" and not layoutHit.settingKey and not layoutHit.controlId
    and resolve(layoutHit.sectionId) == ed.list, "layout search must land on the preset tiles")
assert(not P.EditorTargets.HUDOverflowAction("suite_hud", { settingKey = "msufsuite.afkScreen.enabled" }),
    "the enable switch retains its own search target")
assert(resolve("suite_hud_afkScreen_module") == ed.contents)
local preview = ui.hudPreviews.afkScreen.preview
local function Refresh()
    for _, fn in ipairs(ctx.refreshers) do fn() end
end
local function Choose(i)
    ed.tiles[i].scripts.OnClick()
    Refresh()
    assert(P.Get("afkScreen", "layout") == i and ed.tiles[i].stripe:IsShown())
    assert(ed.options:IsShown() and ed.styleBox:IsShown() and ed.variant:IsShown() == (i > 1))
end
Refresh()
assert(#ed.tiles == 7 and #ed.fields == 12 and ed.options:IsShown())
for _, tile in ipairs(ed.tiles) do assert(not tile.presetReset:IsShown()) end
assert(P.Get("afkScreen", "layout") == 1)
ed.enabled.set(false)
assert(not ed.enabled.get())
local action = assert(Page.Actions("afkScreen")[1])
assert(action.key == "testAFK" and action[3]())
local function CheckRefresh(i)
    local host, original = preview.host, P.HUDPreview.Render.afkScreen
    local renders = 0
    P.HUDPreview.Render.afkScreen = function(...)
        renders = renders + 1
        return original(...)
    end
    local actor = ed.fields[1].get()
    local gear, zone = ed.fields[5].get(), ed.fields[6].get()
    assert((not not host._events.PLAYER_EQUIPMENT_CHANGED) == (actor or gear))
    assert((not not host._events.UNIT_MODEL_CHANGED) == actor)
    assert((not not host._events.ZONE_CHANGED_NEW_AREA) == zone)
    local model = i == 1 and preview.afk.model or i == 7 and preview.afkView.face or preview.afkView.model
    local height = actor and model:GetHeight()
    inventory, zoneReads = 0, 0
    for _ = 1, 100 do Refresh() end
    ed.dim.set(60)
    ed.scale.set(75)
    local key = NS.AFKLayouts[i][1] .. "Accent"
    assert(S.Set("afkScreen", key, "ff0000"))
    Refresh()
    local label = i == 1 and preview.afk.subtitle or preview.afkView.labels[1]
    assert(label.textColor[1] == 1 and label.textColor[2] == 0 and label.textColor[3] == 0)
    if i == 1 then assert(preview.afk.rules[1].color[4] == .72) end
    if i == 6 then
        local boxes = preview.afkView.boxes
        assert(boxes[1].color[4] == .24 and boxes[2].color[2] == 0)
        assert(boxes[3].color[2] == 0 and boxes[3].color[4] == .85)
    end
    assert(S.Set("afkScreen", key, NS.AFKLayouts[i][4]))
    Refresh()
    assert(math.abs(preview.fills[1].color[4] - .74) < .001)
    if actor then assert(math.abs(model:GetHeight() - .75 * height) < .01) end
    preview.view.Set(.8)
    assert(preview.scale == .8 and renders == 0 and inventory == 0 and zoneReads == 0)
    preview.view.Set(nil)
    if actor or gear then
        for _ = 1, 10 do host.scripts.OnEvent(host, "PLAYER_EQUIPMENT_CHANGED") end
        preview.kit.flush()
        assert(renders == 1 and inventory == (gear and NS.AFKSlotCount() or 0))
    end
    if zone then
        zoneReads = 0
        host.scripts.OnEvent(host, "ZONE_CHANGED_NEW_AREA")
        preview.kit.flush()
        assert(zoneReads == 1)
    end
    P.HUDPreview.Render.afkScreen = original
end
for i = 1, 7 do
    Choose(i)
    CheckRefresh(i)
    assert(ed.camera.get() == true)
    ed.camera.set(i % 2 == 0)
    if i == 1 then
        assert(preview.afk.loaded and ed.fields[5].get())
        ed.fields[1].set(false)
        ed.fields[5].set(false)
        inventory = 0
        Refresh()
        assert(inventory == 0 and not preview.afk.loaded and not preview.afk.icons[1]:IsShown())
        assert(not preview.host._events.PLAYER_EQUIPMENT_CHANGED and not preview.host._events.UNIT_MODEL_CHANGED)
        ed.fields[1].set(true)
        ed.fields[5].set(true)
    else
        local v = assert(preview.afkView)
        assert(not v.handle and v.frame:IsShown() and not preview.afk.host:IsShown())
    end
    for _, widget in ipairs(ed.fields) do
        local before = widget.get()
        widget.set(not before)
        assert(widget.get() ~= before)
        widget.set(before)
    end
    ed.dim.set(10 + i)
    ed.scale.set(90 + i)
    if i > 1 then
        local key = NS.AFKLayouts[i][1]
        local x = key .. "X"
        local saved = P.Get("afkScreen", x)
        assert(S.Set("afkScreen", x, 567))
        Refresh()
        for _, variant in ipairs({ 2, 1 }) do
            ed.variant.trial(variant)
            assert(preview.afkSample.variant == variant and preview.afkSample.x == -1, "AFK variant hover did not recenter the sample")
            assert(ed.variant.get() == 1 and P.Get("afkScreen", x) == 567, "AFK hover wrote a setting")
        end
        ed.variant.trial(nil)
        assert(preview.afkSample.variant == 1 and preview.afkSample.x == 567, "AFK variant cancellation lost the saved position")
        assert(S.Set("afkScreen", x, saved))
        ed.variant.set(2)
    end
    ed.input.set("Test " .. i)
    assert(ed.fields[12].get())
    local prefix = NS.AFKLayouts[i][1]
    assert(S.Set("afkScreen", prefix .. "Accent", "123456"))
    Refresh()
    assert(ed.reset:IsShown())
    ed.reset.scripts.OnClick()
    assert(P.Get("afkScreen", prefix .. "Accent") == NS.AFKLayouts[i][4])
end
for i = 1, 7 do
    Choose(i)
    assert(ed.dim.get() == 10 + i and ed.scale.get() == 90 + i)
    assert(ed.camera.get() == (i % 2 == 0))
    assert(ed.input.get() == "Test " .. i and (i == 1 or ed.variant.get() == 2))
end
Choose(4)
local target
P.W.OpenContextColors = function(_, _, targets) target = assert(targets[1]) end
ed.dots.scripts.OnClick()
assert(target.sourceSettingKey == "msufsuite.afkScreen.clockAccent")
target.set(1, 0, 0)
assert(P.Get("afkScreen", "clockAccent"):lower() == "ff0000")
local drag = assert(preview.afkView.handleButton)
local x, y = 12, 14
GetCursorPosition = function() return x, y end
drag.scripts.OnDragStart()
x, y = 22, 24
drag.scripts.OnUpdate()
drag.scripts.OnDragStop()
assert(P.Get("afkScreen", "clockX") >= 0 and not drag.scripts.OnUpdate)
ed.center.scripts.OnClick()
assert(P.Get("afkScreen", "clockX") == -1)
local host = preview.host
combat = true
host.scripts.OnEvent(host, "PLAYER_REGEN_DISABLED")
assert(not preview.canvas:IsShown() and not preview.afkView.loaded)
assert(host._events.PLAYER_REGEN_ENABLED and not action[3]() and not action[2]())
for name in pairs(host._events) do assert(name == "PLAYER_REGEN_ENABLED") end
combat = false
host.scripts.OnEvent(host, "PLAYER_REGEN_ENABLED")
assert(preview.canvas:IsShown() and preview.afkView.loaded)
Choose(1)
assert(target.set(0, 1, 0) == false, "an old picker changed the wrong preset")
assert(preview.afkView.frame:IsShown() and preview.afk.host:IsShown())
ed.fields[12].set(false)
Refresh()
assert(not preview.afkView.frame:IsShown() and preview.afk.host:IsShown())
-- Reset a different tile without changing the open layout or master switch.
for i = 7, 1, -1 do
    local reset = ed.tiles[i].presetReset
    assert(reset:IsShown())
    local prefix = NS.AFKLayouts[i][1]
    local config = S.Config("afkScreen")
    local before = {}
    for key, value in pairs(config) do before[key] = value end
    combat = true
    reset.scripts.OnClick()
    combat = false
    assert(config[prefix .. "Dim"] == 10 + i)
    reset.scripts.OnClick()
    Refresh()
    assert(not reset:IsShown() and P.Get("afkScreen", "layout") == 1 and not ed.enabled.get())
    for key, rule in pairs(P.catalog.afkScreen.rules) do
        if key:sub(1, #prefix) == prefix then
            assert(P.Get("afkScreen", key) == rule.default, key)
        else
            assert(S.Config("afkScreen")[key] == before[key], key)
        end
    end
end
assert(ed.input.get() == "" and ed.camera.get() and ed.dim.get() == 68)
local closed
NS.TestAFKScreen = function(fn) closed = fn return true end
local menu = MSUF2
menu.frame, menu.minimizedBar = F.Widget("Frame"), F.Widget("Frame")
menu.frame:Show()
menu.minimizedBar:Hide()
menu.MinimizeSlashMenuWindow = function(frame, immediate)
    assert(immediate)
    frame:Hide()
    menu.minimizedBar:Show()
    return true
end
menu.RestoreMinimizedSlashMenu = function(frame, immediate)
    assert(immediate)
    menu.minimizedBar:Hide()
    frame:Show()
end
combat = true
assert(not action[2]() and not closed and menu.frame:IsShown(), "AFK test started in combat")
combat = false
NS.AFKView = nil
assert(not action[2]() and not closed and menu.frame:IsShown(), "missing HUD runtime parked the menu")
NS.AFKView = A
assert(action[2]() and not menu.frame:IsShown() and menu.minimizedBar:IsShown())
closed()
assert(menu.frame:IsShown() and not menu.minimizedBar:IsShown())
NS.TestAFKScreen = function() return false end
assert(not P.AFKEditor.Test() and menu.frame:IsShown())

C_Timer.NewTimer, C_Timer.NewTicker = NewTimer, NewTimer
local view = A.Create(F.Widget("Frame"))
-- Only a public true from the ammunition query adds a slot to the equipment rails.
do
    local ranged, ammo = C_PaperDollInfo.IsRangedSlotShown, UnitUsesAmmo
    C_PaperDollInfo.IsRangedSlotShown = function() return true end
    local calls = 0
    local function Slots(sample, expected)
        inventory, calls = 0, 0
        A.Paint(view, { layout = 5, armoryFields = 17 }, "Example", sample)
        assert(inventory == expected and view.count == expected, "wrong AFK equipment count: " .. inventory)
        assert(not view.icons[expected + 1] or not view.icons[expected + 1]:IsShown(), "AFK kept a stale ammunition icon")
        A.Hide(view)
    end
    for _, sample in ipairs({ false, true }) do
        UnitUsesAmmo = function(unit)
            assert(unit == "player")
            calls = calls + 1
            return true
        end
        Slots(sample, NS.Client.isForever and 20 or 18)
        assert(calls == (NS.Client.isForever and 1 or 0), "unexpected ammunition query count")
        F.actionPreview.secret = true
        Slots(sample, NS.Client.isForever and 19 or 18)
        F.actionPreview.secret = nil
        UnitUsesAmmo = nil
        Slots(sample, NS.Client.isForever and 19 or 18)
    end
    C_PaperDollInfo.IsRangedSlotShown, UnitUsesAmmo = ranged, ammo
end
local classic = { layout = 1, classicFields = 4095, classicMessage = "Test" }
A.Paint(view, classic, nil, false)
assert(view.clock and view.timer and not view.loaded and view.count == 0)
local classicTimer = view.handle
local allocations = timerCount
for _ = 1, 120 do classicTimer.fire() end
assert(timerCount == allocations and view.handle == classicTimer, "elapsed time allocated a timer per tick")
A.Hide(view)
assert(classicTimer.cancelled and not view.handle)
classicTimer.fire()
assert(timerCount == allocations and not view.handle, "hidden elapsed timer restarted")
for i = 2, 7 do
    local prefix = NS.AFKLayouts[i][1]
    local config = { layout = i }
    for j in ipairs(NS.AFKLayouts[i][6]) do
        config[prefix .. "Variant"] = j
        config[prefix .. "Fields"] = 4095
        inventory = 0
        A.Paint(view, config, "Example", false)
        assert(inventory == NS.AFKSlotCount() and view.count == inventory)
        local pending = assert(view.handle)
        assert(pending.delay == 1 and view.clock and view.timer)
        local started = view.since
        A.RefreshZone(view, string.rep("a", 21))
        local size = view.fonts[view.zoneIndex]
        A.RefreshZone(view, "Западные Чумные земли")
        assert(view.handle == pending and view.since == started and inventory == NS.AFKSlotCount())
        assert(view.fonts[view.zoneIndex] == size, "Cyrillic text was measured in bytes")
        if i == 6 then
            A.RefreshZone(view, string.rep("中", 21))
            assert(view.fonts[view.zoneIndex] < size, "the journal no longer reserves extra width for CJK")
        end
        config[prefix .. "Fields"] = 1024
        inventory = 0
        A.Paint(view, config, "Example", false)
        assert(pending.cancelled and view.handle.delay == 59 and inventory == 0 and not view.loaded)
        pending = view.handle
        config[prefix .. "Fields"] = 0
        A.Paint(view, config, "Example", false)
        assert(pending.cancelled and not view.handle and not view.loaded and not view.portrait)
        config[prefix .. "Fields"] = 4095
        A.Paint(view, config, "Example", true)
        assert(not view.handle)
        A.Hide(view)
    end
end
A.Paint(view, {layout = 4}, "Example", false)
local pending = assert(view.handle)
combat = true
A.Hide(view)
local before = timerCount
pending.fire()
A.Paint(view, {layout = 5}, "Example", false)
assert(pending.cancelled and not view.frame:IsShown() and not view.loaded and timerCount == before)
combat = false
-- A font change reaches every label, also those a shorter layout left unused in between.
do
    local drawn, writes = {}, 0
    S.SetFont = function(label) drawn[label], writes = S.FontRevision, writes + 1 end
    for _, sample in ipairs({ false, true }) do
        local reused = A.Create(F.Widget("Frame"))
        local function Lines(layout)
            A.Paint(reused, { layout = layout }, "Example", sample)
            return reused.lines
        end
        S.FontRevision = 1
        local long = Lines(2)
        A.Hide(reused)
        S.FontRevision = 2
        assert(Lines(7) < long, "the second layout must leave labels unused")
        assert(Lines(2) == long)
        for i = 1, long do
            assert(drawn[reused.labels[i]] == 2, "label " .. i .. " of a reused AFK layout kept the old font")
        end
        local painted = writes
        Lines(2)
        assert(writes == painted, "an unchanged AFK layout wrote its fonts again")
        A.Hide(reused)
    end
end
print("AFK layouts, menu, timers and combat shutdown passed")
