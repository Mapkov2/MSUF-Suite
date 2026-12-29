local _, NS = ...
local Safety = NS.Safety
local Art = {}
NS.WindowControlNativeArt = Art

-- A native button or texture can acquire a secret alpha even after its public
-- alpha was captured. Keep its native value until its owner supplies a public one.
local nativeAlphas = setmetatable({}, { __mode = "k" })
local fadeOwners = setmetatable({}, { __mode = "k" }) -- false after release while the hook remains
function Art.IsFaded(region) return nativeAlphas[region] ~= nil end
-- Membership belongs to the window holding the native parts. Releasing
-- or transferring one caption must not invalidate unrelated windows.
local function Dirty(parts)
    if parts and parts.window then parts.window.fadeDirty = true end
end
local function SetNativeAlpha(region, alpha)
    if (nativeAlphas[region] == nil) ~= (alpha == nil) then Dirty(fadeOwners[region]) end
    nativeAlphas[region] = alpha
end
function Art.FadeChanged(state)
    if state.fadeDirty == false then return false end
    state.fadeDirty = false
    return true
end

local SIZE_BUTTONS = { "MaximizeButton", "MinimizeButton" }
local ENABLED_METHODS = { "SetEnabled", "Enable", "Disable" }
local toggleEnabledCallbacks = setmetatable({}, { __mode = "k" })
local function OnToggleEnabledChanged(button)
    local callback = toggleEnabledCallbacks[button]
    if callback then callback() end
end

function Art.ToggleDisabled(toggle)
    if not toggle then return false end
    local maximize = Safety.Field(toggle, "MaximizeButton")
    local active = Safety.Read(maximize, "IsShown") and maximize or Safety.Field(toggle, "MinimizeButton")
    return Safety.Read(active, "IsEnabled") == false
end

-- Native SetEnabled can receive secret Booleans, so observe its methods via
-- hooksecurefunc instead of adding OnEnable/OnDisable scripts.
function Art.WatchToggleEnabled(toggle, callback)
    for _, key in ipairs(SIZE_BUTTONS) do
        local button = Safety.Field(toggle, key)
        if Safety.Public(button) and button and not Safety.IsForbidden(button) then
            if toggleEnabledCallbacks[button] == nil then
                for _, method in ipairs(ENABLED_METHODS) do
                    if Safety.ReadableMethod(button, method) then
                        hooksecurefunc(button, method, OnToggleEnabledChanged)
                    end
                end
            end
            toggleEnabledCallbacks[button] = callback
        end
    end
end

local function Above(button, level)
    local native = Safety.Read(button, "GetFrameLevel")
    if type(native) == "number" and native + 2 > level then return native + 2 end
    return level
end

function Art.CaptionLevel(state, level)
    level = Above(state.close, level)
    if state.sizeToggle then level = Above(state.sizeToggle, level) end
    return level
end

-- A font, title widget or parent scale can change with identical title text.
local function TitleMatches(state, key, region)
    local scale = Safety.Read(UIParent, "GetEffectiveScale")
    local height = Safety.Read(state.frame, "GetHeight")
    -- A text-only title has no bounds to fit, so its text is the complete key.
    if region and not Safety.HasMethod(region, "GetStringWidth") then region = nil end
    local width = Safety.Read(region, "GetStringWidth")
    local factor = Safety.Read(region, "GetEffectiveScale")
    local same = key.parentScale == scale and key.height == height and key.titleRegion == region
        and key.textWidth == width and key.textScale == factor
    key.parentScale, key.height, key.titleRegion = scale, height, region
    key.textWidth, key.textScale = width, factor
    return same and scale ~= nil and height ~= nil and (not region or width ~= nil and factor ~= nil)
end

-- Native panel layout can move just its X or change the caption controls' layer.
function Art.CaptionPartsMatch(state, key, region)
    local close, toggle = state.close, state.sizeToggle
    local nine = Safety.Field(state.frame, "NineSlice")
    if not Safety.Public(nine) then key.valid = false return false end
    local corner = Safety.Field(nine, "TopRightCorner")
    if not Safety.Public(corner) then key.valid = false return false end
    local left, top = Safety.ReadPair(close, "GetLeft", "GetTop")
    local width, height = Safety.ReadPair(close, "GetWidth", "GetHeight")
    local scale, level = Safety.ReadPair(close, "GetEffectiveScale", "GetFrameLevel")
    local parent = Safety.Read(close, "GetParent")
    local toggleLevel = Safety.Read(toggle, "GetFrameLevel")
    local maximize = Safety.Read(Safety.Field(toggle, "MaximizeButton"), "IsShown")
    local toggleDisabled = Art.ToggleDisabled(toggle)
    local same = key.closeLeft == left and key.closeTop == top and key.closeWidth == width and key.closeHeight == height
        and key.closeScale == scale and key.closeLevel == level and key.closeParent == parent
        and key.toggleLevel == toggleLevel and key.maximize == maximize and key.toggleDisabled == toggleDisabled
        and key.rootCorner == corner and key.closeButton == close and key.toggleButton == toggle
    key.closeButton, key.toggleButton = close, toggle
    key.closeLeft, key.closeTop, key.closeWidth, key.closeHeight = left, top, width, height
    key.closeScale, key.closeLevel, key.closeParent, key.toggleLevel, key.maximize = scale, level, parent, toggleLevel, maximize
    key.toggleDisabled, key.rootCorner = toggleDisabled, corner
    return TitleMatches(state, key, region) and same and left ~= nil and top ~= nil and width ~= nil and height ~= nil and scale ~= nil and level ~= nil
end

local function FadePublicAlpha(region, alpha)
    if alpha == nil then SetNativeAlpha(region, nil) return end
    if nativeAlphas[region] == nil then SetNativeAlpha(region, alpha) end
    if alpha ~= 0 then region:SetAlpha(0) end
end
local function KeepFaded(region, alpha)
    if not fadeOwners[region] then return end
    if not Safety.Public(alpha) then SetNativeAlpha(region, nil)
    elseif alpha ~= 0 or nativeAlphas[region] == nil then FadePublicAlpha(region, Safety.Read(region, "GetAlpha")) end
end

local released = setmetatable({}, { __mode = "k" })
local yieldOwners = setmetatable({}, { __mode = "k" })

-- owners: the window's, when the button goes back to their skin.
local function SetYield(parts, button, claim, owners)
    if claim then
        if yieldOwners[button] ~= parts then
            NS.WindowActionSkin.Yield(button, true)
            yieldOwners[button] = parts
        end
    elseif yieldOwners[button] == parts then
        yieldOwners[button] = nil
        NS.WindowActionSkin.Yield(button, false, owners)
    end
end

local function ReleasePart(parts, region)
    if fadeOwners[region] ~= parts then return end
    local alpha = nativeAlphas[region]
    SetNativeAlpha(region, nil)
    fadeOwners[region] = false
    if alpha ~= nil and Safety.Read(region, "GetAlpha") == 0 then region:SetAlpha(alpha) end
end

local function FadePart(parts, region, readable)
    if not readable and (not Safety.Public(region) or region == nil or Safety.IsForbidden(region)) then
        parts.complete = false
        return
    end
    if type(region) == "table" and Safety.ReadableMethod(region, "SetAlpha") then
        local previous = fadeOwners[region]
        if previous ~= parts then
            if previous == nil then hooksecurefunc(region, "SetAlpha", KeepFaded) end
            if previous then
                Dirty(previous)
                Dirty(parts)
            end
            fadeOwners[region] = parts
        end
        parts.regions[region] = parts.pass
        -- Never assume a native texture stayed faded. A hook installation
        -- also invalidates the access check made above.
        local read = previous == nil and Safety.Read or Safety.ReadableScalar
        local alpha = read(region, "GetAlpha")
        if alpha ~= 0 or nativeAlphas[region] == nil then FadePublicAlpha(region, alpha) end
    end
    return true
end

local function FadeRegions(parts, ...)
    for index = 1, select("#", ...) do
        FadePart(parts, (select(index, ...)))
    end
end

local function FadeButton(parts, button, readable)
    if not FadePart(parts, button, readable) then return end
    local getRegions = Safety.GetMethod(button, "GetRegions")
    if getRegions then
        parts.sources[button] = true
        FadeRegions(parts, getRegions(button))
    elseif parts.sources[button] then
        parts.complete = false
    end
end

-- Read current native art every time: templates and pooled buttons can replace it.
-- The per-root ownership set also releases any removed region before it is reused.
local function FadeNative(state, target)
    if not Safety.Public(target) or type(target) ~= "table" then return false end
    local canYield = Safety.CanDecorate(target, not NS.IsCombatLocked())
    if not canYield and Safety.IsForbidden(target) then return false end
    state.nativeRoots = state.nativeRoots or setmetatable({}, { __mode = "k" })
    local parts = state.nativeRoots[target]
    if not parts then
        parts = released[target] or {
            regions = setmetatable({}, { __mode = "k" }),
            sources = setmetatable({}, { __mode = "k" }),
            pass = 0,
        }
        released[target] = nil
        state.nativeRoots[target] = parts
    end
    parts.window, parts.pass, parts.complete = state, parts.pass + 1, true
    if canYield then SetYield(parts, target, true) end
    FadeButton(parts, target)
    for _, key in ipairs(SIZE_BUTTONS) do
        local child = Safety.Field(target, key)
        if not Safety.Public(child) or Safety.IsForbidden(child) then
            parts.complete = false
        else
            -- The child was checked immediately above. Recheck if the
            -- action owner had to hand a button back or yield a new one.
            local previous = parts[key]
            local change = canYield and (previous ~= child or child and yieldOwners[child] ~= parts)
            if change then
                if previous and previous ~= child then SetYield(parts, previous, false) end
                if child then SetYield(parts, child, true) end
                parts[key] = child
            end
            if child then FadeButton(parts, child, not change) end
        end
    end
    -- A forbidden child or secret region slot hides its identity. Retain its
    -- previous snapshot until a complete pass can prove it left the tree.
    if not parts.complete then return true end
    for region, pass in pairs(parts.regions) do
        if pass ~= parts.pass then
            parts.regions[region] = nil
            ReleasePart(parts, region)
        end
    end
    return true
end

local function RestoreNative(state, target)
    local parts = state.nativeRoots and state.nativeRoots[target]
    if not parts or not Safety.CanDecorate(target, not NS.IsCombatLocked()) then return end
    state.nativeRoots[target] = nil
    if state.sockets then state.sockets[target] = nil end
    state.restores = (state.restores or 0) + 1
    for region in pairs(parts.regions) do
        ReleasePart(parts, region)
        parts.regions[region] = nil
    end
    -- Return the buttons only after releasing the alpha hooks on their native and owned textures.
    SetYield(parts, target, false, state.owners)
    for _, key in ipairs(SIZE_BUTTONS) do
        if parts[key] then SetYield(parts, parts[key], false, state.owners) end
        parts[key] = nil
    end
    parts.window = nil
    released[target] = parts
    return true
end

-- A denied child leaves the previous socket membership intact. The native
-- bulk predicate can clear a whole public tuple, never a partial one.
local AnySecret = hasanysecretvalues
local IsSecret = issecretvalue
local function FadeSocket(state, owner, right, top, public)
    if (not public and IsSecret and IsSecret(owner)) or not owner or Safety.IsForbidden(owner) then
        state.socketsComplete = false
        return
    end
    if type(owner) ~= "table" then return end
    local nine = owner.NineSlice
    if (IsSecret and IsSecret(nine)) or (nine and Safety.IsForbidden(nine)) then
        state.socketsComplete = false
        return
    end
    if not nine then return end
    local corner = Safety.Field(nine, "TopRightCorner")
    if (IsSecret and IsSecret(corner)) or (corner and Safety.IsForbidden(corner)) then
        state.socketsComplete = false
        return
    end
    if not corner then return end
    local shown = Safety.Read(owner, "IsShown")
    if shown == nil then
        state.socketsComplete = false
        return
    end
    if not shown then return end
    if owner ~= state.frame then
        local x, y = Safety.ReadPair(owner, "GetRight", "GetTop")
        if not x or not y then
            state.socketsComplete = false
            return
        end
        if math.abs(x - right) >= 6 or math.abs(y - top) >= 6 then return end
    end
    if FadeNative(state, corner) then
        state.sockets = state.sockets or {}
        state.sockets[corner] = state.socketPass
    end
end

local function FadeChildSockets(state, right, top, ...)
    local public = AnySecret and not AnySecret(...)
    for index = 1, select("#", ...) do FadeSocket(state, (select(index, ...)), right, top, public) end
end

local function FadeSockets(state, ...)
    local frame = state.frame
    local right, top = Safety.ReadPair(frame, "GetRight", "GetTop")
    if not right or not top then return end
    state.socketPass, state.socketsComplete = (state.socketPass or 0) + 1, true
    FadeSocket(state, frame, right, top)
    if Safety.HasMethod(frame, "GetChildren") then
        -- Same synchronous caption pass as the obstacle test. GetChildren
        -- without results is returned as one nil by Safety.Call.
        local first = ...
        local count = select("#", ...)
        if count == 0 or count == 1 and Safety.Public(first) and first == nil then
            FadeChildSockets(state, right, top, frame:GetChildren())
        else
            FadeChildSockets(state, right, top, ...)
        end
    elseif state.sockets then
        state.socketsComplete = false
    end
    if state.sockets and state.socketsComplete then
        for corner, pass in pairs(state.sockets) do
            if pass ~= state.socketPass then RestoreNative(state, corner) end
        end
    end
end

Art.Fade, Art.Restore, Art.FadeSockets = FadeNative, RestoreNative, FadeSockets

-- Native opening layout can reveal artwork without using the Lua setter.
-- Forever's Group Finder did so in 15 frames of trace 44. A report below
-- records that the same behavior was actually observed for another root.
local checkOpeningAlpha = {
    GuildFrame = true, CommunitiesFrame = true, AddonList = true, SettingsPanel = true,
    LFGParentFrame = true, WorldMapFrame = true,
}
function Art.NeedsOpeningWatch(state)
    return checkOpeningAlpha[state.name] or state.reported
end

function Art.Shown(state)
    if (Safety.Read(state.close, "GetAlpha") or 0) ~= 0 then return true end
    if state.nativeRoots then
        for target in pairs(state.nativeRoots) do
            if target ~= state.close and (Safety.Read(target, "GetAlpha") or 0) ~= 0 then return true end
        end
    end
    return false
end

-- Marks a window once when Blizzard's X or size toggle shows under our cells, before the caption fades it
-- again: from then on its opening is watched (Art.NeedsOpeningWatch). Nothing goes to the player's chat.
function Art.Report(state)
    local close, cell = state.close, state.closeCell
    if state.reported or not cell or not cell:IsShown() then return end
    local native = Safety.Read(close, "GetAlpha") == 0 and state.sizeToggle or close
    local alpha = Safety.Read(native, "GetAlpha")
    if not alpha or alpha == 0 or not Safety.Read(native, "IsShown") then return end
    state.reported = true
end
