local _, P = ...
local NS, S, O = P.NS, P.Suite, P.Objectives
local ITEM_SOURCES = { "quests", "world", "bonus" }
local SYMBOLS = { focused = "*", campaign = "C", important = "!", complete = "?", world = "W", bonus = "+", quests = "!" }

local function ScenarioHeaderShown(header)
    if header.desiredSetID then header:RegisterForWidgetSet(header.desiredSetID) end
end

local function ScenarioHeaderHidden(header)
    header.layoutRetry = nil
    header:RegisterForWidgetSet(nil)
end

local function ScenarioHeaderSizeChanged(header)
    if header.desiredSetID and header:IsVisible() then
        header:GetParent().layoutHeight = nil
        O.RequestScenarioLayout()
    end
end

-- Keep Blizzard's Delve header: its tier, lives, rewards and spell tooltips
-- carry data that the scenario criteria do not expose (e.g. Nemesis groups).
-- The native container owns widget updates; Suite only reacts to size changes.
function O.PaintScenarioHeader(row, item, width, rowHeight)
    local setID = item.scenarioHeaderSetID
    local header = row.scenarioHeader
    if not setID then
        if header then
            header.desiredSetID = nil
            header:RegisterForWidgetSet(nil)
            header:Hide()
        end
        row.text:Show()
        return 0
    end
    if not header then
        header = S.CreateFrame("Frame", nil, row, "UIWidgetContainerTemplate")
        -- Match the native StageBlock: stage-set widgets share the same corner.
        header.verticalAnchorPoint, header.verticalRelativePoint = "TOPLEFT", "TOPLEFT"
        header:SetPoint("TOPLEFT", row, "TOPLEFT", 12, -3)
        header:HookScript("OnShow", ScenarioHeaderShown)
        header:HookScript("OnHide", ScenarioHeaderHidden)
        header:HookScript("OnSizeChanged", ScenarioHeaderSizeChanged)
        row.scenarioHeader = header
    end
    if header.desiredSetID ~= setID then header.layoutRetry = nil end
    header.desiredSetID = setID
    if rowHeight then
        -- Native ResizeLayout needs a sized, shown row before reading its rect.
        row:SetHeight(rowHeight)
        row:Show()
    end
    header:RegisterForWidgetSet(setID)
    header:Show()
    local headerWidth, headerHeight = header:GetWidth(), header:GetHeight()
    local hasWidgets = header:HasAnyWidgetsShowing()
    -- ResizeLayout returns 1x1 while GetScaledRect is unresolved. Keep its
    -- children transparent until one deferred native layout has valid extents.
    if headerWidth <= 1 or headerHeight <= 1 or not hasWidgets then
        header:SetAlpha(0)
        if hasWidgets and not header.layoutRetry then
            header.layoutRetry = true
            header:MarkDirty()
        end
        row.text:Show()
        return 0
    end
    header.layoutRetry = nil
    header:SetAlpha(1)
    local scale = math.min(1, math.max(1, width - 42) / headerWidth)
    header:SetScale(scale)
    row.text:Hide()
    row.collapse.msufRowInset = nil
    row.collapse:ClearAllPoints()
    row.collapse:SetPoint("TOPRIGHT", row, "TOPRIGHT", -4, -3)
    return headerHeight * scale + 6
end

-- One clipped body drives the objective lines and the rows below them. Their
-- anchors follow the body's height in the client; the tick never walks rows.
local function AnchorQuestRow(row, target, point, offset)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", target, point, 0, offset)
end

function O.ClampQuestScroll(self, contentHeight, hostHeight)
    local scroll = self.scroll
    if not scroll.GetVerticalScroll then return end
    local limit = math.max(0, contentHeight - hostHeight + self.headerHeight + 5)
    if scroll:GetVerticalScroll() > limit then scroll:SetVerticalScroll(limit) end
end

local function PaintQuestMotion(body, height)
    body.heightNow = height
    body:SetHeight(math.max(.01, height))
    local self = body.tracker
    local contentHeight = body.baseHeight + height
    self.content:SetHeight(contentHeight)
    local hostHeight = math.min(body.maxHeight, math.max(body.minHeight, contentHeight + body.chrome))
    if body.hostHeight ~= hostHeight then
        body.hostHeight = hostHeight
        self.host:SetHeight(hostHeight)
    end
    O.ClampQuestScroll(self, contentHeight, hostHeight)
end

function O.StopQuestMotion(self, layoutChanged)
    local body = self.questMotion
    if not body or not body.owner then return false end
    body:SetScript("OnUpdate", nil)
    local flat = body.flat
    for i = body.first, #flat do
        local row = self.rows[flat[i].key]
        if i <= body.last then
            row:SetParent(self.content)
            row:EnableMouse(true)
        end
        AnchorQuestRow(row, self.content, "TOPLEFT", -row.layoutY)
    end
    if not layoutChanged and body.heightNow ~= body.fullHeight then PaintQuestMotion(body, body.fullHeight) end
    body.owner, body.flat, body.refreshAfter = nil, nil, nil
    body:Hide()
    return true
end

local function StepQuestMotion(body, elapsed)
    body.elapsed = body.elapsed + elapsed
    local progress = body.elapsed / body.duration
    if progress >= 1 then
        if body.targetHeight == 0 or body.refreshAfter then O.Render(body.tracker, true) end
        if body.owner then O.StopQuestMotion(body.tracker) end
        return
    end
    local eased = progress * progress * (3 - 2 * progress)
    PaintQuestMotion(body, body.startHeight + (body.targetHeight - body.startHeight) * eased)
end

function O.AimQuestMotion(body, closing)
    body.startHeight, body.targetHeight = body.heightNow, closing and 0 or body.fullHeight
    body.elapsed, body.duration = 0, closing and .150 or .200
    body.owner.collapse.glyph:SetText(closing and "+" or "-")
end

function O.StartQuestMotion(self, owner, closing)
    local flat = self.previousFlat
    if not flat then return end
    local first
    for i = 1, #flat do
        if self.rows[flat[i].key] == owner then
            first = i + 1
            break
        end
    end
    if not first or not flat[first] or flat[first].kind ~= "line" then return end
    local last = first
    while flat[last + 1] and flat[last + 1].kind == "line" do last = last + 1 end
    local firstRow, lastRow = self.rows[flat[first].key], self.rows[flat[last].key]
    local top, bottom = firstRow.layoutY, lastRow.layoutY + lastRow.layoutHeight
    local body = self.questMotion
    if not body then
        body = S.CreateFrame("Frame", nil, self.content)
        body:SetClipsChildren(true)
        body.tracker = self
        self.questMotion = body
    end
    body.owner, body.flat, body.first, body.last = owner, flat, first, last
    body.fullHeight = bottom - top
    body.baseHeight = self.content:GetHeight() - body.fullHeight
    body.chrome = self.headerHeight + 5
    body.maxHeight = self.config.height
    body.minHeight = S.editMode and 160 or body.chrome
    body.hostHeight = self.host:GetHeight()
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -top)
    body:SetPoint("TOPRIGHT", self.content, "TOPRIGHT", 0, -top)
    PaintQuestMotion(body, closing and body.fullHeight or 0)
    body:Show()
    for i = first, last do
        local row = self.rows[flat[i].key]
        row:EnableMouse(false)
        row:SetParent(body)
        AnchorQuestRow(row, body, "TOPLEFT", top - row.layoutY)
    end
    for i = last + 1, #flat do
        local row = self.rows[flat[i].key]
        AnchorQuestRow(row, body, "BOTTOMLEFT", bottom - row.layoutY)
    end
    O.AimQuestMotion(body, closing)
    body:SetScript("OnUpdate", StepQuestMotion)
    return true
end

function O.ApplyHeading(self, c)
    -- Raid difficulty belongs to the encounter even for compact quest lists.
    local shown = self.raidActive == true or c.showHeader ~= false
    self.title:SetShown(shown)
    self.count:SetShown(shown)
    if self.headingRevision ~= self.textRevision or self.headingShown ~= shown then
        self.headingRevision, self.headingShown = self.textRevision, shown
        NS.PaintTrackerHeading(self.host, c, shown)
        if shown then NS.ClipTrackerHeading(self.host, self.background, self.panelShape) end
    end
    self.headerClick:SetShown(shown)
    local height = shown and math.max(40, (c.titleSize or 18) + 23) or 8
    self.barHeight = O.UpdateViewBar(self, self.mplusActive or self.raidActive)
    self.divider:SetShown(shown and (self.barHeight > 0 or ((c.headerLine or 1) == 1 and ((c.headerOpacity or 0) == 0 or not c.headerAccent))))
    height = height + self.barHeight
    if self.headerHeight ~= height then
        self.headerHeight = height
        self.divider:ClearAllPoints()
        self.divider:SetPoint("TOPLEFT", 11, 7 - height)
        self.divider:SetPoint("TOPRIGHT", -11, 7 - height)
        self.scroll:ClearAllPoints()
        self.scroll:SetPoint("TOPLEFT", 7, -height)
        self.scroll:SetPoint("BOTTOMRIGHT", -7, 5)
    end
end

-- Preserve source order on ties. A pin outranks a local item and the
-- native focus wins even if its quest has moved to the ready group.
local function SelectedItem(self)
    local list = self.sources.quests
    local focus = list and list.focus
    local best, score
    for i = 1, #ITEM_SOURCES do
        local source = self.sources[ITEM_SOURCES[i]]
        for j = 1, source and source.count or 0 do
            local entry = source[j]
            if entry.itemLink and (not entry.zoneOnly or self.questView == "zone"
                or self.questPinOrder and self.questPinOrder[entry.id]) then
                if entry.id == focus then return entry end
                local rank = 0
                if self.config.smartQuestItem and list then
                    local pin = source == list and self.questPinOrder and self.questPinOrder[entry.id]
                    if pin then rank = 10 - pin
                    elseif (not score or score == 0) and O.LocalQuest(list, entry) then rank = 1 end
                end
                if not best or rank > score then best, score = entry, rank end
            end
        end
    end
    return best
end

-- The secure click target is independent of tracker row lifetime.
function O.UpdateQuestItem(self, disabled)
    if NS.IsCombatLocked() then return end
    local enabled = not disabled and self.active and self.config.showQuestItems ~= false
    local selected = enabled and SelectedItem(self) or nil
    local link = selected and selected.itemLink
    local button = self.questItemShortcut
    if not button and (link or enabled and self.config.floatingQuestItem and S.editMode) then
        button = S.CreateFrame("Button", "MSUFSuiteQuestItem", UIParent, "SecureActionButtonTemplate")
        button:RegisterForClicks("AnyDown", "AnyUp")
        button:SetAttribute("*type1", "item") -- "*": also from a key such as SHIFT-F
        button:Hide()
        self.questItemShortcut = button
        S.ApplyHUDLayer(button, self.config.questItemLayer)
    end
    if button and button.itemLink ~= link then
        button:SetAttribute("*item1", link)
        button.itemLink = link
    end
    O.BindItem(self, selected, disabled)
end

-- Rows are pooled. A former heading may become a quest or an objective.
local function HeadingArt(row, group)
    local icon, band = row.headingIcon, row.headingBand
    if not group then
        if icon then icon:Hide() band:Hide() end
        return 12
    end
    local art = NS.TrackerHeadingArt
    if not icon then
        band = S.CreateTexture(row, nil, "BACKGROUND")
        band:SetPoint("TOPLEFT", row, "TOPLEFT", 2, -2)
        band:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 1)
        band:SetColorTexture(art.backdrop[1], art.backdrop[2], art.backdrop[3], art.opacity)
        icon = S.PrepareIconTexture(S.CreateTexture(row, nil, "ARTWORK"), true)
        icon:SetSize(18, 18)
        icon:SetPoint("LEFT", row, "LEFT", 8, 0)
        row.headingIcon, row.headingBand = icon, band
    end
    icon:SetTexture(art[group] or art.quests)
    icon:Show()
    band:Show()
    return 32
end

function O.PaintQuestIcon(self, row, item, c, color)
    local style = c.questIconStyle or 1
    local wanted = item.kind == "entry" and item.questID and style > 1
    local glyph, icon = row.questTypeGlyph, row.questIcon
    local heading = c.illustratedGroupHeadings and item.kind == "section" and item.group
    local inset = (heading or row.headingIcon) and HeadingArt(row, heading) or 12
    if item.kind == "section" and self.styleGroups then
        local fill = row.customHeading
        if not fill then
            fill = S.CreateTexture(row, nil, "BACKGROUND", nil, 1)
            fill:SetPoint("TOPLEFT", 2, -2)
            fill:SetPoint("BOTTOMRIGHT", -4, 1)
            row.customHeading = fill
        end
        if row.headingBand then row.headingBand:Hide() end
        if row.groupStyleRevision ~= self.textRevision then
            row.groupStyleRevision = self.textRevision
            NS.PaintGroupHeading(row, fill, c)
        end
    elseif row.groupStyleRevision then
        row.groupStyleRevision = nil
        row.customHeading:Hide()
        NS.HideSurfaceEdges(row.customHeading)
    end
    if not wanted then
        if glyph then glyph:Hide() end
        if icon then icon:Hide() end
        return inset
    end
    if style == 2 then
        if not glyph then
            glyph = S.CreateFontString(row, nil, "OVERLAY")
            row.questTypeGlyph = glyph
            glyph:SetPoint("LEFT", row, "LEFT", 10, 0)
            glyph:SetWidth(16)
        end
        S.SetStyledFont(glyph, self.font, c.entrySize or 15, NS.HUDTextArgs(c))
        glyph:SetText(SYMBOLS[item.group] or "!")
        glyph:SetTextColor(color[1], color[2], color[3])
        glyph:Show()
        if icon then icon:Hide() end
    else
        if glyph then glyph:Hide() end
        if not item.questIcon then
            if icon then icon:Hide() end
            return 12
        end
        if not icon then
            icon = S.CreateTexture(row, nil, "ARTWORK")
            row.questIcon = icon
            icon:SetPoint("LEFT", row, "LEFT", 10, 0)
        end
        if item.questIconAtlas then
            icon:SetAtlas(item.questIcon)
        else
            icon:SetTexture(item.questIcon)
        end
        icon:SetSize(16, 16)
        icon:Show()
    end
    return 31
end
