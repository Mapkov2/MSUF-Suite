-- The 3x3 anchor grid (MSUF_Suite_Options/Menu/AnchorGrid.lua and
-- AnchorGridWidget.lua) on MSUF 7.0's real Menu2, Retail and WoW Forever:
--   1. every catalog choice rule maps to the grid exactly as its runtime
--      decodes the stored index (counts pinned: a new anchor rule is classified
--      on purpose);
--   2. P.RuleRow marks anchor rows without touching kind, values, get or set;
--   3. Buff Reminders "Position": cells, paint, one undo step per click, no
--      write for the current value, two grids on one line;
--   4. extra options as chips (Minimap text anchors), inspector copies;
--   5. a leading "Default" chip and the side stack (Action bars text);
--   6. gates: module off (cells and a chip, with their reason), combat, a
--      single unavailable choice (a cell; item 4 covers a chip);
--   7. search record, exact jump and the collapsed summary;
--   8. cost: no texture write on an unchanged refresh, at most two cells per
--      selection, palette repaints visible grids now and hidden ones on show;
--   9. a Menu2 without the needed exports keeps the dropdown;
--  10. a Nameplates All settings row and its reset.
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local env, M, world, mw, P, MenuWorld = F.env, F.M, F.world, F.mw, F.P, F.MenuWorld
local flavor = arg[2] or "Mainline"
local Suite, Grid, HM, W, Tr = P.Suite, P.AnchorGrid, P.HM, M.Widgets, P.Tr
local LABELS, POINTS = Suite.AnchorLabels, Suite.AnchorPoints
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end

-- Buff Reminders' page needs the client's scroll template parts and a sample;
-- the Action bars preview its cooldown methods.
local methods = world.widgets.Methods
methods.SetMotionScriptsWhileDisabled = function(self, active) self.hoverDisabled = active end
methods.SetMaxBytes = function(self, value) self.maxBytes = value end
methods.SetDrawBling = methods.SetDrawBling or function() end
methods.SetSwipeColor = methods.SetSwipeColor or function() end
methods.GetCountdownFontString = methods.GetCountdownFontString or function(self)
    if not self.countdownFont then self.countdownFont = self:CreateFontString(nil, "OVERLAY") end
    return self.countdownFont
end
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if template == "ScrollFrameTemplate" then
        frame.ScrollBar = createFrame("Frame", nil, frame)
        frame.ScrollBar.SetHideIfUnscrollable = function() end
    end
    return frame
end
P.S.BuffRemindersDrawPreview = function(stage)
    stage:SetSize(72, 94)
    return 72, 94, 1
end
P.S.BuffRemindersReleasePreview = function() end

-- A tooltip that records its lines.
local tip = { lines = {} }
setmetatable(tip, { __index = function() return function() end end })
function tip:SetOwner(owner) self.owner, self.lines, self.shown = owner, {}, false end
function tip:SetText(text) self.lines = { text } end
function tip:AddLine(text) self.lines[#self.lines + 1] = text end
function tip:Show() self.shown = true end
function tip:Hide() self.shown, self.owner = false, nil end
function tip:IsOwned(frame) return self.owner == frame end
function tip:IsShown() return self.shown == true end
env.GameTooltip = tip

local function Find(frame, key, out)
    out = out or {}
    local meta = HM.GetControlSearchMeta(frame)
    if meta and meta.settingKey == key then out[#out + 1] = frame end
    for _, child in ipairs({ frame:GetChildren() }) do Find(child, key, out) end
    return out
end
local function Holder(key)
    for _, frame in ipairs(Find(env.UIParent, key)) do
        if frame.cells then return frame end
    end
    -- The editor shell's rows carry no control metadata: the row of the open settings column holds the grid.
    local mod, name = P.EditorRegistry.Module("buffReminders"), key:match("^msufsuite%.buffReminders%.(.+)$")
    local current = name and mod.nav.ui and mod.allSettings.Current(mod.nav.ui)
    local row = current and current.rowByKey[name]
    local grid = row and row.widgets[1]
    if grid and grid.cells then return grid end
end
local function Click(button)
    MenuWorld.FireScript(button, "OnClick", "LeftButton")
    mw:RunTimers(1000)
end
local function TitleXY(widget)
    local title = assert(HM.GetControlTitle(widget) or HM.GetControlLabel(widget), "control without a title")
    local _, _, _, x, y = title:GetPoint(1)
    return x, y
end
local function Color(name) return M.Theme.colors[name] end
local function SameRGB(color, r, g, b)
    return math.abs(color[1] - r) < 1e-6 and math.abs(color[2] - g) < 1e-6 and math.abs(color[3] - b) < 1e-6
end

------------------------------------------------------------------ 1. mapping
do
    local INDEX = {}
    for index, point in ipairs(POINTS) do INDEX[point] = index end
    -- A frozen copy of SCREEN_POINTS (MSUF_Suite_BuffReminders/Visuals.lua:216).
    local SCREEN_POINTS = { "CENTER", "TOP", "TOPLEFT", "TOPRIGHT", "LEFT", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" }
    local style, textAnchor, extensions = Suite.NameplateStyle, Suite.MinimapTextAnchor, Suite.NameplateExtensions
    local function Same(choices, offset)
        for index = 1, #LABELS do
            if choices[index + offset] ~= LABELS[index] then return false end
        end
        return true
    end
    -- The shape and the runtime decoder of a rule (value -> point name).
    local function Oracle(id, rule)
        local choices = rule.choices
        if #choices == 9 and Same(choices, 0) then return "A", function(v) return POINTS[v] end end
        if #choices == 10 and Same(choices, 1) then return "B", function(v) return style.Anchors[v] end end
        if choices == Suite.MinimapTextAnchorLabels then
            return "C", function(v) return v ~= textAnchor.ABOVE and v ~= textAnchor.BELOW and POINTS[v] or nil end
        end
        if id == "buffReminders" and rule.key == "point" then return "E", function(v) return SCREEN_POINTS[v] end end
        if choices == extensions.TextAnchors then return "D" end
    end
    local counts = { A = 0, B = 0, C = 0, D = 0, E = 0, grids = 0 }
    for id, spec in pairs(Suite.SuiteCatalog) do
        for _, rule in ipairs(spec.controls or {}) do
            if rule.choices then
                local name = id .. "." .. rule.key
                local shape, decode = Oracle(id, rule)
                local map = Grid.Map(rule.choices)
                if shape then counts[shape] = counts[shape] + 1 end
                if decode then
                    counts.grids = counts.grids + 1
                    Check(map, name .. " is an anchor rule without a grid")
                    local extras = {}
                    for value = 1, #rule.choices do
                        local point = decode(value) and INDEX[decode(value)]
                        if point then
                            Check(map.pointOf[value] == point and map.valueAt[point] == value,
                                name .. " places value " .. value .. " on the wrong point")
                        else
                            extras[#extras + 1] = value
                            Check(map.pointOf[value] == nil, name .. " placed an extra option on a point")
                        end
                    end
                    Check(#extras == #map.extras, name .. " lost an extra option")
                    for index, value in ipairs(extras) do Check(map.extras[index] == value, name .. " reordered its extras") end
                    for point = 1, #POINTS do Check(map.pointOf[map.valueAt[point]] == point, name .. " valueAt is not inverse") end
                else
                    Check(map == nil, name .. " became a grid without being classified")
                end
            end
        end
    end
    Check(counts.grids == 235 and counts.A == 121 and counts.B == 104 and counts.C == 9 and counts.E == 1 and counts.D == 36,
        ("anchor rule counts changed: A %d B %d C %d E %d D %d"):format(counts.A, counts.B, counts.C, counts.E, counts.D))
    local catalog = Suite.SuiteCatalog
    for _, pair in ipairs({ { "actionbars", "bar1Start" }, { "minimap", "dungeonAnchor" }, { "minimap", "specCorner" },
        { "damageMeter", "timerAnchor" }, { "tooltipDetails", "growth" }, { "nameplates", "enemyExtraTextTargetAnchor" } }) do
        local rule = catalog[pair[1]] and catalog[pair[1]].rules[pair[2]]
        Check(not rule or Grid.Map(rule.choices) == nil, pair[1] .. "." .. pair[2] .. " must stay a dropdown")
    end
    Check(Grid.Map(LABELS) == Grid.Map(LABELS) and Grid.Map({ "Top left", "Top left" }) == nil,
        "the map cache or the duplicate check changed")
end

------------------------------------------------------------------ 2. row marking
do
    -- The regular dock is still usable when only the basic host bridge is loaded.
    local bridge, dock = Suite.HostBridge, P.catalog.actionTracker.rules.anchorTarget
    local anchors = bridge.FrameAnchors
    bridge.FrameAnchors = nil
    local legacy = P.RuleRow("suite_qualityOfLife", "actionTracker", dock)
    bridge.FrameAnchors = anchors
    Check(legacy.kind == "dropdown" and legacy.values == dock._suiteMenuValues
        and type(legacy.get()) == "number", "legacy numeric dock lost without frame anchors")
    local rules = P.catalog.buffReminders.rules
    local rule = rules.point
    local row = P.RuleRow("suite_buffReminders", "buffReminders", rule, nil, "suite_buffReminders_position")
    Check(row.kind == "dropdown" and row.values == rule._suiteMenuValues and row.anchorGrid == Grid.Map(rule.choices),
        "an anchor row changed its kind or values or lost its mark")
    Check(row.get() == P.Get("buffReminders", "point"), "an anchor row reads another value")
    local clone = setmetatable({ anchorGrid = false }, { __index = rule })
    Check(P.RuleRow("suite_buffReminders", "buffReminders", clone).anchorGrid == nil, "rule.anchorGrid = false was ignored")
    local copy = P.BasicsView.Anonymous({ row })[1]
    Check(copy ~= row and copy.anchorGrid == row.anchorGrid and copy.settingKey == nil, "a Basics copy lost the mark")
    copy.anchorGrid = false
    Check(not Grid.Usable(copy) and Grid.Usable(row), "row.anchorGrid = false was ignored")
    local minimap = P.catalog.minimap.rules
    Check(P.RuleRow("suite_minimap", "minimap", minimap.dungeonAnchor).anchorGrid == nil, "a corner picker was marked")
    Check(P.RuleRow("suite_minimap", "minimap", minimap.infoClockAnchor).anchorGrid, "a text anchor was not marked")
    local keyed = P.RuleRow("suite_actionbars", "actionbars", P.catalog.actionbars.rules.bar1KeybindPoint,
        function(key) return key end)
    Check(keyed.anchorGrid and keyed.anchorGrid.extras[1] == 1, "a keyed Default anchor was not marked")
end

------------------------------------------------------------------ 3. Buff Reminders position
local function OpenReminders()
    M.SelectPage("suite_bags")
    assert(M.SelectPage("suite_buffReminders"))
    mw:RunTimers(1000)
    local mod = P.EditorRegistry.Module("buffReminders")
    local ui = assert(mod.nav.ui, "the page did not attach its navigation")
    ui.body:SetSize(1500, 700)
    ui:Layout()
    -- The world has no clip sizes: give the settings column the room the client would.
    local inspector, width = ui.inspector, math.floor(ui.inspector:GetWidth())
    inspector:SetSize(width, 760)
    for _, frame in ipairs({ inspector.allHolder, inspector.allHolder.clip, inspector.clip }) do frame:SetSize(width - 2, 636) end
    inspector:Show()
    mod.inspector.Refresh(ui, true)
    Check(mod.nav.Reveal("point", { quiet = true }), "the position section did not open")
    mw:RunTimers(1000)
    return ui
end
OpenReminders()
local point = assert(Holder("msufsuite.buffReminders.point"), "Anchor on screen is not a grid")
local relative = assert(Holder("msufsuite.buffReminders.relativePoint"), "Anchor on the attached frame is not a grid")
do
    Check(point._msuf2ControlKind == "dropdown" and HM.GetControlTitle(point):GetText() == Tr("Anchor on screen"),
        "the grid is not a titled dropdown control")
    local expected = { 3, 2, 4, 5, 1, 6, 7, 8, 9 }
    for index, cell in ipairs(point.cells) do
        Check(cell.value == expected[index] and cell._msuf2ControlKind == nil and cell._msuf2ControlPartOf == point,
            "Anchor on screen cell " .. index .. " holds the wrong value or is not a part")
    end
    Check(P.Get("buffReminders", "point") == 2 and point:GetValue() == 2, "the default reminder point changed")
    local active = Color("pillActive")
    for index, cell in ipairs(point.cells) do
        local selected = index == 2
        Check(cell.dot:GetWidth() == (selected and 6 or 4), "cell " .. index .. " has the wrong dot size")
        local fill = cell.fill.colorTexture
        Check(selected == SameRGB(fill, active[1], active[2], active[3]), "cell " .. index .. " has the wrong fill")
    end
    Check(point.valueText:GetText() == Tr("Top"), "the value text does not name the point")
    local before = #M.historyUndo
    Click(point.cells[1])
    Check(P.Get("buffReminders", "point") == 3 and point.valueText:GetText() == Tr("Top left"),
        "a click on the top left cell did not save 3")
    Check(#M.historyUndo == before + 1, "a cell click was not exactly one undo step")
    local step = M.historyUndo[#M.historyUndo]
    -- A host that builds step labels (8.0) names the page and the new value too; 7.0 keeps the setting's name.
    local named = M.HistoryStepLabel and Tr(P.catalog.buffReminders.title) .. ", " .. Tr("Anchor on screen") .. ": " .. Tr("Top left")
        or Tr("Anchor on screen")
    Check(step and step.label == named, "the undo step is not labelled with the setting: " .. tostring(step and step.label))
    Check(point.cells[1].state == "selected" and point.cells[2].state == "normal", "the selection did not move")
    local writes, set = 0, P.Set
    P.Set = function(...)
        writes = writes + 1
        return set(...)
    end
    Click(point.cells[1])
    P.Set = set
    Check(writes == 0 and #M.historyUndo == before + 1, "clicking the current point wrote again")
    -- The settings column gives each grid its own row (the old workspace put both on one line).
    local rows = P.EditorRegistry.Module("buffReminders").allSettings.Current(P.EditorRegistry.Module("buffReminders").nav.ui).rowByKey
    Check(rows.point and rows.relativePoint and rows.point ~= rows.relativePoint, "the two anchor grids do not have a row each")
    -- X and Y are edited in the fields under the preview: no rows in the column, no line under the grid.
    for _, key in ipairs({ "x", "y" }) do
        Check(rows[key] == nil, key .. " is still a row instead of a field under the preview")
    end
    Check(rows.point.hint == nil, "the position row still carries a hint line")
    Check(point:Height() == 120, "a grid without chips is not 120 high")
end

------------------------------------------------------------------ 4. chips (Minimap text anchors)
local function Scratch(page, width)
    assert(M.SelectPage(page))
    mw:RunTimers(1000)
    local frame = createFrame("Frame", nil, M.scrollChild or env.UIParent)
    frame:SetSize(width + 32, 400)
    frame:Show()
    return M.cache[page].context, frame
end
do
    local ctx, frame = Scratch("suite_minimap", 600)
    local rule = P.catalog.minimap.rules.infoClockAnchor
    -- The clock is off by default on WoW Forever; its anchor follows it.
    local config = P.S.Config("minimap")
    local clockShown = config[rule.enableKey]
    config[rule.enableKey] = true
    local _, entries = P.RuleGrid(ctx, frame, "suite_minimap", "minimap", { rule }, -10, 600, nil, "suite_minimap_info_clock", 2)
    local holder = assert(entries[1].widget)
    local text = Suite.MinimapTextAnchor
    Check(#holder.chips == 2 and holder.chips[1].value == text.ABOVE and holder.chips[2].value == text.BELOW,
        "the map text anchor lost its above/below options")
    local _, _, _, cx1, cy1 = holder.chips[1]:GetPoint(1)
    local _, _, _, cx2, cy2 = holder.chips[2]:GetPoint(1)
    Check(cx1 == 110 and cx2 == 110 and cy1 == -4 and cy2 == -72 and holder:Height() == 120,
        "beside the grid the chips must line up with rows 1 and 3")
    local saved = P.Get("minimap", rule.key)
    Click(holder.chips[1])
    Check(P.Get("minimap", rule.key) == text.ABOVE and holder.chips[1]._msuf2Active and not holder.chips[2]._msuf2Active,
        "a chip click did not select its option")
    for _, cell in ipairs(holder.cells) do Check(cell.state == "normal", "a cell stays selected beside an active chip") end
    Check(holder.valueText:GetText() == Tr("Above the map"), "the value text does not name the chip")
    Check(holder.chips[1]._msuf2ControlPartOf == holder and not M.RuntimeControlCatalog.GetForWidget(holder.chips[1]),
        "a chip became a control of its own")
    -- An unavailable option greys its own chip only, and its hover says why.
    local gates = P.ChoiceGates.minimap
    P.ChoiceGates.minimap = { [rule.key] = function(value) return value ~= text.ABOVE end }
    local _, gatedEntries = P.RuleGrid(ctx, frame, "suite_minimap", "minimap", { rule }, -10, 600, nil,
        "suite_minimap_info_clock", 2)
    P.ChoiceGates.minimap = gates
    local gated = assert(gatedEntries[1].widget).chips
    Check(not gated[1]:IsEnabled() and gated[2]:IsEnabled() and gated[1]._msuf2Enabled ~= false,
        "only the unavailable option's chip may be grey, and the button itself must stay enabled")
    MenuWorld.FireScript(gated[1], "OnEnter")
    Check(tip.owner == gated[1] and tip.shown and tip.lines[1] == gated[1].choiceText
        and tip.lines[#tip.lines] == Tr("Unavailable with the current settings."), "an unavailable chip does not say why")
    MenuWorld.FireScript(gated[1], "OnLeave")
    Check(not tip.shown, "leaving a chip kept its tooltip")
    MenuWorld.FireScript(gated[2], "OnEnter")
    Check(tip.owner ~= gated[2], "an available chip opened a tooltip")
    MenuWorld.FireScript(gated[2], "OnLeave")
    P.Set("minimap", rule.key, saved)
    config[rule.enableKey] = clockShown
    -- A narrow column puts the chips under the grid.
    local narrow = createFrame("Frame", nil, frame)
    narrow:SetSize(200, 300)
    local _, small = P.RuleGrid(ctx, narrow, "suite_minimap", "minimap", { rule }, -10, 168, nil, "suite_minimap_info_clock", 1)
    local below = small[1].widget
    local _, _, _, bx, by = below.chips[1]:GetPoint(1)
    Check(bx == 0 and by == -104 and below:Height() >= 148, "chips that do not fit beside the grid must wrap under it")
    -- The inspector copy is part of its owner, without a catalog record.
    local owner = createFrame("Frame", nil, frame)
    owner:SetSize(400, 300)
    local _, copies = P.BasicsView.Grid(ctx, owner, "suite_minimap", "minimap", { rule }, -10, 368, owner, { columns = 1 })
    local copy = assert(copies[1])
    Check(copy.cells and copy._msuf2ControlPartOf == owner and not M.RuntimeControlCatalog.GetForWidget(copy)
        and copy.cells[1]._msuf2ControlPartOf == copy, "the inspector copy joined the catalog")
end

------------------------------------------------------------------ 5. Default chip and side stack (Action bars)
-- The action bar keybind anchor's grid: its row in the editor's All settings.
local function AnchorHolder()
    local mod = P.EditorRegistry.Module("actionbars")
    local panel = mod.nav.ui and mod.allSettings.Current(mod.nav.ui)
    local row = panel and panel.rowByKey.bar1KeybindPoint
    local widget = row and row.widgets[1]
    return widget and widget.cells and widget or nil
end
-- MSUF's search route to one setting: opens its lazy section and details.
local function Jump(page, id, key, sectionId, label)
    local exact = P.Meta(page, id, key, "setting", sectionId)
    local called, opened, focused = M.Search._RoutingAPI.OpenSearchTarget(page, label, label, nil, nil, exact)
    mw:RunTimers(1000)
    return called and opened and focused
end
do
    assert(M.SelectPage("suite_actionbars"))
    mw:RunTimers(1000)
    Check(Jump("suite_actionbars", "actionbars", "bar1KeybindPoint", "suite_actionbars_bar_text", Tr("Keybind anchor")),
        "the search route did not reach the keybind anchor")
    -- The page runs on the editor shell (pattern v2): the anchor is a row of the Keybind part's
    -- Size and position group; X and Y are edited in the preview only (no row, never a slider).
    local holder = assert(AnchorHolder(), "the keybind anchor is not a grid")
    Check(#holder.chips == 1 and holder.chips[1].value == 1 and holder.chips[1]._msuf2Active,
        "the Default option is not the active chip")
    Click(holder.cells[9])
    Check(P.Get("actionbars", "bar1KeybindPoint") == 10, "bottom right did not store 10 on the selected bar")
    local panel = P.EditorRegistry.Module("actionbars").allSettings.Current(P.EditorRegistry.Module("actionbars").nav.ui)
    for _, key in ipairs({ "bar1KeybindX", "bar1KeybindY" }) do
        Check(not panel.rowByKey[key] and #Find(env.UIParent, "msufsuite.actionbars." .. key) == 0,
            key .. " has a row in the inspector (or a slider)")
    end
    P.Set("actionbars", "bar1KeybindPoint", 1)
end

------------------------------------------------------------------ 6. gates
-- A turned-off module: the keybind anchor's "Default" chip refuses and says why.
-- Hosted on a page without a module switch so turning off actionbars/buffReminders tests the
-- AnchorGrid gate directly while those pages themselves swap to their OffCard.
do
    local ctx, frame = Scratch("suite_qualityOfLife", 600)
    local _, entries = P.RuleGrid(ctx, frame, "suite_actionbars", "actionbars",
        { P.catalog.actionbars.rules.bar1KeybindPoint }, -10, 600, nil, "suite_actionbars_keybind", 2)
    local holder = assert(entries[1].widget)
    local chip = holder.chips[1]
    P.Set("actionbars", "bar1KeybindPoint", 10)
    P.S.Set("actionbars", "enabled", false)
    P.Refresh()
    mw:RunTimers(1000)
    Check(not holder:IsEnabled() and not chip:IsEnabled() and chip._msuf2Enabled ~= false,
        "a turned-off module left the chip enabled, or disabled the button itself")
    local label = { chip._msuf2Label:GetTextColor() }
    local grey = Color("disabled")
    Check(label[1] and SameRGB(label, grey[1], grey[2], grey[3]), "a disabled chip does not look disabled")
    MenuWorld.FireScript(chip, "OnEnter")
    local reason = W.DisabledReasonText(holder)
    Check(reason and tip.owner == chip and tip.shown and tip.lines[1] == chip.choiceText
        and tip.lines[#tip.lines] == reason, "a disabled chip does not explain why")
    Click(chip)
    Check(P.Get("actionbars", "bar1KeybindPoint") == 10, "a disabled chip wrote its value")
    MenuWorld.FireScript(chip, "OnLeave")
    Check(not tip.shown, "leaving a chip kept its tooltip")
    P.S.Set("actionbars", "enabled", true)
    P.Refresh()
    mw:RunTimers(1000)
    Check(chip:IsEnabled(), "the chip did not enable again")
    Click(chip)
    Check(P.Get("actionbars", "bar1KeybindPoint") == 1 and chip._msuf2Active, "an enabled chip did not select Default")
end
do
    local ctx, frame = Scratch("suite_qualityOfLife", 600)
    local _, entries = P.RuleGrid(ctx, frame, "suite_buffReminders", "buffReminders",
        { P.catalog.buffReminders.rules.point }, -10, 600, nil, "suite_buffReminders_position", 2)
    local holder = assert(entries[1].widget)
    local saved = P.Get("buffReminders", "point")
    P.S.Set("buffReminders", "enabled", false)
    P.Refresh()
    mw:RunTimers(1000)
    Check(not holder:IsEnabled() and not holder.cells[3]:IsEnabled(), "a turned-off module left the grid enabled")
    Click(holder.cells[3])
    Check(P.Get("buffReminders", "point") == saved, "a disabled grid wrote its value")
    MenuWorld.FireScript(holder.cells[3], "OnEnter")
    local reason = W.DisabledReasonText(holder)
    Check(reason and tip.owner == holder.cells[3] and tip.lines[#tip.lines] == reason,
        "a disabled cell does not explain why")
    Check(tip.lines[1] == Tr(LABELS[holder.cells[3].point]), "the cell tooltip does not name its point")
    MenuWorld.FireScript(holder.cells[3], "OnLeave")
    Check(not tip.shown, "leaving a cell kept its tooltip")
    env.GameTooltip = nil
    MenuWorld.FireScript(holder.cells[3], "OnEnter")
    MenuWorld.FireScript(holder.cells[3], "OnHide")
    env.GameTooltip = tip
    MenuWorld.FireScript(holder.cells[3], "OnEnter")
    Check(tip.shown and tip.owner == holder.cells[3], "a returning tooltip did not follow the cell")
    MenuWorld.FireScript(holder.cells[3], "OnHide")
    Check(not tip.shown, "hiding a cell kept its tooltip")
    P.S.Set("buffReminders", "enabled", true)
    P.Refresh()
    mw:RunTimers(1000)
    Check(holder:IsEnabled() and holder.cells[3]:IsEnabled(), "the grid did not enable again")
    local inCombat = Suite.InCombat
    local lockdown = env.InCombatLockdown
    Suite.InCombat, env.InCombatLockdown = function() return true end, function() return true end
    Click(holder.cells[holder.cells[3].value == saved and 4 or 3])
    Suite.InCombat, env.InCombatLockdown = inCombat, lockdown
    Check(P.Get("buffReminders", "point") == saved, "a click in combat wrote the setting")
    -- One unavailable choice greys out its own cell only.
    local gates = P.ChoiceGates.buffReminders
    P.ChoiceGates.buffReminders = { relativePoint = function(value) return value ~= 5 end }
    local gCtx, gFrame = Scratch("suite_buffReminders", 600)
    local _, gatedEntries = P.RuleGrid(gCtx, gFrame, "suite_buffReminders", "buffReminders",
        { P.catalog.buffReminders.rules.relativePoint }, -10, 600, nil, "suite_buffReminders_position", 2)
    P.ChoiceGates.buffReminders = gates
    local gated = assert(gatedEntries[1].widget.cells)
    for index, cell in ipairs(gated) do
        Check((index == 5) == (cell.state:find("^disabled") ~= nil) and cell:IsEnabled() == (index ~= 5),
            "only the unavailable choice's cell may be grey")
    end
end

------------------------------------------------------------------ 7. search, exact jump, summary
do
    OpenReminders()
    local holder = assert(Holder("msufsuite.buffReminders.point"))
    local api = M.Search._CoreAPI
    api.GetSearchRecords()
    local ready = false
    if api.WhenIndexReady then api.WhenIndexReady(function() ready = true end) else ready = true end
    for _ = 1, 1000 do
        if ready then break end
        mw:RunTimers(1000)
    end
    local found
    for _, record in ipairs(api.GetSearchRecords()) do
        local target = record.exactTarget
        if record.kind == "dropdown" and target and target.settingKey == "msufsuite.buffReminders.point" then
            for _, choice in ipairs(record.choiceLabels or {}) do
                if (type(choice) == "table" and choice.text or choice) == Tr("Top left") then found = record end
            end
        end
    end
    Check(found, "search lost the grid's choice labels")
    -- From another page: the route reveals the section and highlights the title.
    assert(M.SelectPage("suite_bags"))
    mw:RunTimers(1000)
    Check(Jump("suite_buffReminders", "buffReminders", "point", "suite_buffReminders_place_size", Tr("Anchor on screen"))
        and holder:IsVisible(), "an exact jump did not reveal the grid")
    local highlight = M.cache.suite_buffReminders.wrapper._msuf2SearchHighlight
    Check(highlight and highlight:IsShown() and HM.GetControlSearchMeta(holder).anchor == HM.GetControlTitle(holder),
        "an exact jump did not highlight the grid's title")
    M.Refresh(M.cache.suite_buffReminders.context)
    mw:RunTimers(1000)
end

------------------------------------------------------------------ 8. cost
do
    local holder = assert(Holder("msufsuite.buffReminders.point"))
    Check(holder:IsVisible(), "the cost check needs a visible grid")
    local calls = 0
    local function Owned(region)
        local frame = region
        while frame do
            if frame == holder then return true end
            frame = frame:GetParent()
        end
    end
    local methods, wrapped = world.widgets.Methods, {}
    for _, name in ipairs({ "SetColorTexture", "SetVertexColor", "SetSize" }) do
        local original = methods[name]
        wrapped[name] = original
        methods[name] = function(self, ...)
            if Owned(self) then calls = calls + 1 end
            return original(self, ...)
        end
    end
    local reads, setValue = 0, holder.SetValue
    holder.SetValue = function(...)
        reads = reads + 1
        return setValue(...)
    end
    M.Refresh(M.cache.suite_buffReminders.context)
    mw:RunTimers(1000)
    holder.SetValue = setValue
    Check(reads > 0 and calls == 0, "an unchanged refresh repainted the grid: " .. calls)
    local value = holder:GetValue()
    holder:SetValue(value == 9 and 8 or 9)
    Check(calls <= 2 * 5 + 2, "one selection change repainted more than two cells: " .. calls)
    holder:SetValue(value)
    calls = 0
    Grid.Bump()
    Check(calls == 9 * 5, "a palette change did not repaint the visible grid once: " .. calls)
    holder:Hide()
    calls = 0
    Grid.Bump()
    Check(calls == 0, "a palette change repainted a hidden grid")
    holder:Show()
    MenuWorld.FireScript(holder, "OnShow")
    Check(calls == 9 * 5, "a hidden grid did not repaint on show: " .. calls)
    calls = 0
    MenuWorld.FireScript(holder, "OnShow")
    Check(calls == 0, "showing an up-to-date grid repainted it")
    for name, original in pairs(wrapped) do methods[name] = original end
end

------------------------------------------------------------------ 9. host probe
do
    local offset = W.DROPDOWN_FIELD_OFFSET
    W.DROPDOWN_FIELD_OFFSET = nil
    M.InvalidatePage("suite_buffReminders")
    OpenReminders()
    local mod = P.EditorRegistry.Module("buffReminders")
    local row = mod.allSettings.Current(mod.nav.ui).rowByKey.point
    local control = row and row.widgets[1]
    Check(control and control:IsVisible() and control._msuf2ControlKind == "dropdown" and not control.cells and HM.GetControlTitle(control),
        "a Menu2 without the grid's exports did not keep the dropdown")
    W.DROPDOWN_FIELD_OFFSET = offset
    M.InvalidatePage("suite_buffReminders")
end

------------------------------------------------------------------ 10. Nameplates All settings row
do
    local ctx, frame = Scratch("suite_nameplates", 400)
    local Rows, Registry = P.NameplatesSettingRows, P.NameplatesRegistry
    local key = "enemyLevelAnchor"
    local row = Rows.Build({ ctx = ctx, parent = frame, width = 400, sectionId = "suite_nameplates_contract" },
        { id = key, keys = { key }, record = assert(Registry.Setting(key)) })
    local holder = assert(row.widgets[1] and row.widgets[1].cells and row.widgets[1], "the level anchor row is not a grid")
    Check(row.height >= 124, "the All settings row did not grow for the grid")
    P.Set("nameplates", key, 10)
    Rows.Refresh(row)
    Check(holder:GetValue() == 10 and row.reset:IsShown(), "a changed level anchor shows no reset")
    Click(row.reset)
    Rows.Refresh(row)
    Check(P.Get("nameplates", key) == 1 and holder.chips[1]._msuf2Active, "the reset did not return to Default")
end

print(("suite_anchor_grid_contract %s: ok (%d checks)"):format(flavor, checks))
