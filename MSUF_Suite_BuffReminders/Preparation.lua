local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local Public = S.Public
local PowerAlpha = NS.Client and NS.Client.PowerAlpha
local PREP_EVENTS = { "CHALLENGE_MODE_START", "CHALLENGE_MODE_RESET", "CHALLENGE_MODE_COMPLETED" }
-- The areas a difficulty decides between, and the switches each has: one for
-- all reminders and one per category.
local DIFFICULTY_AREAS = { "showDungeonNormal", "showDungeonHeroic", "showDungeonMythic", "showMythicPlus",
    "showRaidNormal", "showRaidHeroic", "showRaidMythic", "showRaidFinder", "showTimewalking" }
local AREA_SWITCHES = { "", "class_", "personal_", "consumable_" }
local PVP_AREAS = { arena = "showArena", pvp = "showBattleground" }
local READY_NOTE_GAP = 8

-- The roster already observes player flags. Solo, borrow the event until
-- both control and the taxi flag have settled, in either order.
function R.WatchTaxi(self, callback, landing)
    local listen = self.listen
    local previous = listen.watchTaxi
    listen.landing = landing
    if previous == callback then return end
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

-- Arenas and battlegrounds show nothing until their own switch is on.
function R.PvPHidden(self)
    local area = PVP_AREAS[self.environment.instanceType]
    return area ~= nil and self.config[area] ~= true
end

function R.ReadEnvironment(self, event, onEvent)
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
        local _, _, h, ch, dh, m, toggle, finder = GetDifficultyInfo(difficulty)
        -- In raids isHeroic is the lockout style: every Forever raid has it, a flexible Heroic raid does not.
        -- displayHeroic decides there; only the legacy sizes, which toggle with a Normal one, keep isHeroic.
        if instanceType == "raid" and toggle == nil then h = dh end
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
    local pvpArea, pvpHidden = PVP_AREAS[instanceType], R.PvPHidden(self)
    environment.key = pvpArea or key
    R.matchReads = pvpArea ~= nil and not pvpHidden
    -- Nothing shows where the instance type is unreadable, in a PvP area that
    -- is off, or while resting with that option on. Resting is read for
    -- its own option only; PLAYER_UPDATE_RESTING keeps it current
    -- (SyncEnvironmentEvents). Allowed asks this one flag.
    local resting = self.config.hideResting == true and IsResting()
    -- A taxi flight is independent of the setting for ordinary mounts.
    local taxi = UnitOnTaxi("player")
    local flying = not Public(taxi) or taxi == true
    if event == "PLAYER_CONTROL_LOST" then
        R.WatchTaxi(self, onEvent)
    elseif event == "PLAYER_CONTROL_GAINED" then
        R.WatchTaxi(self, flying and onEvent or nil, flying or nil)
    elseif not flying and (self.listen.landing or event == "PLAYER_ENTERING_WORLD") then
        R.WatchTaxi(self, nil)
    end
    environment.hidden = flying or instanceType == false or pvpHidden
        or Public(resting) and resting == true
end

local function DifficultyMatters(config)
    for _, area in ipairs(DIFFICULTY_AREAS) do
        for _, switch in ipairs(AREA_SWITCHES) do
            if config[switch .. area] == false then return true end
        end
    end
    return false
end

local function FollowEnvironment(self, event, callback)
    if callback then
        R.Listen(self, event, callback)
    else
        self.context:RemoveEvent(event)
    end
end

-- A match withholds auras. Its end gives them back without a loading screen,
-- so everything is read again.
local function RestrictionChanged(self, _, kind, state)
    if self.listen.suspended or not (Public(kind) and Public(state)) then return end
    if kind == Enum.AddOnRestrictionType.PvPMatch and state == Enum.AddOnRestrictionState.Inactive then
        self:Update("all")
    end
end

-- The resting event is followed only with "Hide while resting" on, the
-- difficulty event (a keystone starts inside the dungeon) only while an area
-- it can lead to is off, the restriction event only while a PvP area is on.
-- A fight does not release them: the rare events are ignored while suspended,
-- and the combat end reads the environment again.
-- Without a callback all are released.
function R.SyncEnvironmentEvents(self, callback)
    local c = self.config
    FollowEnvironment(self, "PLAYER_UPDATE_RESTING", c.hideResting and callback)
    FollowEnvironment(self, "PLAYER_DIFFICULTY_CHANGED", DifficultyMatters(c) and callback)
    FollowEnvironment(self, "ADDON_RESTRICTION_STATE_CHANGED",
        callback and (c.showArena or c.showBattleground) and RestrictionChanged)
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

-- Pre-key coverage changes the warning time, never the minimum total duration.
-- The third value says that it does: the class buffs' own seconds give way to it.
function R.Threshold(self)
    local c, environment = self.config, self.environment
    local minimum = (c.remindBeforeMinutes or Default("remindBeforeMinutes")) * 60
    if environment.preKey then
        if c.keystoneCover == 2 and environment.keystoneSeconds then return environment.keystoneSeconds, minimum, true end
        if c.keystoneCover == 3 then return (c.keystoneMinutes or Default("keystoneMinutes")) * 60, minimum, true end
    end
    return minimum, minimum
end

-- A bag update can request Forever food even when no potion is pending.
function R.SyncItemDataEvent(self, callback)
    if self.listen.suspended then
        self.stock.pendingPotion = nil
    elseif self.stock.pendingPotion or NS.Client.isForever and self.config.foreverWellFed then
        return R.Listen(self, "ITEM_DATA_LOAD_RESULT", callback)
    end
    self.context:RemoveEvent("ITEM_DATA_LOAD_RESULT")
end

function R.SyncPreparationEvents(self, callback)
    R.SyncItemDataEvent(self, callback)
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

local function HideReadyMana(ready)
    for i = 1, ready.manaSlots or 0 do ready.manaLabels[i]:Hide() end
    ready.hasManaText, ready.manaSlots, ready.details = nil, nil, nil
end

-- The note hides after config.readyCheckDuration seconds (a context wait).
function R.HideReadyCheck(self)
    self.context:Cancel(R.HideReadyCheck)
    local ready = self.readyCheck
    if ready.label then ready.label:Hide() end
    ready.showing, ready.critical = nil, nil
    if ready.hasManaText or ready.manaSlots then HideReadyMana(ready) end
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

-- The opt-in covers personal mana in every spec. Only other members
-- need a healer assignment, including in manually formed groups.
local function LowMana(unit, limit)
    if unit ~= "player" then
        local role = UnitGroupRolesAssigned(unit)
        if not Public(role) or role ~= "HEALER" then return end
        local exists, connected, dead = UnitExists(unit), UnitIsConnected(unit), UnitIsDeadOrGhost(unit)
        if not Public(exists) or not exists or not Public(connected) or not connected
            or not Public(dead) or dead ~= false then return end
    end
    local mana = Enum.PowerType.Mana
    local power, maximum = UnitPower(unit, mana), UnitPowerMax(unit, mana)
    if Public(maximum) and (type(maximum) ~= "number" or maximum <= 0) then return end
    if not Public(power) or not Public(maximum) then return nil, true end
    if type(power) ~= "number" or power < 0 then return end
    if power * 100 < maximum * limit then return power * 100 / maximum end
end

local function LowerMana(a, b)
    return a.percent < b.percent
end

local MAX_HEALERS = 6
local function HealerName(unit)
    local name = GetUnitName(unit, true)
    if not Public(name) or type(name) ~= "string" or name == "" then return S.Text("Healer") end
    return name
end

-- Current mana can be secret even before combat. Blizzard evaluates the
-- strict threshold and formats the number. Lua only places roster slots.
local function ManaCurve(ready, limit)
    if ready.manaLimit ~= limit then
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, 1)
        curve:AddPoint(limit / 100, 0)
        ready.manaCurve, ready.manaLimit = curve, limit
    end
    return ready.manaCurve
end

local function ShowProtectedMana(self, unit, index, limit)
    local ready = self.readyCheck
    ready.manaLabels = ready.manaLabels or {}
    local text = ready.manaLabels[index]
    if not text then
        text = S.CreateFontString(self.view.host, nil, "OVERLAY", "GameFontNormalLarge")
        ready.manaLabels[index] = text
    end
    local size = NumberSetting(self.config, "readyCheckSize")
    S.BuffRemindersStyleNote(text, GameFontNormalLarge, self.config, "readyCheck")
    local row = (index - 1) % MAX_HEALERS
    local column = math.floor((index - 1) / MAX_HEALERS)
    local offset = math.ceil(column / 2) * (column % 2 == 1 and 300 or -300)
    text:ClearAllPoints()
    text:SetPoint("BOTTOM", UIParent, "CENTER", offset, 86 + row * math.max(24, size + 5))
    local mana = Enum.PowerType.Mana
    if unit == "player" then
        text:SetFormattedText(S.Text("Mana at the ready check: %d%%"),
            UnitPowerPercent(unit, mana, false, CurveConstants.ScaleTo100))
    else
        text:SetFormattedText("%s  %d%%", HealerName(unit),
            UnitPowerPercent(unit, mana, false, CurveConstants.ScaleTo100))
    end
    text:SetAlpha((PowerAlpha or UnitPowerPercent)(unit, mana, false, ManaCurve(ready, limit)))
    text:Show()
end

local function AddOtherHealers(lines, others)
    table.sort(others, LowerMana)
    lines[#lines + 1] = S.Text("Healer mana")
    for i = 1, math.min(#others, MAX_HEALERS) do
        local row = ("%s  %d%%"):format(others[i].name, math.floor(others[i].percent))
        -- Pair short names so a raid fits between the reminder row and dialog.
        if i % 2 == 0 and #lines[#lines] + #row <= 26 then
            lines[#lines] = lines[#lines] .. "     " .. row
        else
            lines[#lines + 1] = row
        end
    end
    if #others > MAX_HEALERS then lines[#lines + 1] = ("+%d"):format(#others - MAX_HEALERS) end
end

-- Keep the personal warning first. Bound the text even for an all-healer raid.
local function ManaNote(self)
    if not self.config.readyCheckMana then return end
    local limit = NumberSetting(self.config, "readyCheckManaPercent")
    local lines, others, lowest, slots = {}, {}, limit, 0
    for _, unit in ipairs(R.ReadyRoster()) do
        local percent, protected = LowMana(unit, limit)
        if protected then
            slots = slots + 1
            ShowProtectedMana(self, unit, slots, limit)
        elseif percent then
            lowest = math.min(lowest, percent)
            if unit == "player" then
                lines[1] = S.Text("Mana at the ready check: %d%%"):format(math.floor(percent))
            else
                others[#others + 1] = { name = HealerName(unit), percent = percent }
            end
        end
    end
    if #others > 0 then AddOtherHealers(lines, others) end
    return #lines > 0 and table.concat(lines, "\n") or nil, lowest < limit / 2, #lines, slots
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
    S.BuffRemindersStyleNote(action.label, GameFontNormal, self.config, "readyCheck", false, true)
    action.route = route
    action:Show()
end

function R.ReadyCheckActions(self, allowed)
    if NS.InCombat() then return end
    -- The one-shot mana check can arrive while mounted before a pull.
    -- Keep normal area, resting, taxi and vehicle restrictions.
    local show = allowed(self)
    if show or self.config.readyCheckMana and allowed(self, true) then R.ReadyCheck(self, not show) end
    if NS.Client.modernEquipment and self.config.readyCheckRaidBuffNames then R.ReadyRaidBuffNames(self) end
end

local function PlaceReadyNote(self, text, issues, lineCount, slots)
    local c = self.config
    local top = c.point == 2 or c.point == 3 or c.point == 4
    local group = lineCount > 1
    local fontSize = NumberSetting(c, "readyCheckSize")
    if slots > 0 then
        text:ClearAllPoints()
        text:SetPoint("BOTTOM", UIParent, "CENTER", 0, 86 + math.min(slots, MAX_HEALERS) * math.max(24, fontSize + 5))
        return
    end
    local clearance = (issues and 160 or 0) + READY_NOTE_GAP + lineCount * math.max(24, fontSize + 4)
    if group then clearance = clearance + 48 end
    if not top or c.y <= -clearance or c.followCursor or (c.anchorTarget and c.anchorTarget ~= "") then
        R.PlaceNote(text, ReadyNoteAnchor(self), self.config, false, READY_NOTE_GAP)
        return
    end
    text:ClearAllPoints()
    -- Leave the top-center quest cards alone on wide screens. On smaller
    -- screens the ready dialog occupies the center, with raid frames beside it.
    local width = UIParent:GetWidth()
    if (issues or group) and Public(width) and type(width) == "number" and width >= 2048 then
        text:SetPoint("TOPRIGHT", UIParent, "TOP", -208, -172)
    elseif group then
        local height, used = UIParent:GetHeight(), text:GetStringHeight()
        if Public(height) and Public(used) and type(height) == "number" and type(used) == "number"
            and used + 76 + 56 <= height / 2 then
            text:SetPoint("BOTTOM", UIParent, "CENTER", 0, 76)
        else
            text:SetPoint("TOP", UIParent, "TOP", 0, -56)
        end
    else
        text:SetPoint("TOP", UIParent, "TOP", 0, -244)
    end
end

function R.PrepareReadyCheck(self)
    local config, ready = self.config, self.readyCheck
    ready.enabled = config.readyCheckMana or config.readyCheckIssues
        or NS.Client.modernEquipment and config.readyCheckRaidBuffNames
    if not config.readyCheckRaidBuffNames then R.CloseReadyRaidBuffNames(self) end
    if not ready.enabled then
        R.HideReadyCheck(self)
    elseif not config.readyCheckMana and (ready.hasManaText or ready.manaSlots) then
        if not (config.readyCheckIssues and ready.details) then return R.HideReadyCheck(self) end
        -- Keep the original preparation snapshot, action and deadline.
        if ready.hasManaText then
            ready.label:SetText(ready.details)
            ready.critical = nil
        end
        HideReadyMana(ready)
        PlaceReadyNote(self, ready.label, true, 0, 0)
    end
    if ready.showing then
        S.BuffRemindersStyleNote(ready.label, GameFontNormalLarge, config, "readyCheck", ready.critical)
        if ready.action then
            S.BuffRemindersStyleNote(ready.action.label, GameFontNormal, config, "readyCheck", false, true)
        end
    end
    for i = 1, ready.manaSlots or 0 do
        S.BuffRemindersStyleNote(ready.manaLabels[i], GameFontNormalLarge, config, "readyCheck")
    end
end

function R.ReadyCheck(self, manaOnly)
    R.HideReadyCheck(self)
    if NS.IsCombatLocked() then return end
    local message, critical, lineCount, slots = ManaNote(self)
    local issues, route
    if not manaOnly and self.config.readyCheckIssues then
        issues, route = S.ReadyCheckPreparation()
    end
    if not message and not issues and (slots or 0) == 0 then return end
    self.context:After(NumberSetting(self.config, "readyCheckDuration"), R.HideReadyCheck)
    local readyCheck = self.readyCheck
    if slots and slots > 0 then readyCheck.manaSlots = slots end
    if not message and not issues then return end
    if message then readyCheck.hasManaText = true end
    local text = readyCheck.label
    if not text then
        text = S.CreateFontString(self.view.host, nil, "OVERLAY", "GameFontNormalLarge")
        readyCheck.label = text
    end
    readyCheck.showing, readyCheck.critical = true, critical
    S.BuffRemindersStyleNote(text, GameFontNormalLarge, self.config, "readyCheck", critical)
    local wrap = issues ~= nil or (lineCount or 0) > 1
    if readyCheck.wrapped ~= wrap then
        if wrap or readyCheck.wrapped then
            text:SetWidth(wrap and 300 or 0)
            text:SetWordWrap(wrap)
        end
        readyCheck.wrapped = wrap
    end
    if issues then
        local details = S.Text("Ready check") .. "\n" .. issues
        if message or readyCheck.manaSlots then readyCheck.details = details end
        message = message and message .. "\n" .. details or details
    end
    text:SetText(message)
    PlaceReadyNote(self, text, issues, lineCount or 0, slots or 0)
    text:Show()
    if route then ShowPreparationAction(self, text, route) end
end
