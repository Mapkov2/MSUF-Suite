local _, private = ...
local NS, Selection = private.NS, private.Selection
local Public, IsForbidden = NS.Public, NS.Safety.IsForbidden
local IsSecret = NS.IsSecret or function(value) return not Public(value) end
local healthStates, spareHealth

local CLASSIC_HEALTH = "Interface\\TargetingFrame\\UI-TargetingFrame-BarFill"
local CLASSIC_BACKGROUND = "Interface\\Tooltips\\Nameplate-Border"
local CAST_BACKGROUND = "ui-castingbar-background"
local CLASSIC_CAST_FILL = "Interface\\TargetingFrame\\UI-StatusBar"
-- Reuse the native regions. Only layout resets and cast fill changes need
-- a write during play. Progress events and OnUpdate stay with Blizzard.
local function Accessible(region)
    local check = region.CanBeAccessedInContext
    if IsSecret(check) then return false end
    if not check then return true end
    local allowed = check(region)
    return not IsSecret(allowed) and allowed == true
end

local function Writable(region)
    if IsSecret(region) or not region or IsForbidden(region) then return false end
    local check = region.CanBeAccessedInContext
    if IsSecret(check) then return false end
    if not check then return true end
    local allowed = check(region)
    return not IsSecret(allowed) and allowed == true
end

local function SetAsset(region, path, keepSlice)
    local ok = region:SetTexture(path)
    if not NS.Public(ok) or ok == false then return false end
    if not keepSlice then region:ClearTextureSlice() end
    return true
end

local function PaintHealthBackground(back, state, path, classic, reset)
    if not Writable(back) then return false end
    if path then
        if not SetAsset(back, path) then return false end
        back:SetTexCoord(0, 1, 0, 1)
        back:SetDrawLayer("BACKGROUND")
        back:SetVertexColor(.16, .16, .16)
    elseif classic then
        if not SetAsset(back, CLASSIC_BACKGROUND, true) then return false end
        back:SetTexCoord(0, 1, .5, 1)
        back:SetTextureSliceMargins(0, 0, 0, 0)
        back:SetDrawLayer("ARTWORK", 1)
        back:SetVertexColor(1, 1, 1)
    else
        back:SetAtlas("UI-HUD-CoolDownManager-Bar-BG")
        back:SetTexCoord(0, 1, 0, 1)
        back:SetDrawLayer("BACKGROUND")
        back:SetVertexColor(1, 1, 1)
    end
    local fit = path ~= nil and not classic
    if fit ~= (state.backFitted == true) or fit and reset then NS.NameplateStyle.FitModernHealthBackground(back, fit) end
    state.back, state.backFitted = path, fit
    return true
end

local function ApplyHealth(uf, health, reset, healthFill, healthBack)
    local state = healthStates[uf]
    if not state and not (healthFill or healthBack) then return true end
    if state and not reset and state.fill == healthFill and state.back == healthBack then return true end
    if not NS.Public(health) then return false end
    if not health then return true end
    if not Writable(health) then return false end
    local classic = NamePlateSetupOptions.useClassicHealthBar
    if not NS.Public(classic) then return false end
    if not state then
        state = spareHealth[uf]
        if state then spareHealth[uf] = nil else state = {} end
        healthStates[uf] = state
    end
    local complete = true
    local fill, back = health.barTexture, health.bgTexture
    if not NS.Public(fill) or not NS.Public(back) then return false end
    if fill and (state.fill ~= healthFill or reset and healthFill) then
        if not Writable(fill) then
            complete = false
        elseif healthFill then
            complete = SetAsset(fill, healthFill)
            if complete then state.fill = healthFill end
        elseif classic then
            complete = SetAsset(fill, CLASSIC_HEALTH, true)
            if complete then state.fill = nil end
        else
            fill:SetAtlas("UI-HUD-CoolDownManager-Bar")
            state.fill = nil
        end
    end
    if back and (state.back ~= healthBack or reset and healthBack) then
        if PaintHealthBackground(back, state, healthBack, classic, reset) then
            if not healthBack then Selection.RepaintBackground(health) end
        else
            complete = false
        end
    end
    if not (state.fill or state.back) then
        healthStates[uf] = nil
        state.backFitted = nil
        spareHealth[uf] = state
    end
    return complete
end

local function ApplyCastBarColor(cast, state)
    local kind, colors = cast.barType, state.look.colors
    local known = NS.Public(kind)
    local value, color = state.notInterruptible, nil
    if state.interrupted or known and kind == "interrupted" then
        color = colors.interrupted
    elseif not state.full or NS.Public(value) and value == nil then
        local unit = cast.unit
        if known then
            value = kind == "uninterruptable"
        elseif not state.full and NS.Public(unit) and unit then
            local raw = select(8, UnitCastingInfo(unit))
            if NS.Public(raw) and raw == nil then raw = select(7, UnitChannelInfo(unit)) end
            if not NS.Public(raw) or raw ~= nil then value = raw end
        end
        state.notInterruptible = value
    end
    if not color and NS.Public(value) then
        color = value == true and colors.uninterruptable or colors.standard
    end
    -- Blizzard's progress and fade both draw the fill through the status bar.
    -- Set its color even when the new texture region cannot be accessed yet.
    if color then
        cast:SetStatusBarColor(color[1], color[2], color[3], 1)
    else
        local normal, locked = colors.standard, colors.uninterruptable
        local Evaluate = C_CurveUtil.EvaluateColorValueFromBoolean
        cast:SetStatusBarColor(Evaluate(value, locked[1], normal[1]), Evaluate(value, locked[2], normal[2]),
            Evaluate(value, locked[3], normal[3]), 1)
    end
    return color, value
end

local function ColorObjects(look)
    if not look.object then
        look.object = CreateColor(unpack(look.colors.standard))
        look.lockedObject = CreateColor(unpack(look.colors.uninterruptable))
    end
    return look.object, look.lockedObject
end

function private.BindPlateTextureRegions(valueHealthStates, valueSpareHealth)
    healthStates, spareHealth = valueHealthStates, valueSpareHealth
    return Accessible, ApplyCastBarColor, ApplyHealth, CAST_BACKGROUND,
        CLASSIC_CAST_FILL, ColorObjects, SetAsset, Writable
end
