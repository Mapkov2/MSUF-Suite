local _, P = ...
-- What the nameplate sample is right now (DECISIONS.md "True preview",
-- "Outline"): the default sample is the composite of every part that is ON,
-- drawn as the game draws it, on a plate that is NOT the target (so the plain
-- border shows). Mutually exclusive states resolve from the selected part
-- (Border: not the target; Cast shield: uninterruptible; Quest marker: the
-- quest type ...); the Sample menu's switches set a state explicitly.
--
-- Two readings:
--   State.Get(ui, key)    the plate's state: target, focus, aggro, mouseover,
--                         uninterruptible, interrupted, ooc (out of combat),
--                         quest, execute. Selection first, then the Sample
--                         menu (true/false), then the default (off).
--   State.Shown(ui, key)  "~= false": whether the composite draws a part that
--                         belongs to a state (target arrows, class resource,
--                         focus diamond, raid mark): on in the default sample,
--                         off only when the Sample menu turned it off.
--   State.Refresh(ui)     after a selection change: the overrides of the
--                         selected part. True when they changed (repaint).
--   State.Release(ui)     a chosen sample: the selected part's overrides
--                         stop until the selection moves on.
-- It also names the plate type a sample draws as and reads its settings
-- (State.Setting and the views below). Nothing here runs per frame.
local State = {}
P.NameplatesPreviewState = State
local ID = "nameplates"
local Kinds, Style = P.Suite.NameplateKinds, P.Suite.NameplateStyle

-- The states a selected part needs to be drawn as the game draws it.
local NOT_TARGET = { target = false, focus = false, aggro = false, mouseover = false }
local MOUSEOVER = { mouseover = true, target = false, focus = false }
local BY_PART = {
    border = NOT_TARGET, backdrop = NOT_TARGET,
    targetBorder = { target = true }, targetScale = { target = true }, target = { target = true },
    focusBorder = { focus = true, target = false },
    mouseoverBorder = MOUSEOVER, mouseoverTexture = MOUSEOVER, mouseoverGlow = MOUSEOVER,
    mouseoverPattern = MOUSEOVER, mouseoverExtras = MOUSEOVER, mouseoverMarker = MOUSEOVER,
    aggroBorder = { aggro = true, target = false, focus = false },
    threatFlash = { aggro = true }, threatHighlight = { aggro = true },
    classResource = { target = true },
    focusMarker = { focus = true },
    castShield = { uninterruptible = true, interrupted = false },
    castIcon = { uninterruptible = false, interrupted = false },
    questMarker = { quest = true },
    threshold = { execute = true },
    Tracked = { target = true },
}
State.BY_PART = BY_PART

local HIGHLIGHT = { target = "target", focus = "focus", aggro = "aggro", mouseover = "mouseover" }

local EXPLICIT = {
    target = function(ui) return ui.targetSample == true end,
    focus = function(ui) return ui.focusSample == true end,
    aggro = function(ui) return ui.aggroSample == true or ui.statusSample == "Aggro" end,
    mouseover = function(ui) return ui.mouseoverSample == true or ui.hoverHealth == true end,
    uninterruptible = function(ui) return ui.uninterruptible == true or ui.castSample == "CastShield" end,
    interrupted = function(ui) return ui.interruptedSample == true end,
    ooc = function(ui) return ui.opacitySample == true end,
    quest = function(ui) return ui.questSample == true end,
    execute = function() return false end,
}

function State.Get(ui, key)
    -- Only a table overrides (the selected part); the compare plates store
    -- false and keep their own facts.
    local override = ui.stateOverride
    if type(override) == "table" and override[key] ~= nil then return override[key] end
    if HIGHLIGHT[key] and ui.highlightSample == key then return true end
    return EXPLICIT[key](ui) == true
end

local COMPOSITE = { target = "targetSample", focus = "focusSample", raid = "raidMarked", soft = "softTargetSample" }

function State.Shown(ui, key)
    if key == "raid" and (ui.statusSample == "RaidIcon" or ui.allStatusSamples) then return true end
    if (key == "target" or key == "focus") and State.Get(ui, key) then return true end
    if key == "raid" and ui.scope == "friendly" and ui.raidMarked == nil then
        local sample = ui.samplesByPrefix and ui.samplesByPrefix.friendly
        if sample and sample.metrics.namesOnly then return false end
    end
    local field = COMPOSITE[key]
    if ui[field] == true then return true end
    return ui.showAll == true and ui[field] ~= false
end

-- The override table of the selected part (constant tables: an identity
-- check tells a change). A part key that names no state keeps none.
local function Override(ui)
    local def = P.NameplatesElements.Current(ui)
    return def and BY_PART[def.key] or nil, def
end

function State.Refresh(ui)
    local override, def = Override(ui)
    local key = def and def.key or false
    if ui.stateSelection ~= key then
        -- A legacy one-shot sample (P.PreviewNameplateHighlight) lasts until
        -- the selection moves on.
        if ui.stateSelection ~= nil and not ui.stateHighlightPinned then ui.highlightSample = nil end
        ui.stateHighlightPinned, ui.stateReleased = nil, nil
        ui.stateSelection = key
    end
    -- A sample the player chose ("Show it as") wins over the selected part's states until the selection moves on.
    if ui.stateReleased == key then override = nil end
    if ui.stateOverride == override then return false end
    ui.stateOverride = override
    return true
end

-- The player chose a sample: the selected part's states stop forcing the plate (State.Refresh) until it changes.
function State.Release(ui)
    ui.stateReleased = ui.stateSelection
    if ui.stateSelection ~= nil then ui.stateOverride = nil end
end

------------------------------------------------------------------ plate types
-- The sample plates are the enemy side (enemy, neutral) and the friendly side (friendly, friendly NPC); the
-- editor's scope picks the plate type each one draws as. Every setting the preview reads or writes belongs to
-- that plate type: State.Setting reads it, State.SettingKey names its stored key, State.View and State.Bars hand
-- it to the Core helpers that take a config.

-- The plate type the editor edits.
function State.Scope(ui) return ui.scope or ui.sampleKind end

-- The plate type a sample of one side draws as (a plate type's own name stands for itself).
function State.SampleScope(ui, side)
    if side == "enemy" then return ui.scope == "neutral" and "neutral" or "enemy" end
    if side == "friendly" then return ui.scope == "friendlyNpc" and "friendlyNpc" or "friendly" end
    return side
end

-- The stored key of a setting for a plate type: name is a setting's legacy name (the key it had before every plate
-- type got its own copy) or a stored key. nil where the plate type has no copy of a split setting.
-- A key depends only on the plate type split (NameplateKinds), complete at load, so each is derived once per plate
-- type (false: no copy; nil cannot key the memo). Values are never kept: State.Setting reads the profile every time.
local storedKeys = {}
function State.SettingKey(scope, name)
    if not (scope and name) then return P.NameplatesRegistry.Stored(scope, name) end
    local memo = storedKeys[scope]
    if not memo then
        memo = {}
        storedKeys[scope] = memo
    end
    local key = memo[name]
    if key == nil then
        key = P.NameplatesRegistry.Stored(scope, name) or false
        memo[name] = key
    end
    return key or nil
end

-- What the runtime reads through the plate type's view (NameplateKinds.lua), with the catalog default for a
-- setting the profile does not hold yet.
local paintConfig, catalogRules
function State.Config() return paintConfig or P.S.Config(ID) end
function State.Setting(scope, name)
    local key
    if scope and name then
        local memo = storedKeys[scope]
        key = memo and memo[name]
        if key == nil then key = State.SettingKey(scope, name) end
    else
        key = State.SettingKey(scope, name)
    end
    key = key or name
    local cfg = State.Config()
    local value = cfg[key]
    if value == nil then
        local rules = catalogRules
        if not rules then
            rules = P.catalog[ID].rules
            catalogRules = rules
        end
        local rule = rules[key]
        return rule and rule.default
    end
    return value
end

-- A setting of the plate type a sample paints (m: the sample's metrics, m.scope set by NameplatesPreview).
function State.Value(m, name) return State.Setting(m.scope, name) end

-- The bar color the client gives a sample while no color of the Suite covers it (CompactUnitFrame_UpdateHealthColor): a
-- player's class with class colors on, else the reaction.
local REACTION = { enemy = "c64b52", neutral = "ffff00", friendly = "52a873", friendlyNpc = "52a873" }
function State.NativeHealth(m)
    local mode = m.player and State.Setting(nil, "classColors")
    if mode == 1 then
        mode = Style.NativeToggle(m.scope == "enemy" and "nameplateShowClassColor" or "nameplateShowFriendlyClassColor", false) and 2
    end
    if mode ~= 2 then return REACTION[m.scope] end
    local class, floor = RAID_CLASS_COLORS.WARRIOR, math.floor
    return ("%02x%02x%02x"):format(floor(class.r * 255 + .5), floor(class.g * 255 + .5), floor(class.b * 255 + .5))
end

-- Samples only read individual fields. Keep their views separate from live
-- plates and cache the split key, never a setting value or a card override.
local views, snapshot, resolved, revision = {}, {}
function State.Invalidate() resolved = nil end
function State.Resolve()
    -- Input between paints still refers to the picture on screen. Freeze one
    -- shallow copy for all types, including false and newly removed fields.
    local config = P.S.Config(ID)
    -- Dropdown choices already own a private table, valid for this paint only.
    if paintConfig and paintConfig ~= config then resolved = paintConfig return end
    wipe(snapshot)
    for key, value in pairs(config) do snapshot[key] = value end
    resolved, revision = snapshot, P.dataRevision
end

function State.View(scope)
    local view = views[scope]
    if view then return view end
    local bit = Kinds.Bit[scope]
    if not bit then return nil end
    local keys = {}
    view = setmetatable({}, { __index = function(_, name)
        if name == "previewShape" then return paintConfig and paintConfig ~= P.S.Config(ID) and paintConfig.uiShape or nil end
        local key = keys[name]
        if not key then
            local bits = Kinds.BitsOf[name]
            key = bits and bits % (bit + bit) >= bit and Kinds.Key(scope, name) or name
            keys[name] = key
        end
        -- A write or undo can refresh inspector gates before the next paint.
        if not resolved or not paintConfig and revision ~= P.dataRevision then State.Resolve() end
        return resolved[key]
    end })
    views[scope] = view
    return view
end

-- The bar look of a plate type: its own settings over MSUF's shared bar look, unless it keeps its own.
function State.Bars(ui, scope)
    local cache = ui.sceneBars
    local bars = cache[scope]
    if not bars then
        local view = State.View(scope)
        bars = Style.BarSettings(view, not view.barsOverride and Style.SharedBars())
        cache[scope] = bars
    end
    return bars
end

function State.BeginPaint(ui)
    paintConfig = P.PreviewConfig(ID, ui.stage, ui.Paint, ui)
    State.Resolve()
    for scope in pairs(ui.sceneBars) do ui.sceneBars[scope] = nil end
end

function State.EndPaint()
    if resolved ~= snapshot then resolved = nil end
    paintConfig = nil
end

-- A look card may temporarily override even a paint already in progress.
function State.PaintWith(config, fn, ...)
    local saved, previous = paintConfig, resolved
    paintConfig, resolved = config, config
    P.Suite.Dispatch(fn, ...)
    paintConfig, resolved = saved, previous
end
