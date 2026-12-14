local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local Public = S.Public
local PREP_EVENTS = { "CHALLENGE_MODE_START", "CHALLENGE_MODE_RESET", "CHALLENGE_MODE_COMPLETED" }
local READY_NOTE_GAP = 8

-- Control can be lost before the taxi flag changes. The roster already
-- observes the player's flags. Solo, borrow that event until control returns.
function R.WatchTaxi(self, callback)
    local listen = self.listen
    local previous = listen.watchTaxi
    listen.watchTaxi = callback
    if listen.aura == "group" then return end
    if callback then
        R.Listen(self, "UNIT_FLAGS", callback, "player")
    elseif previous then
        self.context:RemoveEvent("UNIT_FLAGS")
    end
end

-- Instance changes are cold. Blizzard's difficulty metadata avoids hardcoded
-- raid sizes; Timewalking and keystone preparation use its named difficulty IDs.
-- The time limit of the keystone dungeon the player is in, in seconds: the
-- challenge map whose instance is this one (C_ChallengeMode.GetMapUIInfo).
local function KeystoneLimit(instanceID)
    if not Public(instanceID) or type(instanceID) ~= "number" then return end
    local maps = C_ChallengeMode.GetMapTable()
    if not Public(maps) or type(maps) ~= "table" then return end
    for _, challengeMapID in ipairs(maps) do
        local _, _, timeLimit, _, _, mapID = C_ChallengeMode.GetMapUIInfo(challengeMapID)
        if Public(mapID) and mapID == instanceID and Public(timeLimit) and type(timeLimit) == "number"
            and timeLimit > 0 then
            return timeLimit
        end
    end
end

function R.ReadEnvironment(self, event, onEvent)
    if event == "PLAYER_CONTROL_LOST" then
        R.WatchTaxi(self, onEvent)
    elseif event == "PLAYER_CONTROL_GAINED" or event == "PLAYER_ENTERING_WORLD" then
        R.WatchTaxi(self, nil)
    end
    local environment = self.environment
    local _, kind, difficulty, _, _, _, _, instanceID = GetInstanceInfo()
    local instanceType = Public(kind) and kind or false
    environment.instanceType = instanceType
    environment.preKey, environment.keystoneSeconds = false, nil
    local key = "showWorld"
    local ids = DifficultyUtil.ID
    local timewalking = ids and Public(difficulty) and type(difficulty) == "number" and
        (difficulty == ids.DungeonTimewalker or difficulty == ids.RaidTimewalker)
    local heroic, challenge, mythic, lfr
    if Public(difficulty) and type(difficulty) == "number" then
        local _, _, h, ch, _, m, _, finder = GetDifficultyInfo(difficulty)
        heroic, challenge, mythic, lfr = Public(h) and h == true, Public(ch) and ch == true,
            Public(m) and m == true, Public(finder) and finder == true
    end
    if timewalking then
        key = "showTimewalking"
    elseif instanceType == "raid" then
        key = lfr and "showRaidFinder" or mythic and "showRaidMythic" or heroic and "showRaidHeroic" or "showRaidNormal"
    elseif instanceType == "party" then
        key = challenge and "showMythicPlus" or mythic and "showDungeonMythic" or heroic and "showDungeonHeroic" or "showDungeonNormal"
        if NS.Client.modernEquipment and (challenge or mythic) then
            local active = C_ChallengeMode.IsChallengeModeActive()
            if event == "CHALLENGE_MODE_START" or event == "CHALLENGE_MODE_COMPLETED" then
                environment.challengeStarted = true
            elseif event == "CHALLENGE_MODE_RESET" or event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
                environment.challengeStarted = nil
            end
            environment.preKey = Public(active) and active == false and not environment.challengeStarted
            if environment.preKey and self.config.keystoneCover == 2 then
                environment.keystoneSeconds = KeystoneLimit(instanceID)
            end
        end
    elseif instanceType == "scenario" then
        key = "showScenarios"
    end
    environment.key = key
    -- Nothing shows where the instance type is unreadable, in arenas and
    -- battlegrounds, or while resting with that option on. Resting is read for
    -- its own option only; PLAYER_UPDATE_RESTING keeps it current
    -- (SyncPreparationEvents). Allowed asks this one flag.
    local resting = self.config.hideResting == true and IsResting()
    -- A taxi flight is independent of the setting for ordinary mounts.
    local taxi = UnitOnTaxi("player")
    environment.hidden = not Public(taxi) or taxi == true or instanceType == false or instanceType == "arena" or instanceType == "pvp"
        or Public(resting) and resting == true
end

-- A profile saved before a setting existed lacks its key; the catalog default
-- (MSUF_Suite/Core/Catalog/BuffReminders.lua) is the one source of its value.
-- Hot paths write `config.key or R.Default("key")`: the default is read only
-- when the key is missing, so a present setting costs what it always did.
local function Default(key)
    return NS.Defaults.suite.modules.buffReminders[key]
end
R.Default = Default
local function NumberSetting(config, key)
    local value = config[key]
    if type(value) == "number" then return value end
    return Default(key)
end

-- Seconds a buff must still last. Before a keystone starts, the dungeon's
-- timer or the chosen minutes replace the normal warning time.
function R.Threshold(self)
    local c, environment = self.config, self.environment
    if environment.preKey then
        if c.keystoneCover == 2 and environment.keystoneSeconds then return environment.keystoneSeconds end
        if c.keystoneCover == 3 then return (c.keystoneMinutes or Default("keystoneMinutes")) * 60 end
    end
    return (c.remindBeforeMinutes or Default("remindBeforeMinutes")) * 60
end

function R.PrepareReadyCheck(self)
    local config = self.config
    self.readyCheck.enabled = config.readyCheckMana or config.readyCheckIssues
        or NS.Client.modernEquipment and config.readyCheckRaidBuffNames
    if not config.readyCheckRaidBuffNames then R.CloseReadyRaidBuffNames(self) end
end

function R.SyncPreparationEvents(self, callback)
    local listen = not self.listen.suspended
    if listen and self.readyCheck.enabled then
        R.Listen(self, "READY_CHECK", callback)
    else
        self.context:RemoveEvent("READY_CHECK")
    end
    for i = 1, #PREP_EVENTS do
        local event = PREP_EVENTS[i]
        if listen and NS.Client.modernEquipment and self.config.keystoneCover ~= 1 then
            R.Listen(self, event, callback)
        else
            self.context:RemoveEvent(event)
        end
    end
end

-- The note hides after config.readyCheckDuration seconds (a context wait).
function R.HideReadyCheck(self)
    self.context:Cancel(R.HideReadyCheck)
    local label = self.readyCheck.label
    if label then label:Hide() end
end

-- The note hangs above the row. Where the notice lines hang there too (a bottom
-- anchor), it rises above them while they show, instead of over them.
local function ReadyNoteAnchor(self)
    local notices = self.notices
    if notices.label and notices.text and notices.text ~= "" and not R.NoteBelow(self.config, true) then
        return notices.label
    end
    return self.view.host
end

local function LowMana(self)
    if not self.config.readyCheckMana then return end
    local role = UnitGroupRolesAssigned("player")
    if not Public(role) or role ~= "HEALER" then return end
    local mana = Enum.PowerType.Mana
    local power, maximum = UnitPower("player", mana), UnitPowerMax("player", mana)
    if not Public(power) or not Public(maximum) or type(power) ~= "number" or type(maximum) ~= "number"
        or maximum <= 0 or power < 0 then return end
    local limit = NumberSetting(self.config, "readyCheckManaPercent")
    local percent = power / maximum * 100
    if percent < limit then return percent, limit end
end

local function OpenPreparation(action)
    if NS.InCombat() then return end
    if action.route == "gear" and S.OpenCharacterPanelTab and S.OpenCharacterPanelTab("gear") then return end
    local planner = S.PlanningTools
    if action.route == "loadouts" and planner and planner.Active() then
        planner.Window.Open("loadouts")
    elseif action.route == "gear" then
        S.Open("durabilityAlert")
    else
        S.Open("buffReminders")
    end
end

local function ShowPreparationAction(self, text, route)
    local readyCheck = self.readyCheck
    local action = readyCheck.action
    if not action then
        action = CreateFrame("Button", nil, self.view.host)
        action:SetPoint("BOTTOM", text, "TOP", 0, 2)
        action:SetSize(180, 18)
        action:SetClampedToScreen(true)
        action:SetScript("OnClick", OpenPreparation)
        action.label = S.CreateFontString(action, nil, "OVERLAY", "GameFontNormal")
        action.label:SetAllPoints(action)
        action.label:SetText(S.Text("Click for details"))
        hooksecurefunc(text, "Hide", function() action:Hide() end)
        readyCheck.action = action
    end
    S.SetFont(action.label, nil, 12, "OUTLINE")
    action.route = route
    action:Show()
end

function R.ReadyCheckActions(self, allowed)
    if allowed then R.ReadyCheck(self) end
    if NS.Client.modernEquipment and self.config.readyCheckRaidBuffNames then R.ReadyRaidBuffNames(self) end
end

function R.ReadyCheck(self)
    R.HideReadyCheck(self)
    if NS.IsCombatLocked() then return end
    local percent, limit = LowMana(self)
    local issues, route
    if self.config.readyCheckIssues then
        issues, route = S.ReadyCheckPreparation()
    end
    if not percent and not issues then return end
    local readyCheck = self.readyCheck
    local text = readyCheck.label
    if not text then
        text = S.CreateFontString(self.view.host, nil, "OVERLAY", "GameFontNormalLarge")
        readyCheck.label = text
    end
    -- Near the top edge there is no space above the icons for the
    -- preparation list and its action. Keep attached and cursor rows local.
    local c = self.config
    local fontSize = NumberSetting(c, "readyCheckSize")
    local clearance = issues and 160 or READY_NOTE_GAP + math.max(24, fontSize)
    if (c.point == 2 or c.point == 3 or c.point == 4) and c.y > -clearance
        and not c.followCursor and (not c.anchorTarget or c.anchorTarget == "") then
        text:ClearAllPoints()
        -- On wide screens place the 300-unit list beside the 398-unit quest
        -- cards. With less space the raid column uses that area.
        local width = issues and UIParent:GetWidth()
        if issues and Public(width) and type(width) == "number" and width >= 2048 then
            text:SetPoint("TOPRIGHT", UIParent, "TOP", -208, -172)
        else
            text:SetPoint("TOP", UIParent, "TOP", 0, -244)
        end
    else
        R.PlaceNote(text, ReadyNoteAnchor(self), self.config, false, READY_NOTE_GAP)
    end
    R.StyleNote(text, GameFontNormalLarge, NumberSetting(self.config, "readyCheckSize"))
    local message = percent and S.Text("Mana at the ready check: %d%%"):format(math.floor(percent + .5))
    local wrap = issues ~= nil
    if readyCheck.wrapped ~= wrap then
        if wrap or readyCheck.wrapped then
            text:SetWidth(wrap and 300 or 0)
            text:SetWordWrap(wrap)
        end
        readyCheck.wrapped = wrap
    end
    if issues then
        local details = S.Text("Ready check") .. "\n" .. issues
        message = message and message .. "\n" .. details or details
    end
    text:SetText(message)
    if percent and percent < limit / 2 then
        text:SetTextColor(1, .3, .25)
    else
        text:SetTextColor(1, .82, 0)
    end
    text:Show()
    if route then ShowPreparationAction(self, text, route) end
    self.context:After(NumberSetting(self.config, "readyCheckDuration"), R.HideReadyCheck)
end
