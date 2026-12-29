local _, P = ...
local NS, S = P.NS, P.Suite
local ID = "announcements"
local Art = NS.AnnouncementArt
-- The place's biome keys (AnnouncementBiomes.lua); nil off WoW Forever.
local Biomes = P.AnnouncementBiomes
local IN_COMBAT = { inCombat = true }

-- Cinematic banners for zones and events. Blizzard's own banners, toasts and
-- alerts for the enabled kinds are hidden; their content is shown here.
local M = { queue = {}, achievementReceipts = setmetatable({}, { __mode = "k" }) }

local Text, ReadText, Number = S.PublicText, S.ReadText, S.Number
local Dispatch = S.Dispatch
local Tr = S.Text

local function FinishBanner(self)
    if not self.active or not self.showing or S.editMode then return end
    self.host:Hide()
    Art.StopGleam(self.art)
    self.current, self.showing, self.expiresAt = nil, false, nil
    self:Next()
end

local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", "MSUFSuiteAnnouncements", UIParent)
    host:SetSize(Art.WIDTH, Art.HEIGHT)
    host:SetFrameStrata("HIGH")
    host:EnableMouse(false)
    -- The banner's parts and their painting are shared with the menu's
    -- sample (MSUF_Suite/Core/AnnouncementArt.lua).
    self.art = Art.Create(host, S.CreateTexture, S.CreateFontString)
    local enter = host:CreateAnimationGroup()
    local fadeIn = enter:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(.22)
    local leave = host:CreateAnimationGroup()
    local fadeOut = leave:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(.36)
    leave:SetScript("OnFinished", function() FinishBanner(self) end)
    self.host, self.title, self.subtitle = host, self.art.title, self.art.subtitle
    self.enter, self.leave = enter, leave
    host:Hide()
end

-- anchor: Top center, Screen center (MSUF_Suite/Core/Catalog/HUD.lua).
local SCREEN_CENTER = 2

local function Theme(self)
    local c = self.config
    local level = not S.editMode and self.current ~= nil and self.current.levelGains ~= nil
    local skin = self.context and self.context:Skin()
    self.bannerTheme = Art.PrepareTheme(c, skin)
    Art.Theme(self.art, c, skin, level, self.bannerTheme)
    self.host:SetScale(c.scale / 100)
    self.host:ClearAllPoints()
    local point = c.anchor == SCREEN_CENTER and "CENTER" or "TOP"
    local target = c.frameAnchor
    local parent = (target or "") ~= "" and S.MoverParent(self.host, target, point) or UIParent
    self.host:SetPoint(point, parent, point, c.x, c.y)
end

local function CanHideNewAreaSubtitle()
    local inside = IsInInstance()
    if not S.Public(inside) or inside ~= false then return false end
    local inactive = Enum.AddOnRestrictionState.Inactive
    -- Activating restrictions already count during ADDON_RESTRICTION_STATE_CHANGED.
    for kind, restriction in pairs(Enum.AddOnRestrictionType) do
        -- Chat lockdown can be active independently of gameplay restrictions.
        if kind ~= "Chat" then
            local state = C_RestrictedActions.GetAddOnRestrictionState(restriction)
            if not S.Public(state) or state ~= inactive then return false end
        end
    end
    return true
end

local function Paint(self, item)
    local gains = item.levelGains
    if self.art.cleanLevel ~= Art.UseCleanLevel(self.config, gains ~= nil) then
        Art.Theme(self.art, self.config, nil, gains ~= nil, self.bannerTheme)
    end
    local height = self.art.cleanLevel and Art.LEVEL_HEIGHT or Art.HEIGHT
    if (self.bannerHeight or Art.HEIGHT) ~= height then
        self.bannerHeight = height
        self.host:SetHeight(height)
    end
    local subtitle = gains and Art.LevelDetails(self.config, gains) or item.subtitle
    if item.kind == "zone" and not subtitle then
        if not self.config.hideNewAreaSubtitle or not CanHideNewAreaSubtitle() then subtitle = Tr("NEW AREA") end
    end
    Art.Show(self.art, self.config, item.kind, item.title, subtitle, item.biomes)
end

local function OnRestriction(self)
    local item = self.current
    if self.config.hideNewAreaSubtitle and not S.editMode and item and item.kind == "zone" and not item.subtitle then
        Paint(self, item)
    end
end

-- Clearing the banner or opening Edit Mode cancels its hold timer.
local function Dismiss(self)
    if S.editMode then return end
    if self.config.animateBanner == false then FinishBanner(self) else self.leave:Play() end
end

local function ScheduleDismiss(self, delay)
    self.context:After(delay, Dismiss)
end

local function Display(self, item)
    self.current = item
    Art.StopGleam(self.art)
    self.leave:Stop()
    self.enter:Stop()
    Paint(self, item)
    self.host:SetAlpha(1)
    self.host:Show()
    if self.config.animateBanner ~= false then
        self.enter:Play()
        if self.config.bannerGleam ~= false
            and (item.kind ~= "quest" or not item.key or not item.key:match("^QUEST_ACCEPTED:")) then
            Art.PlayGleam(self.art, item.kind)
        end
    end
    self.showing = true
    self.expiresAt = GetTime() + self.config.duration
    ScheduleDismiss(self, self.config.duration)
end

function M:Next()
    if not self.active or self.showing or S.editMode or #self.queue == 0 then return end
    Display(self, table.remove(self.queue, 1))
end

local function ClearCurrent(self)
    Art.StopGleam(self.art)
    self.context:Cancel(Dismiss)
    self.enter:Stop()
    self.leave:Stop()
    self.current, self.showing, self.expiresAt = nil, false, nil
    if not S.editMode then
        self.host:Hide()
        self:Next()
    end
end

local function ClearKind(self, kind)
    for i = #self.queue, 1, -1 do
        if self.queue[i].kind == kind then table.remove(self.queue, i) end
    end
    if self.current and self.current.kind == kind then ClearCurrent(self) end
end

local function ActiveScenario()
    local _, stage, total = C_Scenario.GetInfo()
    return S.Finite(stage) and S.Finite(total) and stage >= 1 and stage <= total
end

local function HasQueuedKey(self, key)
    if self.current and self.current.key == key then return true end
    for i = 1, #self.queue do if self.queue[i].key == key then return true end end
    return false
end

-- Keep up to eight queued achievements (Blizzard admits two active and six
-- queued). Other banners keep their limit and never evict an achievement.
local function ReserveQueue(self, kind)
    local limit = kind == "achievement" and 8 or 4
    if #self.queue < limit then return true end
    for i = 1, #self.queue do
        if self.queue[i].kind ~= "achievement" then
            table.remove(self.queue, i)
            return true
        end
    end
    return false
end

local function Enqueue(self, kind, title, subtitle, key, levelGains, biomes)
    if not self.active or not Text(title) then return false end
    if key and (kind == "quest" or kind == "achievement") and HasQueuedKey(self, key) then return true end
    local now = GetTime()
    if kind ~= "achievement" and key and self.lastKey == key and now - (self.lastTime or 0) < 2 then return true end
    if not ReserveQueue(self, kind) then return false end
    self.lastKey, self.lastTime = key, now
    self.queue[#self.queue + 1] = { kind = kind, title = title, subtitle = subtitle, key = key, levelGains = levelGains,
        biomes = biomes }
    self:Next()
    return true
end

-- Direct events win over the matching Blizzard toast that follows them.
local function Direct(self, kind, title, subtitle, key, levelGains)
    self.lastDirect = self.lastDirect or {}
    self.lastDirect[kind] = GetTime()
    Enqueue(self, kind, title, subtitle, key, levelGains)
end

local function RecentlyDirect(self, kind)
    local recent = self.lastDirect and self.lastDirect[kind]
    return recent and GetTime() - recent < 1.5
end

local function Zone(self)
    if not self.active or not self.config.zone then return end
    local zone = ReadText(GetZoneText)
    local subzone = ReadText(GetSubZoneText)
    if not zone then return end
    local key = zone .. "/" .. (subzone or "")
    if self.lastZone == key then return end
    self.lastZone = key
    -- A queued or paused zone banner belongs to the area it announced.
    ClearKind(self, "zone")
    -- A keystone changes subzones repeatedly. The zone banner is useful in
    -- the world, but competes with objectives and combat in an active run.
    -- Retail and WoW Forever both have C_ChallengeMode (Forever runs no keystones).
    local active = C_ChallengeMode.IsChallengeModeActive()
    if S.Public(active) and active == true then return end
    local biomes = Biomes and self.config.showBiome ~= false and Biomes() or nil
    Enqueue(self, "zone", subzone or zone, subzone and zone, "zone:" .. key, nil, biomes)
end

-- Zone texts settle after the change events; read them on the next frame.
local function ScheduleZone(self)
    self.zoneJob:Request()
end

local function CurrentZoneKey()
    return (ReadText(GetZoneText) or "") .. "/" .. (ReadText(GetSubZoneText) or "")
end

local function Event(self, event, ...)
    if event == "PLAYER_ENTERING_WORLD" then
        ClearKind(self, "scenario")
        ClearKind(self, "zone")
        -- M.ApplyNative (below) is set when this file loads.
        self:ApplyNative()
        local initialLogin, reload = ...
        if initialLogin or reload then
            self.lastZone = CurrentZoneKey()
        else
            self.lastZone = nil
            if self.config.zone then ScheduleZone(self) end
        end
        return
    end
    if event == "ZONE_CHANGED_NEW_AREA" then ClearKind(self, "scenario") end
    if event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" or event == "ZONE_CHANGED_NEW_AREA" then
        ScheduleZone(self)
    elseif event == "QUEST_ACCEPTED" or event == "QUEST_TURNED_IN" then
        if not self.config.quests then return end
        -- Both start with the quest ID; QUEST_TURNED_IN goes on with the XP
        -- and money rewards (QuestLogDocumentation.lua).
        local id = ...
        if not Number(id) then return end
        local title = ReadText(C_QuestLog.GetTitleForQuestID, id)
        if title then
            Direct(self, "quest", title, event == "QUEST_ACCEPTED" and Tr("QUEST ACCEPTED") or Tr("QUEST COMPLETE"),
                event .. ":" .. id)
        end
    elseif event == "PLAYER_LEVEL_UP" and self.config.level then
        local level, health, power, talents, pvp, strength, agility, stamina, intellect, spirit = ...
        if S.Finite(level) then
            local gains = Art.LevelGains(health, power, talents, pvp, strength, agility, stamina, intellect, spirit)
            Direct(self, "level", Tr("LEVEL %d"):format(level), nil, "level:" .. level, gains)
        end
    elseif event == "SCENARIO_COMPLETED" and self.config.scenario then
        Direct(self, "scenario", Tr("SCENARIO COMPLETE"), ReadText(C_Scenario.GetInfo), "scenario")
    end
end

------------------------------------------------------------------ Blizzard banners
local function ToastKind(eventType)
    local types = Enum.EventToastEventType
    if not Number(eventType) then return "notice" end
    if eventType == types.QuestTurnedIn then return "quest" end
    if eventType == types.Scenario then return "scenario" end
    if eventType == types.LevelUp or eventType == types.LevelUpSpell
        or eventType == types.LevelUpDungeon or eventType == types.LevelUpRaid
        or eventType == types.LevelUpPvP or eventType == types.LevelUpOther then
        return "level"
    end
    return "notice"
end

-- Interactive scoreboards own Blizzard's queue until the player closes them.
-- For automatic toasts the mute parent survives the manager's own fade and
-- also shrinks the hit area of its mouse-enabled children.
local function ApplyToast(self, frame)
    if NS.Safety.IsForbidden(frame) then return end
    local auto = frame.hideAutomatically
    if self.config.eventToasts and S.Public(auto) and auto ~= false then
        local toast = frame.currentDisplayingToast
        local info = S.Public(toast) and type(toast) == "table" and toast.toastInfo
        if S.Public(info) and type(info) == "table" then
            local kind = ToastKind(info.eventType)
            local allowed = kind == "notice" or self.config[kind == "quest" and "quests" or kind]
            if allowed and Text(info.title) and self.context:Mute(frame) then return kind, info end
        end
    end
    self.context:Unmute(frame)
end

local function ToastSubtitle(info)
    local subtitle = Text(info.subtitle)
    local types, display = Enum.EventToastDisplayType, info.displayType
    if not subtitle or not S.Public(display) then return end
    if not Number(display) then return subtitle end
    if types and display == types.ChallengeMode and subtitle:find("%s", 1, true) then
        if S.Finite(info.time) and info.time >= 0 then
            return (subtitle:gsub("%%s", SecondsToClock(info.time / 1000, true), 1))
        end
        return nil
    end
    if types and display == types.WeeklyRewardUpgrade then
        local level = C_Item.GetDetailedItemLevelInfo(subtitle)
        if S.Finite(level) and level > 0 then return ITEM_LEVEL:format(level) end
        return nil
    end
    return subtitle
end

-- The banner frames Retail and Forever build (Blizzard_FrameXML ZoneText.xml,
-- Blizzard_BonusObjectiveTracker.xml). Their level-up banner is an event
-- toast (NativeToasts) and a world quest completion an alert (ALERT_SYSTEMS);
-- LevelUpDisplay exists only in the Mists flavor of the UI.
local ZONE_FRAMES = {
    { "ZoneTextFrame", "zone" }, { "SubZoneTextFrame", "zone" },
    { "ObjectiveTrackerTopBannerFrame", "quests" },
}

-- Blizzard keeps showing these frames, alerts and banners itself; the
-- context mutes them (Runtime.lua: no Hide and no hidden parent, so none of
-- their OnHide code runs in this addon's call, combat included).
local function NativeZone(self)
    if not self.context then return end
    for i = 1, #ZONE_FRAMES do
        local spec = ZONE_FRAMES[i]
        local frame = _G[spec[1]]
        if frame and not NS.Safety.IsForbidden(frame) then
            if self.config[spec[2]] then
                self.context:Mute(frame)
            else
                self.context:Unmute(frame)
            end
        end
    end
end

-- The post-hooks below run inside Blizzard's call chains: each goes through
-- S.Dispatch, so an error in our handler is reported and never breaks the
-- Blizzard code that called it. One shared function per hook; the module
-- table is the only instance.
local function OnDisplayToast(manager)
    local self = M
    if not self.active or not self.context or not self.config.eventToasts then return end
    local kind, info = ApplyToast(self, manager)
    if not info or kind == "scenario" and not ActiveScenario() then return end
    if kind == "level" then
        if info.eventType == Enum.EventToastEventType.LevelUp then return end
    elseif RecentlyDirect(self, kind) then
        return
    end
    local title, id = Text(info.title), info.eventToastID
    Enqueue(self, kind, title, ToastSubtitle(info), "toast:" .. tostring(Number(id) and id or title))
end

local function DisplayToastHook(manager)
    Dispatch(OnDisplayToast, manager)
end

local function NativeToasts(self)
    local frame = _G.EventToastManagerFrame
    if not frame or NS.Safety.IsForbidden(frame) then return end
    ApplyToast(self, frame)
    if not self.config.eventToasts then return end
    self.toastHooks = self.toastHooks or setmetatable({}, { __mode = "k" })
    -- hooksecurefunc raises when the hooked field is not a function.
    if self.toastHooks[frame] or type(frame.DisplayToast) ~= "function" then return end
    hooksecurefunc(frame, "DisplayToast", DisplayToastHook)
    self.toastHooks[frame] = true
end

-- AchievementAlertFrame_SetUp stores the scalar ShowAlert argument as
-- frame.id on Retail and Forever. Consume only alerts Blizzard elected to
-- show, retaining its account-repeat and pet-battle rules (AlertFrames.lua).
-- Pool release can refill this same frame inside OnHide. Reset at setup,
-- before the new ShowAlert hook runs, so that refill keeps its own receipt.
local function AchievementSetup(frame)
    M.achievementReceipts[frame] = nil
end

local function CaptureAchievement(self, frame)
    local id = frame.id
    local receipt = self.achievementReceipts[frame]
    if receipt ~= nil then return Number(id) and receipt == id end
    -- A failed conversion stays native for this pooled lifetime. Otherwise
    -- a later rescan could announce the same visible native alert again.
    self.achievementReceipts[frame] = false
    if not Number(id) or frame:IsProtected() then return false end
    local key = "achievement:" .. id
    local accepted = HasQueuedKey(self, key)
    if not accepted then
        local _, name = GetAchievementInfo(id)
        accepted = Enqueue(self, "achievement", name, Tr("ACHIEVEMENT EARNED"), key)
    end
    if not accepted then return false end
    self.achievementReceipts[frame] = id
    return true
end

local function SuppressAlerts(self, system, kind)
    if not self.active or not self.config[kind] then return end
    local pool = system and system.alertFramePool
    if not pool or type(pool.EnumerateActive) ~= "function" then return end
    local frames = self.alertScratch
    if not frames then
        frames = {}
        self.alertScratch = frames
    end
    local count = 0
    for frame in pool:EnumerateActive() do
        count = count + 1
        frames[count] = frame
    end
    for i = 1, count do
        local frame = frames[i]
        if frame and not NS.Safety.IsForbidden(frame) then
            local accepted = kind ~= "achievements" or CaptureAchievement(self, frame)
            if accepted and self.context:Mute(frame) then
                self.alertFrames[frame] = kind
            elseif not accepted then
                self.context:Unmute(frame)
                self.alertFrames[frame] = nil
            end
        end
        frames[i] = nil
    end
end

local ALERT_SYSTEMS = {
    { "AchievementAlertSystem", "achievements" },
    { "ScenarioAlertSystem", "scenario" },
    { "WorldQuestCompleteAlertSystem", "quests" },
}

-- self.alertHooks maps each hooked alert system to its announcement kind.
local function OnShowAlert(system, data)
    local self = M
    local kind = self.alertHooks[system]
    if not kind then return end
    SuppressAlerts(self, system, kind)
    if kind == "achievements" then return end
    if not self.active or not self.config[kind] or not S.Public(data) or type(data) ~= "table" then return end
    local title = kind == "quests" and Text(data.taskName) or kind == "scenario" and Text(data.name)
    local announcement = kind == "quests" and "quest" or kind
    if title and (announcement == "quest" or not RecentlyDirect(self, announcement)) then
        Enqueue(self, announcement, title, announcement == "quest" and Tr("QUEST COMPLETE") or Tr("SCENARIO COMPLETE"),
            announcement == "quest" and Number(data.questID) and "QUEST_TURNED_IN:" .. data.questID
                or "alert:" .. announcement .. ":" .. title)
    end
end

local function ShowAlertHook(system, data)
    Dispatch(OnShowAlert, system, data)
end

local function HookAlerts(self, system, kind)
    if kind == "achievements" then hooksecurefunc(system, "setUpFunction", AchievementSetup) end
    self.alertHooks[system] = kind
    hooksecurefunc(system, "ShowAlert", ShowAlertHook)
end

local function NativeAlerts(self)
    self.alertHooks = self.alertHooks or setmetatable({}, { __mode = "k" })
    self.alertFrames = self.alertFrames or setmetatable({}, { __mode = "k" })
    if not self.config.achievements then
        for frame in pairs(self.achievementReceipts) do self.achievementReceipts[frame] = nil end
    end
    for frame, kind in pairs(self.alertFrames) do
        if not self.config[kind] then
            self.context:Unmute(frame)
            self.alertFrames[frame] = nil
        end
    end
    for i = 1, #ALERT_SYSTEMS do
        local spec = ALERT_SYSTEMS[i]
        local system = _G[spec[1]]
        if system then
            if self.config[spec[2]] and not self.alertHooks[system] and type(system.ShowAlert) == "function" then
                HookAlerts(self, system, spec[2])
            end
            SuppressAlerts(self, system, spec[2])
        end
    end
end

local function NativeAnnouncements(self)
    NativeZone(self)
    NativeToasts(self)
    NativeAlerts(self)
end
M.ApplyNative = NativeAnnouncements

local function NativeSignature(c)
    return tostring(c.zone) .. ":" .. tostring(c.eventToasts) .. ":" .. tostring(c.quests) .. ":"
        .. tostring(c.achievements) .. ":" .. tostring(c.level) .. ":" .. tostring(c.scenario)
end

local SOURCE_SETTING = { quest = "quests", achievement = "achievements", notice = "eventToasts" }

local function PruneQueue(self)
    local c, queue = self.config, self.queue
    for i = #queue, 1, -1 do
        local item = queue[i]
        -- A toast also needs its own switch, even when its kind is still enabled.
        if not c[SOURCE_SETTING[item.kind] or item.kind] or (not c.eventToasts and item.key and item.key:find("^toast:")) then
            table.remove(queue, i)
        end
    end
end

local EVENTS = {
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "QUEST_ACCEPTED", "QUEST_TURNED_IN", "PLAYER_LEVEL_UP", "SCENARIO_COMPLETED",
}

function M:Enable()
    self.zoneJob = self.context:Coalesce(0, Zone)
    self.active = true
    Create(self)
    Theme(self)
    self.queue, self.showing, self.current, self.expiresAt, self.previewing = {}, false, nil, nil, nil
    for _, event in ipairs(EVENTS) do self.context:Event(event, Event, IN_COMBAT) end
    self.context:Event("ADDON_RESTRICTION_STATE_CHANGED", OnRestriction, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", NativeAnnouncements, IN_COMBAT)
    self.lastZone = CurrentZoneKey()
    NativeAnnouncements(self)
    self.nativeSignature = NativeSignature(self.config)
    if S.editMode then self:Refresh() end
end

function M:Refresh()
    Art.StopGleam(self.art)
    Theme(self)
    local signature = NativeSignature(self.config)
    local sourcesChanged = self.nativeSignature ~= signature
    if sourcesChanged then PruneQueue(self) end
    if self.config.animateBanner == false then
        local dismissing = self.leave:IsPlaying()
        self.enter:Stop()
        self.leave:Stop()
        if dismissing then FinishBanner(self) end
    end
    if sourcesChanged then
        if not self.config.achievements and self.current and self.current.kind == "achievement" then ClearCurrent(self) end
        NativeAnnouncements(self)
        self.nativeSignature = signature
    end
    if S.editMode then
        self.enter:Stop()
        self.leave:Stop()
        if not self.previewing then self.context:Cancel(Dismiss) end
        self.previewing = true
        Paint(self, { kind = "zone", title = Tr("ANNOUNCEMENTS"), subtitle = Tr("Zone and event preview"),
            biomes = Art.SAMPLE_BIOMES })
        self.host:SetAlpha(1)
        self.host:Show()
    else
        local wasPreviewing = self.previewing
        self.previewing = nil
        if wasPreviewing and self.showing and self.current then
            -- Edit Mode invalidates the old timer. Preserve its deadline:
            -- expired banners disappear; a live banner gets its remaining wait.
            local remaining = (self.expiresAt or 0) - GetTime()
            if remaining > 0 then
                ScheduleDismiss(self, remaining)
            else
                self.current, self.showing, self.expiresAt = nil, false, nil
            end
        end
        if self.showing and self.current then
            Paint(self, self.current)
        else
            self.host:Hide()
            self:Next()
        end
    end
end

-- The context's Release drops the dismissal and the zone read still due.
function M:Disable()
    Art.StopGleam(self.art)
    for frame in pairs(self.achievementReceipts) do self.achievementReceipts[frame] = nil end
    self.enter:Stop()
    self.leave:Stop()
    self.queue, self.showing, self.current, self.expiresAt, self.previewing = {}, false, nil, nil, nil
    if self.host then self.host:Hide() end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "banner", {
        label = "Announcements", order = 626, getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "anchor",
        point = function() return self.config.anchor == SCREEN_CENTER and "CENTER" or "TOP" end,
        historyKeys = { "scale" },
        extraControls = {
            { id = "scale", label = "Scale %", kind = "number", min = 60, max = 160, step = 1,
                get = function() return S.Config(ID).scale end,
                set = function(value) return S.Set(ID, "scale", value) end },
        },
    })
end

S.Install(ID, M)
