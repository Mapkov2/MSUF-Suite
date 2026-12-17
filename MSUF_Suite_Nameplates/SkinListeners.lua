local _, private = ...
-- The nameplate skin's listeners that need no plate internals (Skin.lua binds
-- them): spell and talent changes that reconfigure the aura colors, the aura
-- display and the range checks, Blizzard Edit Mode, and the aggro highlight's
-- threat routing.
local NS, S = private.NS, private.Suite
local IsForbidden, Public, type = NS.Safety.IsForbidden, S.Public, type
local AuraColors, AuraDisplay = private.AuraColors, private.AuraDisplay
local Extensions, Selection = private.Extensions, private.Selection
local suppressed = private.SkinScopes.suppressed
local Listeners = {}
private.SkinListeners = Listeners
local module, listen, repaint

local AURA_CONFIG_EVENTS = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
    "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_TABLE_HOTFIXED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

local function Safe(frame)
    return frame and not IsForbidden(frame)
end

local function OnAuraSpellsChanged(owner)
    if Extensions.usesRange then Extensions.RangeSpellChanged() end
    if not owner.auraSpellsListening then return end
    AuraColors.Configure(owner.config, true)
    AuraDisplay.Configure(owner.config, true)
    repaint(owner)
end

-- Blizzard's Edit Mode feeds aura containers sample auras: on 12.1.0 the DoT
-- colors hide while it is open (AuraColors.SetEditMode).
local function OnEditModeEnter()
    AuraDisplay.SetEditMode(true)
    AuraColors.SetEditMode(true)
    repaint(module)
end
local function OnEditModeExit()
    AuraDisplay.SetEditMode(false)
    AuraColors.SetEditMode(false)
    repaint(module)
end

-- Spell and talent events while aura colors, the aura display or the range
-- checks need them; Edit Mode while aura colors or the aura display are on.
function Listeners.Sync(owner, auraListeners)
    for _, event in ipairs(AURA_CONFIG_EVENTS) do
        if auraListeners or Extensions.usesRange and (event == "SPELLS_CHANGED" or event == "TRAIT_CONFIG_UPDATED"
            or event == "ACTIVE_PLAYER_SPECIALIZATION_CHANGED") then
            listen(owner, event, OnAuraSpellsChanged)
        elseif owner.auraSpellsListening or owner.rangeSpellsListening then
            owner.context:RemoveEvent(event)
        end
    end
    owner.rangeSpellsListening = Extensions.usesRange
    if auraListeners then
        owner.context:Callback("EditMode.Enter", OnEditModeEnter)
        owner.context:Callback("EditMode.Exit", OnEditModeExit)
        -- Reconcile Edit Mode state in case it changed while the module was off.
        AuraColors.SetEditMode(EditModeManagerFrame:IsEditModeActive(), false)
        AuraDisplay.SetEditMode(EditModeManagerFrame:IsEditModeActive())
        owner.auraSpellsListening = true
    elseif owner.auraSpellsListening then
        owner.context:RemoveCallback("EditMode.Enter")
        owner.context:RemoveCallback("EditMode.Exit")
        owner.auraSpellsListening = nil
    end
end

function Listeners.RefreshAggro(owner, unit, uf, health)
    if not Public(unit) or type(unit) ~= "string" then return end
    if not uf then
        uf = owner.activeUnits[unit]
        if not uf and (unit == "target" or unit == "focus") then
            local plate = C_NamePlate.GetNamePlateForUnit(unit)
            uf = Safe(plate) and plate.UnitFrame
            if not Safe(uf) then return end
            unit = uf.unit
            if not Public(unit) or type(unit) ~= "string" then return end
        elseif not Safe(uf) then
            return
        end
    end
    if suppressed[uf] then return end
    if not health then
        health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
        if not Safe(health) then return end
    end
    if private.Threat.healthEvents then private.Threat.HealthChanged(uf, unit) end
    Selection.ThreatChanged(health, unit)
end
local RefreshAggro = Listeners.RefreshAggro

-- The threat and flag events while the aggro highlight is on: the skin's own
-- unit handler first, then the highlight of the plate (of target and focus
-- when the player's own threat changed).
function Listeners.OnHighlightThreat(owner, event, unit)
    if not Public(unit) or type(unit) ~= "string" then return end
    local neutralEvent = event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_FLAGS"
    local handler = neutralEvent and owner.neutralHandler or owner.unitEvents
    local uf, health = handler(owner, event, unit)
    if event == "UNIT_THREAT_SITUATION_UPDATE" and unit == "player" then
        RefreshAggro(owner, "target")
        RefreshAggro(owner, "focus")
        return
    end
    if not uf and unit ~= "target" and unit ~= "focus" and not owner.activeUnits[unit] then return end
    RefreshAggro(owner, unit, uf, health)
end

-- owner: the nameplate module; on(owner, event, callback) listens in combat
-- too; repaintColors(owner) repaints the aura colors of the shown plates.
function Listeners.Bind(owner, on, repaintColors)
    module, listen, repaint = owner, on, repaintColors
end
