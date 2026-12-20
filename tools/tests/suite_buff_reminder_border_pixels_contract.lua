-- One logical unit stays native-rounded at ordinary scales. At tight scales
-- the coloured border and missing-buff alert must both retain a visible pixel.
local root = assert(arg[1], "Suite root required")
local R, S, NS = {}, {}, { HostBridge = {} }
local pixel, locked, reads, writes = 1, false, 0, 0
function NS.IsCombatLocked() return locked end
function NS.HostBridge.ScreenPixelUnit()
    assert(not locked, "queried screen geometry during combat")
    reads = reads + 1
    return pixel
end
function NS.HostBridge.ApplyIconShape(_, shape) return shape end
function NS.HostBridge.PaintIconSkin(_, look) return look ~= nil end
function NS.HostBridge.IconShapeArt() return "shape-ring" end
local probe
local function Widget()
    local w = { points = {}, events = {} }
    function w:GetFrameLevel() return 1 end
    function w:SetFrameLevel() end
    function w:SetPoint(anchor, _, _, x, y)
        self.points[anchor] = { x or 0, y or 0 }
        writes = writes + 1
    end
    function w:ClearAllPoints() self.points = {} end
    function w:SetHeight(value)
        self.h = value
        writes = writes + 1
    end
    function w:SetWidth(value)
        self.w = value
        writes = writes + 1
    end
    function w:SetShown(shown) self.shown = shown end
    function w:Hide() self.shown = false end
    function w:SetAllPoints() end
    function w:SetSize() end
    function w:SetIgnoreParentScale(enabled) if enabled then probe = self end end
    function w:SetColorTexture() end
    function w:SetTexCoord() end
    function w:SetTexture() end
    function w:SetDrawLayer() end
    function w:SetScript(name, handler) self[name] = handler end
    function w:RegisterEvent(event) self.events[event] = true end
    function w:UnregisterEvent(event) self.events[event] = nil end
    function w:UnregisterAllEvents() self.events = {} end
    return w
end
UIParent = { SetScale = function() end }
dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, S)
CreateFrame, S.CreateTexture, S.CreateFontString = Widget, Widget, Widget
assert(loadfile(root .. "/MSUF_Suite_BuffReminders/Visuals.lua"))("MSUF_Suite_BuffReminders",
    { NS = NS, Suite = S, BuffReminders = R })
local queued = false
function S.Queue(id)
    assert(id == "buffReminders" and locked)
    queued = true
end
local state = { view = { buttons = {} }, raid = { buttons = {} } }
local config, skin = { size = 38 }, {}
local plain, styled = Widget(), Widget()
state.view.buttons[1], state.raid.buttons[1] = plain, styled
R.CreateIcon(plain)
R.CreateIcon(styled)
R.StyleIcon(plain, config, nil, "RECTANGLE")
R.StyleIcon(styled, config, skin, "RECTANGLE")
local function Widths(width)
    local left, right = plain.icon.points.TOPLEFT, plain.icon.points.BOTTOMRIGHT
    assert(left[1] == width and left[2] == -width and right[1] == -width and right[2] == width)
    assert(styled.icon.points.TOPLEFT[1] == 0 and styled.icon.points.BOTTOMRIGHT[1] == 0)
    local edges = assert(styled.reminderAlertBorder).edges
    assert(edges[1].h == width and edges[2].h == width and edges[3].w == width and edges[4].w == width)
end
Widths(1)
assert(R.WatchBorderScale and R.RefreshBorderScale, "fitted reminders can round all four border sides down to zero")
R.WatchBorderScale(state, true)
assert(probe.events.UI_SCALE_CHANGED and probe.events.DISPLAY_SIZE_CHANGED and not probe.events.PLAYER_REGEN_ENABLED)
local menuChanges = 0
S.BuffRemindersWatchScale(styled, function() menuChanges = menuChanges + 1 end)
pixel = 4
probe:OnSizeChanged()
Widths(4)
assert(menuChanges == 1)
S.BuffRemindersWatchScale(styled, nil)
pixel, locked = 3, true
local readsBefore, writesBefore = reads, writes
probe:OnEvent("DISPLAY_SIZE_CHANGED")
assert(reads == readsBefore and writes == writesBefore and queued)
locked = false
assert(queued)
R.RefreshBorderScale(state)
queued = false
Widths(3)
local stable = writes
probe:OnEvent("UI_SCALE_CHANGED")
assert(writes == stable)
local pooled = Widget()
R.CreateIcon(pooled, state.view.borderInset)
assert(pooled.icon.points.TOPLEFT[1] == 3)
-- Shadows, image shapes and the secure button itself keep their original bounds.
R.StyleIcon(plain, config, nil, "CIRCLE")
assert(plain.icon.points.TOPLEFT[1] == 1)
R.StyleIcon(plain, config, nil, "RECTANGLE")
Widths(3)
pixel = 1
R.RefreshBorderScale(state, 1 / 4)
Widths(4)
R.RefreshBorderScale(state, 1)
Widths(1)
pixel = 2
R.RefreshBorderScale(state, 1)
Widths(1)
assert(not next(plain.points) and not next(styled.points))
R.WatchBorderScale(state, false)
assert(not next(probe.events))
stable = reads
assert(not probe.OnSizeChanged)
assert(reads == stable and menuChanges == 1)
locked = true
R.WatchBorderScale(state, true)
assert(reads == stable and not queued)
probe:OnSizeChanged()
assert(reads == stable and queued)
print("Buff reminder pixel border: cold live/fit, skins, hidden/pooled icons, combat deferral and restore passed")
