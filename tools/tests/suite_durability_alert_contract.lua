local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local registered, reads, texts, visibility, sounds = {}, 0, 0, 0, 0
local lowest, combat = .65, false
-- The player's combat flag (UnitAffectingCombat("player")): already true
-- in PLAYER_REGEN_DISABLED, before the lockdown (combat) starts.
local fighting = false

local function Widget(fontString)
    local w = { shown = true, fontString = fontString, events = {} }
    function w:SetScript(name, callback) self[name] = callback end
    function w:RegisterEvent(name) self.events[name] = self.OnEvent end
    function w:UnregisterEvent(name) self.events[name] = nil end
    function w:UnregisterAllEvents()
        for name in pairs(self.events) do self.events[name] = nil end
    end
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
        texts = texts + 1
        self.text = value
    end
    function w:SetFormattedText(format, ...) self:SetText(format:format(...)) end
    function w:Show() self.shown, visibility = true, visibility + 1 end
    function w:Hide() self.shown, visibility = false, visibility + 1 end
    function w:IsShown() return self.shown end
    return w
end

UIParent = Widget()
local clock = Support.Clock()
local function Drain() clock.Advance(.1) end

local NS = {
    AnchorPoints = { "TOPLEFT", "TOP", "TOPRIGHT", "LEFT", "CENTER", "RIGHT", "BOTTOMLEFT", "BOTTOM", "BOTTOMRIGHT" },
    MSUFMedia = { font = "MSUF.ttf" },
    IsCombatLocked = function() return combat end,
    Dispatch = function(callback, ...) return callback(...) end,
}
NS.InCombat = Support.InCombat(root,
    function() return combat end, function() return combat or fighting end)
local S = { editMode = false, Dispatch = NS.Dispatch }
NS.Suite = S
S.Text = function(text) return text end
S.Finite = function(value) return type(value) == "number" and value == value end
assert(loadfile(root .. "/MSUF_Suite_Modules/DataSources.lua"))("MSUF_Suite_Modules", { NS = NS, Suite = S })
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

Support.QoLStyleFixture(root, S)
S.QoLWarningSound = function() sounds = sounds + 1 end
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/DurabilityAlert.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
local M = assert(registered.module)
M.active = true
M.config = { threshold = 40, width = 250, height = 62, scale = 100,
    textOnly = false, valueOnly = false, backgroundOpacity = 92, borderOpacity = 90,
    point = 5, x = 10, y = 180 }
M:Enable()
local events = M.host.events
local function Fire(event)
    assert(events[event], "missing " .. event)(M.host, event)
end
M:RegisterMovers() -- the controller registers movers after Enable
assert(not M.host.shown and M.host.mouse == false, "healthy gear showed or captured input")
Drain()
assert(reads == 1 and clock.native == 0, "enabling scheduled a second inventory scan")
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
assert(reads == 1, "resizing rescanned equipment")
assert(M.host.width == 300 and M.host.height == 75 and M.host.scale == 1.25,
    "warning popup size did not reach runtime")
assert(M.host.point[1] == "CENTER" and M.host.point[4] == 10 and M.host.point[5] == 180,
    "profile position was not applied")
assert(events.UPDATE_INVENTORY_DURABILITY and events.UPDATE_INVENTORY_ALERTS
    and events.PLAYER_EQUIPMENT_CHANGED and events.PLAYER_REGEN_DISABLED,
    "durability and combat events are incomplete")

lowest = .25
M.config.sound = true
Fire("UPDATE_INVENTORY_DURABILITY")
Fire("UPDATE_INVENTORY_ALERTS")
assert(clock.Queued() == 1 and not M.host.shown, "same-frame inventory events were not coalesced")
clock.Advance(.05)
assert(reads == 1, "durability refresh ran inside the shared cache window")
Drain()
assert(reads == 2 and M.host.shown and M.value.text == "25%" and sounds == 1, "low durability warning did not appear")
local oldTexts, oldVisibility = texts, visibility
lowest = .259
Fire("UPDATE_INVENTORY_DURABILITY")
Drain()
assert(texts == oldTexts and visibility == oldVisibility and sounds == 1, "same percent repainted the warning")
S.Set("durabilityAlert", "threshold", 25)
assert(not M.host.shown, "threshold change ignored the actual fraction")
S.Set("durabilityAlert", "threshold", 26)
assert(M.host.shown and reads == 3 and sounds == 2, "threshold change lost the cached fraction")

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

-- Begin combat with a repair still waiting for the inventory cache to settle.
lowest, fighting = 1, true
Fire("UPDATE_INVENTORY_DURABILITY")
local priorReads, priorSounds = reads, sounds
oldTexts, oldVisibility = texts, visibility
Fire("PLAYER_REGEN_DISABLED")
assert(next(events) == "PLAYER_REGEN_ENABLED" and not next(events, "PLAYER_REGEN_ENABLED"),
    "combat kept a listener besides combat end")
combat = true
Drain()
assert(M.host.shown and M.value.text == "25%" and reads == priorReads and priorSounds == sounds
    and texts == oldTexts and visibility == oldVisibility, "combat changed the last real warning")
combat, fighting = false, false
Fire("PLAYER_REGEN_ENABLED")
Fire("PLAYER_EQUIPMENT_CHANGED")
Drain()
assert(not M.host.shown and reads == priorReads + 1 and priorSounds == sounds, "repair did not settle once after combat")
assert(events.UPDATE_INVENTORY_DURABILITY and events.UPDATE_INVENTORY_ALERTS and events.PLAYER_ENTERING_WORLD)
M.config.threshold = 40

lowest = .40
Fire("PLAYER_EQUIPMENT_CHANGED")
Drain()
assert(not M.host.shown, "warning showed at the threshold")
lowest = nil
Fire("UPDATE_INVENTORY_DURABILITY")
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
-- Edit Mode closes on either side of the module's own combat handler.
lowest = .22
S.editMode = true
M:Refresh()
fighting = true
Fire("PLAYER_REGEN_DISABLED")
S.editMode = false
M:OnEditModeChanged(false)
assert(not M.host.shown, "an unreadable last sample left a preview in combat")
combat = true
Drain()
assert(not M.host.shown, "a threshold crossing in combat was sampled early")
combat, fighting = false, false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(M.host.shown and M.value.text == "22%" and sounds == priorSounds + 1, "new warning was lost after combat")
S.editMode = true
M:OnEditModeChanged(true)
assert(M.value.text == "Preview 25%")
S.editMode, fighting = false, true
M:OnEditModeChanged(false)
Fire("PLAYER_REGEN_DISABLED")
assert(M.host.shown and M.value.text == "22%", "the sample replaced real durability in combat")
fighting = false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(sounds == priorSounds + 1, "combat or Edit Mode replayed the warning")

lowest = .20
Fire("UPDATE_INVENTORY_DURABILITY")
local before = reads
M:Disable()
M.active = false
Drain()
assert(not M.host.shown and reads == before, "disabled module ran deferred work")
assert(not next(events), "disabled warning kept event registrations")
M.active, combat = true, true
M:Enable()
assert(not M.host.shown and not events.UPDATE_INVENTORY_ALERTS and reads == before, "combat startup used a stale value")
combat = false
Fire("PLAYER_REGEN_ENABLED")
Drain()
assert(M.host.shown and M.value.text == "20%" and reads == before + 1, "combat startup did not resume")
lowest = 0
Fire("UPDATE_INVENTORY_DURABILITY")
Drain()
assert(M.host.shown and M.value.text == "0%", "broken equipment did not display zero")
Fire("PLAYER_REGEN_DISABLED")
Fire("PLAYER_REGEN_ENABLED")
Fire("PLAYER_REGEN_DISABLED")
before = reads
Drain()
assert(reads == before and M.value.text == "0%", "a short break between fights leaked a pending read")
Fire("PLAYER_REGEN_ENABLED")
lowest = nil
Drain()
assert(not M.host.shown and reads == before + 1, "unreadable equipment retained a stale warning")
M:Disable()
M.active = false

-- A sentence reaches the language pack whole: with every English string wrapped
-- the preview is one translated "Preview %d%%" around its number.
S.Text = function(text) return "<" .. text .. ">" end
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/DurabilityAlert.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = NS, Suite = S })
local worded = assert(registered.module)
worded.active = true
worded.config = { threshold = 40, width = 250, height = 62, scale = 100, point = 5, x = 10, y = 180,
    textOnly = true, valueOnly = true, backgroundOpacity = 92, borderOpacity = 90 }
S.editMode = true
worded:Enable()
assert(worded.value.text == "<Preview 25%>", "the durability preview was joined after translation")
assert(not worded.title.shown and worded.value.point[1] == "CENTER" and worded.panel.opacity == 0)
S.editMode = false
worded:Disable()
worded.active = false

print("Low durability warning: cached value, combat suspension, preview, mover and teardown passed")
