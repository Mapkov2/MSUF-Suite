local _, NS = ...
local S, Text = NS.Suite, NS.Text
local Header, Reaction = NS.Host.CharacterHeader, NS.Reputation.Reaction
local Finite, Number = NS.Host.Finite, NS.Number
local ID = "reputationBar"
local M = { palette = {} }
local IN_COMBAT = { inCombat = true }
local LINK_LABEL = "Attach to XP bar"
local TITLE = Text("Reputation bar")
local PROGRESS, REWARD = Text("Progress"), Text("Reward available")
local GAP, SEGMENT_COUNT = 10, 20
local OUTLINES = { "OUTLINE", "", "OUTLINE", "THICKOUTLINE" }
local min, max, floor = math.min, math.max, math.floor

local function HideTooltip(frame)
    NS.Host.Safety.HideOwnedTooltip(frame)
end

local function Tooltip(frame)
    if not M.name or NS.Host.InCombat() or NS.Host.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(frame, "ANCHOR_TOP")
    GameTooltip:SetText(M.name)
    if M.standing then GameTooltip:AddLine(M.standing, 1, 1, 1) end
    if M.pending then
        GameTooltip:AddLine(REWARD)
    elseif M.maximum and not M.capped then
        GameTooltip:AddDoubleLine(PROGRESS,
            REPUTATION_PROGRESS_FORMAT:format(BreakUpLargeNumbers(M.current), BreakUpLargeNumbers(M.maximum)))
    end
    GameTooltip:Show()
end

local function Create(self)
    local bar = S.CreateFrame("StatusBar", nil, UIParent)
    bar:AddRoleset("statusBars")
    bar:Hide()
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMinMaxValues(0, 1)
    local background = S.CreateTexture(bar, nil, "BACKGROUND")
    background:SetAllPoints()
    local name = S.CreateFontString(bar, nil, "OVERLAY", "GameFontHighlightSmall")
    name:SetPoint("LEFT", 7, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    name:SetMaxLines(1)
    name:SetText(TITLE)
    local percent = S.CreateFontString(bar, nil, "OVERLAY", "GameFontHighlightSmall")
    percent:SetPoint("RIGHT", -7, 0)
    percent:SetWordWrap(false)
    percent:SetJustifyH("RIGHT")
    bar:SetScript("OnEnter", Tooltip)
    bar:SetScript("OnLeave", HideTooltip)
    bar:SetScript("OnHide", HideTooltip)
    self.host, self.background, self.nameText, self.percentText = bar, background, name, percent
end

local function FrameBounds(frame, below, above)
    if not frame or NS.Host.Safety.IsForbidden(frame) or not frame:IsVisible() then return end
    local left, bottom, width, height = frame:GetRect()
    if not (Finite(left) and Finite(bottom) and Finite(width) and Finite(height) and height > 0) then return end
    local scale = frame:GetEffectiveScale()
    if not Finite(scale) or scale <= 0 then return end
    scale = scale / UIParent:GetEffectiveScale()
    return left * scale, (bottom - below) * scale, (left + width) * scale, (bottom + height + above) * scale
end

-- Native tracking containers may be moved independently. Use the visible XP
-- container's bounds, including its chrome, without changing Blizzard's frames.
local function NativeXPBounds()
    local manager, info = _G.StatusTrackingBarManager, _G.StatusTrackingBarInfo
    local containers = manager and manager.barContainers
    local index = info and info.BarsEnum and info.BarsEnum.Experience
    if not containers or not index then return end
    for _, container in ipairs(containers) do
        local xp = container.bars and container.bars[index]
        if xp and not NS.Host.Safety.IsForbidden(xp) and xp:IsVisible() then
            local alpha = xp:GetEffectiveAlpha()
            if Finite(alpha) and alpha > 0 then return FrameBounds(container, 4, 4) end
        end
    end
end

local function XPBounds()
    if S.ExperienceBarPlacement then
        local bar, below, above = S.ExperienceBarPlacement()
        local left, bottom, right, top = FrameBounds(bar, below, above)
        if left then return left, bottom, right, top end
    end
    return NativeXPBounds()
end

local function AutoPosition(width, height, screenWidth, screenHeight, defaultY)
    local left, bottom, right, top = XPBounds()
    if not left then return 0, defaultY, width end
    local x = (left + right) / 2
    if bottom - height >= 2 * GAP then
        return x - screenWidth / 2, bottom - height - GAP, width
    end
    if top + height <= screenHeight - 2 * GAP then
        return x - screenWidth / 2, max(GAP, top + GAP), width
    end

    -- A tall centered XP layout can leave more space to one side.
    local leftRoom, rightRoom = left - 2 * GAP, screenWidth - right - 2 * GAP
    if max(leftRoom, rightRoom) >= 120 then
        width = min(width, max(leftRoom, rightRoom))
        x = leftRoom >= rightRoom and (left - GAP - width / 2) or (right + GAP + width / 2)
        return x - screenWidth / 2, (bottom + top - height) / 2, width
    end
    return x - screenWidth / 2, bottom - height - GAP, width
end

local function StyleText(self, width, height)
    local c, name, percent = self.config, self.nameText, self.percentText
    name:SetShown(c.showName)
    percent:SetShown(c.showPercent)
    if not (c.showName or c.showPercent) then return end
    local font = S.ResolveFont(c.font) or S.GlobalFontPath()
    local size = c.fontSize > 0 and c.fontSize or max(8, min(11, height - 2))
    local space = width - 14
    -- Reserve room for 100% and a gap even with a large font on a narrow bar.
    if c.showPercent then size = min(size, max(8, floor(space / (c.showName and 6 or 4)))) end
    local right = c.showPercent and c.showName and size * 4 or space
    local outline = OUTLINES[c.outline]
    local r, g, b = S.RGB(c.textColor)
    if c.showName then
        name:SetWidth(max(1, c.showPercent and space - right - 6 or space))
        S.SetStyledFont(name, font, size, NS.Host.PrefixedTextArgs(c, "font", outline))
        name:SetTextColor(r, g, b)
    end
    if c.showPercent then
        percent:SetWidth(max(1, right))
        S.SetStyledFont(percent, font, size, NS.Host.PrefixedTextArgs(c, "font", outline))
        percent:SetTextColor(r, g, b)
    end
end

local function StyleBorder(self, pixel, height)
    local c, host = self.config, self.host
    local enabled = c.borderSize > 0
    if not enabled and not self.borderEnabled then return end
    self.borderEnabled = enabled
    local rim = self.shaped and NS.Host.ShapeArt.BarRim(host)
    local r, g, b = S.RGB(c.borderColor)
    if rim then
        if enabled then rim:SetVertexColor(r, g, b) end
        rim:SetShown(enabled)
    end
    if enabled and not rim and not self.edges then
        self.edges = {}
        for i = 1, 4 do self.edges[i] = S.CreateTexture(host, nil, "OVERLAY", nil, -1) end
    end
    if self.edges then
        local thickness = min(c.borderSize * pixel, (height - 2) / 2)
        S.PlaceEdges(self.edges, host, rim and 0 or thickness, r, g, b)
    end
    NS.Host.PaintGlowBorder(self, host, host, enabled, true)
end

local function StyleSegments(self, pixel, width, height)
    local c, lines = self.config, self.segments
    if not c.showSegments then
        if self.segmentsShown then
            for i = 1, #lines do lines[i]:Hide() end
            self.segmentsShown = nil
        end
        return
    end
    if not lines then
        lines = {}
        self.segments = lines
        for i = 1, SEGMENT_COUNT - 1 do lines[i] = S.CreateTexture(self.host, nil, "OVERLAY", nil, -2) end
    end
    local mask = self.shaped and NS.Host.ShapeArt.BarTrackMask(self.host) or nil
    local previous = self.segmentMask
    self.segmentMask = mask
    local r, g, b = S.RGB(c.textColor)
    for i, line in ipairs(lines) do
        if previous ~= mask then
            if previous then line:RemoveMaskTexture(previous) end
            if mask then line:AddMaskTexture(mask) end
        end
        local x = floor(width * i / SEGMENT_COUNT / pixel + .5) * pixel
        line:ClearAllPoints()
        line:SetPoint("LEFT", self.host, "LEFT", x, 0)
        line:SetSize(pixel, height)
        line:SetColorTexture(r, g, b, .34)
        if not self.segmentsShown then line:Show() end
    end
    self.segmentsShown = true
end

local function Layout(self, positionOnly)
    local c, host = self.config, self.host
    local screenWidth, screenHeight = UIParent:GetSize()
    local width = max(1, min(c.width, screenWidth - 2 * GAP))
    local height = c.height
    local x, y = c.x, c.y
    if not c.manualPosition then x, y, width = AutoPosition(width, height, screenWidth, screenHeight, y) end
    local xLimit = max(0, (screenWidth - width) / 2 - GAP)
    local resized = self.width ~= width or self.height ~= height
    if resized then
        self.width, self.height = width, height
        host:SetSize(width, height)
    end
    host:ClearAllPoints()
    host:SetPoint("BOTTOM", UIParent, "BOTTOM", max(-xLimit, min(xLimit, x)),
        max(GAP, min(screenHeight - height - GAP, y)))
    if positionOnly == true and not resized then return end
    local Shape, Art = NS.Host.Shape, NS.Host.ShapeArt
    local material = Art.BarMaterial(Shape.Family("hud"), Shape.Size("hud"), Shape.Lean("hud"))
    if material or self.shaped then
        self.shaped = material ~= nil
        Art.ShapeBar(host, material, self.fill, self.background)
    end
    local pixel = (c.showSegments or c.borderSize > 0) and S.PixelUnit() or 1
    StyleText(self, width, height)
    StyleBorder(self, pixel, height)
    StyleSegments(self, pixel, width, height)
end

function S.SyncReputationBarPlacement()
    if M.active and M.host and not M.paused and not M.config.manualPosition then Layout(M, true) end
end

local function Read(id)
    local data = C_Reputation.GetFactionDataByID(id)
    if not (NS.Public(data) and type(data) == "table") then return end
    local name = NS.String(data.name)
    if not name then return end
    local kind, standing, current, maximum, capped, _, pending = S.ReadFactionReputation(data, nil, true)
    local reaction = Reaction(kind, kind == "standing" and Number(data.reaction))
    if current and maximum and maximum > 0 then
        return name, reaction, standing, max(0, min(maximum, current)), maximum, capped, pending
    end
    return name, reaction, standing
end

-- The picker needs the inherited standing color even while an override is active.
function S.ReputationBarColor()
    local color = M.palette[M.reaction or 0]
    if color then return unpack(color) end
end

local function PaintColor(self, r, g, b)
    if self.red == r and self.green == g and self.blue == b then return end
    self.host:SetStatusBarColor(r, g, b)
    self.red, self.green, self.blue = r, g, b
end

local function Paint(self)
    local id = self.config.factionID
    local name, reaction, standing, current, maximum, capped, pending
    if id > 0 then name, reaction, standing, current, maximum, capped, pending = Read(id) end
    local host = self.host
    local shown = id > 0 and (name ~= nil or S.editMode == true)
    if host:IsShown() ~= shown then host:SetShown(shown) end
    if self.name ~= name then self.nameText:SetText(name or TITLE) end
    if self.reaction ~= reaction or self.colorDirty then
        self.reaction = reaction
        self.colorDirty = nil
        if self.barColor == "" then PaintColor(self, S.ReputationBarColor()) end
    end
    local progressChanged = self.current ~= current or self.maximum ~= maximum or self.capped ~= capped
    if progressChanged or self.percentDirty then
        local fraction = maximum and current / maximum or 0
        if progressChanged then host:SetValue(fraction) end
        if self.showPercent then self.percentText:SetText(maximum and ("%.0f%%"):format(fraction * 100) or "") end
        self.percentDirty = nil
    end
    local changed = progressChanged or self.name ~= name or self.standing ~= standing or self.pending ~= pending
    self.name, self.standing = name, standing
    self.current, self.maximum, self.capped, self.pending = current, maximum, capped, pending
    if changed and NS.Host.Safety.IsTooltipOwned(host) then Tooltip(host) end
end

local function Refresh(self)
    local c = self.config
    self.colorDirty = Header.UpdateReputationColors(self.palette, S.Config("characterPanel"), Header.PickerColor("accentBright"))
    if self.showPercent ~= c.showPercent then self.showPercent, self.percentDirty = c.showPercent, c.showPercent end
    local path = S.ResolveTexture(c.barTexture) or S.ResolveTexture("MSUF Lucent", NS.Host.MSUFMedia.barTexture)
    if not self.fill then
        self.host:SetStatusBarTexture(path)
        self.fill = self.host:GetStatusBarTexture()
    elseif self.texture ~= path then
        -- Keep the region the HUD shape masked, including when reverting to the default.
        self.fill:SetTexture(path)
    end
    self.texture = path
    if self.barColor ~= c.barColor then
        self.barColor = c.barColor
        if c.barColor == "" then self.colorDirty = true else PaintColor(self, S.RGB(c.barColor)) end
    end
    local r, g, b = S.RGB(c.backgroundColor)
    NS.Host.PaintHUDBackground(self.background, NS.Host.HUDBackgroundPath(c.backgroundTexture), r, g, b, c.trackOpacity / 100)
    Layout(self)
    Paint(self)
    NS.UpdateTrackedReputation(self.config.factionID > 0 and self.config.factionID or nil)
end

local function OnRenown(self, _, factionID)
    if not Finite(factionID) or factionID == self.config.factionID then Paint(self) end
end

local UPDATE_EVENTS = {
    PLAYER_ENTERING_WORLD = Refresh,
    DISPLAY_SIZE_CHANGED = Layout,
    UI_SCALE_CHANGED = Layout,
    UPDATE_FACTION = Paint,
    MAJOR_FACTION_UNLOCKED = OnRenown,
    MAJOR_FACTION_RENOWN_LEVEL_CHANGED = OnRenown,
}

local function Pause(self)
    if self.paused then return end
    self.paused = true
    for event in pairs(UPDATE_EVENTS) do self.context:RemoveEvent(event) end
    HideTooltip(self.host)
    self.host:EnableMouse(false)
end

local function Resume(self)
    self.paused = nil
    for event, callback in pairs(UPDATE_EVENTS) do self.context:Event(event, callback) end
    self.host:EnableMouse(true)
    Refresh(self)
end

function M:Enable()
    if not self.host then Create(self) end
    self.context:Event("PLAYER_REGEN_DISABLED", Pause, IN_COMBAT)
    self.context:Event("PLAYER_REGEN_ENABLED", Resume, IN_COMBAT)
    self.paused = nil
    if NS.Host.InCombat() then Pause(self) else Resume(self) end
end

function M:Refresh()
    if not self.paused and not NS.Host.InCombat() then Refresh(self) end
end

function M:Disable()
    if self.host then self.host:Hide() end
    NS.UpdateTrackedReputation(nil)
end

local function CapturePosition(values)
    local center, bottom = M.host:GetCenter(), M.host:GetBottom()
    if Finite(center) and Finite(bottom) then
        values.x, values.y = center - UIParent:GetWidth() / 2, bottom
        return true
    end
end

local function SetXPLink(linked)
    if linked == not M.config.manualPosition then return true end
    if linked then return S.Set(ID, "manualPosition", false) end
    local values = { manualPosition = true }
    if not CapturePosition(values) then return false end
    return S.SetMany(ID, values)
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, ID, {
        label = "Reputation bar", order = 631, getFrame = function() return self.host end,
        visible = function() return self.config.factionID > 0 end,
        xKey = "x", yKey = "y", point = "BOTTOM",
        historyKeys = { "manualPosition" }, resetKeys = { "manualPosition" },
        moveValues = { manualPosition = true },
        capture = CapturePosition,
        extraControls = {
            { id = "xpLink", label = Text(LINK_LABEL), kind = "toggle",
                get = function() return not self.config.manualPosition end, set = SetXPLink },
        },
    })
end

local function IsSelected(id)
    local config = S.Config(ID)
    return config.enabled and config.factionID == id
end

local function Toggle(id)
    -- A truthy return overrides the checkbox's default menu refresh.
    if IsSelected(id) then
        S.Set(ID, "enabled", false)
    else
        S.SetMany(ID, { enabled = true, factionID = id })
    end
end

local function Menu(_, root, id, name)
    root:CreateTitle(name)
    root:CreateCheckbox(Text("Show as reputation bar"), IsSelected, Toggle, id)
    NS.Reputation.AddWarOption(root, id)
end

function NS.OpenReputationMenu(button)
    if not NS.Host.InCombat() then S.ContextMenu(button, Menu, button.factionID, button.factionName) end
end

S.Install(ID, M)
