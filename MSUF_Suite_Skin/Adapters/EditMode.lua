local _, NS = ...

-- Clean-room Blizzard Edit Mode skin based on wow-ui-source upstream/live
-- 710f59e. The manager, dialogs and setting controls remain entirely owned by
-- Blizzard. MapkoSkin only adds cosmetic textures and suppresses verified
-- decorative regions outside combat.
local EditModeSkin = {
    checkControllers = setmetatable({}, { __mode = "k" }),
    sliderContainers = setmetatable({}, { __mode = "k" }),
}
NS.EditModeSkin = EditModeSkin

local Field = NS.Safety.Field
local Call = NS.Safety.Call
local HasMethod = NS.Safety.HasMethod
local Dispatch = NS.Safety.Dispatch
local Kit = NS.AdapterKit

local dialogRoots = {
    "EditModeLayoutDialog",
    "EditModeImportLayoutDialog",
    "EditModeImportLayoutLinkDialog",
    "EditModeUnsavedChangesDialog",
    "EditModeSystemSettingsDialog",
}

local settingTemplates = {
    "EditModeSettingDropdownTemplate",
    "EditModeSettingSliderTemplate",
    "EditModeSettingCheckboxTemplate",
}
local EXTRA_BUTTON_TEMPLATE = "EditModeSystemSettingsDialogExtraButtonTemplate"
local managerCheckButtons = {
    "ShowGridCheckButton",
    "EnableSnapCheckButton",
    "EnableAdvancedOptionsCheckButton",
}

-- EditModeManagerFrame's AccountSettings tree is static and known; seven
-- levels cover it without walking UIParent-sized grid/preview containers.
-- Dynamic dialog controls are handled by their pools.
local MANAGER_MODE = {
    role = "shell", radius = 8, inset = 0, maxDepth = 7, maxNodes = 420,
    registerDynamicRows = false, allowImplicitProtected = true,
}
local DIALOG_MODE = {
    role = "popup", radius = 8, inset = 0, maxDepth = 6, maxNodes = 220,
    registerDynamicRows = false, allowImplicitProtected = true,
}
-- Blizzard sizes the settings dialog around every shown region of it, and its
-- content starts 15 px below its top. A panel on the dialog itself would make
-- it that much taller, so its border, which the layout skips, carries the panel;
-- the dialog keeps an unpainted surface for its window motion and dimming.
local SETTINGS_DIALOG_MODE = {
    role = "popup", radius = 8, inset = 0, maxDepth = 6, maxNodes = 220, border = 0, fillVisible = false,
    registerDynamicRows = false, allowImplicitProtected = true,
}
local SETTINGS_PANEL_SPEC = { role = "popup", radius = 8, inset = 0, allowImplicitProtected = true }
local SLIDER_SPEC = {
    role = "input", shape = "continuous", radius = 4, inset = 2, allowImplicitProtected = true,
}
local SETTING_SPEC = {
    role = "panel", radius = 4, inset = 0, listItem = true, allowImplicitProtected = true,
}
local ACCOUNT_SPEC = { role = "panel", radius = 6, inset = 0, allowImplicitProtected = true }
local DROPDOWN_SPEC = {
    role = "input", activeRole = "navigationActive", useControlShape = true,
    pillHeight = 28, inset = 0, regions = { "Background" }, allowImplicitProtected = true,
}
local CHECK_SPEC = {
    role = "input", activeRole = "navigationActive", shape = "continuous",
    radius = 4, inset = 3, allowImplicitProtected = true,
}

-- ControlSkin copies each spec, so one table per role/height pair is shared.
local buttonSpecs = {}
local function ButtonSpec(role, height)
    local byHeight = buttonSpecs[role]
    if not byHeight then
        byHeight = {}
        buttonSpecs[role] = byHeight
    end
    local spec = byHeight[height]
    if not spec then
        spec = {
            role = role, activeRole = "buttonPrimary", useControlShape = true,
            pillHeight = height, inset = 1, allowImplicitProtected = true,
        }
        byHeight[height] = NS.ControlSkin.MarkFixedButtonSpec(spec)
    end
    return spec
end

-- Blizzard copies mixin methods onto each frame when it is created
-- (EditModeManager.xml, EditModeTemplates.xml, MinimalSlider.xml), so a hook
-- on the mixin table never reaches frames that already existed when this
-- load-on-demand addon loaded. Hook the exact instances this skin tracks.
-- Each hook runs inside Blizzard's own call (MinimalSliderWithSteppersMixin
-- updates its steppers before it fires OnValueChanged, which carries the Edit
-- Mode change), so each is its own error boundary. One wrapper per callback.
local instanceHooks = {}
local Isolated = NS.Safety.Isolated

local function HookInstance(frame, method, callback)
    local hooked = instanceHooks[method]
    if not hooked then
        hooked = setmetatable({}, { __mode = "k" })
        instanceHooks[method] = hooked
    end
    if hooked[frame] or not HasMethod(frame, method) then return end
    hooksecurefunc(frame, method, Isolated(callback))
    hooked[frame] = true
end

local Owners = Kit.NewOwners({
    prefix = "edit-mode",
    surfaces = true,
    init = function(state)
        state.callbackRegistered = false
        -- pooled setting frame -> skin generation of its pass
        state.skinned = setmetatable({}, { __mode = "k" })
    end,
})
EditModeSkin.owners = Owners.owners

local function Attach(state, target, spec)
    if not target or not NS.Safety.CanDecorate(target, true)
        or not NS.Surface.Ensure(target, spec, nil, true) then
        return false
    end
    state.surfaces[target] = true
    return true
end

-- The kit's fades: outside combat and only on regions CanDecorate allows.
local Fade, FadeNineSlice = Kit.Fade, Kit.FadeNineSlice

local function SkinButton(state, button, role, height)
    if not button or not NS.Safety.CanControl(button, true)
        or not NS.ControlSkin.ApplyButton(button, state.owner, ButtonSpec(role, height)) then
        return false
    end
    state.surfaces[button] = true
    return true
end

local function RefreshOrSkinButton(state, button, role)
    if button and NS.ControlSkin.IsApplied(button) and NS.ControlSkin.Refresh(button) then
        return true
    end
    return SkinButton(state, button, role, 28)
end

local function SkinActionButtons(state, frame)
    RefreshOrSkinButton(state, Field(frame, "SaveChangesButton"), "buttonPrimary")
    RefreshOrSkinButton(state, Field(frame, "RevertAllChangesButton"), "button")
end

local function OnHasActiveChanges(frame)
    if NS.IsCombatLocked() then return end
    for _, state in pairs(EditModeSkin.owners) do
        if state.active and state.frame == frame then
            -- SetHasActiveChanges updates Blizzard's enabled state and may
            -- restore native button-state textures. Reassign only our already
            -- allocated cosmetic states after Blizzard has finished.
            SkinActionButtons(state, frame)
        end
    end
end

local SkinCheckButton

local function RefreshCheckController(controller)
    if NS.IsCombatLocked() then return end
    local state = EditModeSkin.checkControllers[controller]
    if state and state.active then
        SkinCheckButton(state, Field(controller, "Button"), controller)
    end
end

SkinCheckButton = function(state, button, controller)
    if not button or not NS.Safety.CanControl(button, true)
        or not NS.ControlSkin.ApplyButton(button, state.owner, CHECK_SPEC) then
        return false
    end

    -- ControlSkin supplies hover/pushed/disabled feedback. Preserve checked and
    -- disabled-checked textures because those communicate the saved setting,
    -- but force the configurable checkmark token: texture file IDs returned by
    -- current clients cannot be classified reliably from their source path.
    Fade(state, Call(button, "GetNormalTexture"))
    NS.Checkmarks.TrackTexture(Call(button, "GetCheckedTexture")
        or Field(button, "CheckedTexture"), state.owner, "checkmark")
    NS.Checkmarks.TrackTexture(Call(button, "GetDisabledCheckedTexture")
        or Field(button, "DisabledCheckedTexture"), state.owner, "checkmark")
    if controller then
        EditModeSkin.checkControllers[controller] = state
        HookInstance(controller, "EditModeCheckButton_OnShow", RefreshCheckController)
        HookInstance(controller, "SetControlChecked", RefreshCheckController)
    end
    state.surfaces[button] = true
    return true
end

-- MinimalSliderWithSteppersTemplate stores the previous/next arrows as
-- anonymous texture regions on Back/Forward rather than button states. They
-- are fixed template regions, so they are collected once per slider.
local sliderGlyphs = setmetatable({}, { __mode = "k" })

local function CollectTextures(glyphs, ...)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if Call(region, "GetObjectType") == "Texture" then
            glyphs[#glyphs + 1] = region
        end
    end
end

local function SliderGlyphs(container)
    local glyphs = sliderGlyphs[container]
    if not glyphs then
        glyphs = {}
        CollectTextures(glyphs, Call(Field(container, "Back"), "GetRegions"))
        CollectTextures(glyphs, Call(Field(container, "Forward"), "GetRegions"))
        glyphs.thumb = Field(Field(container, "Slider"), "Thumb")
        sliderGlyphs[container] = glyphs
    end
    return glyphs
end

local function TrackSliderGlyphs(state, container)
    local glyphs = SliderGlyphs(container)
    for index = 1, #glyphs do
        NS.Checkmarks.TrackTexture(glyphs[index], state.owner, "blizzardArrow")
    end
    NS.Checkmarks.TrackTexture(glyphs.thumb, state.owner, "active")
end

local function RefreshSliderContainer(container)
    if NS.IsCombatLocked() then return end
    local state = EditModeSkin.sliderContainers[container]
    if state and state.active then
        -- MinimalSliderWithSteppersMixin resets desaturation/alpha after value
        -- and enabled-state changes. Reassert only this slider's known glyphs.
        TrackSliderGlyphs(state, container)
    end
end

local function SkinSlider(state, wrapper)
    local nested = Field(wrapper, "Slider")
    local container = nested and Field(nested, "Slider") and nested or wrapper
    local slider = Field(container, "Slider") or nested or wrapper
    if not slider or not Attach(state, slider, SLIDER_SPEC) then
        return false
    end
    Fade(state, Field(slider, "Left"))
    Fade(state, Field(slider, "Middle"))
    Fade(state, Field(slider, "Right"))
    -- Recolor the stepper glyphs and the thumb while retaining Blizzard's
    -- enabled alpha, click handlers, value semantics and narration.
    EditModeSkin.sliderContainers[container] = state
    HookInstance(container, "UpdateStepperStates", RefreshSliderContainer)
    HookInstance(container, "SetEnabled", RefreshSliderContainer)
    TrackSliderGlyphs(state, container)
    return true
end

local function SkinDropdown(state, dropdown)
    if not dropdown or not NS.Safety.CanControl(dropdown, true)
        or not NS.ControlSkin.ApplyButton(dropdown, state.owner, DROPDOWN_SPEC) then
        return false
    end
    -- Arrow and selection text remain Blizzard-owned semantic content.
    state.surfaces[dropdown] = true
    return true
end

local function SkinAccountCheckButtons(state, account)
    local checkButtons = Field(account, "settingsCheckButtons")
    if type(checkButtons) ~= "table" then return end
    local visited = 0
    for _, wrapper in pairs(checkButtons) do
        if visited >= 64 then break end
        visited = visited + 1
        SkinCheckButton(state, Field(wrapper, "Button"), wrapper)
    end
end

local function SkinSettingFrame(state, settingFrame)
    if not settingFrame then return end
    Attach(state, settingFrame, SETTING_SPEC)
    SkinDropdown(state, Field(settingFrame, "Dropdown"))
    SkinSlider(state, Field(settingFrame, "Slider"))
    SkinCheckButton(state, Field(settingFrame, "Button"), settingFrame)
end

local function SkinExtraButton(state, button)
    SkinButton(state, button, "button", 28)
end

-- Pooled setting frames keep their skin while Blizzard releases and acquires
-- them again; their own state hooks follow value and enabled changes. A
-- refresh therefore skins only frames without a pass in this skin
-- generation. A full apply (refresh false) skins every active frame.
local function NeedsSkin(state, frame, generation, refresh)
    if refresh and state.skinned[frame] == generation then return false end
    state.skinned[frame] = generation
    return true
end

local function SkinActiveSettings(state, dialog, refresh)
    local pools = Field(dialog, "pools")
    if not HasMethod(pools, "EnumerateActiveByTemplate") then return end
    local generation = Kit.SkinGeneration()
    for index = 1, #settingTemplates do
        for settingFrame in pools:EnumerateActiveByTemplate(settingTemplates[index]) do
            if NeedsSkin(state, settingFrame, generation, refresh) then
                SkinSettingFrame(state, settingFrame)
            end
        end
    end
    for button in pools:EnumerateActiveByTemplate(EXTRA_BUTTON_TEMPLATE) do
        if NeedsSkin(state, button, generation, refresh) then
            SkinExtraButton(state, button)
        end
    end
end

-- EditModeSystemSettingsDialogMixin:UpdateDialog acquires the setting and
-- extra-button frames for the selected system (Blizzard_EditMode/Shared/
-- EditModeDialogs.lua). The dialog's own UpdateDialog is post-hooked and the
-- frames Blizzard acquired are skinned then. The pools are never driven from
-- here: frames acquired by addon code are created in addon (tainted)
-- execution, and Edit Mode's slider callbacks drive the system layout.
-- UpdateSystems and every slider step call UpdateDialog for all systems;
-- Blizzard changes the dialog only for the attached one.
local function OnSettingsDialogUpdated(dialog, systemFrame)
    if NS.IsCombatLocked() or systemFrame == nil
        or systemFrame ~= Field(dialog, "attachedToSystem") then
        return
    end
    for _, state in pairs(EditModeSkin.owners) do
        if state.active then Dispatch(SkinActiveSettings, state, dialog, true) end
    end
end

local function SkinSettingsDialog(state, dialog)
    if not dialog then return end
    HookInstance(dialog, "UpdateDialog", OnSettingsDialogUpdated)
    SkinActiveSettings(state, dialog, false)
end

local function SkinManagerExplicit(state, frame)
    FadeNineSlice(state, Field(frame, "Border"))
    SkinDropdown(state, Field(frame, "LayoutDropdown"))
    SkinActionButtons(state, frame)
    for index = 1, #managerCheckButtons do
        local controller = Field(frame, managerCheckButtons[index])
        SkinCheckButton(state, Field(controller, "Button"), controller)
    end
    SkinSlider(state, Field(Field(frame, "GridSpacingSlider"), "Slider"))

    local account = Field(frame, "AccountSettings")
    local settingsContainer = Field(account, "SettingsContainer")
    FadeNineSlice(state, Field(settingsContainer, "BorderArt"))
    Fade(state, Field(Field(account, "Expander"), "Divider"))
    Attach(state, settingsContainer, ACCOUNT_SPEC)
    SkinAccountCheckButtons(state, account)
end

local function SkinDialogExplicit(state, dialog)
    FadeNineSlice(state, Field(dialog, "Border"))
    SkinButton(state, Field(dialog, "AcceptButton"), "buttonPrimary", 24)
    SkinButton(state, Field(dialog, "CancelButton"), "button", 24)
    SkinButton(state, Field(dialog, "SaveAndProceedButton"), "buttonPrimary", 24)
    SkinButton(state, Field(dialog, "ProceedButton"), "button", 24)
    SkinButton(state, Field(dialog, "CloseButton"), "button", 24)
    local buttons = Field(dialog, "Buttons")
    SkinButton(state, Field(buttons, "RevertChangesButton"), "button", 28)
    Fade(state, Field(buttons, "Divider"))
end

local function ApplyDialog(state, key, expected)
    if not state.active then return end
    local dialog = _G[key]
    if not NS.Safety.Public(dialog) or not dialog or expected and dialog ~= expected then return end
    if not expected and state.surfaces[dialog] and Kit.IsHidden(dialog) and Kit.HasShowHandler(dialog)
        and Kit.DeferHidden(dialog, state, ApplyDialog, state, key, dialog) then return end
    if NS.IsCombatLocked() then
        Owners.RunOrDefer(state, key, ApplyDialog, key)
        return
    end
    local settings = key == "EditModeSystemSettingsDialog"
    local mode = settings and SETTINGS_DIALOG_MODE or DIALOG_MODE
    if NS.GenericWindows.ApplyFrame(dialog, state.owner, mode) then state.surfaces[dialog] = true end
    if settings then Attach(state, Field(dialog, "Border"), SETTINGS_PANEL_SPEC) end
    SkinDialogExplicit(state, dialog)
end

local function ApplyRoots(state, frame)
    if not state.active or NS.IsCombatLocked() then return false, "combat" end
    frame = frame or _G.EditModeManagerFrame
    if not frame then return false, "missing-frame" end

    local applied, reason = NS.GenericWindows.ApplyFrame(frame, state.owner, MANAGER_MODE)
    if not applied then return false, reason end
    state.surfaces[frame] = true
    SkinManagerExplicit(state, frame)

    for index = 1, #dialogRoots do ApplyDialog(state, dialogRoots[index]) end

    SkinSettingsDialog(state, _G.EditModeSystemSettingsDialog)
    return true
end

local function OnEditModeEnter(state)
    if state.active and not NS.IsCombatLocked() then
        ApplyRoots(state, _G.EditModeManagerFrame)
    end
end

local function RegisterCallback(state)
    if state.callbackRegistered then return end
    EventRegistry:RegisterCallback("EditMode.Enter", OnEditModeEnter, state)
    state.callbackRegistered = true
end

function EditModeSkin.Apply(frame, owner)
    owner = owner or "editMode"
    if NS.IsCombatLocked() then return false, "combat" end
    frame = frame or _G.EditModeManagerFrame
    if not frame then return false, "missing-frame" end
    if not NS.Safety.CanDecorate(frame, true) then
        return false, "protected-frame"
    end

    local state = Owners.State(owner)
    state.active = true
    state.frame = frame
    HookInstance(frame, "SetHasActiveChanges", OnHasActiveChanges)
    RegisterCallback(state)
    return ApplyRoots(state, frame)
end

function EditModeSkin.Disable(_, owner)
    owner = owner or "editMode"
    if NS.IsCombatLocked() then return false, "combat" end
    local state = EditModeSkin.owners[owner]
    if not state then return true end
    state.active = false
    Kit.CancelDeferred(state)
    state.frame = nil
    state.skinned = setmetatable({}, { __mode = "k" })
    if state.callbackRegistered then
        EventRegistry:UnregisterCallback("EditMode.Enter", state)
        state.callbackRegistered = false
    end

    NS.GenericWindows.Disable(owner)
    NS.ControlSkin.DisableOwner(owner)
    NS.Cosmetics.RestoreOwner(owner)
    Kit.HideSurfaces(state)
    return true
end

return EditModeSkin
