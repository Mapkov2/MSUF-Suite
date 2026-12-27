-- Real-host contract of the Buff Reminders page (Pages/BuffReminders): the homes engine places every setting of the
-- column in exactly one home and section on this client (red when a rule is removed or an unknown setting is
-- named); the page opens on the tab Reminders with the picker tiles and without the parts list, the tick of a tile is
-- the setting's switch, a click picks it; the other tabs list their homes; the editors host the page's own builders
-- (item fields with Choose, the sound picker, the potion map button, the own spells and items, the areas of a kind).
-- Args: root flavor host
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
methods.SetMaxBytes = methods.SetMaxBytes or function(self, value) self.maxBytes = value end
methods.SetMotionScriptsWhileDisabled = function(self, value) self.hoverDisabled = value end
for _, name in ipairs({ "SetDesaturated", "SetMaxLines", "SetDrawBling", "SetDrawEdge", "SetDrawSwipe", "SetCooldown", "Clear",
    "SetHideIfUnscrollable", "SetColorTexture" }) do
    methods[name] = methods[name] or function() end
end
do
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template, ...)
        local frame = create(kind, name, parent, template, ...)
        if type(template) == "string" and template:find("ScrollFrameTemplate") and not frame.ScrollBar then
            frame.ScrollBar = create("Slider", nil, frame)
        end
        return frame
    end
end
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetActiveSpecGroup = function() return 1 end,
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
Suite.Suite.Config("buffReminders").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local PAGE, ID = "suite_buffReminders", "buffReminders"
local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local Support = dofile(root .. "/tools/tests/suite_homes_support.lua")
local mod = P.EditorShell.Module(ID)
local spec = mod.spec

------------------------------------------------------------------ data
for _, message in ipairs(Support.Check(P, ID)) do Check(false, message) end
-- Red when a rule is removed or names an unknown setting.
local data = spec.homes()
local rule = data.rules.classBuff["Click to cast"]
data.rules.classBuff["Click to cast"] = nil
Support.Reset(P, ID)
local missing = Support.Check(P, ID)
data.rules.classBuff["Click to cast"] = rule
Check(#missing > 0 and table.concat(missing, "\n"):find("selfBuffKey", 1, true) ~= nil,
    "removing the Click to cast rule of the class buff left the check green")
data.rules.classBuff["Click to cast"] = rule .. " noSuchSetting"
Support.Reset(P, ID)
local unknown = Support.Check(P, ID)
data.rules.classBuff["Click to cast"] = rule
Check(table.concat(unknown, "\n"):find("noSuchSetting", 1, true) ~= nil, "an unknown setting in the rules left the check green")
Support.Reset(P, ID)
Check(#Support.Check(P, ID) == 0, "the check did not return to green")
Support.Reset(P, ID)

------------------------------------------------------------------ page
-- The picker row the page builds (the last one).
local picked
local build = mod.adapter.PickerRow
function mod.adapter.PickerRow(...)
    local height = build(...)
    picked = select(3, ...)
    return height
end
-- The fields with "Choose": every button the editor makes, by the field it serves.
local chosen = {}
local chooseButton = P.ReminderEditor.ChooseButton
function P.ReminderEditor.ChooseButton(ctx, input, kind, enabled, pick)
    local button = chooseButton(ctx, input, kind, enabled, pick)
    chosen[#chosen + 1] = { input = input, kind = kind, pick = pick, button = button }
    return button
end
-- Every spell the client knows has its own texture number (the world answers one icon for all), so a tile's icon names
-- the spell it was asked for.
local SPELL_ICON, ITEM_ICON = 500000, 900000
env.C_Spell = setmetatable({ GetSpellTexture = function(id)
    if flavor == "Forever" and id == 17538 then return 134400 end
    if flavor == "Forever" and id == 12178 then return nil end
    return SPELL_ICON + id
end }, { __index = env.C_Spell })
env.C_Item = setmetatable({ GetItemIconByID = function(id) return ITEM_ICON + id end }, { __index = env.C_Item })
local started = os.clock()
assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local Nav = mod.nav
local ui = assert(Nav.ui, "the page did not attach its navigation")
ui.body:SetSize(1500, 700)
ui:Layout()
-- The world has no clip sizes: give the settings column the room the client would.
local function SizeInspector()
    local inspector, width = ui.inspector, math.floor(ui.inspector:GetWidth())
    inspector:SetSize(width, 760)
    for _, frame in ipairs({ inspector.allHolder, inspector.allHolder.clip, inspector.clip }) do frame:SetSize(width - 2, 636) end
    inspector:Show()
    mod.inspector.Refresh(ui, true)
end
SizeInspector()
mw:RunTimers(1000)
print(("page open %s: %.3f s"):format(flavor, os.clock() - started))

------------------------------------------------------------------ tabs and tiles
local Adapter, Tiles = P.BuffRemindersAdapter, P.BuffRemindersTiles
local homes = mod.homes
local scope = P.EditorRegistry.Scope(mod) or "all"
Check(Adapter.page and Adapter.page.ui == ui, "the adapter does not know the page")
Check(mod.adapter.HomesTab(ui) == "reminders", "the page does not open on the tab Reminders")
Check(not ui.elementPanel:IsShown(), "the parts list shows on the tab Reminders")
local function CheckLayout(count)
    if not (M.EditorShell and M.EditorShell.PairPosition) then return end
    local button, open, rows, choose = ui.layoutButton, M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, _, callback) rows, choose = items, callback end
    button:GetScript("OnClick")(button)
    M.Widgets.OpenDropdown = open
    Check(#rows == count, "layout choices do not match the visible panels")
    if count == 2 then
        for _, order in ipairs({ "center", "right" }) do
            choose(order)
            if ui.orderMotion then M.Widgets.PlayLayoutMotion(ui.orderMotion, true) end
            local x = select(4, ui.previewColumn:GetPoint(1))
            Check((x == 0) == (order == "center"), "Reminders preview side")
            Check(select(4, ui.inspector:GetPoint(1)) ~= x, "Reminders panels overlap")
            if order == "center" then
                M.Widgets.OpenDropdown = function(_, _, _, callback) choose = callback end
                button:GetScript("OnClick")(button)
                M.Widgets.OpenDropdown = open
            end
        end
    end
end
CheckLayout(2)
Check(ui.inspectedKey == "classBuff", "the first tile is not picked: " .. tostring(ui.inspectedKey))
local columns = ui.columns
Check(columns and math.abs(ui.inspector:GetWidth() - (columns.list + (columns.gap or columns.previewX - columns.list) + columns.inspector)) < 1,
    ("the settings column does not take the list's room on the tab Reminders: %s of %s"):format(
        tostring(ui.inspector:GetWidth()), columns and tostring(columns.list + (columns.gap or columns.previewX - columns.list) + columns.inspector) or "no columns"))

-- The tiles of the picker row: every part of the home, once, with an icon.
local tiles = {}
for _, widget in ipairs(picked and picked.widgets or {}) do if widget.part then tiles[widget.part.key] = widget end end
local home = homes.HomeOf(mod.registry.Part("classBuff"))
local expected = 0
for _, part in ipairs(homes.PartsOn(home, scope)) do
    expected = expected + 1
    Check(tiles[part.key], "no tile for " .. part.key)
    local highlight = tiles[part.key] and tiles[part.key].localHighlight
    Check(highlight and highlight:GetParent() == tiles[part.key], "tile needs a clipped hover " .. part.key)
end
Check(expected > 10 and expected == (function() local n = 0 for _ in pairs(tiles) do n = n + 1 end return n end)(),
    "tile count " .. expected)
do
    local reads, presence = 0, mod.rows.Presence
    mod.rows.Presence = function(...)
        reads = reads + 1
        return presence(...)
    end
    picked.repaint()
    mod.rows.Presence = presence
    Check(reads == expected, "repainting read presence " .. reads .. " times for " .. expected .. " tiles")
end
Check(picked.caption and picked.caption:GetText() == "Choose which reminders to show.", "missing reminder caption")
Check(ui.inspector.reminderTitle and ui.inspector.reminderTitle:IsShown(), "no large reminder title")
Check(tiles.classBuff.tick.tick and tiles.classBuff.tick:GetWidth() == tiles.classBuff.tick:GetHeight(), "tile needs a square checkbox")
Check(tiles.classBuff and tiles.classBuff.tick, "a tile has no tick")
Check(tiles.ownReminders and not tiles.ownReminders.tick, "the own spells tile has a tick")
-- A pick or a search hit scrolls the picked tile into view; the inspector finds a tile by its part and its top anchor on
-- the row (EditorAllSettings.Tile), so each tile keeps both.
for tileKey, tile in pairs(tiles) do
    Check(mod.allSettings.Tile(ui, tile.part) == tile, "the inspector cannot find the tile of " .. tileKey)
end

do
    local tile = assert(tiles.classReminders)
    Check(tile.tick:GetHeight() == tile.tick:GetWidth() and tile.text:GetWidth() <= tile:GetWidth() - 70
        and tile:GetHeight() >= tile.text:GetStringHeight() + 8, "reminder captions need a clear switch lane and full height")
    Nav.SelectPart("readyCheckRaidBuffNames")
    Check(not ui.inspector.reason:IsShown(), "the selected reminder repeats its tick over the scrolling grid")
    Nav.SelectPart("classBuff")
end
-- The tick is the setting's switch; a click on the tile picks it.
local key = flavor == "Forever" and "foreverWellFed" or "autoFood"
local before = P.Get(ID, key)
Check(mod.rows.SetPresence(mod.registry.Part(key), scope, not before) ~= false and P.Get(ID, key) == not before,
    "the tile's switch does not write " .. key)
P.Set(ID, key, before)
if not tiles[key] then
    for _, message in ipairs(failures) do print("FAIL " .. flavor .. ": " .. message) end
    error("no tile for " .. key)
end
tiles[key]:GetScript("OnClick")(tiles[key])
Check(ui.inspectedKey == key, "a click on the tile did not pick it")
local function HasCrumb()
    for _, crumb in ipairs(ui.inspector.crumbs) do if crumb:IsShown() then return true end end
    for _, separator in ipairs(ui.inspector.separators) do if separator:IsShown() then return true end end
    return false
end
Check(ui.inspector.reminderTitle:IsShown() and not HasCrumb(), "tile selection drew a breadcrumb over the reminder title")
for _, entry in pairs(tiles) do
    if entry.part.key ~= key then
        Check(not entry.otherClass or Tiles.OtherClass(entry.part), "other class mismatch on " .. entry.part.key)
    end
end

-- A reminder that waits for the master switch of the class reminders shows its switch off and takes no click while that
-- switch is off (the runtime refuses it; Data.lua needs classReminders).
local master = P.Get(ID, "classReminders")
P.Set(ID, "classReminders", false)
P.Refresh()
mw:RunTimers(100)
local waiting = 0
for _, tile in pairs(tiles) do
    local keys = tile.tick and mod.rows.Presence(tile.part, scope)
    local rule = keys and keys[1] and mod.rows.Rule(keys[1])
    if rule and (tile.otherClass or P.RuleEnabled(ID, rule) ~= true) then
        local why = tile.tick.reason or ""
        Check(why:find(tile.otherClass and "another class" or "Class and specialization buffs", 1, true)
            and tile.tick.hoverDisabled and not tile.tick:IsEnabled(), "BR-3 missing lock reason for " .. tile.part.key)
    end
    if rule and not tile.otherClass and P.RuleEnabled(ID, rule) ~= true then
        waiting = waiting + 1
        Check(tile.tick.enabled == false and not tile.tick:IsEnabled(), tile.part.key .. ": its switch takes a click while its rule is closed")
    end
end
Check(waiting > 0, "no tile waits for the master switch of the class reminders")
P.Set(ID, "classReminders", master)
P.Refresh()
mw:RunTimers(100)

-- The tile of a class reminder wears the icon of its first spell (the plan of this client), not the question mark.
local unknown, classTiles = 0, 0
for _, def in ipairs(P.Suite.BuffReminderClassReminders or {}) do
    local plan = P.Suite.Client.isForever and def.forever or def.retail
    local tile = tiles[def.key]
    local castable = plan and (plan.casts and plan.casts[1] or plan.kind == "imbue" and plan.imbues and plan.imbues[1])
    if tile and castable and not (tile.icon.texture and tile.icon.texture >= SPELL_ICON) then unknown = unknown + 1 end
    classTiles = classTiles + (tile and castable and 1 or 0)
end
Check(classTiles > 0, "no class reminder tile to check the icons of")
Check(unknown == 0, unknown .. " class reminder tiles show the question mark icon")
if flavor == "Forever" then
    for key, icon in pairs({
        foreverIntellect = SPELL_ICON + 11396, foreverStrength = SPELL_ICON + 11405,
        foreverAgility = ITEM_ICON + 13452, foreverStamina = ITEM_ICON + 10307,
        foreverSpirit = SPELL_ICON + 12177, foreverHealth = SPELL_ICON + 3593,
        foreverArmor = SPELL_ICON + 11348, foreverWeaponItems = ITEM_ICON + 20749,
        foreverSleepingBag = ITEM_ICON + 211527, foreverMagicalAwareness = SPELL_ICON + 1297774,
        classDemonicSacrifice = SPELL_ICON + 18788,
    }) do
        Check(tiles[key] and tiles[key].icon.texture == icon, "incorrect Forever texture for " .. key)
    end
    Check(not tiles.beaconOnAlly and P.catalog[ID].rules.beaconOnAlly.hidden,
        "Forever must not show the Retail Beacon option")
else
    Check(tiles.beaconOnAlly and tiles.beaconOnAlly.tick and tiles.beaconOnAlly.icon.texture == SPELL_ICON + 53563,
        "Retail Beacon must retain its toggle and spell icon")
end
for key, spell in pairs({ classSoulLink = 19028, classFearWard = 6346, foreverPetHappiness = 6991 }) do
    local expectedTile = flavor == "Forever"
    Check((tiles[key] ~= nil) == expectedTile, "wrong client for " .. key)
    if expectedTile then
        local rule = P.catalog[ID].rules[key]
        Check(rule.default == false and not rule.enableKey and tiles[key].icon.texture == SPELL_ICON + spell,
            key .. " should be opt-in, independent and show its own spell icon")
    end
end

------------------------------------------------------------------ other tabs
Check(ui.enableSwitch and ui.enableSwitch:IsShown(), "the module switch is missing on Reminders")
Adapter.page.showTab("icons")
CheckLayout(6)
mw:RunTimers(100)
Check(not ui.enableSwitch:IsShown(), "the module switch stays on Icons and place: it stands on Reminders only")
Check(Nav.Reveal("enabled") and ui.enableSwitch:IsShown(), "a hit from Icons and place missed the module switch")
Adapter.page.showTab("icons")
mw:RunTimers(100)
Check(mod.adapter.HomesTab(ui) == "icons" and ui.elementPanel:IsShown(), "the tab Icons and place does not list its homes")
Check(not ui.inspector.reminderTitle:IsShown() and HasCrumb(), "the Icons tab lost its breadcrumb")
Check(ui.inspectedKey == "icons" or mod.homes.HomeOf(mod.registry.Part(ui.inspectedKey)).tab == "icons",
    "the tab Icons and place shows a part of another tab: " .. tostring(ui.inspectedKey))
assert(Nav.Reveal("borderColor"))
do
    local panel = mod.allSettings.Current(ui)
    local header = panel.groups.Border.header
    Check(not panel.rowByKey.borderColor and header.colorDots and header.colorDots:IsVisible()
        and header.colorGroup.dotColors.keys[1] == "borderColor", "BR-2 border color must use the Border dots")
    local open, targets = P.W.OpenContextColors
    P.W.OpenContextColors = function(_, _, list) targets = list end
    MenuWorld.FireScript(header.colorDots, "OnClick", "LeftButton")
    P.W.OpenContextColors = open
    Check(targets and #targets == 1 and targets[1].settingKey == "msufsuite.buffReminders.borderColor"
        and targets[1].isEnabled() and targets[1].set, "BR-2 dots must open the reminder border picker")
end
assert(Nav.Reveal("reminderGlowColor"))
do
    local panel = mod.allSettings.Current(ui)
    local header = panel.groups["Border effect"].header
    Check(not panel.rowByKey.reminderGlowColor and header.colorDots and header.colorDots:IsShown(),
        "the highlight color must use the section menu instead of a narrow inline caption")
    for _, key in ipairs({ "reminderGlowColor", "class_glowColor", "personal_glowColor", "consumable_glowColor" }) do
        local rule = mod.rows.Rule(key)
        local proxy = mod.rows.Proxy(rule)
        Check(proxy.label == "Highlight color" and rule.label == "Reminder highlight color",
            "the color menu needs a short label without losing the full search term for " .. key)
    end
end
Adapter.page.showTab("shown")
mw:RunTimers(100)
Check(mod.adapter.HomesTab(ui) == "shown" and ui.elementPanel:IsShown(), "the tab When shown does not list its homes")
Adapter.page.showTab("reminders")
mw:RunTimers(100)
Check(not ui.elementPanel:IsShown(), "back on Reminders the list is still there")

------------------------------------------------------------------ size and place: the fields under the preview
-- The selected part's sizes and places stand in the bar under the preview, never as rows (owner rule); the ready check
-- view, a tile and the lists have none.
local preview = assert(ui.preview, "the page has no preview")
local function ShownFields()
    local list = {}
    for _, field in ipairs(preview.fields.visibleFields) do list[#list + 1] = field.id end
    return table.concat(list, " ")
end
for _, case in ipairs({ { "icons", "size" }, { "count", "countSize countX countY" },
    { "place", "x y cursorOffsetX cursorOffsetY" }, { "areas", "" }, { "classBuff", "" } }) do
    Check(Nav.SelectPart(case[1], { view = true }) ~= false, "could not pick " .. case[1])
    mw:RunTimers(100)
    Check(ShownFields() == case[2], ("%s shows the fields %q, not %q"):format(case[1], ShownFields(), case[2]))
    Check(preview.fields:IsShown() == (case[2] ~= ""), case[1] .. ": the field bar shows without fields or hides with them")
end
-- Nothing of them is a row of the settings column.
Nav.SelectPart("place", { view = true })
mw:RunTimers(100)
for _, name in ipairs({ "x", "y", "size", "countX", "countSize", "cursorOffsetX" }) do
    Check(not mod.allSettings.Current(ui).rowByKey[name], name .. " has a row in the settings column")
end
-- A field writes its setting (one step), shows the changed mark and resets to the default.
Nav.SelectPart("icons", { view = true })
mw:RunTimers(100)
local size = preview.fields.fields.size
local default = P.catalog[ID].rules.size.default
size.data.set(default + 3)
P.Refresh()
mw:RunTimers(100)
Check(P.Get(ID, "size") == default + 3, "the size field did not write the icon size")
Check(size.dot:IsShown() and size.resetButton:IsShown(), "the size field shows no changed mark")
size.source.reset(size)
P.Refresh()
mw:RunTimers(100)
Check(P.Get(ID, "size") == default and not size.dot:IsShown(), "the size reset did not return the default")
-- A search hit or a jump on a place lands on its part, its tab and its field.
Adapter.page.showTab("reminders")
Check(Nav.Reveal("y", { quiet = true }), "Reveal of y failed")
mw:RunTimers(100)
Check(ui.inspectedKey == "place" and mod.adapter.HomesTab(ui) == "icons", "Reveal of y did not land on Position of Icons and place")
Check(preview.fields:BoxFor("y"), "Reveal of y shows no field for it")
-- The preview toolbar knows what shows at build (the view switch and the Class menu) and wraps in a narrow column:
-- no control leaves the row, no caption is clipped.
do
    local draw, builds, draws = P.S.BuffRemindersDrawPreview, 0, 0
    P.S.BuffRemindersDrawPreview = function(stage, _, dirty)
        draws = draws + 1
        stage:SetSize(40, 40)
        if dirty then builds = builds + 1 end
        return 40, 40, 0
    end
    preview.dirty = true
    preview:Refresh()
    local fitted = preview.viewport:GetWidth()
    Check(fitted < preview.laidWidth and preview.stage:GetWidth() == 40, "expected a narrow reminder row")
    for i = 1, 2 do
        preview:Refresh()
        Check(draws == 1 and preview.viewport:GetWidth() == fitted and preview.stage:GetWidth() == 40,
            "unchanged reminder refresh " .. i .. " redrew or widened the fitted row")
    end
    -- Only loaded item data can change the sample: a failed load asked for again would answer forever.
    local onEvent = preview.viewport:GetScript("OnEvent")
    builds = 0
    local saved, stock = preview.stage.buffReminderPreview, { pendingPotion = 2589 }
    preview.stage.buffReminderPreview = { stock = stock, view = { buttons = {} } }
    onEvent(preview.viewport, "ITEM_DATA_LOAD_RESULT", 124640, false)
    Check(stock.pendingPotion == 2589, "an unrelated reply cancelled the preview request")
    onEvent(preview.viewport, "ITEM_DATA_LOAD_RESULT", 2589, false)
    Check(builds == 0 and not stock.pendingPotion, "a failed item load rebuilt the sample or blocked its next request")
    stock.pendingPotion = 2589
    onEvent(preview.viewport, "ITEM_DATA_LOAD_RESULT", 2589, true)
    Check(not stock.pendingPotion, "the preview kept waiting for a loaded potion")
    preview.stage.buffReminderPreview = saved
    onEvent(preview.viewport, "BAG_UPDATE_DELAYED")
    Check(builds == 2, "loaded item data or a bag update did not rebuild the sample")
    Check(preview.viewport:GetWidth() == fitted and preview.stage:GetWidth() == 40, "bag update changed the fitted row")
    Check(not preview.status:GetText():find("No reminders are configured", 1, true), "F-1 empty sample is not configuration")
    P.S.BuffRemindersDrawPreview = draw
end
local bar = preview.toolbar
Check(bar:GetPoint() == "BOTTOMLEFT" and preview.showMe, "scene chooser must sit at the bottom")
Check(bar.views.missing.toolbarShown and bar.views.ready.toolbarShown and bar.sample.toolbarShown,
    "the preview toolbar was not refreshed: no view switch or sample menu")
for _, width in ipairs({ 200, 300, 420, 600 }) do
    bar:Layout(width)
    for _, control in ipairs(bar:Order()) do
        local label = P.HM.GetControlLabel(control)
        local _, _, _, left = control:GetPoint(1)
        local _, _, _, inset = label:GetPoint(1)
        local _, _, _, edge = label:GetPoint(2)
        Check(left + control:GetWidth() <= width + 0.5, ("%d wide: %s leaves the toolbar"):format(width, label:GetText()))
        Check(control:GetWidth() - inset + edge >= label:GetUnboundedStringWidth(), ("%d wide: %s is clipped"):format(width, label:GetText()))
    end
end
local settle, settled = P.W.RefreshSelectionMotion, 0
P.W.RefreshSelectionMotion = function(owner, instant)
    if owner == bar and instant then settled = settled + 1 end
    if settle then return settle(owner, instant) end
end
for _, id in ipairs({ "ready", "missing", "ready", "missing" }) do
    local button = bar.views[id]
    button:GetScript("OnClick")(button, "LeftButton")
    Check(preview.status:IsShown() == (id ~= "ready"), "F-1 status leaked into ready check")
    Check(preview.mode == id and button.toolbarLit, "wrong scene after choosing " .. id)
    for _, chip in ipairs({ bar.views.missing, bar.views.ready, bar.sample }) do
        local label = P.HM.GetControlLabel(chip)
        Check(chip:IsVisible() and label:IsVisible() and label:GetText() == (bar.viewLabels[chip.toolbarId] or "Class"),
            "lost a scene caption after choosing " .. id .. ": " .. tostring(label:GetText()))
    end
    Check(bar:Usable(bar.sample) == (id == "missing"), "Class should only change the icon sample")
    Check(id ~= "ready" or bar:Reason(bar.sample) and preview.ready:IsVisible() and preview.ready:GetText() ~= "",
        "Ready check lost the preview text or the disabled Class explanation")
end
P.W.RefreshSelectionMotion = settle
Check(settled >= 4, "scene selection did not settle on the new chip")
bar:Layout(preview.frame:GetWidth() > 0 and preview.frame:GetWidth() - 16 or 420)
-- A click on an icon picks its reminder, on Icons and place the look of the icons.
local icon = { entry = { kind = "spell", category = "class" } }
Adapter.page.showTab("icons")
P.BuffRemindersPreview.Click(preview, icon)
Check(ui.inspectedKey == "icons", "a click on an icon on Icons and place did not pick the icon look")
Adapter.page.showTab("reminders")
P.BuffRemindersPreview.Click(preview, icon)
Check(ui.inspectedKey == "classBuff", "a click on an icon on Reminders did not pick its reminder")
do
    local coverage = { overviewShown = true, buffID = flavor == "Forever" and 1243 or 21562 }
    P.BuffRemindersPreview.Click(preview, coverage)
    Check(mod.adapter.HomesTab(ui) == "reminders" and ui.inspectedKey == "otherClassBuffs",
        "raid coverage did not open Buffs from other classes on Reminders")
    Adapter.page.showTab("reminders")
    P.BuffRemindersPreview.Click(preview, { entry = { kind = "spell", id = coverage.buffID, group = true } })
    Check(ui.inspectedKey == "groupBuff", "the same spell in the reminder row lost its own tile")
    Adapter.page.showTab("shown")
    P.BuffRemindersPreview.Click(preview, coverage)
    Check(ui.inspectedKey == "icons", "raid coverage changed the When shown click target")
    Adapter.page.showTab("icons")
    Nav.SelectPart("place", { view = true })
    P.BuffRemindersPreview.Click(preview, coverage)
    Check(ui.inspectedKey == "icons", "raid coverage did not pick the icon look on Icons and place")
end

-- The preview's frame follows the tab: the pick a tab opens is the one the preview marks.
Adapter.page.showTab("reminders")
Nav.SelectPart("classBuff", { view = true })
Adapter.page.showTab("icons")
Check(preview.selected == ui.inspectedKey and preview.selected == "icons",
    "the preview still marks " .. tostring(preview.selected) .. " on Icons and place")
Adapter.page.showTab("reminders")
Check(preview.selected == ui.inspectedKey, "the preview does not mark the tile the tab Reminders opens on")

-- The sample's icons belong to their tiles: the food reminder, the weapon enchants and a class reminder open their own.
local PartOf, forever = P.BuffRemindersPreview.PartOf, flavor == "Forever"
Check(PartOf({ kind = "food", id = 1 }) == (forever and "foreverWellFed" or "autoFood"), "the food reminder does not open its tile")
Check(PartOf({ kind = "food", id = 1, restock = true }) == "restockNotice", "the gray restock reminder does not open its notice")
Check(PartOf({ kind = "weapon", id = 1, slot = 16 }) == (forever and "foreverWeaponItems" or "autoWeapon"),
    "the weapon enchant does not open its tile")
Check(not forever or PartOf({ kind = "weapon", id = 1, slot = 16, enchantLayer = "imbue" }) == "foreverWeaponImbues",
    "the weapon imbue does not open its tile")
local owner, byCast = nil, {}
for _, def in ipairs(P.Suite.BuffReminderClassReminders or {}) do
    local plan = forever and def.forever or def.retail
    for _, cast in ipairs(plan and plan.casts or {}) do byCast[cast] = byCast[cast] or def.key end
end
local casts = 0
for cast, key in pairs(byCast) do
    casts = casts + 1
    owner = PartOf({ kind = "spell", id = cast, category = "class" })
    Check(owner == key, ("the class reminder icon of spell %d opens %s, not %s"):format(cast, tostring(owner), key))
end
Check(casts > 0, "no class reminder spell to check")
-- A repaint of the names reads the player's own lists once, not once per icon.
local buttons = {}
for index = 1, 12 do
    local button = env.CreateFrame("Button", nil, preview.frame)
    button.entry = { kind = "spell", category = "personal", id = 1000 + index }
    buttons[index] = button
end
local viewButtons, entriesOf, reads = preview.buttons, P.ReminderEditor.Entries, 0
preview.buttons = function() return buttons end
P.ReminderEditor.Entries = function(...) reads = reads + 1 return entriesOf(...) end
preview:Select("classBuff")
preview.buttons, P.ReminderEditor.Entries = viewButtons, entriesOf
Check(reads == 1, "the preview read the own lists " .. reads .. " times for one repaint of 12 icons")

------------------------------------------------------------------ show in
-- The picked tile names the areas of its kind of reminder (no saved key of its own); a click opens them on When shown,
-- the tabs lead back. Every tile has a kind, the own spells and items two (none).
local kinds = { classBuff = "kindClass", groupBuff = "kindClass", otherClassBuffs = "kindClass",
    petPassiveWarning = "kindClass", soulstoneOnAlly = "kindClass", mapPotion = "kindConsumable",
    readyCheckIssues = "areas", readyCheckMana = "areas" }
kinds[flavor == "Forever" and "foreverWellFed" or "autoFood"] = "kindConsumable"
kinds[flavor == "Forever" and "campfireBuff" or "autoRoguePoisons"] = "kindPersonal"
-- The own spells and items feed two kinds; the raid buff names are asked in any area (Preparation.lua ReadyCheckActions), so
-- no area list can promise where they show.
local NO_KIND = { ownReminders = true, readyCheckRaidBuffNames = true }
for _, part in ipairs(homes.PartsOn(home, scope)) do
    local kind = Tiles.ShownIn(part)
    Check(kind or NO_KIND[part.key], part.key .. " has no kind for its Show in row")
    Check(not (kind and NO_KIND[part.key]), part.key .. " shows a kind its areas do not decide")
    Check(kinds[part.key] == nil or kinds[part.key] == kind,
        ("%s shows in %s, not %s"):format(part.key, tostring(kind), tostring(kinds[part.key])))
end
Nav.SelectPart("classBuff", { view = true })
mw:RunTimers(100)
local showIn = picked.widgets[#picked.widgets]
local function ShowInText() return P.HM.GetControlLabel(showIn):GetText() end
-- Arenas and battlegrounds start off; WoW Forever counts no arenas.
local areas, total = P.BuffRemindersRegistryData.AREAS, flavor == "Forever" and 12 or 13
Check(picked.showKind == "kindClass" and showIn:IsShown() and ShowInText():find(("In 11 of %d areas"):format(total), 1, true),
    "the class buff does not show in every area but PvP: " .. tostring(ShowInText()))
-- A kind's own PvP choice counts once that area is on for all reminders: an untouched profile shows every kind as "Same as
-- All reminders", and the button changes nothing the player cannot see there.
local Visibility, PVP = P.ReminderVisibility, { "consumable_showBattleground", "consumable_showArena" }
for _, kind in ipairs({ "class", "personal", "consumable" }) do
    Check(Visibility.UsesGlobal(kind .. "Visibility"), kind .. ": a default profile does not show where all reminders show")
end
local choices = { P.Get(ID, PVP[1]), P.Get(ID, PVP[2]) }
Visibility.Inherit("consumableVisibility")
Check(P.Get(ID, PVP[1]) == choices[1] and P.Get(ID, PVP[2]) == choices[2], "Same as All reminders changed a greyed PvP switch")
P.Set(ID, "showBattleground", true)
Check(Visibility.UsesGlobal("consumableVisibility") == (flavor == "Forever"), "the consumables' own battleground choice is not told")
-- A profile from Retail brings its arena choices to WoW Forever, where no switch shows them.
if flavor == "Forever" then
    P.Set(ID, "showArena", true)
    P.Set(ID, "consumable_showArena", false)
    Check(Visibility.UsesGlobal("consumableVisibility"), "an arena choice nobody can see counts on WoW Forever")
    P.Set(ID, "showArena", false)
    P.Set(ID, "consumable_showArena", choices[2])
end
-- "Show only in dungeons and raids" keeps every PvP area off, so their switches say so.
P.Set(ID, "instancesOnly", true)
for _, key in ipairs({ "showBattleground", "class_showBattleground" }) do
    local open, reason = P.RuleEnabled(ID, P.catalog[ID].rules[key], nil, true, true)
    Check(not open and tostring(reason):find("Show only in dungeons and raids", 1, true),
        key .. " is open while reminders show only in dungeons and raids: " .. tostring(reason))
end
Check(Visibility.UsesGlobal("consumableVisibility"), "a greyed PvP choice lights Same as All reminders")
picked:repaint()
Check(ShowInText():find(("In 9 of %d areas"):format(total), 1, true), "only dungeons and raids did not show: " .. tostring(ShowInText()))
Visibility.Inherit("consumableVisibility")
Check(P.Get(ID, PVP[1]) == choices[1] and P.Get(ID, PVP[2]) == choices[2],
    "Same as All reminders changed a PvP switch greyed by Show only in dungeons and raids")
P.Set(ID, "instancesOnly", false)
Check(P.RuleEnabled(ID, P.catalog[ID].rules.class_showBattleground, nil, true, true), "the class reminders' battleground switch stayed greyed")
P.Set(ID, "showArena", true)
picked:repaint()
Check(ShowInText():find("Everywhere", 1, true), "both PvP areas on did not show: " .. tostring(ShowInText()))
P.Set(ID, "showBattleground", false)
P.Set(ID, "showArena", false)
local savedArea = { P.Get(ID, "class_" .. areas[1]), P.Get(ID, areas[2]) }
P.Set(ID, "class_" .. areas[1], false)
P.Set(ID, areas[2], false)
P.Refresh()
mw:RunTimers(100)
Check(ShowInText():find(("In 9 of %d areas"):format(total), 1, true), "two areas off did not show: " .. tostring(ShowInText()))
P.Set(ID, "class_" .. areas[1], savedArea[1])
P.Set(ID, areas[2], savedArea[2])
showIn:GetScript("OnClick")(showIn)
mw:RunTimers(100)
Check(mod.adapter.HomesTab(ui) == "shown" and ui.inspectedKey == "kindClass", "Show in did not open the areas of the class reminders")
Adapter.page.showTab("reminders")
Check(ui.inspectedKey == "classBuff", "the tab Reminders did not lead back to the class buff")
Nav.SelectPart("ownReminders", { view = true })
mw:RunTimers(100)
Check(picked.showKind == nil and not picked.widgets[#picked.widgets]:IsShown(), "the own spells and items show a Show in row")

------------------------------------------------------------------ a tile that is off
-- Picking a tile whose switch is off dims and locks only its own settings, never the tiles (another tile and the tile's
-- tick stay usable); turning it on and picking it again enables its settings.
SizeInspector()
Adapter.page.showTab("reminders")
local potion, potionWas = mod.registry.Part("mapPotion"), P.Get(ID, "mapPotion")
P.Set(ID, "mapPotion", false)
P.Refresh()
mw:RunTimers(100)
Nav.SelectPart("mapPotion", { view = true })
mw:RunTimers(100)
local pane = ui.inspector
Check(not (pane.offCover and pane.offCover:IsShown()) and pane.allHolder:GetAlpha() == 1,
    "a picked tile that is off covers or dims the tiles")
local function PotionField()
    local row = mod.allSettings.Current(ui).rowByKey.mapPotionItem
    return row and row.widgets[1]
end
Check(PotionField() and not PotionField():IsEnabled(), "the potion item field takes input while the potion is off")
Nav.SelectPart("classBuff", { view = true })
mw:RunTimers(100)
Check(mod.rows.SetPresence(potion, scope, true) ~= false and P.Get(ID, "mapPotion") == true, "the potion could not be turned on")
P.Refresh()
mw:RunTimers(100)
Nav.SelectPart("mapPotion", { view = true })
mw:RunTimers(100)
Check(PotionField() and PotionField():IsEnabled(), "the potion item field stays disabled after the potion was turned on")
P.Set(ID, "mapPotion", potionWas)
P.Refresh()
mw:RunTimers(100)

------------------------------------------------------------------ the class buffs' own warning time
-- A setup can store a warning time for class buffs on either client (Modern Dark: 30 seconds). It replaces "Remind before
-- expiration" for them, so the tile and the menu search have to lead to it and the player can return to the general time.
do
    local KEY = "personalBuffWarningSeconds"
    local authored, was, found = {}, P.Get(ID, KEY), false
    Suite.InstallerProfiles.SetupUtilities({ buffReminders = authored }, "modernDark")
    Check((authored[KEY] or 0) > 0, "Modern Dark no longer stores a class buff warning: check another setup here")
    P.Set(ID, KEY, authored[KEY])
    P.Refresh()
    Nav.SelectPart("classBuff", { view = true })
    mw:RunTimers(100)
    local row = mod.allSettings.Current(ui).rowByKey[KEY]
    local slider = row and row.widgets[1]
    if Check(slider and slider:IsVisible() and slider:IsEnabled(), "the class buff tile hides the warning time its setup stored") then
        Check(slider:GetValue() == authored[KEY], "the class buff tile shows another warning time than the stored one")
        slider:SetValue(0)
        MenuWorld.FireScript(slider, "OnValueChanged", 0)
        mw:RunTimers(100)
        Check(P.Get(ID, KEY) == 0, "the class buffs cannot go back to the general warning time")
    end
    for _, entry in ipairs(P.SearchRows()) do found = found or entry.settingKey == "msufsuite.buffReminders." .. KEY end
    Check(found, "the menu search does not know the class buff warning")
    P.Set(ID, KEY, was)
    P.Refresh()
    mw:RunTimers(100)
end

------------------------------------------------------------------ every setting lands in its row
SizeInspector()
local lost, rows, seen = {}, {}, {}
for _, part in ipairs(mod.registry.PartsFor(scope)) do
    for _, group in ipairs(mod.registry.ShownGroupsFor(part, scope)) do
        for _, settingKey in ipairs(mod.registry.SettingsFor(part, group, scope)) do
            local record = mod.registry.Setting(settingKey)
            if not (record.noControl or record.geometry or record.previewOnly or record.presence) and not seen[settingKey] then
                seen[settingKey] = true
                local ok = Nav.Reveal(settingKey, { quiet = true })
                local current = mod.allSettings.Current(ui)
                local row = current and current.rowByKey[settingKey]
                -- A color sits behind its section's ::: (EditorHomes dotColors): the visible dots are its landing.
                local dots = false
                for _, shown in ipairs(ok and not row and current and current.order or {}) do
                    for _, key in ipairs(shown.registry.dotColors and shown.registry.dotColors.keys or {}) do
                        dots = dots or key == settingKey and shown.header.colorDots:IsVisible()
                    end
                end
                if ok and row and row.frame:IsVisible() then rows[settingKey] = row elseif not dots then lost[#lost + 1] = settingKey end
            end
        end
    end
end
Check(#lost == 0, "settings without a visible row in the column: " .. table.concat(lost, " "))

-- The editors host the page's own builders.
local function Widgets(key) return rows[key] and rows[key].widgets or {} end
Check(Widgets("point")[1] and Widgets("point")[1].cells, "Anchor on screen is not a grid")
Check(rows.anchorTarget and #Widgets("anchorTarget") > 0, "the anchor target has no control")
Check(Widgets("reminderSound")[1] and Widgets("reminderSound")[1]:GetScript("OnClick"), "the sound row has no picker")
Check(#Widgets("mapPotionMaps") >= 2, "the potion maps row lacks its button")
Check(rows.items and rows.items.height >= 500 and rows.spellIDs and rows.spellIDs ~= rows.items and rows.spellIDs.height < 200,
    "the own spells and items are not the composer row and the typed lists row")
-- A list the composer cannot show in full (more than twelve entries, typed by hand) stays readable and editable as text.
do
    local list, pairsList = {}, {}
    for id = 101, 114 do list[#list + 1] = id end
    for id = 201, 214 do pairsList[#pairsList + 1] = id .. ":" .. (id + 1000) end
    local spellText, itemText = table.concat(list, ","), table.concat(pairsList, ",")
    local savedLists = { P.Get(ID, "spellIDs"), P.Get(ID, "items") }
    P.Set(ID, "spellIDs", spellText)
    P.Set(ID, "items", itemText)
    Check(Nav.Reveal("spellIDs", { quiet = true }), "Reveal of spellIDs failed")
    P.Refresh()
    mw:RunTimers(100)
    local own = mod.allSettings.Current(ui).rowByKey.spellIDs
    local texts = {}
    for _, widget in ipairs(own and own.widgets or {}) do
        if type(widget.GetText) == "function" then texts[widget:GetText()] = widget end
    end
    Check(texts[spellText] and texts[itemText], "the typed spell and item lists are not in the own spells row")
    P.Set(ID, "spellIDs", savedLists[1])
    P.Set(ID, "items", savedLists[2])
    P.Refresh()
    mw:RunTimers(100)
end
Check(rows.class_showWorld and rows.class_showWorld == rows.class_showScenarios and #Widgets("class_showWorld") >= 12,
    "the areas of a kind are not one row of switches and a button")
Check(rows.personal_showMythicPlus and rows.consumable_showWorld, "a kind lacks its areas")
Check(rows[flavor == "Forever" and "mainHandItem" or "foodChoice"], "the item fields are not rows")

------------------------------------------------------------------ consumables by client
local have = {}
for _, part in ipairs(mod.registry.PartsFor(scope)) do have[part.key] = true end
for _, key in ipairs({ "foreverRaidFlask", "foreverRaidElixirs" }) do
    Check((have[key] == true) == forever, "wrong client for " .. key)
    if forever then Check(PartOf({ kind = "item", id = 13512, option = key }) == key, "raid item tile " .. key) end
end
Check((have.autoFood == true) == (flavor ~= "Forever"), "the Retail consumables are not on exactly the Retail client")
Check((have.foreverWellFed == true) == (flavor == "Forever"), "the Forever consumables are not on exactly the Forever client")

------------------------------------------------------------------ Choose, the potion map button, the composer
local function ChooserOf(key)
    local field = rows[key] and rows[key].widgets[1]
    for _, entry in ipairs(chosen) do
        if entry.input == field then return entry end
    end
end
-- The composer's fields sit in the row of the own spells and items (the item field one frame deeper).
local function ComposerChooser(kind)
    local body = rows.items and rows.items.frame
    for _, entry in ipairs(chosen) do
        local parent = entry.input:GetParent()
        if body and entry.kind == kind and (parent == body or parent:GetParent() == body) then return entry end
    end
end
local field = ChooserOf("mapPotionItem")
Check(field and field.kind == "item", "the potion item field has no Choose button")
Check(ChooserOf("mainHandItem") and ChooserOf("offHandItem"), "the weapon item fields have no Choose button")
Check(not ChooserOf("mapPotionMaps"), "the map list got a Choose button")
Check(ComposerChooser("spell") and ComposerChooser("item"), "a composer field has no Choose button")
local config = P.S.Config(ID)
local saved = { config.mapPotion, config.mapPotionItem, config.spellIDs }
config.mapPotion = true
local picker = P.CDMPage.TogglePicker
local opened
P.CDMPage.TogglePicker = function(anchor, choice)
    opened = { anchor = anchor, choice = choice }
    return true
end
if field then
    field.button:GetScript("OnClick")(field.button)
    Check(opened and opened.anchor == field.button and opened.choice.items and opened.choice.Pick == field.pick,
        "Choose did not open the Cooldown Manager's item picker")
    Check(field.pick(191380) == nil and config.mapPotionItem == "191380", "a picked item did not fill its field")
end
P.CDMPage.TogglePicker = picker
-- The potion map button works only while its reminder is on.
Nav.Reveal("mapPotionMaps", { quiet = true })
local mapRow = mod.allSettings.Current(ui).rowByKey.mapPotionMaps
local mapButton = mapRow and mapRow.widgets[#mapRow.widgets]
P.Set(ID, "mapPotion", false)
P.Refresh()
mw:RunTimers(100)
Check(mapButton and not mapButton:IsEnabled(), "the potion map button works while its reminder is off")
P.Set(ID, "mapPotion", true)
P.Refresh()
mw:RunTimers(100)
Check(mapButton and mapButton:IsEnabled(), "the potion map button stays off while its reminder is on")
config.mapPotion, config.mapPotionItem, config.spellIDs = saved[1], saved[2], saved[3]
for _, message in ipairs(failures) do print("FAIL " .. flavor .. ": " .. message) end
assert(#failures == 0, #failures .. " failures on " .. flavor)
print("Buff Reminders page contract ok on " .. flavor)
