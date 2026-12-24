local _, NS = ...

-- Reversible skins for foreign Blizzard controls. Adapters choose a named
-- template API (ThreeSlice, UIPanel button, tab, or search box), may group
-- controls by owner, and can Refresh, Enable, Disable, or disable that owner.
-- All ownership is external; this module never adds fields or scripts to the
-- foreign frame.
local weakKeys = { __mode = "k" }
local ControlSkin = {
    states = setmetatable({}, weakKeys),
    owners = {},
}
NS.ControlSkin = ControlSkin

local TrackTabMotion = function() end
function ControlSkin.SetTabMotionProvider(track) TrackTabMotion = track end
local Safety = NS.Safety
local Checkmarks = NS.Checkmarks
local WindowActionSkin = NS.WindowActionSkin
local states = ControlSkin.states
local pairs, type, tonumber = pairs, type, tonumber

local nineSlicePieces = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center",
}

local regionSets = {
    threeSlice = { "Left", "Center", "Right" },
    button = { "Left", "Middle", "Right", "Center" },
    minimalTab = { "Left", "Middle", "Right" },
    panelTab = {
        "Left", "Middle", "Right",
        "LeftActive", "MiddleActive", "RightActive",
        "LeftHighlight", "MiddleHighlight", "RightHighlight",
    },
    searchBox = {
        "Left", "Middle", "Right", "Background", "Backdrop",
        "LeftTex", "MiddleTex", "RightTex",
    },
}

-- Spec keys that describe cosmetics or one-shot state, not the surface.
local nonSurfaceSpecKeys = { active = true, regions = true, nineSlices = true }
local cosmeticListKeys = { "regions", "nineSlices" }
local ownedStateKeys = { "highlight", "pushed", "disabled" }

local function IsProtected(target, allowImplicitProtected)
    return not Safety.CanCreateRegions(target, allowImplicitProtected)
end

local function AccessibleNumber(region, method)
    return tonumber(Safety.Read(region, method))
end

local function Wipe(target)
    for key in pairs(target) do target[key] = nil end
    return target
end

-- The surface part of a caller spec, copied into the control's own table.
-- That table is also the Surface spec (Surface reads it on every refresh),
-- so it is rewritten here only right before the control is painted again.
local function CopySpec(spec, target)
    if spec == target then return target end
    target = Wipe(target or {})
    for key, value in pairs(spec) do
        if not nonSurfaceSpecKeys[key] then
            target[key] = value
        end
    end
    return target
end

-- Snapshot of the caller's extra region lists, reusing the previous lists.
-- Returns nil without allocating when the spec names no extra regions or slices.
local function CopyCosmeticSpec(spec, target)
    local hasRegions = spec and type(spec.regions) == "table"
    local hasSlices = spec and type(spec.nineSlices) == "table"
    if not hasRegions and not hasSlices then
        if target then
            target.regions, target.nineSlices = nil, nil
        end
        return target
    end
    target = target or {}
    for index = 1, #cosmeticListKeys do
        local key = cosmeticListKeys[index]
        local source = spec[key]
        if type(source) == "table" then
            local list = Wipe(target[key] or {})
            for position = 1, #source do
                list[position] = source[position]
            end
            target[key] = list
        else
            target[key] = nil
        end
    end
    return target
end

local function OwnerSet(owner)
    if owner == nil then
        return nil
    end
    local set = ControlSkin.owners[owner]
    if not set then
        set = setmetatable({}, weakKeys)
        ControlSkin.owners[owner] = set
    end
    return set
end

local function BindOwner(target, state, owner)
    if state.owner ~= nil and state.owner ~= owner then
        local oldSet = ControlSkin.owners[state.owner]
        if oldSet then
            oldSet[target] = nil
        end
    end
    state.owner = owner
    local set = OwnerSet(owner)
    if set then
        set[target] = true
    end
end

local function GetState(target, kind, owner)
    local state = states[target]
    if not state then
        state = {
            kind = kind,
            enabled = false,
        }
        states[target] = state
    elseif state.kind ~= kind then
        return nil, "control already uses a different skin kind"
    end
    local set = ControlSkin.owners[owner]
    if state.owner ~= owner or not set or not set[target] then BindOwner(target, state, owner) end
    return state
end

local function FadeRegion(state, region, tab, names, index)
    if not Safety.Public(region) or type(region) ~= "table" then return false end
    local faded = state.faded
    if not faded then
        faded = setmetatable({}, weakKeys)
        state.faded = faded
    end
    local alpha = Safety.Read(region, "GetAlpha")
    if type(alpha) ~= "number" or type(region.SetAlpha) ~= "function" then return false end
    if tab and state.tabArt then return state.tabArt.Fade(tab, region, names, index, state, alpha) end
    if faded[region] == nil then faded[region] = alpha end
    if alpha ~= 0 then region:SetAlpha(0) end
    return true
end

local function FadeNamedRegions(target, state, names)
    if not names then return end
    for index = 1, #names do
        local name = names[index]
        if type(name) == "string" then
            FadeRegion(state, target[name])
        end
    end
end

local function FadeNineSlice(state, nineSlice)
    if type(nineSlice) ~= "table" then
        return
    end
    for index = 1, #nineSlicePieces do
        FadeRegion(state, nineSlice[nineSlicePieces[index]])
    end
end

local function FadeTemplateRegions(target, state, names)
    local faded, public, read = state.faded, Safety.Public, Safety.Read
    for i = 1, #names do
        local region = target[names[i]]
        if type(region) == "table" and public(region) and not (faded and faded[region] and read(region, "GetAlpha") == 0) then
            FadeRegion(state, region, target, names, i)
        end
    end
end

local function ApplyCosmetics(target, state, kind, spec)
    local names = regionSets[kind]
    if names then FadeTemplateRegions(target, state, names) end
    if spec and spec.regions then FadeNamedRegions(target, state, spec.regions) end

    if kind == "searchBox" then
        FadeNineSlice(state, target.NineSlice)
    end
    local nineSlices = spec and spec.nineSlices
    if nineSlices then
        for index = 1, #nineSlices do
            local field = nineSlices[index]
            if type(field) == "string" then
                FadeNineSlice(state, target[field])
            end
        end
    end
end

local function RestoreCosmetics(target, state)
    if state.tabArt then state.tabArt.Restore(target, state) end
    local faded = state.faded
    if not faded then return end
    for region, alpha in pairs(faded) do
        -- Drop ownership before restoring so a texture hook cannot reclaim
        -- our write. Preserve any nonzero value installed by another owner.
        faded[region] = nil
        if (not state.tabArt or state.tabArt.Owns(target, region)) and AccessibleNumber(region, "GetAlpha") == 0 then
            region:SetAlpha(alpha)
        end
    end
end

-- A native slot can be unreadable. Never store or compare a secret texture.
local ReadSpecialTexture = Safety.Read

local function SnapshotButtonState(button, state)
    if state.nativeCaptured then
        return
    end
    state.nativeCaptured = true
    local native = state.native
    if not native then
        native = {}
        state.native = native
    end
    native.highlight = ReadSpecialTexture(button, "GetHighlightTexture")
    native.pushed = ReadSpecialTexture(button, "GetPushedTexture")
    native.disabled = ReadSpecialTexture(button, "GetDisabledTexture")
    native.highlightBlendMode = Safety.Read(native.highlight, "GetBlendMode")
end

-- The state-texture setters reject nil. A slot that had no native texture
-- keeps our owned texture, which the caller hides.
local function SetSpecialTexture(button, setter, texture, blendMode)
    if texture == nil then
        return false
    end
    if blendMode then
        return Safety.Invoke(button, setter, texture, blendMode)
    end
    return Safety.Invoke(button, setter, texture)
end

local function SetOwnedStateAlpha(surface, alpha)
    if not surface then
        return
    end
    for index = 1, #ownedStateKeys do
        local texture = surface[ownedStateKeys[index]]
        if texture and type(texture.SetAlpha) == "function" then
            texture:SetAlpha(alpha)
        end
    end
end

local function AssignOwnedButtonStates(button, reuseTab, surface)
    surface = surface or NS.Registry.GetSurface(button)
    if not surface or surface.kind ~= "button" then
        return false
    end
    -- Native tabs keep their bindings across selection updates.
    -- A changed texture, highlight blend or layer still takes the native repair.
    if reuseTab then
        if Safety.Read(button, "GetHighlightTexture") ~= surface.highlight or Safety.Read(surface.highlight, "GetBlendMode") ~= "BLEND" then
            SetSpecialTexture(button, "SetHighlightTexture", surface.highlight, "BLEND")
        end
        if Safety.Read(button, "GetPushedTexture") ~= surface.pushed then SetSpecialTexture(button, "SetPushedTexture", surface.pushed) end
        if Safety.Read(button, "GetDisabledTexture") ~= surface.disabled then SetSpecialTexture(button, "SetDisabledTexture", surface.disabled) end
        NS.Surface.RepairOwnedTabLayers(surface)
        return true
    end
    -- SkinOwnedButton has already painted the final opacity for all states.
    -- SetAlpha(1) here also replaces SetVertexColor's alpha in the client,
    -- turning even softFill/off highlights and disabled fills fully opaque.
    -- Re-enabling is handled by that paint; binding must preserve its result.
    local invoke = Safety.Invoke
    if surface.highlight then invoke(button, "SetHighlightTexture", surface.highlight, "BLEND") end
    NS.Surface.EnsureOwnedButtonHighlightLayer(button)
    if surface.pushed then invoke(button, "SetPushedTexture", surface.pushed) end
    if surface.disabled then invoke(button, "SetDisabledTexture", surface.disabled) end
    return true
end

local function ForgetNativeStates(state)
    if state.native then Wipe(state.native) end
    state.nativeCaptured = false
end

local function RestoreButtonStates(button, state)
    local surface = NS.Registry.GetSurface(button)
    if not state.nativeCaptured then
        if state.spec and state.spec.ownedArt and surface and surface.kind == "button" then
            SetOwnedStateAlpha(surface, 0)
            state.ownedStateHidden = true
        end
        return
    end
    local native = state.native
    if surface then
        if ReadSpecialTexture(button, "GetHighlightTexture") == surface.highlight then
            SetSpecialTexture(button, "SetHighlightTexture", native.highlight, native.highlightBlendMode)
        end
        if ReadSpecialTexture(button, "GetPushedTexture") == surface.pushed then
            SetSpecialTexture(button, "SetPushedTexture", native.pushed)
        end
        if ReadSpecialTexture(button, "GetDisabledTexture") == surface.disabled then
            SetSpecialTexture(button, "SetDisabledTexture", native.disabled)
        end
    end
    SetOwnedStateAlpha(surface, 0)
    ForgetNativeStates(state)
end

local function PublicSlice(slice)
    if type(slice) == "table" and Safety.Public(slice) then return slice end
end
local function ActiveSlice(tab)
    return PublicSlice(tab.MiddleActive) or PublicSlice(tab.LeftActive) or PublicSlice(tab.RightActive)
end

-- IsSelected when it answers; otherwise (no method, forbidden or a secret
-- answer) whether the tab shows its active art.
local function DetectSelected(tab)
    local selected = Safety.Read(tab, "IsSelected")
    if type(selected) == "boolean" then
        return selected
    end
    return Safety.Read(ActiveSlice(tab), "IsShown")
end

local function DefaultButtonSpec(kind, spec, target)
    local copy = CopySpec(spec, target)
    local isTab = kind == "minimalTab" or kind == "panelTab"
    copy.panelTab = kind == "panelTab" and not spec.ownedArt or nil
    copy.motionGroup = copy.motionGroup or (isTab and "tabs" or nil)
    copy.role = copy.role or (isTab and "navigation" or "button")
    copy.activeRole = copy.activeRole or (isTab and "navigationActive" or "buttonPrimary")
    if copy.useControlShape == nil then
        copy.useControlShape = true
    end
    if copy.pillHeight == nil then
        copy.pillHeight = kind == "threeSlice" and 32 or 24
    end
    return copy
end

local function DefaultSearchSpec(spec, target)
    local copy = CopySpec(spec, target)
    copy.role = copy.role or "input"
    if copy.useControlShape == nil then
        copy.useControlShape = true
    end
    copy.pillHeight = copy.pillHeight or 20
    return copy
end

local function SkinButtonSurface(button, state, active, reusePaint, nativeSelection)
    if reusePaint then
        local surface = NS.Registry.GetSurface(button)
        -- The painted selection must be the requested one (nil counts as false).
        if surface and surface.kind == "button" and surface.spec == state.spec and surface.visible
            and (surface.active == true) == (state.requestedActive == true)
            and not surface.syncNativeSelected and not surface.pendingVisible and not surface.pendingActive then
            -- Both clients' UIPanelButton_OnShow resets three slice textures, never
            -- the material. Keep the native text repair and the generation check.
            NS.BlizzardYellow.TrackFrame(button)
            return NS.Surface.Ensure(button, state.spec)
        end
    end
    local isTab = state.kind == "minimalTab" or state.kind == "panelTab"
    if isTab then TrackTabMotion(button, state) end
    if active == nil then active = state.requestedActive end
    if active == nil and isTab then active = DetectSelected(button) end
    if nativeSelection and state.spec.panelTab and NS.Surface.IsWarm(button, state.spec, active == true, true) then
        NS.BlizzardYellow.TrackFrame(button)
        return NS.Registry.GetSurface(button)
    end
    return NS.Surface.SkinOwnedButton(button, state.spec, active == true,
        isTab and state.requestedActive == nil, nativeSelection and state.spec.nativeTabSystem, true)
end

local function TrackNativeAssets(button, owner)
    local _, actionKind = Checkmarks.TrackButton(button, owner, true)
    Checkmarks.TrackDropdown(button, owner)
    return actionKind
end

local function MarkApplied(state)
    state.enabled = true
    state.requestGeneration = (state.requestGeneration or 0) + 1
end

local function MarkWindowAction(state, actionKind)
    state.windowAction = true
    state.actionKind = actionKind
    state.enabled = true
end

local fixedButtonSpecs = setmetatable({}, { __mode = "k" })

-- The owner supplies an immutable spec; native assets and bindings still refresh.
-- reusePaint: the owner verified that its template never rewrites the owned
-- fill or the highlight/pushed/disabled slot art, so a warm re-apply of the
-- same spec (also an active one) keeps the current material paint. Native art,
-- slot bindings and faded slices are still repaired on every apply.
function ControlSkin.MarkFixedButtonSpec(spec, reusePaint)
    fixedButtonSpecs[spec] = reusePaint and "stablePaint" or true
    return spec
end

-- True when button already shows a reusePaint spec for owner: applied (not as
-- a window action), visible, painted for the current settings generation in
-- the requested selection, with nothing deferred by combat. Owned state only,
-- no native read: a caller that skips its apply on true keeps the native
-- repairs (slot art, faded slices) its template needs.
function ControlSkin.IsWarm(button, owner, spec)
    local state = states[button]
    if not state or not state.enabled or state.windowAction or state.owner ~= owner
        or spec == nil or state.fixedSpec ~= spec or fixedButtonSpecs[spec] ~= "stablePaint" then return false end
    return NS.Surface.IsWarm(button, state.spec, state.requestedActive == true)
end

-- The two immutable specs differ only in active. Keep the requested state
-- in sync with the paint so an owner refresh preserves the new selection.
function ControlSkin.SwitchFixedSelection(button, owner, specs, active)
    if not ControlSkin.IsWarm(button, owner, specs[not active]) then return false end
    local state = states[button]
    if state.kind ~= "button" or not NS.Surface.SetActive(button, active, nil, true) then return false end
    state.fixedSpec, state.requestedActive = specs[active], active
    return true
end

local function ApplyButtonNow(button, owner, kind, spec)
    if kind == "tab" then kind = ActiveSlice(button) and "panelTab" or "minimalTab" end
    -- An ownedArt control has no native asset to track (PublicAPI.lua).
    local actionKind = not spec.ownedArt and TrackNativeAssets(button, owner) or nil
    local prior = states[button]
    -- For immutable controls keep the generation and owner checks. Repair
    -- native slots, text and slices even when their material is current.
    local bound = prior and fixedButtonSpecs[spec] == "stablePaint" and ControlSkin.owners[owner]
    if bound and bound[button] and prior.owner == owner and prior.enabled and prior.fixedSpec == spec and prior.kind == kind
        and not actionKind and not prior.windowAction and prior.nativeCaptured
        and not NS.IsCombatLocked()
        and NS.Surface.IsWarm(button, prior.spec, prior.requestedActive == true) then
        NS.BlizzardYellow.TrackFrame(button)
        if AssignOwnedButtonStates(button, prior.spec.panelTab) then
            if prior.cosmeticSpec then ApplyCosmetics(button, prior, kind, spec)
            else FadeTemplateRegions(button, prior, regionSets[kind]) end
            MarkApplied(prior)
            return prior
        end
    end
    local tab = (spec.nativeTabSystem or kind == "panelTab") and prior
    -- An immutable tab may just have received its selection callback.
    -- The initial paint and changes of owner still rebuild.
    local reuseTabPaint = tab and tab.enabled and tab.owner == owner and tab.fixedSpec == spec and not tab.windowAction
    local state, reason = GetState(button, kind, owner)
    if not state then return nil, reason end

    local reusePaint = state.enabled and state.fixedSpec == spec and fixedButtonSpecs[spec] == "stablePaint"
    if state.fixedSpec ~= spec then
        state.spec = DefaultButtonSpec(kind, spec, state.spec)
        state.cosmeticSpec = CopyCosmeticSpec(spec, state.cosmeticSpec)
        state.requestedActive = spec.active
        state.fixedSpec = fixedButtonSpecs[spec] and spec or nil
    end
    if actionKind then
        local action, actionReason = WindowActionSkin.Apply(button, owner, actionKind)
        if not action then return nil, actionReason or "window action unavailable" end
        MarkWindowAction(state, actionKind)
        MarkApplied(state)
        return state
    end

    state.windowAction = false
    state.actionKind = nil
    local ownedArt = spec.ownedArt == true
    if ownedArt and state.ownedStateHidden then
        local existing = NS.Registry.GetSurface(button)
        if existing then
            SetOwnedStateAlpha(existing, 1)
            existing.btnPaintGen = nil
        end
        state.ownedStateHidden = nil
    end
    if not ownedArt then SnapshotButtonState(button, state) end
    local surface, surfaceReason = SkinButtonSurface(button, state, nil, reusePaint, reuseTabPaint)
    if not surface then
        ForgetNativeStates(state)
        return nil, surfaceReason or "surface unavailable"
    end
    if not ownedArt and not AssignOwnedButtonStates(button, reuseTabPaint or state.spec.panelTab, surface) then
        ForgetNativeStates(state)
        return nil, surfaceReason or "surface unavailable"
    end
    if not ownedArt or spec.regions or spec.nineSlices then
        ApplyCosmetics(button, state, kind, spec)
    end

    MarkApplied(state)
    return state
end

local function ApplySearchNow(searchBox, owner, spec)
    local state, reason = GetState(searchBox, "searchBox", owner)
    if not state then return nil, reason end
    state.spec = DefaultSearchSpec(spec, state.spec)
    state.cosmeticSpec = CopyCosmeticSpec(spec, state.cosmeticSpec)
    local surface, surfaceReason = NS.Surface.Attach(searchBox, state.spec)
    if not surface then
        return nil, surfaceReason or "surface unavailable"
    end
    ApplyCosmetics(searchBox, state, "searchBox", spec)
    MarkApplied(state)
    return state
end

-- Only genuinely unprotected controls pass during combat. Their cosmetic
-- refresh stays on the opening/update path and needs no deferred job.
local function RunForControl(target, allowImplicitProtected, apply, a, b, c, checked)
    if not target then return nil, "invalid control" end
    if not checked and IsProtected(target, allowImplicitProtected) then
        return nil, "protected control"
    end
    if type(target.CreateTexture) ~= "function" then return nil, "invalid control" end
    return apply(target, a, b, c)
end

local emptySpec = {}

local function ApplyButtonKind(button, owner, spec, kind, checked)
    spec = spec or emptySpec
    return RunForControl(button, spec.allowImplicitProtected, ApplyButtonNow, owner, kind, spec, checked)
end

function ControlSkin.ApplyThreeSliceButton(button, owner, spec, checked)
    return ApplyButtonKind(button, owner, spec, "threeSlice", checked)
end

function ControlSkin.ApplyButton(button, owner, spec, checked)
    return ApplyButtonKind(button, owner, spec, "button", checked)
end

ControlSkin.ApplyUIPanelButton = ControlSkin.ApplyButton

function ControlSkin.ApplyMinimalTab(tab, owner, spec)
    return ApplyButtonKind(tab, owner, spec, "minimalTab")
end

function ControlSkin.ApplyPanelTab(tab, owner, spec)
    return ApplyButtonKind(tab, owner, spec, "panelTab")
end

function ControlSkin.ApplyTab(tab, owner, spec)
    if not Safety.Public(tab) then return nil, "invalid tab" end
    return ApplyButtonKind(tab, owner, spec, "tab")
end

function ControlSkin.ApplySearchBox(searchBox, owner, spec)
    spec = spec or emptySpec
    return RunForControl(searchBox, spec.allowImplicitProtected, ApplySearchNow, owner, spec)
end

-- Button skins follow a native window action (returns nil and its kind) or
-- (re)assign the owned state textures. A refresh also drops an action layer
-- whose native art kit has changed to a non-action family.
local function RepaintButton(target, state, active, dropStaleAction, nativeSelection)
    local actionKind = not (state.spec and state.spec.ownedArt)
        and TrackNativeAssets(target, state.owner) or nil
    if actionKind then
        return nil, actionKind
    end
    if dropStaleAction and state.windowAction then
        WindowActionSkin.Disable(target, state.owner)
    end
    state.windowAction = false
    state.actionKind = nil
    local ownedArt = state.spec and state.spec.ownedArt == true
    if ownedArt and state.ownedStateHidden then
        local existing = NS.Registry.GetSurface(target)
        if existing then
            SetOwnedStateAlpha(existing, 1)
            existing.btnPaintGen = nil
        end
        state.ownedStateHidden = nil
    end
    -- A disabled control may have been restyled by Blizzard or another addon.
    -- Capture that current cooperative state before our textures are assigned
    -- again so the next Disable restores the latest owner, not our old skin.
    if not ownedArt then SnapshotButtonState(target, state) end
    local surface, reason = SkinButtonSurface(target, state, active, nil, nativeSelection)
    if not surface then
        return false, reason or "surface unavailable"
    end
    if not ownedArt and not AssignOwnedButtonStates(target, state.spec.panelTab, surface) then
        return false, reason or "surface unavailable"
    end
    return true
end

local function RefreshNow(target, state, active, nativeSelection)
    if not state.enabled then
        return false, "disabled"
    end
    if state.kind == "searchBox" then
        local surface, reason = NS.Surface.Attach(target, state.spec)
        if not surface then
            return false, reason or "surface unavailable"
        end
    else
        local painted, detail = RepaintButton(target, state, active, true, nativeSelection)
        if painted == nil then
            if state.nativeCaptured then RestoreButtonStates(target, state) end
            local action, reason = WindowActionSkin.Apply(target, state.owner, detail)
            if not action then return false, reason or "window action unavailable" end
            MarkWindowAction(state, detail)
            return true
        elseif not painted then
            return false, detail
        end
    end
    if not (state.spec and state.spec.ownedArt == true) or state.cosmeticSpec then
        ApplyCosmetics(target, state, state.kind, state.cosmeticSpec)
    end
    return true
end

local function AllowsImplicit(state)
    return state.spec and state.spec.allowImplicitProtected
end

-- A repeated selection can reset native text, slices, or button state textures.
-- A failed repair leaves the full refresh to the caller.
function ControlSkin.RepairBindings(target, settlePanel)
    local state = ControlSkin.states[target]
    if not state or not state.enabled or state.windowAction or IsProtected(target, AllowsImplicit(state)) then
        return false
    end
    if settlePanel and state.spec.panelTab and state.requestedActive == nil then
        local selected = DetectSelected(target)
        local surface = NS.Registry.GetSurface(target)
        if selected ~= nil and surface and (selected == true) ~= (surface.active == true) then
            return ControlSkin.Refresh(target, selected == true, true)
        end
    end
    if not state.spec.ownedArt then NS.BlizzardYellow.TrackFrame(target) end
    -- PanelTemplates can show or replace an entire slice independently of
    -- the three state slots, even twice during a single native opening.
    if state.kind == "panelTab" then
        FadeTemplateRegions(target, state, regionSets.panelTab)
        if state.cosmeticSpec then ApplyCosmetics(target, state, nil, state.cosmeticSpec) end
    elseif state.kind == "button" and state.fixedSpec then
        ApplyCosmetics(target, state, state.kind, state.cosmeticSpec)
    end
    return AssignOwnedButtonStates(target, true)
end

function ControlSkin.Refresh(target, active, nativeSelection)
    local state = ControlSkin.states[target]
    if not state then
        return false, "unknown control"
    end
    local refreshed, reason = RunForControl(target, AllowsImplicit(state), RefreshNow, state, active, nativeSelection)
    if refreshed == nil then
        return false, reason
    end
    return refreshed, reason
end

local function EnableNow(target, state, active)
    if state.kind == "searchBox" then
        local surface, reason = NS.Surface.Attach(target, state.spec)
        if not surface then
            return nil, reason or "surface unavailable"
        end
    else
        local painted, detail = RepaintButton(target, state, active, false)
        if painted == nil then
            local action, reason = WindowActionSkin.Apply(target, state.owner, detail)
            if not action then return nil, reason or "window action unavailable" end
            MarkWindowAction(state, detail)
            return true
        elseif not painted then
            ForgetNativeStates(state)
            return nil, detail
        end
    end
    if not (state.spec and state.spec.ownedArt == true) or state.cosmeticSpec then
        ApplyCosmetics(target, state, state.kind, state.cosmeticSpec)
    end
    MarkApplied(state)
    return true
end

function ControlSkin.Enable(target, active)
    local state = ControlSkin.states[target]
    if not state then
        return false, "unknown control"
    end
    local enabled, reason = RunForControl(target, AllowsImplicit(state), EnableNow, state, active)
    if enabled == nil then
        return false, reason
    end
    return enabled, reason
end

local function DisableNow(target, state)
    Checkmarks.UntrackDropdown(target)
    if state.windowAction then
        Checkmarks.UntrackButton(target, state.owner)
        state.windowAction = false
        state.actionKind = nil
    elseif state.kind ~= "searchBox" then
        RestoreButtonStates(target, state)
    end
    RestoreCosmetics(target, state)
    NS.Surface.SetNativeStateSync(target, false)
    NS.Surface.SetVisible(target, false)
    state.enabled = false
    return true
end

function ControlSkin.Disable(target)
    local state = ControlSkin.states[target]
    if not state then
        return false, "unknown control"
    end
    local disabled, reason = RunForControl(target, AllowsImplicit(state), DisableNow, state)
    if disabled == nil then
        return false, reason
    end
    return disabled, reason
end

local function RefreshOwnerNow(owner)
    local set = ControlSkin.owners[owner]
    if not set then return end
    for target in pairs(set) do
        local state = ControlSkin.states[target]
        if state and state.enabled and not IsProtected(target, AllowsImplicit(state)) then
            RefreshNow(target, state)
        end
    end
end

local function DisableOwnerNow(owner, requests)
    local set = ControlSkin.owners[owner]
    if not set then return end
    for target in pairs(set) do
        local state = ControlSkin.states[target]
        if state and (not requests or requests[target] == state.requestGeneration)
            and not IsProtected(target, AllowsImplicit(state)) then
            DisableNow(target, state)
            set[target] = nil
        end
    end
    if next(set) == nil then ControlSkin.owners[owner] = nil end
end

-- Owner-wide work shares one key per owner, so a later request replaces a
-- pending one.
local function RunOwnerOperation(owner, operation)
    if not NS.IsCombatLocked() then
        operation(owner)
        return true
    end
    -- Snapshot only a deferred release. A control reapplied in combat keeps
    -- its newer request; the owner's other controls still release normally.
    local requests
    if operation == DisableOwnerNow then
        requests = {}
        for target in pairs(ControlSkin.owners[owner]) do
            requests[target] = ControlSkin.states[target].requestGeneration
        end
    end
    local ran, reason = NS.CombatGate.RunOrDefer("controlskin-owner:" .. tostring(owner), function()
        operation(owner, requests)
    end)
    return ran == true, reason
end

function ControlSkin.RefreshOwner(owner)
    if not ControlSkin.owners[owner] then
        return true
    end
    return RunOwnerOperation(owner, RefreshOwnerNow)
end

function ControlSkin.DisableOwner(owner)
    Checkmarks.UntrackOwner(owner)
    if not ControlSkin.owners[owner] then
        return true
    end
    return RunOwnerOperation(owner, DisableOwnerNow)
end

function ControlSkin.IsApplied(target)
    local state = ControlSkin.states[target]
    return state ~= nil and state.enabled == true
end

function ControlSkin.GetKind(target)
    local state = ControlSkin.states[target]
    return state and state.kind or nil
end

function ControlSkin.GetOwner(target)
    local state = ControlSkin.states[target]
    return state and state.enabled and state.owner or nil
end
