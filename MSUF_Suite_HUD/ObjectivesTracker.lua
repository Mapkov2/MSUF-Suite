local _, P = ...
local NS, S = P.NS, P.Suite
local O = P.Objectives
local M, SOURCES = O.M, O.SOURCES
local MythicPlus = S.MythicPlus
local Raid = S.Raid
local Finite = S.Finite
local EntryCollapseKey, BuildFlat, SameItem = O.EntryCollapseKey, O.BuildFlat, O.SameItem
local Tr = S.Text

-- The objective tracker's frame: rows, clicks and context menus, countdowns,
-- theme and layout (see ObjectivesData.lua for how the files fit together).
-- The default group order (O.GroupOrder) is Blizzard's own module order: the zone
-- widgets after the scenario and the collectibles before the achievements.
local ORDER = { "scenario", "zone", "focused", "localQuests", "campaign", "important", "complete", "quests",
    "otherQuests", "world", "bonus",
    "collectibles", "achievements", "travelersLog", "endeavors", "recipes" }
local GROUP = {
    scenario = { Tr("SCENARIO"), .39, .64, .90 },
    zone = { Tr("ZONE EVENT"), .45, .72, .95 },
    focused = { Tr("FOCUSED"), .98, .84, .42 },
    campaign = { Tr("CAMPAIGN"), .98, .76, .32 },
    important = { Tr("IMPORTANT"), .94, .52, .79 },
    complete = { Tr("READY TO TURN IN"), .39, .86, .54 },
    quests = { Tr("QUESTS"), .91, .92, .95 },
    localQuests = { Tr("CURRENT ZONE"), .91, .92, .95 },
    otherQuests = { Tr("OTHER ZONES"), .91, .92, .95 },
    world = { Tr("WORLD QUESTS"), .73, .58, .94 },
    bonus = { Tr("BONUS OBJECTIVES"), .47, .82, .80 },
    collectibles = { Tr("COLLECTIBLES"), .93, .66, .40 },
    achievements = { Tr("ACHIEVEMENTS"), .83, .62, .38 },
    travelersLog = { Tr("TRAVELER'S LOG"), .60, .82, .70 },
    endeavors = { Tr("ENDEAVORS"), .86, .60, .72 },
    recipes = { PROFESSIONS_TRACKER_HEADER_PROFESSION, .91, .92, .95 },
}
-- Header titles, translated once at load: renders only set them.
local TITLE = { objectives = Tr("OBJECTIVES"), mythic = Tr("MYTHIC+"), raid = Tr("RAID") }
local GROUP_COLOR_KEYS = {
    scenario = "scenarioColor", focused = "focusedColor", campaign = "campaignColor",
    important = "importantColor", complete = "completeGroupColor", quests = "questsColor",
    world = "worldColor", bonus = "bonusColor", achievements = "achievementsColor",
    zone = "scenarioColor", collectibles = "achievementsColor",
    travelersLog = "questsColor", endeavors = "questsColor",
    localQuests = "questsColor", otherQuests = "questsColor",
}
-- Tracked recipes (professions) exist on Retail only and have their own color.
if not NS.Client.isForever then GROUP_COLOR_KEYS.recipes = "recipesColor" end
local SECTION_KEYS = {}
for _, group in ipairs(ORDER) do SECTION_KEYS[group] = "section:" .. group end
local TEXT_RGB, MUTED_RGB, COMPLETE_RGB = { .95, .96, .98 }, { .78, .81, .85 }, { .49, .75, .53 }
local LATE_RGB = { .92, .36, .36 }

------------------------------------------------------------------ frames
-- Row and header buttons: O.ClickButton (ObjectivesActions.lua).
local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", "MSUFSuiteObjectiveTracker", UIParent)
    host:AddRoleset("objectives")
    host:SetFrameStrata("LOW")
    host:SetClampedToScreen(true)
    host:EnableMouse(true)
    local background = S.CreateTexture(host, nil, "BACKGROUND")
    background:SetAllPoints(host)
    local title = S.CreateFontString(host, nil, "OVERLAY")
    title:SetPoint("TOPLEFT", 11, -7)
    title:SetJustifyH("LEFT")
    local headerClick = O.ClickButton(host, O.OnHeaderClick)
    headerClick.kind = "header"
    headerClick:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    headerClick:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    headerClick:SetHeight(34)
    headerClick:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local count = S.CreateFontString(host, nil, "OVERLAY")
    count:SetPoint("TOPRIGHT", -11, -10)
    local divider = S.CreateTexture(host, nil, "ARTWORK")
    divider:SetPoint("TOPLEFT", 11, -33)
    divider:SetPoint("TOPRIGHT", -11, -33)
    divider:SetHeight(1)
    local scroll = S.CreateFrame("ScrollFrame", nil, host)
    scroll:SetPoint("TOPLEFT", 7, -40)
    scroll:SetPoint("BOTTOMRIGHT", -7, 5)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(frame, delta)
        local max = math.max(0, frame:GetVerticalScrollRange())
        frame:SetVerticalScroll(math.max(0, math.min(max, frame:GetVerticalScroll() - delta * 38)))
    end)
    local content = S.CreateFrame("Frame", nil, scroll)
    content:SetWidth(300)
    content:SetHeight(1)
    scroll:SetScrollChild(content)
    self.host, self.background, self.title, self.count, self.divider = host, background, title, count, divider
    self.headerClick = headerClick
    self.scroll, self.content = scroll, content
end

------------------------------------------------------------------ actions
-- ObjectivesActions.lua: Blizzard's quest, achievement and group finder
-- actions and the context menus.
local OpenQuestWindow, OpenAchievement, OpenJournal = O.OpenQuestWindow, O.OpenAchievement, O.OpenJournal
local WatchTogglePressed, Untrack, ShowContextMenu = O.WatchTogglePressed, O.Untrack, O.ShowContextMenu

------------------------------------------------------------------ rows
local Render

-- Collapse state is module-owned runtime state (S.ModuleState), never a setting.
local function ToggleGroup(self, group)
    if group == "questFocus" then
        if NS.InCombat() or S.editMode then return end
        self.questView = nil
        self.questFocus.compact = not self.questFocus.compact or nil
        self.scroll:SetVerticalScroll(0)
    else
        self.collapsedGroups[group] = not self.collapsedGroups[group] or nil
    end
    Render(self)
end

local ToggleEntry
local function OnRowClick(button, mouseButton)
    if button.secureWindow then
        button.secureWindow = nil
        return
    elseif button.chatLinkClick then
        button.chatLinkClick = nil
        O.InsertQuestChatLink(button.questID)
        return
    end
    if mouseButton == "RightButton" then
        if O.QuestGroupMenu(M, button) then return end
        ShowContextMenu(button)
        return
    end
    if button.kind == "section" then
        ToggleGroup(M, button.collapseKey or button.group)
        return
    end
    if O.IsQuestCollapseClick(button, mouseButton) then
        ToggleEntry(M, button)
        return
    end
    if Finite(button.recipeID) then
        O.OnRecipeClick(button)
        return
    end
    if Finite(button.contentID) then
        O.OnContentClick(button)
        return
    end
    if WatchTogglePressed() and (Finite(button.questID) or Finite(button.achievementID)) then
        Untrack(button)
        return
    end
    if Finite(button.questID) and O.CanCompleteQuest(button.questID) then
        -- The client functions only: QuestObjectiveTracker:RemoveAutoQuestPopUp
        -- would also mark Blizzard's tracker dirty inside this addon's call.
        RemoveAutoQuestPopUp(button.questID)
        ShowQuestComplete(button.questID)
        return
    end
    if mouseButton == "LeftButton" and button.focusPinned then
        O.NavigatePinnedQuest(button.questID)
        return
    end
    local opens = Finite(button.questID) or Finite(button.achievementID) or button.group == "scenario"
    -- Blizzard's panel manager refuses the Suite's call in combat (KS-2).
    if opens and not O.WindowAllowed() then return end
    if Finite(button.questID) then
        -- No Blizzard button took the click (O.RowPreClick): the world map.
        OpenQuestWindow()
    elseif Finite(button.achievementID) then
        OpenAchievement(button.achievementID)
    elseif button.group == "scenario" then
        OpenJournal()
    end
end

-- GameTooltip and its SetHyperlink, SetAchievementByID and
-- SetQuestLogSpecialItem accessors exist on every supported client.
local function OnRowEnter(button)
    if not button.menuTitle then return end
    GameTooltip:SetOwner(button, "ANCHOR_LEFT")
    if Finite(button.questID) then
        GameTooltip:SetHyperlink("quest:" .. button.questID)
        if M.config.questDetails then O.QuestTooltip(button) end
    elseif Finite(button.achievementID) then
        GameTooltip:SetAchievementByID(button.achievementID)
    else
        GameTooltip:SetText(button.menuTitle)
    end
    if button.altCollapse and M.config.altClickQuestCollapse then
        GameTooltip:AddLine(Tr("Alt-click: Expand or collapse"), .8, .8, .8, true)
    end
    GameTooltip:Show()
end

local function OnOwnedLeave(button)
    if M.rewardRow == button then M.rewardRow = nil end
    NS.Safety.HideOwnedTooltip(button)
end
local function OnFindGroupEnter(button)
    local row = button.ownerRow
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    local search = row.questGroupSearch or row.group == "scenario"
    GameTooltip:SetText(search and TOOLTIP_TRACKER_FIND_GROUP_BUTTON or Tr("Open group finder"))
    GameTooltip:Show()
end
ToggleEntry = function(self, owner)
    local key = owner.collapseKey
    local closing = not self.collapsedEntries[key]
    local animate = self.config.animateQuestCollapse ~= false and Finite(owner.questID)
        and not NS.InCombat() and self.host:IsVisible() and not self.host:IsProtected()
        and (not NS.HostBridge or not NS.HostBridge.MenuReducedMotion())
    local body = self.questMotion
    if animate and body and body.owner == owner then
        self.collapsedEntries[key] = closing or nil
        O.AimQuestMotion(body, closing)
        return
    end
    if O.StopQuestMotion(self) then Render(self) end
    self.collapsedEntries[key] = closing or nil
    if not animate then
        Render(self)
    elseif not closing then
        Render(self)
        O.StartQuestMotion(self, owner, false)
    elseif not O.StartQuestMotion(self, owner, true) then
        Render(self)
    end
end

local function OnCollapseClick(button, mouseButton)
    local owner = button.ownerRow
    if mouseButton == "RightButton" then
        ShowContextMenu(owner)
        return
    end
    if owner.kind == "section" then
        ToggleGroup(M, owner.collapseKey or owner.group)
    elseif owner.collapseKey then
        ToggleEntry(M, owner)
    end
end

local function NewRow(self, key, kind)
    local pool = self.freeRows
    local match
    for i = #pool, 1, -1 do
        if pool[i].kind == kind then
            match = i
            break
        end
    end
    local row = match and table.remove(pool, match) or table.remove(pool)
    if row then
        self.rows[key] = row
        return row
    end
    row = O.ClickButton(self.content, OnRowClick)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row:SetScript("OnEnter", OnRowEnter)
    row:SetScript("OnLeave", OnOwnedLeave)
    row:SetScript("OnHide", OnOwnedLeave)
    local stripe = S.CreateTexture(row, nil, "ARTWORK")
    local text = S.CreateFontString(row, nil, "OVERLAY")
    text:SetPoint("LEFT", 12, 0)
    text:SetPoint("RIGHT", -4, 0)
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    local progress = S.CreateFrame("StatusBar", nil, row)
    progress:SetPoint("BOTTOMLEFT", 12, 1)
    progress:SetPoint("BOTTOMRIGHT", -5, 1)
    progress:SetHeight(2)
    progress:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    progress:SetMinMaxValues(0, 100)
    progress:Hide()
    row.stripe, row.text, row.progress = stripe, text, progress
    local collapse = S.CreateFrame("Button", nil, row)
    collapse:SetSize(18, 18)
    collapse:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    collapse:SetScript("OnClick", OnCollapseClick)
    local glyph = S.CreateFontString(collapse, nil, "OVERLAY")
    glyph:SetPoint("CENTER", collapse, "CENTER", 0, 0)
    collapse.glyph, collapse.ownerRow = glyph, row
    collapse:Hide()
    row.collapse = collapse
    self.rows[key] = row
    return row
end

-- Blizzard's click handler runs the group search (ObjectivesActions.lua).
local function EnsureFindGroupButton(row)
    if row.findGroupButton then return row.findGroupButton end
    local button = S.CreateFrame("Button", nil, row, "InsecureActionButtonTemplate")
    button:SetSize(22, 22)
    button:RegisterForClicks("LeftButtonUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PreClick", O.FindGroupPreClick)
    button:SetScript("OnEnter", OnFindGroupEnter)
    button:SetScript("OnLeave", OnOwnedLeave)
    button:SetScript("OnHide", OnOwnedLeave)
    local icon = S.CreateTexture(button, nil, "ARTWORK")
    icon:SetAtlas("socialqueuing-icon-eye")
    icon:SetSize(15, 15)
    icon:SetPoint("CENTER")
    button.icon, button.ownerRow = icon, row
    row.findGroupButton = button
    return button
end
local function EnsureTimer(row)
    if row.timer then return row.timer end
    local timer = S.CreateFontString(row, nil, "OVERLAY")
    timer:SetWidth(58)
    timer:SetJustifyH("RIGHT")
    row.timer = timer
    return timer
end

------------------------------------------------------------------ countdowns
-- One one-second tick (self.countdownJob, Objectives.lua) runs while a
-- visible countdown remains.
local function UpdateTimers(self)
    if not self.active or self.pausedForRaidCombat or not self.timedRows then return end
    local now, ticking = GetTime(), false
    for row in pairs(self.timedRows) do
        if row.timer and Finite(row.timerEnd) then
            local left = row.timerEnd - now
            if left > 0 then
                local value = S.ClockText(left, true)
                if row.timerText ~= value then
                    row.timer:SetText(value)
                    row.timerText = value
                end
                row.timer:Show()
                ticking = true
            else
                row.timer:Hide()
                row.timerEnd = nil
                self.timedRows[row] = nil
            end
        end
    end
    if ticking then self.countdownJob:Request() end
end
O.UpdateTimers = UpdateTimers

------------------------------------------------------------------ theme and layout
local function RGB(hex)
    return { S.RGB(hex) }
end

-- STYLE > Shapes (Core/Shape.lua): the panel geometry of the "hud" target's family; nil while square.
local function PanelShape()
    local Shape = NS.Shape
    local family = Shape.Family("hud")
    return family ~= "square" and NS.Skin.GetWindowShape(family, Shape.Size("hud"), Shape.Lean("hud")) or nil
end

local function Theme(self)
    local c = self.config
    local skin = self.context and self.context:Skin()
    self.font = S.ResolveFont(c.font) or S.GlobalFontPath()
    local custom = c.colorStyle == 2
    self.textRGB = custom and RGB(c.textColor) or skin and { skin:GetColor("text") } or TEXT_RGB
    self.mutedRGB = custom and RGB(c.mutedColor) or skin and { skin:GetColor("muted") } or MUTED_RGB
    self.completeRGB = custom and RGB(c.completeColor) or COMPLETE_RGB
    -- Only the Mythic+ view reads it, and only Retail has that view.
    self.lateRGB = custom and c.lateColor and RGB(c.lateColor) or LATE_RGB
    -- Rows restyle their text when this changes (PaintRow, PaintRowWidgets).
    self.textRevision = (self.textRevision or 0) + 1
    self.styleGroups = NS.HeadingStyled(c, true)
    self.groupRGB = self.groupRGB or {}
    if custom or c.groupUnderlines == true then self.dividerRGB = RGB(c.dividerColor) end
    self.rowPadding = c.compactQuestRows and 5 or 10
    self.rowSizes = { section = c.sectionSize or 14, entry = c.entrySize or 15, line = c.objectiveSize or 13 }
    self.rowFontArgs = { NS.HUDTextArgs(c) }
    for group, key in pairs(GROUP_COLOR_KEYS) do
        local spec = GROUP[group]
        self.groupRGB[group] = custom and RGB(c[key]) or { spec[2], spec[3], spec[4] }
    end
    local dark = (skin and skin:GetLook() or "midnightDark") == "midnightDark"
    local opacity = (c.backgroundOpacity or 0) / 100
    local r, g, b
    if custom then
        r, g, b = S.RGB(c.backgroundColor)
    elseif skin then
        r, g, b = skin:GetColor("surface")
    else
        r, g, b = dark and .035 or .025, dark and .039 or .055, dark and .047 or .085
    end
    -- A shaped panel (STYLE > Shapes, HUD) goes without the square glow trim.
    local shape = PanelShape()
    self.panelShape = shape
    NS.PaintHUDBackground(self.background, NS.HUDBackgroundPath(c.backgroundTexture), r, g, b, opacity, shape)
    S.SetStyledFont(self.title, self.font, c.titleSize or 18, NS.HUDTextArgs(c))
    NS.PaintGlowBorder(self, self.host, self.host, opacity > 0 and not shape)
    O.ApplyHeading(self, c)
    self.title:SetText(TITLE.objectives)
    if custom then
        self.title:SetTextColor(S.RGB(c.titleColor))
    elseif skin then
        self.title:SetTextColor(skin:GetColor("title"))
    else
        self.title:SetTextColor(.96, .97, .98)
    end
    -- The entry count has never had a shadow.
    local outline, rendering = NS.HUDTextArgs(c)
    S.SetStyledFont(self.count, self.font, math.max(9, (c.sectionSize or 14)), outline, rendering, false)
    if custom then
        self.count:SetTextColor(unpack(self.mutedRGB))
        local r, g, b = unpack(self.dividerRGB)
        self.divider:SetColorTexture(r, g, b, .35)
    elseif skin then
        self.count:SetTextColor(skin:GetColor("muted"))
        local r, g, b = skin:GetColor("borderSoft")
        self.divider:SetColorTexture(r, g, b, .35)
    else
        self.count:SetTextColor(.72, .75, .80)
        self.divider:SetColorTexture(.69, .72, .78, .35)
    end
end

function O.AnchorTracker(self, dock)
    local c = self.config
    self.host:ClearAllPoints()
    if dock then self.host:SetPoint("TOPRIGHT", dock, "BOTTOMRIGHT", 0, -c.minimapDockGap)
    else
        self.host:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", c.x, c.y)
    end
end

-- Placement follows the settings only when they changed since the last layout.
local function PlaceHost(self, c, force)
    local changed = force or self.lastWidth ~= c.width or self.lastHeight ~= c.height
        or self.lastScale ~= c.scale or self.lastX ~= c.x or self.lastY ~= c.y
        or self.lastEditMode ~= S.editMode
    if not changed then return false end
    self.lastWidth, self.lastHeight, self.lastScale = c.width, c.height, c.scale
    self.lastX, self.lastY, self.lastEditMode = c.x, c.y, S.editMode
    self.headerClick:SetHeight(math.max(1, self.headerHeight - (self.barHeight or 0) - 5))
    self.host:SetScale(c.scale / 100)
    self.host:SetWidth(c.width)
    O.AnchorTracker(self, c.dockBelowMinimap and S.MinimapDock.Anchor(true))
    self.content:SetWidth(c.width - 14)
    return true
end

local function RenderMythicPlus(self, c)
    local themeChanged = self.retheme or not self.font
    if themeChanged then
        Theme(self)
        MythicPlus.Theme(self)
        self.retheme = false
    end
    PlaceHost(self, c, themeChanged)
    if not themeChanged then O.ApplyHeading(self, c) end
    self.title:SetText(TITLE.mythic)
    self.count:SetText(self.mplus.level and ("+" .. self.mplus.level) or "")
    self.content:SetHeight(self.mplus.height)
    self.host:SetHeight(math.min(c.height, self.headerHeight + self.mplus.height + 5))
    self.host:Show()
end

local function RenderRaid(self, c)
    local themeChanged = self.retheme or not self.font
    if themeChanged then
        Theme(self)
        Raid.Theme(self)
        self.retheme = false
    end
    if not themeChanged then O.ApplyHeading(self, c) end
    PlaceHost(self, c, themeChanged)
    self.title:SetText(TITLE.raid)
    self.count:SetText(self.raid.difficultyName or "")
    self.content:SetHeight(self.raid.height)
    self.host:SetHeight(math.min(c.height, self.headerHeight + self.raid.height + 5))
    -- Keep recording the pull while Blizzard owns the visible tracker.
    self.host:SetShown(not self.nativeRevealed and (self.nativeSuppressed or not NS.IsCombatLocked()))
end

-- Groups the collected entries in display order and forgets collapse state
-- of entries that are gone.
local function GroupEntries(self)
    local grouped = self.grouped
    if not grouped then
        grouped = {}
        self.grouped = grouped
    end
    for i = 1, #ORDER do
        local list = grouped[ORDER[i]]
        if not list then
            list = {}
            grouped[ORDER[i]] = list
        end
        for j = #list, 1, -1 do list[j] = nil end
    end
    local liveEntries = self.liveEntries
    for key in pairs(liveEntries) do
        if liveEntries[key] then liveEntries[key] = false else liveEntries[key] = nil end
    end
    for s = 1, #SOURCES do
        local key = SOURCES[s]
        local source = self.sources[key]
        if source and source.pending then for id in pairs(source.pending) do liveEntries[id] = true end end
        local pinOrder = key == "quests" and self.questFocus and #self.questFocus > 0 and self.questPinOrder
        for i = 1, source and source.count or 0 do
            local entry = source[i]
            local list = grouped[entry.group]
            if list then
                local pinned = pinOrder and pinOrder[entry.id]
                local zoneEntry = entry.zoneOnly and self.questView == "zone" and self.config.quickViews
                if not entry.questHeader and not pinned and (key ~= "quests" or entry.tracked or zoneEntry) then
                    list[#list + 1] = entry
                end
                liveEntries[EntryCollapseKey(entry, entry.group)] = true
            end
        end
    end
    O.PruneFolds(self)
    O.SortFavorites(self, grouped.achievements)
    return grouped
end

-- The widgets right of a row's text, right to left: group finder, quest item,
-- timer and collapse button. Returns the inset the text keeps free.
local function PaintRowWidgets(self, row, item, color, size)
    local rightInset = 4
    if item.findGroup and item.kind == "entry" then
        local button = EnsureFindGroupButton(row)
        O.AnchorRowWidget(button, row, rightInset)
        button:Show()
        rightInset = rightInset + 25
    elseif row.findGroupButton then
        row.findGroupButton:Hide()
    end
    if item.itemIcon and item.kind == "entry" then
        local button = O.EnsureItemButton(row, OnOwnedLeave)
        if button.itemLink ~= item.itemLink or button.itemQuest ~= item.questID then
            button:RegisterForClicks()
            button.itemLink, button.itemQuest, button.untrackID = item.itemLink, item.questID, nil
        end
        button.icon:SetTexture(item.itemIcon)
        O.RowItem(self, button, item.questID)
        O.AnchorRowWidget(button, row, rightInset)
        button:Show()
        rightInset = rightInset + 27
    elseif row.itemButton then
        row.itemButton:Hide()
    end
    if Finite(item.timerEnd) and item.timerEnd > GetTime() and item.kind == "entry" then
        local timer = EnsureTimer(row)
        O.StyleRowText(self, timer, math.max(10, size - 1))
        O.AnchorRowWidget(timer, row, rightInset)
        timer:SetTextColor(unpack(self.mutedRGB))
        row.timerEnd = item.timerEnd
        self.timedRows[row] = true
        rightInset = rightInset + 62
    else
        row.timerEnd = nil
        if row.timer then row.timer:Hide() end
    end
    if item.kind == "section" or (item.kind == "entry" and item.hasLines) then
        O.AnchorRowWidget(row.collapse, row, rightInset)
        O.StyleRowText(self, row.collapse.glyph, math.max(10, size))
        row.collapse.glyph:SetText(item.collapsed and "+" or "-")
        row.collapse.glyph:SetTextColor(color[1], color[2], color[3])
        row.collapse:Show()
        rightInset = rightInset + 20
    else
        row.collapse:Hide()
    end
    if item.recipeSearch or row.recipeSearch then rightInset = O.PaintRecipeSearch(row, item, rightInset) end
    return O.PaintPin(self, row, item, rightInset)
end

-- Text color by row kind, click targets and the progress bar.
local function PaintRowState(self, row, item, color)
    if item.kind == "section" then
        row.text:SetTextColor(color[1], color[2], color[3])
    elseif item.kind == "line" then
        row.text:SetTextColor(unpack(item.done and self.completeRGB or self.mutedRGB))
    elseif item.group == "focused" and self.config.focusedTitleColor then
        row.text:SetTextColor(color[1], color[2], color[3])
    else
        row.text:SetTextColor(unpack(self.textRGB))
    end
    row.questID, row.focusPinned = item.questID, item.focusPinned
    row.achievementID, row.scenarioID = item.achievementID, item.scenarioID
    row.recipeID, row.isRecraft = item.recipeID, item.isRecraft
    row.contentID, row.contentType = item.contentID, item.contentType
    row.menuTitle, row.tracked = item.menuTitle, item.tracked
    row.findGroup, row.questGroupSearch = item.findGroup, item.questGroupSearch
    row:EnableMouse(item.kind == "section" or item.questID ~= nil or item.achievementID ~= nil or item.recipeID ~= nil
        or item.contentID ~= nil or (item.group == "scenario" and item.kind ~= "section"))
    if item.percent then
        row.progress:SetStatusBarColor(color[1], color[2], color[3], .95)
        row.progress:SetValue(item.percent)
        row.progress:Show()
    else
        row.progress:Hide()
    end
end

local function PaintRow(self, row, item, c, width, y)
    local color = self.groupRGB[item.group]
    O.AnchorRow(self, row, width, y)
    local underline = c.groupUnderlines == true
    if row.underline ~= underline then
        row.underline = underline
        row.stripe:ClearAllPoints()
        row.stripe:SetPoint(underline and "BOTTOMLEFT" or "TOPLEFT", 2, underline and 1 or -3)
        row.stripe:SetPoint(underline and "BOTTOMRIGHT" or "BOTTOMLEFT", underline and -4 or 2, underline and 1 or 3)
        row.stripe:SetSize(2, underline and 1 or 4)
    end
    row.stripe:SetShown((not underline or item.kind == "section") and not (item.kind == "section" and (c.groupHeaderLine or 1) > 1))
    if underline then
        local r, g, b = unpack(self.dividerRGB)
        row.stripe:SetColorTexture(r, g, b, .55)
    else
        row.stripe:SetColorTexture(color[1], color[2], color[3], item.kind == "line" and .35 or .95)
    end
    local size = self.rowSizes[item.kind]
    O.StyleRowText(self, row.text, size)
    if row.cachedText ~= item.text then
        row.text:SetText(item.text)
        row.cachedText = item.text
    end
    row.kind, row.group, row.collapseKey = item.kind, item.group, item.collapseKey
    O.BindQuestGroupDrag(self, row)
    row.altCollapse = item.kind == "entry" and item.hasLines and Finite(item.questID) or nil
    local rightInset = O.PaintQuestVoice(row, item, PaintRowWidgets(self, row, item, color, size), color)
    if item.dungeonBadge or row.questBadge then rightInset = O.PaintQuestBadge(self, row, item, rightInset) end
    local leftInset = O.PaintQuestIcon(self, row, item, c, color)
    if item.progressText or row.questProgress then rightInset = O.PaintQuestProgress(self, row, item, rightInset, size) end
    if c.questProgressColumn and item.kind == "line" and item.questID then
        leftInset = c.questIconStyle == 1 and 18 or 31
    end
    local height = O.MeasureRowText(self, row, item, width, leftInset, rightInset)
    height = math.max(height, O.PaintScenarioHeader(row, item, width, height))
    -- Native size/OnShow hooks may invalidate the previous layout height.
    if row.layoutHeight ~= height or item.scenarioHeaderSetID then
        row.layoutHeight = height
        row:SetHeight(height)
    end
    PaintRowState(self, row, item, color)
    row:Show()
    return height
end

local function ReleaseUnusedRows(self, used)
    for key, row in pairs(self.rows) do
        if not used[key] then
            row:Hide()
            row.timerEnd = nil
            if row.itemButton then row.itemButton:Hide() end
            if row.findGroupButton then row.findGroupButton:Hide() end
            if row.recipeSearch then row.recipeSearch:Hide() end
            if row.timer then row.timer:Hide() end
            row.collapse:Hide()
            O.ReleaseQuestVoice(row)
            self.rows[key] = nil
            self.freeRows[#self.freeRows + 1] = row
        end
    end
end

local function Scratch(self, key)
    local scratch = self[key]
    if not scratch then
        scratch = {}
        self[key] = scratch
    end
    for field in pairs(scratch) do scratch[field] = nil end
    return scratch
end

-- Whether the rows differ from the previous layout; an unchanged tracker
-- stops there.
local function LayoutChanged(self, c, flat, flatCount, previous, themeChanged, motion)
    local geometryChanged = self.lastWidth ~= c.width or self.lastHeight ~= c.height
        or self.lastScale ~= c.scale or self.lastX ~= c.x or self.lastY ~= c.y
        or self.lastEditMode ~= S.editMode
    if self.layoutDirty or themeChanged or geometryChanged or not previous or #previous ~= flatCount then
        return true
    end
    for i = 1, flatCount do
        if not SameItem(flat[i], previous[i]) then
            -- A running countdown's recomputed deadline can shift without
            -- changing the row layout. Paint it after the transition.
            if not motion or not SameItem(flat[i], previous[i], true) then return true end
            motion.refreshAfter = true
        end
    end
    return false
end

-- Paints the rows that moved or changed; a row in its place keeps its paint.
-- Keep the full scroll child. End the initial viewport at a row boundary
-- and keep an expanded group heading with its first quest when possible.
local function PaintRows(self, c, flat, flatCount, previous, themeChanged)
    local used = Scratch(self, "usedRows")
    for i = 1, flatCount do used[flat[i].key] = true end
    local previousByKey = Scratch(self, "previousByKey")
    if previous then
        for i = 1, #previous do previousByKey[previous[i].key] = previous[i] end
    end
    self.timedRows = Scratch(self, "timedRows")
    ReleaseUnusedRows(self, used)
    local y, width = 0, c.width - 14
    local room = c.illustratedGroupHeadings and not S.editMode and c.height - self.headerHeight - 5
    local visible
    for i = 1, flatCount do
        local item = flat[i]
        local row = self.rows[item.key]
        if row and row.layoutHeight and not themeChanged and row.layoutY == y and row.layoutWidth == width
            and SameItem(item, previousByKey[item.key]) then
            if row.timerEnd then self.timedRows[row] = true end
            y = y + row.layoutHeight
        else
            row = row or NewRow(self, item.key, item.kind)
            y = y + PaintRow(self, row, item, c, width, y)
        end
        if room and y > room then
            local edge, prior = row.layoutY, flat[i - 1]
            if prior and prior.kind == "section" and item.kind == "entry" then
                edge = self.rows[prior.key].layoutY
            end
            -- A tall scenario widget or wrapped paragraph may itself fill the viewport.
            if edge > 0 and room - edge <= 64 then visible = edge end
            room = nil
        end
    end
    return y, visible or y
end

local function UpdateVisibility(self, c, totalEntries)
    local keepBar = (self.barHeight or 0) > 0 and (self.questView ~= nil or self.inCity or self.journeyStep or O.RouteActive(self)
        or totalEntries == 0 and c.quickViews and self.sources.quests and O.HasZoneCandidates(self.sources.quests))
    self.host:SetShown(totalEntries > 0 or S.editMode or keepBar and true or false)
end

Render = function(self, finishMotion)
    if not self.active then return end
    local c = self.config
    if self.raidActive and self.raid then
        RenderRaid(self, c)
        return
    end
    if self.raid then self.raid.frame:Hide() end
    if self.mplusActive and self.mplus then
        RenderMythicPlus(self, c)
        return
    end
    if self.mplus then self.mplus.frame:Hide() end
    if self.contextHidden and not S.editMode then
        self.host:Hide()
        self.previousFlat, self.timedRows = nil, nil
        return
    end
    local body = self.questMotion
    -- Keep the closing entry projected open while checking for real data changes.
    local motion = not finishMotion and body and body.owner and body
    local closingKey = motion and body.targetHeight == 0 and body.owner.collapseKey
    local grouped = GroupEntries(self)
    local order = O.GroupOrder(self, c, ORDER)
    local flat, flatCount, totalEntries = BuildFlat(self, c, grouped, closingKey, order, GROUP, SECTION_KEYS)
    if self.font and not self.retheme then
        local height = O.UpdateViewBar(self)
        if height ~= self.barHeight then self.layoutDirty, self.barChanged = true, true end
    end
    local previous = self.previousFlat
    local themeChanged = self.retheme or not self.font
    local questSource = c.showQuestLogCount and self.sources.quests
    local logUsage = questSource and questSource.logUsage
    -- A collapsed heading can stay the same while its group gains or loses entries.
    local countChanged = c.showQuestLogCount or self.countTotal ~= totalEntries
    self.countTotal = totalEntries
    if not LayoutChanged(self, c, flat, flatCount, previous, themeChanged, motion) then
        self.flatWork = flat
        if countChanged then self.count:SetText(logUsage or tostring(totalEntries)) end
        -- An unwatched quest can make Zone available without changing any All rows.
        if totalEntries == 0 and c.quickViews then UpdateVisibility(self, c, totalEntries) end
        return
    end
    if body and body.owner then
        O.StopQuestMotion(self, true)
        if closingKey and self.collapsedEntries[closingKey] then
            flat, flatCount, totalEntries = BuildFlat(self, c, grouped, nil, order, GROUP, SECTION_KEYS)
        end
    end
    self.previousFlat, self.flatWork = flat, previous or {}
    self.layoutDirty = nil
    self.retheme = false
    if themeChanged then Theme(self) elseif self.barChanged then O.ApplyHeading(self, c) end
    self.barChanged = nil
    self.title:SetText(c.groupQuestsByHeader and S.BlizzardText("QUESTS_LABEL", "Quests") or TITLE.objectives)
    PlaceHost(self, c, themeChanged)
    local y, visible = PaintRows(self, c, flat, flatCount, previous, themeChanged)
    self.content:SetHeight(math.max(1, y))
    self.host:SetHeight(math.min(c.height, math.max(S.editMode and 160 or self.headerHeight + 5,
        visible + self.headerHeight + 5)))
    O.ClampQuestScroll(self, y, self.host:GetHeight())
    self.count:SetText(logUsage or tostring(totalEntries))
    UpdateVisibility(self, c, totalEntries)
    UpdateTimers(self)
end

O.Create, O.Render = Create, Render
