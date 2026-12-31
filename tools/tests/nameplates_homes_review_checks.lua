-- Review fixes of the Nameplates homes page, run by suite_nameplates_homes_contract.lua with the page open. Each
-- check was red before its fix:
--   (1) a section's switch writes the shown plate type's setting (sections are new tables per scope);
--   (2) a picker's tiles and ticks are the shown plate type's (the row is cached per scope);
--   (3) each custom aura row's spell list button opens its own row's list;
--   (4) after a reveal into another home the title, the list's marked row and Reset follow the shown home;
--   (5) a section switch on a setting of more choices shows its value, no switch;
--   (6) a section switch that is a part's switch writes it through the part's presence (both of its settings);
--   (7) a picker tick of a part with nothing to write (a gate that does not hold) takes no clicks;
--   (8) a click in the preview on a part opens that part's section;
--   (9) the picker's highlight follows the part in focus at once;
--   (10) an old section id (a link, RevealGroup) opens and returns the section that holds it;
--   (11) a host color row keeps its opacity;
--   (12) a "Show it as" chip and Normal win over the selected part's forced states; the chips wrap in a narrow canvas;
--   (13) a row of a folded section shows a value written while it was folded when it opens again;
--   (14) a picker tick and a section switch wait while the module or a rule keeps their setting from changing;
--   (15) a home's parts on a scope are worked out once (the list repaints ask often).
--   (16) a picked tile whose part is off locks its sections, never the tiles (the other tiles and its tick stay live);
--   (17) a section that leaves the column (another tile picked) repaints its rows when it comes back;
--   (18) the mob color picker sits inside the heading, with named targets and no loose controls;
--   (19) the homes list is headed by the tab, its field says "Find in" it, names bold over muted sub-lines;
--   (20) a part switch's undo step names the plate kind and the part;
--   (21) Fit fills a wide preview with the whole plate (at most 300%); a zoom set by hand stays on a home pick;
--   (22) under the Whole nameplate the strip names it, never "No element selected".
local c = ...
local P, mod, ui, Check, ID, mw = c.P, c.mod, c.ui, c.Check, c.ID, c.mw
local Nav, AllSettings, Registry, Rows, homes = mod.nav, mod.allSettings, mod.registry, mod.rows, mod.homes
local inspector = ui.inspector
local function Current() return AllSettings.Current(ui) end
local function Press(button) button:GetScript("OnClick")(button, "LeftButton") end
local function OpenSections(home)
    local open = {}
    for _, section in ipairs(home.sections) do open[section.id] = true end
    AllSettings.State().open[home.panel.key] = open
end
local function Section(partKey, scope, name)
    Nav.SelectPart(partKey, { kind = scope, tab = "all" })
    local panel = Current()
    return panel and panel.groups[name], panel
end

-- (1)
Section("name", "enemy", "Level")
local level = Section("name", "neutral", "Level")
if Check(level and level.header.homeSwitch and level.header.homeSwitch:IsShown(), "(1) Name has no Level switch on neutral plates") then
    local before, other = P.Get(ID, "neutralLevelEnabled"), P.Get(ID, "enemyLevelEnabled")
    Press(level.header.homeSwitch)
    Check(P.Get(ID, "neutralLevelEnabled") ~= before and P.Get(ID, "enemyLevelEnabled") == other,
        "(1) the neutral Level switch did not write neutralLevelEnabled alone")
    P.Set(ID, "neutralLevelEnabled", before)
end

-- (2), (9)
local raidPart = Registry.Part("raidIcon")
local iconsHome = homes.HomeOf(raidPart)
local function Tiles(partKey, scope)
    Nav.SelectPart(partKey, { kind = scope, tab = "all" })
    local group = Current().groups.picker
    local row = group and group.shown and group.shown[1]
    return row and row.widgets or {}
end
Tiles("raidIcon", "enemy")
local tiles, want, got = Tiles("raidIcon", "friendly"), {}, {}
for _, part in ipairs(homes.PartsOn(iconsHome, "friendly")) do
    if homes.HomeOf(part) == iconsHome then want[#want + 1] = part.key end
end
for _, tile in ipairs(tiles) do got[#got + 1] = tile.part.key end
Check(#got > 0 and table.concat(got, " ") == table.concat(want, " "), "(2) friendly Icons and texts tiles: " .. table.concat(got, " "))
local raid
for _, tile in ipairs(tiles) do if tile.part == raidPart then raid = tile end end
local friendlyKey = Rows.Presence(raidPart, "friendly")[1]
local enemyKey = Rows.Presence(raidPart, "enemy")[1]
if Check(raid and friendlyKey and enemyKey and friendlyKey ~= enemyKey, "(2) no raid icon tile with a friendly switch") then
    local before, other = P.Get(ID, friendlyKey), P.Get(ID, enemyKey)
    Press(raid.tick)
    Check(P.Get(ID, friendlyKey) ~= before and P.Get(ID, enemyKey) == other, "(2) the friendly raid icon tick did not write " .. friendlyKey)
    P.Set(ID, friendlyKey, before)
end
local function Fill(tile) return (tile.fill.colorTexture or {})[4] end
local picked
tiles = Tiles("raidIcon", "enemy")
for _, tile in ipairs(tiles) do if tile.part ~= raidPart then picked = picked or tile end end
if Check(picked, "(9) Icons and texts has one tile") then
    Nav.SelectPart(picked.part.key, { kind = "enemy", tab = "all" })
    for _, tile in ipairs(tiles) do
        Check(Fill(tile) == (tile == picked and 0.22 or 0), "(9) the highlight on " .. tile.part.key .. " did not follow the pick")
    end
end

-- Aura tabs show the main switch and only navigate, including when a shared text row was revealed.
do
    local control, normal
    for _, tile in ipairs(Tiles("auras", "enemy")) do
        local key = tile.part.key
        Check(key ~= "auraCountdown" and key ~= "auraStacks", "shared aura text got its own tab")
        local _, on, mixed = Rows.Presence(tile.part, "enemy")
        Check(not tile.tick and tile.auraOn == (on == true) and tile.auraHole and tile.auraHole:IsShown() == (not on or mixed == true),
            "wrong aura status on " .. key)
        if key == "controlAura" then control = tile elseif key == "auras" then normal = tile end
    end
    if Check(control and normal, "missing control or debuff tab") then
        local before = select(2, Rows.Presence(control.part, "enemy"))
        Press(control)
        Check(mod.inspector.Part(ui) == control.part and before == select(2, Rows.Presence(control.part, "enemy")),
            "selecting the control tab wrote its switch")
        local selected
        for _, tile in ipairs(Tiles("auraCountdown", "enemy")) do
            if tile.auraFocused then selected = tile.part.key end
        end
        Check(selected == "auras", "countdown lost its Debuffs tab")
    end
end

-- (7) Give the raid icon a closed gate for this check.
local raidSetting = Registry.Setting(enemyKey)
local previousGate = raidSetting.gate
raidSetting.gate = "enabled=false"
local idle = 0
for _, scope in ipairs(Registry.KINDS) do
    for _, tile in ipairs(Tiles("raidIcon", scope)) do
        local keys = Rows.Presence(tile.part, scope)
        if #keys == 0 and tile.tick:IsShown() then
            idle = idle + 1
            Check(tile.tick.enabled == false, ("(7) %s %s: a tick with nothing to write takes clicks"):format(scope, tile.part.key))
        end
    end
end
raidSetting.gate = previousGate
Check(idle > 0, "(7) no picker tick waits for a gate in this world")

-- (3)
OpenSections(homes.HomeOf(Registry.Part("CustomOne")))
local function OverlayRow(partKey)
    Nav.SelectPart(partKey, { kind = "enemy", tab = "all" })
    for _, group in ipairs(Current().order) do
        for _, row in ipairs(group.shown or {}) do
            if row.spec.overlay and row.spec.part and row.spec.part.key == partKey then return row end
        end
    end
end
local one, two = OverlayRow("CustomOne"), OverlayRow("CustomTwo")
if Check(one and two and one ~= two, "(3) the custom aura rows have no spell list button of their own") then
    Press(two.overlayButton)
    local open = mod.overlay.Current()
    Check(open and open.part.key == "CustomTwo", "(3) the second custom row opened the list of " .. tostring(open and open.part.key))
    mod.overlay.Close()
end

-- (4)
local guest, guestHome
for _, home in ipairs(homes.List()) do
    for _, group in ipairs(home.picker and {} or homes.Sections(home.panel, "enemy", Rows.SuiteFont())) do
        for _, key in ipairs(group.keys) do
            local owner, rule = Registry.HomeOf(key), Rows.Rule(key)
            if not guest and owner and homes.HomeOf(owner) ~= home and rule and type(rule.default) == "boolean" then
                guest, guestHome = key, home
            end
        end
    end
end
if Check(guest, "(4) no setting placed in another home") then
    local before = P.Get(ID, guest)
    P.Set(ID, guest, not Rows.LookValue(guest))
    Check(Rows.Changed(guest), "(4) " .. guest .. " does not count as changed")
    Check(Nav.Reveal(guest, { kind = "enemy", quiet = true }) and Current().part.home == guestHome, "(4) " .. guest .. " is not revealed in its home")
    Check(inspector.crumbLabel == guestHome.label, "(4) the column is titled " .. tostring(inspector.crumbLabel))
    local marked = ui.elementPanel.model.Current(ui)
    Check(marked and marked.home == guestHome, "(4) the list marks " .. tostring(marked and marked.home.key))
    local confirm, asked = P.Confirm, nil
    P.Confirm = function(_, text, accept) asked = { text = text, accept = accept } end
    Press(inspector.statusReset)
    P.Confirm = confirm
    if Check(asked and asked.text:find(guestHome.label, 1, true), "(4) Reset does not ask for the shown home") then
        asked.accept()
        Check(not Rows.Changed(guest), "(4) Reset did not reset " .. guest)
    end
    P.Set(ID, guest, before)
end

-- (5), (6)
local dim = Section("targetBorder", "enemy", "Dim the others")
local dimKey = dim and dim.registry.switchKey
if Check(dimKey and type(Rows.Rule(dimKey).default) ~= "boolean", "(5) Dim the others has no setting of more choices") then
    Check(not (dim.header.homeSwitch and dim.header.homeSwitch:IsShown()), "(5) Dim the others shows an on/off switch")
    Check(dim.count:GetText() == Rows.Format(dimKey), "(5) Dim the others does not show its value: " .. tostring(dim.count:GetText()))
end
local arrows = Section("target", "friendly", "Target arrows")
Check(mod.homes.HomeOf(Registry.Part("target")) ~= mod.homes.HomeOf(Registry.Part("focusMarker")),
    "Target arrows and Focus marker still occupy the same page")
local arrowPart = arrows and arrows.registry.switchKey and Registry.PartOf(arrows.registry.switchKey)
if Check(arrowPart and arrows.header.homeSwitch, "(6) Target arrows has no switch on friendly plates") then
    Rows.SetPresence(arrowPart, "friendly", false)
    local hide = "friendlyTargetHideFriendly"
    local hidden = P.Get(ID, hide)
    if hidden ~= nil then P.Set(ID, hide, true) end
    Nav.SelectPart("target", { kind = "friendly", tab = "all" })
    Press(arrows.header.homeSwitch)
    Check(select(2, Rows.Presence(arrowPart, "friendly")) == true, "(6) the Target arrows switch did not turn the arrows on")
    if hidden ~= nil then P.Set(ID, hide, hidden) end
end

-- (8) a casting sample draws the castbar's parts (spell icon, cast time, spell name: sections that fold)
local opened = 0
Nav.SelectPart("plate", { kind = "enemy", tab = "all" })
P.NameplatesEditorTools.SetSample(ui, "castingSample", true)
for _, handle in ipairs(ui.handles or {}) do
    local def = handle:IsVisible() and ui:CanMoveHandle(handle) and P.NameplatesElements.ForHandle(handle)
    local part = def and def.key ~= "plate" and Registry.Part(def.key)
    local home = part and homes.HomeOf(part)
    if home then
        Nav.SelectPart("plate", { kind = "enemy", tab = "all" })
        AllSettings.State().open[home.panel.key] = nil
        handle:GetScript("OnClick")(handle, "LeftButton")
        mw:RunTimers(50)
        local panel, first = Current(), nil
        for _, group in ipairs(panel and panel.order or {}) do
            for _, spec in ipairs(group.plan) do
                if not first and spec.part == part and not spec.note then first = group end
            end
        end
        if first and first.style == "fold" then
            opened = opened + 1
            Check(first.open, "(8) a preview click on " .. part.key .. " left its section " .. first.registry.id .. " folded")
        end
    end
end
Check(opened > 0, "(8) no preview click on a part whose section folds")

-- (10)
Nav.SelectPart("cast", { kind = "enemy", tab = "all" })
local interrupt = AllSettings.RevealGroup(ui, "interrupt")
Check(interrupt and interrupt.open and interrupt.registry.id == "Interrupted", "(10) the old section interrupt did not open Interrupted")

-- (23) A change in content height can precede OnScrollRangeChanged. The first wheel tick must already
-- see the new limits. The host mock has no native scroll notifications, so deliver the offset explicitly.
do
    local holder, theme = inspector.allHolder, P.M.Theme
    local clip, reduced, motion = holder.clip, theme.ReducedMotionEnabled, P.Suite.HostBridge.MenuReducedMotion
    local oldHeight = clip:GetHeight()
    local key, shared = "enemyInterruptFeedbackEnabled", "enemyInterruptFeedbackShared"
    local wasOn, wasShared = P.Get(ID, key), P.Get(ID, shared)
    theme.ReducedMotionEnabled = function() return true end
    P.Suite.HostBridge.MenuReducedMotion = theme.ReducedMotionEnabled
    P.Set(ID, key, false)
    P.Set(ID, shared, true)
    local group = Section("cast", "enemy", "Interrupted")
    if group.open then Press(group.header) end
    -- Establish a zero range, then shrink the viewport and lay out without an intervening native notification.
    clip:SetHeight(holder.contentHeight + 10)
    P.BasicsPanel.Scroll(holder, 0)
    clip:SetHeight(310)
    AllSettings.Layout(ui, Current())
    local function Wheel(frame, delta)
        frame:GetScript("OnMouseWheel")(frame, delta)
        clip:GetScript("OnVerticalScroll")(clip, clip:GetVerticalScroll())
        return holder.offset
    end
    local bottom = holder.contentHeight - clip:GetHeight()
    Check(bottom > 0 and Wheel(clip, -100) == bottom, "(23) folded castbar did not scroll to Spell icon")
    Press(group.header)
    Check(group.open and Wheel(holder.content, -100) == holder.contentHeight - clip:GetHeight() and holder.offset > bottom,
        "(23) opened Interrupted did not extend the wheel range")
    Check(Wheel(clip, 100) == 0, "(23) cannot scroll back to the top")
    local duration = Current().rowByKey.enemyInterruptFeedbackDuration
    local base = duration.height
    for _, row in ipairs(group.shown) do
        Check(not (row.needsLink and row.needsLink:IsShown() and row.needsLink.needKey == key),
            "(23) repeated the visible Interrupted switch on " .. tostring(row.keys[1]))
    end
    P.Set(ID, key, true)
    AllSettings.Refresh(ui)
    local link = duration.needsLink
    local nextRow = Current().rowByKey.enemyInterruptFeedbackFlash
    Check(link and link:IsShown() and link.needKey == shared and link:GetPoint(1) == "BOTTOMLEFT" and
        duration.height >= base + link:GetHeight() and nextRow.top >= duration.top + duration.height,
        "(23) the shared duration link overlaps the slider, lockout note or next row")
    P.Set(ID, shared, false)
    AllSettings.Refresh(ui)
    Check(duration.height == base and not (link and link:IsShown()) and nextRow.top == duration.top + base,
        "(23) enabling duration left an empty link line")
    P.Set(ID, shared, wasShared)
    P.Set(ID, key, wasOn)
    clip:SetHeight(oldHeight)
    theme.ReducedMotionEnabled, P.Suite.HostBridge.MenuReducedMotion = reduced, motion
end

-- (11)
local hostColor, plainRows, got, wrote = mod.adapter.HostColor, Rows.PlainRows, nil, nil
mod.adapter.HostColor = function()
    return { label = "Glow", hasOpacity = true, get = function() return 1, 0, 0, 0.5 end, getOpacity = function() return 0.5 end,
        set = function(...) wrote = { ... } end }
end
Rows.PlainRows = function(_, _, list) got = list[1] return 0 end
Rows.EDITORS.homeColor({}, {}, { keys = { "hostGlow" }, record = { color = true } })
Rows.PlainRows = plainRows
if Check(got and got.hasOpacity and got.getOpacity() == 0.5, "(11) a host color row lost its opacity") then
    got.set(1, 0, 0, 0.25)
    Check(wrote and wrote[4] == 0.25, "(11) a host color row does not write the opacity")
end
mod.adapter.HostColor = hostColor

-- (12)
local Tools, State = P.NameplatesEditorTools, P.NameplatesPreviewState
local function Chip(key)
    for _, button in ipairs(ui.showAs.chips) do if button.chip.key == key then return button end end
end
Nav.SelectPart("target", { kind = "enemy", tab = "all" })
ui:Paint()
Check(State.Get(ui, "target"), "(12) Target arrows do not draw the plate as the target")
Press(Chip("showTarget"))
Check(not State.Get(ui, "target") and not Tools.SampleActive(ui, "targetSample"), "(12) My target did not turn the target off")
Nav.SelectPart("mouseoverBorder", { kind = "enemy", tab = "all" })
ui.opacitySample = true
ui:Paint()
Press(Chip("showNormal"))
Check(not State.Get(ui, "mouseover") and not State.Get(ui, "ooc") and not State.Get(ui, "target"), "(12) Normal kept a forced state")
local width = ui.canvas:GetWidth()
ui.canvas:SetWidth(312)
Tools.RefreshShowAs(ui)
for _, button in ipairs(ui.showAs.chips) do
    if button:IsShown() then
        local _, _, _, x = button:GetPoint(1)
        Check(x + button:GetWidth() <= 312 - 8, "(12) the chip " .. button.chip.key .. " runs past a narrow canvas")
    end
end
ui.canvas:SetWidth(width)
Tools.RefreshShowAs(ui)
Nav.SelectPart("plate", { kind = "enemy", tab = "all" })

-- Health overrides stay editable on a native plate. Exercise the real shortcut,
-- both preview states and the one-step copy without changing the other look.
do
    local saved = {}
    local function Save(scope, keys)
        for key in keys:gmatch("%S+") do saved[scope .. key] = P.Get(ID, scope .. key) end
    end
    for _, scope in ipairs({ "enemy", "neutral" }) do
        Save(scope, "BaseFillEnabled BaseFillColor AggroFillEnabled AggroFillColor AggroPulse Look RoleColors UnitFrameColors")
    end
    local function Row(group, editor, key)
        for _, row in ipairs(group and group.shown or {}) do
            if row.spec.editor == editor and (not key or row.keys[1] == key) then return row end
        end
    end
    local function TestSwatch(row, key)
        local open, targets = P.W.OpenContextColors
        P.W.OpenContextColors = function(_, _, choices) targets = choices end
        local swatch = row and row.widgets[2]
        if swatch then Press(swatch) end
        P.W.OpenContextColors = open
        local target = targets and targets[1]
        if not Check(swatch and swatch:IsVisible() and swatch:GetParent() == row.frame and target and #targets == 1
            and target.settingKey == "msufsuite.nameplates." .. key, "wrong or missing switch swatch for " .. key) then return end
        local before, on = P.Get(ID, key), P.Get(ID, row.keys[1])
        local savedColor = target.captureState()
        target.set(0, 1, 0)
        Check(P.Get(ID, key) == "00ff00" and P.Get(ID, row.keys[1]) == on, "swatch changed visibility or missed " .. key)
        target.restoreState(savedColor)
        Check(P.Get(ID, key) == before and P.Get(ID, row.keys[1]) == on, "cancel failed for " .. key)
    end
    local function Enable(row)
        local box = row.widgets[1]
        Check(box:IsEnabled() and row.widgets[2]:IsEnabled(), "health control blocked by color by type")
        box:SetChecked(true)
        Press(box)
        Check(P.Get(ID, row.keys[1]) == true, "failed to enable " .. row.keys[1])
    end
    P.SetMany(ID, { enemyLook = 2, enemyRoleColors = false, enemyBaseFillEnabled = false,
        enemyAggroFillEnabled = false, enemyAggroPulse = false, neutralLook = 3, neutralRoleColors = true, neutralUnitFrameColors = true })
    local colors = Section("health", "enemy", "Color")
    local base = Row(colors, "healthTint", "enemyBaseFillEnabled")
    local link = Row(colors, "aggroLink")
    if Check(base and base.keys[2] == "enemyBaseFillColor" and link and link.widgets[1], "Health bar > Color needs the base switch, color and aggro link") then
        TestSwatch(base, "enemyBaseFillColor")
        Enable(base)
        Press(link.widgets[1])
        local group = Current().groups["Health bar"]
        local aggro = Row(group, "healthTint", "enemyAggroFillEnabled")
        local pulse = Row(group, "aggroPulse")
        if Check(aggro and pulse and not Row(group, "healthTint", "enemyBaseFillEnabled"), "Threat should open with aggro color and flash only") then
            Enable(aggro)
            TestSwatch(aggro, "enemyAggroFillColor")
            Enable(pulse)
            Check(P.Get(ID, "enemyLook") == 2 and P.Get(ID, "enemyRoleColors") == false, "simple threat changed the look")
            local s = ui.samplesByPrefix.enemy
            Press(Chip("showNormal"))
            ui:Paint()
            Check(s.healthFillColor == "ffff00", "normal sample is not yellow")
            Press(Chip("showAggro"))
            ui:Paint()
            Check(s.healthFillColor == "ff0000" and s.healthPulse and s.healthPulse:IsShown(), "aggro sample is not red and pulsing")
            P.SetMany(ID, { enemyBaseFillColor = "efab31", enemyAggroFillColor = "bb0022" })
            Press(pulse.widgets[2])
            Check(P.Get(ID, "neutralBaseFillEnabled") and P.Get(ID, "neutralBaseFillColor") == "efab31"
                and P.Get(ID, "neutralAggroFillEnabled") and P.Get(ID, "neutralAggroFillColor") == "bb0022"
                and P.Get(ID, "neutralAggroPulse") and P.Get(ID, "neutralLook") == 3 and P.Get(ID, "neutralUnitFrameColors"),
                "copy did not transfer just the rule to Neutral")
            local normal = Section("health", "neutral", "Color")
            local neutralBase = Row(normal, "healthTint", "neutralBaseFillEnabled")
            Check(neutralBase and neutralBase.keys[2] == "neutralBaseFillColor" and neutralBase.widgets[1]:IsEnabled()
                and neutralBase.widgets[2]:IsEnabled(), "Neutral needs its own base swatch in Health bar > Color")
            TestSwatch(neutralBase, "neutralBaseFillColor")
            local shortcut = Row(normal, "aggroLink")
            if Check(shortcut, "Neutral has no aggro link") then Press(shortcut.widgets[1]) end
            local neutral = Current().groups["Health bar"]
            Check(Row(neutral, "healthTint", "neutralAggroFillEnabled") and not Row(neutral, "healthTint", "neutralBaseFillEnabled"),
                "Neutral link did not open its own aggro settings")
            TestSwatch(Row(neutral, "healthTint", "neutralAggroFillEnabled"), "neutralAggroFillColor")
            Press(Chip("showNormal"))
            ui:Paint()
            Check(s.healthFillColor == "efab31" and not s.healthPulse:IsShown() and ui.previewRole == 8,
                "neutral sample kept enemy aggro or lost the neutral role")
            if Check(Chip("showAggro"):IsShown(), "neutral has no aggro preview") then
                Press(Chip("showAggro"))
                ui:Paint()
                Check(s.healthFillColor == "bb0022" and s.healthPulse:IsShown(), "neutral aggro preview ignored its own rule")
            end
        end
    end
    P.SetMany(ID, saved)
    Nav.SelectPart("plate", { kind = "enemy", tab = "all" })
end

-- (13)
local function Checkbox(row)
    for _, widget in ipairs(row.widgets) do if widget.GetChecked then return widget end end
end
local reopened = false
Nav.SelectPart("name", { kind = "enemy", tab = "all" })
for _, group in ipairs(Current().order) do
    if not reopened and group.style == "fold" then
        if not group.open then group.header:Click("LeftButton") end
        for _, row in ipairs(group.shown or {}) do
            local box, key = Checkbox(row), row.keys[1]
            local rule = key and Rows.Rule(key)
            if not reopened and box and rule and type(rule.default) == "boolean" and #row.keys == 1 then
                reopened = true
                local before = P.Get(ID, key) == true
                group.header:Click("LeftButton")
                P.Set(ID, key, not before)
                group.header:Click("LeftButton")
                Check((box:GetChecked() == true) == (not before), "(13) " .. key .. ": its row shows the value from before it folded")
                P.Set(ID, key, before)
            end
        end
    end
end
Check(reopened, "(13) no switch row in a folding section of Name")

-- (14)
local ruleEnabled = P.RuleEnabled
P.RuleEnabled = function() return false, "Off" end
local lockedRaid
for _, tile in ipairs(Tiles("raidIcon", "enemy")) do if tile.part == raidPart then lockedRaid = tile end end
local lockedLevel = Section("name", "enemy", "Level")
P.RuleEnabled = ruleEnabled
Check(lockedRaid and lockedRaid.tick.enabled == false, "(14) the raid icon tick takes clicks while its setting is locked")
Check(lockedLevel and lockedLevel.header.homeSwitch.enabled == false, "(14) the Level switch takes clicks while its setting is locked")
Tiles("raidIcon", "enemy")

-- (15)
Check(homes.PartsOn(iconsHome, "enemy") == homes.PartsOn(iconsHome, "enemy"), "(15) a home's parts are worked out on every call")

-- (16) a picked tile whose part is off: its sections dim and take no clicks, the tiles above stay live
local _, raidOn = Rows.Presence(raidPart, "enemy")
Rows.SetPresence(raidPart, "enemy", false)
Nav.SelectPart("raidIcon", { kind = "enemy", tab = "all" })
mod.inspector.Refresh(ui, true)
local offPanel = Current()
local pickerGroup, placeGroup = offPanel.groups.picker, offPanel.groups.Place
Check(not inspector.offCover:IsShown() and inspector.allHolder:GetAlpha() == 1 and pickerGroup and pickerGroup.frame:GetAlpha() == 1,
    "(16) the off cover lies over the picker's tiles")
Check(placeGroup and placeGroup.offCover and placeGroup.offCover:IsShown() and placeGroup.frame:GetAlpha() < 1,
    "(16) the off part's sections below the tiles take clicks")
Rows.SetPresence(raidPart, "enemy", raidOn == true)
mod.inspector.Refresh(ui, true)
Check(not (placeGroup and placeGroup.offCover and placeGroup.offCover:IsShown()) and placeGroup.frame:GetAlpha() == 1,
    "(16) the sections stay locked after the part is on again")

-- (17) a section that left the column (another tile picked) repaints its rows when it comes back
local refreshed, refresh = {}, Rows.Refresh
Nav.SelectPart("raidIcon", { kind = "enemy", tab = "all" })
local placeRows = Current().groups.Place and Current().groups.Place.shown or {}
-- The column's own layouts alone (the shown panel, no page refresh): the returning section repaints its kept rows.
AllSettings.Show(ui, raidPart, "enemy")
AllSettings.Show(ui, Registry.Part("classification"), "enemy")
Check(not (Current().groups.Place and Current().groups.Place.frame:IsShown()), "(17) the raid icon's Place shows for the elite icon")
Rows.Refresh = function(row, ...) refreshed[row] = true return refresh(row, ...) end
AllSettings.Show(ui, raidPart, "enemy")
Rows.Refresh = refresh
Check(placeRows[1] and refreshed[placeRows[1]], "(17) a row of a section that comes back keeps the value from before it left")
Nav.SelectPart("plate", { kind = "enemy", tab = "all" })

-- (18) the mob color swatches: a swatch with its name after it on one line, inside the tiles' edge, no needs note on them
OpenSections(homes.HomeOf(Registry.Part("health")))
local colorGroup = Section("health", "enemy", "Color")
local dots = colorGroup and colorGroup.header.colorDots
if Check(dots and dots:IsVisible(), "(18) no mob color dots") then
    local open, picked = P.W.OpenContextColors
    P.W.OpenContextColors = function(_, _, targets) picked = targets end
    Press(dots)
    Check(picked and #picked == 6, "(18) incomplete mob picker")
    for i, target in ipairs(picked or {}) do
        Check(target.label and target.label ~= "" and target.settingKey == "msufsuite.nameplates." .. colorGroup.registry.dotColors.keys[i],
            "(18) missing label or wrong color order")
    end
    for _, row in ipairs(colorGroup.shown) do
        Check(row.spec.editor ~= "homeSwatches" and row.spec.editor ~= "homeColor", "(18) loose swatch row")
    end
    local enabled = P.RuleEnabled
    P.RuleEnabled = function() return false, "Off", "enemyRoleColors" end
    P.EditorHomesList.PaintColors(mod, colorGroup)
    picked = nil
    Press(dots)
    Check(dots.greyed and dots.reason == "Off" and not picked, "(18) inactive dots opened")
    P.RuleEnabled, P.W.OpenContextColors = enabled, open
    P.EditorHomesList.PaintColors(mod, colorGroup)
end

-- (19) the homes list: the heading names the tab, the field "Find in" it, bold names over muted sub-lines
local list = ui.elementPanel
if P.ElementList.BuildRest(list) then P.ElementList.Layout(list) end
P.ElementList.Layout(list)
Check(list.title:GetText() == "Enemy" and list.find.hint:GetText() == "Find in Enemy" and not list.summary:IsShown(),
    "(19) the list is headed " .. tostring(list.title:GetText()) .. " / " .. tostring(list.find.hint:GetText()))
local subs = 0
for _, row in ipairs(list.rows) do
    if row.sub then
        subs = subs + 1
        local r, g, b = row.sub:GetTextColor()
        local muted = P.T.colors.muted
        Check(r == muted[1] and g == muted[2] and b == muted[3] and row.text._msuf2FontRole == (P.T.editorType and "editorLabel" or "card"),
            "(19) " .. tostring(row.label) .. ": its name is not bold or its sub-line not muted")
    end
end
Check(subs > 0, "(19) no home row has a sub-line")

-- (20) a part switch is one undo step named after the plate kind and the part, not "Nameplates settings"
local withHistory, stepLabel = P.WithHistory, nil
P.WithHistory = function(label, ...)
    stepLabel = stepLabel or label
    return withHistory(label, ...)
end
local namePart = Registry.Part("name")
local _, nameOn = Rows.Presence(namePart, "enemy")
Rows.SetPresence(namePart, "enemy", not nameOn)
P.WithHistory = withHistory
Rows.SetPresence(namePart, "enemy", nameOn == true)
local wanted = ("Enemy, %s: %s"):format(Registry.Label(namePart, "enemy") or namePart.label, nameOn and "Off" or "On")
Check(stepLabel == wanted, "(20) the Name switch's undo step is " .. tostring(stepLabel))

-- (21) Fit fills a wide preview with the whole plate, at most 300%; a zoom set by hand stays on a home pick
local Layout = P.NameplatesPreviewLayout
Nav.SelectPart("plate", { kind = "enemy", view = true })
local canvasW, canvasH = ui.canvas:GetWidth(), ui.canvas:GetHeight()
ui.canvas:SetSize(canvasW * 2, canvasH * 2)
Layout.Fit(ui)
local wide = ui.zoom
ui.canvas:SetSize(canvasW * 40, canvasH * 40)
Layout.Fit(ui)
Check(ui.fitMode and wide > 1 and ui.zoom == 3, ("(21) Fit does not fill a wide preview: %s, at most %s"):format(tostring(wide), tostring(ui.zoom)))
ui.canvas:SetSize(canvasW, canvasH)
Layout.SetZoom(ui, 1.5)
Nav.SelectPart("health", { kind = "enemy", view = true })
Check(ui.zoom == 1.5, "(21) a home pick undid a zoom set by hand: " .. tostring(ui.zoom))
Layout.Fit(ui)

-- (22) under the Whole nameplate the strip names it (the canvas hint says to click a part), never "No element selected"
local SB = P.M.PreviewSelectionBar
if SB and SB.NamePart and ui.selection then
    Nav.SelectPart("plate", { kind = "enemy", view = true })
    Check(ui.selection.label:GetText() == "Whole nameplate" and ui.partHint:IsShown(),
        "(22) the strip under the Whole nameplate says " .. tostring(ui.selection.label:GetText()))
    Nav.SelectPart("health", { kind = "enemy", view = true })
    Check(ui.selection.label:GetText() ~= "Whole nameplate", "(22) the strip kept the Whole nameplate on the health bar")
end
