local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
if NS.Client.isForever then return end
local ID, M = "dungeonPortals", { buttons = {} }
local Public, Finite, Text = S.Public, S.Finite, S.PublicText
local SET = NS.DungeonPortalSet
local Book = NS.DungeonPortalBook
local Field, Season, MapOf, LearnedPortals = Book.Field, Book.Season, Book.MapOf, Book.Read

local function CustomSet(text)
    local set = {}
    for token in (Text(text) or ""):sub(1, 1200):gmatch("%d+") do set[tonumber(token)] = true end
    return next(set) and set or nil
end

-- The learned portals the flyout and the DataText menus list (portalSet).
-- The season keeps one portal per dungeon, the newer spell. A season the
-- client has not sent yet and an empty custom set list every learned portal.
-- The group-join suggestion always reads every learned portal.
local function Shown(spells, config, season)
    local mode = config and config.portalSet or SET.SEASON
    local chosen = mode == SET.CUSTOM and CustomSet(config.customPortals)
    if not chosen and (mode ~= SET.SEASON or not season) then return spells end
    if not chosen then return Book.ForSeason(spells, season) end
    local shown = {}
    for _, spell in ipairs(spells) do
        if chosen[spell.id] then shown[#shown + 1] = spell end
    end
    return shown
end

-- The Suite's portal menu (DataTexts) reads the list this module keeps
-- current through SPELLS_CHANGED; a switched-off module scans on request.
local EMPTY = {}
function S.LearnedDungeonPortals()
    if NS.InCombat() then return M.active and M.shown or EMPTY end
    if M.active and M.shown then
        if M.dirty then M:Rescan() end
        return M.shown
    end
    local spells, _, season = LearnedPortals()
    return Shown(spells, S.Config(ID), season)
end

local function ByLabel(a, b)
    return a.label == b.label and a.id < b.id or a.label < b.label
end

-- The portal picker of the options (cold, once per opened menu): the
-- portals to current season dungeons, the other learned ones and the ones
-- not learned yet, each by its dungeon (two portals to one dungeon add their
-- spell names). seasonStart marks one portal per season dungeon, as Shown
-- picks it (learned first, then the newer spell). seasonKnown is false while
-- the client has not sent the season.
function S.DungeonPortalChoices()
    if NS.InCombat() then return { season = {}, learned = {}, later = {} }, false end
    local unlearned, list, labels = {}, {}, {}
    local spells, _, season = LearnedPortals(unlearned)
    local function Add(spellID, spell)
        local info = not spell and C_Spell.GetSpellInfo(spellID)
        local name = spell and spell.name or Text(Field(info, "name"))
        if not name then return end
        local map = MapOf(spellID, season)
        local destination = spell and spell.destination
        if not destination and map then destination = Text((C_ChallengeMode.GetMapUIInfo(map))) end
        local label = destination or name
        labels[label] = (labels[label] or 0) + 1
        list[#list + 1] = { id = spellID, name = name, icon = spell and spell.icon or Field(info, "iconID"),
            destination = destination, label = label, learned = spell ~= nil, map = map,
            season = map ~= nil and season ~= nil and season[map] ~= nil }
    end
    for _, spell in ipairs(spells) do Add(spell.id, spell) end
    for spellID in pairs(unlearned) do Add(spellID) end
    local groups, start = { season = {}, learned = {}, later = {} }, {}
    for _, choice in ipairs(list) do
        if labels[choice.label] > 1 and choice.destination then choice.label = choice.label .. " (" .. choice.name .. ")" end
        local group = choice.season and groups.season or choice.learned and groups.learned or groups.later
        group[#group + 1] = choice
        local other = choice.season and start[choice.map]
        if choice.season and (not other or choice.learned and not other.learned
            or choice.learned == other.learned and choice.id > other.id) then start[choice.map] = choice end
    end
    for _, choice in pairs(start) do choice.seasonStart = true end
    for _, group in pairs(groups) do table.sort(group, ByLabel) end
    return groups, season ~= nil
end

local function Tooltip(button)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    if button.itemID then GameTooltip:SetItemByID(button.itemID) else GameTooltip:SetSpellByID(button.spellID) end
    GameTooltip:Show()
end

local function SpellButton(self, parent)
    local button = S.CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    button:SetAttribute("type", "spell")
    button:SetAttribute("useOnKeyDown", false)
    button:RegisterForClicks("AnyUp")
    button.icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
    button.icon:SetAllPoints()
    button.cooldown = S.CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints()
    button.cooldown:SetDrawEdge(false)
    button.cooldowns = { button.cooldown }
    S.QoLShapeIcon("hud", button, button.icon, button.cooldowns)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    button:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    return button
end

local function SetCooldown(button)
    if button.itemID then
        local start, duration = C_Item.GetItemCooldown(button.itemID)
        if Finite(start) and Finite(duration) and duration > 0 then
            button.cooldown:SetCooldown(start, duration)
        else
            button.cooldown:Clear()
        end
        return
    end
    local duration = C_Spell.GetSpellCooldownDuration(button.spellID)
    if Public(duration) and duration == nil then
        button.cooldown:Clear()
    else
        button.cooldown:SetCooldownFromDurationObject(duration)
    end
end

local function Cooldowns(self)
    if not self.active then return end
    if self.flyout:IsVisible() then
        for _, button in ipairs(self.buttons) do
            if (button.spellID or button.itemID) and button:IsShown() then SetCooldown(button) end
        end
    end
    if self.popup and self.popup:IsVisible() then SetCooldown(self.popup.cast) end
end

-- Cooldown updates (every global cooldown in combat) are read only while the
-- flyout or the suggestion is on screen.
local function WatchCooldowns(self)
    local open = self.flyout:IsVisible() or self.popup and self.popup:IsVisible()
    if open and self.active and not self.paused and not NS.InCombat() then
        self.context:Event("SPELL_UPDATE_COOLDOWN", Cooldowns, IN_COMBAT)
        Cooldowns(self)
    else
        self.context:RemoveEvent("SPELL_UPDATE_COOLDOWN")
    end
end

-- The toggle belongs to a protected family (secure handler templates), so it
-- never anchors to Minimap, which other addons move and resize: a Suite proxy
-- copies the minimap's bottom-right corner, and a separate watcher anchored to
-- Minimap reports moves. The proxy moves only outside combat.
local function CopyMinimap(self)
    if NS.InCombat() then return end
    local right, bottom = Minimap:GetRight(), Minimap:GetBottom()
    local scale, own = Minimap:GetEffectiveScale(), self.proxy:GetEffectiveScale()
    if not (Finite(right) and Finite(bottom) and Finite(scale) and Finite(own) and own > 0) then return end
    self.proxy:ClearAllPoints()
    self.proxy:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", right * scale / own, bottom * scale / own)
end

-- Geometry edits never rescan the spellbook or rebuild the secure rows.
function M:PlaceButton(config)
    if not self.running or NS.InCombat() then return end
    local size, x, y = config.portalSize or 26, config.portalX or 0, config.portalY or 0
    self.toggle:SetSize(size, size)
    self.toggle:ClearAllPoints()
    self.toggle:SetPoint("BOTTOMRIGHT", self.proxy, "BOTTOMRIGHT", x, y)
end

-- Only the unprotected observer follows the map. A hidden map also closes
-- its flyout, without hiding an independent group-join suggestion.
local function ShowButton(self)
    if NS.InCombat() then return end
    local visible = self.config.showMinimap ~= false and self.shown and (#self.shown > 0 or self.config.travelHearths) and self.watcher:IsVisible()
    self.toggle:SetShown(visible == true)
    if not visible and not self.anchor then self.flyout:Hide() end
end

-- Reuse the portal pool. Extra rows are resolved on open, never on a bag event.
local hearths = { 6948, 54452, 64488, 142542, 162973, 165669, 168907, 172179, 184353,
    188952, 190237, 193588, 200630, 206195, 208704, 209035, 212337, 228940, 110560, 140192 }
local found, seen = {}, {}

local function AddHearth(id, prefer)
    if not id or id < 1 or id > 2147483647 or seen[id] then return end
    seen[id] = true
    local owned = PlayerHasToy(id)
    local toy = Public(owned) and owned == true
    if not toy then
        local count = C_Item.GetItemCount(id, false, false, false)
        if not Finite(count) or count < 1 then return end
    end
    local favorite = prefer and toy and C_ToyBox.GetIsFavorite(id)
    if Public(favorite) and favorite then table.insert(found, 1, id) else found[#found + 1] = id end
end

local function TravelRows(self)
    local count = #self.shown
    local top = math.ceil(count / 6) * 36 + (count > 0 and 6 or 0)
    wipe(seen)
    wipe(found)
    if self.config.travelHearths then
        local prefer = self.config.favoriteHearths
        local data = S.Config("dataTexts")
        for value in (data.hearthItems or ""):gmatch("%d+") do AddHearth(tonumber(value), prefer) end
        for i = 1, #hearths do AddHearth(hearths[i], prefer) end
    end
    for i = 1, #found do
        local id, slot = found[i], count + i
        local button = self.buttons[slot] or SpellButton(self, self.flyout)
        self.buttons[slot] = button
        button:SetSize(32, 32)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 6 + (i - 1) % 6 * 36, -top - 6 - math.floor((i - 1) / 6) * 36)
        local owned = PlayerHasToy(id)
        local toy = Public(owned) and owned == true
        button.itemID, button.spellID = id, nil
        button:SetAttribute("spell", nil)
        button:SetAttribute("type", toy and "toy" or "item")
        button:SetAttribute("toy", toy and id or nil)
        button:SetAttribute("item", not toy and "item:" .. id or nil)
        button.icon:SetTexture(C_Item.GetItemIconByID(id))
        button:Show()
    end
    for i = count + #found + 1, #self.buttons do self.buttons[i]:Hide() end
    self.flyout:SetSize(math.min(6, math.max(count, #found, 1)) * 36 + 8, top + math.ceil(#found / 6) * 36 + 8)
    return count + #found > 0
end

local function Prepare(self, anchor)
    if self.dirty then self:Rescan() end
    if self.config.travelHearths and not TravelRows(self) then return false end
    self.flyout:ClearAllPoints()
    if anchor then
        local x, y = anchor:GetCenter()
        local scale = anchor:GetEffectiveScale() / self.flyout:GetEffectiveScale()
        if not Finite(x) or not Finite(y) or not Finite(scale) then return false end
        self.flyout:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x * scale + 18, y * scale)
    else
        self.flyout:SetPoint("TOPRIGHT", self.toggle, "BOTTOMRIGHT", 0, -5)
    end
    self.anchor = anchor
    return #self.shown > 0 or self.config.travelHearths
end

function S.TogglePortalFlyout(anchor)
    if NS.InCombat() or not M.active then return false end
    if not M.running then
        M.onDemand = true
        M:Refresh()
    end
    if not M.running then return false end
    if M.flyout:IsShown() and anchor == M.anchor then
        M.flyout:Hide()
        return true
    end
    if not Prepare(M, anchor) then
        if M.onDemand then M:Disable() end
        return false
    end
    M.flyout:Show()
    return true
end

local function Create(self)
    if self.host then return end
    self.host = S.CreateFrame("Frame", "MSUFSuiteDungeonPortalOwner", UIParent, "SecureHandlerStateTemplate")
    self.host:SetAllPoints(UIParent)
    self.proxy = S.CreateFrame("Frame", nil, UIParent)
    self.proxy:SetSize(1, 1)
    local watcher = S.CreateFrame("Frame", nil, Minimap)
    watcher:SetIgnoreParentScale(true)
    self.watcher = watcher
    watcher:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT")
    watcher:SetPoint("TOPRIGHT", Minimap, "BOTTOMRIGHT")
    self.moved = function() CopyMinimap(self) end
    self.visibility = function() ShowButton(self) end
    -- The bottom-right corner keeps clear of the expansion landing button.
    local toggle = S.CreateFrame("Button", "MSUFSuiteDungeonPortalButton", self.host, "SecureHandlerClickTemplate")
    local icon = S.PrepareIconTexture(S.CreateTexture(toggle, nil, "ARTWORK"), true)
    icon:SetAllPoints()
    icon:SetTexture("Interface\\Icons\\Spell_Arcane_TeleportStormWind")
    local flyout = S.CreateFrame("Frame", nil, self.host, "SecureHandlerBaseTemplate")
    flyout:SetPoint("TOPRIGHT", toggle, "BOTTOMRIGHT", 0, -5)
    flyout:SetClampedToScreen(true)
    local back = S.CreateTexture(flyout, nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(.04, .05, .07, .96)
    flyout:Hide()
    flyout:SetScript("OnShow", function() WatchCooldowns(self) end)
    flyout:SetScript("OnHide", function()
        WatchCooldowns(self)
        self.anchor = nil
        if self.onDemand and not NS.InCombat() then self:Disable() end
    end)
    toggle:SetFrameRef("flyout", flyout)
    toggle:SetScript("PreClick", function()
        if not NS.InCombat() then
            if self.anchor then self.flyout:Hide() end
            if not self.flyout:IsShown() then toggle:SetAttribute("hasRows", Prepare(self) == true) end
        end
    end)
    toggle:SetAttribute("_onclick", [[
        local f = self:GetFrameRef("flyout")
        if f:IsShown() then
            f:Hide()
        elseif self:GetAttribute("hasRows") then
            f:Show()
        end
    ]])
    toggle:SetScript("OnEnter", function()
        if NS.Safety.IsForbidden(GameTooltip) then return end
        GameTooltip:SetOwner(toggle, "ANCHOR_LEFT")
        GameTooltip:SetText(S.Text("Dungeon portals"))
        GameTooltip:Show()
    end)
    toggle:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    toggle:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    self.toggle, self.flyout = toggle, flyout
end

local function ScalePopup(self, opening)
    local scale = self.config.popupScale or 100
    if self.appliedPopupScale == scale then return end
    if not opening then
        local shown = self.popup:IsShown()
        if not Public(shown) or not shown then return end
    end
    self.popup:SetScale(scale / 100)
    self.appliedPopupScale = scale
end

local function PopupFont(self)
    if self.fontRevision == S.FontRevision then return end
    self.fontRevision = S.FontRevision
    S.SetStyledFont(self.popup.label, S.GlobalFontPath(), 13, "OUTLINE", 1, true, 70, 1)
end

local function Popup(self, spell)
    if not self.popup then
        local frame = S.CreateFrame("Frame", nil, self.host, "SecureHandlerBaseTemplate")
        frame:SetSize(300, 74)
        frame:SetPoint("CENTER", UIParent, "CENTER", 0, 170)
        local back = S.CreateTexture(frame, nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(.04, .05, .07, .96)
        frame.cast = SpellButton(self, frame)
        frame.cast:SetSize(42, 42)
        frame.cast:SetPoint("LEFT", 12, 0)
        frame.label = S.CreateFontString(frame, nil, "OVERLAY")
        frame.label:SetPoint("LEFT", frame.cast, "RIGHT", 10, 0)
        frame.label:SetWidth(204)
        local close = S.CreateFrame("Button", nil, frame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 0, 0)
        close:SetScript("OnClick", function() frame:Hide() end)
        frame:Hide()
        frame:SetScript("OnShow", function() WatchCooldowns(self) end)
        frame:SetScript("OnHide", function() WatchCooldowns(self) end)
        self.popup = frame
    end
    self.popup.cast.spellID = spell.id
    self.popup.cast:SetAttribute("spell", spell.id)
    self.popup.cast.icon:SetTexture(spell.icon)
    PopupFont(self)
    self.popup.label:SetText(spell.destination or spell.name)
    ScalePopup(self, true)
    if self.popup:IsShown() then Cooldowns(self) else self.popup:Show() end
end

local function Joined(self, _, resultID)
    if not self.config.joinPopup or NS.InCombat() or not Finite(resultID) then return end
    local inside = IsInInstance()
    if not Public(inside) or inside == true then return end
    if self.dirty then self:Rescan() end
    local result = C_LFGList.GetSearchResultInfo(resultID)
    local activities = Field(result, "activityIDs")
    if type(activities) ~= "table" or #activities ~= 1 or not Finite(activities[1]) then return end
    local activity = C_LFGList.GetActivityInfoTable(activities[1])
    if Field(activity, "categoryID") ~= 2 then return end
    local mapID = Field(activity, "mapID")
    local mapped
    if Finite(mapID) and mapID > 0 then
        for _, spell in ipairs(self.spells or {}) do
            if spell.mapID == mapID and (not mapped or spell.id > mapped.id) then mapped = spell end
        end
    end
    if mapped then
        Popup(self, mapped)
        return
    end
    local destination = Text(Field(activity, "shortName"))
    local matched
    for _, spell in ipairs(self.spells or {}) do
        -- Only exact localized destination matches qualify; no substring or
        -- inferred map-ID matching, and an ambiguous match shows no suggestion.
        if destination and spell.destination == destination then
            if matched then return end
            matched = spell
        end
    end
    if matched then Popup(self, matched) end
end

local function SpellsChanged(self)
    self.dirty = true
    -- The minimap button depends on known portals only when it has no hearthstones.
    if (self.config.showMinimap ~= false and not self.config.travelHearths) or self.flyout:IsShown() then
        self.rescanJob:Request()
    end
end

local function GroupChanged(self, event)
    if not self.popup or not self.popup:IsShown() then return end
    local grouped = IsInGroup()
    if event == "PLAYER_ENTERING_WORLD" or Public(grouped) and grouped == false then self.popup:Hide() end
end

-- A new season (or the first one after login, CHALLENGE_MODE_MAPS_UPDATE)
-- is read again once, on the next frame: it decides which portals the
-- season lists and which flyouts hold portals. Repeated reports of the same
-- season do nothing.
local function SeasonChanged(self)
    if not self.active then return end
    local _, key = Season()
    if key ~= self.seasonKey then
        self.dirty = true
        self.rescanJob:Request()
    end
end

local function Observe(self, on)
    self.watcher:SetScript("OnSizeChanged", on and self.moved or nil)
    self.watcher:SetScript("OnShow", on and self.visibility or nil)
    self.watcher:SetScript("OnHide", on and self.visibility or nil)
end

-- Combat has no portal work subscriptions. The secure state driver owns visibility.
local function Watch(self)
    Observe(self, self.config.showMinimap ~= false)
    self.context:Event("SPELLS_CHANGED", SpellsChanged, IN_COMBAT)
    self.context:Event("CHALLENGE_MODE_MAPS_UPDATE", SeasonChanged, IN_COMBAT)
    if self.config.joinPopup then
        self.context:Event("LFG_LIST_JOINED_GROUP", Joined, IN_COMBAT)
        self.context:Event("GROUP_ROSTER_UPDATE", GroupChanged, IN_COMBAT)
        self.context:Event("PLAYER_ENTERING_WORLD", GroupChanged, IN_COMBAT)
    else
        self.context:RemoveEvent("LFG_LIST_JOINED_GROUP")
        self.context:RemoveEvent("GROUP_ROSTER_UPDATE")
        self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
    end
end

local function Pause(self)
    self.paused = true
    self.rescanJob:Cancel()
    Observe(self, false)
    self.context:RemoveEvent("SPELL_UPDATE_COOLDOWN")
    self.context:RemoveEvent("SPELLS_CHANGED")
    self.context:RemoveEvent("CHALLENGE_MODE_MAPS_UPDATE")
    self.context:RemoveEvent("LFG_LIST_JOINED_GROUP")
    self.context:RemoveEvent("GROUP_ROSTER_UPDATE")
    self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
end

local function Resume(self)
    if self.onDemand then return self:Disable() end
    if not self.paused then return end
    if self.popup then self.popup:Hide() end
    self.flyout:Hide()
    self.paused = nil
    Watch(self)
    CopyMinimap(self)
    -- A visible button waits until the next click, Data Bar read or group join.
    -- Only an empty flyout needs discovery to make a newly learned portal clickable.
    self.dirty = true
    ShowButton(self)
    if self.config.showMinimap and (not self.shown or #self.shown == 0) then self.rescanJob:Request() end
end

-- With both surfaces off, Data Bars can still read the book on demand.
function M:Disable()
    self.onDemand, self.anchor = nil, nil
    if not self.running then return end
    Pause(self)
    self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
    self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    UnregisterStateDriver(self.host, "visibility")
    self.host:Hide()
    self.flyout:Hide()
    if self.popup then self.popup:Hide() end
    self.running, self.shown, self.spells = nil, nil, nil
end

-- STYLE > Shapes: the spell icons and swipes take the HUD's shape; a new button takes it when it is made, and
-- the guard makes a repeat free. The flyout and the popup stay square: the Skin refuses masks on secure frames.
local function Shape(self)
    for _, button in ipairs(self.buttons) do S.QoLShapeIcon("hud", button, button.icon, button.cooldowns) end
    local popup = self.popup
    if popup then S.QoLShapeIcon("hud", popup.cast, popup.cast.icon, popup.cast.cooldowns) end
end

-- Lays out the listed portals (Shown) in the flyout.
local function Layout(self, shown)
    self.shown = shown
    local count = math.min(#shown, 100)
    self.flyout:SetSize(6 * 36 + 8, math.max(1, math.ceil(count / 6)) * 36 + 8)
    self.flyout:SetScale((self.config.flyoutScale or 100) / 100)
    for i = 1, count do
        local spell = shown[i]
        local button = self.buttons[i] or SpellButton(self, self.flyout)
        self.buttons[i] = button
        button:SetSize(32, 32)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", 6 + ((i - 1) % 6) * 36, -6 - math.floor((i - 1) / 6) * 36)
        if button.itemID then
            button.itemID = nil
            button:SetAttribute("item", nil)
            button:SetAttribute("toy", nil)
            button:SetAttribute("type", "spell")
        end
        button.spellID = spell.id
        button:SetAttribute("spell", spell.id)
        button.icon:SetTexture(spell.icon)
        button:Show()
    end
    for i = count + 1, #self.buttons do self.buttons[i]:Hide() end
    if self.config.travelHearths and self.flyout:IsShown() then TravelRows(self) end
    ShowButton(self)
    if self.popup and not self.config.joinPopup then self.popup:Hide() end
    WatchCooldowns(self)
    Shape(self)
end

function M:Rescan()
    if NS.InCombat() or self.paused then return end
    self.rescanJob:Clear()
    local spells, key, season = LearnedPortals()
    self.spells, self.seasonKey, self.dirty = spells, key, nil
    Layout(self, Shown(spells, self.config, season))
end

function M:Refresh()
    if NS.InCombat() then
        S.Queue(ID)
        return
    end
    if self.config.showMinimap == false and not self.config.joinPopup then
        if not self.onDemand or self.running then return self:Disable() end
    else
        self.onDemand = nil
    end
    if not self.running then
        Create(self)
        self.running = true
        self.rescanJob = self.context:Coalesce(0, M.Rescan)
        RegisterStateDriver(self.host, "visibility", "[combat] hide; show")
        self.context:Event("PLAYER_REGEN_DISABLED", Pause, IN_COMBAT)
        self.context:Event("PLAYER_REGEN_ENABLED", Resume, IN_COMBAT)
    end
    self.paused = nil
    if self.onDemand then return self:Rescan() end
    Watch(self)
    if self.popup and self.config.joinPopup then
        PopupFont(self)
        ScalePopup(self, false)
    end
    self:PlaceButton(S.Config("minimap"))
    CopyMinimap(self)
    self:Rescan()
end
M.Enable = M.Refresh

S.Install(ID, M)
