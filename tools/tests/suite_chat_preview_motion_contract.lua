-- One real preview driver with a controllable mouse and clock. No editor or chat runtime.
local root = assert(arg[1]) .. "/MSUF_Suite_Options/"
local c = { idleSeconds = 1, idleAlpha = 0, idleFadeDuration = 0, idleFadeIn = 0 }
local P = { PreviewConfig = function() return c end, Combat = function() return false end }
local function Noop() end
local frame = { SetSize = Noop, SetPoint = Noop, RegisterEvent = Noop, UnregisterEvent = Noop }
function frame:SetScript(name, fn) self[name] = fn end
function frame:IsVisible() return not self.hidden end
local env = setmetatable({ CreateFrame = function() return frame end }, { __index = _G })
setfenv(assert(loadfile(root .. "Menu/PreviewMotion.lua")), env)("Options", P)
assert(loadfile(root .. "Pages/Chat/ChatPreviewMotion.lua"))("Options", P)
local Motion = P.ChatPreviewMotion
local function Region()
    return { alpha = 1, GetAlpha = function(r) return r.alpha end, SetAlpha = function(r, value) r.alpha = value end }
end
local parts = { sample = Region(), sidebar = Region(), tabs = { Region(), Region() }, messageLines = { Region() },
    textClip = Region(), toolbar = Region(), strip = Region() }
local mouse = { IsMouseOver = function(self) return self.over end }
local ui = { parts = parts, viewport = mouse }
local failures = {}
local function Expect(label, target)
    local actual = parts.sample.alpha
    if math.abs(actual - target) > 1e-8 then
        failures[#failures + 1] = ("%s: expected %g, got %.9f"):format(label, target, actual)
    end
    assert(parts.sidebar.alpha == actual and parts.tabs[1].alpha == actual and ui.liveState.idle == actual, label)
end
local function Step(dt)
    assert(frame.OnUpdate, "missing driver")(frame, dt)
end

-- Held values must not depend on a reconstructed time or a still running entrance.
for _, case in ipairs({ {1, 0, 0}, {2, 0, 0}, {3, 0, 0}, {1, .35, 1.3}, {1, .35, 1.4}, {1, .35, 2} }) do
    c.idleSeconds, c.idleFadeDuration, c.idleFadeIn = unpack(case)
    Motion.Show(ui, "faded")
    Expect("held " .. table.concat(case, "/"), 0)
    assert(not frame.OnUpdate and ui.liveState.arrived)
end
c.idleAlpha = 37
Motion.Refresh(ui)
Expect("held repaint", .37)
-- The driver can stop and resume without an intervening editor repaint.
frame.hidden = true
frame:OnHide()
frame.hidden = false
frame:OnShow()
Expect("held on return", .37)
assert(not frame.OnUpdate)
c.messageFading, c.messageTimeVisible, c.messageFadeDuration = true, 20, 3
c.idleSeconds = 0
Motion.Refresh(ui)
Expect("only messages fade", 1)
assert(parts.textClip.alpha == 0)
c.messageFading, c.idleSeconds, c.idleFadeDuration, c.idleAlpha = false, 300, 0, 0

-- Leaving a fully awake window starts the wait. Only the next cycle plays the entrance.
Motion.Show(ui, "normal")
Step(4)
Expect("idle", 0)
mouse.over = true
for i = 1, 50 do Step(.05) end
Expect("hover", 1)
mouse.over = false
Step(.05)
Expect("exit + .05", 1)
Motion.Refresh(ui)
Expect("exit repaint", 1)
Step(2.9)
Expect("before timeout", 1)
Step(.1)
Expect("after timeout", 0)
Step(1.5)
assert(not ui.liveState.arrived)
Step(1.8)
Expect("next entrance midpoint", .5)

-- A repaint can notice hover first, even mid-fade. Re-entry starts a fresh, complete wait.
c.idleSeconds, c.idleFadeDuration, c.idleAlpha = 1, .5, 20
mouse.over = true
Motion.Refresh(ui)
mouse.over = false
Step(.5)
Expect("repaint hover", 1)
Step(.75)
Expect("half faded", .6)
mouse.over = true
Step(.05)
mouse.over = false
Step(1)
Expect("second timeout", 1)
Step(.5)
Expect("second fade end", .2)
c.idleSeconds, c.idleFadeDuration = 2, 0
mouse.over = true
Step(.05)
mouse.over = false
Step(2)
Expect("instant at two seconds", .2)

mouse.over = true
Motion.Show(ui, "message")
Step(.1)
assert(not ui.liveState.arrived)
Step(1.7)
Expect("message ignores hover", .6)
Motion.Show(ui, "typing")
Expect("typing", 1)
assert(not frame.OnUpdate and ui.liveState.chrome == 1)
assert(#failures == 0, table.concat(failures, "\n"))
print("Chat preview fade endpoints, hover and repeat passed")
