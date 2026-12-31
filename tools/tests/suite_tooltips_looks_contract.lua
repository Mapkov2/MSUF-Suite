-- The Tooltips page's look tab (Pages/Appearance/TooltipsLooks.lua on Menu/LookPage.lua), on the real host page:
--   1. the first visit of All tooltips shows the look cards (Current look, Default, Detailed, Minimal, Dense,
--      Blizzard) beside the four kind tooltips;
--   2. every card writes what it shows as one named undo step, is marked, and undoes; a preset card is what the old
--      Tooltip layout preset row wrote, Blizzard is the preset's tooltip layout; Current look brings back the start;
--   3. every "Where do they appear?" tile writes the position settings, is marked, and undoes;
--   4. "For all tooltips", a kind tooltip's click, a kind tab, the All tooltips tab and a jump into the editor
--      switch between the looks and the editor;
--   5. the page's Reset brings back its Shape row with the tooltip look and the tooltip helpers, as one undo step.
-- usage: lua suite_tooltips_looks_contract.lua <suite root> <Mainline|Forever> [host root]
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true })
local env, M, world = mw.env, mw.M, mw.world
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
world.widgets.Methods.GetUnboundedStringWidth = function(self) return #(self:GetText() or "") * 7 end
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function() return true, true end,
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
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
Load("MSUF_Suite_Modules", {})
Load("MSUF_Suite_Tooltips", {})
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local ID, Tr = "tooltipAppearance", P.Tr
-- Review 2: the Units style set on its own (Custom over the Default base) before the look page first shows: Current
-- look (what the look keys held then) brings it back.
assert(P.TooltipsKeys.Card().SetTypeStyle("unit", "custom") and P.Get(ID, "tooltipLayout").unitStyle == "custom", "the Units style cannot be set")
local visibility = P.S.Config("tooltipVisibility")
visibility.enabled, visibility.itemHeaderIcon = true, true
rawset(env.C_Item, "GetItemQualityColor", function(quality)
    if quality == 3 then return 0, .44, .87 end
    return 1, 1, 1
end)
assert(M.SelectPage("suite_tooltips"))
mw:RunTimers(1000)
assert(M.SyncExternalHistoryState(), "no undo baseline")
local mod = assert(P.EditorRegistry.Modules()[ID], "the Tooltips editor is not registered")
local Page, LookPage = P.TooltipsPage, P.LookPage
local ui, state = assert(Page.ui, "no editor shell"), assert(Page.looks, "the Tooltips page has no look tab")
ui.body:SetSize(1500, 700)
ui:Layout()
mw:RunTimers(1000)
local page = state.page
local function Layout() return P.Get(ID, "tooltipLayout") end
-- 0. The homes (TooltipsHomesData.lua) on the real page: every shown setting in exactly one home and section.
local homeFailures = dofile(root .. "/tools/tests/suite_homes_support.lua").Check(P, ID)
Check(#homeFailures == 0, table.concat(homeFailures, "\n"))
local function LooksShown()
    return page.active and page.frame:IsShown() and not ui.elementPanel:IsShown() and not ui.inspector:IsShown()
end

-- 1. The first visit: the looks beside the four kinds.
Check(P.EditorRegistry.Scope(mod) == "all" and LooksShown(), "All tooltips does not open on the look cards")
Check(state.overlay:IsShown() and #state.overlay.tips == 4, "the preview does not show the four tooltip kinds")
-- This world runs no OnShow on Show: the game would.
if not page.built then MenuWorld.FireScript(page.frame, "OnShow") end
do
    local fit = state.overlay.fit
    local label = P.HM.GetControlLabel(fit)
    local measure = label.GetUnboundedStringWidth
    -- Model the wider German caption on just this button.
    label.GetUnboundedStringWidth = function() return 56 end
    MenuWorld.FireScript(state.overlay, "OnShow")
    Check(fit:GetWidth() >= 56 + 8, "the translated Fit caption reaches the adjacent zoom buttons")
    Check(label:GetPoint(1) == "LEFT" and label:GetPoint(2) == "RIGHT", "Fit caption lacks side insets")
    label.GetUnboundedStringWidth = measure
    M.Theme.RefreshTabLayouts(true)
    Check(fit:GetWidth() == 38, "a shorter Fit caption did not release space for the title")
end
-- The preview column stands beside the looks (Menu/LookPage.lua) and the kinds cover exactly it.
local cols = ui.columns
local gap = cols.gap or cols.previewX - cols.list
Check(select(4, ui.previewColumn:GetPoint(1)) == cols.list + gap + cols.inspector + gap
    and state.overlay:GetParent() == ui.previewColumn, "the four kinds do not stand in the preview column")
for _, tip in ipairs(state.overlay.tips) do
    Check(tip.label:GetText() ~= nil and tip.lookTip ~= nil, "the " .. tip.kind .. " tooltip is not drawn")
end
do
    local board, title = state.overlay, state.overlay.title
    local _, minus, edge, gap = title:GetPointByName("TOPRIGHT")
    Check(minus and edge == "TOPLEFT" and gap < 0 and title.wordWrap and title.nonSpaceWrap,
        "the overview title must wrap before the zoom controls")
    local _, plus = minus:GetPointByName("RIGHT")
    Check(plus and select(2, plus:GetPointByName("RIGHT")) == board.fit, "title does not follow the leftmost zoom button")
    local function Left(button, width)
        local point, parent, relative, x = button:GetPoint()
        if point == "TOPRIGHT" and parent == board and relative == "TOPRIGHT" then return width + x - button:GetWidth() end
        Check(point == "RIGHT" and relative == "LEFT", "unexpected zoom anchor")
        return Left(parent, width) + x - button:GetWidth()
    end
    local function Overview(width, textHeight)
        local _, parent, relative, x, y = title:GetPointByName("TOPLEFT")
        local available = Left(minus, width) + gap - x
        Check(parent == board and relative == "TOPLEFT" and available > 0, "title has no space for text")
        -- The host stub does not resolve anchors or wrap text. Use the unobstructed 80% sample for the line width.
        title.stringHeight = textHeight or 18 * math.ceil((321 / .96) / available)
        board:SetSize(width, 550)
        MenuWorld.FireScript(board, "OnSizeChanged")
        local top = -select(5, board.tips[1]:GetPoint())
        local lower = -select(5, board.tips[3]:GetPoint())
        Check(top > title.stringHeight - y, "first row overlaps the wrapped title")
        Check(lower > top + board.tips[1]:GetHeight() and lower + board.tips[3]:GetHeight() <= 550,
            "wrapped title displaced the lower row outside the preview")
        return top
    end
    local fitWidth = board.fit:GetWidth()
    for _, width in ipairs({ fitWidth, fitWidth + 32 }) do
        board.fit:SetWidth(width)
        local wide = Overview(693 / .96)
        Check(Overview(547 / 1.5) > wide, "narrow overview did not reserve space for another line")
        Check(Overview(693 / .96) == wide and wide == 48, "the wide overview lost its original spacing")
        Overview(320, 72)
    end
    board.fit:SetWidth(fitWidth)
    Overview(693 / .96)
    title.stringHeight = nil
end
do
    local overlay, pictures = state.overlay, P.TooltipsLookPictures
    local paint, calls = pictures.Paint, 0
    pictures.Paint = function(holder, ...)
        if holder:GetParent() == overlay.origin then calls = calls + 1 end
        return paint(holder, ...)
    end
    local title, sizes, clears, anchors, restore = overlay.title, 0, 0, 0, {}
    local function CountWrite(widget, key)
        local method, original = widget[key], rawget(widget, key)
        restore[#restore + 1] = function() widget[key] = original end
        widget[key] = function(self, ...)
            if key == "SetSize" then sizes = sizes + 1
            elseif key == "ClearAllPoints" then clears = clears + 1
            else anchors = anchors + 1 end
            return method(self, ...)
        end
    end
    CountWrite(overlay.origin, "SetSize")
    for _, tip in ipairs(overlay.tips) do
        CountWrite(tip, "ClearAllPoints")
        CountWrite(tip, "SetPoint")
        CountWrite(tip, "SetSize")
    end
    local function FontChange(height, top, cell, expected, moves)
        title.stringHeight, calls, sizes, clears, anchors = height, 0, 0, 0, 0
        M.Theme.RefreshTabLayouts(true)
        for i, tip in ipairs(overlay.tips) do
            local rowTop = top + (i > 2 and cell + 12 or 0)
            Check(-select(5, tip:GetPoint()) == rowTop and tip:GetHeight() == cell, "wrong sample geometry after font change")
        end
        moves = moves or expected
        Check(calls == expected and sizes == expected and clears == moves and anchors == moves,
            ("font height %d at %d: unexpected %d sample paints, %d sizes, %d clears, %d anchors")
                :format(height, overlay:GetHeight(), calls, sizes, clears, anchors))
    end
    title.stringHeight = 18
    overlay:SetSize(610, 550)
    MenuWorld.FireScript(overlay, "OnSizeChanged")
    FontChange(18, 48, 240, 0)
    FontChange(20, 48, 240, 0)
    FontChange(54, 80, 224, 4)
    FontChange(18, 48, 240, 4)
    overlay:SetSize(610, 740)
    MenuWorld.FireScript(overlay, "OnSizeChanged")
    FontChange(54, 90, 280, 0)
    FontChange(72, 98, 280, 0, 4)
    FontChange(54, 90, 280, 0, 4)
    FontChange(18, 90, 280, 0)
    for _, undo in ipairs(restore) do undo() end
    title.stringHeight, calls = nil, 0
    state.Refresh()
    Check(calls == 0, "unchanged overview repainted its samples")
    overlay.zoom.Step(1)
    Check(calls == 0 and overlay.origin:GetScale() > 1, "zoom should scale all four cells without repainting them")
    overlay.zoom.Reset()
    overlay:SetSize(610, 520)
    MenuWorld.FireScript(overlay, "OnSizeChanged")
    state.Refresh()
    Check(calls == 4, "resizing must repaint each sample once")
    P.Refresh()
    state.Refresh()
    state.Refresh()
    Check(calls == 8, "a new data revision must repaint each sample once")
    local registry = Suite.TooltipAppearance.Engine().Registry
    registry.NotifyListeners("tooltipMedia")
    state.Refresh()
    Check(calls == 12, "registered media did not refresh the overview once")
    overlay:Hide()
    MenuWorld.FireScript(overlay, "OnHide")
    registry.NotifyListeners("tooltipMedia")
    Check(calls == 12, "hidden overview repainted on media registration")
    overlay:Show()
    MenuWorld.FireScript(overlay, "OnShow")
    state.Refresh()
    Check(calls == 16, "reopening the overview reused stale media")
    pictures.Paint = paint
end
-- Review 4: the editor's preview (grips, row buttons) sleeps under the looks.
Check(ui.preview and not ui.preview.frame:IsShown(), "the editor preview stays clickable under the looks")
-- Review 7: the unit pictures draw their bars with the tooltip's own vitals painter (it follows Tooltip details'
-- "Hide unit tooltip health bar" for the native bar, the health text and the resource bar).
do
    local unitTip, itemTip = state.overlay.tips[3].lookTip, state.overlay.tips[1].lookTip
    Check(unitTip.vitals and unitTip.vitals.health:IsShown() and not itemTip.vitals, "the Units picture has no real bars")
    local details = P.S.Config("tooltipDetails")
    local enabled, hidden = details.enabled, details.hideHealth
    details.enabled, details.hideHealth = true, true
    P.Refresh()
    state.Refresh()
    Check(not unitTip.vitals.health:IsShown(), "the Units picture ignores Hide unit tooltip health bar")
    local oldTarget = details.target
    local function TargetShown()
        for _, row in ipairs(unitTip.rows) do
            if row[1]:IsShown() and row[1]:GetText() == Tr("Target") then return true end
        end
        return false
    end
    details.target = true
    P.Refresh()
    state.Refresh()
    Check(TargetShown(), "the overview ignores Target")
    details.target = false
    P.Refresh()
    state.Refresh()
    Check(not TargetShown(), "the overview kept a disabled Target")
    details.target = oldTarget
    details.enabled, details.hideHealth = enabled, hidden
    P.Refresh()
    state.Refresh()
end
local NAMES = { "Current look", "Default", "Detailed", "Minimal", "Dense", "Blizzard" }
Check(#page.cards == #NAMES, ("%d cards, expected %d"):format(#page.cards, #NAMES))
for index, name in ipairs(NAMES) do
    Check(page.cards[index].card.name == name, "card " .. index .. " is not " .. name)
    Check(page.cards[index].picture.lookTip ~= nil, "card " .. name .. " has no tooltip picture")
end

do
    local current = page.cards[1].picture.lookTip
    Check(P.TooltipsKeys.Card().TypeStyle("item") == "suite" and not current.icon:IsShown()
        and not current.meta:IsShown(), "Current look turned a Units-only change into a detailed item")
    local large = state.overlay.tips[1]
    large:SetSize(340, 220)
    P.TooltipsLookPictures.Paint(large, nil, "item")
    Check(large.lookTip:GetWidth() * large.lookTip:GetScale() >= 260, "the large preview is still thumbnail size")
end

-- 2. Every card: written, one named undo step, marked, undone.
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, inner in pairs(value) do out[key] = Copy(inner) end
    return out
end
-- skipUnit: the unit bars' fields (a look keeps them; unitStyle is a kind's style, which looks set).
local function Same(a, b, skipUnit)
    for key, value in pairs(a) do
        if not (skipUnit and key:find("^unit") and key ~= "unitStyle") then
            local other = b[key]
            if type(value) == "table" and type(other) == "table" then
                for index = 1, math.max(#value, #other) do
                    if math.abs((value[index] or 0) - (other[index] or 0)) > 1e-6 then return false, key end
                end
            elseif value ~= other then
                return false, key
            end
        end
    end
    return true
end
local function Equal(a, b, skipUnit)
    local same, wrong = Same(a, b, skipUnit)
    if not same then return false, wrong end
    return Same(b, a, skipUnit)
end
local PRESET = { Default = "compact", Detailed = "detailed", Minimal = "minimal", Dense = "dense" }
local start = Copy(Layout())
local history = M.historyUndo
for index = 2, #page.cards do
    local frame = page.cards[index]
    local name, steps = frame.card.name, #history
    Click(frame)
    local saved = Layout()
    local tip, card = frame.picture.lookTip, P.TooltipsKeys.Card()
    local rich = card.TypeStyle("item") == "custom"
    local icon = rich and card.Setting("icon")
    Check(tip.icon:IsShown() == icon and tip.rule:IsShown() == (rich and card.Setting("rule"))
        and tip.meta:IsShown() == (rich and (card.Setting("level") or card.Setting("kind"))),
        name .. " header differs from the applied style")
    state.Refresh()
    for _, item in ipairs({ tip, state.overlay.tips[1].lookTip }) do
        if name == "Detailed" or name == "Blizzard" then
            local r, g, b = item.title:GetTextColor()
            Check(r == 0 and g == .44 and b == .87, name .. " ignored the item's rare quality")
        end
        local band = item.headerBackground
        local r, g, b, a = card.HeaderColor()
        if rich and a > 0 then
            local color = band and band.colorTexture
            Check(color and band:IsShown() and band:GetHeight() == card.HeaderHeight()
                and color[1] == r and color[2] == g and color[3] == b and color[4] == a,
                name .. " header background differs from the applied look")
        else
            Check(not (band and band:IsShown()), name .. " kept a header background")
        end
    end
    if icon then
        Check(tip.icon:GetWidth() == math.min(card.Setting("iconSize"), card.HeaderHeight() - 8),
            name .. " icon size differs from the applied style")
    end
    if name == "Default" then
        local sample = P.TooltipPreview.SAMPLES[P.TooltipPreview.KIND_SAMPLES.item]
        local expected = sample.name() .. ("  |T%d:15:15|t"):format(sample.icon)
        Check(tip.title:GetText() == expected and state.overlay.tips[1].lookTip.title:GetText() == expected,
            "Default omitted the enabled item header icon")
    end
    local preview = P.TooltipPreview
    local rows = preview.SAMPLES[preview.KIND_SAMPLES.item].rows
    if name == "Minimal" then
        rows = {}
        Check(tip.meta:IsShown(), "Minimal lost item level")
    elseif name == "Detailed" then
        rows = { rows[1], rows[2], rows[3], { "Versatility", "+84" }, { "Hero 4/6", "BoE" } }
    end
    Check(#tip.rows >= #rows, name .. " lacks item rows")
    Check(tip:GetHeight() == (rich and card.HeaderHeight() or 26) + 6 + #rows * 16 + 8,
        name .. " picture overrides the header height or row spacing")
    for i, row in ipairs(tip.rows) do
        local data = rows[i]
        Check(row[1]:IsShown() == (data ~= nil) and row[2]:IsShown() == (data ~= nil)
            and (not data or row[1]:GetText() == Tr(data[1]) and row[2]:GetText() == Tr(data[2])),
            name .. " differs from the item sample at row " .. i)
    end
    if PRESET[name] then
        Check(saved.preset == PRESET[name] and saved.presetBase == PRESET[name], "card " .. name .. " did not pick its preset")
    else
        Check(not Equal(saved, start), "card " .. name .. " wrote nothing")
    end
    Check(#history == steps + 1 and history[#history].label == Tr("%s, Look: %s"):format(Tr("All tooltips"), Tr(name)),
        "card " .. name .. " is not one named undo step")
    Check(LookPage.Selected(page) == frame.card.key and frame.selected and frame.note:GetText() == Tr("Selected"),
        "card " .. name .. " is not marked")
    for _, other in ipairs(page.cards) do
        Check(other == frame or not other.selected, "card " .. other.card.name .. " is marked beside " .. name)
    end
    Check(M.Undo(), "card " .. name .. " did not undo")
    local back, wrong = Equal(start, Layout())
    Check(back, "card " .. name .. " did not undo " .. tostring(wrong))
end
-- Blizzard: the tooltip layout the MSUF Blizzard setup installs, saved as the installer saves it (not the unit bars).
do
    local profile = P.Suite.Presets.SetupProfile({ suite = { modules = {} } }, "blizzard")
    local wanted = P.Suite.CopyValue(profile.suite.modules.tooltipAppearance.tooltipLayout)
    Check(wanted.fillColor and wanted.borderColor and wanted.preset == "custom", "the MSUF Blizzard setup has no tooltip look")
    -- An unconfigured profile (Skinning's old layout not imported yet).
    P.S.Config(ID).configured = false
    assert(M.SyncExternalHistoryState(), "no undo baseline")
    local historyWrite, labels = P.WithHistory, {}
    P.WithHistory = function(label, ...)
        labels[#labels + 1] = label
        return historyWrite(label, ...)
    end
    Click(page.cards[6])
    P.WithHistory = historyWrite
    Check(#labels == 1 and labels[1] == history[#history].label, "Blizzard sent competing footer labels")
    local same, wrong = Equal(wanted, Layout(), true)
    Check(same, "Blizzard did not write the setup's " .. tostring(wrong))
    -- Review 3: the pick is the player's; the one-time import of the old skin layout must not replace it.
    Check(P.Get(ID, "configured") == true, "Blizzard left the profile unconfigured")
    Check(M.Undo() and Equal(start, Layout()), "Blizzard did not undo")
end
-- Current look after a pick brings back the first values, and its note says so.
Click(page.cards[3])
Check(page.cards[1].note:GetText() == Tr("As it was before"), "Current look does not say it holds the start")
Click(page.cards[1])
-- What the tooltips show: a field left out reads its default (a preset pick saves the unit bars' defaults).
local function Effective(layout)
    local out = Copy(layout)
    for field, default in pairs(P.Suite.TooltipAppearance.defaults.tooltipLayout) do
        if out[field] == nil then out[field] = Copy(default) end
    end
    return out
end
local back, wrong = Equal(Effective(start), Effective(Layout()))
Check(back and LookPage.Selected(page) == LookPage.CURRENT, "Current look did not bring back " .. tostring(wrong))

-- 3. "Where do they appear?": each tile writes the position settings, is marked, undoes.
local tiles = page.rows[1].items
-- Review 6: In the corner is the fixed corner (mode 3, moved in MSUF Edit Mode); mode 1 is Blizzard's place.
local TILES = { mouse = { 2, 1 }, corner = { 3, 1 }, thing = { 1, 5 }, blizzard = { 1, 1 } }
Check(#tiles == 4 and page.rows[1].row.title == "Where do they appear?", "the place row is not four tiles")
local function Details(key) return P.Get("tooltipDetails", key) end
local before = { Details("anchor"), Details("unitFrameAnchor"), Details("enabled") }
for _, tile in ipairs(tiles) do
    local want, steps = TILES[tile.item.key], #history
    Click(tile)
    Check(Details("anchor") == want[1] and Details("unitFrameAnchor") == want[2] and Details("uiElementAnchor") == want[2]
        and Details("worldUnitAnchor") == 1 and Details("worldObjectAnchor") == 1,
        "tile " .. tile.item.name .. " did not write the position")
    Check(want[1] == 1 and want[2] == 1 or Details("enabled") == true, "tile " .. tile.item.name .. " left the placing off")
    Check(#history <= steps + 1 and tile.selected, "tile " .. tile.item.name .. " is not marked or not one step")
    for _, other in ipairs(tiles) do
        Check(other == tile or not other.selected, "tile " .. other.item.name .. " is marked beside " .. tile.item.name)
    end
    if #history == steps + 1 then
        Check(M.Undo(), "tile " .. tile.item.name .. " did not undo")
        Check(Details("anchor") == before[1] and Details("unitFrameAnchor") == before[2] and Details("enabled") == before[3],
            "tile " .. tile.item.name .. " did not undo")
    end
end

-- The look canvas has its own controls while the editor is asleep.
do
    local board = state.overlay
    Check(board.zoom and board.fit and board.help and board.snap and board.animate, "missing look canvas tools")
    Check(not P.TooltipKinds.button:IsShown(), "All shows an unusable copy action")
    Check(board.tips[3].lookTip.vitals.parent ~= board.tips[3].lookTip, "bars still hang from the outer edge")
    Check(board.tips[4].lookTip.title:GetText() == Tr("Boss Enemy"), "generic enemy")
end
-- 4. Looks <-> editor.
Click(page.wide)
Check(not page.frame:IsShown() and ui.elementPanel:IsShown() and ui.inspector:IsShown() and not state.overlay:IsShown()
    and P.EditorRegistry.Scope(mod) == "all", "For all tooltips does not show the shared settings on All tooltips")
for index, button in ipairs(ui.selector.buttons) do
    if ui.headOpts.values[index].value == "all" then MenuWorld.FireScript(button, "OnClick", "LeftButton") end
end
Check(LooksShown() and state.overlay:IsShown(), "a click on All tooltips does not bring the looks back")
Click(state.overlay.tips[3])
Check(P.EditorRegistry.Scope(mod) == "unit" and not page.frame:IsShown() and ui.elementPanel:IsShown()
    and not state.overlay:IsShown(), "a click on the Units tooltip does not open the Units tab")
do
    local preview = Page.preview
    Check(mod.inspector.Part(ui).key == "lines", "Units did not open Lines")
    Check(P.TooltipKinds.button:GetText() == Tr("Copy...") and P.TooltipKinds.reset:IsShown(), "Units actions")
    Check(preview.hint:GetText() == Tr("Click a part to change it") and preview.snap:IsShown(), "Units tools")
    Check(preview.vitals.parent ~= preview.frame, "Units bars outside")
    Check(#preview.chips == 6 and preview.chips[1]:IsVisible(), "missing sample choices")
    Click(preview.chips[3])
    Check(P.TooltipPreview.SAMPLES[preview.selected].label == "Other player", "Other player sample")
    Click(preview.chips[4])
    Check(P.TooltipPreview.SAMPLES[preview.selected].label == "NPC", "NPC sample")
    Click(preview.chips[1])
    Check(P.TooltipPreview.SAMPLES[preview.selected].name() == "Thrynn", "player sample")
    local homes = P.TooltipsHomesData.homes
    Check(homes[4].sub == "Color, title, realm, font" and homes[9].sub == "Color, class color, size", "parts wording")
    for _, index in ipairs({ 1, 3, 5 }) do Check(mod.adapter.HomeValue(homes[index], "unit"), "missing summary") end
    Check(mod.registry.Setting("tooltipMPlusScore:enabled").label == "Mythic+ score"
        and mod.registry.Setting("tooltipDetails:unitIdentityIcons").label == "Class/PvP icons", "long tile names")
end
mod.adapter.SetScope("all")
Check(LooksShown(), "back on All tooltips the looks do not show")
-- A jump into the editor (search hit, link) leaves the looks.
do
    local card, skin = P.TooltipsKeys.Card()
    local key = "skin:theme.tooltipLayout.paletteDirection"
    local palette, gradient, direction = card.Setting("palette"), card.Setting("paletteGradient"), card.Setting("paletteDirection")
    card.Set("palette", true)
    card.Set("paletteGradient", true)
    assert(mod.nav.Reveal(key, { quiet = true }))
    local row = assert(mod.allSettings.Current(ui).rowByKey[key])
    assert(#row.widgets == 4, "tooltip direction did not open a pad")
    local initial
    for i, wanted in ipairs({ "VERTICAL", "LEFT", "HORIZONTAL", "DOWN" }) do
        Click(row.widgets[i])
        assert(card.Setting("paletteDirection") == wanted, "tooltip axis did not change to " .. wanted)
        local fill = { skin.TooltipPalette.Fill({}, .8) }
        initial = initial or fill
        local flipped = i == 2 or i == 4
        assert(fill[10] == ((i == 1 or i == 4) and "VERTICAL" or "HORIZONTAL"))
        for channel = 1, 4 do
            assert(fill[channel] == initial[flipped and channel + 4 or channel], "tooltip lost color or opacity")
        end
    end
    card.Set("paletteDirection", direction)
    card.Set("paletteGradient", gradient)
    card.Set("palette", palette)
end
Check(mod.nav.SelectPart("border"), "the border part did not open")
Check(not page.frame:IsShown() and ui.inspector:IsShown(), "a jump to the border does not leave the looks")
mod.adapter.SetScope("item")
mod.adapter.SetScope("all")
Check(LooksShown(), "the looks do not come back after a jump")
Check(ui.preview.frame:IsShown() == false, "the editor preview woke under the looks")

-- Review 5: a click on the card title opens its settings, not the looks (the frame is on every kind's tab too).
do
    local preview = P.TooltipsPage.preview
    Click(page.cards[3])
    mod.adapter.SetScope("item")
    Check(ui.preview.frame:IsShown(), "the editor preview does not come back on the Items tab")
    preview.kit:Select(preview.handles.title)
    P.Refresh()
    Check(P.EditorRegistry.Scope(mod) == "item" and not page.active and ui.inspector:IsShown()
        and preview.kit:Selected() == preview.handles.title, "a title click on Items opened the looks, not its settings")
    preview.kit:Release()
    M.Undo()
    mod.adapter.SetScope("item")
    mod.adapter.SetScope("all")
end

-- Review 1: Maximize and Restore keep a copy of the page each; the copy on screen is the one the tabs drive.
do
    local first = state
    M.frame._msuf2WindowState = "maximized"
    M.SelectPage("home")
    M.SelectPage("suite_tooltips")
    local copy = P.TooltipsPage.looks
    Check(copy and copy ~= first, "Maximize did not build its own copy of the page")
    M.frame._msuf2WindowState = nil
    M.SelectPage("home")
    M.SelectPage("suite_tooltips")
    -- The game runs OnShow on the shown copy's frames; this world runs it on the page wrapper only.
    MenuWorld.FireScript(first.ui.body, "OnShow")
    Check(P.TooltipsPage.looks == first and P.TooltipsPage.ui == first.ui, "Restore left the maximized copy in charge")
    mod.adapter.SetScope("unit")
    Check(not first.page.frame:IsShown() and first.ui.elementPanel:IsShown(), "after Restore Units still shows the looks")
    mod.adapter.SetScope("all")
    Check(first.page.active, "after Restore All tooltips does not show the looks")
end

-- 5. Reset page: Shape is a setting of this page beside the card's fields and the helpers' switches.
do
    local ROUNDED, rule, card = 3, P.catalog[ID].rules.uiShape, P.TooltipsKeys.Card()
    local width, titles = card.Setting("borderWidth"), P.Get("tooltipDetails", "titles")
    local function Holds(shape, border, shown)
        return P.Get(ID, "uiShape") == shape and card.Setting("borderWidth") == border and P.Get("tooltipDetails", "titles") == shown
    end
    Check(rule.choices[ROUNDED] == "Rounded" and Holds(rule.default, width, titles), "fixture: the page is not at its defaults")
    Check(P.Set(ID, "uiShape", ROUNDED) and P.TooltipsKeys.SetCard("borderWidth", width + 2)
        and P.Set("tooltipDetails", "titles", not titles), "the page's settings cannot be changed")
    Check(Suite.Shape.Family("tooltips") == "rounded" and mod.rows.Changed("uiShape"), "Rounded tooltips are not drawn")
    Check(M.ResetPageToDefaults("suite_tooltips"), "the Tooltips page reset was refused")
    Check(card.Setting("borderWidth") == width and P.Get("tooltipDetails", "titles") == titles, "the reset kept the look or a helper")
    Check(P.Get(ID, "uiShape") == rule.default and Suite.Shape.Family("tooltips") == "square" and not mod.rows.Changed("uiShape"),
        "the Tooltips page reset kept Shape = " .. rule.choices[P.Get(ID, "uiShape")])
    M.Undo()
    Check(Holds(ROUNDED, width + 2, not titles), "one Undo does not bring back what the reset changed")
end
print(("Tooltips looks %s: %d checks passed"):format(flavor, checks))
