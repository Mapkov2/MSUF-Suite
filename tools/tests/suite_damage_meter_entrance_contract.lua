local root = assert(arg[1])
MSUF_DM_FEATURE_TESTS = true
dofile(root .. "/tools/tests/suite_damage_meter_contract.lua")
local fixture = assert(MSUF_DM_FIXTURE)
local D, M = fixture.D, fixture.M
local win = D.windows[1]
local groups, plays, stops = 0, 0, 0
local group = {}
function group:CreateAnimation(kind)
    return {
        kind = kind,
        SetOrder = function(a, n) a.order = n end,
        SetDuration = function(a, n) a.duration = n end,
        SetSmoothing = function(a, mode) a.ease = mode end,
        SetOffset = function(a, x, y) a.dy = y end,
        SetFromAlpha = function(a, v) a.initial = v end,
        SetToAlpha = function(a, v) a.final = v end,
    }
end
function group:IsPlaying() return self.active end
function group:Stop() stops, self.active = stops + 1, false end
function group:Play() plays, self.active = plays + 1, true end
function win.frame:CreateAnimationGroup() groups = groups + 1 return group end
M.config.w1LoadVisibility, M.config.visibility = 1, 1
M.forced, M.uiHidden, win.previewed = false, false, false
D.SetShown(win, false)
M.config.windowEntrance = 1
D.PrepareEntrance(win)
D.SetShown(win, true)
assert(groups == 0 and plays == 0)
D.SetShown(win, false)
M.config.windowEntrance = 3
D.PrepareEntrance(win)
assert(groups == 1 and plays == 0)
local entry = assert(win.entrance)
assert(entry.start.dy == -9 and entry.motion.dy == 9 and entry.motion.order > entry.start.order)
D.SetShown(win, true)
assert(plays == 1)
local reads = fixture.api.fetch
for i=1,100 do D.SetShown(win, true) end
assert(groups == 1 and plays == 1 and fixture.api.fetch == reads)
D.SetShown(win, false)
assert(stops == 1)
M.config.windowEntrance = 4
D.PrepareEntrance(win)
assert(entry.start.dy == 9 and entry.motion.dy == -9)
M.config.visibility = D.VISIBILITY.MOUSEOVER
D.SetShown(win, true)
assert(plays == 1 and win.faded)
win.hover = true
D.ApplyHover(win, true)
assert(plays == 2 and not win.faded)
win.hover = false
D.ApplyHover(win, true)
assert(stops == 2)
M.forced = true
D.ApplyHover(win, true)
assert(plays == 2 and not win.faded)
M.forced = false
M.config.windowEntrance = 2
D.PrepareEntrance(win)
assert(entry.motion.dy == 0 and groups == 1)
M.config.visibility = D.VISIBILITY.ALWAYS
D.SetShown(win, false)
D.SetShown(win, true)
assert(plays == 3)
M.forced = true
D.SetShown(win, true)
assert(stops == 3)
M.forced = false
M.config.windowEntrance = 1
D.PrepareEntrance(win)
D.PlayEntrance(win)
assert(plays == 3)
print("Damage meter entrance: disabled, reveal, stable visibility, hide, hover, direction and edit mode passed")
