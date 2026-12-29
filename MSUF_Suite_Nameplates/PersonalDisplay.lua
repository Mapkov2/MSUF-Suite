local _, private = ...
local NS, S = private.NS, private.Suite
local Personal = {}
private.PersonalDisplay = Personal
local Kinds = NS.NameplateKinds

local default, suiteTexture, compact = 1, 2, 3
local flat = "Interface\\Buttons\\WHITE8X8"
local ownEvents = { "ADDON_LOADED", "PLAYER_ENTERING_WORLD", "EDIT_MODE_LAYOUTS_UPDATED", "UNIT_ENTERED_VEHICLE", "UNIT_EXITED_VEHICLE" }
local owner, eventFrame, current
local active, waiting

-- The player's own plate is no plate type: its incoming heals follow the settings of friendly players.
local function HidesIncomingHeals()
    return Kinds.Skinned.friendly and Kinds.Views.friendly.nameplateHideIncomingHeals == true
end

local Available = private.CanAccessContext

local function RestoreBar(saved)
    if not saved or not Available(saved.bar) then return end
    if saved.atlas then
        local texture = saved.bar:GetStatusBarTexture()
        if Available(texture) then texture:SetAtlas(saved.atlas) end
    else
        saved.bar:SetStatusBarTexture(saved.texture)
    end
end

local function PaintBar(saved, bar, texture)
    if saved and (saved.bar ~= bar or not texture) then
        RestoreBar(saved)
        saved = nil
    end
    if not texture or not Available(bar) then return saved end
    local image = bar:GetStatusBarTexture()
    if not Available(image) then return saved end
    local file, atlas = image:GetTexture(), image:GetAtlas()
    if not NS.Public(file) or not NS.Public(atlas) then return saved end
    if not saved or saved.applied and (file ~= saved.applied or atlas) then
        if not file and not atlas then return saved end
        saved = { bar = bar, texture = file, atlas = atlas }
    end
    if file ~= texture or atlas then bar:SetStatusBarTexture(texture) end
    image = bar:GetStatusBarTexture()
    local applied = Available(image) and image:GetTexture()
    saved.applied = NS.Public(applied) and applied or nil
    return saved
end

local function Height(saved, region, height)
    if saved and (not height or saved.region ~= region) then
        if Available(saved.region) then saved.region:SetHeight(saved.height) end
        saved = nil
    end
    if not height or not Available(region) then return saved end
    local native = region:GetHeight()
    if not S.Finite(native) then return saved end
    if not saved or native ~= saved.applied then saved = { region = region, height = native } end
    if native ~= height then region:SetHeight(height) end
    saved.applied = height
    return saved
end

local function AuraButton(button)
    local icon = button:CreateTexture(nil, "ARTWORK")
    S.PrepareIconTexture(icon, true)
    icon:SetAllPoints(button)
    local clock = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    clock:SetAllPoints(button)
    clock:SetDrawBling(false)
    button:SetMouseClickEnabled(false)
    button:SetMouseMotionEnabled(false)
    button:SetIcon(icon)
    button:SetDurationCooldown(clock)
end

local function CreateAuras(parent)
    local frame = CreateFrame("AuraContainer", nil, parent, "CustomAuraContainerTemplate")
    frame:SetEnabled(false)
    frame:SetMouseClickEnabled(false)
    frame:SetMouseMotionEnabled(false)
    NS.Client.RealAurasOnly(frame)
    frame:SetFlowLayoutAnchorPoint("BOTTOMLEFT")
    -- Retail names the flow directions LeftToRight/BottomToTop, WoW Forever Right/Up.
    local flow = AnchorUtil.FlowDirection
    local across, up = flow and (flow.LeftToRight or flow.Right), flow and (flow.BottomToTop or flow.Up)
    if across and up then frame:SetFlowLayoutGrowthDirection(across, up) end
    return { frame = frame, added = {} }
end

local function AuraGroup(auras, key, filter, count, size, index)
    local frame = auras.frame
    if not auras.added[key] then
        if count == 0 then return end
        frame:AddAuraGroup(key, filter, { maxFrameCount = count, initializeFrame = AuraButton })
        auras.added[key] = true
    else
        frame:SetAuraGroupMaxFrameCount(key, count)
    end
    -- Each group is a row of its own, as in the Personal tab's sample.
    frame:SetAuraGroupLayout(key, { elementWidth = size, elementHeight = size, elementSpacing = 3,
        lineSpacing = 3, groupLineSpacing = 3, forceNewLine = true, layoutIndex = index })
end

local function Auras(record, config)
    local mode = config and config.nameplatePersonalAuras or 1
    if mode == 1 then
        if record.auras and Available(record.auras.frame) then record.auras.frame:SetEnabled(false) end
        return
    end
    if NS.Client.AuraBuildBlocked() then
        NS.Client.AfterAuraBuild(Personal, Personal.Refresh)
        return
    end
    local count, size = config.nameplatePersonalAuraCount or 6, config.nameplatePersonalAuraSize or 20
    local auras = record.auras or CreateAuras(record.frame)
    record.auras = auras
    if not Available(auras.frame) then return end
    if mode ~= auras.mode or count ~= auras.count or size ~= auras.size then
        local frame = auras.frame
        frame:SetEnabled(false)
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", record.frame, "TOPLEFT", 0, 5)
        frame:SetSize((size + 3) * count, (size + 3) * 2)
        frame:SetFlowLayoutMaximumLineSize((size + 3) * count)
        AuraGroup(auras, "buffs", "HELPFUL", mode ~= 3 and count or 0, size, 1)
        AuraGroup(auras, "debuffs", "HARMFUL", mode ~= 2 and count or 0, size, 2)
        frame:SetUnit("player")
        auras.mode, auras.count, auras.size = mode, count, size
    end
    auras.frame:SetEnabled(true)
end

local function Apply(record, config)
    local frame = record.frame
    local container = frame.HealthBarsContainer
    local health, power = Available(container) and container.healthBar or nil, frame.PowerBar
    local personal = config and config.nameplatePersonalEnabled ~= false and config or nil
    local style = personal and personal.nameplatePersonalStyle or default
    local texture
    if style == suiteTexture then texture = S.ResolveTexture(config.nameplatePersonalTexture) end
    if style == compact then texture = flat end
    record.healthBar = PaintBar(record.healthBar, health, texture)
    record.powerBar = PaintBar(record.powerBar, power, texture)
    record.healthHeight = Height(record.healthHeight, container, style == compact and 10 or nil)
    record.powerHeight = Height(record.powerHeight, power, style == compact and 5 or nil)
    if Available(health) then
        local hide = config and HidesIncomingHeals()
        if hide or next(record.heals) then private.ExtensionLayout.IncomingHeals(record.heals, health, hide and 0 or 1) end
    end
    Auras(record, personal)
end

function Personal.Refresh()
    local config = active and owner.config or nil
    if NS.InCombat() then
        waiting = true
        eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    waiting = nil
    eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    local frame = config and PersonalResourceDisplayFrame or nil
    if current and current.frame ~= frame then
        if current.auras and Available(current.auras.frame) then current.auras.frame:SetEnabled(false) end
        if Available(current.frame) then Apply(current, nil) end
        current = nil
    end
    if not Available(frame) then return end
    if not current or current.frame ~= frame then current = { frame = frame, heals = {} } end
    Apply(current, config)
end

local function OnEvent(_, event, unit)
    if event == "ADDON_LOADED" and (not NS.Public(unit) or unit ~= "Blizzard_PersonalResourceDisplay") then return end
    if (event == "UNIT_ENTERED_VEHICLE" or event == "UNIT_EXITED_VEHICLE") and (not NS.Public(unit) or unit ~= "player") then return end
    if event == "PLAYER_REGEN_ENABLED" then
        if NS.InCombat() and not NS.IsCombatLocked() and NS.CombatGate then
            NS.CombatGate.RunOrDefer("nameplates:personal-display", Personal.Refresh, true)
            return
        end
        if NS.CombatGate then NS.CombatGate.Cancel("nameplates:personal-display") end
    end
    Personal.Refresh()
end

function Personal.Configure(module)
    owner = module
    local config = module.config
    local styled = config.nameplatePersonalEnabled ~= false
        and ((config.nameplatePersonalStyle or default) ~= default or (config.nameplatePersonalAuras or 1) ~= 1)
    local enabled = module.active and (styled or HidesIncomingHeals())
    if enabled and not active then
        if not eventFrame then
            eventFrame = CreateFrame("Frame")
            eventFrame:SetScript("OnEvent", OnEvent)
        end
        for _, event in ipairs(ownEvents) do eventFrame:RegisterEvent(event) end
    elseif not enabled and active then
        for _, event in ipairs(ownEvents) do eventFrame:UnregisterEvent(event) end
    end
    local wasActive = active
    active = enabled
    if active or wasActive or waiting then Personal.Refresh() end
end

function Personal.Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("nameplates:personal-display") end
    if not active then return end
    active = false
    for _, event in ipairs(ownEvents) do eventFrame:UnregisterEvent(event) end
    Personal.Refresh()
end
