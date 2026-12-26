local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, M, Widget = F.optionsNS, F.M, F.Widget
UIParent:SetSize(1920, 1080)
M.scrollFrame = Widget("ScrollFrame")
M.scrollFrame:SetSize(1200, 650)
local function Build(page)
    local ctx = { key = page, width = 1200, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        entry = { sections = {} }, wrapper = CreateFrame("Frame", nil, UIParent) }
    if page ~= "suite_chat" then function ctx:AddResizeCallback(fn) self.resize = fn end end
    F.SetCurrent(ctx)
    M.pages[page].build(ctx)
end
local failures = {}
local function Check(ok, why)
    if not ok then failures[#failures + 1] = why end
end

local function Resize(editor, width)
    M.scrollFrame:SetWidth(width)
    M.scrollFrame:GetScript("OnSizeChanged")(M.scrollFrame)
    editor.body:SetSize(width - (editor.canvas and 32 or 24), 650)
    editor:Layout()
end

local function CheckFit(editor, id)
    Resize(editor, 790)
    local c, preview = editor.columns, editor.previewColumn or editor.canvas
    Check(c.stacked and c.preview == editor.body:GetWidth() and preview.points[1][5] < 0
        and c.list >= 200 and c.inspector >= 400, id .. " squeezed preview or rails at narrow width")
    Resize(editor, 1250)
    Check(not editor.columns.stacked and editor.columns.preview >= 320, id .. " stayed stacked after widening")
end

Build("suite_chat")
local mod = P.EditorShell.Module("chat")
local ui = mod.nav.ui
local bar, list = ui.selector, ui.elementPanel
function bar:GetValue() return self.value end
Check(not bar.more.tooltip, "More tabs still opens a second list over the toolbar")
mod.nav.SelectPart("bubbles")
Resize(ui, 790)
bar:SetWidth(210)
bar:GetScript("OnSizeChanged")(bar)
Check(bar.more:IsShown() and bar.more.active and bar:GetValue() == "bubbles", "speech bubbles did not move into overflow")
ui.preview.chat.viewport:GetScript("OnShow")(ui.preview.chat.viewport)
Check(bar.more.active and list.model.Current(ui).home.tab == "bubbles" and ui.inspector.home.tab == "bubbles",
    "reopening a hidden tab lost its selection")
-- A retained tab can settle before the old preview selection is released.
mod.adapter.SetHomesTab(ui, "chat")
ui.body:GetScript("OnShow")(ui.body)
ui.preview.chat.viewport:GetScript("OnShow")(ui.preview.chat.viewport)
local active = mod.allSettings.Current(ui)
Check(bar:GetValue() == "chat" and list.model.Current(ui).home.tab == "chat" and
    active and mod.homes.Shown(ui, active.focus).tab == "chat", "reopen left a different tab in the inspector")
list.clip:SetSize(ui.columns.list - 2, 600)
P.ElementList.BuildRest(list)
P.ElementList.Layout(list)
for _, row in ipairs(list.rows) do
    if row.def.home.key == "window" then
        Check(row.status.points[1][4] <= -8, "home count touches scroll thumb")
        Check(row.sub:GetText() == row.subText, "window subtitle clipped")
    elseif row.def.home.key == "words" then
        Check(row.text:GetWidth() >= row.text:GetUnboundedStringWidth(), "Highlighted words wraps")
    end
end
local popupScale
P.S.Confirm = function() end
P.S.StyledContextMenu = function(_, palette) popupScale = palette.scale end
for _, zoom in ipairs({ 1.2, 1.45 }) do
    bar.more.GetEffectiveScale = function() return zoom end
    bar.more:GetScript("OnClick")(bar.more)
    Check(popupScale == zoom, "More tabs ignores menu zoom")
end
CheckFit(ui, "chat")
for _, entry in ipairs({ { "suite_bags", "bags" }, { "suite_tooltips", "tooltipAppearance" },
    { "suite_hud", "xpBar" }, { "suite_nameplates", "nameplates" } }) do
    -- This fixture has no tooltip skin engine. Supply just its column to the real page.
    local attach = P.EditorShell.Attach
    if entry[2] == "tooltipAppearance" then
        P.EditorShell.Attach = function(ctx, spec)
            spec.preview = function(_, parent) return { frame = CreateFrame("Frame", nil, parent) } end
            return attach(ctx, spec)
        end
    end
    Build(entry[1])
    P.EditorShell.Attach = attach
    if entry[2] == "bags" then P.EditorShell.Module("bags").nav.SelectPart("bank") end
    if entry[2] == "xpBar" then
        local page = P.HUDMenu.ui
        local overview = P.HUDMenu.Choose(page, "all")
        Resize(overview, 790)
        Check(overview.columns.stacked and overview.stage:GetWidth() == overview.body:GetWidth(), "HUD screen squeezed")
        local section = page.body:GetParent()
        local before = section:GetHeight()
        Resize(P.HUDMenu.Choose(page, "xpBar"), 790)
        Check(section:GetHeight() > before, "HUD page has no room for its preview")
        P.HUDMenu.Choose(page, "all")
        Check(section:GetHeight() == before, "HUD overview kept another tab's extra height")
        P.HUDMenu.Choose(page, "xpBar")
    end
    if entry[2] == "nameplates" then P.NameplatesWorkspace.Open("enemy") end
    local editor = P.EditorShell.Module(entry[2]).nav.ui
    if entry[2] == "nameplates" then
        editor.compact = false
        local chip = editor.inspector.chip
        chip.text.GetStringWidth = function() return 550 end
        chip.text.GetStringHeight = function() return 32 end
        Resize(editor, 790)
        Check(chip:IsShown() and chip:GetHeight() >= 32, "Applies to cuts its second line")
    end
    CheckFit(editor, entry[2])
end

-- Buttons right of the first column stay inside a feature whose menu window was made narrower.
local V, getSpellName = P.QoLView, C_Spell.GetSpellName
UnitClass = function() return "Warrior", "WARRIOR", 1 end
C_Spell.GetSpellName = function(spell) return "Spell " .. spell end
local function Edge(widget, side)
    local width, first = widget:GetParent():GetWidth()
    for _, point in ipairs(widget.points) do
        local at, relative, _, x = point[1], point[3], nil, point[4]
        if type(point[2]) == "number" then relative, x = at, point[2] end
        x = x + (relative:find("RIGHT") and width or relative:find("LEFT") and 0 or width / 2)
        if at:find(side) then return x end
        first = first or x
    end
    return side == "RIGHT" and first + widget:GetWidth() or first - widget:GetWidth()
end
local function CheckFeature(id, match, count)
    local group = assert(V.FindFeature(id))
    local ctx = { key = V.GetFeaturePage(group), width = 1200, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        entry = { sections = {} } }
    function ctx:AddResizeCallback() end
    local details, buttons, button = Widget("Frame"), {}, P.Button
    details:SetWidth(1100)
    P.Button = function(c, parent, label, ...)
        local made = button(c, parent, label, ...)
        if label:find(match) then buttons[#buttons + 1] = made end
        return made
    end
    local sectionId = V.FeatureSectionId(group)
    local _, rules = V.FeatureRules(group)
    V.BuildFeatureDetails(ctx, details, group, sectionId, 1100, {}, rules, "", function() end)
    P.Button = button
    Check(#buttons == count, id .. " built " .. #buttons .. " buttons")
    for _, made in ipairs(buttons) do
        local parent = made:GetParent()
        for _, width in ipairs({ 1100, 640 }) do
            parent:SetWidth(width)
            local left, right = Edge(made, "LEFT"), Edge(made, "RIGHT")
            Check(left >= 16 and right <= width - 16 and right - left >= 100,
                id .. ": a button spans " .. left .. " to " .. right .. " in " .. width)
        end
    end
end
CheckFeature("macroBuilder", "^Create macro$", #P.Suite.ConsumableMacros)
CheckFeature("combatMovementCue", "Spell %d", 4)
C_Spell.GetSpellName = getSpellName
assert(#failures == 0, table.concat(failures, ", "))
