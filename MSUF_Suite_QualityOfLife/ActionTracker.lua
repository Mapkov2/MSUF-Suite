local _, P = ...
local NS, S = P.NS, P.Suite
local ID, POINTS = "actionTracker", NS.AnchorPoints
local MAX_ROWS, FALLBACK_ICON = 8, 134400
local IN_COMBAT = { inCombat = true }
local M = {}
-- displayPreset: standard rows or icons only; growth: down, up, right or
-- left; insertAnimation: none, fade in or pop in
-- (MSUF_Suite/Core/Catalog/QualityOfLife.lua).
local ICONS_ONLY = 2
local GROW_UP, GROW_RIGHT, GROW_LEFT = 2, 3, 4
local NO_ANIMATION, POP_IN = 1, 3
local DAMAGE_METER_ANCHOR = 2

-- The examples exist only in Edit Mode. Live rows come exclusively from the
-- player's successful spellcast event, never from combat-log inference.
local SAMPLE_IDS = { 2098, 53, 2098, 1766, 2098 }
local samples

local function Samples()
    if samples then return samples end
    samples = {}
    for index, spellID in ipairs(SAMPLE_IDS) do
        local info = C_Spell.GetSpellInfo(spellID)
        if not S.Public(info) or type(info) ~= "table" then info = nil end
        local icon = info and info.iconID
        samples[index] = {
            name = info and S.PublicText(info.name) or S.Text("Action"),
            icon = S.Finite(icon) and icon or FALLBACK_ICON,
        }
    end
    return samples
end

local function WatchGloss(self, on)
    if on or self.glossWatch then
        NS.HostBridge.WatchIconSkins(ID, on)
        self.glossWatch = on or nil
    end
end

local function NewRow(host)
    local frame = S.CreateFrame("Frame", nil, host)
    frame:EnableMouse(false)
    local panel = S.CreateTexture(frame, nil, "BACKGROUND")
    panel:SetAllPoints(frame)
    local stripe = S.CreateTexture(frame, nil, "BORDER")
    stripe:SetPoint("TOPLEFT")
    stripe:SetPoint("BOTTOMLEFT")
    stripe:SetWidth(2)
    local rule = S.CreateTexture(frame, nil, "BORDER")
    rule:SetPoint("BOTTOMLEFT")
    rule:SetPoint("BOTTOMRIGHT")
    rule:SetHeight(1)
    local icon = S.PrepareIconTexture(S.CreateTexture(frame, nil, "ARTWORK"), true)
    icon:SetPoint("LEFT", frame, "LEFT", 3, 0)
    local name = S.CreateFontString(frame, nil, "OVERLAY")
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    local marker = S.CreateFontString(frame, nil, "OVERLAY")
    marker:SetPoint("RIGHT", frame, "RIGHT", -8, 0)
    marker:SetJustifyH("CENTER")
    return { frame = frame, panel = panel, stripe = stripe, rule = rule,
        icon = icon, name = name, marker = marker }
end

local function Create(self)
    if self.host then return end
    local host = S.CreateFrame("Frame", nil, self.previewParent or UIParent)
    if not self.previewParent then host:SetFrameStrata("MEDIUM") end
    host:EnableMouse(false)
    self.host, self.rows = host, {}
    self.header = S.CreateFontString(host, nil, "OVERLAY")
    self.header:SetJustifyH("LEFT")
    self.header:SetWordWrap(false)
    for index = 1, MAX_ROWS do self.rows[index] = NewRow(host) end
    host:Hide()
end

local function MeterAnchor(self)
    if self.config.anchorTarget == DAMAGE_METER_ANCHOR and S.GetActionTrackerMeterAnchor then
        return S.GetActionTrackerMeterAnchor()
    end
end

local function Place(self)
    local c, host = self.config, self.host
    local point = POINTS[c.point] or "CENTER"
    local meter = MeterAnchor(self)
    host:ClearAllPoints()
    if meter then
        local x = c.displayPreset == ICONS_ONLY and 1 or 0
        if c.growth == GROW_LEFT then
            local width = c.displayPreset == ICONS_ONLY and c.rowHeight or c.width
            x = x + (c.rows - 1) * (width + c.rowGap)
        end
        host:SetPoint("BOTTOMLEFT", meter, "TOPLEFT", -x, 0)
    else
        local target = c.anchorTarget ~= DAMAGE_METER_ANCHOR and c.frameAnchor
        local parent = (target or "") ~= "" and S.MoverParent(host, target, point) or UIParent
        host:SetPoint(point, parent, point, c.x, c.y)
    end
end

local function Layout(self)
    local c = self.config
    local iconsOnly = c.displayPreset == ICONS_ONLY
    local width = iconsOnly and c.rowHeight or c.width
    local growth = c.growth or 1
    local horizontal = growth == GROW_RIGHT or growth == GROW_LEFT
    local headerHeight = c.showHeader and not iconsOnly and (c.fontSize + 10) or 0
    local totalWidth = horizontal and c.rows * width + (c.rows - 1) * c.rowGap or width
    local height = horizontal and c.rowHeight or c.rows * c.rowHeight + (c.rows - 1) * c.rowGap
    self.host:SetSize(totalWidth, height + headerHeight)
    self.header:ClearAllPoints()
    self.header:SetPoint("TOPLEFT", self.host, "TOPLEFT", 4, -2)
    self.header:SetSize(totalWidth - 8, headerHeight)
    self.header:SetShown(headerHeight > 0)
    local viewport = self.previewViewport
    if viewport then
        self.host:SetScale(math.min(viewport.scale, viewport.width / totalWidth, viewport.height / (height + headerHeight)))
    else
        self.host:SetScale(c.scale / 100)
        Place(self)
    end
    for index, row in ipairs(self.rows) do
        row.frame:ClearAllPoints()
        local offset = (index - 1) * ((horizontal and width or c.rowHeight) + c.rowGap)
        if growth == GROW_UP then row.frame:SetPoint("BOTTOMLEFT", self.host, "BOTTOMLEFT", 0, offset)
        elseif growth == GROW_RIGHT then row.frame:SetPoint("TOPLEFT", self.host, "TOPLEFT", offset, -headerHeight)
        elseif growth == GROW_LEFT then row.frame:SetPoint("TOPRIGHT", self.host, "TOPRIGHT", -offset, -headerHeight)
        else row.frame:SetPoint("TOPLEFT", self.host, "TOPLEFT", 0, -headerHeight - offset) end
        row.frame:SetSize(width, c.rowHeight)
        local iconSize = c.rowHeight - (iconsOnly and 2 or 4)
        row.icon:ClearAllPoints()
        if iconsOnly then row.icon:SetPoint("CENTER", row.frame, "CENTER", 0, 0)
        else row.icon:SetPoint("LEFT", row.frame, "LEFT", 3, 0) end
        row.icon:SetSize(iconSize, iconSize)
        row.name:ClearAllPoints()
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.name:SetPoint("RIGHT", row.marker, "LEFT", -5, 0)
        row.name:SetHeight(c.rowHeight - 2)
        row.marker:SetWidth(not iconsOnly and c.showChevron and 12 or 0)
    end
end

local function Style(self)
    local c = self.config
    local iconsOnly = c.displayPreset == ICONS_ONLY
    local pr, pg, pb = S.RGB(c.panelColor)
    local br, bg, bb = S.RGB(c.borderColor)
    local ar, ag, ab = S.RGB(c.accentColor)
    local tr, tg, tb = S.RGB(c.textColor)
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    S.QoLStyleText(self.header, c, font, c.fontSize)
    self.header:SetTextColor(tr, tg, tb)
    self.header:SetText(S.Text("Recent spells"))
    for _, row in ipairs(self.rows) do
        row.lastIcon, row.lastName = false, false
        row.panel:SetColorTexture(pr, pg, pb, c.panelOpacity / 100)
        row.stripe:SetColorTexture(ar, ag, ab, .78)
        row.rule:SetColorTexture(br, bg, bb, .7)
        S.QoLStyleText(row.name, c, font, c.fontSize)
        row.name:SetTextColor(tr, tg, tb)
        S.QoLStyleText(row.marker, c, font, c.fontSize + 2)
        row.marker:SetText(">")
        row.marker:SetTextColor(ar, ag, ab)
        row.panel:SetShown(not iconsOnly)
        row.stripe:SetShown(not iconsOnly)
        row.rule:SetShown(not iconsOnly)
        S.QoLShapePanel("combat", row.frame, row.panel, row.stripe, row.rule)
        S.QoLShapeIcon("combat", row.frame, row.icon)
        row.marker:SetShown(not iconsOnly and c.showChevron)
        row.name:SetShown(not iconsOnly and c.showNames)
        if c.glossEnabled or row.glossIconActive then
            row.glossIconActive = NS.GlossMaterial.Icon(row.frame, row.icon, c.glossEnabled,
                c.glossStrength, c.rowHeight - (iconsOnly and 2 or 4)) or nil
        end
    end
end

local function HidePrivateIcons(self)
    if not self.privateShown then return end
    for _, row in ipairs(self.rows) do
        if row.private then
            row.private:Hide()
            row.private = nil
        end
    end
    self.privateShown = nil
end

local function PlacePrivateIcon(entry, row)
    local icon = entry.source
    if entry.sourceRow ~= row then
        icon:SetParent(row.frame)
        icon:ClearAllPoints()
        icon:SetAllPoints(row.icon)
        entry.sourceRow = row
    end
    row.icon:SetTexture(nil)
    icon:Show()
    row.private, row.lastIcon = icon, nil
end

local function Paint(self)
    if self.privateShown then HidePrivateIcons(self) end
    local entries = self.previewEntries or (S.editMode and Samples() or self.history)
    local count = math.min(self.config.rows, #entries)
    local rows, previous = self.rows, self.visibleRows
    for index = 1, count do
        local row, entry = rows[index], entries[index]
        -- History slots are recycled. Compare only the public art and label,
        -- never the contents of the private region that travels with its cast.
        if entry.private then
            PlacePrivateIcon(entry, row)
            self.privateShown = true
        elseif row.lastIcon ~= entry.icon then
            local applied = row.icon:SetTexture(entry.icon)
            row.lastIcon = applied ~= false and entry.icon or nil
        end
        local name = entry.name or ""
        if row.lastName ~= name then
            row.name:SetText(name)
            row.lastName = name
        end
    end
    if count ~= previous then
        for index = (previous or 0) + 1, count do rows[index].frame:Show() end
        for index = count + 1, previous or #rows do rows[index].frame:Hide() end
        self.visibleRows = count
    end
    self.host:SetShown(count > 0 and (S.editMode or (not self.sessionHidden and self.contextVisible ~= false)))
end

local function RecycleEntry(self, index)
    local entry = table.remove(self.history, index)
    if entry.private then entry.source:SetTexture(nil) end
    entry.private, entry.name, entry.icon = nil, nil, nil
    self.spareEntries[#self.spareEntries + 1] = entry
end

local function ClearHistory(self)
    for index = #self.history, 1, -1 do RecycleEntry(self, index) end
    Paint(self)
end

local function ExpireHistory(self)
    if self.pausedAt or not self.lastCastAt then return end
    ClearHistory(self)
end

-- The timeout is the deadline itself: every cast restarts it, a pause or a
-- setting without one cancels it, and Release drops it.
local function ScheduleHide(self)
    local delay = self.config.hideAfter
    if S.editMode or delay == 0 or not self.lastCastAt or self.pausedAt then
        self.context:Cancel(ExpireHistory)
        return
    end
    local remaining = delay - (GetTime() - self.lastCastAt)
    if remaining <= 0 then
        self.context:Cancel(ExpireHistory)
        ClearHistory(self)
        return
    end
    self.context:After(remaining, ExpireHistory)
end

local function PauseChanged(self, event)
    local now = GetTime()
    if self.config.pauseInCombat and NS.InCombat(event) then
        if not self.pausedAt then self.pausedAt = now end
    elseif self.pausedAt then
        if self.lastCastAt then self.lastCastAt = self.lastCastAt + now - self.pausedAt end
        self.pausedAt = nil
    end
    ScheduleHide(self)
end

local function PrepareAnimation(self)
    local mode = self.config.insertAnimation or NO_ANIMATION
    self.insertGroup = nil
    if mode == NO_ANIMATION then return end
    local row = self.rows[1]
    local group
    if mode == POP_IN then group = row.pop else group = row.fade end
    if not group then
        group = row.frame:CreateAnimationGroup()
        local alpha = group:CreateAnimation("Alpha")
        alpha:SetFromAlpha(0)
        alpha:SetToAlpha(1)
        alpha:SetDuration(.18)
        if mode == POP_IN then
            local scale = group:CreateAnimation("Scale")
            scale:SetScaleFrom(.75, .75)
            scale:SetScaleTo(1, 1)
            scale:SetOrigin("CENTER", 0, 0)
            scale:SetDuration(.18)
            row.pop = group
        else row.fade = group end
    end
    self.insertGroup = group
end

local function AnimateNewest(self)
    local group = self.insertGroup
    if not group or S.editMode or self.contextVisible == false then return end
    local row = self.rows[1]
    if row.fade then row.fade:Stop() end
    if row.pop then row.pop:Stop() end
    group:Play()
end

local function NewestEntry(self)
    local history = self.history
    local entry = history[MAX_ROWS] or table.remove(self.spareEntries) or {}
    for index = MAX_ROWS, 2, -1 do history[index] = history[index - 1] end
    history[1] = entry
    return entry
end

local function RecordPrivateIcon(self, spellID)
    -- The spell lookup and texture setters accept secret inputs. Keep the
    -- result in the region we display. Do not read it back, even to repaint.
    local icon = C_Spell.GetSpellTexture(spellID)
    if S.Public(icon) and (not S.Finite(icon) or icon <= 0) then return false end
    local entry = NewestEntry(self)
    if not entry.source then
        entry.source = S.PrepareIconTexture(S.CreateTexture(self.host, nil, "ARTWORK"), true)
        entry.source:Hide()
    end
    entry.source:SetTexture(icon)
    entry.private, entry.name, entry.icon = true, nil, nil
    return true
end

local spellNames, spellIcons = {}, {}
local function ClearSpellCache()
    for id in pairs(spellNames) do spellNames[id] = nil end
    for id in pairs(spellIcons) do spellIcons[id] = nil end
end
local function ClearSpellIcon(_, _, spellID)
    if S.Finite(spellID) then spellIcons[spellID] = nil else ClearSpellCache() end
end

local function Cast(self, _, _, _, spellID)
    if self.contextVisible == false then return end
    if S.Finite(spellID) then
        if spellID <= 0 or self.excluded and self.excluded[spellID] then return end
        -- Cache valid public spell metadata across repeated casts; cleared on SPELLS_CHANGED and Disable.
        local name, icon = spellNames[spellID], spellIcons[spellID]
        if not name or not icon then
            -- The separate getters avoid building a spell info table per cast.
            name = S.PublicText(C_Spell.GetSpellName(spellID))
            if not name then return end
            icon = C_Spell.GetSpellTexture(spellID)
            if not S.Finite(icon) or icon <= 0 then return end
            spellNames[spellID], spellIcons[spellID] = name, icon
        end
        local entry = NewestEntry(self)
        if entry.private then entry.source:SetTexture(nil) end
        entry.private, entry.name, entry.icon = nil, name, icon
    elseif self.config.displayPreset ~= ICONS_ONLY or S.Public(spellID) or not RecordPrivateIcon(self, spellID) then
        return
    end
    self.lastCastAt = GetTime()
    if self.pausedAt then self.pausedAt = self.lastCastAt end
    if not S.editMode then
        Paint(self)
        AnimateNewest(self)
    end
    ScheduleHide(self)
end

local function ContextChanged(self)
    local c = self.config
    local _, kind = GetInstanceInfo()
    if not S.Public(kind) then kind = nil end
    local key
    -- Delves report the scenario instance type; Blizzard's InstanceDifficulty
    -- asks C_DelvesUI (present on Retail and Forever).
    local delve = C_DelvesUI.HasActiveDelve()
    if S.Public(delve) and delve == true then key = "showDelves"
    elseif kind == "raid" then key = "showRaids"
    elseif kind == "party" then key = "showDungeons"
    elseif kind == "pvp" or kind == "arena" then key = "showPvP"
    else key = "showWorld" end
    self.contextVisible = c[key] ~= false
    if self.contextVisible then self.context:Event("UNIT_SPELLCAST_SUCCEEDED", Cast, IN_COMBAT, "player")
    else self.context:RemoveEvent("UNIT_SPELLCAST_SUCCEEDED") end
    Paint(self)
end

local function SyncEvents(self)
    local c = self.config
    if c.pauseInCombat then
        self.context:Event("PLAYER_REGEN_DISABLED", PauseChanged, IN_COMBAT)
        self.context:Event("PLAYER_REGEN_ENABLED", PauseChanged, IN_COMBAT)
    else
        self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
        self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    end
    self.context:Event("SPELLS_CHANGED", ClearSpellCache, IN_COMBAT)
    self.context:Event("SPELL_UPDATE_ICON", ClearSpellIcon, IN_COMBAT)
    if c.showDungeons == false or c.showRaids == false or c.showDelves == false
        or c.showPvP == false or c.showWorld == false then
        self.context:Event("PLAYER_ENTERING_WORLD", ContextChanged, IN_COMBAT)
        self.context:Event("ZONE_CHANGED_NEW_AREA", ContextChanged, IN_COMBAT)
        ContextChanged(self)
    else
        self.context:RemoveEvent("PLAYER_ENTERING_WORLD")
        self.context:RemoveEvent("ZONE_CHANGED_NEW_AREA")
        self.contextVisible = true
        self.context:Event("UNIT_SPELLCAST_SUCCEEDED", Cast, IN_COMBAT, "player")
        Paint(self)
    end
end

function M:Enable()
    Create(self)
    self.history, self.lastCastAt = self.history or {}, nil
    self.spareEntries = self.spareEntries or {}
    self:Refresh()
end

function M:Refresh()
    local filter = self.config.excludedSpells
    self.excluded = filter and filter ~= "" and S.QoLParseIDs(filter, 200) or nil
    if self.config.displayPreset ~= ICONS_ONLY then
        for index = #self.history, 1, -1 do
            if self.history[index].private then RecycleEntry(self, index) end
        end
    end
    WatchGloss(self, self.config.glossEnabled == true)
    Layout(self)
    Style(self)
    PrepareAnimation(self)
    Paint(self)
    SyncEvents(self)
    PauseChanged(self)
end

function M:Disable()
    self.excluded = nil
    ClearSpellCache()
    WatchGloss(self, false)
    HidePrivateIcons(self)
    for index = #(self.history or {}), 1, -1 do RecycleEntry(self, index) end
    self.lastCastAt, self.pausedAt = nil, nil
    for _, row in ipairs(self.rows or {}) do
        if row.fade then row.fade:Stop() end
        if row.pop then row.pop:Stop() end
    end
    if self.host then self.host:Hide() end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "actions", {
        label = "Action tracker", order = 628,
        getFrame = function() return self.host end,
        isEnabled = function() return not MeterAnchor(self) end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "width", "rowHeight", "scale", "anchorTarget" }, resetKeys = { "anchorTarget" },
        sizeKeys = { "width", "rowHeight", "scale" },
    })
end

function S.RefreshActionTrackerMeterAnchor()
    if M.active and M.config.anchorTarget == DAMAGE_METER_ANCHOR then
        Place(M)
        if S.editMode then S.RefreshOwnedMovers(ID) end
    end
end

function S.SetActionTrackerSessionHidden(hidden)
    M.sessionHidden = hidden == true
    if M.active then Paint(M) end
end

-- Menu samples share the live layout and styling without event subscriptions.
function S.DrawActionTrackerPreview(parent, config, _, viewport)
    local view = parent.suiteActionTrackerPreview
    if not view then
        view = { previewParent = parent, previewEntries = {} }
        parent.suiteActionTrackerPreview = view
        local icons = { "Spell_Frost_FrostBolt02", "Spell_Shadow_MindFlay", "Spell_Nature_Lightning",
            "Spell_Fire_Immolation", "Ability_Rogue_KidneyShot" }
        for index, icon in ipairs(icons) do
            view.previewEntries[index] = { name = S.Text("Action"), icon = "Interface\\Icons\\" .. icon }
        end
    end
    view.config, view.previewViewport = config, viewport
    Create(view)
    Layout(view)
    Style(view)
    Paint(view)
    return view.host
end

S.Install(ID, M)
