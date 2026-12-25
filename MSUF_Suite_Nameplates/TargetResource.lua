local _, private = ...
local NS = private.NS
local Kinds, PlateConfig = NS.NameplateKinds, private.PlateConfig
local Resource = {}
private.TargetResource = Resource
local owner, watcher, current, currentUF, power, read, maximum, config, revision, powerToken
local rows = setmetatable({}, { __mode = "k" })
local frameRow, frameActive
local setPlate, anchor, attached, attachedHealth, attachedSettings, attachedRevision
local events = { "SPELLS_CHANGED", "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD" }
local playerEvents = { "PLAYER_SPECIALIZATION_CHANGED", "UNIT_DISPLAYPOWER", "UNIT_MAXPOWER" }

local Accessible = private.CanAccessContext

local function Mutable(uf, health)
    if not NS.Public(uf) or not uf or not NS.Public(health) or not health
        or NS.Safety.IsForbidden(uf) or NS.Safety.IsForbidden(health) then return false end
    if not Accessible(uf) or not Accessible(health) then return false end
    if NS.InCombat() then
        local protected = uf:IsProtected()
        if not NS.Public(protected) or protected ~= false then
            owner.pendingPlates[uf] = true
            return false
        end
    end
    return true
end

local function Hide()
    if current and Accessible(current) then current:SetAlpha(0) end
    current, currentUF = nil, nil
end

local function Resolve()
    power, read, maximum, powerToken = NS.HostBridge.NameplateResource()
end

local function UpdateRow(row, value)
    if not row or not Accessible(row) then return end
    local finite = NS.Finite(value)
    if finite and row.lastValue == value then return end
    row.lastValue = finite and value or nil
    local sinks = row.sinks or row.bars
    for index = 1, row.count do sinks[index]:SetValue(value) end
end

-- Forever only, opt-in: the target frame's combo points as illustrated dots.
-- Values reach every dot through its StatusBar sink; only a public count drives
-- the gain/spend flashes and the full rims. A secret count stays neutral.
local DOT_SPACING, DOT_FULL_RIM, DOT_RIM, DOT_SPEND = 2, { 1, .82, .25, 1 }, { 0, 0, 0, .85 }, { 1, 1, 1 }
local dotFill, dotBack, dotEdge

local function DotStyle(row)
    return row.unitFrame and NS.Client.isForever and config.targetUnitFrameResourceStyle == 2
        and powerToken == "COMBO_POINTS"
end

local function MakeDot(row)
    if not dotFill then dotFill, dotBack, dotEdge = NS.HostBridge.TargetResourceDotMedia() end
    local dot = CreateFrame("Frame", nil, row)
    dot:EnableMouse(false)
    local back = dot:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(dot)
    back:SetTexture(dotBack)
    back:SetVertexColor(.08, .08, .08, .9)
    local fill = CreateFrame("StatusBar", nil, dot)
    fill:EnableMouse(false)
    fill:SetAllPoints(dot)
    fill:SetStatusBarTexture(dotFill)
    local rim = fill:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints(dot)
    rim:SetTexture(dotEdge)
    local flash = fill:CreateTexture(nil, "OVERLAY", nil, 1)
    flash:SetAllPoints(dot)
    flash:SetTexture(dotFill)
    flash:SetBlendMode("ADD")
    flash:SetAlpha(0)
    local pulse = flash:CreateAnimationGroup()
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(.35)
    dot.fill, dot.rim, dot.flash, dot.pulse = fill, rim, flash, pulse
    return dot
end

local function SetFull(row, full)
    row.full = full
    local rim = full and DOT_FULL_RIM or DOT_RIM
    for index = 1, row.count do row.dots[index].rim:SetVertexColor(rim[1], rim[2], rim[3], rim[4]) end
end

local function Flash(dot, color)
    dot.flash:SetVertexColor(color[1], color[2], color[3])
    dot.pulse:Stop()
    dot.pulse:Play()
end

-- Target, form and combo-target changes, restricted counts and hiding start
-- the next count without feedback.
local function ResetDots(row)
    if not row or not row.dots then return end
    row.last = nil
    for index = 1, #row.dots do row.dots[index].pulse:Stop() end
    if row.full and row.sinks then SetFull(row, false) end
end

local function DotFeedback(row, value, feedback)
    if not NS.Finite(value) then
        ResetDots(row)
        return
    end
    if not feedback then ResetDots(row) end
    local last, count = row.last, row.count
    row.last = value
    local full = value >= count
    local filling = full and full ~= (row.full == true) and last ~= nil
    if filling then
        -- Reaching full flashes every dot once, the gained ones included.
        for index = 1, count do Flash(row.dots[index], row.color) end
    elseif last ~= nil and value ~= last then
        local low, high, color = last, value, row.color
        if value < last then low, high, color = value, last, DOT_SPEND end
        if high > count then high = count end
        for index = low + 1, high do Flash(row.dots[index], color) end
    end
    if full ~= (row.full == true) then SetFull(row, full) end
end

local function Update(feedback)
    if not read or not owner.active or not (current or frameActive) then return end
    local value = read("player", power)
    UpdateRow(current, value)
    if frameActive then
        UpdateRow(frameRow, value)
        -- Same access gate as the sinks; a reset also stops in-flight flashes
        -- when the target (usually the same frame object) changes identity.
        if frameRow.sinks and Accessible(frameRow) then DotFeedback(frameRow, value, feedback) end
    end
end

local function LayoutDots(row, count, width, height, colors)
    local slot = (width - (count - 1) * DOT_SPACING) / count
    local size = math.max(4, math.min(slot, height * 2))
    row:SetHeight(size)
    row.color = row.color or {}
    row.color[1], row.color[2], row.color[3] = colors.r, colors.g, colors.b
    for index = 1, #row.bars do row.bars[index]:Hide() end
    for index = 1, math.max(count, #row.dots) do
        local dot = row.dots[index]
        if index <= count then
            if not dot then
                dot = MakeDot(row)
                row.dots[index], row.dotSinks[index] = dot, dot.fill
            end
            dot:SetSize(size, size)
            dot:ClearAllPoints()
            dot:SetPoint("LEFT", row, "LEFT", (index - 1) * (slot + DOT_SPACING) + (slot - size) / 2, 0)
            dot.fill:SetMinMaxValues(index - 1, index)
            dot.fill:SetStatusBarColor(colors.r, colors.g, colors.b)
            dot.rim:SetVertexColor(DOT_RIM[1], DOT_RIM[2], DOT_RIM[3], DOT_RIM[4])
            dot.pulse:Stop()
            dot:Show()
        else
            dot:Hide()
        end
    end
    row.sinks, row.full, row.last = row.dotSinks, false, nil
end

-- settings: the table the row's size and place come from: the settings of the MSUF target frame, or the settings
-- view of the plate type of the plate that carries the row.
local function Layout(row, health, count, settings)
    local dots = DotStyle(row) == true
    if row.revision ~= revision or row.count ~= count or row.power ~= power or row.dotStyle ~= dots
        or row.settings ~= settings then
        local key = row.unitFrame and "targetUnitFrameResource" or "targetClassResource"
        local width, height = settings[key .. "Width"], settings[key .. "Height"]
        row:SetSize(width, height)
        row:ClearAllPoints()
        if row.unitFrame then
            row:SetPoint("TOPLEFT", health, "BOTTOMLEFT", 5, settings[key .. "Y"])
        else
            row:SetPoint("TOP", health, "BOTTOM", 0, settings[key .. "Y"])
        end
        local size = (width - (count - 1) * 2) / count
        local colors = PowerBarColor[powerToken] or PowerBarColor.COMBO_POINTS or { r = 1, g = .8, b = 0 }
        row.revision, row.count, row.power, row.dotStyle, row.settings, row.lastValue = revision, count, power, dots, settings, nil
        if dots then return LayoutDots(row, count, width, height, colors) end
        if row.dots then
            for index = 1, #row.dots do row.dots[index]:Hide() end
            row.sinks, row.full, row.last = nil, nil, nil
        end
        for index = 1, math.max(count, #row.bars) do
            local bar = row.bars[index]
            if index <= count then
                if not bar then
                    bar = CreateFrame("StatusBar", nil, row)
                    bar:EnableMouse(false)
                    bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
                    local back = bar:CreateTexture(nil, "BACKGROUND")
                    back:SetAllPoints(bar)
                    back:SetColorTexture(.08, .08, .08, .9)
                    row.bars[index] = bar
                end
                bar:SetSize(size, height)
                bar:ClearAllPoints()
                bar:SetPoint("LEFT", row, "LEFT", (index - 1) * (size + 2), 0)
                bar:SetMinMaxValues(index - 1, index)
                bar:SetStatusBarColor(colors.r, colors.g, colors.b)
                bar:Show()
            else
                bar:Hide()
            end
        end
    end
end

local function MakeRow(parent, unitFrame)
    local row = CreateFrame("Frame", nil, parent)
    row:EnableMouse(false)
    row.bars, row.unitFrame = {}, unitFrame
    if unitFrame and NS.Client.isForever then row.dots, row.dotSinks = {}, {} end
    return row
end

local function HideFrameRow()
    if frameRow and Accessible(frameRow) then
        frameRow:SetAlpha(0)
        ResetDots(frameRow)
    end
    frameActive = nil
end

local function RefreshFrameRow()
    if not Resource.frameEnabled or not power then return HideFrameRow() end
    local target = NS.HostBridge.TargetResourceFrame()
    if not NS.Public(target) or not target or not Accessible(target) then return HideFrameRow() end
    local count = maximum("player", power)
    if not NS.Finite(count) or count <= 0 or count % 1 ~= 0 then return HideFrameRow() end
    if frameRow and not Accessible(frameRow) then return HideFrameRow() end
    local parent = frameRow and frameRow:GetParent()
    local moving = not NS.Public(parent) or parent ~= target
    if NS.InCombat() then
        if moving or frameRow.revision ~= revision or frameRow.power ~= power or frameRow.count ~= count
            or frameRow.dotStyle ~= (DotStyle(frameRow) == true) then
            return HideFrameRow()
        end
    else
        if not frameRow then
            frameRow = MakeRow(target, true)
        elseif moving then
            frameRow:SetParent(target)
            frameRow.revision = nil
        end
        Layout(frameRow, target, count, config)
    end
    frameActive = true
    frameRow:SetAlpha(1)
    frameRow:Show()
end

-- One add-on owned anchor for the selected plate. Its child belongs to
-- ClassPower and keeps the last paint across target changes. Only the anchor
-- moves, within the health bar's native anchor family.
local function ReleaseAnchor()
    if not attached then return end
    if not Accessible(anchor) then
        owner.pendingPlates[attached] = true
        attachedRevision = nil
        return
    end
    anchor:SetAlpha(0)
    attached, attachedHealth, attachedSettings = nil, nil, nil
end

local function AttachShared(uf, health, styled)
    if Resource.targetUF ~= uf then return end
    local settings = styled and PlateConfig(uf)
    if not settings or not settings.targetClassResource or settings.look == Kinds.LOOK_BLIZZARD
        or private.FriendlyNames.IsNameOnly(uf) then
        ReleaseAnchor()
        return
    end
    if attached == uf and attachedHealth == health and attachedSettings == settings and attachedRevision == revision then return end
    ReleaseAnchor()
    if not NS.Public(health) or not health or NS.Safety.IsForbidden(uf) then return end
    if not Accessible(health) or not Accessible(anchor) then
        if NS.InCombat() then owner.pendingPlates[uf] = true end
        return
    end
    if NS.InCombat() then
        local protected = anchor:IsProtected()
        if not NS.Public(protected) or protected ~= false then
            owner.pendingPlates[uf] = true
            return
        end
    end
    anchor:ClearAllPoints()
    anchor:SetParent(health)
    anchor:SetSize(settings.targetClassResourceWidth, settings.targetClassResourceHeight)
    anchor:SetPoint("TOP", health, "BOTTOM", 0, settings.targetClassResourceY)
    setPlate(anchor, settings.targetClassResourceWidth, settings.targetClassResourceHeight)
    attached, attachedHealth, attachedSettings, attachedRevision = uf, health, settings, revision
    anchor:SetAlpha(1)
end

function Resource.Attach(uf, health, styled, skipUpdate)
    if setPlate then
        if Resource.plateEnabled then AttachShared(uf, health, styled) end
        return
    end
    local settings = Resource.plateEnabled and styled and PlateConfig(uf)
    if not settings or not power or not settings.targetClassResource then
        Resource.Restore(uf)
        return
    end
    if Resource.targetUF ~= uf then
        Resource.Restore(uf)
        return
    end
    if not Mutable(uf, health) then return end
    local count = maximum("player", power)
    if not NS.Finite(count) then return end
    if count <= 0 or count % 1 ~= 0 then
        Hide()
        return
    end
    local row = rows[uf]
    if not row then
        row = MakeRow(health, false)
        rows[uf] = row
    end
    if current ~= row then Hide() current, currentUF = row, uf end
    Layout(row, health, count, settings)
    row:SetAlpha(1)
    row:Show()
    if not skipUpdate then Update() end
end

-- The skin has already resolved the plate token and checked the health
-- bar. Target arrows need not be enabled. Only the owned anchor is moved.
local function PaintTargetResource(uf, health, target)
    if not NS.Public(target) then return end
    if target == true then
        Resource.targetUF = uf
        AttachShared(uf, health, true)
    elseif target == false then
        if Resource.targetUF == uf then Resource.targetUF = nil end
        if attached == uf then ReleaseAnchor() end
    end
end

local function SharedSelection()
    if not Resource.plateEnabled then return end
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local uf = NS.Public(plate) and plate and Accessible(plate) and plate.UnitFrame
    if not NS.Public(uf) or not uf or NS.Safety.IsForbidden(uf) then
        Resource.targetUF = nil
        return ReleaseAnchor()
    end
    -- A protected wrapper can deny access even when its health bar is
    -- available to PaintTarget. Do not lose an existing binding on an add.
    if not Accessible(uf) then
        if Resource.targetUF ~= uf then
            Resource.targetUF = nil
            ReleaseAnchor()
        end
        return
    end
    if not private.SkinAllowed(uf) then
        Resource.targetUF = nil
        return ReleaseAnchor()
    end
    Resource.targetUF = uf
    local bars = uf.HealthBarsContainer
    local health = NS.Public(bars) and bars and bars.healthBar
    if not NS.Public(health) or not health then return ReleaseAnchor() end
    local scope = private.PlateScope(uf)
    local settings = scope and Kinds.Views[scope]
    AttachShared(uf, health, settings and settings[Kinds.Side[scope]] == true)
end

function Resource.Selection(added)
    if setPlate then
        if added and (not Resource.plateEnabled or Resource.targetUF ~= nil) then return end
        return SharedSelection()
    end
    if added then
        if not Resource.plateEnabled or Resource.targetUF ~= nil then return end
    else
        Hide()
        RefreshFrameRow()
        Resource.targetUF = nil
    end
    if Resource.plateEnabled then
        local plate = C_NamePlate.GetNamePlateForUnit("target")
        local uf = Accessible(plate) and plate.UnitFrame or nil
        if Accessible(uf) then
            Resource.targetUF = uf
            local bars = uf.HealthBarsContainer
            local health = NS.Public(bars) and bars and bars.healthBar
            if NS.Public(health) and health and private.SkinAllowed(uf) then Resource.Attach(uf, health, true, not added) end
        end
    end
    if not added then Update() end
end

local function FinishRegenFrameRow()
    if not Resource.frameEnabled or NS.InCombat() then return end
    RefreshFrameRow()
    Update()
end

local function OnEvent(_, event, unit, token)
    if event == "UNIT_POWER_UPDATE" and NS.Public(token) and token ~= powerToken then return end
    if event == "UNIT_POWER_UPDATE" or event == "RUNE_POWER_UPDATE" then
        Update(true)
    elseif event == "COMBO_TARGET_CHANGED" then
        -- The points moved to another target: show them without feedback.
        Update()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if NS.InCombat() and not NS.IsCombatLocked() and NS.CombatGate then
            NS.CombatGate.RunOrDefer("nameplates:target-resource", FinishRegenFrameRow, true)
        else
            if NS.CombatGate then NS.CombatGate.Cancel("nameplates:target-resource") end
            RefreshFrameRow()
            Update()
        end
    else
        if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "UNIT_DISPLAYPOWER" or event == "UNIT_MAXPOWER" then
            if not NS.Public(unit) or unit ~= "player" then return end
        end
        Resolve()
        if power then watcher:RegisterUnitEvent("UNIT_POWER_UPDATE", "player") else watcher:UnregisterEvent("UNIT_POWER_UPDATE") end
        Resource.Selection()
    end
end

-- Whether some plate type draws the class resource row under its target plate (its own switch).
local function PlatesShowResource()
    for _, scope in ipairs(Kinds.List) do
        local view = Kinds.Views[scope]
        if Kinds.Skinned[scope] and view[Kinds.Side[scope]] ~= false and view.targetClassResource == true then return true end
    end
    return false
end

function Resource.Configure(module)
    owner, config, revision = module, module.config, (revision or 0) + 1
    Resource.plateEnabled = owner.active and PlatesShowResource()
    setPlate = NS.HostBridge.ClassPowerPlate()
    owner.paintTargetResource = setPlate and Resource.plateEnabled and PaintTargetResource or nil
    if setPlate then
        Resource.targetUF, Resource.frameEnabled, Resource.enabled = nil, false, Resource.plateEnabled
        ReleaseAnchor()
        if Resource.plateEnabled and not anchor then
            anchor = CreateFrame("Frame", nil, UIParent)
            anchor:EnableMouse(false)
            anchor:SetAlpha(0)
        end
        local view = Kinds.Views.enemy
        setPlate(Resource.plateEnabled and anchor or nil, view.targetClassResourceWidth, view.targetClassResourceHeight,
            owner.active and config or nil)
        return
    end
    Resource.frameEnabled = owner.active and config.targetUnitFrameResource == true
    Resource.enabled = Resource.plateEnabled or Resource.frameEnabled
    if watcher then watcher:UnregisterAllEvents() end
    Resource.targetUF = nil
    Hide()
    HideFrameRow()
    if not Resource.enabled then
        if NS.CombatGate then NS.CombatGate.Cancel("nameplates:target-resource") end
        return
    end
    Resolve()
    if not watcher then watcher = CreateFrame("Frame") watcher:SetScript("OnEvent", OnEvent) end
    if power then watcher:RegisterUnitEvent("UNIT_POWER_UPDATE", "player") end
    watcher:RegisterEvent("RUNE_POWER_UPDATE")
    if Resource.frameEnabled then
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
        RefreshFrameRow()
        Update()
    end
    if NS.Client.isForever then watcher:RegisterEvent("COMBO_TARGET_CHANGED") end
    for _, event in ipairs(events) do watcher:RegisterEvent(event) end
    for _, event in ipairs(playerEvents) do watcher:RegisterUnitEvent(event, "player") end
end

function Resource.Restore(uf, removed)
    if setPlate then
        if attached == uf then ReleaseAnchor() end
        if removed and Resource.targetUF == uf then Resource.targetUF = nil end
        return
    end
    local row = rows[uf]
    if row and Accessible(row) then row:SetAlpha(0) end
    if currentUF == uf then current, currentUF = nil, nil end
    if removed and Resource.targetUF == uf then Resource.targetUF = nil end
end
