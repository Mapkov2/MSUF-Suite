local _, NS = ...

-- The current mainline Game Menu rebuilds its buttons from buttonPool whenever
-- it is shown (GameMenuFrameMixin:InitButtons, Blizzard_GameMenu/Shared/
-- GameMenuFrame.lua). Styling a fixed set of globals therefore cannot cover it.
-- A post-hook on the menu's own InitButtons skins the buttons Blizzard just
-- acquired. The pool is never driven from here: frames that addon code
-- acquires are created in addon (tainted) execution. Blizzard's scripts,
-- callbacks and layout data are never replaced.

local GameMenuSkin = {
    directChildLimit = 64,
    hookedFrames = setmetatable({}, { __mode = "k" }),
}
NS.GameMenuSkin = GameMenuSkin

local Safety = NS.Safety
local Field = Safety.Field
local Kit = NS.AdapterKit

local frameStates = setmetatable({}, { __mode = "k" })
local activeFrames = setmetatable({}, { __mode = "k" })
local listenerRegistered = false

-- Core gives MSUF the same bounds as its native neighbor. Use those full
-- bounds for every menu button, including the generic panel-skin first pass.
local function ButtonSpec(reusePaint)
    return NS.ControlSkin.MarkFixedButtonSpec({
        role = "button",
        activeRole = "buttonPrimary",
        useControlShape = true,
        pillHeight = 32,
        inset = 0,
    }, reusePaint)
end
-- InitButtons recycles the native three-slice template. Keep its owned
-- paint, still checking slices and bindings. Direct addon children vary.
local POOLED_SPEC, BUTTON_SPEC = ButtonSpec(true), ButtonSpec(false)
local SHELL_SPEC = { role = "shell", inset = 0 }
local HEADER_SPEC = {
    role = "navigationActive", backgroundSurface = true,
    shape = "continuous",
    radius = 6,
    inset = 4,
}

local function SkinButton(button, owner, spec)
    return Safety.CanControl(button, false)
        and NS.ControlSkin.ApplyThreeSliceButton(button, owner, spec or BUTTON_SPEC) ~= nil
end

-- Both clients' MainMenuFrameButtonTemplate switch between two white
-- font slots. A private copy survives pointer and disabled-state
-- transitions without touching the shared GameFontHighlightLarge.
local primaryFont
local function StyleLabel(button, buttons, launcher)
    local base = GameFontHighlightLarge
    if not base or not Safety.HasMethod(button, "SetNormalFontObject")
        or not Safety.HasMethod(button, "SetHighlightFontObject") then return end
    local normal = Safety.Read(button, "GetNormalFontObject")
    local hover = Safety.Read(button, "GetHighlightFontObject")
    -- Core creates a named child next to the pool. Its fallback is
    -- UIPanelButtonTemplate, with different normal and highlight fonts.
    local bindNormal = normal == base or launcher and normal and normal == GameFontNormal
    local bindHover = hover == base or launcher and hover and hover == GameFontHighlight
    if not bindNormal and not bindHover then return end
    if not primaryFont then
        primaryFont = CreateFont("MSUFSkinGameMenuPrimary")
        primaryFont:CopyFontObject(base)
        primaryFont:SetTextColor(NS.Theme.GetColor("text"))
    end
    local slots = buttons[button] or {}
    if bindNormal then
        slots.normal = normal
        button:SetNormalFontObject(primaryFont)
    end
    if bindHover then
        slots.hover = hover
        button:SetHighlightFontObject(primaryFont)
    end
    buttons[button] = slots
end

-- Buttons can snapshot the font when binding a slot. Refresh only slots
-- still using our font, and give them back to Blizzard on disable.
local function UpdateLabels(buttons, restore)
    for button, slots in pairs(buttons) do
        if Safety.CanControl(button, false) then
            if slots.normal and Safety.Read(button, "GetNormalFontObject") == primaryFont then
                button:SetNormalFontObject(restore and slots.normal or primaryFont)
            end
            if slots.hover and Safety.Read(button, "GetHighlightFontObject") == primaryFont then
                button:SetHighlightFontObject(restore and slots.hover or primaryFont)
            end
        end
        if restore then buttons[button] = nil end
    end
end

function GameMenuSkin.VisitLabels(visit)
    if not primaryFont then return end
    for frame in pairs(activeFrames) do
        for button in pairs(frameStates[frame].buttons) do
            if Safety.CanAccessFrame(button) and Safety.Read(button, "IsEnabled") ~= false
                and Safety.Read(button, "GetNormalFontObject") == primaryFont then
                visit(Safety.Read(button, "GetFontString") or button, "text")
            end
        end
    end
end

local function SkinActiveButtons(pool, owner, buttons)
    if type(Field(pool, "EnumerateActive")) ~= "function" then return end
    for button in pool:EnumerateActive() do
        if SkinButton(button, owner, POOLED_SPEC) then StyleLabel(button, buttons) end
    end
end

-- Addon buttons can be direct GameMenuFrame children instead of pool members.
-- MSUF's own button may use the panel-button fallback template on some clients.
local function SkinDirectButtons(frame, owner, ...)
    local msufButton = MSUF_GameMenuButton or Field(frame, "MSUF")
    local pool = frame.buttonPool
    for index = 1, math.min(select("#", ...), GameMenuSkin.directChildLimit) do
        local button = select(index, ...)
        -- MainMenuFrameTemplates parents pooled buttons to this same frame;
        -- the pool pass already handles them once per native rebuild.
        if Kit.ObjectType(button) == "Button" and not pool:IsActive(button) then
            local applied
            if Field(button, "Left") and Field(button, "Center") and Field(button, "Right") then
                applied = SkinButton(button, owner)
            elseif button == msufButton and Safety.CanControl(button, false) then
                applied = NS.ControlSkin.ApplyButton(button, owner, BUTTON_SPEC)
            end
            if applied and button == msufButton then StyleLabel(button, frameStates[frame].buttons, true) end
        end
    end
end

local function SkinDirectChildren(frame, owner)
    Safety.Dispatch(SkinDirectButtons, frame, owner, Safety.Call(frame, "GetChildren"))
end

local function FadeShell(frame, owner)
    local border = frame.Border
    if border then
        NS.Cosmetics.Fade(border.Bg, owner)
        NS.Cosmetics.FadeNineSlice(border, owner)
    end
    NS.Cosmetics.FadeDialogHeader(frame.Header, owner)
end

local function HeaderText(frame)
    return frame.Header and frame.Header.Text
end

-- The header title takes the theme's title color. Its native color comes
-- back on disable only while ours is still shown (AdapterKit text colors).
local function RefreshActiveFrames()
    if primaryFont then
        primaryFont:CopyFontObject(GameFontHighlightLarge)
        primaryFont:SetTextColor(NS.Theme.GetColor("text"))
    end
    for frame in pairs(activeFrames) do
        local frameState = frameStates[frame]
        if frameState then
            Kit.RefreshTextColors(frameState.textColors)
            UpdateLabels(frameState.buttons, false)
        end
    end
end

local function RegisterThemeListener()
    if listenerRegistered then
        return
    end
    listenerRegistered = true
    NS.Registry.AddListener(GameMenuSkin, function(_, domain, key)
        if domain == "theme" or domain == "profile" or domain == "typography"
            or domain == "color" and (key == "text" or key == "title") then
            NS.Registry.QueueJob(RefreshActiveFrames)
        end
    end)
end

-- Blizzard rebuilds these unprotected buttons even in combat. Paint only
-- while the menu is shown; each control keeps its own protection guard.
local function OnButtonsInitialized(frame)
    local frameState = frameStates[frame]
    if not frameState or not activeFrames[frame] or Safety.Read(frame, "IsShown") ~= true then return end
    Safety.Dispatch(SkinActiveButtons, frame.buttonPool, frameState.owner, frameState.buttons)
    SkinDirectChildren(frame, frameState.owner)
    -- Other addons can create their button in an OnShow hook after InitButtons.
    -- Store/trial events may rebuild the pool again before that next frame.
    if not frameState.directRefreshQueued then
        frameState.directRefreshQueued = true
        C_Timer.After(0, frameState.refreshDirectChildren)
    end
end

local function HookInitButtons(frame)
    if GameMenuSkin.hookedFrames[frame] then return end
    GameMenuSkin.hookedFrames[frame] = Kit.HookFunction(frame, "InitButtons", OnButtonsInitialized)
end

function GameMenuSkin.Apply(frame, owner)
    frame = frame or _G.GameMenuFrame
    owner = owner or "gameMenu"
    if not frame then
        return false, "missing-frame"
    end
    if not Safety.CanDecorate(frame, false) then
        return false, "protected-frame"
    end

    local pool = frame.buttonPool
    if type(Field(pool, "EnumerateActive")) ~= "function" then
        return false, "missing-pool"
    end

    local frameState = frameStates[frame]
    if not frameState then
        frameState = { textColors = Kit.NewTextColors(), buttons = Kit.WeakSet() }
        frameState.refreshDirectChildren = function()
            frameState.directRefreshQueued = nil
            if activeFrames[frame] and Safety.Read(frame, "IsShown") == true then
                SkinDirectChildren(frame, frameState.owner)
            end
        end
        frameStates[frame] = frameState
    end

    if not NS.Surface.Ensure(frame, SHELL_SPEC, nil, true) then
        return false, "shell-failed"
    end
    if frame.Header then
        NS.Surface.Ensure(frame.Header, HEADER_SPEC, nil, true)
    end

    FadeShell(frame, owner)
    Kit.SetTextColor(frameState.textColors, HeaderText(frame), "title")
    SkinActiveButtons(pool, owner, frameState.buttons)
    SkinDirectChildren(frame, owner)

    frameState.owner = owner
    activeFrames[frame] = true
    HookInitButtons(frame)
    RegisterThemeListener()
    return true
end

function GameMenuSkin.Disable(frame, owner)
    frame = frame or _G.GameMenuFrame
    owner = owner or "gameMenu"
    if not frame then
        return false, "missing-frame"
    end
    if NS.IsCombatLocked() then
        return false, "combat"
    end

    NS.Surface.SetVisible(frame, false)
    if frame.Header then
        NS.Surface.SetVisible(frame.Header, false)
    end
    NS.ControlSkin.DisableOwner(owner)
    NS.Cosmetics.RestoreOwner(owner)

    local frameState = frameStates[frame]
    if frameState then
        UpdateLabels(frameState.buttons, true)
        Kit.RestoreTextColors(frameState.textColors)
    end
    activeFrames[frame] = nil
    return true
end
