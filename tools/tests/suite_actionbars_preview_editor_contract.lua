-- Action bar preview in the editor shell (pattern v2): geometry is edited in
-- the preview only. Checks that every geometry key of the registry has a
-- preview handle, the handle a key selects, that the exact fields under the
-- preview write the selected bar's key (clamped, one write), that the resize
-- grip writes the size key once on release, and that the spell alert sample
-- pulses through the shared motion driver without a Lua OnUpdate.
-- Pass 3 (owner, 2026-12-01): the All bars tab edits only shared keys and a bar
-- tab only that bar's (fields, drags, grips); drags write X/Y (a button drags
-- the bar), grips write padding, height percent and the assist expansion; a
-- click selects its part on the tab that holds it; hosted parts have a list
-- switch; the Layer shortcut opens the layer popup; a sample cooldown loops.
-- Pass 4: a sample recharge draws as Blizzard's (edge, no swipe, count, numbers,
-- ready flash) and loops on the driver; a mouseover bar rests as a ghost, fades
-- in and out with the pointer and shows while an element is edited; reduced
-- motion holds both still; MSUF's search finds Keybind Mode on the "..." button;
-- a flyout launcher's arrow selects Flyouts.
local root = assert(arg[1], "repository root required")
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local S, NS, Suite = F.S, F.optionsNS, F.Suite
local ENUM = Suite.ActionBarEnum
local config = S.Config("actionbars")
local Adapter, Meta, Fields = NS.ActionBarsAdapter, NS.ActionBarsPreviewMeta, NS.ActionBarsPreviewFields
local mod = NS.EditorRegistry.Module("actionbars")
local Registry = mod.registry

------------------------------------------------------------------ every geometry key has its handle
local count = 0
for _, scope in ipairs(Registry.Scopes()) do
    for _, part in ipairs(Registry.PartsFor(scope)) do
        for _, group in ipairs(Registry.GroupsFor(part, scope)) do
            for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
                local record = Registry.Setting(key)
                if Registry.PreviewEdited(record) and not record.client or Registry.PreviewEdited(record)
                    and record.client == (Suite.Client.isForever and "forever" or "retail") then
                    local handle, field = Adapter.HandleOf(part.key, key)
                    assert(Meta.handles[handle] and field, key .. " has no preview handle that edits it")
                    count = count + 1
                end
            end
        end
    end
end
assert(count > 100, "fixture: too few geometry keys (" .. count .. ")")
assert(Adapter.HandleOf("keybind", "bar3KeybindX") == "key" and Adapter.HandleOf("buttons", "bar1Size") == "button"
    and Adapter.HandleOf("actionBar", "bar2Layer") == "canvas", "a geometry key selects the wrong handle")
assert(Adapter.HandleOf("highlights") == "button", "a part without its own element does not select its parent's")

------------------------------------------------------------------ exact fields
local keys = Fields.Keys("key", 3)
assert(#keys == 3 and keys[1].key == "bar3KeybindX" and keys[2].key == "bar3KeybindY" and keys[3].key == "bar3KeybindSize",
    "the keybind's exact fields are not X, Y and size of the selected bar")
local canvas = Fields.Keys("canvas", 2)
assert(canvas[1].key == "bar2X" and canvas[2].key == "bar2Y" and #canvas == 2, "bar offsets belong in the fields and layer in its shortcut")

local ctx = { key = "suite_actionbars", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
    entry = { sections = {} } }
F.SetCurrent(ctx)
-- The preview's cooldown frames record what they draw (the fixture's widgets ignore it).
local createFrame = CreateFrame
CreateFrame = function(kind, ...)
    local frame = createFrame(kind, ...)
    if kind == "Cooldown" then
        function frame:SetDrawEdge(on) self.drawEdge = on end
        function frame:SetDrawSwipe(on) self.drawSwipe = on end
        function frame:SetDrawBling(on) self.drawBling = on end
        function frame:SetHideCountdownNumbers(on) self.hideNumbers = on end
        function frame:Pause() self.paused = true end
        function frame:Resume() self.paused = false end
        function frame:GetCountdownFontString()
            self.countdown = rawget(self, "countdown") or self:CreateFontString()
            return self.countdown
        end
    end
    return frame
end
local host = NS.ActionBarsPreviewHost(ctx, {}, UIParent)
CreateFrame = createFrame
local ui = assert(host.frame and host.ui, "the preview column did not build")
assert(ui.fields and ui.fields.fields, "the preview has no exact fields")
config.bar1Keybind = true
local function SwitchBar(scope) mod.scope = scope; mod.adapter.OnScope(scope) end -- as EditorShell SetScope does
SwitchBar("all")
ui.Paint()
assert(Adapter.SelectInPreview("keybind", "bar1KeybindX"), "Select in preview refused")
assert(#ui.fields.visibleFields == 0, "All bars shows a bar's own exact fields")
SwitchBar("bar1")
assert(Adapter.SelectInPreview("keybind", "bar1KeybindX"), "Select in preview refused")
assert(ui.selectedHandle == "key", "Select in preview selected " .. tostring(ui.selectedHandle))
local slot = ui.fields.visibleFields[1]
assert(slot.id == "bar1KeybindX", "the first field is not the selected bar's keybind X")
local rule = S.catalog.actionbars.rules.bar1KeybindX
slot.box.scripts.OnEditFocusGained(slot.box)
slot.box:SetText(tostring(rule.max + 50))
slot.box.scripts.OnEditFocusLost(slot.box)
assert(config.bar1KeybindX == rule.max, "the exact field did not clamp to the setting's maximum")
config.bar1KeybindX = rule.default

------------------------------------------------------------------ bar tab switch
-- A tab click (EditorShell SetScope -> adapter.OnScope) rebinds the fields and grips to the new bar.
assert(mod.adapter.OnScope, "the bar tab switch has no preview hook")
SwitchBar("bar3")
assert(Adapter.Bar() == 3, "the scope switch did not select bar 3")
assert(ui.selectedHandle == "key" and ui.fields.visibleFields[1].id == "bar3KeybindX",
    "after a bar tab switch the exact fields still edit " .. tostring(ui.fields.visibleFields[1].id))
SwitchBar("bar1")
assert(ui.fields.visibleFields[1].id == "bar1KeybindX", "switching back did not rebind the fields to bar 1")

------------------------------------------------------------------ list row hover
-- A part row under the pointer marks its element with the shared thin outline; leaving clears it.
local hovered = assert(NS.ActionBarPreview.Region(ui, Adapter.HandleOf("buttons")), "the button tile is not drawn")
Adapter.Hover(nil, "buttons", true)
local hoverEdges = hovered._suitePreviewHoverEdges
assert(hoverEdges and hoverEdges[1]:IsShown(), "hovering the Buttons part did not mark its element")
Adapter.Hover(nil, "buttons", false)
assert(not hoverEdges[1]:IsShown() and ui.hoverRegion == nil, "the hover mark stayed after leaving the row")
Adapter.Hover(nil, "noSuchPart", true)
assert(ui.hoverRegion == nil and not hoverEdges[1]:IsShown(), "an unknown part marked an element")

------------------------------------------------------------------ old search rows
-- MSUF's bar switch rows (Menu/SearchActions.lua quick.barN) land on that bar's visibility switch.
local quick = NS.Meta("suite_actionbars", "actionbars", "quick.bar12", "action", "suite_actionbars_actionbars_module")
assert(mod.adapter.TargetKey({ controlId = quick.controlId }) == "bar12Visibility",
    "the Pet bar search row does not land on the Pet bar's switch")
assert(Registry.Setting("bar12Visibility"), "the Pet bar's switch is not a registry setting")
assert(mod.adapter.TargetKey({ controlId = "menu2.other" }) == nil, "TargetKey claims a foreign control")

------------------------------------------------------------------ resize grip
local grips = ui.grips
if grips and grips.opts and grips.opts.spec then
    local region = NS.ActionBarPreview.Region(ui, "button")
    if region then
        region.abHandle = "button"
        local spec = assert(grips.opts.spec(region), "the button tile has no size grip")
        local before = config.bar1Size
        spec.write(before + 4)
        assert(config.bar1Size == before + 4, "the size grip did not write the selected bar's button size")
        config.bar1Size = before
        local value = spec.clamp(10000, nil, true)
        assert(value == S.catalog.actionbars.rules.bar1Size.max, "the size grip is not clamped to the setting")
    end
end

------------------------------------------------------------------ pass 3: grips beyond plain sizes
local Drag = assert(NS.ActionBarsPreviewDrag, "no preview gestures")
local rules = S.catalog.actionbars.rules
local function Box(w, h) local box = Widget and Widget("Frame") or {}; return box end
local function Region(w, h)
    return { GetWidth = function() return w end, GetHeight = function() return h end, IsShown = function() return true end }
end
ui.canvas:SetSize(200, 40)
-- Background (bar 1 tab): side grips one axis, corners both; equal axes become the shared padding.
local back = assert(Drag.SizeSpec(ui, "background", Region(200 + 8, 40 + 8)), "the background has no padding grips")
assert(back.mode == "wh" and back.axes == "xy", "the padding grips are not width and height")
config.bar1BackgroundPadding, config.bar1BackgroundPaddingX, config.bar1BackgroundPaddingY = 4, -1, -1
assert(back.write(200 + 20, 40 + 8) and config.bar1BackgroundPaddingX == 10 and config.bar1BackgroundPaddingY == -1,
    "a side grip did not write the horizontal padding only")
ui.canvas:SetSize(200, 40) -- the write repainted the preview (a gesture freezes it)
assert(back.write(200 + 12, 40 + 12) and config.bar1BackgroundPadding == 6 and config.bar1BackgroundPaddingX == -1
    and config.bar1BackgroundPaddingY == -1, "equal padding did not go back to the shared padding")
local _, _, limit = back.clamp(5000, 40)
assert(limit, "the padding grip is not clamped")
config.bar1BackgroundPadding = rules.bar1BackgroundPadding.default
-- Button height percent: the bottom edge on square buttons (bars 1-10).
config.buttonShape = ENUM.BUTTON_SHAPE.SQUARE
local button = assert(Drag.SizeSpec(ui, "button", Region(40, 40)), "the button has no grips")
assert(button.mode == "uniform" and button.edges and button.edges.axes == "y", "the button's edge grip is not its height")
do
    local snap = NS.PreviewSnap
    local enabled, readSnap, reads = snap.Enabled(), snap.Enabled, 0
    snap.Enabled = function()
        reads = reads + 1
        return readSnap()
    end
    local function CheckSnap(spec, key)
        local look = mod.rows.LookValue(key)
        local near = look + 2
        snap.SetEnabled(true)
        reads = 0
        spec.read()
        assert(spec.clamp(near, nil, true) == near, key .. ": Alt failed")
        assert(spec.clamp(look + 3, nil, false) == look + 3, key .. ": snapped outside the Look range")
        assert(select(4, spec.clamp(look, nil, false)), key .. ": exact Look lost its tag")
        assert(reads == 0, key .. ": read Snap without a candidate")
        assert(spec.clamp(near, nil, false) == look and spec.clamp(near - 1, nil, false) == look, key .. ": Snap failed")
        local firstReads = reads
        -- Cancel before writing, then start a new gesture on the same handle.
        snap.SetEnabled(false)
        reads = 0
        spec.read()
        local value, _, atLimit, onLook = spec.clamp(near, nil, false)
        assert(value == near and not atLimit and not onLook, key .. ": Snap off still pulled the size to the Look")
        assert(spec.clamp(near - 1, nil, false) == near - 1, key .. ": Snap off lost the next step")
        assert(spec.clamp(near - .2, nil, false) == near, key .. ": Snap off did not preserve rounding")
        assert(firstReads == 1 and reads == 1, key .. ": Snap must be read only once per gesture")
        assert(select(4, spec.clamp(look, nil, false)), key .. ": exact Look lost its tag")
        value, _, atLimit = spec.clamp(10000, nil, false)
        assert(value == rules[key].max and atLimit, key .. ": Snap off lost the limit")
        snap.SetEnabled(true)
        spec.read()
        assert(spec.clamp(near, nil, false) == look, key .. ": re-enabling Snap did not restore attraction")
    end
    CheckSnap(button, "bar1Size")
    CheckSnap(assert(Drag.SizeSpec(ui, "key", Region(16, 16))), "bar1KeybindSize")
    snap.Enabled = readSnap
    snap.SetEnabled(enabled)
end
button.edges.write(40, 30)
assert(config.bar1HeightPercent == 75, "the height grip wrote " .. tostring(config.bar1HeightPercent))
config.bar1HeightPercent = 100
-- Assist expansion is shared: on All bars only.
assert(Drag.SizeSpec(ui, "assist", Region(44, 44)) == nil or Suite.Client.isForever == false and false,
    "the recommendation grips edit a shared setting on a bar tab")
SwitchBar("all")
assert(Drag.SizeSpec(ui, "button", Region(40, 40)) == nil and Drag.SizeSpec(ui, "background", Region(48, 48)) == nil,
    "All bars offers grips for a bar's own size")
if not Suite.Client.isForever then
    config.assistExpansion = 2
    local assist = assert(Drag.SizeSpec(ui, "assist", Region(44, 44)), "the recommendation has no expansion grip")
    assist.write(52, 52)
    assert(config.assistExpansion == 6, "the expansion grip wrote " .. tostring(config.assistExpansion))

    -- The controller sizes the ring before painting the label and restores it before writing.
    config.assistExpansion = 2
    local ring = CreateFrame("Frame")
    ring:SetSize(44, 44)
    local grip = assert(Drag.SizeSpec(ui, "assist", ring))
    local w, h = grip.read()
    ring:SetSize(grip.clamp(w + 8, h))
    local firstTag = grip.text(ring:GetWidth(), ring:GetHeight())
    local width, height = grip.clamp(w + 12, h)
    assert(width == 56 and height == 56, "the ring shrank on the second outward move")
    ring:SetSize(width, height)
    local expansion = NS.Tr("Expansion %d")
    assert(firstTag == expansion:format(6) and grip.text(width, height) == expansion:format(8), "stale expansion label")
    ring:SetSize(w, h)
    grip.write(width, height)
    assert(config.assistExpansion == 8, "the split drag lost its expansion")

    ring:SetSize(64, 46)
    w, h = grip.read()
    width, height = grip.clamp(w, h - 6)
    assert(width == 58 and height == 40 and grip.text(width, height) == expansion:format(5), "stale ring geometry on reuse")
    config.assistExpansion = rules.assistExpansion.default
end

------------------------------------------------------------------ pass 3: drags
-- X/Y by drag: a text writes its offsets, a button moves the bar; only on the bar's own tab.
local kit = assert(ui.handleKit, "the preview has no drag controller")
local tile = ui.tiles[1]
local function Entry(region) return assert(kit.entries[region], "region not draggable") end
assert(not Drag.MoveKeys("key"), "All bars moves a bar's own text")
SwitchBar("bar1")
assert(Drag.MoveKeys("key") == "bar1KeybindX" and Drag.MoveKeys("canvas") == "bar1X", "the drag keys are not bar 1's")
config.bar1KeybindX, config.bar1KeybindY = 0, 0
assert(Entry(tile.textHit).write(3, -2) and config.bar1KeybindX == 3 and config.bar1KeybindY == -2, "the text drag did not write")
Entry(tile.textHit).write(500, 0)
assert(config.bar1KeybindX == rules.bar1KeybindX.max, "the text drag is not clamped")
config.bar1KeybindX, config.bar1KeybindY = 0, 0
local x, y = config.bar1X, config.bar1Y
assert(Entry(tile).write(x + 12, y - 7) and config.bar1X == x + 12 and config.bar1Y == y - 7, "a button drag did not move the bar")
config.bar1X, config.bar1Y = x, y
assert(kit.opts.steps.shift == 10, "Shift does not step 10 px")

------------------------------------------------------------------ pass 3: clicks select on the right tab
local selected, select = {}, mod.nav.SelectPart
mod.nav.SelectPart = function(part, opts) selected.part, selected.kind = part, opts and opts.kind return true end
ui.onSelect("glow")
assert(selected.part == "procGlow" and selected.kind == "all", "a click on the glow does not open it on All bars")
ui.onSelect("background")
assert(selected.part == "background" and selected.kind == "bar1", "a click on the background left the bar's tab")
SwitchBar("all")
ui.onSelect("LeftEndcap")
assert(selected.part == "leftEndcap" and selected.kind == "bar1", "All bars does not open a bar's own part on its tab")
ui.onSelect("keybind" and "key")
assert(selected.part == "keybind" and selected.kind == "all", "a part on both tabs left the current tab")
mod.nav.SelectPart = select
SwitchBar("bar1")

------------------------------------------------------------------ pass 3: hosted switches, layer popup, preparer
local audit = Registry.Part("keyAudit")
local key, rule = Adapter.PresenceKey(audit)
if key then
    assert(key == "keyAudit:enabled" and rule, "the review part has no list switch")
    local was = NS.Get("keyAudit", "enabled")
    assert(Adapter.SetPresence(audit, "all", not was) ~= false and NS.Get("keyAudit", "enabled") == not was,
        "the review part's list switch did not write")
    assert(Adapter.Presence(audit) == not was, "the review part's switch state is wrong")
    Adapter.SetPresence(audit, "all", was)
end
local menu, anchored = nil, NS.AnchoredContextMenu
NS.AnchoredContextMenu = function(owner, build) menu = { owner = owner, build = build } end
config.bar1Layer = 3
ui.canvas:Show()
assert(Adapter.OpenLayer(ui, "chip") and menu and menu.owner == "chip", "the Layer shortcut did not open the layer popup")
local plan = NS.PreviewLayerMenu.Plan({ selected = ui.canvas, candidates = function() return { ui.canvas } end,
    layer = function() return { value = 3, base = 0, min = -1, max = 30 } end })
assert(plan.front == 4 and plan.back == 2, "the bar's layer steps are wrong")
NS.AnchoredContextMenu = anchored
SwitchBar("all")
assert(not Adapter.OpenLayer(ui, "chip"), "All bars opened a bar's layer")
SwitchBar("bar3")
local setScope = mod.adapter.SetScope
mod.adapter.SetScope = setScope or SwitchBar -- EditorShell.Attach installs it on the page
NS.SearchPreparers.actionbars(rules.keybindColor)
assert(mod.scope == "all", "a shared setting's hit does not open All bars")
NS.SearchPreparers.actionbars(rules.bar3KeybindX)
assert(mod.scope == "bar3", "a bar's setting does not open its tab")
-- An old section id opens the tab that holds its group (spec.sectionScope).
assert(mod.spec.sectionScope("suite_actionbars_look") == "all", "the old Look section does not open All bars")
assert(mod.spec.sectionScope("suite_actionbars_bar_background") == "bar3", "the old background section left the bar's tab")
assert(mod.spec.sectionScope("suite_actionbars_bar5") == nil, "an old bar id does not keep its own tab")
mod.adapter.SetScope = setScope
-- The page search: a shared setting found on a bar tab opens on All bars, a bar's own on its tab.
local hits = mod.search.Query("Keybind color", "bar3")
local found
for _, result in ipairs(hits.otherKinds) do if result.key == "keybindColor" then found = result end end
assert(found and found.kind == "all", "the page search does not place the keybind color on All bars")
hits = mod.search.Query("bar3KeybindX", "all")
found = nil
for _, result in ipairs(hits.otherKinds) do if result.key == "bar3KeybindX" then found = result end end
assert(found and found.kind == "bar3", "the page search does not place bar 3's keybind offset on Bar 3")
local landed, navReveal = nil, mod.nav.Reveal
mod.nav.Reveal = function(key, opts) landed = { key = key, kind = opts and opts.kind } return true end
assert(mod.search.Open(found) and landed.key == "bar3KeybindX" and landed.kind == "bar3", "the hit did not open on Bar 3")
mod.nav.Reveal = navReveal
-- An exact stored key stays on its requested bar while the player is viewing a nearby bar.
hits = mod.search.Query("bar3KeybindX", "bar1")
found = nil
for _, result in ipairs(hits.otherKinds) do if result.key == "bar3KeybindX" then found = result end end
assert(found and found.kind == "bar3", "the current bar displaced the matching stored key on Bar 3")
hits = mod.search.Query(mod.search.EntryFor("bar1KeybindX").label, "bar1")
found = nil
for _, result in ipairs(hits.settings) do if result.key == "bar1KeybindX" then found = result end end
assert(found and found.kind == "bar1", "an equally named offset lost the player's current bar")
SwitchBar("bar1")

------------------------------------------------------------------ motion
if ui.motion then
    config.procGlow = ENUM.PROC_GLOW.BLIZZARD
    config.bar1Buttons, config.bar1ShowEmpty = 6, true
    ui.Paint()
    assert(not ui.motion.armed, "the alert pulse installed a Lua OnUpdate")
    local sample = ui.motion.cooldowns.cooldown
    local first = NS.ActionBarPreview.CooldownSample(ui)
    assert(first and first.filled and sample and sample.cooldown == first.cooldown,
        "no sample cooldown loops on the first button with an action")
    local glowing
    for _, each in ipairs(ui.tiles) do if each.glow and each.glowHit then glowing = each end end
    assert(glowing and glowing.glowHit.scripts.OnClick, "the glowing sample cannot be clicked to select the glow")
end

------------------------------------------------------------------ pass 4: recharge sample
-- Blizzard's chargeCooldown (ActionButtonTemplate.xml) draws the moving edge and no swipe; the bars
-- show its numbers with both number switches on and flash at its end with the ready flash.
local Preview = NS.ActionBarPreview
SwitchBar("bar1")
config.cooldownNumbers, config.rechargeNumbers, config.cooldownReadyFlash = true, true, false
config.bar1Buttons, config.bar1ShowEmpty = 6, true
ui.Paint()
local recharge = assert(Preview.RechargeSample(ui), "no sample recharge on an action bar without a live one")
local charge = recharge.chargeCooldown
assert(recharge ~= Preview.CooldownSample(ui), "the recharge and the cooldown sample share a button")
assert(charge.drawEdge == true and charge.drawSwipe == false, "the recharge is not drawn as Blizzard's: edge, no swipe")
assert(charge.drawBling == false and charge.hideNumbers == false, "the recharge ignores the flash or number settings")
assert(recharge.count:GetText() == "1", "the sample recharge shows no charge count")
local loop = ui.motion.cooldowns.recharge
assert(loop and loop.cooldown == charge and loop.duration > 0 and not ui.motion.armed,
    "the recharge does not loop as an engine swipe on the driver")
assert(recharge.rechargeHit and recharge.rechargeHit:IsShown() and kit.entries[recharge.rechargeHit],
    "the recharge numbers cannot be clicked or dragged")
assert(Preview.Region(ui, "count") == recharge.countHit, "the count does not select the sample's charge count")
config.cooldownReadyFlash, config.rechargeNumbers = true, false
ui.Paint()
assert(charge.drawBling == true and charge.hideNumbers == true and not recharge.rechargeHit:IsShown(),
    "the recharge does not follow the ready flash and recharge numbers switches")
config.rechargeNumbers = true
-- Stance and pet buttons have no charges.
local stanceEmpty = config.bar11ShowEmpty
config.bar11ShowEmpty = true
SwitchBar("bar11")
assert(ui.displayed[1] and ui.displayed[1]:IsShown(), "fixture: the stance bar shows no button")
assert(not Preview.RechargeSample(ui) and not ui.motion.cooldowns.recharge, "a stance button recharges")
config.bar11ShowEmpty = stanceEmpty
SwitchBar("bar1")

------------------------------------------------------------------ pass 4: reduced motion holds the samples
local bridge = Suite.HostBridge
local reducedMotion = bridge.MenuReducedMotion
bridge.MenuReducedMotion = function() return true end
ui.Paint()
local first = Preview.CooldownSample(ui)
assert(charge.paused == true and first.cooldown.paused == true and first.cooldown.cooldown
    and not ui.motion.cooldowns.recharge and not ui.motion.cooldowns.cooldown,
    "reduced motion does not hold the cooldown and recharge samples still")
bridge.MenuReducedMotion = reducedMotion
ui.Paint()
assert(charge.paused == false and first.cooldown.paused == false and ui.motion.cooldowns.recharge
    and ui.motion.cooldowns.cooldown, "the samples did not run again after reduced motion")

------------------------------------------------------------------ a live cooldown on the sample's button
-- The paint reads it into the frame the sample loops on: the sample leaves first, and its loop stays ended.
do
    local cooldown, actions, slot = first.cooldown, F.actionPreview.actions, first.slot
    local before = actions[slot]
    cooldown.GetCooldownTimes = function(self) return 0, rawget(self, "durationObject") and 60000 or 0 end
    cooldown.cooldown = nil
    cooldown.scripts.OnCooldownDone(cooldown)
    assert(cooldown.cooldown and ui.motion.cooldowns.cooldown.cooldown == cooldown, "the running sample does not loop")
    actions[slot] = { icon = 135810, duration = { 60 } }
    ui.Paint()
    assert(rawget(cooldown, "durationObject") == actions[slot].duration and not ui.motion.cooldowns.cooldown,
        "the paint wiped the live cooldown with the old sample")
    cooldown.durationObject = nil
    cooldown.scripts.OnCooldownDone(cooldown)
    assert(not rawget(cooldown, "cooldown"), "the old sample started again when the live cooldown ended")
    actions[slot], cooldown.GetCooldownTimes = before, nil
    ui.Paint()
    assert(cooldown.cooldown and ui.motion.cooldowns.cooldown.cooldown == cooldown, "the sample did not come back")
    local loop = ui.motion.cooldowns.cooldown
    ui.Paint()
    assert(ui.motion.cooldowns.cooldown == loop, "a repaint allocated another loop for the same swipe")
end
------------------------------------------------------------------ pass 4: mouseover fade
-- Visibility.lua: a mouseover bar rests at its fade opacity and ramps to its bar opacity while the
-- pointer is over it. The preview rests as a ghost and names the real opacity in its selection bar;
-- it shows while an element of the bar is selected or dragged.
local VIS, GHOST = ENUM.VISIBILITY, .25
local clock, getTime = 100, GetTime
GetTime = function() return clock end
local over = false
ui.canvas.IsMouseOver = function() return over end
local function Pointer(inside)
    over = inside
    local tile1 = ui.tiles[1]
    tile1.scripts[inside and "OnEnter" or "OnLeave"](tile1)
end
local fadeKeys = { "bar1UseGlobalVisibility", "bar1Visibility", "bar1Alpha", "bar1FadeAlpha", "bar1FadeDuration" }
local fadeBefore = {}
for _, key in ipairs(fadeKeys) do fadeBefore[key] = config[key] end
config.bar1UseGlobalVisibility, config.bar1Visibility = false, VIS.MOUSEOVER
config.bar1Alpha, config.bar1FadeAlpha, config.bar1FadeDuration = 80, 0, .5
assert(Adapter.SelectInPreview("actionBar", "bar1X") and ui.selectedHandle == "canvas", "the whole bar is not selected")
ui.Paint()
local resting = NS.Tr("Mouseover bar: %d%% until you point at it"):format(0)
assert(ui.canvas.alpha == GHOST and ui.selection.hint == resting,
    "a resting mouseover bar is not a ghost named in the selection bar: " .. tostring(ui.canvas.alpha))
Pointer(true)
local fade = ui.fade
assert(ui.canvas.alpha == .8 and fade.ramp.fromAlpha == GHOST and fade.ramp.toAlpha == .8 and fade.ramp.duration == .5
    and ui.motion.groups.fade == fade.group and fade.group.playing, "the bar does not fade in with the pointer")
assert(not ui.motion.armed, "the fade runs Lua per frame")
clock = clock + .25
Pointer(false)
assert(ui.canvas.alpha == GHOST and math.abs(fade.ramp.fromAlpha - (GHOST + .8) / 2) < 1e-6 and fade.ramp.toAlpha == GHOST,
    "the fade out does not start where the fade in stands")
clock = clock + 1
ui.Paint()
assert(ui.canvas.alpha == GHOST, "a repaint showed the resting bar")
-- An element of the bar being edited shows it; a drag too.
assert(Adapter.SelectInPreview("keybind", "bar1KeybindX") and ui.selectedHandle == "key", "the keybind is not selected")
assert(ui.canvas.alpha == .8 and ui.selection.hint == NS.Tr("Mouseover bar: shown while you edit"),
    "the selected keybind fades with its bar")
Adapter.SelectInPreview("actionBar", "bar1X")
assert(ui.canvas.alpha == GHOST, "selecting the whole bar again does not rest it")
kit.opts.drag(ui.tiles[1], "start")
assert(ui.canvas.alpha == .8, "a dragged bar fades")
kit.opts.drag(ui.tiles[1], "stop")
assert(ui.canvas.alpha == GHOST and not ui.frozen, "the bar did not rest after the drag")
-- Reduced motion and a zero fade duration jump.
bridge.MenuReducedMotion = function() return true end
Pointer(true)
assert(ui.canvas.alpha == .8 and not ui.motion.groups.fade, "reduced motion does not snap the fade")
Pointer(false)
bridge.MenuReducedMotion = reducedMotion
config.bar1FadeDuration = 0
Pointer(true)
assert(ui.canvas.alpha == .8 and not ui.motion.groups.fade, "a zero fade duration is not instant")
Pointer(false)
-- Custom conditions reveal on mouseover only with "Reveal on mouseover" (Visibility.lua
-- ApplyBarVisibility); the shared rules count for a bar that follows them; an always shown bar is
-- drawn at its bar opacity and leaves the selection bar's hint alone.
local otherKeys = { "bar1CondMouseover", "bar1CondInstance", "globalVisibility" }
for _, key in ipairs(otherKeys) do fadeKeys[#fadeKeys + 1], fadeBefore[key] = key, config[key] end
config.bar1Visibility, config.bar1CondInstance, config.bar1CondMouseover = VIS.CUSTOM, 2, false
ui.Paint()
assert(ui.canvas.alpha == .8 and rawget(ui.selection, "hint") == nil, "a custom bar without mouseover reveal rests as a ghost")
config.bar1CondMouseover = true
ui.Paint()
assert(ui.canvas.alpha == GHOST, "a custom bar that reveals on mouseover does not rest")
config.bar1Visibility, config.bar1UseGlobalVisibility, config.globalVisibility = VIS.ALWAYS, true, VIS.MOUSEOVER
ui.Paint()
assert(ui.canvas.alpha == GHOST, "a bar on the shared mouseover rule does not rest")
config.bar1UseGlobalVisibility = false
ui.Paint()
assert(ui.canvas.alpha == .8 and rawget(ui.selection, "hint") == nil, "an always shown bar fades or keeps the hint")
for _, key in ipairs(fadeKeys) do config[key] = fadeBefore[key] end
GetTime = getTime
ui.canvas.IsMouseOver = nil
ui.Paint()

------------------------------------------------------------------ a pick on All bars reaches every bar
do
    local record, before = Registry.Setting("globalVisibility"), {}
    local touched = { "globalVisibility" }
    for index = 1, Suite.ActionBarCount do
        touched[#touched + 1] = "bar" .. index .. "Visibility"
        touched[#touched + 1] = "bar" .. index .. "UseGlobalVisibility"
    end
    for _, key in ipairs(touched) do before[key] = config[key] end
    for index = 1, Suite.ActionBarCount do
        config["bar" .. index .. "Visibility"], config["bar" .. index .. "UseGlobalVisibility"] = VIS.MOUSEOVER, false
    end
    config.bar5Visibility, config.globalVisibility = VIS.NEVER, VIS.MOUSEOVER
    NS.MergedRows.Choose("actionbars", { "globalVisibility" }, record, VIS.ALWAYS)
    assert(NS.MergedRows.Selected("actionbars", { "globalVisibility" }, record) == VIS.ALWAYS, "All bars does not show its pick")
    for index = 1, Suite.ActionBarCount do
        local mode = Suite.ActionBarVisibilityMode(config, index)
        assert(mode == (index == 5 and VIS.NEVER or VIS.ALWAYS), "bar " .. index .. " ignores the pick on All bars: " .. tostring(mode))
    end
    assert(config.bar1Visibility == VIS.MOUSEOVER, "a pick on All bars overwrote a bar's own mode")
    assert(config.bar5UseGlobalVisibility == false, "a pick on All bars touched a bar that is off")
    for _, key in ipairs(touched) do config[key] = before[key] end
    ui.Paint()
end

------------------------------------------------------------------ pass 4: Keybind Mode is searchable (F7)
-- The dedicated Keybind Mode button and the pending Reload UI entry in More each have a
-- search target. Keybind Mode is also found by the localized game term.
QUICK_KEYBIND_MODE = "Quick Keybind Mode"
-- MSUF's search provider, as the fixture's own search checks load it (the fixture's host has none at load).
F.M.RegisterSearchProvider = function() return true end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/SearchProvider.lua"))("MSUF_Suite_Options", NS)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Search.lua"))("MSUF_Suite_Options", NS)
local more = NS.Meta("suite_actionbars", "actionbars", "view.more", "ephemeral").controlId
local keybindId = NS.Meta("suite_actionbars", "actionbars", "action.keybindMode", "action").controlId
local function MoreRows()
    local found = {}
    for _, row in ipairs(NS.SearchRows()) do
        if row.controlId == more or row.controlId == keybindId then found[row.label] = row end
    end
    return found
end
local moreRows = MoreRows()
local keybindRow = moreRows[NS.Tr("Keybind Mode")]
assert(keybindRow and keybindRow.controlId == keybindId and keybindRow.pageKey == "suite_actionbars" and keybindRow.kind == "button",
    "MSUF's search does not find Keybind Mode")
local named = false
for _, word in ipairs(keybindRow.keywords) do named = named or word == "Quick Keybind Mode" end
assert(named, "Keybind Mode is not found by the game's name for it")
local state = assert(S.states.actionbars, "fixture: no action bar module state")
assert(state.reloadRequired == nil and not moreRows[NS.Tr("Reload UI")], "Reload UI is offered without a pending reload")
state.reloadRequired = "Reload the UI to finish this change"
assert(MoreRows()[NS.Tr("Reload UI")], "a pending Reload UI is not searchable")
state.reloadRequired = nil
QUICK_KEYBIND_MODE = nil
local page = assert(io.open(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBars.lua", "rb"))
local source = page:read("*a")
page:close()
assert(source:find('P.Meta(PAGE, ID, "action.keybindMode", "action", section)', 1, true),
    "the Keybind Mode button lost its exact search id")
local toolbar = assert(io.open(root .. "/MSUF_Suite_Options/Menu/EditorTopBar.lua", "rb"))
local chrome = toolbar:read("*a")
toolbar:close()
assert(chrome:find('P.Meta(spec.page, spec.module, "view.more", "ephemeral")', 1, true),
    "the shared More button lost the pending Reload UI search target")
------------------------------------------------------------------ pass 4: the flyout launcher's arrow is a click target
-- (P3 open item: a click on the arrow selected Buttons.) The arrow has its own click area: Flyouts.
local flyoutAt = S.ActionBarPreviewFlyout
S.ActionBarPreviewFlyout = function() return "UP", 1 end
ui.flyoutSample = false
ui.Paint()
local launcher = ui.launcherHit
assert(launcher and launcher:IsShown() and ui.launcherArrow:IsShown(), "the flyout launcher's arrow has no click area")
local picked, selectPart = nil, mod.nav.SelectPart
mod.nav.SelectPart = function(part) picked = part return true end
launcher.scripts.OnClick(launcher, "LeftButton")
assert(picked == "flyouts", "a click on the flyout launcher's arrow selects " .. tostring(picked))
mod.nav.SelectPart = selectPart
S.ActionBarPreviewFlyout = flyoutAt
ui.Paint()
assert(not launcher:IsShown(), "the arrow's click area stays without a launcher")

-- The corner map measures a bar before it has any scaled overview boxes.
do
    local saved = {}
    for key, value in pairs({ buttonShape = ENUM.BUTTON_SHAPE.SQUARE, bar1RoundButtons = false, bar1Vertical = false,
        bar1Buttons = 2, bar1Rows = 2, bar1Size = 20, bar1HeightPercent = 50, bar1Spacing = -10,
        bar2RoundButtons = false, bar2Vertical = false, bar2Buttons = 2, bar2Rows = 2, bar2Size = 20,
        bar2HeightPercent = 50, bar2Spacing = -10, bar2UseGlobalVisibility = false, bar2Visibility = ENUM.VISIBILITY.ALWAYS }) do
        saved[key] = { config[key] }
        config[key] = value
    end
    SwitchBar("bar1")
    ui.Paint()
    local map = assert(ui.barMap)
    local box = map.bars[1].screenBox
    local _, _, height, step = Suite.ActionBarButtonMetrics(20, -10, 50, NS.ActionBarPreview.PixelUnit())
    assert(map:IsShown() and box.on and box.h == height + step, "the corner map collapsed overlapping rows")
    local preview, original = NS.ActionBarPreview, NS.ActionBarPreview.PixelUnit
    local reads, pixel = 0, .5
    preview.PixelUnit = function() reads = reads + 1 return pixel end
    local function CheckRows(event, count, expected)
        if event then ui.host.scripts.OnEvent(ui.host, event) end
        ui.Paint()
        assert(reads == count, "bar and corner map must share a pixel sample, got " .. reads .. " reads")
        for i = 1, 2 do
            local row = map.bars[i].screenBox
            assert(row.on and row.h == expected, "wrong corner height for bar " .. i)
        end
    end
    CheckRows("UI_SCALE_CHANGED", 1, 10.5)
    CheckRows("ACTIONBAR_UPDATE_COOLDOWN", 1, 10.5)
    pixel = nil
    CheckRows("DISPLAY_SIZE_CHANGED", 2, 11)
    pixel = .25
    CheckRows(nil, 3, 10.25)
    CheckRows(nil, 3, 10.25)
    ui.host.scripts.OnHide(ui.host)
    pixel = .5
    ui.host.scripts.OnShow(ui.host)
    CheckRows(nil, 4, 10.5)
    preview.PixelUnit = original
    config.bar1Spacing = 2
    ui.Paint()
    assert(box.h == 22, "the corner map kept the overlapping row height")
    SwitchBar("all")
    ui.Paint()
    assert(not map:IsShown(), "the corner map stayed visible on All bars")
    for key, prior in pairs(saved) do config[key] = prior[1] end
    SwitchBar("bar1")
    ui.Paint()
    assert(map:IsShown(), "the corner map stayed hidden on a bar tab")
end

print("Action bar preview editor: handles, exact fields, grips, motion, fade, search and clicks passed")
