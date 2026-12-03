local _, NS = ...
local Safety = NS.Safety
local Field, Call, Read = Safety.Field, Safety.Call, Safety.Read
local States = NS.MicroMenuStates
local BorderValue, CanControl = States.BorderValue, States.CanControl
local ApplyTextureTint, FadeExact = States.ApplyTextureTint, States.FadeExact
local FadeControlled = States.FadeControlled
local RestoreButtonTextures, RestoreButtonAlphas = States.RestoreButtonTextures, States.RestoreButtonAlphas
local ApplySurface, RestoreSurface = States.ApplySurface, States.RestoreSurface
local ShowsAppliedPlate = States.ShowsAppliedPlate
local TEXTURE_STATES = {
    { getter = "GetNormalTexture", state = "normal" },
    { getter = "GetHighlightTexture", state = "hover" },
    { getter = "GetPushedTexture", state = "pressed" },
    { getter = "GetDisabledTexture", state = "disabled" },
}

-- These regions form Blizzard's baked ornamental button art. They are hidden
-- only while the clean MSKIN glyph layer is active and restored exactly when
-- the user selects Blizzard art or disables the adapter. Alert, notification,
-- quick-keybind and performance regions intentionally stay native and above
-- the owned visual layer because they carry live semantic state.
local CLEAN_HIDDEN_MEMBERS = {
    "Background",
    "PushedBackground",
    "Portrait",
    "Shadow",
    "PushedShadow",
    "Emblem",
    "HighlightEmblem",
}
local gatedButtons, paintedEnabled

local function ResolveVisualState(button)
    if Read(button, "IsEnabled") == false then return "disabled" end
    if Read(button, "GetButtonState") == "PUSHED" then return "pressed" end
    if Read(button, "IsMouseOver") == true then return "hover" end
    return "normal"
end

-- stateOnly (a native state hook): the last full pass already undid what
-- another icon style or plate setting had changed, so only the art Blizzard
-- rewrites with each state is refreshed, and the overlay keeps its paint
-- while its inputs are unchanged (MicroMenuVisual.Apply). ApplyButton
-- checked CanControl(button) for this pass.
local function ApplyCleanButton(button, buttonName, settings, stateOnly)
    local success = true
    if not stateOnly then success = RestoreButtonTextures(button) end
    for index = 1, #CLEAN_HIDDEN_MEMBERS do
        local region = Field(button, CLEAN_HIDDEN_MEMBERS[index])
        if region then
            success = FadeControlled(button, region) and success
        end
    end
    for index = 1, #TEXTURE_STATES do
        local region = Call(button, TEXTURE_STATES[index].getter)
        if region then success = FadeControlled(button, region) and success end
    end
    if not stateOnly then success = RestoreSurface(button) and success end
    return NS.MicroMenuVisual.Apply(button, buttonName, settings, ResolveVisualState(button), stateOnly)
        and success
end

local function TintRequested(settings)
    return settings.tint ~= "native"
        or (tonumber(settings.normalOpacity) or 1) < 1
        or (tonumber(settings.hoverOpacity) or 1) < 1
        or (tonumber(settings.pressedOpacity) or 1) < 1
        or (tonumber(settings.disabledOpacity) or 1) < 1
end

local function ApplyNativeButton(button, settings, stateOnly)
    local success = true
    if not stateOnly then
        success = NS.MicroMenuVisual.Restore(button)
        success = RestoreButtonAlphas(button) and success
        success = RestoreButtonTextures(button) and success
    end

    -- Full Blizzard keeps the original button background. Blizzard icons keep
    -- the original icon and state textures, while the Suite bar supplies the
    -- surrounding frame.
    local extraPlate = settings.buttonBackground == true or BorderValue(settings.buttonBorder) > 0
    if extraPlate or settings.iconStyle == "blizzardIcons" then
        local background = Field(button, "Background")
        local pushedBackground = Field(button, "PushedBackground")
        if background then success = FadeExact(button, background) and success end
        if pushedBackground then success = FadeExact(button, pushedBackground) and success end
    end

    if TintRequested(settings) then
        for index = 1, #TEXTURE_STATES do
            local spec = TEXTURE_STATES[index]
            local region = Call(button, spec.getter)
            if region then
                success = ApplyTextureTint(button, region, spec.state, settings) and success
            end
        end
    end

    if extraPlate then
        if stateOnly and ShowsAppliedPlate(button) then return success end
        return ApplySurface(button, "microButton", settings.buttonBackground,
            settings.buttonBorder, settings, false, true) and success
    end
    if stateOnly then return success end
    return RestoreSurface(button) and success
end

-- Blizzard icons use the live native textures. Copying their atlas into a
-- smaller overlay loses portrait, state and client-specific artwork.
local function UsesCleanStyle(settings)
    return settings.iconStyle ~= "blizzard" and settings.iconStyle ~= "blizzardIcons"
end

local function ApplyButton(button, buttonName, settings, stateOnly)
    if not CanControl(button) then return false end
    if gatedButtons[button] then paintedEnabled[button] = Read(button, "IsEnabled") end
    if UsesCleanStyle(settings) then
        return ApplyCleanButton(button, buttonName, settings, stateOnly)
    end
    return ApplyNativeButton(button, settings, stateOnly)
end

function NS.BindMicroButtonAppearance(valueGatedButtons, valuePaintedEnabled)
    gatedButtons, paintedEnabled = valueGatedButtons, valuePaintedEnabled
    return ApplyButton, TintRequested, UsesCleanStyle
end
