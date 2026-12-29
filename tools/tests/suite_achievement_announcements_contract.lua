local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local clock = Support.Clock()
local combat, created, reads = false, 0, 0
local secret = {}
InCombatLockdown = function() return combat end
local function Guard(frame)
    assert(not InCombatLockdown() or not frame.protected, "protected frame mutation during combat")
end
local function Widget(parent)
    created = created + 1
    local w = { parent = parent, shown = true }
    function w:CreateTexture() return Widget(self) end
    function w:CreateFontString() return Widget(self) end
    function w:CreateAnimationGroup()
        local group = Widget(self)
        function group:CreateAnimation() return Widget(self) end
        function group:Play() self.playing = true end
        function group:Stop() self.playing = false end
        function group:IsPlaying() return self.playing == true end
        return group
    end
    function w:SetSize() end
    function w:SetPoint(...) Guard(self); self.point = { ... } end
    function w:ClearAllPoints() end
    function w:SetFrameStrata() end
    function w:EnableMouse() end
    function w:SetJustifyH() end
    function w:SetWordWrap() end
    function w:SetFromAlpha() end
    function w:SetToAlpha() end
    function w:SetDuration() end
    function w:SetScript(key, fn) self[key] = fn end
    function w:SetColorTexture(...) self.color = { ... } end
    function w:SetTextColor(...) self.color = { ... } end
    function w:SetText(value) assert(self.font, "text before font"); self.text = value end
    function w:SetAlpha(value) self.alpha = value end
    function w:SetScale(value) self.scale = value end
    function w:Show() Guard(self); self.shown = true end
    function w:Hide() Guard(self); self.shown = false end
    function w:SetParent(parent) Guard(self); self.parent = parent end
    function w:SetShown(value) if value then self:Show() else self:Hide() end end
    function w:IsShown() return self.shown end
    function w:IsProtected() return self.protected == true end
    return w
end
UIParent = Widget()
GetZoneText = function() return "Dornogal" end
GetSubZoneText = function() return "" end
C_ChallengeMode = { IsChallengeModeActive = function() return false end }
C_Scenario = { GetInfo = function() return "Scenario", 1, 2 end }
Enum = { EventToastEventType = { QuestTurnedIn = 1, Scenario = 2 } }
GetAchievementInfo = function(id)
    reads = reads + 1
    if id == 404 then return nil end
    if id == 405 then return id, secret end
    return id, "Achievement " .. id, 10, true
end
local S = { instances = {}, editMode = false }
S.Public = function(value) return value ~= secret end
S.Number = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.Finite = S.Number
S.PublicText = function(value)
    return S.Public(value) and type(value) == "string" and value ~= "" and value or nil
end
S.ReadText = function(fn, ...) return S.PublicText((fn(...))) end
S.Text = function(value) return value == "NEW AREA" and "NEUES GEBIET" or value end
S.Dispatch = function(fn, ...) return fn(...) end
S.GlobalFontPath = function() return "font" end
S.ResolveFont = function() return "font" end
S.SetStyledFont = function(w) w.font = true end
S.RGB = function() return 1, 1, 1 end
S.CreateFrame = function(_, _, parent) return Widget(parent) end
S.CreateTexture = function(parent) return parent:CreateTexture() end
S.CreateFontString = function(parent) return parent:CreateFontString() end
S.Install = function(id, module) S.instances[id] = module end
-- The banner's shared painter (Core/AnnouncementArt.lua) reads the core's
-- font and color helpers.
local NS = { Client = { isForever = false }, Safety = { IsForbidden = function() return false end },
    HUDTextArgs = function() end, Dispatch = S.Dispatch, Public = S.Public, Suite = S,
    IsCombatLocked = InCombatLockdown, ResolveFont = S.ResolveFont, GlobalFontPath = S.GlobalFontPath,
    RGB = S.RGB, Finite = S.Finite, Text = S.Text, Shape = { Family = function() return "square" end } }
local Context = Support.ModuleTimers(root, S, NS)
local active, originalParents, nextProtected = {}, {}, false
AchievementAlertSystem = { alertFramePool = {} }
function AchievementAlertSystem.alertFramePool:EnumerateActive()
    local index = 0
    return function() index = index + 1; return active[index] end
end
function AchievementAlertSystem.setUpFunction(frame, id)
    frame.id = id -- AchievementAlertFrame_SetUp writes the scalar id.
end
function AchievementAlertSystem:ShowAlert(id)
    local frame = Widget(UIParent)
    frame.protected, nextProtected = nextProtected, false
    self.setUpFunction(frame, id)
    active = { frame }
    return frame
end
hooksecurefunc = function(object, key, hook)
    local old = object[key]
    object[key] = function(self, ...)
        local result = old(self, ...)
        hook(self, ...)
        return result
    end
end
assert(loadfile(root .. "/MSUF_Suite/Core/AnnouncementArt.lua"))("MSUF_Suite", NS)
assert(loadfile(arg[2] or root .. "/MSUF_Suite_HUD/Announcements.lua"))("MSUF_Suite_Modules", { Suite = S, NS = NS })
local banner = S.instances.announcements
local ctx = Context("announcements", banner, { events = {} })
function ctx:Event(event, callback, options)
    assert(options.inCombat, "announcement event deferred in combat")
    self.events[event] = callback
end
function ctx:Skin() end
function ctx:Mute(frame)
    if frame.protected then return false end
    originalParents[frame] = originalParents[frame] or frame.parent
    frame:SetParent(self)
    return true
end
function ctx:Unmute(frame)
    if originalParents[frame] then
        frame:SetParent(originalParents[frame])
        originalParents[frame] = nil
    end
end
banner.context = ctx
banner.config = { achievements = true, duration = 4, scale = 100, x = 0, y = -90 }
banner:Enable()
-- The banner draws through the painter the menu's sample uses
-- (Core/AnnouncementArt.lua), text offsets included.
assert(banner.title == banner.art.title and banner.subtitle == banner.art.subtitle,
    "the runtime banner does not draw through the shared painter")
banner.config.titleOffsetX = 7
banner:Refresh()
assert(banner.title.point[1] == "TOPRIGHT" and banner.title.point[2] == -7, "the runtime ignored the headline offset")
banner.config.titleOffsetX = nil
banner:Refresh()
local first = AchievementAlertSystem:ShowAlert(11)
assert(banner.showing and banner.host.shown and banner.title.text == "Achievement 11",
    "native scalar achievement alert was hidden without a Suite announcement")
assert(banner.subtitle.text == "ACHIEVEMENT EARNED" and first.parent == ctx)
assert(banner.host.point[1] == "TOP" and banner.host.point[5] == -90, "achievement left the zone banner position")
assert(not ctx.events.ACHIEVEMENT_EARNED,
    "raw achievement events bypass Blizzard's account-repeat and pet-battle eligibility")
combat = true
local second = AchievementAlertSystem:ShowAlert(12)
assert(second.parent == ctx and #banner.queue == 1 and banner.queue[1].title == "Achievement 12",
    "combat achievement was lost")
nextProtected = true
local protected = AchievementAlertSystem:ShowAlert(13)
assert(protected.parent == UIParent and #banner.queue == 1, "protected native alert was converted in combat")
active = { second }
local before = created
for _ = 1, 1000 do banner:ApplyNative() end
assert(created == before and reads == 2 and #banner.queue == 1, "replay allocated frames or reread/duplicated accepted achievements")
local bad = AchievementAlertSystem:ShowAlert(404)
assert(bad.parent == UIParent and #banner.queue == 1, "missing data hid the native fallback")
local private = AchievementAlertSystem:ShowAlert(405)
assert(private.parent == UIParent and #banner.queue == 1, "secret text hid the native fallback")
local privateID = AchievementAlertSystem:ShowAlert(secret)
assert(privateID.parent == UIParent and #banner.queue == 1, "secret id reached the achievement reader")
-- The native pool can reuse a previously muted frame for data we cannot show.
active = { second }
AchievementAlertSystem.setUpFunction(second, 404)
banner:ApplyNative()
assert(second.parent == UIParent, "pooled unreadable achievement retained a previous mute")
local attempted = reads
banner:ApplyNative()
assert(reads == attempted, "native fallback was retried within the same pooled lifetime")
-- Eight pending achievements match native capacity (two showing, six queued).
for id = 13, 19 do AchievementAlertSystem:ShowAlert(id) end
assert(#banner.queue == 8, "achievement burst was truncated below Blizzard's capacity")
for i = 1, 20 do
    banner.config.quests = true
    C_QuestLog = { GetTitleForQuestID = function(id) return "Quest " .. id end }
    ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", i)
end
assert(#banner.queue == 8 and banner.queue[1].title == "Achievement 12",
    "ordinary announcements evicted a pending achievement")
local overflow = AchievementAlertSystem:ShowAlert(20)
assert(#banner.queue == 8 and overflow.parent == UIParent, "full queue silently hid an achievement")
-- Only accepted entries are muted even when two native frames are active.
active = { first, overflow }
banner:ApplyNative()
assert(first.parent == ctx and overflow.parent == UIParent, "fallback was muted by an unrelated accepted alert")
-- A completed Suite banner must not replay while its native frame still lives.
for _ = 1, 9 do banner.leave.OnFinished() end
assert(not banner.showing and #banner.queue == 0)
banner:ApplyNative()
assert(not banner.showing and #banner.queue == 0, "completed native lifetime was replayed")
assert(overflow.parent == UIParent, "native fallback was stolen after capacity freed")
banner.config.achievements = false
banner:Refresh()
assert(first.parent == UIParent and not banner.showing and #banner.queue == 0,
    "off toggle retained an achievement or failed to restore native alerts")
local off = AchievementAlertSystem:ShowAlert(21)
assert(off.parent == UIParent and not banner.showing, "off toggle still replaced achievements")
banner.config.achievements = true
banner:Refresh()
assert(off.parent == ctx and banner.title.text == "Achievement 21", "enable did not adopt an active native achievement")
-- A deferred Blizzard alert is consumed when it actually shows, not before.
local waiting = 22
assert(#banner.queue == 0, "native deferred alert was fabricated early")
AchievementAlertSystem:ShowAlert(waiting)
assert(#banner.queue == 1 and banner.queue[1].title == "Achievement 22")
banner.leave.OnFinished()
assert(banner.title.text == "Achievement 22" and banner.host.shown, "combat queue did not advance")
-- Turning achievements off clears only that kind, preserving queued quests.
banner.config.quests = true
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 42)
AchievementAlertSystem:ShowAlert(23)
banner.config.achievements = false
banner:Refresh()
assert(banner.current.kind == "quest" and banner.title.text == "Quest 42" and #banner.queue == 0,
    "off toggle retained achievements or discarded a different announcement kind")
combat = false
banner.config.animateBanner, banner.config.level, banner.config.levelClean = false, true, false
banner:Refresh()
clock.Advance(4.1)
assert(not banner.showing and not banner.leave:IsPlaying(), "static banner did not dismiss at its hold deadline")
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 43)
assert(banner.title.text == "Quest 43" and banner.host:IsShown() and banner.host.alpha == 1
    and not banner.enter:IsPlaying(), "static quest accepted did not appear immediately")
ctx.events.QUEST_TURNED_IN(banner, "QUEST_TURNED_IN", 43, 60, 0)
ctx.events.PLAYER_LEVEL_UP(banner, "PLAYER_LEVEL_UP", 27, 20, 15, 1)
clock.Advance(4.1)
assert(banner.subtitle.text == "QUEST COMPLETE" and not banner.enter:IsPlaying() and not banner.leave:IsPlaying())
clock.Advance(4.1)
assert(banner.title.text == "LEVEL 27" and banner.host:IsShown() and not banner.enter:IsPlaying(),
    "the static queue dropped the level-up banner")
clock.Advance(4.1)
assert(not banner.host:IsShown() and not banner.showing, "the last static banner did not clear")

-- The localized fallback can disappear without hiding any supplied subtitle.
local zoneTitle, subzone, inside = "Tanaris", "", false
Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
Enum.AddOnRestrictionState = { Inactive = 0, Activating = 1, Active = 2 }
local restrictionStates = { [Enum.AddOnRestrictionType.Chat] = Enum.AddOnRestrictionState.Active }
C_RestrictedActions = { GetAddOnRestrictionState = function(kind) return restrictionStates[kind] or 0 end }
IsInInstance = function() return inside end
GetZoneText, GetSubZoneText = function() return zoneTitle end, function() return subzone end
banner.config.zone = true
banner:Refresh()
local function ChangeZone(title, subtitle)
    zoneTitle, subzone = title, subtitle or ""
    ctx.events.ZONE_CHANGED_NEW_AREA(banner, "ZONE_CHANGED_NEW_AREA")
    clock.Frame()
end
ChangeZone("Tanaris")
assert(banner.host:IsShown() and banner.title.text == "Tanaris" and banner.subtitle.text == "NEUES GEBIET",
    "default zone banner lost its fallback")
banner.config.hideNewAreaSubtitle = true
banner:Refresh()
assert(banner.host:IsShown() and banner.title.text == "Tanaris" and banner.subtitle.text == "" and not banner.subtitle.shown,
    "chat lockdown prevented the switch from hiding just the open-world fallback")
local expiry = banner.expiresAt
local function Restriction(kind, state)
    restrictionStates[kind] = state
    ctx.events.ADDON_RESTRICTION_STATE_CHANGED(banner, "ADDON_RESTRICTION_STATE_CHANGED", kind, state)
end
Restriction(Enum.AddOnRestrictionType.Combat, 1)
assert(banner.subtitle.text == "NEUES GEBIET" and banner.subtitle.shown and banner.expiresAt == expiry,
    "activating restriction did not restore the fallback")
Restriction(Enum.AddOnRestrictionType.Map, 2)
Restriction(Enum.AddOnRestrictionType.Combat, 0)
assert(banner.subtitle.text == "NEUES GEBIET", "one lifted restriction overrode another active restriction")
Restriction(Enum.AddOnRestrictionType.Map, 0)
assert(banner.subtitle.text == "", "the fallback stayed visible after restrictions lifted")
ChangeZone("NEUES GEBIET", "Named subzone")
assert(banner.title.text == "Named subzone" and banner.subtitle.text == "NEUES GEBIET" and banner.subtitle.shown,
    "a real subtitle was suppressed because it matched the fallback text")
inside = true
ChangeZone("Dungeon")
assert(banner.subtitle.text == "NEUES GEBIET", "an instance banner lost its fallback")
inside = false
Restriction(Enum.AddOnRestrictionType.Map, secret)
ChangeZone("Kalimdor")
assert(banner.subtitle.text == "NEUES GEBIET", "an unknown restriction state suppressed the fallback")
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 44)
clock.Advance(4.1)
assert(banner.title.text == "Quest 44" and banner.subtitle.text == "QUEST ACCEPTED",
    "the toggle suppressed a quest subtitle")

-- A source change drops pending entries before the hold or fade can advance.
local config = banner.config
config.scenario = true
banner:Refresh()
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 45)
ctx.events.PLAYER_LEVEL_UP(banner, "PLAYER_LEVEL_UP", 28)
ctx.events.SCENARIO_COMPLETED(banner, "SCENARIO_COMPLETED")
subzone = "The Coreway"
ctx.events.ZONE_CHANGED(banner, "ZONE_CHANGED")
clock.Frame()
assert(#banner.queue == 4 and banner.queue[4].title == subzone)
config.quests, config.scenario, config.zone = false, false, false
banner:Refresh()
assert(#banner.queue == 1 and banner.queue[1].kind == "level", "disabled quests, scenarios or zones stayed queued")
ctx.events.QUEST_TURNED_IN(banner, "QUEST_TURNED_IN", 46)
assert(#banner.queue == 1, "disabled quest was newly queued")
clock.Advance(4.1)
assert(banner.title.text == "LEVEL 28" and banner.host.shown)
config.quests, config.animateBanner = true, true
banner:Refresh()
ctx.events.PLAYER_LEVEL_UP(banner, "PLAYER_LEVEL_UP", 29)
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 47)
clock.Advance(4.1)
assert(banner.leave:IsPlaying() and #banner.queue == 2)
config.level, config.animateBanner = false, false
banner:Refresh()
assert(banner.title.text == "Quest 47" and #banner.queue == 0, "ending a fade displayed a disabled level banner")

-- A replacement toast shares its kind with direct quests but needs both switches.
EventToastManagerFrame = Widget(UIParent)
function EventToastManagerFrame:DisplayToast(info) self.currentDisplayingToast = { toastInfo = info } end
config.eventToasts = true
banner:Refresh()
clock.Advance(2)
EventToastManagerFrame:DisplayToast({ eventType = Enum.EventToastEventType.QuestTurnedIn, title = "Quest toast", eventToastID = 48 })
ctx.events.QUEST_ACCEPTED(banner, "QUEST_ACCEPTED", 49)
EventToastManagerFrame:DisplayToast({ eventType = 25, title = "Flight point", eventToastID = 50 })
ctx.events.QUEST_TURNED_IN(banner, "QUEST_TURNED_IN", 51)
assert(#banner.queue == 4 and banner.queue[1].key == "toast:48" and banner.queue[3].kind == "notice")
S.editMode, config.eventToasts = true, false
banner:Refresh()
assert(#banner.queue == 2 and banner.queue[1].title == "Quest 49" and banner.queue[2].title == "Quest 51"
    and EventToastManagerFrame.parent == UIParent, "toast opt-out dropped direct quests or retained a toast")
clock.Advance(3)
S.editMode = false
banner:Refresh()
assert(banner.title.text == "Quest 49" and #banner.queue == 1)
clock.Advance(4.1)
assert(banner.title.text == "Quest 51" and #banner.queue == 0)

-- New unrelated alerts never acquire a per-frame polling loop.
for _, object in ipairs({ banner.host, first, second, overflow }) do assert(not object.OnUpdate) end
print("achievement scalar delivery, native fallback, combat queue, toggles and replay budget passed")
