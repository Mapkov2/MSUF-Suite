local _, P = ...
local S, NS = P.Suite, P.NS
local Pet = {}
P.PetExperienceBar = Pet
local IN_COMBAT = { inCombat = true }
local PET = S.Text("Pet")
local Compact = P.ExperienceBarText.Compact
local min, max = math.min, math.max

-- A separate host keeps the pet visible when the player's track is capped,
-- fading, or temporarily covered by the flight timer.
local function Create(owner)
    local host = S.CreateFrame("Frame", nil, owner.previewParent and owner.host or UIParent)
    if not owner.previewParent then
        host:AddRoleset("statusBars")
        host:SetFrameStrata("MEDIUM")
    end
    host:EnableMouse(false)
    local background = S.CreateTexture(host, nil, "BACKGROUND")
    background:SetAllPoints()
    local fill = S.CreateTexture(host, nil, "ARTWORK")
    fill:SetPoint("LEFT")
    local text = S.CreateFontString(host, nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    text:SetWordWrap(false)
    owner.petXP = { host = host, background = background, fill = fill, text = text }
    return owner.petXP
end

local function Layout(owner)
    local c, bar = owner.config, owner.petXP or Create(owner)
    local host = bar.host
    host:SetSize(c.petWidth, c.petHeight)
    if owner.previewParent then
        bar.offset = P.ExperienceBarText.VerticalOverflow(owner) + 8
        host:ClearAllPoints()
        host:SetPoint("TOP", owner.host, "BOTTOM", 0, -bar.offset)
    else
        bar.x, bar.y, bar.point, bar.frameAnchor, bar.scale = c.petX, c.petY, c.petPoint, c.petFrameAnchor, c.scale
        S.PlaceHost(host, bar, "TOP")
        S.ApplyOwnedLayer(host, c.layer)
    end
    bar.background:SetTexture(owner.appliedBackground)
    bar.background:SetVertexColor(.07, .09, .12, c.trackOpacity / 100)
    bar.fill:SetTexture(owner.appliedTexture)
    bar.fill:SetVertexColor(S.RGB(c.petColor))
    S.QoLShapeBar("hud", host, bar.fill, bar.background)
    bar.text:SetShown(c.petText)
    if c.petText then
        S.SetStyledFont(bar.text, S.GlobalFontPath(), min(12, max(8, c.petHeight - 4)), "OUTLINE")
        bar.text:SetWidth(c.petWidth - 4)
    end
    bar.current = nil
end

local function Paint(owner, current, maximum)
    local bar, c = owner.petXP, owner.config
    current = min(current, maximum)
    if bar.current ~= current or bar.maximum ~= maximum then
        bar.current, bar.maximum = current, maximum
        bar.fill:SetShown(current > 0)
        if current > 0 then bar.fill:SetSize(c.petWidth * (current / maximum), c.petHeight) end
        if c.petText then
            local values = Compact(current) .. " / " .. Compact(maximum)
            bar.text:SetText(PET .. "  " .. values)
            if bar.text:IsTruncated() then
                bar.text:SetText(values)
                if bar.text:IsTruncated() then bar.text:SetFormattedText("%.0f%%", current / maximum * 100) end
            end
        end
    end
    if not bar.host:IsShown() then bar.host:Show() end
end

-- Blizzard_StatusTrackingBar/PetExpBar and PaperDollFrame_SetPetLevel use
-- GetPetExperience, with a positive next-level requirement for a leveling pet.
local function Read()
    if type(GetPetExperience) ~= "function" or type(HasPetUI) ~= "function" then return end
    local exists = UnitExists("pet")
    if not S.Public(exists) or not exists then return end
    local hasUI = HasPetUI()
    if not S.Public(hasUI) or not hasUI then return end
    local current, maximum = GetPetExperience()
    if S.Finite(current) and S.Finite(maximum) and current >= 0 and maximum > 0 then
        return current, maximum
    end
end

local function Update(owner)
    local current, maximum = Read()
    owner.petSample = nil
    if current then
        Paint(owner, current, maximum)
    elseif S.editMode then
        owner.petSample = true
        Paint(owner, 680, 1000)
    else
        owner.petXP.host:Hide()
    end
end

function Pet.Disable(owner)
    if owner.petXP then owner.petXP.host:Hide() end
    owner.petListening, owner.petSample = nil, nil
end

function Pet.Refresh(owner)
    local context = owner.context
    if not owner.config.showPetXP then
        if owner.petListening then
            context:RemoveEvent("UNIT_PET")
            context:RemoveEvent("UNIT_PET_EXPERIENCE")
            context:RemoveEvent("UNIT_LEVEL")
            Pet.Disable(owner)
        end
        return
    end
    if not owner.petListening then
        context:Event("UNIT_PET", Update, IN_COMBAT, "player")
        context:Event("UNIT_PET_EXPERIENCE", Update, IN_COMBAT)
        context:Event("UNIT_LEVEL", Update, IN_COMBAT, "pet")
        owner.petListening = true
    end
    Layout(owner)
    Update(owner)
end

function Pet.Preview(view, sample)
    if view.config.showPetXP then
        Layout(view)
        Paint(view, sample.xp * 10, 1000)
    elseif view.petXP then
        view.petXP.host:Hide()
    end
end

function Pet.RegisterMover(owner)
    S.RegisterOwnedMover("xpBar", "petXP", {
        label = "Pet XP bar", order = 631,
        getFrame = function() return owner.petXP and owner.petXP.host end,
        visible = function() return owner.config.showPetXP == true end,
        xKey = "petX", yKey = "petY", pointKey = "petPoint",
        point = function() return NS.AnchorPoints[owner.config.petPoint] or "TOP" end,
        sizeKeys = { "petWidth", "petHeight" },
    })
end
