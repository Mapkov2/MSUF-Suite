local root = assert(arg[1], "repository root required")

local function Widget()
    local object = {}
    function object:SetTexture(file) self.file = file end
    function object:SetPoint() end
    function object:SetSize(width, height) self.width, self.height = width, height end
    function object:ClearAllPoints() end
    function object:SetScript(event, callback) self[event] = callback end
    function object:SetEnabled() end
    function object:SetAlpha() end
    function object:RegisterForClicks() end
    function object:RegisterForDrag() end
    return object
end

local bounds = { card = { x = 0, y = 0 }, row = { x = 0, y = 0 } }
local ns = { GearActions = {}, Host = { CharacterTabs = { PositionBounds = bounds } }, Suite = {} }
assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/GroupLayout.lua"))("MSUF_Suite_CharacterPanel", ns)
function ns.GroupLayout.UpdateScroll() return 0 end
local selected, managed, equipped
function ns.GearActions.HasProfile() return false end
function ns.GearActions.Select(_, row) selected = row end
function ns.GearActions.Manage(_, _, row) managed = row end
function ns.GearActions.Equip(_, row) equipped = row end
assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/GearSetsView.lua"))("MSUF_Suite_CharacterPanel", ns)
-- Use the rail style from View.lua. Only the widget renderer is synthetic.
local function Noop() end
local function Visible(widget, shown) widget.shown = shown end
local function Place(widget, x, y, width, height)
    widget.x, widget.y = x, y
    widget:SetSize(width, height)
end
MSUFSuite = { Suite = { CharacterHeader = { Width = 940, Height = 62, CaptionWidth = 140 }, CreateTexture = Widget } }
ns.Window, ns.GroupLayout.Gap = {}, 5
function ns.BindViewWidgets()
    return Noop, Noop, Widget, Widget, Place, Noop, Widget, Noop, Noop, Noop, Visible, Noop
end
assert(loadfile(root .. "/MSUF_Suite_CharacterPanel/View.lua"))("MSUF_Suite_CharacterPanel", ns)
local style
function ns.GroupLayout.ShowList(_, _, _, _, _, _, setStyle) style = setStyle end
ns.View.ShowRailGroups({ rail = {} }, {}, false, false)

local active = { id = 1, name = "Test set", equipped = true }
local session = { rows = { active }, selected = active, selectedID = 1, revision = 1, canCreate = true }
local pane = Widget()
pane.parent, pane.title, pane.blank, pane.new = Widget(), Widget(), Widget(), Widget()
pane.selectedActions, pane.equip, pane.save = Widget(), Widget(), Widget()
pane.slots, pane.edit, pane.manage = Widget(), Widget(), Widget()
local view = { setPane = pane, setManager = session }
local rail = { view = view, parent = pane.parent, scroll = Widget() }
view.rail = rail
pane.list = { view = view, pane = pane, style = style, canvas = Widget(), scroll = Widget(), width = style.width - 16, buttons = {} }
ns.GearSetsView.ShowList(rail, nil, {}, false, false, style)
assert(pane.title.shown and pane.height == style.height and pane.list.scroll.height == pane.list.height)
local check = pane.list.buttons[1].check
assert(check.shown and check.file == [[Interface\Buttons\UI-CheckBox-Check]], "the equipped set needs the native check texture")
local button = pane.list.buttons[1]
button:OnClick("RightButton")
assert(selected == active and not managed, "right click should select without opening the menu")
button:OnClick("LeftButton")
assert(managed == active, "left click should open the equipment set menu")
button:OnDoubleClick("LeftButton")
assert(not equipped, "double left click equipped the set")
button:OnDoubleClick("RightButton")
assert(equipped == active, "double right click did not equip the set")
view.railTabsShown = true
ns.GearSetsView.ShowList(rail, nil, {}, false, false, style)
assert(not pane.title.shown and pane.height == style.height - 30 and pane.list.scroll.height == pane.list.height)
assert(pane.manage.y + pane.manage.height <= pane.height and check.shown, "the equipment rail did not fit below its tabs")
active.equipped, session.revision = false, 2
ns.GearSetsView.ShowList(rail, nil, {}, false, false, style)
assert(not check.shown, "an unequipped set kept its checkmark")
print("equipment set checkmark shows the native texture only for the equipped set")
