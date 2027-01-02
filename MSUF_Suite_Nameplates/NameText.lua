local _, private = ...
local NS, S = private.NS, private.Suite
local Text, Kinds = NS.NameplateText, NS.NameplateKinds
local PlateScope = private.PlateScope
local IsSecret = NS.IsSecret
local HasSecret = NS.HasSecretValues
local FiniteColor = Text.FiniteColor
local IsCombatLocked = NS.IsCombatLocked
local states = setmetatable({}, { __mode = "k" })
local Names = { states = states, inUse = false }
private.NameText = Names
local M, looks, hooked, threatHooked
local customNameColors = {}
local secretEpochs = setmetatable({}, { __mode = "k" })
local restrictionEpochCounter, restrictionEpoch = 0, false
local IN_COMBAT = { inCombat = true }

local function IdentitySecretQuery()
    return C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
end

local function RefreshRestrictionEpoch()
    if M and M.active and M.nameRestrictListening and IdentitySecretQuery() then
        restrictionEpochCounter = restrictionEpochCounter + 1
        restrictionEpoch = restrictionEpochCounter
    else
        restrictionEpoch = false
    end
end

function Names.OnRestrictionChanged()
    RefreshRestrictionEpoch()
end

local function SyncRestriction(trackIdentity)
    local context = M and M.context
    if not context then
        restrictionEpoch = false
        return
    end
    local want = M.active == true and trackIdentity
        and IdentitySecretQuery() ~= nil
        and NS.Client.SupportsEvent("ADDON_RESTRICTION_STATE_CHANGED") and true or false
    if want ~= M.nameRestrictListening then
        M.nameRestrictListening = want
        if want then
            context:Event("ADDON_RESTRICTION_STATE_CHANGED", Names.OnRestrictionChanged, IN_COMBAT)
        elseif context.RemoveEvent then
            context:RemoveEvent("ADDON_RESTRICTION_STATE_CHANGED")
        end
    end
    RefreshRestrictionEpoch()
end

function Names.Bind(module) M = module end

-- config: the settings view of one plate type, side: its side prefix.
local function NameLimit(config, look, side, style)
    if not look.enabled or not config[side] or config.look == private.Mode.LOOK_BLIZZARD then return end
    local shared = look.shared
    local max = look.max
    if not NS.Finite(max) or max <= 0 then return end
    style = style or Text.FontStyle(config, side, shared)
    local size = style.size
    local healthSize = NS.Finite(style.healthSize) and style.healthSize > 0 and style.healthSize
        or Text.ResolveSize(config, side .. "HealthTextSize", shared)
    -- A proportional font has no fixed character width. Use an average
    -- glyph advance and the configured size, with the native size as fallback.
    return { pixels = max * (NS.Finite(size) and size > 0 and size or 10) * 0.6,
        healthSize = NS.Finite(healthSize) and healthSize > 0 and healthSize or 10 }
end

-- The plate Button and its FontString can lose access while still tracked.
-- An absent method denies nothing: 12.1 and Forever have no context query.
local function ReadLabel(uf)
    if IsSecret(uf) or not uf then return end
    local check = uf.IsForbidden
    if IsSecret(check) then return end
    if check then
        local forbidden = check(uf)
        if IsSecret(forbidden) or forbidden then return end
    end
    check = uf.CanBeAccessedInContext
    if IsSecret(check) then return end
    if check then
        local allowed = check(uf)
        if IsSecret(allowed) or allowed ~= true then return end
    end
    local label = uf.name
    if IsSecret(label) or not label then return end
    check = label.IsForbidden
    if IsSecret(check) then return end
    if check then
        local forbidden = check(label)
        if IsSecret(forbidden) or forbidden then return end
    end
    check = label.CanBeAccessedInContext
    if IsSecret(check) then return end
    if check then
        local allowed = check(label)
        if IsSecret(allowed) or allowed ~= true then return end
    end
    return label
end

local function Protected(uf, label)
    local protected = uf:IsProtected()
    if IsSecret(protected) or protected then return true end
    protected = label:IsProtected()
    return IsSecret(protected) or protected
end

local function Safe(uf)
    if not uf then return end
    local label = ReadLabel(uf)
    if not label then return end
    if IsCombatLocked() and Protected(uf, label) then
        M.pendingPlates[uf] = true
        return
    end
    return label
end

local function Clear(state)
    for key in pairs(state) do state[key] = nil end
end

-- Keeps the unit mapping, drops the rest. captured marks a Capture that
-- succeeded since the last Clear (raw alone does not: a label without text
-- captures nil); every field but unit, scope, look and nativeDirty is
-- written only after one, so a state without the mark has nothing else to
-- drop. Secret names take this way on every native update (2026-11-11 raid
-- trace: 24,911 in 300 s).
local function ForgetPlain(state)
    if not state.captured then
        state.look, state.nativeDirty = nil, nil
        return
    end
    local unit, scope = state.unit, state.scope
    Clear(state)
    state.unit, state.scope = unit, scope
end

local function CaptureColor(state, label)
    local r, g, b, a = label:GetTextColor()
    state.colorDirty = nil
    -- The retained channels were already finite. Compare only after checking
    -- all four fresh values for secrecy, including on a previously public plate.
    if state.r and HasSecret and not HasSecret(r, g, b, a)
        and r == state.r and g == state.g and b == state.b and a == state.a then return end
    if FiniteColor(r, g, b, a) then
        state.r, state.g, state.b, state.a = r, g, b, a
    else
        state.r, state.g, state.b, state.a = nil, nil, nil, nil
    end
end

local function RestoreColor(state, label)
    if state.tinted and state.r then
        local r, g, b, a = label:GetTextColor()
        -- The painted channels are finite, so an equal public color is too.
        local readable
        if HasSecret then readable = not HasSecret(r, g, b, a) else readable = FiniteColor(r, g, b, a) end
        if readable and r == state.paintR and g == state.paintG and b == state.paintB and a == state.paintA then
            label:SetTextColor(state.r, state.g, state.b, state.a)
        end
    end
    state.tinted = nil
end

local function Capture(state, label, raw, look)
    if state.colorOnly and state.tinted then RestoreColor(state, label) end
    state.raw, state.captured, state.colorOnly = raw, true, nil
    if look.customColor or look.shared then
        CaptureColor(state, label)
    else
        -- A format-only look never writes color. A future color owner reads
        -- its baseline from the live label when it first needs it.
        state.colorDirty = true
    end
    state.formatted, state.tinted, state.nativeDirty = nil, nil, nil
end

local function Restore(state, label)
    if not state.formatted and not state.tinted then return end
    if state.colorOnly then return RestoreColor(state, label) end
    local current = label:GetText()
    if not S.Public(current) then
        RestoreColor(state, label)
        ForgetPlain(state)
        return
    end
    if state.formatted and current == state.output then label:SetText(state.raw) end
    RestoreColor(state, label)
    state.formatted, state.tinted = nil, nil
end

-- A player keeps its class while the nameplate owns the same binding.
-- NPCs still resolve tap, reaction and classification on each native repaint.
local function PlayerColorRevision(state, look)
    local provider, shared = look.colorPainter, look.shared
    local revision = provider and provider.NameColorRevision
    local unit = state.unit
    if not (revision and unit and not state.tintNPC and shared.text and shared.text.nameClassColor and not shared.text.nameColor
        and not look.customColor and C_Secrets and C_Secrets.ShouldUnitIdentityBeSecret
        and UnitIsPlayer and UnitPlayerControlled and UnitClass and not IsCombatLocked()) then return end
    local restricted = C_Secrets.ShouldUnitIdentityBeSecret(unit)
    if IsSecret(restricted) or restricted ~= false then return end
    local player = UnitIsPlayer(unit)
    if IsSecret(player) then return end
    if player ~= true then
        state.tintNPC = player == false
        return
    end
    local controlled = UnitPlayerControlled(unit)
    if IsSecret(controlled) or controlled ~= true then return end
    return revision()
end

local function PaintTint(state, label, look, freshNativeColor, locked)
    local revision
    if not locked and state.tintRevision and state.tintLook == look and state.tintRaw == state.raw then
        revision = PlayerColorRevision(state, look)
    end
    if revision and state.tintRevision == revision then
        if not freshNativeColor or state.r ~= state.paintR or state.g ~= state.paintG
            or state.b ~= state.paintB or state.a ~= state.paintA then
            label:SetTextColor(state.paintR, state.paintG, state.paintB, state.paintA)
        end
        state.tinted = true
        return
    end
    state.tintRevision = nil
    local applied = Text.PaintColor(label, state, look, state.unit)
    if not applied then RestoreColor(state, label) end
    local r, g, b, a = label:GetTextColor()
    if applied and FiniteColor(r, g, b, a) then
        state.paintR, state.paintG, state.paintB, state.paintA = r, g, b, a
        state.tinted = true
        -- A native update that began in combat cannot seed the player cache.
        if locked then return end
        -- Do not remember the resolver's fallback while class data is loading.
        revision = revision or PlayerColorRevision(state, look)
        if revision then
            local _, class = UnitClass(state.unit)
            if not IsSecret(class) and type(class) == "string" and class ~= "" and RAID_CLASS_COLORS[class] then
                state.tintRevision, state.tintLook, state.tintRaw = revision, look, state.raw
            end
        end
    else
        state.tinted = nil
    end
end

-- A withheld name can still have an ordinary, independently writable color.
-- Never pass its text to the formatter or retain it in the plate record.
local function ColorOnly(uf, state, label, look, locked, r, g, b, a)
    if state.captured and not state.colorOnly then
        RestoreColor(state, label)
        ForgetPlain(state)
    end
    if private.FriendlyNames.OwnsColor(uf) then return end
    local checked = state.tinted and HasSecret
    if r == nil then
        r, g, b, a = label:GetTextColor()
        -- Captured and painted colors are already finite. Compare only after checking all channels.
        if checked then
            if HasSecret(r, g, b, a) then return end
        elseif not FiniteColor(r, g, b, a) then
            return
        end
    end
    if state.tinted and r == state.paintR and g == state.paintG and b == state.paintB and a == state.paintA then
        if state.look == look and not state.nativeDirty then return end
    else
        -- Blizzard often restores the same native tint. Only the baseline
        -- is reusable: tap, reaction and class colors can still change.
        if not checked or r ~= state.r or g ~= state.g or b ~= state.b or a ~= state.a then
            if checked and not FiniteColor(r, g, b, a) then return end
            state.r, state.g, state.b, state.a = r, g, b, a
        end
        if state.tinted and state.look == look and look.customColor and not state.nativeDirty then
            label:SetTextColor(state.paintR, state.paintG, state.paintB, state.paintA)
            return
        end
        state.tinted = nil
    end
    state.look, state.captured, state.colorOnly, state.nativeDirty = look, true, true, nil
    PaintTint(state, label, look, true, locked)
end

-- GetUnitName can leave a cross-realm marker even with Blizzard's realm CVar off.
-- Only shorten the native player name. Keep overrides and NPC subtitles intact.
local function WithoutRealm(uf, state)
    local raw = state.raw
    if state.realmRaw == raw then return state.realmOutput end
    local kind = private.UnitKinds[uf]
    if (kind ~= "friendlyPlayer" and kind ~= "enemyPlayer") or type(raw) ~= "string" then return raw end
    local output = raw
    if raw:find("-", 1, true) or raw:find("(", 1, true) then
        local query = IdentitySecretQuery()
        if not query then return raw end
        local restricted = query(state.unit)
        if IsSecret(restricted) or restricted ~= false then return raw end
        -- Work only on the already public native label. Preserve surrounding titles.
        output = raw:gsub("%s*%(%*%)", "", 1)
        if output == raw then
            output = raw:match("^([^%s%-]+)%s*%-.+$") or raw:match("^([^%s%(]+)%s*%(.+%)$") or raw
        end
    end
    state.realmRaw, state.realmOutput = raw, output
    return output
end

local function Paint(uf, state, label, look, freshNativeColor)
    if look.displayName or look.hideRealm then
        local output = look.hideRealm and WithoutRealm(uf, state) or state.raw
        if look.displayName then output = Text.Format(state, output, look) end
        if IsSecret(output) then output = state.raw end
        local changed = output ~= state.raw
        if changed or state.formatted then
            label:SetText(output)
            freshNativeColor = false
        end
        state.output, state.formatted = output, changed
    elseif state.formatted then
        label:SetText(state.raw)
        state.formatted = nil
    end
    if private.FriendlyNames.OwnsColor(uf) then
        -- The name-only painter also follows Blizzard's native refresh. This
        -- hook can be installed later when shared name formatting is enabled.
        state.look = look
        return
    end
    local colored = look.customColor or look.shared or look.npcNames
    if state.colorDirty and colored then CaptureColor(state, label) end
    if colored and state.r then
        PaintTint(state, label, look, freshNativeColor)
    else
        state.tintRevision = nil
        if state.tinted then RestoreColor(state, label) end
    end
    state.look = look
end

-- A name can become readable before the next native update. Keep the
-- combat-end replay even when the current text would be secret.
local function Defer(uf, state, label)
    secretEpochs[uf] = nil
    M.pendingPlates[uf], state.look, state.tintRevision = true, nil, nil
    local override = uf.UpdateNameOverride
    if not IsSecret(override) and not override then
        local shown = label:IsShown()
        if not IsSecret(shown) and shown then state.nativeDirty = true end
    end
end

-- Hidden and override calls can return without a native write. Only a shown
-- ordinary update can replace the saved baseline with fresh native values.
-- ReadLabel and Protected are repeated inline, same queries in the same
-- order: a secret name in a raid ends here without painting, so the hook
-- runs as one Lua frame (2026-11-15 raid trace: 10,213 of 24,848 hook runs
-- passed the mapping test, 10,153 read a secret name).
local client = rawget(NS, "Client")
local is1202 = client and client.requiresQuantityTag == true

local function CaptureVisible(uf, state, label, raw, look)
    local shown = label:IsShown()
    if IsSecret(shown) or not shown then return end
    Capture(state, label, raw, look)
    Paint(uf, state, label, look, true)
end

local function RefreshNativeName(uf, state, label, look, locked, epoch)
    local shown = label:IsShown()
    if IsSecret(shown) or not shown then return end
    if look.fixedTint and not state.formatted then return ColorOnly(uf, state, label, look, locked) end
    local raw = label:GetText()
    if IsSecret(raw) then
        if look.colors then return ColorOnly(uf, state, label, look, locked) end
        if state.captured then
            RestoreColor(state, label)
            ForgetPlain(state)
        end
        state.look, state.nativeDirty = look, nil
        if epoch then
            local restricted = C_Secrets.ShouldUnitIdentityBeSecret(state.unit)
            if not IsSecret(restricted) and restricted == true then secretEpochs[uf] = epoch end
        end
        return
    end
    Capture(state, label, raw, look)
    Paint(uf, state, label, look, true)
end

local function OnNativeName(uf)
    if IsSecret(uf) then return end
    local state = states[uf]
    local module = M
    if not state or not module.active or module.activeUnits[state.unit] ~= uf then return end
    local look = state.look
    if not look then
        look = looks[state.scope]
        if not look then return end
    end
    if not module.config[look.visualSide] then return end
    local epoch, locked, label = restrictionEpoch, IsCombatLocked()
    if epoch and not look.colors then
        epoch = epoch * 2 + (locked and 1 or 0)
        if secretEpochs[uf] == epoch then return end
    end
    if is1202 then
        label = ReadLabel(uf)
        if not label then state.look = nil return end
        local override = uf.UpdateNameOverride
        if IsSecret(override) or override then return end
        if locked then
            local protected = uf:IsProtected()
            if IsSecret(protected) or protected then return Defer(uf, state, label) end
            local labelProtected = label:IsProtected()
            if IsSecret(labelProtected) or labelProtected then return Defer(uf, state, label) end
        end
    else
        label = uf.name
        if IsSecret(label) or not label then state.look = nil return end
        local forbidden = uf:IsForbidden()
        if IsSecret(forbidden) or forbidden then state.look = nil return end
        local labelForbidden = label:IsForbidden()
        if IsSecret(labelForbidden) or labelForbidden then state.look = nil return end
        if locked then
            local protected = uf:IsProtected()
            if IsSecret(protected) or protected then return Defer(uf, state, label) end
            local labelProtected = label:IsProtected()
            if IsSecret(labelProtected) or labelProtected then return Defer(uf, state, label) end
        end
        if uf.UpdateNameOverride then return end
    end
    if state.look and not state.nativeDirty then
        if not state.captured then
            local raw = label:GetText()
            if not IsSecret(raw) then return CaptureVisible(uf, state, label, raw, look) end
            if epoch and not look.colors then
                local restricted = C_Secrets.ShouldUnitIdentityBeSecret(state.unit)
                if not IsSecret(restricted) and restricted == true then secretEpochs[uf] = epoch end
            end
            return
        elseif state.colorOnly and state.tinted then
            if not look.fixedTint then
                local raw = label:GetText()
                if not IsSecret(raw) then return CaptureVisible(uf, state, label, raw, look) end
            end
            local r, g, b, a = label:GetTextColor()
            if HasSecret then
                if HasSecret(r, g, b, a) then return end
            elseif not FiniteColor(r, g, b, a) then
                return
            end
            if r == state.paintR and g == state.paintG and b == state.paintB and a == state.paintA then return end
            local shown = label:IsShown()
            if IsSecret(shown) or not shown then return end
            return ColorOnly(uf, state, label, look, locked, r, g, b, a)
        end
    end
    return RefreshNativeName(uf, state, label, look, locked, epoch)
end

-- A settled 12.2 tint can reuse this update's access checks and color sample.
-- Keep protected updates on the normal combat-end replay, even on an equal color.
local function OnNativeTint(uf)
    if IsSecret(uf) then return end
    local state = states[uf]
    if not state or not M.active or M.activeUnits[state.unit] ~= uf then return end
    local look = state.look
    if not look or not look.fixedTint or not state.captured or not state.colorOnly or not state.tinted or state.nativeDirty
        or not M.config[look.visualSide] then return OnNativeName(uf) end
    local check = uf.IsForbidden
    local answer = IsSecret(check) or check and check(uf)
    if IsSecret(answer) or answer then state.look = nil return end
    check = uf.CanBeAccessedInContext
    if IsSecret(check) then state.look = nil return end
    if check then
        answer = check(uf)
        if IsSecret(answer) or answer ~= true then state.look = nil return end
    end
    local label = uf.name
    if IsSecret(label) or not label then state.look = nil return end
    check = label.IsForbidden
    answer = IsSecret(check) or check and check(label)
    if IsSecret(answer) or answer then state.look = nil return end
    check = label.CanBeAccessedInContext
    if IsSecret(check) then state.look = nil return end
    if check then
        answer = check(label)
        if IsSecret(answer) or answer ~= true then state.look = nil return end
    end
    local override = uf.UpdateNameOverride
    if IsSecret(override) or override then return end
    local locked = IsCombatLocked()
    if locked then
        local protected = uf:IsProtected()
        if IsSecret(protected) or protected then return Defer(uf, state, label) end
        protected = label:IsProtected()
        if IsSecret(protected) or protected then return Defer(uf, state, label) end
    end
    local r, g, b, a = label:GetTextColor()
    if HasSecret(r, g, b, a) or r == state.paintR and g == state.paintG
        and b == state.paintB and a == state.paintA then return end
    local shown = label:IsShown()
    if IsSecret(shown) or not shown then return end
    return ColorOnly(uf, state, label, look, locked, r, g, b, a)
end

local function RestoreInactive()
    Names.pendingRestore = false
    for uf, state in pairs(states) do
        if state.formatted or state.tinted then
            if Safe(uf) then
                Restore(state, uf.name)
            else
                Names.pendingRestore = true
            end
        end
    end
end

function Names.FlushRestores()
    RefreshRestrictionEpoch()
    if Names.pendingRestore then RestoreInactive() end
end

local function Owning(look, side, threatColor)
    if not (look.displayName or look.hideRealm or look.customColor or look.shared ~= nil or look.npcNames) then return end
    -- A fixed tint with no name transformation never needs the unit name.
    -- Blizzard may still replace the color, so the hook checks the live tint.
    look.fixedTint = look.customColor and not threatColor and not look.displayName and not look.hideRealm
    look.colors = look.customColor or look.shared or look.npcNames
    look.realmOnly = look.hideRealm and not look.colors and not look.displayName
    look.visualSide = side
    return look
end

-- A plate type that stopped owning gives back what it wrote and loses its unit
-- mapping, so the native hook leaves at the mapping test. A restore blocked
-- by protection keeps the owned values and the unit for the pending-plate
-- replay (Apply restores and unmaps it then); the hook's side test keeps
-- that state untouched meanwhile.
local function ReleaseDormant()
    for uf, state in pairs(states) do
        local scope = state.scope
        if scope and not looks[scope] then
            if (state.formatted or state.tinted) and Safe(uf) then Restore(state, uf.name) end
            state.look = nil
            if not state.formatted and not state.tinted then state.unit, state.scope = nil, nil end
        end
    end
end

function Names.CustomNameColor(scope)
    local color = customNameColors[scope]
    return color, color and color.customColor == true
end

-- Every plate type compiles its own look from its settings view (the color of neutral names has keys of its own).
function Names.Configure(compiled)
    local sharedBy, styles = compiled and compiled.sharedBy, compiled and compiled.styles
    local limits, threatNames, dormant, trackIdentity = {}, false, false, false
    looks = {}
    for _, scope in ipairs(Kinds.List) do
        local view, side = Kinds.Views[scope], Kinds.Side[scope]
        local look = Text.Compile(view, side, scope, sharedBy)
        limits[scope] = NameLimit(view, look, side, styles and styles[scope])
        customNameColors[scope] = Text.CustomNameColor(look)
        looks[scope] = Owning(look, side, view.threatNameColor)
        if looks[scope] and not look.colors then trackIdentity = true end
        dormant = dormant or not looks[scope]
        threatNames = threatNames or Kinds.Skinned[scope] and view.threatNameColor == true
    end
    Names.limits = limits
    Names.threatNames = private.EasyFeatures and threatNames
    private.Layout.NameLimits()
    Names.inUse = next(looks) ~= nil
    for _, state in pairs(states) do state.look = nil end
    if not Names.inUse then
        RestoreInactive()
    elseif dormant then
        ReleaseDormant()
    end
    if Names.inUse and not hooked then
        hooked = true
        hooksecurefunc("CompactUnitFrame_UpdateName", is1202 and HasSecret and OnNativeTint or OnNativeName)
    end
    if Names.threatNames and not threatHooked then
        threatHooked = true
        hooksecurefunc("CompactUnitFrame_UpdateName", private.EasyFeatures.NativeName)
    end
    SyncRestriction(trackIdentity)
end

function Names.Apply(uf, prefix, unit, kind, scope)
    local state = states[uf]
    scope = scope or PlateScope(uf)
    local look = scope and looks and looks[scope]
    local enabled = Names.inUse and look and unit and M.config[prefix]
    if enabled and look.realmOnly and kind ~= "friendlyPlayer" and kind ~= "enemyPlayer" then enabled = false end
    -- Other skin events do no native text/color work on an unchanged look.
    if enabled and state and state.unit == unit and state.look == look then return end
    secretEpochs[uf] = nil
    if not enabled and (not state or not state.formatted and not state.tinted) then
        if state and state.unit then state.unit, state.scope, state.look = nil, nil, nil end
        return
    end
    local label = Safe(uf)
    if not label then return end
    if not enabled then
        Restore(state, label)
        state.look = nil
        -- A dormant plate type's replayed restore ends its unit mapping.
        if scope ~= state.scope or not look then state.unit, state.scope = nil, nil end
        return
    end
    -- Blizzard can reveal this label or resolve its name after acquisition.
    -- Remember the binding so its first ordinary native update can paint it.
    if not state then state = {} states[uf] = state end
    if state.unit ~= unit then Clear(state) elseif state.scope ~= scope then state.look = nil end
    state.unit, state.scope = unit, scope
    local override = uf.UpdateNameOverride
    if IsSecret(override) or override then return end
    local shown = label:IsShown()
    if IsSecret(shown) or not shown then return end
    if look.fixedTint and not state.formatted then return ColorOnly(uf, state, label, look) end
    local current = label:GetText()
    if IsSecret(current) then
        if look.colors then return ColorOnly(uf, state, label, look) end
        if state.tinted then RestoreColor(state, label) end
        ForgetPlain(state)
        state.look = look
        return
    end
    if state.nativeDirty or state.raw == nil or current ~= state.output and current ~= state.raw then
        Capture(state, label, current, look)
    end
    Paint(uf, state, label, look)
end

function Names.Begin(uf)
    secretEpochs[uf] = nil
    local state = states[uf]
    if state then Clear(state) end
end

function Names.Invalidate(uf)
    secretEpochs[uf] = nil
    local state = states[uf]
    if state then state.look, state.tintRevision = nil, nil end
end

function Names.ColorOwnerChanged(uf, acquired)
    secretEpochs[uf] = nil
    local state = states[uf]
    if not state then return end
    if acquired and state.tinted then
        local label = Safe(uf)
        if label then RestoreColor(state, label) end
    end
    -- The native hook may have captured the NPC tint while formatting text.
    -- Read the released color before applying or later undoing a shared tint.
    state.look, state.colorDirty, state.tintRevision = nil, state.captured, nil
end

function Names.Suspend(uf)
    secretEpochs[uf] = nil
    local state = states[uf]
    if not state then return end
    state.unit = nil
    if not state.formatted and not state.tinted then return end
    if Safe(uf) then Restore(state, uf.name) else Names.pendingRestore = true end
end

function Names.Release(uf)
    secretEpochs[uf] = nil
    local state = states[uf]
    if not state then return end
    if state.formatted or state.tinted then
        local label = Safe(uf)
        if label then
            -- A color-only lease never owned the text. Release drops the whole binding below.
            if state.formatted then Restore(state, label) else RestoreColor(state, label) end
        end
    end
    -- Removal retires identity even when combat/forbidden state blocks restore.
    -- Reusing the same unit token must capture the next native occupant.
    Clear(state)
end
