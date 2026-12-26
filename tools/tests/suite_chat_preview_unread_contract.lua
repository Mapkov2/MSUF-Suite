-- The real clock tick must not reselect or reveal the unread marker before the demo line arrives.
local root = assert(arg[1]) .. "/MSUF_Suite_Options/"
local c = { headerClock = true, headerClock24Hour = true, coloredUnreadTabs = true }
local minute, tabReads, clockWrites = 7, 0, 0
local function Noop() end
local frame = { SetSize = Noop, SetPoint = Noop, RegisterEvent = Noop, IsVisible = function() return true end }
function frame:SetScript(name, fn) self[name] = fn end
local env = setmetatable({ ChatTypeInfo = {}, GetGameTime = function() return 13, minute end,
    CreateFrame = function() return frame end }, { __index = _G })
local P = { PreviewConfig = function() return c end, Combat = function() return false end,
    Suite = { Finite = function(n) return type(n) == "number" end } }
for _, name in ipairs({ "Menu/PreviewMotion", "Pages/Chat/ChatPreviewText", "Pages/Chat/ChatPreviewMotion" }) do
    setfenv(assert(loadfile(root .. name .. ".lua")), env)("Options", P)
end
local region = { SetPoint = Noop, SetHeight = Noop, SetColorTexture = Noop }
region.__index = region
function region:GetAlpha() return self.alpha end
function region:SetAlpha(a) self.alpha = a end
function region:IsShown() tabReads = tabReads + 1 return self.shown end
function region:Show() self.shown = true end
function region:Hide() self.shown = false end
function region:SetShown(on) self.shown = on end
function region:CreateTexture() return setmetatable({ parent = self, alpha = 1, shown = true }, region) end
local clock = {}
function clock:GetText() return self.text end
function clock:SetText(value) clockWrites = clockWrites + 1 self.text = value end
local tabs = { region:CreateTexture(), region:CreateTexture(), region:CreateTexture() }
local parts = { tabs = tabs, messageLines = { region:CreateTexture() }, visual = { headerClock = clock } }
local ui = { parts = parts, viewport = {} }
local function Paint()
    P.ChatPreviewText.Apply(ui, c)
    P.ChatPreviewMotion.Refresh(ui)
end
local function Step(dt, arrived)
    local before = tabReads
    assert(frame.OnUpdate)(frame, dt)
    assert(ui.liveState.arrived == arrived and parts.messageLines[1].alpha == (arrived and 1 or 0))
    assert(parts.unreadLine.shown == arrived, "unread and message disagree at " .. ui.liveTime)
    assert(tabReads == before, "clock tick rescanned tabs")
end

Paint()
local second = parts.unreadLine
assert(second.parent == tabs[2] and not second.shown and clock.text == "13:07")
Step(.05, false)
Step(.75, true)
assert(clockWrites == 1, "unchanged clock rewritten")
minute = 8
Step(1, true)
assert(clock.text == "13:08" and clockWrites == 2, "clock did not advance")
Step(3.51, false) -- loop boundary and clock update on the same tick
Step(.8, true)

tabs[2]:Hide()
Paint()
local third = parts.unreadLine
assert(third.parent == tabs[3] and third.shown and not second.shown)
parts.nativeTabs = { { selected = false }, { selected = true }, { selected = false } }
tabs[2]:Show()
Paint()
assert(parts.unreadLine.parent == tabs[1] and not third.shown)
c.idleSeconds, c.idleAlpha = 3, 25
P.ChatPreviewMotion.Show(ui, "faded")
assert(tabs[1].alpha == 1 and tabs[2].alpha == .25 and parts.unreadLine.shown)
c.coloredUnreadTabs = false
Paint()
assert(not parts.unreadLine and not parts.unreadMarks[tabs[1]].shown and tabs[1].alpha == .25)
print("Chat preview clock, unread arrival, repeat, tab selection and fade passed")
