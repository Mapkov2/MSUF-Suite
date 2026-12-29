local _, NS = ...

-- Independent, reversible artwork for exact Blizzard window/action buttons.
-- The native Button remains the sole owner of clicks, scripts, narration,
-- visibility, enabled state, geometry and tooltips. We only replace its four
-- texture slots with project-owned glyph textures on safe targets.
local WindowActionSkin = {
    states = setmetatable({}, { __mode = "k" }),
    owners = {},
}
NS.WindowActionSkin = WindowActionSkin
local AnimateGlyphs, StopGlyphs = function() end, function() end
function WindowActionSkin.SetMotionProvider(refresh, stop) AnimateGlyphs, StopGlyphs = refresh, stop end

-- A combat-delayed visual request must not outlive an owner-wide disable. The
-- generation invalidates older requests; the blocked state rejects later
-- combat requests, and a distinct owner-disable barrier guarantees cleanup
-- regardless of drain order.
local ownerGenerations = setmetatable({}, { __mode = "k" })
local blockedOwners = setmetatable({}, { __mode = "k" })

local FINE_ATLAS = NS.path .. "Media\\WindowActions\\MapkoSkinWindowActionsFine.png"
local BOLD_ATLAS = NS.path .. "Media\\WindowActions\\MapkoSkinWindowActionsBold.png"
local ATLAS_SLOTS = 8
-- Windows caption glyphs: maximize (one square) and restore (two squares).
local CAPTION_FINE = NS.path .. "Media\\WindowActions\\MapkoSkinWindowCaptionFine.png"
local CAPTION_BOLD = NS.path .. "Media\\WindowActions\\MapkoSkinWindowCaptionBold.png"
local CAPTION_SLOTS = 2
local captionCells = { maximizeWindow = 0, restoreWindow = 1 }
local actionAtlases = {
    fine = { file = FINE_ATLAS, slots = ATLAS_SLOTS }, bold = { file = BOLD_ATLAS, slots = ATLAS_SLOTS },
}
local captionAtlases = {
    fine = { file = CAPTION_FINE, slots = CAPTION_SLOTS }, bold = { file = CAPTION_BOLD, slots = CAPTION_SLOTS },
}

local validKinds = {
    page = true, close = true, maximize = true, restore = true, minimize = true,
    add = true, remove = true, expand = true, collapse = true,
}

local glyphCells = {
    close = 0,
    plus = 1,
    minus = 2,
    up = 3,
    down = 4,
}

local specialTextures = {
    { key = "normal", getter = "GetNormalTexture", setter = "SetNormalTexture" },
    { key = "pushed", getter = "GetPushedTexture", setter = "SetPushedTexture" },
    { key = "disabled", getter = "GetDisabledTexture", setter = "SetDisabledTexture" },
    { key = "highlight", getter = "GetHighlightTexture", setter = "SetHighlightTexture" },
}

local buttonArtKitSuffixes = {
    normal = "",
    pushed = "-Pressed",
    disabled = "-Disabled",
    highlight = "-Highlight",
}

local Safety = NS.Safety
local Checkmarks = NS.Checkmarks

local function Field(object, key)
    return Safety.Field(object, key) or nil
end

-- The first result of a getter, or nil.
local function Getter(object, method)
    return Safety.Call(object, method) or nil
end

local function AccessibleAlpha(region)
    return tonumber(Safety.Read(region, "GetAlpha"))
end

local function Wipe(target)
    for key in pairs(target) do target[key] = nil end
    return target
end

local function CanStyle(target)
    return Safety.Public(target) and (target == nil or Safety.CanDecorate(target, not NS.IsCombatLocked()))
end

local function CanApply(button, owner)
    if owner ~= nil and blockedOwners[owner] then return false end
    if not Safety.Public(button) or not Safety.CanCreateRegions(button, not NS.IsCombatLocked())
        or type(Field(button, "CreateTexture")) ~= "function" then return false end
    local state = WindowActionSkin.states[button]
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        if not CanStyle(Getter(button, definition.getter)) then return false end
        if state and (not CanStyle(state.native[definition.key])
            or state.glyphs and not CanStyle(state.glyphs[definition.key])) then return false end
    end
    if not CanStyle(Field(button, "Border")) or not CanStyle(Field(button, "Icon")) then return false end
    if state then
        for region in pairs(state.extraRegions) do if not CanStyle(region) then return false end end
    end
    return true
end

local function OwnerSet(owner)
    if owner == nil then return nil end
    local set = WindowActionSkin.owners[owner]
    if not set then
        set = setmetatable({}, { __mode = "k" })
        WindowActionSkin.owners[owner] = set
    end
    return set
end

local function OwnerGeneration(owner)
    return owner ~= nil and (ownerGenerations[owner] or 0) or 0
end

local function InvalidateOwnerRequests(owner)
    if owner == nil then return end
    ownerGenerations[owner] = OwnerGeneration(owner) + 1
    blockedOwners[owner] = true
end

local function BeginOwnerRequest(owner)
    if owner ~= nil and not NS.IsCombatLocked() then blockedOwners[owner] = nil end
end

local function DeferOwnerRequest(key, owner, callback)
    local generation = OwnerGeneration(owner)
    return NS.CombatGate.RunOrDefer(key, function()
        if owner ~= nil and (blockedOwners[owner]
            or OwnerGeneration(owner) ~= generation) then return end
        callback()
    end)
end

local function BindOwner(button, state, owner)
    if state.owner ~= nil and state.owner ~= owner then return false end
    state.owner = owner
    local set = OwnerSet(owner)
    if set then set[button] = true end
    return true
end

-- The state-texture setters reject nil. A slot that had no native texture
-- keeps our glyph, which is hidden on restore.
local function SetSpecialTexture(button, setter, texture, blendMode)
    if texture == nil then return false end
    if blendMode then
        return Safety.Invoke(button, setter, texture, blendMode)
    end
    return Safety.Invoke(button, setter, texture)
end

local function ReadBlendMode(texture)
    local value = Safety.Read(texture, "GetBlendMode")
    return type(value) == "string" and value or nil
end

local function SnapshotNative(button, state)
    local native = Wipe(state.native)
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        native[definition.key] = Getter(button, definition.getter)
    end
    native.highlightBlendMode = ReadBlendMode(native.highlight)
    state.nativeCaptured = true
end

local function HideGlyphs(state)
    if not state.glyphs then return end
    for _, glyph in pairs(state.glyphs) do
        glyph:Hide()
    end
end

local function RestoreExtraRegions(state)
    for region, snapshot in pairs(state.extraRegions) do
        if AccessibleAlpha(region) == 0 then
            region:SetAlpha(snapshot.alpha)
        end
        state.extraRegions[region] = nil
    end
end

local function RestoreNative(button, state)
    StopGlyphs(button)
    if not state.nativeCaptured then return end
    -- Restore detached merchant artwork before binding it to the button
    -- again, so Blizzard selects the state for the current page.
    if state.kind == "page" then NS.Cosmetics.RestoreOwner(state) end
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        local glyph = state.glyphs and state.glyphs[definition.key]
        if glyph and Getter(button, definition.getter) == glyph then
            local blendMode = definition.key == "highlight"
                and state.native.highlightBlendMode or nil
            SetSpecialTexture(button, definition.setter,
                state.native[definition.key], blendMode)
        end
    end
    HideGlyphs(state)
    RestoreExtraRegions(state)
    Wipe(state.native)
    state.nativeCaptured = false
end

local function RebaseNative(state)
    -- Blizzard or another owner replaced our state slots after Apply. Those
    -- newer slots win; discard the old snapshot instead of overwriting them.
    if state.kind == "page" then NS.Cosmetics.RestoreOwner(state) end
    HideGlyphs(state)
    RestoreExtraRegions(state)
    Wipe(state.native)
    state.nativeCaptured = false
end

local function SyncNativeAtlases(button, state)
    if not state.nativeCaptured or not state.glyphs then return true end
    -- Normal and Pushed only: the first two state slots.
    for index = 1, 2 do
        local definition = specialTextures[index]
        local glyph = state.glyphs[definition.key]
        if Getter(button, definition.getter) ~= glyph then
            return false
        end
        local atlas = Safety.Read(glyph, "GetAtlas")
        if type(atlas) == "string" then
            -- Dynamic Blizzard controls rewrite the active Normal/Pushed
            -- texture objects in place. Mirror that state into the hidden
            -- native textures before repainting our glyphs so Native/Disable
            -- always restores the current semantic action, not a stale one.
            Safety.Invoke(state.native[definition.key], "SetAtlas", atlas, true)
        end
    end
    return true
end

local function MatchesButtonArtKit(button, artKit)
    if type(artKit) ~= "string" or artKit == "" then return false end
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        local atlas = Safety.Read(Getter(button, definition.getter), "GetAtlas")
        local expected = artKit .. buttonArtKitSuffixes[definition.key]
        if type(atlas) ~= "string" or atlas:lower() ~= expected:lower() then
            return false
        end
    end
    return true
end

local function SyncNativeButtonArtKit(button, state, artKit)
    if not state.nativeCaptured or not state.glyphs then return true end
    if not MatchesButtonArtKit(button, artKit) then return false end

    -- UIButtonMixin:SetButtonArtKit rewrites all four active texture objects
    -- in place. When those objects are our glyphs, mirror the complete kit to
    -- the hidden native textures before repainting or restoring them.
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        if Getter(button, definition.getter) ~= state.glyphs[definition.key] then
            return false
        end
        local native = state.native[definition.key]
        if type(Field(native, "SetAtlas")) ~= "function" then return false end
    end
    for index = 1, #specialTextures do
        local definition = specialTextures[index]
        local expected = artKit .. buttonArtKitSuffixes[definition.key]
        if not Safety.Invoke(state.native[definition.key], "SetAtlas", expected, true) then
            return false
        end
    end
    return true
end

local function CreateGlyph(button, layer, subLevel)
    local texture = button:CreateTexture(nil, layer, nil, subLevel)
    texture:SetPoint("CENTER", button, "CENTER", 0, 0)
    texture:SetSnapToPixelGrid(false)
    texture:SetTexelSnappingBias(0)
    return texture
end

-- Callers have verified that the button accepts owned regions.
local function EnsureGlyphs(button, state)
    if state.glyphs then return end
    state.glyphs = {
        normal = CreateGlyph(button, "ARTWORK", 6),
        pushed = CreateGlyph(button, "ARTWORK", 6),
        disabled = CreateGlyph(button, "ARTWORK", 6),
        highlight = CreateGlyph(button, "HIGHLIGHT", 6),
    }
end

local function GlyphKey(kind, glyphMode, caption)
    if kind == "close" then return "close" end
    if kind == "restore" then return "restoreWindow" end
    if kind == "add" then return "plus" end
    if kind == "remove" then return "minus" end
    -- Blizzard's maximize/minimize pair toggles a window's large and small
    -- size: Windows shows that as maximize and restore.
    if caption and glyphMode == "windows" then
        if kind == "minimize" then return "minus" end
    end
    if glyphMode == "windows" and (kind == "maximize" or kind == "minimize") then
        return kind == "maximize" and "maximizeWindow" or "restoreWindow"
    end
    if glyphMode == "chevrons" then
        if kind == "maximize" or kind == "expand" then return "up" end
        return "down"
    end
    if kind == "maximize" or kind == "expand" then return "plus" end
    return "minus"
end

local pageButtons = setmetatable({}, { __mode = "k" })
local pageColors = { normal = "text", pushed = "accent", highlight = "accentBright", disabled = "muted" }
local function ColorRole(kind, stateName)
    if kind == "page" then return pageColors[stateName] end
    if kind == "close" then
        if stateName == "pushed" then return "blizzardClosePressed" end
        if stateName == "highlight" then return "blizzardCloseHover" end
        if stateName == "disabled" then return "blizzardCloseDisabled" end
        return "blizzardClose"
    end
    if stateName == "pushed" then return "blizzardExpandPressed" end
    if stateName == "highlight" then return "blizzardExpandHover" end
    if stateName == "disabled" then return "disabled" end
    return "blizzardExpand"
end
WindowActionSkin.ColorRole = ColorRole
local function ConfigureGlyph(glyph, atlas, cell, size, role, alphaScale)
    glyph:SetTexture(atlas.file)
    glyph:SetTexCoord(cell / atlas.slots, (cell + 1) / atlas.slots, 0, 1)
    glyph:SetSize(size, size)
    local r, g, b, a = NS.Theme.GetColor(role)
    glyph:SetVertexColor(r, g, b, (tonumber(a) or 1) * alphaScale)
    glyph:Show()
end

local function AnchorGlyphs(button, state, x, y)
    for _, glyph in pairs(state.glyphs) do
        glyph:ClearAllPoints()
        glyph:SetPoint("CENTER", button, "CENTER", x, y)
    end
end

local function GlyphLayout(button, kind, settings)
    local size = kind == "close" and settings.closeGlyphSize or settings.glyphSize
    size = math.floor((tonumber(size) or 12) + 0.5)
    local x = math.floor((tonumber(settings.glyphOffsetX) or 0) + 0.5)
    local y = math.floor((tonumber(settings.glyphOffsetY) or 0) + 0.5)
    if kind ~= "close" and kind ~= "minimize" and kind ~= "maximize" and kind ~= "restore" then return size, x, y end
    local width, height = Safety.Read(button, "GetWidth"), Safety.Read(button, "GetHeight")
    if not width or not height or width <= 0 or height <= 0 then return size, x, y end
    size = math.min(size, math.min(width, height) / 1.04)
    local nearest = Safety.Field(Safety.Field(_G, "PixelUtil"), "GetNearestPixelSize")
    local scale = Safety.Read(button, "GetEffectiveScale")
    if nearest and scale and scale > 0 then size = math.min(size, nearest(size, scale, 1)) end
    local roomX, roomY = (width - size * 1.04) / 2, (height - size * 1.04) / 2
    return size, math.max(-roomX, math.min(x, roomX)), math.max(-roomY, math.min(y, roomY))
end

local function GlyphAsset(kind, settings, caption, direction)
    local glyphKey = direction and (direction == "down" and "down" or "up") or GlyphKey(kind, settings.glyphMode, caption)
    local weight = settings.weight == "bold" and "bold" or "fine"
    local cell, atlas = captionCells[glyphKey], captionAtlases[weight]
    if not cell then cell, atlas = glyphCells[glyphKey], actionAtlases[weight] end
    return atlas, cell
end

local function GlyphScales(idle) return math.min(idle, 0.55), math.max(0.35, 1 - idle + 0.35) end

local function ConfigureGlyphs(button, state, settings)
    local atlas, cell = GlyphAsset(state.kind, settings, nil, state.direction)
    local size, x, y = GlyphLayout(button, state.kind, settings)
    local idle = tonumber(settings.opacity) or 0.78
    local disabled, highlight = GlyphScales(idle)
    AnchorGlyphs(button, state, x, y)
    ConfigureGlyph(state.glyphs.normal, atlas, cell, size, ColorRole(state.kind, "normal"), idle)
    ConfigureGlyph(state.glyphs.pushed, atlas, cell, size, ColorRole(state.kind, "pushed"), 1)
    ConfigureGlyph(state.glyphs.disabled, atlas, cell, size, ColorRole(state.kind, "disabled"), disabled)
    ConfigureGlyph(state.glyphs.highlight, atlas, cell, size, ColorRole(state.kind, "highlight"), highlight)
    if state.direction then WindowActionSkin.OrientGlyphs(state.glyphs, atlas.slots, cell, state.direction) end
    return size
end

local function AssignGlyphStates(button, state)
    return SetSpecialTexture(button, "SetNormalTexture", state.glyphs.normal)
        and SetSpecialTexture(button, "SetPushedTexture", state.glyphs.pushed)
        and SetSpecialTexture(button, "SetDisabledTexture", state.glyphs.disabled)
        and SetSpecialTexture(button, "SetHighlightTexture", state.glyphs.highlight, "BLEND")
end

local function FadeExtraRegion(state, region)
    if not CanStyle(region) or type(Field(region, "SetAlpha")) ~= "function" then return end
    for _, glyph in pairs(state.glyphs or {}) do if region == glyph then return end end
    local current = AccessibleAlpha(region)
    if current == nil then return end
    local snapshot = state.extraRegions[region]
    if not snapshot then
        snapshot = { alpha = current }
        state.extraRegions[region] = snapshot
    end
    if current == snapshot.alpha or current == 0 then
        region:SetAlpha(0)
    end
end

local function RefreshExtraRegions(button, state)
    -- Replacing a Button state slot does not detach its old Texture region.
    -- Hide every captured state as well, including native pressed/hover art.
    for index = 1, #specialTextures do
        local region = state.native[specialTextures[index].key]
        if state.kind == "page" then
            NS.Cosmetics.FadeDecoration(region, state)
        else
            FadeExtraRegion(state, region)
        end
    end
    if state.kind == "close" or state.kind == "minimize" then
        for _, key in ipairs({ "Border", "Icon", "icon", "NormalTexture", "PushedTexture", "DisabledTexture",
            "HighlightTexture", "HoverTexture", "Bg" }) do FadeExtraRegion(state, Field(button, key)) end
        for _, key in ipairs({ "Top", "Bottom", "Left", "Right" }) do
            FadeExtraRegion(state, Field(Field(button, "BorderParts"), key))
        end
        local backdrop = Getter(button, "GetBackdrop")
        for _, key in ipairs({ "Center", "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
            "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }) do
            if backdrop then FadeExtraRegion(state, Field(button, key)) end
            FadeExtraRegion(state, Field(Field(button, "NineSlice"), key))
        end
        local label = Getter(button, "GetFontString") or Field(button, "Label") or Field(button, "Text") or Field(button, "text")
        local text = Safety.Read(label, "GetText")
        if Safety.Public(text) and (text == "X" or text == "x" or text == "×" or text == "✕") then
            FadeExtraRegion(state, label)
        end
    end
    if state.kind == "expand" or state.kind == "collapse" then
        FadeExtraRegion(state, Field(button, "Icon"))
    end
end

-- Appearance settings are shared; the declarative motion policy belongs to
-- the individual action and must never leak through a shared mutable spec.
local function SurfaceSpec(settings, state)
    local surfaceSpec = state.surfaceSpec
    if not surfaceSpec then
        surfaceSpec = { role = "button", pillHeight = 24, allowImplicitProtected = true }
        state.surfaceSpec = surfaceSpec
    end
    local shape = settings.surfaceShape
    surfaceSpec.useControlShape = shape == "global"
    surfaceSpec.shape = shape ~= "global" and shape or nil
    surfaceSpec.radius = tonumber(settings.surfaceRadius) or 4
    surfaceSpec.inset = tonumber(settings.surfaceInset) or 2
    surfaceSpec.border = settings.style == "outline" and 1 or 0
    surfaceSpec.fillVisible = settings.style == "soft"
    surfaceSpec.motion = state.motionPolicy
    return surfaceSpec
end

local function RefreshSurface(button, settings)
    if settings.style ~= "soft" and settings.style ~= "outline" then
        if NS.Registry.GetSurface(button) then NS.Surface.SetVisible(button, false) end
        return true
    end
    local surface = NS.Surface.Attach(button, SurfaceSpec(settings, WindowActionSkin.states[button]))
    if not surface then return false end
    NS.Surface.SetVisible(button, true)
    return true
end

-- Blizzard's caption buttons that a Windows caption cell stands for
-- (WindowControlChrome): they keep their native art, faded under our cell,
-- and take no action skin of their own while the cell is there.
local yielded = setmetatable({}, { __mode = "k" })

local function ApplyNow(button, owner, kind, motion, explicit, options)
    if yielded[button] then return nil, "caption cell" end
    if not CanApply(button, owner) then return nil, "protected control" end
    if not validKinds[kind] then return nil, "unknown action" end

    local state = WindowActionSkin.states[button]
    if state and not BindOwner(button, state, owner) then
        return nil, "owned by another adapter"
    end
    if not state then
        state = {
            owner = owner,
            kind = kind,
            native = {},
            extraRegions = setmetatable({}, { __mode = "k" }),
            visible = false,
        }
        WindowActionSkin.states[button] = state
        BindOwner(button, state, owner)
    elseif state.nativeCaptured and not WindowActionSkin.HasOwnedStates(button) then
        local detected = Checkmarks.DetectWindowAction(button)
        if explicit then
            RestoreNative(button, state)
        elseif detected then
            RebaseNative(state)
            kind = detected
        else
            return nil, "state texture ownership changed"
        end
    end
    if state.kind == "page" and kind ~= "page" then pageButtons[button] = nil end
    state.kind = kind
    if explicit then state.explicitKind = kind end
    if options then state.direction = options.direction end
    if motion ~= nil then state.motionPolicy = motion end

    local settings = WindowActionSkin.ResolveSettings(kind)
    state.style = settings.style
    state.glyphMode = settings.glyphMode
    state.weight = settings.weight

    if settings.style == "native" then
        local restoredModern = state.nativeCaptured == true
        RestoreNative(button, state)
        RefreshSurface(button, settings)
        state.visible = true
        if restoredModern and not state.repaintingNative then
            state.repaintingNative = true
            Checkmarks.TrackButton(button, owner)
            state.repaintingNative = false
        end
        return state
    end

    if not state.nativeCaptured then SnapshotNative(button, state) end
    EnsureGlyphs(button, state)
    local size = ConfigureGlyphs(button, state, settings)
    if not RefreshSurface(button, settings) or not AssignGlyphStates(button, state) then
        RestoreNative(button, state)
        return nil, "state textures unavailable"
    end
    RefreshExtraRegions(button, state)
    state.visible = true
    if kind == "page" then pageButtons[button] = true end
    AnimateGlyphs(button, state, size, settings.glyphMode)
    return state
end

function WindowActionSkin.Apply(button, owner, kind, motion, explicit, options)
    if not button then return nil, "invalid control" end
    BeginOwnerRequest(owner)
    if NS.IsCombatLocked() and not CanApply(button, owner) then
        local _, reason = DeferOwnerRequest("window-action:" .. tostring(button), owner, function()
            ApplyNow(button, owner, kind, motion, explicit, options)
        end)
        return nil, reason or "combat"
    end
    return ApplyNow(button, owner, kind, motion, explicit, options)
end

local function SyncNativeVisualNow(button, owner, kind)
    if not CanApply(button, owner) then return nil, "protected control" end
    local state = WindowActionSkin.states[button]
    if state and state.visible and state.owner ~= owner then
        return nil, "owned by another adapter"
    end
    if state and not SyncNativeAtlases(button, state) then
        return nil, "state texture ownership changed"
    end
    return ApplyNow(button, owner, kind)
end

function WindowActionSkin.SyncNativeVisual(button, owner, kind)
    if not button then return nil, "invalid control" end
    BeginOwnerRequest(owner)
    if NS.IsCombatLocked() and not CanApply(button, owner) then
        local _, reason = DeferOwnerRequest("window-action:" .. tostring(button), owner, function()
            SyncNativeVisualNow(button, owner, kind)
        end)
        return nil, reason or "combat"
    end
    return SyncNativeVisualNow(button, owner, kind)
end

-- Exact lifecycle adapters use this only after Blizzard has intentionally
-- replaced the active state slots. Unknown changes still go through the normal
-- compare-and-swap path and fail closed.
local function AdoptNativeVisualNow(button, owner, kind)
    if not CanApply(button, owner) then return nil, "protected control" end
    local state = WindowActionSkin.states[button]
    if state and state.visible and state.owner ~= owner then
        return nil, "owned by another adapter"
    end
    if state and state.visible and state.nativeCaptured then
        if WindowActionSkin.HasOwnedStates(button) then
            if not SyncNativeAtlases(button, state) then
                return nil, "state texture ownership changed"
            end
        else
            -- The trusted lifecycle may replace only Normal/Pushed. Restore
            -- any untouched slots that still reference our glyphs, retain the
            -- newly supplied slots, then capture that complete native set.
            RestoreNative(button, state)
        end
    end
    return ApplyNow(button, owner, kind)
end

function WindowActionSkin.AdoptNativeVisual(button, owner, kind)
    if not button then return nil, "invalid control" end
    BeginOwnerRequest(owner)
    if NS.IsCombatLocked() and not CanApply(button, owner) then
        local _, reason = DeferOwnerRequest("window-action:" .. tostring(button), owner, function()
            AdoptNativeVisualNow(button, owner, kind)
        end)
        return nil, reason or "combat"
    end
    return AdoptNativeVisualNow(button, owner, kind)
end

function WindowActionSkin.Refresh(button)
    local state = WindowActionSkin.states[button]
    if not state or not state.visible then return false, "unknown action" end
    if state.owner ~= nil and blockedOwners[state.owner] then
        return false, "owner disabled"
    end
    local refreshed, reason = WindowActionSkin.Apply(button, state.owner, state.kind)
    return refreshed ~= nil, reason
end

local function DisableNow(button, state)
    RestoreNative(button, state)
    if NS.Registry.GetSurface(button) then NS.Surface.SetVisible(button, false) end
    state.visible = false
    if state.kind == "page" then pageButtons[button] = nil end
    local set = state.owner ~= nil and WindowActionSkin.owners[state.owner] or nil
    if set then set[button] = nil end
    -- Keep the four hidden child textures as a button-local reusable resource.
    -- WoW cannot delete regions; dropping this weak state would allocate four
    -- more textures on every disable/enable or profile cycle.
    state.owner = nil
    state.motionPolicy, state.explicitKind, state.direction = nil, nil, nil
    return true
end

local function SyncButtonArtKitNow(button, owner, artKit, kind)
    if not CanApply(button, owner) then return nil, "protected control" end
    if not MatchesButtonArtKit(button, artKit) then
        return nil, "button art kit changed"
    end
    local state = WindowActionSkin.states[button]
    if state and state.visible and state.owner ~= owner then
        return nil, "owned by another adapter"
    end
    if state and state.visible and state.nativeCaptured then
        if WindowActionSkin.HasOwnedStates(button) then
            if not SyncNativeButtonArtKit(button, state, artKit) then
                return nil, "state texture ownership changed"
            end
        else
            -- Also tolerate the equivalent slot-replacement implementation in
            -- older templates: CAS restore keeps every newly supplied slot.
            RestoreNative(button, state)
        end
    end
    if kind ~= nil then return ApplyNow(button, owner, kind) end
    if state and state.visible then return DisableNow(button, state) end
    return true
end

-- Dedicated trusted lifecycle for UIButtonMixin:SetButtonArtKit. Unlike the
-- generic dynamic-action path, this method synchronizes Normal, Pushed,
-- Disabled and Highlight because Blizzard rewrites the complete art kit.
function WindowActionSkin.SyncButtonArtKit(button, owner, artKit, kind)
    if not button then return nil, "invalid control" end
    if type(artKit) ~= "string" or artKit == "" then
        return nil, "invalid art kit"
    end
    if kind ~= nil and not validKinds[kind] then return nil, "unknown action" end
    BeginOwnerRequest(owner)
    if NS.IsCombatLocked() and not CanApply(button, owner) then
        local _, reason = DeferOwnerRequest("window-action:" .. tostring(button), owner,
            function()
                SyncButtonArtKitNow(button, owner, artKit, kind)
            end)
        return nil, reason or "combat"
    end
    return SyncButtonArtKitNow(button, owner, artKit, kind)
end

function WindowActionSkin.Yield(button, yield, owners)
    yielded[button] = yield and true or nil
    local state = WindowActionSkin.states[button]
    if yield and state and state.visible then DisableNow(button, state) end
    -- The caption can go while the window and its skin stay: window controls switched
    -- off, or a panel that lost geometry permission but still permits decoration.
    local owner = owners and Checkmarks.buttonOwners[button]
    local kind = owner and owners[owner] and NS.DB.enabled and Checkmarks.DetectWindowAction(button)
    if kind then ApplyNow(button, owner, kind) end
end

function WindowActionSkin.Disable(button, owner)
    local state = WindowActionSkin.states[button]
    if not state or not state.visible then return true end
    if owner ~= nil and state.owner ~= owner then return false, "owner mismatch" end
    if NS.IsCombatLocked() and not CanApply(button) then
        local _, reason = NS.CombatGate.RunOrDefer("window-action:" .. tostring(button), function()
            WindowActionSkin.Disable(button, owner)
        end)
        return false, reason or "combat"
    end
    return DisableNow(button, state)
end

function WindowActionSkin.RefreshOwner(owner)
    local set = WindowActionSkin.owners[owner]
    if not set then return true end
    if owner ~= nil and blockedOwners[owner] then return false, "owner disabled" end
    if NS.IsCombatLocked() then
        local _, reason = NS.CombatGate.RunOrDefer("window-action-owner:" .. tostring(owner), function()
            WindowActionSkin.RefreshOwner(owner)
        end)
        return false, reason or "combat"
    end
    for button in pairs(set) do
        local state = WindowActionSkin.states[button]
        if state and state.visible then ApplyNow(button, owner, state.kind) end
    end
    return true
end

function WindowActionSkin.DisableOwner(owner)
    InvalidateOwnerRequests(owner)
    if NS.IsCombatLocked() then
        local _, reason = NS.CombatGate.RunOrDefer(
            "window-action-owner-disable:" .. tostring(owner), function()
            WindowActionSkin.DisableOwner(owner)
        end)
        return false, reason or "combat"
    end
    local set = WindowActionSkin.owners[owner]
    if not set then return true end
    local buttons = {}
    for button in pairs(set) do buttons[#buttons + 1] = button end
    for index = 1, #buttons do
        local button = buttons[index]
        local state = WindowActionSkin.states[button]
        if state and state.visible and state.owner == owner then DisableNow(button, state) end
    end
    WindowActionSkin.owners[owner] = nil
    return true
end

WindowActionSkin.UntrackOwner = WindowActionSkin.DisableOwner

function WindowActionSkin.Restore()
    if NS.IsCombatLocked() then
        local _, reason = NS.CombatGate.RunOrDefer("window-action:restore", WindowActionSkin.Restore)
        return false, reason or "combat"
    end
    local buttons = {}
    for button in pairs(WindowActionSkin.states) do buttons[#buttons + 1] = button end
    for index = 1, #buttons do
        local state = WindowActionSkin.states[buttons[index]]
        if state and state.visible then DisableNow(buttons[index], state) end
    end
    WindowActionSkin.owners = {}
    return true
end

function WindowActionSkin.RefreshAll(refreshButton)
    if NS.IsCombatLocked() then
        local _, reason = NS.CombatGate.RunOrDefer("window-action:refresh-all", WindowActionSkin.RefreshAll)
        return false, reason or "combat"
    end
    local defer = WindowActionSkin.DeferClosed
    local known = defer and NS.Registry.ClosedCache() or nil
    local buttons = {}
    for button in pairs(WindowActionSkin.states) do buttons[#buttons + 1] = button end
    for index = 1, #buttons do
        local button = buttons[index]
        local state = WindowActionSkin.states[button]
        if state and state.visible and not (defer and defer(button, known)) then (refreshButton or WindowActionSkin.Refresh)(button) end
    end
    return true
end

function WindowActionSkin.OnNativeChanged(button)
    local state = WindowActionSkin.states[button]
    if not state or not state.visible then return false, "unknown action" end
    if NS.IsCombatLocked() and not CanApply(button) then
        local _, reason = NS.CombatGate.RunOrDefer("window-action:" .. tostring(button), function()
            WindowActionSkin.OnNativeChanged(button)
        end)
        return false, reason or "combat"
    end
    if state.explicitKind then return WindowActionSkin.ApplyExplicit(button, state.owner, state.explicitKind) ~= nil end
    local kind = Checkmarks.DetectWindowAction(button)
    if not kind then return WindowActionSkin.Disable(button, state.owner) end
    return WindowActionSkin.Apply(button, state.owner, kind) ~= nil
end

NS.WindowActionSkinShared = {
    GlyphAsset = GlyphAsset, GlyphLayout = GlyphLayout, ConfigureGlyph = ConfigureGlyph,
    ColorRole = ColorRole, SurfaceSpec = SurfaceSpec, GlyphScales = GlyphScales,
    pageButtons = pageButtons, blockedOwners = blockedOwners,
}
return WindowActionSkin
