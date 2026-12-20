local _, owner = ...
local type, abs = type, math.abs
local NS = owner.AppearancePrimitives or owner

-- Guards for touching Blizzard and other foreign objects without protected
-- calls. Each known failure has an explicit check instead of a swallowed error:
--   * Forbidden objects reject every method except IsForbidden.
--   * 12.x getters return secret values instead of raising; a secret must not
--     be compared, used as a table key or in arithmetic (Safety.Public).
--   * Blizzard_Menu's compositor frames report (without raising) when a
--     disallowed member such as CreateTexture is indexed (CanCreateRegions).
--   * Explicitly protected objects stay untouched. Implicitly protected ones
--     (containers of a secure descendant) are decorated only out of combat.
local Safety = {}
NS.Safety = Safety

-- Platform owns the public-value rule for the whole Suite. In the high-volume
-- region readers, keep its native predicate as an upvalue only on secret clients.
local Public = owner.Public
local IsSecretValue = owner.Client.hasSecrets and owner.IsSecret or nil
Safety.Public = Public
Safety.CanAccessFrame = owner.Safety.CanAccessFrame
Safety.HookScript = owner.Safety.HookScript
Safety.NativeLayoutRoot = owner.Safety.NativeLayoutRoot

-- Every helper below returns at least one value, so a result can go straight
-- into type(), tonumber() or a comparison.

-- A field of a widget or table; nil for anything else.
function Safety.Field(target, key)
    if type(target) == "table" then return target[key] end
    return nil
end

-- The three hottest callers of Public (IsForbidden, ReadColor and
-- PublicNumber: 18,000 of its 25,000 calls in the 2026-10-11 raid trace) test
-- the value inline: not Public(value) is IsSecretValue ~= nil and
-- IsSecretValue(value).
local function IsForbiddenTable(target)
    local check = target.IsForbidden
    if type(check) ~= "function" then return false end
    local forbidden = check(target)
    return IsSecretValue ~= nil and IsSecretValue(forbidden) or forbidden == true
end

local function IsForbidden(target)
    return type(target) == "table" and IsForbiddenTable(target)
end
Safety.IsForbidden = IsForbidden

-- Returns a callable member of a target the caller has already proved readable.
local function ReadableMethod(target, name)
    local method = target[name]
    if type(method) == "function" then return method end
end
Safety.ReadableMethod = ReadableMethod

-- A fresh access check and one lookup. Use the result immediately,
-- never across callbacks or on a later pass.
local function GetMethod(target, name)
    if type(target) ~= "table" or IsForbiddenTable(target) then return nil end
    local method = target[name]
    if type(method) == "function" then return method end
    return nil
end
Safety.GetMethod = GetMethod

-- True when target is a readable (not forbidden) table with a method of that
-- name. Works for widgets and plain mixin tables alike.
local function HasMethod(target, name)
    return GetMethod(target, name) ~= nil
end
Safety.HasMethod = HasMethod

-- Passes all results through; a call that returned nothing yields nil.
local function AtLeastOne(first, ...)
    return first, ...
end

-- Calls target:name(...) when the object is readable and has that method,
-- and returns its results. nil otherwise. Results may be secret: check them
-- with Safety.Public before comparing.
local function Call(target, name, ...)
    local method = GetMethod(target, name)
    if not method then return nil end
    return AtLeastOne(method(target, ...))
end
Safety.Call = Call

-- Calls target:name(...) for its side effect. True when the call happened.
function Safety.Invoke(target, name, ...)
    local method = GetMethod(target, name)
    if not method then return false end
    method(target, ...)
    return true
end

-- The first result of target:name(...), or nil when it is unavailable or
-- secret. Use for getters whose result is compared or used as a number.
function Safety.Read(target, name, ...)
    if type(target) ~= "table" or IsForbiddenTable(target) then return nil end
    local method = target[name]
    if type(method) ~= "function" then return nil end
    -- A scalar getter discards extra results at the call site.
    local value = method(target, ...)
    if IsSecretValue == nil or not IsSecretValue(value) then return value end
    return nil
end

-- A zero-argument getter immediately after a readability check on this
-- object. Recheck via Read after any write, hook or transfer of control.
function Safety.ReadableScalar(target, name)
    local method = ReadableMethod(target, name)
    if not method then return nil end
    local value = method(target)
    if IsSecretValue == nil or not IsSecretValue(value) then return value end
    return nil
end

-- Two scalar getters on a single readable region. Both values must be public.
function Safety.ReadPair(target, first, second)
    if type(target) ~= "table" or IsForbiddenTable(target) then return nil, nil end
    local readFirst, readSecond = target[first], target[second]
    if type(readFirst) ~= "function" or type(readSecond) ~= "function" then return nil, nil end
    local a, b = readFirst(target), readSecond(target)
    if IsSecretValue == nil or (not IsSecretValue(a) and not IsSecretValue(b)) then return a, b end
    return nil, nil
end

-- r, g, b, a from a color getter such as GetVertexColor or GetTextColor, or
-- nil unless every channel is a readable number. A missing alpha reads as 1.
function Safety.ReadColor(target, name)
    if type(target) ~= "table" or IsForbiddenTable(target) then return nil end
    local method = target[name]
    if type(method) ~= "function" then return nil end
    local r, g, b, a = method(target)
    local isSecret = IsSecretValue
    if isSecret ~= nil and (isSecret(r) or isSecret(g) or isSecret(b) or isSecret(a)) then return nil end
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" then return nil end
    if type(a) ~= "number" then a = 1 end
    return r, g, b, a
end

-- Colour comparison tolerances. OWN matches a colour this addon wrote itself
-- (read back at the widget's 8-bit precision). NATIVE classifies a Blizzard
-- colour against a known font colour (Blizzard's constants are not exact
-- 8-bit values either).
local COLOR_OWN = 1 / 255
Safety.COLOR_OWN = COLOR_OWN
Safety.COLOR_NATIVE = 0.015

-- True when both colours are readable numbers within tolerance on every
-- channel. A missing alpha counts as 1. A secret channel never matches: it
-- is rejected before any arithmetic.
local function SameColor(r1, g1, b1, a1, r2, g2, b2, a2, tolerance)
    if type(r1) ~= "number" or type(g1) ~= "number" or type(b1) ~= "number"
        or type(r2) ~= "number" or type(g2) ~= "number" or type(b2) ~= "number" then
        return false
    end
    local isSecret = IsSecretValue
    if isSecret ~= nil and (isSecret(r1) or isSecret(g1) or isSecret(b1)
        or isSecret(r2) or isSecret(g2) or isSecret(b2)) then
        return false
    end
    if type(a1) ~= "number" then a1 = 1 elseif isSecret ~= nil and isSecret(a1) then return false end
    if type(a2) ~= "number" then a2 = 1 elseif isSecret ~= nil and isSecret(a2) then return false end
    local limit = tolerance or COLOR_OWN
    return abs(r1 - r2) <= limit and abs(g1 - g2) <= limit
        and abs(b1 - b2) <= limit and abs(a1 - a2) <= limit
end
Safety.SameColor = SameColor

-- SameColor against a stored { r, g, b, a } table; false without one.
function Safety.ColorMatches(color, r, g, b, a, tolerance)
    return type(color) == "table"
        and SameColor(r, g, b, a, color[1], color[2], color[3], color[4], tolerance)
end

-- The compositor's permitted Attach* redirects identify its frames without
-- touching a disallowed member.
local function IsCompositorTable(target)
    -- Ordinary widgets can already attach textures and font strings.
    -- Reject those without the frame redirect before checking the others.
    return type(target.AttachFrame) == "function"
        and ReadableMethod(target, "AttachTexture") ~= nil
        and ReadableMethod(target, "AttachFontString") ~= nil
        and ReadableMethod(target, "AttachTemplate") ~= nil
end

local function IsCompositorManaged(target)
    return type(target) == "table" and IsCompositorTable(target)
end
Safety.IsCompositorManaged = IsCompositorManaged

-- SharedXML action controls can pass through generic paint before their own
-- adapter. Identify the native mixins without asking for an item, spell or
-- dialog payload. A pooled spell button delegates its click to the row.
function Safety.IsNativeAction(target)
    if not Public(target) or type(target) ~= "table" or IsForbiddenTable(target) then return true end
    if IsCompositorTable(target) or ReadableMethod(target, "GetSlotAndBagID")
        or ReadableMethod(target, "GetBankTabID") or ReadableMethod(target, "GetBankTypeForTabPurchase")
        or ReadableMethod(target, "IsPurchaseTab") or ReadableMethod(target, "GetOwningDialog")
        or ReadableMethod(target, "OnIconClick") then return true end
    local parent = Safety.Read(target, "GetParent")
    local button
    if HasMethod(parent, "OnIconClick") then
        button = Safety.Field(parent, "Button")
    elseif HasMethod(parent, "GetActiveBankType") then
        -- Forever's BankFramePurchaseButton opens the buy-tab confirmation.
        button = Safety.Field(parent, "PurchaseButton")
    end
    return not Public(button) or button == target
end

-- protected, explicit. Unreadable answers count as protected.
local function ReadProtection(target)
    local check = target.IsProtected
    if type(check) ~= "function" then return false, false end
    local protected, explicit = check(target)
    if IsSecretValue ~= nil and (IsSecretValue(protected) or IsSecretValue(explicit)) then return true, true end
    return protected == true, explicit == true
end

-- Return nil for a forbidden target before touching any other method.
-- Ordinary GetProtection callers retain their two conservative boolean answers.
function Safety.GetAccessibleProtection(target)
    if type(target) ~= "table" then return false, false end
    if IsForbiddenTable(target) then return nil end
    return ReadProtection(target)
end

function Safety.GetProtection(target)
    if type(target) ~= "table" then return false, false end
    if IsForbiddenTable(target) then return true, true end
    return ReadProtection(target)
end

-- One object/read pass: keep the forbidden/protection answers local, then
-- read the getter directly instead of asking IsForbidden again through Read.
-- Nothing survives this call: reparenting, combat and secret answers are
-- checked afresh on the next pass. Never cache across native writes/hooks.
-- Animated surfaces take this path every frame. Keep the two checks inline.
function Safety.ReadUnprotected(target, name)
    if type(target) ~= "table" or IsForbiddenTable(target) then return nil end
    local method = target[name]
    if type(method) ~= "function" then return nil end
    local protected, explicit = ReadProtection(target)
    if protected or explicit then return nil end
    local value = method(target)
    if IsSecretValue == nil or not IsSecretValue(value) then return value end
    return nil
end

-- Implicitly protected objects refused so far. Every combat-dependent
-- protection answer is such a refusal: explicit and forbidden ones do not
-- depend on combat, and an unprotected object passes in and out of combat.
-- A pass that leaves this count unchanged painted what it would paint after
-- combat (GenericWindowsCatalog.lua LeftForCombat).
local implicitRefusals = 0

-- 12.2 cooldown viewer items and spell alerts refuse every addon call while
-- their data is secret; skin walks reach them through viewers and buttons.
local CanAccessFrame = owner.Client.restrictsCooldownViewerItems and owner.Safety.CanAccessFrame or nil

local function CanDecorate(target, allowImplicitProtected)
    if type(target) ~= "table" or IsForbiddenTable(target) then return false end
    if CanAccessFrame and not CanAccessFrame(target) then return false end
    local protected, explicit = ReadProtection(target)
    if explicit then return false end
    if protected then
        if allowImplicitProtected == true and not InCombatLockdown() then return true end
        implicitRefusals = implicitRefusals + 1
        return false
    end
    return true
end
Safety.CanDecorate = CanDecorate

function Safety.ImplicitRefusals()
    return implicitRefusals
end

-- Controls follow the same rule as cosmetic surfaces.
Safety.CanControl = CanDecorate

function Safety.CanCreateRegions(target, allowImplicitProtected)
    return CanDecorate(target, allowImplicitProtected) and not IsCompositorTable(target)
end

-- O(N) zero-allocation vararg fold (8 slots per frame) for GetChildren/GetRegions.
local function ReduceArgChunk(fn, a, b, c, d, acc, n, v1, v2, v3, v4, v5, v6, v7, v8, ...)
    local stop
    acc, stop = fn(v1, a, b, c, d, acc)
    if stop or n == 1 then return acc end
    acc, stop = fn(v2, a, b, c, d, acc)
    if stop or n == 2 then return acc end
    acc, stop = fn(v3, a, b, c, d, acc)
    if stop or n == 3 then return acc end
    acc, stop = fn(v4, a, b, c, d, acc)
    if stop or n == 4 then return acc end
    acc, stop = fn(v5, a, b, c, d, acc)
    if stop or n == 5 then return acc end
    acc, stop = fn(v6, a, b, c, d, acc)
    if stop or n == 6 then return acc end
    acc, stop = fn(v7, a, b, c, d, acc)
    if stop or n == 7 then return acc end
    acc, stop = fn(v8, a, b, c, d, acc)
    if stop or n == 8 then return acc end
    return ReduceArgChunk(fn, a, b, c, d, acc, n - 8, ...)
end

function Safety.ReduceArgs(fn, a, b, c, d, acc, ...)
    local n = select("#", ...)
    if n == 0 then return acc end
    return ReduceArgChunk(fn, a, b, c, d, acc, n, ...)
end

-- A frame inside a Blizzard window. Forever's SmartNavigation post-hooks
-- CreateFrame and rescans the panel above the parent in the caller's
-- execution: from skin code that taints the panel's gamepad navigation (a
-- spellbook cast by gamepad is then blocked) and walks the whole panel once
-- per frame. Created without a parent and parented afterwards, the frame never
-- reaches that hook. No template: an OnLoad would run before the parent is set.
function Safety.CreateChildFrame(frameType, parent)
    local frame = CreateFrame(frameType)
    frame:SetParent(parent)
    return frame
end

-- Runs code that other addons can supply (theme listeners and adapters from
-- the public API) the way Blizzard's CallbackRegistry runs its callbacks: an
-- error is reported to the error handler (BugSack) and the caller's loop goes
-- on. Nothing is swallowed. Returns the results, or nothing after an error.
Safety.Dispatch = securecallfunction

-- A hook body for Blizzard functions that call it inside their own loop or
-- setup: each call is its own error boundary (Safety.Dispatch), so a failing
-- skin is reported and Blizzard's code goes on. One wrapper per callback, so
-- hooking the same callback again hands Blizzard the same function.
local isolatedCallbacks = setmetatable({}, { __mode = "k" })
function Safety.Isolated(callback)
    local wrapper = isolatedCallbacks[callback]
    if not wrapper then
        wrapper = function(...) Safety.Dispatch(callback, ...) end
        isolatedCallbacks[callback] = wrapper
    end
    return wrapper
end

return Safety
