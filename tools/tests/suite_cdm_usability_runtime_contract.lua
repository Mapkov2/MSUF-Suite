local root = assert(arg[1], "repository root required")
local flavor = arg[2] or "Mainline"
assert(flavor == "Mainline" or flavor == "Forever")
-- Usability changes exercise the real controller, event map, movers and
-- pooled preview frames, including zero writes on an unchanged repaint.
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
local CDM, KEYS = Suite.CDM, Suite.CDM.KEYS
Suite.Client.isForever = arg[2] == "Forever"
local config = S.Config(ID)
module.config, module.context, module.active = config, S.NewContext(ID), true
SecureCmdOptionParse = Evaluate
module:Enable()
Run()
assert(C.Effects.RecommendationFrame() == nil, "an off assisted icon created frames")
module:RegisterMovers()
local function Controls(slot)
    local found = {}
    for _, control in ipairs(elements[slot].extraControls) do found[control.id] = control end
    return found
end
assert(Controls("bar").barWidth and Controls("bar").barHeight and not Controls("bar").size,
    "Buff bars need timer dimensions in Edit Mode")

do
    local FREE = CDM.ANCHOR.FREE
    local first, second = KEYS.ess, KEYS.uti
    local saved = { config.ess_anchor, config.uti_anchor, config.ess_x, config.ess_y, config.uti_x, config.uti_y }
    S.editMode = true
    for _, parent in ipairs({ "ess", "uti" }) do
        local child = parent == "ess" and "uti" or "ess"
        local p, c = KEYS[parent], KEYS[child]
        config[p.anchor], config[c.anchor] = FREE, FREE + CDM.SLOT_INDEX[parent]
        config[p.x], config[p.y], config[c.x], config[c.y] = 100, -200, 10, -15
        module:Refresh(); Run()
        local mover = elements[parent]
        local childFrame = C.bars[child].frame
        local point, startX, startY = childFrame.point[2], childFrame.point[4], childFrame.point[5]
        assert(point == C.bars[parent].frame and mover and elements[child], "the linked pair must have two movers")
        local start = mover.captureState()
        local move = { state = start, deltaX = 30, deltaY = -20, phase = "drag" }
        assert(mover.movePosition(move))
        assert(childFrame.point[2] == point and childFrame.point[4] == startX - 30 and childFrame.point[5] == startY + 20,
            "dragging " .. parent .. " must leave " .. child .. " at its original screen position")
        assert(config[c.x] == 10 and config[c.y] == -15, "drag preview wrote the linked bar's saved offset")
        move.phase = "commit"
        assert(mover.movePosition(move))
        assert(config[p.x] == 130 and config[p.y] == -220 and config[c.x] == -20 and config[c.y] == 5
            and config[c.anchor] == FREE + CDM.SLOT_INDEX[parent], "commit must persist the independent position")
        assert(mover.restoreState(start))
        assert(config[p.x] == 100 and config[p.y] == -200 and config[c.x] == 10 and config[c.y] == -15,
            "undo must restore both bars' offsets")
        module:Refresh(); Run()
        local childMover = elements[child]
        assert(childMover.movePosition({ state = childMover.captureState(), deltaX = -10, deltaY = 12, phase = "commit" }))
        assert(config[p.x] == 100 and config[p.y] == -200 and config[c.x] == 0 and config[c.y] == -3,
            "moving the attached bar must leave its parent alone")
        -- A Shift-click group: the host moves the parent and leaves the attached bar, which rides on it, alone.
        local previousHost, group = MSUF_EM2, { ["external:msufsuite.cooldownmanager:ess"] = true,
            ["external:msufsuite.cooldownmanager:uti"] = true }
        MSUF_EM2 = { Movers = { GroupOf = function(key) return group[key] and group end } }
        config[c.x], config[c.y] = 10, -15
        module:Refresh(); Run()
        start = mover.captureState()
        move = { state = start, deltaX = 1, deltaY = -2, phase = "preview" }
        assert(mover.movePosition(move) and childFrame.point[2] == point and childFrame.point[4] == startX
            and childFrame.point[5] == startY, "dragging the pair as a group held the attached bar back")
        move.phase = "commit"
        assert(mover.movePosition(move) and config[p.x] == 101 and config[p.y] == -202 and config[c.x] == 10
            and config[c.y] == -15, "moving the pair as a group changed the spacing of its bars")
        assert(mover.restoreState(start) and config[p.x] == 100 and config[c.x] == 10, "undo lost the group's position")
        group["external:msufsuite.cooldownmanager:" .. child] = nil
        assert(mover.movePosition({ state = mover.captureState(), deltaX = 1, phase = "commit" }) and config[p.x] == 101
            and config[c.x] == 9, "a bar grouped with another element no longer leaves the attached bar in place")
        MSUF_EM2 = previousHost
        config[p.x], config[c.x] = 20, -3998
        module:Refresh(); Run()
        start = mover.captureState()
        assert(mover.movePosition({ state = start, deltaX = 40, phase = "commit" }))
        assert(config[p.x] == 22 and config[c.x] == -4000,
            "the parent must stop before it forces its attached bar to move at the offset limit")
    end
    local defAnchor = config.def_anchor
    config.ess_anchor, config.def_anchor, config.uti_anchor = FREE, FREE + CDM.SLOT_INDEX.ess, FREE + CDM.SLOT_INDEX.def
    config.ess_x, config.uti_x = 100, 10
    module:Refresh(); Run()
    assert(elements.ess.movePosition({ state = elements.ess.captureState(), deltaX = 30, phase = "commit" }))
    assert(config.ess_x == 130 and config.uti_x == -20 and config.uti_anchor == FREE + CDM.SLOT_INDEX.def,
        "a move through a shared anchor chain must still hold the other bar")
    config.def_anchor, config.uti_anchor = defAnchor, FREE + CDM.SLOT_INDEX.ess
    config.ess_x, config.uti_x = 100, 10
    local height = physical[2]
    physical[2] = 864
    local unit = C.Layout.InvalidateScale()
    assert(unit < 1, "fixture must exercise fractional pixel scaling")
    module:Refresh(); Run()
    local parentFrame, childFrame = C.bars.ess.frame, C.bars.uti.frame
    local before = parentFrame.point[4] + childFrame.point[4]
    local mover = elements.ess
    local move = { state = mover.captureState(), deltaX = 30.4, phase = "drag" }
    assert(mover.movePosition(move))
    local parentX, childX = parentFrame.point[4], childFrame.point[4]
    assert(math.abs(parentX + childX - before) <= unit + 0.00001, "pixel snapping moved the held bar")
    move.phase = "commit"
    assert(mover.movePosition(move))
    module:Refresh(); Run()
    assert(parentFrame.point[4] == parentX and childFrame.point[4] == childX,
        "fractional-scale preview must match the saved drag position")
    physical[2] = height
    C.Layout.InvalidateScale()
    config[first.anchor], config[second.anchor], config[first.x], config[first.y], config[second.x], config[second.y] = unpack(saved)
    S.editMode = false
    module:Refresh(); Run()
end
config.c1_kind, config.c1_on = CDM.KIND.AURA_BAR, true
module:Refresh(); Run(); module:RegisterMovers()
assert(Controls("c1").barWidth and not Controls("c1").size, "custom buff bars need timer dimensions")
config.c1_kind, config.c1_cooldownDuration = CDM.KIND.COOLDOWN, true
module:Refresh(); Run(); module:RegisterMovers()
assert(Controls("c1").barWidth and not Controls("c1").perRow, "cooldown timers need timer dimensions")
config.c1_cooldownDuration = false
module:Refresh(); Run(); module:RegisterMovers()
assert(Controls("c1").size and Controls("c1").perRow and not Controls("c1").barWidth,
    "returning to icons must refresh the registered popup controls")

config.assistIcon, config.assistIconKeySize, config.assistIconKeyPos = true, 17, 1
config.assistIconAlpha, config.assistIconBorder, config.assistIconBorderColor = 65, 2, "336699"
config.assistIconZoom = 15
module:Refresh(); Run()
C.Effects.Assist(133)
local icon = assert(C.Effects.RecommendationFrame())
assert(icon:IsShown() and icon.alpha == .65 and icon.border and icon.border:IsShown(), "assisted icon appearance")
assert(icon.key.size == 17 and icon.layKeyPoint == "TOPLEFT" and icon.layZoom == 15, "assisted icon text/crop")
local before = writes
for i = 1, 10 do C.Effects.Recommendation() end
assert(writes == before, "unchanged recommendations repeated widget writes")
config.assistIconVis = CDM.VIS.COMBAT
module:Refresh(); Run()
assert(not icon:IsShown(), "combat-only icon appeared outside combat")
-- Forever reads the real recommendation on entering combat and clears it on exit.
if Suite.Client.isForever then nextCast = 133 end
combat = true
assert(Fire("PLAYER_REGEN_DISABLED"))
assert(icon:IsShown(), "combat transition failed to show assisted icon")
combat = false
assert(Fire("PLAYER_REGEN_ENABLED"))
assert(not icon:IsShown(), "combat end failed to hide assisted icon")
config.assistIconVis = CDM.VIS.COMBAT_OR_TARGET
module:Refresh(); Run()
if Suite.Client.isForever then
    assert(LiveTickers() == 0, "assisted icon kept polling outside combat")
    C.Effects.Assist(133)
    assert(not icon:IsShown(), "a recommendation bypassed the target policy")
end
targetExists = true
assert(Fire("PLAYER_TARGET_CHANGED"))
assert(icon:IsShown(), "target transition failed to show assisted icon")
targetExists = false
assert(Fire("PLAYER_TARGET_CHANGED"))
assert(not icon:IsShown(), "target loss failed to hide assisted icon")
config.assistIconVis, config.assistIconAnchor = CDM.VIS.ALWAYS, 2
module:Refresh(); Run()
assert(icon.point[2] == C.bars.ess.frame, "assisted icon did not attach to Essential cooldowns")
assert(icon._msufFollows == nil, "a really attached icon also names a followed frame")
module:RegisterMovers()
local assist = elements.assistIcon
local capture = assist.captureState()
assert(assist.movePosition({ state = capture, deltaX = 12, deltaY = -7, phase = "drag" }))
assert(icon.point[2] == C.bars.ess.frame and icon.point[4] == config.assistIconX + 12
    and icon.point[5] == config.assistIconY - 7, "attached icon drag preview jumped to the screen center")
assert(assist.movePosition({ state = capture, deltaX = 12, deltaY = -7, phase = "commit" }))
module:Refresh(); Run()
assert(icon.point[2] == C.bars.ess.frame and icon.point[4] == capture.values.assistIconX + 12,
    "attached icon commit changed its anchor or offset")
local rect = C.Layout.FrameRect
local center = UIParent.GetCenter
local measured = {}
C.Layout.FrameRect = function(unit) assert(unit == "player"); return 100, 200, 300, 400, measured end
UIParent.GetCenter = function() return 50, 50 end
config.assistIconAnchor, config.assistIconX, config.assistIconY = 3, 0, 0
module:Refresh(); Run()
assert(icon.point[2] == UIParent and icon.point[4] == 150 and icon.point[5] == 250,
    "player attachment must stay outside the protected frame's anchor family")
assert(icon._msufFollows == measured, "MSUF Edit Mode cannot see that the icon moves with the player frame")
capture = assist.captureState()
assert(assist.movePosition({ state = capture, deltaX = 12, deltaY = -7, phase = "drag" }))
assert(icon.point[2] == UIParent and icon.point[4] == 162 and icon.point[5] == 243,
    "player-attached icon drag preview lost its rectangle transform")
assert(assist.movePosition({ state = capture, deltaX = 12, deltaY = -7, phase = "commit" }))
module:Refresh(); Run()
assert(icon.point[4] == 162 and icon.point[5] == 243, "player-attached commit jumped after refresh")
config.assistIconAnchor = 2
module:Refresh(); Run()
assert(icon.point[2] == C.bars.ess.frame and not icon._msufFollows, "assisted icon kept a stale player attachment")
C.Layout.FrameRect, UIParent.GetCenter = rect, center

-- Native FontStrings reject text before a font is initialized.
local setText = Widget.SetText
Widget.SetText = function(self, ...)
    assert(self.kind ~= "FontString" or self.font, "FontString:SetText(): Font not set")
    return setText(self, ...)
end
local picked
S.CooldownManagerSetPreview(true, function(slot) picked = slot end)
Run()
C.Preview.PaintLabels()
local label = assert(C.Preview.labels.ess, "shown bar lacks its pooled outline")
assert(label:IsShown(), "outline did not show with options")
label.scripts.OnClick(label)
assert(picked == "ess", "outline click did not select its own bar")
before = writes
C.Preview.PaintLabels()
assert(writes == before, "unchanged labels repainted")
combat = true
assert(Fire("PLAYER_REGEN_DISABLED"))
assert(not label:IsShown(), "combat left an interactive bar outline")
picked = nil
label.scripts.OnClick(label)
assert(picked == nil, "combat outline callback selected a bar")
combat = false
assert(Fire("PLAYER_REGEN_ENABLED"))
assert(C.Preview.labels.ess == label and label:IsShown(), "combat end did not reuse the pooled outline")
S.CooldownManagerSetPreview(false)
assert(not label:IsShown(), "closing options kept the label")
S.CooldownManagerSetPreview(false)
-- A new pooled label stays hidden and uncached if initialization raises.
C.Preview.labels.ess = nil
local styledFont = S.SetStyledFont
S.SetStyledFont = function(font, ...)
    if C.Preview.labels.ess and font == C.Preview.labels.ess.label then error("label initialization failure") end
    return styledFont(font, ...)
end
S.CooldownManagerSetPreview(true, function(slot) picked = slot end)
local errors = #dispatch.errors
dispatch.expect = true
local ok, failure = pcall(Run)
dispatch.expect = false
assert(ok, "label failure escaped its flush boundary: " .. tostring(failure))
assert(#dispatch.errors == errors + 1 and tostring(dispatch.errors[#dispatch.errors]):find("label initialization failure", 1, true),
    "label failure was not reported through the runtime boundary")
local partial = assert(C.Preview.labels.ess)
assert(not partial:IsShown(), "failed label left an empty interactive outline")
assert(partial.labelName == nil and partial.labelTextGen == nil, "failed label committed its render cache")
local placeholders = 0
for _, plan in pairs(C.plans) do
    for _, entry in ipairs(plan.entries) do
        if entry.src == "p" then placeholders = placeholders + 1 end
    end
end
assert(placeholders > 0, "failed preview did not exercise sample icons on live bars")
S.SetStyledFont = styledFont
S.CooldownManagerSetPreview(false)
Run()
for _, plan in pairs(C.plans) do
    for _, entry in ipairs(plan.entries) do
        assert(entry.src ~= "p", "closing after a label failure retained sample icons")
    end
end
assert(C.Preview.mode == nil and not partial:IsShown(), "closing after a failed label kept preview mode")
S.CooldownManagerSetPreview(true, function(slot) picked = slot end)
Run()
assert(C.Preview.labels.ess == partial and partial:IsShown() and partial.label.font and partial.label.text,
    "reopening did not recover the failed pooled label")
before = writes
C.Preview.PaintLabels()
assert(writes == before, "recovered labels repainted unchanged")
S.CooldownManagerSetPreview(false)
Widget.SetText = setText
module.active = false
module:Disable()
print("suite_cdm_usability_runtime_contract: independent bar movement, timer popups, assisted icon rules and labels passed")
end)() end
]=], "------------------------------------------------------------------ enable: capture")
