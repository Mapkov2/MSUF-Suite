local _, private = ...
-- The nameplate skin's listeners that need no plate internals (Skin.lua binds
-- them): the plate hook registry, spell and talent changes that reconfigure
-- the aura colors, the aura display and the range checks, Blizzard Edit Mode,
-- and the aggro highlight's threat routing.
local NS, S = private.NS, private.Suite
local IsForbidden, Public, type = NS.Safety.IsForbidden, S.Public, type
local AuraColors, AuraDisplay = private.AuraColors, private.AuraDisplay
local Extensions, Selection = private.Extensions, private.Selection
local suppressed = private.SkinScopes.suppressed
local Listeners = {}
private.SkinListeners = Listeners
local module, listen, repaint, plain

------------------------------------------------------------------ plate hooks
-- Blizzard copies NamePlateUnitFrameMixin's methods into each unit frame it
-- creates (BaseNamePlateUnitFrameTemplate, mixin="NamePlateUnitFrameMixin")
-- and NamePlateDriverFrame pools those frames for the session. A hook on the
-- mixin reaches the frames created after it; a frame that still holds the
-- unhooked method gets a hook of its own when the Suite meets it (CoverPlate).
local plateHooks = {}
local coveredHooks, ownMethods = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
Listeners.plateHooks, Listeners.coveredHooks = plateHooks, coveredHooks

-- Skin.lua calls it when coveredHooks[uf] ~= #plateHooks.
function Listeners.CoverPlate(uf)
    local count = #plateHooks
    local own = ownMethods[uf] or {}
    ownMethods[uf] = own
    for i = (coveredHooks[uf] or 0) + 1, count do
        local hook = plateHooks[i]
        -- Hooked once, a frame holds its own wrapper, not the mixin's: later hooks of that method go on it too.
        if own[hook.method] or uf[hook.method] == hook.original then
            own[hook.method] = true
            hooksecurefunc(uf, hook.method, hook.callback)
        end
    end
    coveredHooks[uf] = count
end

-- Once per method and session (a secure hook cannot be removed). The shown
-- plates are covered by the plate pass (Skin.lua ApplyPlate) that follows every hook.
function private.HookPlates(method, callback)
    plateHooks[#plateHooks + 1] = { method = method, original = NamePlateUnitFrameMixin[method], callback = callback }
    hooksecurefunc(NamePlateUnitFrameMixin, method, callback)
end

local AURA_CONFIG_EVENTS = { "SPELLS_CHANGED", "TRAIT_CONFIG_UPDATED", "ACTIVE_PLAYER_SPECIALIZATION_CHANGED",
    "COOLDOWN_VIEWER_DATA_LOADED", "COOLDOWN_VIEWER_TABLE_HOTFIXED", "COOLDOWN_VIEWER_SPELL_OVERRIDE_UPDATED" }

local Safe = private.CanAccess

local function OnAuraSpellsChanged(owner)
    if Extensions.usesRange then Extensions.RangeSpellChanged() end
    if not owner.auraSpellsListening then return end
    local colorsChanged = AuraColors.Configure(owner.config, true)
    local displayChanged = AuraDisplay.Configure(owner.config, true)
    if colorsChanged ~= false or displayChanged ~= false then repaint(owner) end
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
    if suppressed[uf] or plain[uf] then return end -- a names-only player shows no highlight (Names.PaintPlain)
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

local classificationUnits
local function ClassificationChanged(owner, event, unit)
    if not Public(unit) then return end
    if unit == "target" then return Extensions.RefreshMarkers(owner, event, unit) end
    return owner.unitEvents(owner, event, unit)
end

-- Keep one classification listener while the skin switches between scoped and plain handlers.
function Listeners.Classification(owner, options)
    local targets = Extensions.objectives == true
    if owner.unitEvents and owner.classificationTargets == targets then return end
    local event = "UNIT_CLASSIFICATION_CHANGED"
    if owner.unitEvents then owner.context:RemoveEvent(event) end
    if targets and not classificationUnits then
        classificationUnits = { unpack(S.NameplateUnits) }
        classificationUnits[#classificationUnits + 1] = "target"
    end
    owner.classificationTargets = targets
    owner.context:Event(event, ClassificationChanged, options, targets and classificationUnits or S.NameplateUnits)
end

-- Unit events reach Lua for the plate tokens only (Status.lua and CastTime.lua do the same): raid, party, boss
-- and mouseover deliveries never do. The aggro route also reads player (own threat on SITUATION) and target/focus.
local AGGRO_EVENTS = { UNIT_THREAT_SITUATION_UPDATE = true, UNIT_THREAT_LIST_UPDATE = true, UNIT_FLAGS = true }
local aggroSitUnits, aggroTargetUnits
function Listeners.EventUnits(event, aggro)
    local units = S.NameplateUnits
    if not aggro or not AGGRO_EVENTS[event] then return units end
    if event == "UNIT_THREAT_SITUATION_UPDATE" then
        if not aggroSitUnits then
            aggroSitUnits = { unpack(units) }
            aggroSitUnits[#aggroSitUnits + 1] = "player"
            aggroSitUnits[#aggroSitUnits + 1] = "target"
            aggroSitUnits[#aggroSitUnits + 1] = "focus"
        end
        return aggroSitUnits
    end
    if not aggroTargetUnits then
        aggroTargetUnits = { unpack(units) }
        aggroTargetUnits[#aggroTargetUnits + 1] = "target"
        aggroTargetUnits[#aggroTargetUnits + 1] = "focus"
    end
    return aggroTargetUnits
end

local UNIT_EVENTS = { "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE",
    "UNIT_FACTION", "UNIT_FLAGS", "UNIT_LEVEL", "UNIT_DISPLAYPOWER" }
function Listeners.ConfigureUnitEvents(module, handler, options)
    Listeners.Classification(module, options)
    local neutral, aggro, prevAggro = Extensions.NeutralHandler(module.config), Selection.aggroEnabled, module.aggroEvents
    if handler == module.unitEvents and neutral == module.neutralHandler and aggro == prevAggro then return end
    local aggroFlipped = prevAggro ~= nil and aggro ~= prevAggro
    module.unitEvents, module.neutralHandler, module.aggroEvents = handler, neutral, aggro
    for _, event in ipairs(UNIT_EVENTS) do
        local callback, isAggro = handler, false
        if event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_FLAGS" then
            callback, isAggro = aggro and Listeners.OnHighlightThreat or neutral or handler, true
        elseif event == "UNIT_THREAT_SITUATION_UPDATE" then
            callback, isAggro = aggro and Listeners.OnHighlightThreat or handler, true
        end
        if aggroFlipped and isAggro then module.context:RemoveEvent(event) end
        module.context:Event(event, callback, options, Listeners.EventUnits(event, aggro))
    end
end

-- owner: the nameplate module; on(owner, event, callback) listens in combat
-- too; repaintColors(owner) repaints the aura colors of the shown plates.
function Listeners.Bind(owner, on, repaintColors)
    module, listen, repaint, plain = owner, on, repaintColors, private.FriendlyNames.plain
end
