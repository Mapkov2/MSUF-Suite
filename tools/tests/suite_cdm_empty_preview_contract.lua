local root, flavor = assert(arg[1]), arg[2] or "Mainline"
assert(flavor == "Mainline" or flavor == "Forever")
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
Suite.Client.isForever = arg[2] == "Forever"
local enableMouse = Widget.EnableMouse
Widget.EnableMouse = function(self, value)
    self.feedbackMouse = value
    return enableMouse(self, value)
end
local config = S.Config(ID)
module.config, module.context, module.active = config, S.NewContext(ID), true
module:Enable(); Run()
config.c1_on = true
config.listsData = assert(Codec.EncodeLists({v=1, specs={[62]={c1={}}}}))
local saved = config.listsData
module:Refresh(); Run()
assert(not C.plans.c1 or #C.plans.c1.entries == 0, "empty bar contains icons during normal play")
local picked
assert(S.CooldownManagerSetPreview(true, function(slot) picked = slot end))
Run()
local plan = assert(C.plans.c1, "missing custom plan: on=" .. tostring(C.views.c1 and C.views.c1.on) .. ", preview=" .. tostring(C.state.preview))
assert(#plan.entries == 3 and plan.entries[1].src == "p", "empty preview has no layout samples")
local order = C.Catalog.order
C.Catalog.order = {}
C.Preview.Decorate()
for _, entry in ipairs(plan.entries) do
    assert(entry.texture ~= C.Const.QUESTION_ICON, "empty preview still shows unexplained question marks")
end
C.Catalog.order = order
local texture = C.Catalog.RecordTexture
C.Catalog.RecordTexture = function() return C.Const.QUESTION_ICON end
C.Preview.Decorate()
for _, entry in ipairs(plan.entries) do
    assert(entry.texture ~= C.Const.QUESTION_ICON, "unavailable catalog texture became a sample question mark")
end
C.Catalog.RecordTexture = texture
C.Preview.PaintLabels()
local label = assert(C.Preview.labels.c1)
assert(label:IsShown() and label.label.text:find("empty bar: add spells", 1, true), "empty preview lacks its explanation")
label.scripts.OnClick(label)
assert(picked == "c1", "empty preview cannot open its bar settings")
local before = writes
C.Preview.PaintLabels()
assert(before == writes, "unchanged empty labels repaint")
assert(S.CooldownManagerSetPreview(false))
assert(not C.bars.c1.shown and not label:IsShown(), "closing the editor retained samples until a later frame")
Run()
for _, current in pairs(C.plans) do
    for _, entry in ipairs(current.entries) do assert(entry.src ~= "p", "sample entered the normal runtime") end
end
assert(config.listsData == saved, "preview cleanup changed the user's spell lists")
S.editMode = true; module:Refresh(); Run()
assert(label:IsShown() and label.feedbackMouse == false, "Edit Mode sample label must allow mover drags")
picked = nil; label.scripts.OnClick(label)
assert(picked == nil, "Edit Mode label retained the options callback")
S.editMode = false; module:Refresh(); Run()
assert(#C.plans.c1.entries == 0 and not label:IsShown(), "leaving Edit Mode retained sample icons")
S.CooldownManagerSetPreview(true, function() end); Run()
combat = true; Fire("PLAYER_REGEN_DISABLED")
assert(not label:IsShown(), "combat retained an interactive sample label")
S.CooldownManagerSetPreview(false); Run()
assert(#C.plans.c1.entries == 0, "closing in combat retained an empty sample")
combat = false; Fire("PLAYER_REGEN_ENABLED")
-- An Empty space in front of spells is the player's own slot, not a sample.
config.c1_tooltips = true
config.listsData = assert(Codec.EncodeLists({v=1, specs={[C.state.specID]={c1={"x1","s101"}}}}))
S.editMode = true; module:Refresh(); Run()
local space, spell = C.plans.c1.entries[1], C.plans.c1.entries[2]
assert(space.key == "x1" and space.blank and spell.key == "s101" and space.icon.layShown, "the space lost its slot in the preview")
assert(space.icon.lastTex == "Interface\\Buttons\\UI-Quickslot2", "the space shows a class spell's icon: " .. tostring(space.icon.lastTex))
assert(not label:IsShown(), "Edit Mode calls a bar with spells empty")
S.editMode = false; module:Refresh(); Run()
assert(not space.icon.layShown, "the space draws an icon in normal play")
assert(S.CooldownManagerSetPreview(true, function() end, function() end)); Run()
assert(label:IsShown() and label.label.text == "Custom bar 1", "options call a bar with spells empty: " .. label.label.text)
local screen = { items = {}, keys = {}, tiles = {} }
assert(S.CooldownManagerEditorBar("c1", screen) and screen.keys[1] == "x1" and screen.keys[2] == "s101",
    "the screen editor cannot reach the space")
local tip = {}
local setText, addLine = GameTooltip.SetText, GameTooltip.AddLine
GameTooltip.SetText = function(_, text) tip[#tip + 1] = text end
GameTooltip.AddLine = function(_, text) tip[#tip + 1] = text end
GameTooltip_SetDefaultAnchor = GameTooltip_SetDefaultAnchor or function() end
space.icon.scripts.OnEnter(space.icon)
GameTooltip.SetText, GameTooltip.AddLine = setText, addLine
assert(#tip == 1 and tip[1] == "Empty space", "the space's tooltip: " .. table.concat(tip, " / "))
local owned = GameTooltip.IsOwned
GameTooltip.IsOwned = function(_, frame) return frame == space.icon end
C.Icons.SetBarMouse("c1", false)
assert(not GameTooltip:IsShown(), "transparent bar retained hover")
C.Icons.SetBarMouse("c1", true)
space.icon.scripts.OnEnter(space.icon)
space.icon.scripts.OnHide(space.icon)
assert(not GameTooltip:IsShown(), "hidden icon retained hover")
GameTooltip.IsOwned = owned
S.CooldownManagerSetPreview(false)
assert(C.bars.c1.shown, "closing the editor hid a bar with spells for a frame")
Run()
assert(C.bars.c1.shown and C.plans.c1.entries[2].icon.layShown and not C.plans.c1.entries[1].icon.layShown)
module.active = false; module:Disable()
print("empty CDM preview labels, neutral slots, immediate cleanup and unchanged lists passed: " .. tostring(arg[2]))
end)() end
]=], "------------------------------------------------------------------ enable: capture")
