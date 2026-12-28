local _, Suite = ...
-- The installer's UI scale through the host bridge: host API v1's
-- ApplyUIScaleProfile when MSUF has it, else MSUF's own scale settings and
-- appliers (the legacy path). Split from HostBridge.lua by responsibility.
local HostBridge = Suite.HostBridge
local CoreAPI = HostBridge.CoreAPI

local function HasGlobalScaleSetter()
    return type(_G.MSUF_SetGlobalUiScale) == "function"
end

-- The legacy path: MSUF's own scale settings and appliers, written in the
-- order MSUF applies them.
local function LegacyScaleReady(spec)
    local db = HostBridge.CurrentFramePreview()
    if not db or type(db.general) ~= "table" then
        return false, "MSUF scale settings unavailable"
    end
    if type(_G.MSUF_ResetGlobalUiScale) ~= "function"
        or type(_G.MSUF_ApplyMsufScale) ~= "function" then
        return false, "MSUF scale controls unavailable"
    end
    if spec.global and not HasGlobalScaleSetter() then
        return false, "MSUF UI scale control unavailable"
    end
    return true
end

local function LegacyApplyScale(spec)
    local general = _G.MSUF_DB.general
    local msufScale = spec.msufScale or 1
    general.msufUiScale = msufScale
    general.uiScale = nil
    _G.MSUF_ApplyMsufScale(msufScale)
    _G.MSUF_ResetGlobalUiScale(true)
    local global = spec.global
    if not global then return true end
    general.UIScale = type(general.UIScale) == "table" and general.UIScale or {}
    general.UIScale.Enabled = true
    general.UIScale.Scale = global.scale
    general.globalUiScalePreset = global.preset
    general.globalUiScaleValue = global.scale
    _G.MSUF_SetGlobalUiScale(global.scale, true)
    return true
end

-- MSUF's scale settings before a legacy apply. Should one of MSUF's
-- appliers raise partway, the settings go back together with the scale they
-- describe, so a refused install leaves MSUF as it was (the Modern install
-- keeps MSUF's own profile, nothing deletes these writes there). These are
-- the fields host API v1 saves for the same rollback (HOST_API_SPEC F): the
-- Suite's own writes plus disableScaling, which MSUF's scale owner writes
-- itself, and the UIScale table, which keeps its identity (MSUF may hold
-- it) and gets its saved contents back.
local SCALE_KEYS = { "msufUiScale", "uiScale", "globalUiScalePreset", "globalUiScaleValue", "disableScaling" }

local function SaveScale(general)
    local saved = { fields = {}, uiScale = general.UIScale }
    for index = 1, #SCALE_KEYS do saved.fields[SCALE_KEYS[index]] = general[SCALE_KEYS[index]] end
    if type(saved.uiScale) == "table" then
        local contents = {}
        for key, value in pairs(saved.uiScale) do contents[key] = value end
        saved.contents = contents
    end
    return saved
end

local function PutScaleBack(general, saved)
    for index = 1, #SCALE_KEYS do general[SCALE_KEYS[index]] = saved.fields[SCALE_KEYS[index]] end
    local ui = saved.uiScale
    general.UIScale = ui
    if type(ui) ~= "table" then return end
    local contents = saved.contents
    for key in pairs(ui) do
        if contents[key] == nil then ui[key] = nil end
    end
    for key, value in pairs(contents) do ui[key] = value end
end

local function ReapplyFrameScale(saved)
    _G.MSUF_ApplyMsufScale(tonumber(saved.fields.msufUiScale) or tonumber(saved.fields.uiScale) or 1)
end

local function ReapplyGlobalScale(saved)
    local ui, apply = saved.contents, HostBridge.Profiles.ApplyCurrentProfileGlobalUiScale
    if apply then
        apply()
    elseif ui and ui.Enabled == true and Suite.Finite(ui.Scale) and HasGlobalScaleSetter() then
        _G.MSUF_SetGlobalUiScale(ui.Scale, true)
    else
        _G.MSUF_ResetGlobalUiScale(true)
    end
end

-- The saved settings, the scale they describe through MSUF's appliers (its
-- profile re-applier where MSUF has it), then the settings once more, as an
-- applier writes them itself. Each step runs on its own: one that raises is
-- reported and the next still runs, so the settings always end as saved.
local function RestoreLegacyScale(general, saved)
    Suite.Dispatch(PutScaleBack, general, saved)
    Suite.Dispatch(ReapplyFrameScale, saved)
    Suite.Dispatch(ReapplyGlobalScale, saved)
    Suite.Dispatch(PutScaleBack, general, saved)
end

local function LegacyApplyAtomic(spec)
    local general = _G.MSUF_DB.general
    local saved = SaveScale(general)
    if Suite.Dispatch(Suite.Finish, LegacyApplyScale, spec) then return true end
    RestoreLegacyScale(general, saved)
    return false
end

-- The scale ranges MSUF accepts, both bounds inclusive: host API v1
-- ApplyUIScaleProfile refuses anything outside them as "invalid" (the clamps
-- of MSUF's ApplyMsufScale and SetGlobalUiScale). Checked here for both
-- paths, so a refusal comes before the installer commits anything.
local MSUF_SCALE_MIN, MSUF_SCALE_MAX = 0.25, 2.0
local GLOBAL_SCALE_MIN, GLOBAL_SCALE_MAX = 0.3, 1.5

local function InRange(value, minimum, maximum)
    return Suite.Finite(value) and value >= minimum and value <= maximum
end

-- Older hosts leave the projection at UIParent's current scale.
function HostBridge.BlizzardScale()
    local api = CoreAPI()
    local get = api and api.GetBlizzardUiScale
    if type(get) == "function" then return get() end
end

-- The active profile's own frame scale, read and clamped as MSUF reads it.
function HostBridge.SavedFrameScale()
    local db = HostBridge.CurrentFramePreview()
    local general = db and type(db.general) == "table" and db.general or {}
    local scale = tonumber(general.msufUiScale) or tonumber(general.uiScale) or 1
    return math.max(MSUF_SCALE_MIN, math.min(MSUF_SCALE_MAX, scale))
end

-- A spec both paths can apply: scales MSUF accepts, a known preset.
local function ValidSpec(spec)
    if type(spec) ~= "table" then return false end
    local msufScale = spec.msufScale
    if msufScale ~= nil and not InRange(msufScale, MSUF_SCALE_MIN, MSUF_SCALE_MAX) then return false end
    local global = spec.global
    if global == nil then return true end
    return type(global) == "table" and (global.preset == "pixel" or global.preset == "custom")
        and InRange(global.scale, GLOBAL_SCALE_MIN, GLOBAL_SCALE_MAX)
end

-- The installer can preview the active scale without building a write specification.
function HostBridge.CurrentGlobalScale()
    local db = HostBridge.CurrentFrameProfile()
    local general = type(db) == "table" and db.general
    local ui = type(general) == "table" and general.UIScale
    if type(ui) ~= "table" or ui.Enabled ~= true or not InRange(ui.Scale, GLOBAL_SCALE_MIN, GLOBAL_SCALE_MAX) then return nil end
    return ui.Scale, general.globalUiScalePreset == "pixel" and "pixel" or "custom"
end

-- The v1 host's refusals in the installer's words (host API v1: "combat",
-- "unavailable", "invalid"; a refusal writes nothing).
local HOST_REFUSALS = {
    combat = "Finish combat first.",
    unavailable = "MSUF scale controls unavailable",
    invalid = "MSUF refused this UI scale",
}

-- Whether a scale profile can be applied now (spec as for ApplyScale), the
-- same answer on both paths, so a caller can check before it commits
-- anything. The v1 setter answers only by applying, and it refuses as
-- "unavailable" exactly when MSUF's scale settings or appliers are missing,
-- which is the legacy check, and "invalid" outside MSUF's ranges (above).
function HostBridge.ScaleReady(spec)
    if not ValidSpec(spec) then return false, HOST_REFUSALS.invalid end
    return LegacyScaleReady(spec)
end

-- spec = { msufScale = number (default 1), global = nil | { preset = "pixel"|"custom", scale = number } }
-- Returns ok, reason (the installer's English status text). The legacy
-- path puts MSUF's settings back when an applier raises; with v1 the host's
-- setter owns its writes and their rollback.
function HostBridge.ApplyScale(spec)
    -- Combat refuses from PLAYER_REGEN_DISABLED on, before InCombatLockdown()
    -- turns true: the v1 host's own answer, kept for the legacy path too.
    if Suite.InCombat() then return false, HOST_REFUSALS.combat end
    local ready, why = HostBridge.ScaleReady(spec)
    if not ready then return false, why end
    local api = CoreAPI()
    if not api then
        if LegacyApplyAtomic(spec) then return true end
        return false, HOST_REFUSALS.invalid
    end
    local ok, reason = api.ApplyUIScaleProfile(spec)
    if ok then return true end
    return false, HOST_REFUSALS[reason] or HOST_REFUSALS.invalid
end
