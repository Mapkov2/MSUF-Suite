local _, private = ...
-- Choice values of the Nameplates settings (MSUF_Suite/Core/Catalog/
-- Nameplates.lua). The Blizzard rules list "Automatic" first,
-- then Show (or On, Customize, Custom) and Hide (or Off).
private.Mode = {
    KEEP = 1, SHOW = 2, CUSTOMIZE = 2, HIDE = 3,
    -- look: Jundies, Blizzard, Custom, Mapko.
    LOOK_BLIZZARD = 2,
    -- barGeometry: Client default, Same on Retail and Forever.
    SAME_GEOMETRY = 2,
    -- levelAppearance (Forever only): Level number, Blizzard badge.
    LEVEL_BADGE = 2,
    -- friendlyNamesOnly: Keep, Names only (all friendly players), Names only
    -- (party / raid), Health bars, Health bars with names (party / raid).
    -- GROUP_NAMES: the displays that hide the names outside the group.
    ALL_NAMES_ONLY = 2, GROUP_NAMES_ONLY = 3, GROUP_NAMES = { [3] = true, [5] = true },
    -- friendlyNPCs: Keep, Show, Hide, Names only (world names).
    NPC_NAMES_ONLY = 4,
}

-- Setting keys that are a prefix or a color role plus a suffix. A key is built
-- once; a paint then reads Key[prefix].BackdropColor ("enemyBackdropColor"),
-- two table reads instead of a concatenation of two strings per read.
local function Memo(make)
    return setmetatable({}, { __index = function(made, name)
        local value = make(name)
        made[name] = value
        return value
    end })
end
private.Key = Memo(function(prefix)
    return Memo(function(suffix) return prefix .. suffix end)
end)
-- The enemy color roles' keys ("enemyTankEnabled", "enemyTankColor").
private.RoleKey = Memo(function(role)
    return { enabled = "enemy" .. role .. "Enabled", color = "enemy" .. role .. "Color" }
end)

-- Populated on unit assignment and faction changes. Paints (including
-- native health/texture hooks) only look up the cached settings side.
local unitKinds = setmetatable({}, { __mode = "k" })
local NS, S = private.NS, private.Suite
local Public, IsSecret = NS.Public or S.Public, NS.IsSecret
local Kinds = NS.NameplateKinds
local ofUnit, views, sideByScope, sides = Kinds.OfUnit, Kinds.Views, Kinds.Side, {}
for unit, scope in pairs(ofUnit) do sides[unit] = sideByScope[scope] end
private.UnitKinds = unitKinds
local forcedNPCHealth = setmetatable({}, { __mode = "k" })
private.ForcedNPCHealth = forcedNPCHealth
function private.HealthNameOnly(uf)
    return not forcedNPCHealth[uf] and uf.showOnlyName
end
local function FriendshipOnly(uf)
    local value = uf.isFriend
    if not Public(value) or type(value) ~= "boolean" then return nil end
    return value and "friendly" or "enemy"
end
-- The side (enemy, friendly) whose settings prefixes a plate's keys.
function private.PlatePrefix(uf)
    local kind = unitKinds[uf]
    if kind then return sides[kind] end
    return FriendshipOnly(uf)
end
-- The plate type (enemy, neutral, friendly, friendlyNpc) of a plate and that type's settings: the view
-- NameplateKinds.Resolve fills when the settings load or change. Plates of one type read one table.
function private.PlateScope(uf)
    local kind = unitKinds[uf]
    if kind then return ofUnit[kind] end
    return FriendshipOnly(uf)
end
function private.PlateConfig(uf)
    local scope = private.PlateScope(uf)
    return scope and views[scope]
end

-- Per-type enable switches share the regular paint path when all are on.
local X = NS.NameplateExtensions
local scopes = { suppressed = setmetatable({}, { __mode = "k" }) }
private.SkinScopes = scopes
local module, restorePlate, active
local suppressed = scopes.suppressed
local hidden = setmetatable({}, { __mode = "k" })

local function Safe(frame)
    return S.Public(frame) and frame and not NS.Safety.IsForbidden(frame)
end

-- Public, non-forbidden and permitted by the client's current access restriction
-- context (12.2 DenyTaintedAccess* flags). Shared across Nameplates modules.
local Safety = NS.Safety
local function CanAccessBase(frame)
    return frame and not Safety.IsForbidden(frame)
end
-- The native name hook has already checked the frame before using it as
-- a key. Other callers go through CanAccessContext, including nil inputs.
local function CanAccessPublic(frame)
    if Safety.IsForbidden(frame) then return false end
    local check = frame.CanBeAccessedInContext
    if IsSecret(check) then return false end
    if not check then return true end
    local allowed = check(frame)
    return not IsSecret(allowed) and allowed == true
end
local function CanAccessContext(frame)
    if IsSecret(frame) or not frame then return false end
    return CanAccessPublic(frame)
end
private.CanAccessPublic = CanAccessPublic
private.CanAccessContext = CanAccessContext
private.CanAccess = NS.Client.requiresQuantityTag and CanAccessContext or CanAccessBase

function scopes.Allowed(uf, unit)
    if not active or not Safe(uf) then return true end
    if not unit then
        unit = uf.unit
        if not S.Public(unit) or type(unit) ~= "string" then unit = nil end
    end
    local scope = X.OpacityScope(X.PlateKind(uf, unit, unitKinds[uf]))
    return not scope or X.SkinEnabled(module.config, scope)
end
private.SkinAllowed = scopes.Allowed

local function HideHostile(uf, state)
    local L = private.ExtensionLayout
    if not CanAccessContext(uf) then
        if Public(uf) and uf then module.pendingPlates[uf] = true end
        return
    end
    if L.HitTest(state, true) then L.Alpha(state, 0) end
end

function scopes.OnHitTest(uf)
    local state = hidden[uf]
    if not state then return false end
    private.ExtensionLayout.NativeHitTest(state)
    if active and suppressed[uf] then
        HideHostile(uf, state)
    else
        scopes.RestoreVisibility(uf)
    end
    return true
end

function scopes.RestoreVisibility(uf)
    local state = hidden[uf]
    if not state then return end
    local L = private.ExtensionLayout
    if Safe(uf) then
        -- The UnitFrame alpha and the outer plate's hit-test area have
        -- different access rules. Release each when its owner permits it.
        if state.baseAlpha ~= nil then
            if CanAccessContext(uf) then
                L.Alpha(state, 1)
            else
                module.pendingPlates[uf] = true
            end
        end
        if not L.HitTest(state, false) or state.baseAlpha ~= nil then return end
    end
    hidden[uf] = nil
end

local function Suppress(uf)
    if suppressed[uf] and not module.pendingPlates[uf] then return end
    suppressed[uf] = true
    restorePlate(uf, true)
    private.Auras.RestorePlate(uf)
    -- Blizzard has one native visibility switch for hostile and neutral
    -- plates. Keep it on when either scope is enabled; hide only the other.
    if private.PlatePrefix(uf) == "enemy" then
        local state = hidden[uf]
        if not state then
            local unit = uf.unit
            if not S.Public(unit) or type(unit) ~= "string" then return end
            local plate = C_NamePlate.GetNamePlateForUnit(unit)
            state = { uf = uf, owner = module, plate = S.Public(plate) and plate or nil }
            hidden[uf] = state
        end
        HideHostile(uf, state)
    else
        scopes.RestoreVisibility(uf)
    end
end

function scopes.Bind(owner, restore)
    module, restorePlate = owner, restore
    return Suppress
end

function scopes.Wrap(paint)
    return function(uf)
        if not Safe(uf) then return end
        if not scopes.Allowed(uf) then return Suppress(uf) end
        scopes.RestoreVisibility(uf)
        if suppressed[uf] then
            suppressed[uf] = nil
            private.Auras.Apply(uf)
        end
        return paint(uf)
    end
end

local function IsSuppressed(uf) return suppressed[uf] == true end
local function ApplyAuras(uf)
    if not suppressed[uf] then private.Auras.Apply(uf) end
end

function scopes.Configure()
    local wasActive = active
    local c = module.config
    active = c.enemySkinEnabled == false or c.neutralSkinEnabled == false
        or c.friendlySkinEnabled == false or c.friendlyNpcSkinEnabled == false
    private.IsSkinSuppressed = active and IsSuppressed or nil
    if wasActive and not active then
        for uf in pairs(suppressed) do
            suppressed[uf] = nil
            scopes.RestoreVisibility(uf)
        end
    end
    return active, active and ApplyAuras or private.Auras.Apply
end

function scopes.Disable()
    active, private.IsSkinSuppressed = false, nil
end
