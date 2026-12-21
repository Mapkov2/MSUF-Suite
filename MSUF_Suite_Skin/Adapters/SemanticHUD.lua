local _, NS = ...

-- Exact semantic HUD adapters, verified clean-room against
-- Gethe/wow-ui-source upstream/live at
-- 027d26c3406d3de2cbd2b1f67d468fe033a1bcd4:
--
--   Blizzard_CooldownViewer/CooldownViewer.lua
--   Blizzard_CooldownViewer/CooldownViewer.xml
--
-- Blizzard_FrameXML/LossOfControlFrame.xml and .lua match on live 1b7e7107
-- and forever d3c9f5a2. Blizzard owns visibility, layout, spell data, text
-- contents, timing and animation. Styling never runs on a countdown tick.
local SemanticHUD = {
    hooks = {},
    waitingForCooldownViewer = false,
    surfaceRecords = setmetatable({}, { __mode = "k" }),
}
NS.SemanticHUD = SemanticHUD

local Field = NS.Safety.Field
local Public = NS.Safety.Public
local Call = NS.Safety.Call
local HasMethod = NS.Safety.HasMethod
local Dispatch = NS.Safety.Dispatch
local Kit = NS.AdapterKit

local DEFAULT_OWNER = "blizzardWindows"
local COOLDOWN_ADDON = "Blizzard_CooldownViewer"
local ICON_OVERLAY_ATLAS = "UI-HUD-CoolDownManager-IconOverlay"
local MAX_ACTIVE_ITEMS = 64
local MAX_OVERLAY_REGIONS = 16

-- Owner state per parent owner; deferral keys are semantic-hud:<owner>:<suffix>.
local Owners = Kit.NewOwners({
    prefix = "semantic-hud",
    default = DEFAULT_OWNER,
    keyField = "parentOwner",
    surfaces = true,
    init = function(state, parentOwner) state.skinOwner = tostring(parentOwner) .. ":semantic-hud" end,
})
SemanticHUD.owners = Owners.owners
local RunOrDefer = Owners.RunOrDefer

local LOC_SURFACE_SPEC = {
    role = "popup",
    radius = 6,
    windowCorners = true,
    ownedArt = true,
    motion = false, -- Blizzard animates the whole alert, including its fade-out.
    inset = 0,
    allowImplicitProtected = true,
}

local BAR_SURFACE_SPEC = {
    role = "status",
    shape = "continuous",
    radius = 3,
    inset = 0,
    allowImplicitProtected = true,
}

local viewerDefinitions = {
    { name = "BuffBarCooldownViewer", mixin = "BuffBarCooldownViewerMixin", kind = "bar" },
    { name = "BuffIconCooldownViewer", mixin = "BuffIconCooldownViewerMixin", kind = "icon" },
    { name = "EssentialCooldownViewer", mixin = "EssentialCooldownViewerMixin", kind = "icon" },
    { name = "UtilityCooldownViewer", mixin = "UtilityCooldownViewerMixin", kind = "icon" },
}

local lifecycleMethods = {
    "OnAcquireItemFrame",
    "RefreshLayout",
    "OnShow",
}

local function WeakMap()
    return setmetatable({}, { __mode = "k" })
end

local function CategoryEnabled()
    return NS.GenericWindows.IsCategoryEnabled("hud") ~= false
end

-- The Suite cooldown manager turns Blizzard's viewers off or runs them
-- invisibly; while it runs the viewers stay unstyled (Core/SuiteOwnership.lua).
-- Apply asks the Suite; the viewer hooks reuse that answer.
local function CooldownsOwned(ask)
    local ownership = NS.SuiteOwnership
    if ask then return ownership.Owns("cooldownViewers") end
    return ownership.Owned("cooldownViewers")
end

local function CosmeticOwnerAvailable(region, owner)
    if not NS.Safety.CanDecorate(region, true) then return false end
    local current = NS.Cosmetics.GetOwner(region)
    return current == nil or current == owner
end

local function FadeExact(region, owner)
    if not CosmeticOwnerAvailable(region, owner) then
        return false, "already owned"
    end
    local applied = NS.Cosmetics.Fade(region, owner)
    return applied == true, applied and "applied" or "native"
end

local function SurfaceOwnerAvailable(target, owner, spec)
    if not NS.Safety.CanCreateRegions(target, true) then
        return false
    end
    local existing = NS.Registry.GetSurface(target)
    if not existing then return true end
    local record = SemanticHUD.surfaceRecords[target]
    return record ~= nil
        and record.surface == existing
        and record.spec == spec
        and (record.owner == nil or record.owner == owner)
        and existing.spec == spec
end

local function AttachOwnedSurface(state, target, spec)
    if not state.active or NS.IsCombatLocked()
        or not SurfaceOwnerAvailable(target, state.skinOwner, spec) then
        return false, "already owned"
    end

    local existing = NS.Registry.GetSurface(target)
    if existing then
        -- SurfaceOwnerAvailable verified this is our released record.
        if NS.Surface.SetVisible(target, true) ~= true then
            return false, "protected"
        end
        SemanticHUD.surfaceRecords[target].owner = state.skinOwner
        state.surfaces[target] = existing
        return true, "restored"
    end

    local surface, reason = NS.Surface.Attach(target, spec)
    if not surface then return false, reason or "unsupported" end
    SemanticHUD.surfaceRecords[target] = {
        surface = surface,
        spec = spec,
        owner = state.skinOwner,
    }
    state.surfaces[target] = surface
    return true, "applied"
end

local function IsAnonymousOverlay(region)
    return Call(region, "GetObjectType") == "Texture"
        and Call(region, "GetName") == nil
        and Call(region, "GetAtlas") == ICON_OVERLAY_ATLAS
end

local function FirstOverlay(...)
    -- The exact Retail templates have only a handful of regions. Keep even
    -- this local exact search bounded so a foreign replacement cannot turn it
    -- into an unbounded traversal.
    for index = 1, math.min(select("#", ...), MAX_OVERLAY_REGIONS) do
        local region = select(index, ...)
        if IsAnonymousOverlay(region) then return region end
    end
    return nil
end

-- The overlay is a fixed template region of each pooled item frame.
local overlays = WeakMap()

local function FindIconOverlay(frame)
    if not frame then return nil end
    local overlay = overlays[frame]
    if not overlay then
        overlay = FirstOverlay(Call(frame, "GetRegions"))
        overlays[frame] = overlay
    end
    return overlay
end

local function ViewerDefinition(viewer)
    for index = 1, #viewerDefinitions do
        local definition = viewerDefinitions[index]
        if _G[definition.name] == viewer then return definition end
    end
    return nil
end

local function IconOwnerAvailable(button, owner, overlay)
    if not NS.Safety.CanCreateRegions(button, true) or not CosmeticOwnerAvailable(overlay, owner) then
        return false
    end
    local current = NS.IconSkin.GetOwner(button)
    return current == nil or current == owner
end

local function SkinExactIcon(state, button, icon, overlay)
    if not state.active or NS.IsCombatLocked()
        or not button or not icon or not overlay
        or not IconOwnerAvailable(button, state.skinOwner, overlay) then
        return false
    end
    -- The kit's scratch spec: no table per icon. The overlay is white frame
    -- art (CooldownViewer.xml), not a quality colour.
    return Kit.SkinItemIcon(button, state.skinOwner, icon, overlay, true, false)
end

local function SkinIconItem(state, item)
    if not NS.SuiteCore().Safety.CanAccessFrame(item) then return false end
    return SkinExactIcon(state, item, Field(item, "Icon"), FindIconOverlay(item))
end

local function SkinBarItem(state, item)
    local canAccessFrame = NS.SuiteCore().Safety.CanAccessFrame
    if not canAccessFrame(item) then return false end
    local iconFrame, bar = Field(item, "Icon"), Field(item, "Bar")
    if not canAccessFrame(iconFrame) or not canAccessFrame(bar) then return false end
    local icon = Field(iconFrame, "Icon")
    local overlay = FindIconOverlay(iconFrame)
    local barBackground = Field(bar, "BarBG")
    if not iconFrame or not icon or not overlay or not bar or not barBackground then
        return false
    end

    -- Preflight all three ownership domains before mutating any of them.
    if not IconOwnerAvailable(iconFrame, state.skinOwner, overlay)
        or not SurfaceOwnerAvailable(bar, state.skinOwner, BAR_SURFACE_SPEC)
        or not CosmeticOwnerAvailable(barBackground, state.skinOwner) then
        return false
    end

    local iconApplied = SkinExactIcon(state, iconFrame, icon, overlay)
    local surfaceApplied = AttachOwnedSurface(state, bar, BAR_SURFACE_SPEC)
    local backgroundFaded = FadeExact(barBackground, state.skinOwner)
    return iconApplied or surfaceApplied == true or backgroundFaded == true
end

local function ApplyViewer(state, viewer)
    if not state.active then return false, "disabled" end
    if NS.IsCombatLocked() then return false, "combat" end
    if not CategoryEnabled() then return true, "disabled" end

    local definition = ViewerDefinition(viewer)
    if not definition then return false, "foreign viewer" end
    local pool = Field(viewer, "itemFramePool")
    if not HasMethod(pool, "EnumerateActive") then return false, "missing pool" end

    local skinItem = definition.kind == "bar" and SkinBarItem or SkinIconItem
    local count, styled = 0, 0
    -- ObjectPoolMixin:EnumerateActive() returns object -> true. Only the
    -- object key is touched; the bound keeps a foreign pool walk finite.
    local iterator, invariant, control = pool:EnumerateActive()
    for _ = 1, MAX_ACTIVE_ITEMS do
        local item = iterator(invariant, control)
        if not Public(item) or item == nil then break end
        control = item
        count = count + 1
        if skinItem(state, item) then styled = styled + 1 end
    end
    if count > 0 and styled == 0 then return false, "unsupported" end
    return true, styled > 0 and "applied" or "empty"
end

local function RestoreGroup(state)
    NS.IconSkin.DisableOwner(state.skinOwner)
    if state.textColors then Kit.RestoreTextColors(state.textColors) end
    local remaining = WeakMap()
    local restored = true
    for target, surface in pairs(state.surfaces) do
        local record = SemanticHUD.surfaceRecords[target]
        if NS.Registry.GetSurface(target) == surface and record and record.surface == surface
            and record.owner == state.skinOwner then
            if NS.Surface.SetVisible(target, false) == true then
                record.owner = nil
            else
                remaining[target] = surface
                restored = false
            end
        end
    end
    state.surfaces = remaining
    NS.Cosmetics.RestoreOwner(state.skinOwner)
    return restored
end

local editPreview
local samples = WeakMap()

-- Blizzard's FadingFrame rewrites text heights while animating. Region
-- scales persist through that pulse and through SetUpDisplay's new points.
-- Keep the original values outside the widgets and release only our writes.
local Read = NS.Safety.Read
local function SizeProperty(alert, key, region, getter, setter, value)
    local sizes = alert.sizes
    local entry = sizes and sizes[key]
    if not value and not entry then return end
    -- A slider tick or a color change must not rewrite unrelated geometry.
    if value and entry and entry.region == region and entry.applied == value then return end
    if not Kit.CanPaint(region) or not HasMethod(region, setter) then return end
    local current = Read(region, getter)
    if type(current) ~= "number" then return end
    if entry and (entry.region ~= region or math.abs(current - entry.applied) > .001) then
        sizes[key], entry = nil, nil
    end
    if not value then
        if entry then
            region[setter](region, entry.original)
            sizes[key] = nil
        end
    elseif math.abs(current - value) > .001 then
        if not entry then
            if not sizes then sizes = {} alert.sizes = sizes end
            entry = { region = region, original = current }
            sizes[key] = entry
        end
        entry.applied = value
        region[setter](region, value)
    end
end

local function SizeAlert(alert, root, settings)
    local base = NS.Defaults.controlAlert
    local label = settings.fontSize / base.fontSize
    local timer = settings.countdownSize / base.countdownSize
    if label == 1 and timer == 1 and settings.iconSize == base.iconSize and not alert.sizes then return end
    local field = NS.SuiteCore().Safety.Field
    local icon = field(root, "Icon")
    -- Center offsets are in the region's own units. Move the icon with
    -- the larger line but keep its rendered diameter independent of it.
    local scale = math.max(1, label, timer)
    local size = settings.iconSize / scale
    if size == base.iconSize then size = nil end
    SizeProperty(alert, "icon", icon, "GetScale", "SetScale", scale ~= 1 and scale)
    SizeProperty(alert, "width", icon, "GetWidth", "SetWidth", size)
    SizeProperty(alert, "height", icon, "GetHeight", "SetHeight", size)
    SizeProperty(alert, "label", field(root, "AbilityName"), "GetScale", "SetScale", label ~= 1 and label)
    SizeProperty(alert, "timer", field(root, "TimeLeft"), "GetScale", "SetScale", timer ~= 1 and timer)
    if alert.sizes and not next(alert.sizes) then alert.sizes = nil end
end

local function RestoreAlert(state)
    if not state.alert then return true end
    if state.alert.sizes then SizeAlert(state.alert, LossOfControlFrame, NS.Defaults.controlAlert) end
    if not RestoreGroup(state.alert) then return false end
    state.alert = nil
    if editPreview then editPreview:Hide() end
    return true
end

local function RestoreVisuals(state)
    if NS.IsCombatLocked() then return false, "combat" end
    local alertRestored = RestoreAlert(state)
    local restored = RestoreGroup(state) and alertRestored
    return restored, restored and "restored" or "protected"
end

local alertSettings = { color = {
    danger = true, text = true, title = true, warning = true, success = true, accent = true,
    accentAlt = true, accentBright = true, popup = true, ink = true,
} }
local borders = { none = 0, thin = 1, bold = 2 }
local tints = { danger = true, warning = true, success = true, accent = true }

-- Retain the normal popup material by default. Tinted looks use a dark
-- gradient so the label remains legible even with a bright accent.
local function AlertFill(_, scale)
    local settings = NS.DB.controlAlert
    local look = settings.look
    local a = settings.opacity * .01 * (scale or 1)
    if look == "theme" then
        local r, g, b = NS.Theme.GetColor("popup")
        local x, y, z = NS.Theme.GetColor("ink")
        return r, g, b, a, x, y, z, a, NS.DB.theme.gradient, NS.DB.theme.gradientDirection
    end
    if not tints[look] then return 0, 0, 0, a, 0, 0, 0, a, false, "HORIZONTAL" end
    local r, g, b = NS.Theme.GetColor(look)
    return r * .38, g * .38, b * .38, a, r * .07, g * .07, b * .07, a, true, "HORIZONTAL"
end

local function ConfigureAlert(settings)
    local spec = LOC_SURFACE_SPEC
    local minimal = settings.look == "minimal"
    spec.fillVisible = not minimal and settings.opacity > 0
    spec.resolveFill = (settings.look ~= "theme" or settings.opacity < 100) and AlertFill or nil
    spec.border = borders[settings.border] or (minimal and 0 or nil)
    spec.shape = settings.shape == "square" and "square" or nil
end

local function AlertLine(region, owner, glow)
    if not glow then return FadeExact(region, owner) end
    if NS.Cosmetics.GetOwner(region) == owner then NS.Cosmetics.Restore(region, owner) end
    return true
end

local function PaintAlert(alert, root, icon, background, top, bottom)
    local settings, owner = NS.DB.controlAlert, alert.skinOwner
    if settings.iconBorder then
        if not SkinExactIcon(alert, root, icon, background) then return false end
    else
        NS.IconSkin.DisableOwner(owner)
        if not FadeExact(background, owner) then return false end
    end
    if not AlertLine(top, owner, settings.glow) or not AlertLine(bottom, owner, settings.glow) then return false end
    local safety, label = NS.SuiteCore().Safety, settings.label
    if label == "default" then label = tints[settings.look] and settings.look or "danger" end
    local time = safety.Field(root, "TimeLeft")
    Kit.SetTextColor(alert.textColors, safety.Field(root, "AbilityName"), label)
    Kit.SetTextColor(alert.textColors, safety.Field(time, "NumberText"), settings.countdown)
    Kit.SetTextColor(alert.textColors, safety.Field(time, "SecondsText"), settings.countdown)
    SizeAlert(alert, root, settings)
    return true
end

local function PaintSample(sample, alert)
    NS.Surface.Attach(sample, LOC_SURFACE_SPEC)
    PaintAlert(alert, sample, sample.Icon, sample.blackBg, sample.RedLineTop, sample.RedLineBottom)
end

local function RefreshAlertSamples()
    ConfigureAlert(NS.DB.controlAlert)
    for sample, alert in pairs(samples) do PaintSample(sample, alert) end
end

local function RefreshAlertColors()
    RefreshAlertSamples()
    for _, state in pairs(SemanticHUD.owners) do
        if state.active and state.alert then
            Kit.RefreshTextColors(state.alert.textColors)
            if LOC_SURFACE_SPEC.resolveFill then NS.Surface.Refresh(LossOfControlFrame) end
        end
    end
end

function SemanticHUD.AlertEnabled()
    local db = NS.DB
    return db.enabled ~= false and db.blizzardWindowsEnabled ~= false and db.skins.blizzardWindows ~= false
        and CategoryEnabled() and db.hud.lossOfControl ~= false
end

function SemanticHUD.AlertActive()
    local state = SemanticHUD.owners[DEFAULT_OWNER]
    return state ~= nil and state.active and state.alert ~= nil and SemanticHUD.AlertEnabled()
end

-- Both editors use independent, static samples. Only the live alert reads CC
-- events, spell data or timers. Match the fixed Blizzard template and fonts.
function SemanticHUD.CreateAlertPreview(parent)
    local sample = CreateFrame(parent == UIParent and "Frame" or "Button", nil, parent)
    sample:Hide()
    sample:SetSize(256, 58)
    local icon = sample:CreateTexture(nil, "ARTWORK")
    icon:SetSize(48, 48)
    icon:SetTexture(135860)
    local name = sample:CreateFontString(nil, "ARTWORK", "MovieSubtitleFont")
    local clock = CreateFrame("Frame", nil, sample)
    clock:SetSize(200, 20)
    local time = clock:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    name:SetText(LOSS_OF_CONTROL_DISPLAY_STUN)
    time:SetText("4.2")
    local seconds = clock:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    name:SetTextHeight(22)
    time:SetTextHeight(20)
    seconds:SetTextHeight(20)
    seconds:SetText(LOSS_OF_CONTROL_SECONDS)
    local nameWidth = Read(name, "GetStringWidth") or 0
    local width = math.max(nameWidth,
        (Read(time, "GetStringWidth") or 0) + 6 + (Read(seconds, "GetStringWidth") or 0))
    icon:SetPoint("CENTER", sample, "CENTER", -(6 + width) / 2, 0)
    name:SetPoint("CENTER", sample, "CENTER", 27 + (nameWidth - width) / 2, 11)
    clock:SetPoint("CENTER", sample, "CENTER", 27 + (200 - width) / 2, -12)
    time:SetPoint("LEFT", clock, "LEFT")
    seconds:SetPoint("LEFT", time, "RIGHT", 6, 0)
    sample.Icon, sample.AbilityName, sample.blackBg = icon, name, sample:CreateTexture(nil, "BACKGROUND")
    clock.NumberText, clock.SecondsText = time, seconds
    sample.TimeLeft = clock
    for _, side in ipairs({ "Top", "Bottom" }) do
        local line = sample:CreateTexture(nil, "BACKGROUND")
        line:SetTexture("Interface\\Cooldown\\Loc-RedLine")
        line:SetSize(236, 27)
        if side == "Top" then
            line:SetPoint("BOTTOM", sample, "TOP")
        else
            line:SetPoint("TOP", sample, "BOTTOM")
            line:SetTexCoord(0, 1, 1, 0)
        end
        sample["RedLine" .. side] = line
    end
    samples[sample] = { active = true, skinOwner = "loss-of-control-preview", textColors = Kit.NewTextColors() }
    ConfigureAlert(NS.DB.controlAlert)
    PaintSample(sample, samples[sample])
    NS.Registry.WatchSettings(RefreshAlertColors, alertSettings)
    return sample
end

-- The native frame is normally hidden. A UIParent sibling follows its
-- anchor, even during a drag, without waking the real alert or its timers.
function SemanticHUD.GetAlertEditPreview()
    if not SemanticHUD.AlertActive() or NS.IsCombatLocked() then return nil end
    if not editPreview then
        editPreview = SemanticHUD.CreateAlertPreview(UIParent)
        editPreview:SetAllPoints(LossOfControlFrame)
    end
    return editPreview
end

function SemanticHUD.EnterAlertEditMode()
    if not SemanticHUD.AlertActive() or NS.IsCombatLocked() then return false end
    local api = NS.SuiteCore().HostBridge.EditModeAPI()
    return api and api.EnterEditMode and api.EnterEditMode("MSUF.Blizzard", "lossOfControl") == true
end

-- Prepare even the hidden alert before combat. Its own owner lets the switch
-- restore the native art without releasing or walking any cooldown viewer.
local function SkinLossOfControl(state)
    local hud = NS.DB and NS.DB.hud
    if not CategoryEnabled() or hud and hud.lossOfControl == false then
        return RestoreAlert(state)
    end
    local root, safety = LossOfControlFrame, NS.SuiteCore().Safety
    if not safety.CanAccessFrame(root) then return false end
    local background, icon = safety.Field(root, "blackBg"), safety.Field(root, "Icon")
    local top, bottom = safety.Field(root, "RedLineTop"), safety.Field(root, "RedLineBottom")
    local owner = state.skinOwner .. ":loss-of-control"
    if not SurfaceOwnerAvailable(root, owner, LOC_SURFACE_SPEC)
        or not IconOwnerAvailable(root, owner, background) or not Kit.CanPaint(icon)
        or not CosmeticOwnerAvailable(top, owner) or not CosmeticOwnerAvailable(bottom, owner) then
        return false
    end
    local alert = state.alert or { active = true, skinOwner = owner, surfaces = WeakMap(), textColors = Kit.NewTextColors() }
    state.alert = alert
    -- The shadow is the native backplate. IconSkin replaces it with the
    -- theme border anchored to the moving icon, without reading its texture.
    ConfigureAlert(NS.DB.controlAlert)
    if not AttachOwnedSurface(alert, root, LOC_SURFACE_SPEC)
        or not PaintAlert(alert, root, icon, background, top, bottom) then
        RestoreAlert(state)
        return false
    end
    NS.Surface.Refresh(root)
    NS.Registry.WatchSettings(RefreshAlertColors, alertSettings)
    return true
end

function SemanticHUD.SetAlertOption(key, value)
    if NS.IsCombatLocked() or not Public(key) or not Public(value) then return false end
    local resolved = NS.AlertOptionValue(key, value)
    if resolved == nil then return false end
    local settings = NS.DB.controlAlert
    if settings[key] == resolved then return true end
    settings[key] = resolved
    local state = SemanticHUD.owners[DEFAULT_OWNER]
    if key == "iconSize" or key == "fontSize" or key == "countdownSize" then
        if state and state.active and state.alert then SizeAlert(state.alert, LossOfControlFrame, settings) end
        for sample, alert in pairs(samples) do SizeAlert(alert, sample, settings) end
    else
        if state and state.active then Dispatch(SkinLossOfControl, state) end
        RefreshAlertSamples()
    end
    NS.Registry.NotifyListeners("controlAlert", key)
    return true
end

function SemanticHUD.SetLossOfControlEnabled(enabled)
    if NS.IsCombatLocked() then return false end
    NS.DB.hud.lossOfControl = enabled == true
    local state = SemanticHUD.owners[DEFAULT_OWNER]
    if state and state.active then Dispatch(SkinLossOfControl, state) end
    NS.Registry.NotifyListeners("hud", "lossOfControl")
    return true
end

local function RequestViewerForOwners(viewer)
    if CooldownsOwned(false) then return end
    local definition = ViewerDefinition(viewer)
    if not definition then return end
    for _, state in pairs(SemanticHUD.owners) do
        if state.active then
            -- CombatGate coalesces repeated OnAcquire/RefreshLayout/OnShow
            -- signals per logical owner and exact viewer. ApplyViewer is the
            -- only place that may inspect the pool or mutate UI.
            RunOrDefer(state, definition.name, ApplyViewer, viewer)
        end
    end
end

local function RequestAllViewersForOwners()
    for index = 1, #viewerDefinitions do
        local viewer = _G[viewerDefinitions[index].name]
        if viewer then RequestViewerForOwners(viewer) end
    end
end

-- CooldownViewerMixin:RefreshLayout (which OnShow runs too) is the only place
-- that acquires items, and it calls OnAcquireItemFrame for each one (Retail
-- and Forever). Styling just the acquired item styles each item once per
-- layout pass. In combat the viewer's single deferred pass covers it.
local function RequestItemForOwners(viewer, item)
    if not Public(item) or not item or CooldownsOwned(false) then return end
    local definition = ViewerDefinition(viewer)
    if not definition then return end
    local skinItem = definition.kind == "bar" and SkinBarItem or SkinIconItem
    for _, state in pairs(SemanticHUD.owners) do
        if state.active then
            if NS.IsCombatLocked() then
                RunOrDefer(state, definition.name, ApplyViewer, viewer)
            elseif CategoryEnabled() then
                skinItem(state, item)
            end
        end
    end
end

local function HookViewerMethod(definition, method)
    local key = definition.name .. ":" .. method
    if SemanticHUD.hooks[key] then return end

    local viewer = _G[definition.name]
    -- CreateFromMixins copies methods at every layer, and XML applies the
    -- finished concrete mixin to the already-created global frame. Hook the
    -- exact frame method that self:Method() resolves at runtime, while also
    -- requiring that the matching concrete Retail mixin exposes the contract.
    -- This avoids relying on later changes to CooldownViewerMixin propagating
    -- through either copy boundary.
    local viewerMethod = Field(viewer, method)
    if type(viewerMethod) ~= "function"
        or viewerMethod ~= Field(_G[definition.mixin], method) then
        return
    end
    -- The hooks run inside Blizzard's layout pass, so each request is its own
    -- error boundary.
    if method == "OnAcquireItemFrame" then
        hooksecurefunc(viewer, method, function(self, item)
            if self == viewer then Dispatch(RequestItemForOwners, viewer, item) end
        end)
    else
        -- Once the acquire hook is in place every item is already styled
        -- when RefreshLayout returns; walking the pool would style it twice.
        -- Without it the whole pool is styled here.
        local acquireKey = definition.name .. ":OnAcquireItemFrame"
        hooksecurefunc(viewer, method, function(self)
            if self == viewer and not SemanticHUD.hooks[acquireKey] then
                Dispatch(RequestViewerForOwners, viewer)
            end
        end)
    end
    SemanticHUD.hooks[key] = true
end

local function InstallCooldownHooks()
    -- Four exact viewers times three exact lifecycle methods: never more than
    -- twelve permanent, inert-when-disabled posthooks. In particular, the
    -- BuffBar OnAcquire hook targets its concrete override and therefore runs
    -- only after SetBarContent and SetBarWidth have completed.
    for definitionIndex = 1, #viewerDefinitions do
        local definition = viewerDefinitions[definitionIndex]
        for methodIndex = 1, #lifecycleMethods do
            HookViewerMethod(definition, lifecycleMethods[methodIndex])
        end
    end
end

local function CooldownViewerReady()
    for index = 1, #viewerDefinitions do
        local definition = viewerDefinitions[index]
        local viewer = _G[definition.name]
        local concreteMixin = _G[definition.mixin]
        if type(concreteMixin) ~= "table" then return false end
        for methodIndex = 1, #lifecycleMethods do
            local method = lifecycleMethods[methodIndex]
            if not HasMethod(viewer, method)
                or type(concreteMixin[method]) ~= "function" then
                return false
            end
        end
    end
    return true
end

local function CooldownViewerLoaded()
    return CooldownViewerReady() or NS.Client.IsAddOnLoaded(COOLDOWN_ADDON)
end

local function OnCooldownViewerLoaded()
    SemanticHUD.waitingForCooldownViewer = false
    InstallCooldownHooks()
    RequestAllViewersForOwners()
end

local function ScheduleCooldownViewer()
    if CooldownViewerLoaded() then
        OnCooldownViewerLoaded()
        return true
    end
    if SemanticHUD.waitingForCooldownViewer then return false end
    SemanticHUD.waitingForCooldownViewer = true
    EventUtil.ContinueOnAddOnLoaded(COOLDOWN_ADDON, OnCooldownViewerLoaded)
    return true
end

local function ApplyState(state)
    if not state.active then return false, "disabled" end
    if NS.IsCombatLocked() then
        return RunOrDefer(state, "apply", ApplyState)
    end
    if not CategoryEnabled() then
        RestoreVisuals(state)
        return true, "disabled"
    end

    local applied = SkinLossOfControl(state) == true and 1 or 0
    local waiting = false
    if CooldownsOwned(true) then
        applied = applied + 1 -- nothing to style: the Suite owns the viewers
    elseif CooldownViewerLoaded() then
        InstallCooldownHooks()
        for index = 1, #viewerDefinitions do
            local viewer = _G[viewerDefinitions[index].name]
            if viewer and ApplyViewer(state, viewer) then applied = applied + 1 end
        end
    else
        waiting = ScheduleCooldownViewer()
    end

    if applied > 0 and waiting then return true, "partial" end
    if applied > 0 then return true, "applied" end
    if waiting then return true, "waiting" end
    return false, "missing"
end

function SemanticHUD.Apply(parentOwner)
    local state = Owners.State(parentOwner)
    Kit.CancelDeferred(state)
    state.active = true
    return ApplyState(state)
end

function SemanticHUD.Refresh(parentOwner)
    local state = SemanticHUD.owners[parentOwner or DEFAULT_OWNER]
    if not state or not state.active then return false, "disabled" end
    return ApplyState(state)
end

local function DisableNow(state)
    state.active = false
    Kit.CancelDeferred(state)
    local restored, reason = RestoreVisuals(state)
    if not restored then return false, reason end
    Owners.Forget(state)
    return true
end

-- In combat the disable runs once afterwards while the owner stays disabled.
function SemanticHUD.Disable(parentOwner)
    local state = SemanticHUD.owners[parentOwner or DEFAULT_OWNER]
    if not state then return true end
    return Owners.DisableOrDefer(state, DisableNow)
end

return SemanticHUD
