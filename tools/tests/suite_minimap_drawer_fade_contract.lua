-- An interface may let LibDBIcon hide every icon until the pointer is on the map (ShowOnEnter). Icons in the Suite's
-- drawer stay visible, also when the interface asks again after a loading screen, and fade again once they leave it.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local lib, buttons = { calls = 0 }, {}
function lib:GetButtonList() return { "Alpha", "Beta" } end
function lib:Refresh() end
function lib:ShowOnEnter(name, value)
    self.calls = self.calls + 1
    buttons[name].showOnMouseover = value
    buttons[name]:SetAlpha(value and 0 or 1)
end
local W = H.New(root, assert(arg[2], "client required"), { beforeModules = function(W)
    W.G.LibStub = { GetLibrary = function(_, name) return name == "LibDBIcon-1.0" and lib or nil end }
end })
W.editModeReady = true
for _, name in ipairs({ "Alpha", "Beta" }) do
    local button = W.Button("LibDBIcon10_" .. name, W.map, 31, 31)
    button:SetPoint("CENTER", W.map, "CENTER", 80, 10)
    buttons[name] = button
end
W.Button("OwnMinimapButton", W.map, 31, 31):SetPoint("CENTER", W.map, "CENTER", 80, 10)
lib:ShowOnEnter("Alpha", true)
H.Enable(W, { captured = true })
W.Step()
local function Expect(alpha, faded, why)
    assert(buttons.Alpha:GetAlpha() == alpha and (buttons.Alpha.showOnMouseover == true) == faded, why)
    assert(buttons.Beta:GetAlpha() == 1 and not buttons.Beta.showOnMouseover, why .. ": an icon that never faded changed")
end
assert(buttons.Alpha:GetParent() == W.MM.panel, "the icon is not in the drawer")
Expect(1, false, "a collected icon is invisible")
lib:ShowOnEnter("Alpha", true)
W.Event("PLAYER_ENTERING_WORLD")
W.Advance(1)
W.Step()
Expect(1, false, "a collected icon vanished after a loading screen")
local calls = lib.calls
W.MM.Queue("drawer")
W.Step()
assert(lib.calls == calls, "an unchanged drawer asked LibDBIcon again")
W.S.Set("minimap", "collectButtons", false)
W.Step()
Expect(0, true, "an icon back on the map lost its fading")
print("suite minimap drawer: faded LibDBIcon icons stay visible while collected")
