local _, P = ...
local NS, S = P.NS, P.Suite

local M = {}
local DELETE_DIALOGS = { "DELETE_GOOD_ITEM", "DELETE_GOOD_QUEST_ITEM" }
local CVAR_CHOICES = {
    { "keepMapVisible", "mapFade", "0" },
    { "playerMapCoords", "worldMapShowPlayerCoords", "1" },
    { "cursorMapCoords", "worldMapShowCursorCoords", "1" },
    { "hideLowHealthFlash", "doNotFlashLowHealthWarning", "1" },
    { "alternateScreenFlash", "overrideScreenFlash", "1" },
    { "muteMusic", "Sound_EnableMusic", "0" },
    { "muteAmbience", "Sound_EnableAmbience", "0" },
    { "muteDialog", "Sound_EnableDialog", "0" },
    { "muteErrorSpeech", "Sound_EnableErrorSpeech", "0" },
}

local function FillDelete(dialog)
    -- Blizzard still owns the button and its confirmation handler.
    if M.active and M.config.fillDelete then dialog:GetEditBox():SetText(DELETE_ITEM_CONFIRM_STRING) end
end

-- Blizzard_StaticPopup_Game defines both dialogs before any addon loads.
local function InstallDeleteHooks(self)
    if not self.config.fillDelete or self.deleteHooked then return end
    for _, key in ipairs(DELETE_DIALOGS) do hooksecurefunc(StaticPopupDialogs[key], "OnShow", FillDelete) end
    self.deleteHooked = true
end

local function SetScreenshotNotice(self)
    local frame = ActionStatus
    if self.config.hideScreenshotSuccess then
        if self.screenshotWasRegistered == nil then
            self.screenshotWasRegistered = frame:IsEventRegistered("SCREENSHOT_SUCCEEDED")
        end
        if self.screenshotWasRegistered then frame:UnregisterEvent("SCREENSHOT_SUCCEEDED") end
    elseif self.screenshotWasRegistered ~= nil then
        if self.screenshotWasRegistered then frame:RegisterEvent("SCREENSHOT_SUCCEEDED") end
        self.screenshotWasRegistered = nil
    end
end

local SHOT_EVENTS = {
    PLAYER_LEVEL_UP = "screenshotLevel", ACHIEVEMENT_EARNED = "screenshotAchievement",
    ENCOUNTER_END = "screenshotBoss", BOSS_KILL = "screenshotBoss",
}

local function TakeScreenshot(self)
    local reasons = self.shotReasons
    self.shotReasons = nil
    if not self.active or not reasons then return end
    for key in pairs(reasons) do
        if self.config[key] then
            Screenshot()
            return
        end
    end
end

local function Moment(self, event, id, alreadyEarned, _, _, success)
    if event == "ENCOUNTER_END" and (not S.Finite(success) or success ~= 1) then return end
    if event == "ACHIEVEMENT_EARNED" and (not S.Public(alreadyEarned) or alreadyEarned == true) then return end
    if SHOT_EVENTS[event] == "screenshotBoss" and S.Finite(id) then
        local now = GetTime()
        if self.lastBoss == id and self.lastBossAt and now - self.lastBossAt < 3 then return end
        self.lastBoss, self.lastBossAt = id, now
    end
    if not self.shotReasons then
        self.shotReasons = {}
        self.context:After(self.config.screenshotDelay or .75, TakeScreenshot)
    end
    self.shotReasons[SHOT_EVENTS[event]] = true
end

local function SyncScreenshots(self)
    for event, key in pairs(SHOT_EVENTS) do
        if self.config[key] and NS.Client.SupportsEvent(event) then
            self.context:Event(event, Moment, { inCombat = true })
        else
            self.context:RemoveEvent(event)
        end
    end
    if self.shotReasons and not (self.config.screenshotLevel or self.config.screenshotAchievement or self.config.screenshotBoss) then
        self.context:Cancel(TakeScreenshot)
        self.shotReasons = nil
    end
end

-- Blizzard reads the scroll targets in MarkCanvasDirty just before each
-- quest pin's protected passthrough update. Even a restore before combat
-- leaves those fields tainted. Remember the visible bounds on our side.
local function HideMapView()
    if M.mapHint then M.mapHint:Hide() end
end

local function PlayerMapID(map)
    local zone, mapID = MapUtil.GetDisplayableMapForPlayer(), map:GetMapID()
    if S.Finite(zone) and S.Finite(mapID) and mapID == zone then return mapID end
end

local function SaveMapView(map)
    if not M.active or not M.config.rememberMapView then return end
    HideMapView()
    M.mapView = nil
    local mapID = PlayerMapID(map)
    if not mapID then return end
    local scroll = map.ScrollContainer
    local scale = scroll:GetCanvasScale()
    local x, y = scroll:GetCurrentScrollX(), scroll:GetCurrentScrollY()
    if not S.Finite(scale) or scale <= 0 or not S.Finite(x) or not S.Finite(y) then return end
    -- At the edges the viewport centre is half a viewport from the edge.
    local halfWidth, _, halfHeight = scroll:CalculateScrollExtentsAtScale(scale)
    if not S.Finite(halfWidth) or not S.Finite(halfHeight) or halfWidth <= 0 or halfHeight <= 0 then return end
    if halfWidth >= .499 and halfHeight >= .499 then return end
    M.mapView = { mapID = mapID, x = x, y = y, width = 2 * halfWidth, height = 2 * halfHeight }
end

local function CreateMapHint(canvas)
    local hint = S.CreateFrame("Frame", nil, canvas)
    hint:EnableMouse(false)
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local edge = S.CreateTexture(hint, nil, "OVERLAY")
        if side == "TOP" or side == "BOTTOM" then
            edge:SetPoint(side .. "LEFT")
            edge:SetPoint(side .. "RIGHT")
            edge:SetHeight(3)
        else
            edge:SetPoint("TOP" .. side)
            edge:SetPoint("BOTTOM" .. side)
            edge:SetWidth(3)
        end
        edge:SetColorTexture(1, .74, .25, .9)
    end
    return hint
end

local function ShowMapView(map)
    local view = M.mapView
    if not M.active or not M.config.rememberMapView or not view or NS.InCombat() then return end
    if PlayerMapID(map) ~= view.mapID then
        M.mapView = nil
        return
    end
    local canvas = map:GetCanvas()
    local width, height = canvas:GetSize()
    if not S.Finite(width) or not S.Finite(height) or width <= 0 or height <= 0 then return end
    local scale = map.ScrollContainer:GetCanvasScale()
    if not S.Finite(scale) or scale <= 0 then return end
    local hint = M.mapHint or CreateMapHint(canvas)
    M.mapHint = hint
    -- Above exploration art, below quest pins. Keep the border legible on a compact map.
    hint:SetFrameLevel(map:GetPinFrameLevelsManager():GetValidFrameLevel("PIN_FRAME_LEVEL_MAP_HIGHLIGHT"))
    hint:SetScale(1 / scale)
    hint:SetSize(width * view.width * scale, height * view.height * scale)
    hint:SetPoint("CENTER", canvas, "TOPLEFT", width * view.x * scale, -height * view.y * scale)
    hint:Show()
    M.context:After(2, HideMapView)
end

local function AttachMap(self)
    local map = WorldMapFrame
    if self.mapHook == map or not NS.Safety.CanAccessFrame(map) then return end
    self.mapHook = map
    NS.Safety.HookScript(map, "OnHide", SaveMapView)
    NS.Safety.HookScript(map, "OnShow", ShowMapView)
    hooksecurefunc(map, "OnMapChanged", HideMapView)
end

local function LogoutPopup(which)
    if not M.active or not M.config.restedLogout or not S.Public(which)
        or (which ~= "CAMP" and which ~= "QUIT") or not StaticPopup_FindVisible(which) then return end
    local resting = IsResting()
    if S.Public(resting) and resting == false then
        S.Print(S.Text("You are logging out outside a rest area. Rested experience builds more slowly here."))
    end
end

local function SyncMoments(self)
    SyncScreenshots(self)
    if self.config.rememberMapView then
        AttachMap(self)
        self.context:Event("PLAYER_ENTERING_WORLD", AttachMap)
    else
        HideMapView()
        self.mapView = nil
        self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
    end
    if NS.Client.isForever and self.config.restedLogout and not self.logoutHook then
        hooksecurefunc("StaticPopup_Show", LogoutPopup)
        self.logoutHook = true
    end
end

-- The character window at merchants (CharacterPanel.lua owns the window).
local function MerchantShown(self)
    if self.config.vendorCharacter then S.OpenCharacterFor(self) end
end

local function MerchantClosed(self)
    S.CloseCharacterFor(self)
end

local function SyncCVar(self, key, enabled, value)
    self.appliedCVars = self.appliedCVars or {}
    if enabled then
        if self.appliedCVars[key] ~= value and self.context:CVar(key, value) then
            self.appliedCVars[key] = value
        end
    else
        S.RestoreCVar(self.id, key)
        self.appliedCVars[key] = nil
    end
end

-- Escape shows CinematicFrame.closeDialog for a real cinematic, a scene the
-- player may cancel, or a vehicle sequence the player may leave. Blizzard's
-- confirm button runs CinematicFrame_CancelCinematic, which ends a vehicle
-- sequence through VehicleExit() (Blizzard_FrameXML/Shared/CinematicFrame.lua).
-- This helper ends only real cinematics and cancellable scenes; it never
-- leaves a vehicle sequence on the player's behalf.
local function EndCinematic(realCinematic)
    if NS.IsCombatLocked() then return end
    if realCinematic then
        StopCinematic()
    elseif IsInCinematicScene() and CanCancelScene() then
        CancelScene()
    end
end

local function ConfirmCinematic()
    if not M.active or not M.config.skipCinematicConfirm then return end
    local real = CinematicFrame.isRealCinematic
    EndCinematic(S.Public(real) and real == true)
end

-- CinematicFrame.xml binds <OnEvent function="CinematicFrame_OnEvent"/> while
-- it loads, so replacing that global never reaches the frame. A script hook
-- runs right after Blizzard's handler took the frame up for CINEMATIC_START;
-- canBeCancelled is false for vehicle sequences.
local function CinematicEvent(_, event, canBeCancelled)
    if event ~= "CINEMATIC_START" or not M.active or not M.config.autoSkipCinematic then return end
    EndCinematic(S.Public(canBeCancelled) and canBeCancelled == true)
end

local function ConfirmMovie()
    if M.active and M.config.skipCinematicConfirm and not NS.IsCombatLocked() then
        MovieFrame:FinishMovie()
    end
end

-- MovieFrameMixin:OnEvent calls self:PlayMovie, so the method hook runs.
local function AfterMovie(frame)
    if M.active and M.config.autoSkipCinematic and not NS.IsCombatLocked()
        and frame:IsShown() then
        frame:FinishMovie()
    end
end

------------------------------------------------------------------ auction house
-- Blizzard keeps the Current Expansion Only filter in its per-character
-- g_auctionHouseFilters. A value written there by addon code would be read
-- by every later search and toggle, so the purchase and posting calls would
-- run tainted (Blizzard_AuctionHouseSearchBar.lua). The helper only reads the
-- filter and, while it is off, marks Blizzard's filter button; ticking the
-- choice there is the player's own click, and Blizzard keeps it.
local HINT_R, HINT_G, HINT_B = 1, .74, .25

local function ExpansionFilterOn()
    local saved = g_auctionHouseFilters
    local filters = saved and saved.filters
    return filters ~= nil and filters[Enum.AuctionHouseFilter.CurrentExpansionOnly] == true
end

local function HintFrame(self)
    if self.auctionHint then return self.auctionHint end
    local button = AuctionHouseFrame.SearchBar.FilterButton
    local hint = S.CreateFrame("Frame", nil, button)
    hint:SetPoint("TOPLEFT", button, "TOPLEFT", -2, 2)
    hint:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", 2, -2)
    for _, edge in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" } }) do
        local line = S.CreateTexture(hint, nil, "OVERLAY")
        line:SetPoint(edge[1])
        line:SetPoint(edge[2])
        line:SetHeight(2)
        line:SetColorTexture(HINT_R, HINT_G, HINT_B, 1)
    end
    hint.text = S.CreateFontString(hint, nil, "OVERLAY")
    S.SetFont(hint.text, nil, 11, "OUTLINE")
    hint.text:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
    hint.text:SetTextColor(HINT_R, HINT_G, HINT_B)
    hint.text:SetText(string.format(S.Text("%s is off"), AUCTION_HOUSE_FILTER_CURRENTEXPANSION_ONLY))
    self.auctionHint = hint
    return hint
end

local function AuctionHint()
    local wanted = M.active and M.config.auctionExpansionHint and AuctionHouseFrame:IsShown()
        and not ExpansionFilterOn()
    if wanted then
        HintFrame(M):Show()
    elseif M.auctionHint then
        M.auctionHint:Hide()
    end
end

-- Blizzard_AuctionHouseUI loads on demand. OnFilterToggled follows every
-- filter click and Reset follows Clear filters; hooks cannot be removed.
local function HookAuction(self)
    if self.auctionHooked or not _G.AuctionHouseFrame then return end
    AuctionHouseFrame:HookScript("OnShow", AuctionHint)
    hooksecurefunc(AuctionHouseFrame.SearchBar, "OnFilterToggled", AuctionHint)
    hooksecurefunc(AuctionHouseFrame.SearchBar.FilterButton, "Reset", AuctionHint)
    self.auctionHooked = true
    self.context:RemoveEvent("ADDON_LOADED")
end

local function AuctionLoaded(self, _, addon)
    if addon == "Blizzard_AuctionHouseUI" and self.config.auctionExpansionHint then HookAuction(self) end
end

local function SyncAuction(self)
    if self.config.auctionExpansionHint and not self.auctionHooked then
        if _G.AuctionHouseFrame then HookAuction(self) else self.context:Event("ADDON_LOADED", AuctionLoaded) end
    elseif not self.auctionHooked then
        self.context:RemoveEvent("ADDON_LOADED")
    end
    if self.auctionHooked then AuctionHint() end
end

-- Script and method hooks cannot be removed; they do nothing while off.
local function SyncCinematics(self)
    if self.cinematicHooked or not self.config.skipCinematicConfirm and not self.config.autoSkipCinematic then
        return
    end
    CinematicFrame.closeDialog:HookScript("OnShow", ConfirmCinematic)
    CinematicFrame:HookScript("OnEvent", CinematicEvent)
    -- CloseDialog keeps its shown flag from login on and after a skip, and PlayMovie shows
    -- the frame before it hides the dialog. So the hook follows the key press, not OnShow.
    hooksecurefunc(MovieFrame, "ShowCloseDialog", ConfirmMovie)
    hooksecurefunc(MovieFrame, "PlayMovie", AfterMovie)
    self.cinematicHooked = true
end

-- Sound switches are shared by all characters on this client. Give them
-- back before the next character can record our mute as its baseline.
local function ReleaseSound(self)
    for _, choice in ipairs(CVAR_CHOICES) do
        local key = choice[2]
        if key:sub(1, 6) == "Sound_" and self.appliedCVars[key] then S.RestoreCVar(self.id, key) end
    end
end

-- Matches the native circle / outline / icon combination. Slot 1 releases ownership.
local function SyncHighlight(self)
    local mode = (self.config.selfHighlight or 1) - 2
    if NS.Client.isForever then return end
    local owns = mode >= 0
    SyncCVar(self, "findYourselfAnywhere", owns, mode > 0 and "1" or "0")
    SyncCVar(self, "findYourselfModeCircle", owns, mode % 2 == 1 and "1" or "0")
    SyncCVar(self, "findYourselfModeOutline", owns, mode % 4 >= 2 and "1" or "0")
    SyncCVar(self, "findYourselfModeIcon", owns, mode >= 4 and "1" or "0")
end

local function Sync(self)
    SyncHighlight(self)
    SyncCVar(self, "showTutorials", self.config.hideTutorials, "0")
    for i = 1, #CVAR_CHOICES do
        local choice = CVAR_CHOICES[i]
        SyncCVar(self, choice[2], self.config[choice[1]], choice[3])
    end
    if self.config.muteMusic or self.config.muteAmbience or self.config.muteDialog or self.config.muteErrorSpeech then
        self.context:Event("PLAYER_LOGOUT", ReleaseSound, { inCombat = true })
    else
        self.context:RemoveEvent("PLAYER_LOGOUT")
    end
    InstallDeleteHooks(self)
    SetScreenshotNotice(self)
    SyncMoments(self)
    SyncCinematics(self)
    SyncAuction(self)
    if self.config.vendorCharacter then
        self.context:Event("MERCHANT_SHOW", MerchantShown)
        self.context:Event("MERCHANT_CLOSED", MerchantClosed)
        if MerchantFrame:IsShown() then MerchantShown(self) end
    else
        self.context:RemoveEvent("MERCHANT_SHOW")
        self.context:RemoveEvent("MERCHANT_CLOSED")
        S.CloseCharacterFor(self)
    end
end

function M:Enable()
    -- The old owner may still hold records from before the Chat menu split.
    S.RestoreCVar(self.id, "chatMouseScroll")
    S.RestoreCVar(self.id, "chatClassColorOverride")
    S.RestoreCVar(self.id, "whisperMode")
    Sync(self)
end
function M:Refresh() Sync(self) end
function M:Disable()
    S.CloseCharacterFor(self)
    if self.auctionHint then self.auctionHint:Hide() end
    self.appliedCVars = nil
    HideMapView()
    self.mapView, self.shotReasons = nil, nil
    self.lastBoss, self.lastBossAt = nil, nil
    if self.screenshotWasRegistered then ActionStatus:RegisterEvent("SCREENSHOT_SUCCEEDED") end
    self.screenshotWasRegistered = nil
end

S.Install("dailyComfort", M)
