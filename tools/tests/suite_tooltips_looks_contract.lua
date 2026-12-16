-- The Tooltips page's look tab (Pages/Appearance/TooltipsLooks.lua on Menu/LookPage.lua), on the real host page:
--   1. the first visit of All tooltips shows the look cards (Current look, Default, Detailed, Minimal, Dense,
--      Blizzard) beside the four kind tooltips;
--   2. every card writes what it shows as one named undo step, is marked, and undoes; a preset card is what the old
--      Tooltip layout preset row wrote, Blizzard is the preset's tooltip layout; Current look brings back the start;
--   3. every "Where do they appear?" tile writes the position settings, is marked, and undoes;
--   4. "For all tooltips", a kind tooltip's click, a kind tab, the All tooltips tab and a jump into the editor
--      switch between the looks and the editor.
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
MenuWorld.FireScript(state.overlay, "OnShow")
-- The preview column stands beside the looks (Menu/LookPage.lua) and the kinds cover exactly it.
local cols = ui.columns
local gap = cols.gap or cols.previewX - cols.list
Check(select(4, ui.previewColumn:GetPoint(1)) == cols.list + gap + cols.inspector + gap
    and state.overlay:GetParent() == ui.previewColumn, "the four kinds do not stand in the preview column")
for _, tip in ipairs(state.overlay.tips) do
    Check(tip.label:GetText() ~= nil and tip.lookTip ~= nil, "the " .. tip.kind .. " tooltip is not drawn")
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
    state.Refresh()
    Check(not unitTip.vitals.health:IsShown(), "the Units picture ignores Hide unit tooltip health bar")
    details.enabled, details.hideHealth = enabled, hidden
    state.Refresh()
end
local NAMES = { "Current look", "Default", "Detailed", "Minimal", "Dense", "Blizzard" }
Check(#page.cards == #NAMES, ("%d cards, expected %d"):format(#page.cards, #NAMES))
for index, name in ipairs(NAMES) do
    Check(page.cards[index].card.name == name, "card " .. index .. " is not " .. name)
    Check(page.cards[index].picture.lookTip ~= nil, "card " .. name .. " has no tooltip picture")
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
    Click(page.cards[6])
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
mod.adapter.SetScope("all")
Check(LooksShown(), "back on All tooltips the looks do not show")
-- A jump into the editor (search hit, link) leaves the looks.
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
print(("Tooltips looks %s: %d checks passed"):format(flavor, checks))
