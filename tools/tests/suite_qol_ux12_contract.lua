-- UX12 on the Quality of Life page. A helper with an MSUF Edit Mode element shows no X/Y rows; the screen anchor and
-- the sizes, which the Edit Mode popup does not set, stay rows (SO-18). On a host with the menu's own Edit Mode
-- button the helper's Move button gives way to a line that says so, and that line keeps the button's search
-- identity, so a search for a hidden position lands on it (SO-20, D2). "All" lists the helpers of the other client
-- muted after the others, with the one N12 reason (SO-21). Each helper's Style list starts with
-- "Same as Suite style (<style>)", and picking it writes the Suite style's values again (SO-17).
local root = assert(arg[1], "repository root required")
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
SUITE_OPTIONS_FIXTURE = nil
local P, S, M, V = F.optionsNS, F.S, F.M, F.optionsNS.QoLView
local LINE, MOVE = "Use Move & resize (top right) to change position.", "Move / resize in Edit Mode"

local POSITION = {
    innervateCue = { hidden = { "x", "y" }, kept = { "point", "width", "height", "scale" } },
    durabilityAlert = { hidden = { "x", "y" }, kept = { "point", "width", "height", "scale" } },
    groupRaidShortcuts = { hidden = { "panelX", "panelY" }, kept = { "panelPoint", "panelScale" } },
    selfCombatText = { hidden = { "x", "y" }, kept = { "point", "width", "fontSize", "distance" } },
}
for id, keys in pairs(POSITION) do
    local rules = P.catalog[id].rules
    assert(P.catalog[id].editElement, id .. " lost its Edit Mode element")
    for _, key in ipairs(keys.hidden) do assert(rules[key].hidden, id .. "." .. key .. " is still a row beside Edit Mode") end
    for _, key in ipairs(keys.kept) do assert(not rules[key].hidden, id .. "." .. key .. " lost its row") end
end

-- A host with the menu's own Edit Mode button (MSUF 7.0 and 8.0 have it).
local toolbar = CreateFrame("Button")
M.IsMSUFEditModeActive, M.IsEditModeCombatLocked = function() return false end, function() return false end
M.ParkMenuForEditMode, M.dashboardToolbarEditModeButton = function() end, toolbar
assert(P.MoveToolbar() == toolbar, "probe: the fixture host has no Edit Mode button")
F.Suite.DB.suite.globalLook = "midnightDark"

local active
M.RequestRefresh = function()
    if active then for _, refresh in ipairs(active.refreshers) do refresh() end end
end
local ctx = { key = "suite_qualityOfLife", width = 1000, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
    entry = { sections = {} } }
F.SetCurrent(ctx)
active = ctx
M.pages.suite_qualityOfLife.build(ctx)
M.RequestRefresh()
local ui = assert(ctx.entry.qualityOfLifeView)
local resolve = P.HM.GetMissingSectionResolver(ctx.entry)
local function Row(id, key)
    for _, widget in ipairs(ctx.widgets) do
        if widget.meta and widget.meta.settingKey == "msufsuite." .. id .. "." .. key then return widget end
    end
end

assert(resolve(V.FeatureSectionId(assert(V.FindFeature("durabilityAlert")))), "the durability warning did not open")
assert(not Row("durabilityAlert", "x") and not Row("durabilityAlert", "y"), "the warning's X/Y are still rows")
assert(Row("durabilityAlert", "point") and Row("durabilityAlert", "width"), "the warning lost its anchor or size row")
local line = F.registeredControls["menu2.suite_qualityOfLife.durabilityAlert.action.edit"]
assert(line and line.registeredLabel == LINE and not (line.scripts and line.scripts.OnClick),
    "the helper's Move button stayed beside the menu's Edit Mode button")
for id, widget in pairs(F.registeredControls) do
    assert(not id:find("^menu2%.suite_qualityOfLife%.") or widget.registeredLabel ~= MOVE, "a Move button is left: " .. id)
end
local landed, searchRows, pages = nil, {}, {}
for key in pairs(M.pages) do pages[key] = true end
P.AppendSearchActionRows(searchRows, pages)
for _, row in ipairs(searchRows) do
    if row.controlId == line.registeredMeta.controlId then
        for _, word in ipairs(row.keywords) do landed = landed or word == P.catalog.durabilityAlert.rules.x.label end
    end
end
assert(landed, "a search for the warning's hidden position does not land on the Edit Mode line")

-- SO-17: the Style list of a helper that follows the Suite style.
local look, config = Row("durabilityAlert", "look"), S.Config("durabilityAlert")
do
    local wasEnabled = config.enabled
    config.enabled = true
    assert(Row("durabilityAlert", "textOnly") and Row("durabilityAlert", "valueOnly"))
    assert(not config.textOnly and not config.valueOnly and config.backgroundOpacity == 92 and config.borderOpacity == 90)
    for _, key in ipairs({ "backgroundOpacity", "borderOpacity" }) do
        local rule = P.catalog.durabilityAlert.rules[key]
        assert(Row("durabilityAlert", key) and rule.min == 0 and rule.max == 100)
        assert(P.RuleEnabled("durabilityAlert", rule))
        config.textOnly = true
        assert(not P.RuleEnabled("durabilityAlert", rule))
        config.textOnly = false
    end
    config.enabled = wasEnabled
end
-- Battle resurrection: the card and the text-only display each keep only the rows they draw.
if not P.Suite.Client.isForever then
    local shown, rules = S.Config("battleRes"), P.catalog.battleRes.rules
    local wasEnabled, wasTextOnly = shown.enabled, shown.textOnly
    shown.enabled = true
    for key, inTextOnly in pairs({ font = true, fontSize = true, textFormat = true, backgroundOpacity = false, borderThickness = false,
        iconSize = false, titleShown = false, maximumX = false, timerSwipe = false, timerTexture = false }) do
        for _, textOnly in ipairs({ true, false }) do
            shown.textOnly = textOnly
            local _, reason = P.RuleEnabled("battleRes", rules[key], nil, true)
            assert(P.RuleEnabled("battleRes", rules[key]) == (textOnly == inTextOnly),
                ("battle resurrection's %s with Text only %s: %s"):format(key, textOnly and "on" or "off", tostring(reason or "usable")))
        end
    end
    for _, textOnly in ipairs({ true, false }) do
        shown.textOnly = textOnly
        for _, key in ipairs({ "countSize", "timerSize", "timerX", "width" }) do
            assert(P.RuleEnabled("battleRes", rules[key]), "battle resurrection lost its row " .. key)
        end
    end
    -- This host has no gloss, so only the reason tells that Text only blocks it first.
    shown.textOnly = true
    local _, reason = P.RuleEnabled("battleRes", rules.glossEnabled, nil, true)
    assert(reason == 'Turn off "Text only" to change this.', "the text-only display offers glossy icons: " .. tostring(reason))
    shown.enabled, shown.textOnly = wasEnabled, wasTextOnly
end
assert(look and look.rowKind == "dropdown", "the warning has no Style row")
local values = look.row.values()
assert(values[1].value == 0 and values[1].text == "Same as Suite style (Midnight Dark)", "the Style list lost its inherit entry")
assert(#values == #P.catalog.durabilityAlert.rules.look.choices + 1, "the inherit entry replaced a style")
config.look = 2
assert(look.get() == 0, "the Suite style's own choice does not read as Same as Suite style")
look.set(4)
assert(config.look == 4 and look.get() == 4, "a chosen style does not stay its own")
look.set(0)
assert(config.look == 2 and look.get() == 0, "Same as Suite style did not write the Suite style back")
-- Hovering an entry of the open list draws exactly what picking it writes, colors included, and writes nothing.
do
    local id, widgets, supported = "actionTracker", M.Widgets, P.supportsDropdownPreview
    local bind, paint = widgets.BindDropdownPreview, nil
    widgets.BindDropdownPreview = function(_, hover) paint = hover end
    P.supportsDropdownPreview = true
    local rule, saved = P.catalog[id].rules.look, S.Config(id)
    local row, frame, field = P.RuleRow("suite_gameplay", id, rule), CreateFrame("Frame"), CreateFrame("Frame")
    frame.IsVisible = function() return true end
    P.PreviewChoice(id, frame, function() end)
    P.BindDropdownPreview(field, row)
    local function Same(left, right)
        for key in pairs(P.catalog[id].rules) do if left[key] ~= right[key] then return false, key end end
        return true
    end
    for _, value in ipairs({ 0, 1, 2 }) do
        row.set(value == 1 and 2 or 1)
        local before = F.Suite.CopyValue(saved)
        paint(value)
        local shown = F.Suite.CopyValue(P.PreviewConfig(id))
        assert(Same(saved, before), "hovering a style wrote it")
        paint(nil)
        assert(P.PreviewConfig(id) == saved, "closing the Style list kept the hovered style")
        row.set(value)
        local same, key = Same(shown, saved)
        assert(same and not Same(saved, before), "hovering style " .. value .. " does not show what it writes: " .. tostring(key))
    end
    widgets.BindDropdownPreview, P.supportsDropdownPreview = bind, supported
end

local forever = F.Suite.Client.isForever

-- The inventory stores CVar ownership as one row. Highlighting extends it only on Retail.
do
    local actual = F.Suite.SuiteCatalog.dailyComfort.cvars
    local expected = {
        showTutorials = true, chatMouseScroll = true, chatClassColorOverride = true, mapFade = true,
        worldMapShowPlayerCoords = true, worldMapShowCursorCoords = true, whisperMode = true,
        doNotFlashLowHealthWarning = true, overrideScreenFlash = true,
        Sound_EnableMusic = true, Sound_EnableAmbience = true, Sound_EnableDialog = true, Sound_EnableErrorSpeech = true,
    }
    if not forever then
        expected.findYourselfAnywhere, expected.findYourselfModeCircle = true, true
        expected.findYourselfModeOutline, expected.findYourselfModeIcon = true, true
    end
    for key in pairs(expected) do assert(actual[key] == true, "missing dailyComfort CVar: " .. key) end
    for key in pairs(actual) do assert(expected[key], "unexpected dailyComfort CVar: " .. key) end
end
if not forever then
    local oldClass, oldPlayer, oldName = UnitClass, UnitIsPlayer, UnitFullName
    local player = false
    UnitClass = function() return "Druid", "DRUID" end
    UnitIsPlayer = function(unit) return unit == "target" and player end
    UnitFullName = function() return player and "Moonkin" or "Stable Master", "Realm" end
    P.ForgetAvailability()
    local group = assert(V.FindFeature("innervateCue"))
    local sections, rules = V.FeatureRules(group)
    V.BuildFeatureDetails(ctx, CreateFrame("Frame"), group, V.FeatureSectionId(group), 700, sections, rules, {})
    local button = assert(F.registeredControls["menu2." .. V.GetFeaturePage(group) .. ".innervateCue.action.target"])
    function button:UnregisterEvent(event) self._events[event] = nil end
    local config = S.Config(group.id)
    config.targetName = "Healer"
    M.RequestRefresh()
    local function Target(value)
        player = value
        if button._events and button._events.PLAYER_TARGET_CHANGED then
            button.scripts.OnEvent(button, "PLAYER_TARGET_CHANGED")
        end
    end
    assert(not button.enabled, "target action started enabled without a player")
    Target(true)
    assert(button.enabled, "the open Innervate action missed a player target")
    player = false
    button.scripts.OnClick(button)
    assert(config.targetName == "Healer", "a stale click saved an NPC as the preferred target")
    Target(true)
    Target(false)
    assert(not button.enabled, "the Innervate action stayed enabled for an NPC")
    button.scripts.OnHide(button)
    assert(not button._events.PLAYER_TARGET_CHANGED, "hidden target action kept its listener")
    Target(true)
    button.scripts.OnShow(button)
    assert(button.enabled and button._events.PLAYER_TARGET_CHANGED, "reopening missed the current player")
    button.scripts.OnClick(button)
    assert(config.targetName == "Moonkin-Realm", "the target action lost the player realm")
    button.scripts.OnHide(button)
    UnitClass, UnitIsPlayer, UnitFullName = oldClass, oldPlayer, oldName
    P.ForgetAvailability()
end

-- SO-21: All lists the helpers of the other client after the others, muted, with the one N12 reason.
local other = assert(V.FindFeature(forever and "mailRecipients" or "fishingComfort"))
assert(not P.Available(other.id), "probe: " .. other.id .. " runs on this client")
ui:SetFilter("all")
assert(ui:SelectCategory(other.category))
M.RequestRefresh()
local panel, record = ui.panels[other.category], ui.rows[V.FeatureSectionId(other)]
assert(record.row:IsShown(), "All hid " .. other.id .. ", a helper of the other client")
local function Place(target)
    for index, entry in ipairs(panel.visibleFlow) do if entry == target.flow then return index end end
end
for _, subgroup in ipairs(panel.category.subgroups) do
    local contains = false
    for _, group in ipairs(subgroup.features) do contains = contains or group == other end
    for _, group in ipairs(contains and subgroup.features or {}) do
        local sibling = ui.rows[V.FeatureSectionId(group)]
        if P.Available(group.id) and sibling.row:IsShown() then
            assert(Place(sibling) < Place(record), other.id .. " is not after " .. group.id)
        end
    end
end
local entry = P.HM.GetSectionEntry(record.body)
local title = entry and entry.label or record.label
assert(title:GetText():find("Not available on this client.", 1, true) and title:GetAlpha() < 1,
    other.id .. " is not muted with the N12 reason: " .. tostring(title:GetText()))
ui:SetFilter("enabled")
assert(not record.row:IsShown(), "the Enabled filter listed a helper of the other client")
-- Each cursor thickness has ten distinct masks. Changing the stroke keeps
-- the ring diameter fixed and leaves room for an automatic outside cooldown.
do
    for _, key in ipairs({ "ringThickness", "dotThickness", "castThickness", "gcdThickness" }) do
        local rule = P.catalog.cursorEffects.rules[key]
        assert(rule.min == 1 and rule.max == 10 and rule.step == 1 and rule.default == 2, key .. " needs levels 1–10 and default 2")
    end
    assert(loadfile(root .. "/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules", {})
    local preview = setmetatable({ Install = function() end }, { __index = S })
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/CursorEffects.lua"))("MSUF_Suite_QualityOfLife", { NS = F.Suite, Suite = preview })
    local c = F.Suite.CopyValue(S.Config("cursorEffects"))
    c.dotStyle, c.castStyle, c.gcdStyle, c.gcdOutside = 2, 2, 2, true
    local stage, bounds = F.Widget("Frame"), { width = 450, height = 180, scale = 1 }
    local view = preview.DrawCursorPreview(stage, c, {}, bounds).view
    local function Swipe(frame, path) frame.swipe = path end
    view.gcd.SetSwipeTexture, view.cast.SetSwipeTexture = Swipe, Swipe
    local diameter, last, masks = view.ring.width, 0, {}
    c.contrastRing = true
    local previousInner
    for level = 1, 10 do
        c.ringThickness, c.dotThickness, c.castThickness, c.gcdThickness = level, level, 11 - level, level
        preview.DrawCursorPreview(stage, c, {}, bounds)
        local uv = view.ring.texCoords
        assert(view.ring.width == diameter and uv[1] == (level - 1) / 16 and uv[2] == level / 16)
        assert(view.dot.width == c.dotSize and view.dot.texture and view.dot.texture == view.gcd.swipe)
        assert(view.outer.width > diameter and view.inner.width < diameter and view.inner.width > 0)
        assert(not previousInner or view.inner.width < previousInner, "inner edge did not follow ring thickness")
        previousInner = view.inner.width
        assert(view.cast.swipe and view.cast.swipe ~= view.gcd.swipe and not masks[view.gcd.swipe])
        masks[view.gcd.swipe] = true
        assert(view.gcd.width > last and view.gcd.width < math.huge, "invalid outside GCD at " .. level)
        last = view.gcd.width
    end
end
print("PASS QoL UX12: no X/Y rows beside Edit Mode, the Edit Mode line and its search, Same as Suite style, All with reasons")
