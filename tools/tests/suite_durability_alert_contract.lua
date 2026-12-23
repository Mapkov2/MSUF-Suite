local root = assert(arg[1], "repository root required")
local timers, registered, reads = {}, {}, 0
local lowest, combat = .65, false
-- The player's combat flag (UnitAffectingCombat("player")): already true
-- in PLAYER_REGEN_DISABLED, before the lockdown (combat) starts.
local fighting = false

local function Widget(fontString)
    local w = { shown = true, fontString = fontString }
    function w:CreateTexture() return Widget() end
    function w:CreateFontString() return Widget(true) end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:SetScale(value) self.scale = value end
    function w:SetFrameStrata() end
    function w:EnableMouse(value) self.mouse = value end
    function w:SetAllPoints() end
    function w:SetColorTexture(_, _, _, alpha) self.opacity = alpha end
    function w:SetAlpha(alpha) self.alpha = alpha end
    function w:SetVertexColor(_, _, _, alpha) self.tintAlpha = alpha end
    function w:SetShown(shown) self.shown = shown end
    function w:SetPoint(...) self.point = { ... } end
    function w:ClearAllPoints() end
    function w:SetJustifyH() end
    function w:SetWordWrap() end
    function w:SetTextColor() end
    function w:SetFont() self.font = true end
    function w:SetText(value)
        assert(not self.fontString or self.font, "warning text has no font")
        self.text = value
    end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    return w
end

UIParent = Widget()
C_Timer = { After = function(delay, callback)
    assert(delay == .06, "durability refresh must settle after the shared cache")
    timers[#timers + 1] = callback
end }
local function Drain()
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do callback() end
end

local NS = {
    AnchorPoints = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
    MSUFMedia = { font = "MSUF.ttf" },
    IsCombatLocked = function() return combat end,
    Dispatch = function(callback, ...) return callback(...) end,
}
NS.InCombat = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().InCombat(root,
    function() return combat end, function() return combat or fighting end)
local S = { editMode = false }
NS.Suite = S
S.Text = function(text) return text end
S.Finite = function(value) return type(value) == "number" and value == value end
S.CreateFrame = function() return Widget() end
S.CreateTexture = function(parent) return parent:CreateTexture() end
S.CreateFontString = function(parent) return parent:CreateFontString() end
S.SetFont = function(fontString) fontString:SetFont() end
S.PlaceEdges = function() end
S.ReadInfoSource = function(key)
    assert(key == "durability")
    reads = reads + 1
    return lowest
end
S.RegisterOwnedMover = function(id, element, spec)
    assert(id == "durabilityAlert" and element == "warning")
    registered.spec = spec
    return true
end
S.Config = function(id) assert(id == "durabilityAlert"); return registered.module.config end
S.Set = function(id, key, value)
    S.Config(id)[key] = value
    registered.module:Refresh()
    return true
end
S.Install = function(id, module)
    assert(id == "durabilityAlert")
    registered.module = module
end

assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().QoLStyleFixture(root, S)
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/DurabilityAlert.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
local M = assert(registered.module)
M.active = true
M.config = { threshold = 40, width = 250, height = 62, scale = 100,
    textOnly = false, valueOnly = false, backgroundOpacity = 92, borderOpacity = 90,
    point = 5, x = 10, y = 180 }
local events = {}
M.context = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().ModuleTimers(root, S, NS)(
    "durabilityAlert", M, { Event = function(_, event, callback, allowCombat)
    assert(dofile(root .. "/tools/tests/suite_test_support.lua").InCombatOption(allowCombat))
    events[event] = callback
end })

M:Enable()
M:RegisterMovers() -- the controller registers movers after Enable
assert(not M.host.shown and M.host.mouse == false, "healthy gear showed or captured input")
Drain()
assert(registered.spec and registered.spec.getFrame() == M.host
    and registered.spec.pointKey == "point" and registered.spec.xKey == "x"
    and registered.spec.yKey == "y" and registered.spec.quickPosition
    and registered.spec.sizeKeys and table.concat(registered.spec.sizeKeys, ",") == "width,height,scale"
    and not registered.spec.extraControls,
    "MSUF Edit Mode mover or size controls were not registered")
assert(M.host.width == 250 and M.host.height == 62 and M.host.scale == 1,
    "warning default geometry was not applied")
-- MSUF Edit Mode's size controls write these keys through S.Set.
S.Set("durabilityAlert", "width", 300)
S.Set("durabilityAlert", "height", 75)
S.Set("durabilityAlert", "scale", 125)
assert(M.host.width == 300 and M.host.height == 75 and M.host.scale == 1.25,
    "warning popup size did not reach runtime")
assert(M.host.point[1] == "CENTER" and M.host.point[4] == 10 and M.host.point[5] == 180,
    "profile position was not applied")
assert(events.UPDATE_INVENTORY_DURABILITY and events.UPDATE_INVENTORY_ALERTS
    and events.PLAYER_EQUIPMENT_CHANGED and events.PLAYER_REGEN_ENABLED,
    "durability and combat events are incomplete")

lowest = .25
events.UPDATE_INVENTORY_DURABILITY(M, "UPDATE_INVENTORY_DURABILITY")
events.UPDATE_INVENTORY_ALERTS(M, "UPDATE_INVENTORY_ALERTS")
assert(#timers == 1 and not M.host.shown, "same-frame inventory events were not coalesced")
Drain()
assert(M.host.shown and M.value.text == "25%", "low durability warning did not appear")

assert(M.panel.opacity == .92 and M.edges[1].opacity == .9 and M.title.shown and M.value.point[1] == "BOTTOMRIGHT")
S.Set("durabilityAlert", "backgroundOpacity", 0)
assert(M.panel.opacity == 0 and M.edges[1].opacity == .9, "transparent fill changed the border")
S.Set("durabilityAlert", "borderOpacity", 35)
S.Set("durabilityAlert", "backgroundOpacity", 100)
for _, edge in ipairs(M.edges) do assert(edge.opacity == .35 and M.panel.opacity == 1) end
-- A shaped HUD swaps all four straight lines for one outline.
local square, makeRing, ring = S.QoLShapePanel, S.QoLRing, Widget()
S.QoLShapePanel = function() return true end
S.QoLRing = function() return ring end
M:Refresh()
assert(ring.shown and ring.tintAlpha == .35 and M.edges[1].alpha == 0)
S.Set("durabilityAlert", "textOnly", true)
assert(M.panel.opacity == 0 and ring.tintAlpha == 0 and M.title.shown and M.value.shown)
S.Set("durabilityAlert", "valueOnly", true)
assert(not M.title.shown and M.value.point[1] == "CENTER" and M.value.text == "25%")
S.QoLShapePanel, S.QoLRing = square, makeRing
M:Refresh()
assert(not ring.shown and M.edges[1].alpha == 1 and M.edges[1].opacity == 0, "square border leaked through text only")
S.Set("durabilityAlert", "textOnly", false)
assert(M.panel.opacity == 1 and M.edges[1].opacity == .35 and not M.title.shown, "opacity settings were lost")
S.Set("durabilityAlert", "valueOnly", false)
assert(M.title.shown and M.value.point[1] == "BOTTOMRIGHT", "two-line layout was not restored")

combat = true
events.PLAYER_REGEN_DISABLED(M, "PLAYER_REGEN_DISABLED")
assert(not M.host.shown, "warning remained visible in combat")
events.UPDATE_INVENTORY_DURABILITY(M, "UPDATE_INVENTORY_DURABILITY")
assert(#timers == 0, "combat durability event scheduled work")
combat = false
events.PLAYER_REGEN_ENABLED(M, "PLAYER_REGEN_ENABLED")
Drain()
assert(M.host.shown, "warning did not return after combat")

lowest = .40
events.PLAYER_EQUIPMENT_CHANGED(M, "PLAYER_EQUIPMENT_CHANGED")
Drain()
assert(not M.host.shown, "warning showed at the threshold")
lowest = nil
events.UPDATE_INVENTORY_DURABILITY(M, "UPDATE_INVENTORY_DURABILITY")
Drain()
assert(not M.host.shown, "unreadable durability showed a warning")

S.editMode = true
M.config.point, M.config.x, M.config.y = 2, -18, -90
M:Refresh()
assert(M.host.shown and M.value.text == "Preview 25%"
    and M.host.point[1] == "TOP" and M.host.point[4] == -18,
    "MSUF Edit Mode preview or profile movement failed")
combat = true
M:Refresh()
assert(not M.host.shown, "Edit Mode preview appeared in combat")
combat = false
S.editMode = false
M:Refresh()
assert(not M.host.shown, "Edit Mode preview remained visible")
-- MSUF Edit Mode closes for combat inside its own PLAYER_REGEN_DISABLED
-- handler, and the Suite re-applies the module right there: after the
-- module's own handler and before the lockdown starts.
lowest = .25
S.editMode = true
M:Refresh()
fighting = true
events.PLAYER_REGEN_DISABLED(M, "PLAYER_REGEN_DISABLED")
S.editMode = false
M:Refresh()
assert(not M.host.shown, "closing Edit Mode for combat showed the durability warning for the fight")
combat = true
Drain()
assert(not M.host.shown, "the durability warning appeared in combat")
combat, fighting = false, false
events.PLAYER_REGEN_ENABLED(M, "PLAYER_REGEN_ENABLED")
Drain()
assert(M.host.shown, "warning did not return after combat")

lowest = .20
events.UPDATE_INVENTORY_DURABILITY(M, "UPDATE_INVENTORY_DURABILITY")
local before = reads
M:Disable()
M.active = false
Drain()
assert(not M.host.shown and reads == before, "disabled module ran deferred work")

-- A sentence reaches the language pack whole: with every English string wrapped
-- the preview is one translated "Preview %d%%" around its number.
S.Text = function(text) return "<" .. text .. ">" end
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/DurabilityAlert.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
local worded = assert(registered.module)
worded.active = true
worded.config = { threshold = 40, width = 250, height = 62, scale = 100, point = 5, x = 10, y = 180,
    textOnly = true, valueOnly = true, backgroundOpacity = 92, borderOpacity = 90 }
worded.context = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().ModuleTimers(root, S, NS)(
    "durabilityAlert", worded, { Event = function() end })
S.editMode = true
worded:Enable()
assert(worded.value.text == "<Preview 25%>", "the durability preview was joined after translation")
assert(not worded.title.shown and worded.value.point[1] == "CENTER" and worded.panel.opacity == 0)
S.editMode = false
worded:Disable()
worded.active = false

print("Low durability warning: threshold, combat, preview, mover and teardown passed")
