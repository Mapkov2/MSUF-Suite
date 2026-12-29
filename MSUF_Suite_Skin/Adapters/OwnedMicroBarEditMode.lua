local _, NS = ...

-- MSUF Edit Mode for the Micro Bar (OwnedMicroBar.lua, which loads after
-- this file): the registered element with its captured state, drag moves,
-- position reset and extra controls. OwnedMicroBar hands over its table and
-- two placements with Attach when it loads, and its bar frame once it exists.
-- While Blizzard's layout engine places the menu the element shows the menu
-- itself, and the first edit hands it to the owned bar (TakeOver).
local EditMode = {
    registered = false,
}
NS.OwnedMicroBarEditMode = EditMode

local Layout = NS.OwnedMicroBarLayout
local Settings = Layout.Settings
local ReadNumber = Layout.ReadNumber
local IsOwnedMode = Layout.IsOwnedMode
local MAX_BUTTONS_PER_LINE = Layout.MAX_BUTTONS_PER_LINE

local Visibility = NS.OwnedMicroBarVisibility
local ApplyVisibility = Visibility.Apply
local Call = NS.Safety.Call
local Public = NS.Safety.Public
local ParentIs = NS.AdapterKit.ParentIs

local EDIT_OWNER, EDIT_ID = "MSUFSuite.Skin", "microBar"
local owner, bar, place, applyOwned
-- True while an MSUF Edit Mode session runs (onSessionChanged); a session start syncs every mover.
local session = false

-- owner is the OwnedMicroBar table (active, suspended) and bar its frame, nil
-- until the bar took the menu once. place(settings) puts the bar at its saved position;
-- applyOwned(settings) applies the settings to the menu the bar holds.
function EditMode.Attach(ownedBar, barFrame, applyPosition, applyToRoot)
    owner, bar, place, applyOwned = ownedBar, barFrame, applyPosition, applyToRoot
end

-- A captured state belongs to one skin profile. The name tells which: undo
-- and reset store a new table for the same profile (Core/DatabaseProfiles.lua).
local function ProfileName()
    return NS.RootDB and NS.RootDB.activeProfile
end

local function EditAPI()
    local api = NS.SuiteCore().HostBridge.EditModeAPI()
    if type(api) == "table" and type(api.RegisterElement) == "function" then
        return api
    end
end

local function RoundTenth(value)
    if value >= 0 then return math.floor(value * 10 + 0.5) / 10 end
    return math.ceil(value * 10 - 0.5) / 10
end

-- The menu while Blizzard's layout engine places it. Nil while Blizzard shows
-- it elsewhere (vehicle) or not at all, and where MSUF has its own mover for
-- Blizzard's Micro Menu (Retail): one menu, one mover.
local function NativeMenu()
    local menu = MicroMenu
    if not NS.MicroMenuSkin.active or not ParentIs(menu, MicroMenuContainer)
        or Call(menu, "IsShown") == false then return nil end
    local api = EditAPI()
    local native = api and api.GetElementCapabilities and api.GetElementCapabilities("MSUF.Blizzard", "micromenu")
    if native and native.available then return nil end
    return menu
end

-- The native menu's center as an offset from the screen's center.
local function NativeSpot()
    local menu = NativeMenu()
    if not menu then return nil end
    local x, y = Call(menu, "GetCenter")
    local screenX, screenY = Call(UIParent, "GetCenter")
    local screenScale = ReadNumber(UIParent, "GetEffectiveScale", 0)
    if not (Public(x) and Public(y) and x and y and screenX and screenY) or screenScale <= 0 then return nil end
    local scale = ReadNumber(menu, "GetEffectiveScale", screenScale) / screenScale
    return x * scale - screenX, y * scale - screenY
end

-- Edit Mode never sends the player to the layout engine setting: the first
-- edit hands Blizzard's menu to the owned bar on the spot it has now. The
-- captured state holds the engine, so undo and discard hand it back.
local function TakeOver()
    local settings = Settings()
    if IsOwnedMode(settings) then return true end
    local x, y = NativeSpot()
    if not x or NS.IsCombatLocked() then return false end
    settings.layoutPoint, settings.layoutRelativePoint = "CENTER", "CENTER"
    settings.layoutX, settings.layoutY = RoundTenth(x), RoundTenth(y)
    settings.positionPreset = "custom"
    -- Disabling the owned bar ended its Edit Mode view.
    Visibility.SetEditSession(session)
    return NS.MicroMenuSkin.SetOption("layoutMode", "owned")
end

-- Where a move starts: the saved position, or the spot the native menu had.
local function StartSpot(state)
    if state.nativeX then return "CENTER", "CENTER", state.nativeX, state.nativeY end
    return state.point, state.relativePoint, state.x, state.y
end

local function PlaceEditPosition(point, relativePoint, x, y, commit)
    local settings = Settings()
    if not settings or not bar or NS.IsCombatLocked() then return false end
    if type(x) ~= "number" or type(y) ~= "number"
        or x ~= x or y ~= y or math.abs(x) > 4096 or math.abs(y) > 4096 then
        return false
    end
    if commit then
        settings.layoutPoint = point
        settings.layoutRelativePoint = relativePoint
        settings.layoutX = RoundTenth(x)
        settings.layoutY = RoundTenth(y)
        settings.positionPreset = "custom"
        return place(settings)
    end
    bar:ClearAllPoints()
    bar:SetPoint(point, UIParent, relativePoint, x, y)
    return true
end

local function EditState()
    local settings = Settings()
    if not settings then return nil end
    local nativeX, nativeY
    if not IsOwnedMode(settings) then nativeX, nativeY = NativeSpot() end
    return {
        profile = ProfileName(),
        layoutMode = settings.layoutMode,
        preset = settings.preset,
        priorBar = NS.DB and NS.DB.theme and NS.DB.theme.classColorBase and NS.DB.theme.classColorBase.microPreset,
        nativeX = nativeX,
        nativeY = nativeY,
        point = settings.layoutPoint,
        relativePoint = settings.layoutRelativePoint,
        x = settings.layoutX,
        y = settings.layoutY,
        positionPreset = settings.positionPreset,
        orientation = settings.orientation,
        buttonsPerLine = settings.buttonsPerLine,
        spacing = settings.spacing,
        scale = settings.scale,
        padding = settings.padding,
    }
end

local function ValidEditState(state)
    return type(state) == "table" and state.profile == ProfileName() and type(state.layoutMode) == "string"
        and type(state.point) == "string" and type(state.relativePoint) == "string"
        and type(state.x) == "number" and type(state.y) == "number"
        and (state.orientation == "horizontal" or state.orientation == "vertical")
        and type(state.buttonsPerLine) == "number" and state.buttonsPerLine >= 1
        and state.buttonsPerLine <= MAX_BUTTONS_PER_LINE
        and type(state.spacing) == "number" and state.spacing >= -8 and state.spacing <= 16
        and type(state.scale) == "number" and state.scale >= 0.5 and state.scale <= 1.5
        and type(state.padding) == "number" and state.padding >= 0 and state.padding <= 16
end

-- Labels are locale keys: NS.L exists once the skin finished loading, so
-- they are resolved when the element registers (EditMode.Register).
local function EditOption(key, labelKey, minimum, maximum, step)
    return {
        id = key, labelKey = labelKey, kind = "number", min = minimum, max = maximum, step = step,
        get = function()
            local settings = Settings()
            return settings and settings[key]
        end,
        set = function(value) return TakeOver() and NS.MicroMenuSkin.SetOption(key, value) end,
    }
end

local function OrientationToggle(orientation, labelKey)
    return {
        id = orientation, labelKey = labelKey, kind = "toggle",
        get = function()
            local settings = Settings()
            return settings and settings.orientation == orientation
        end,
        set = function(on)
            return on and TakeOver() and NS.MicroMenuSkin.SetOption("orientation", orientation) or false
        end,
    }
end

local editControls = {
    EditOption("buttonsPerLine", "Per line", 1, MAX_BUTTONS_PER_LINE, 1),
    EditOption("spacing", "Spacing", -8, 16, 1),
    {
        id = "size", labelKey = "Size (%)", kind = "number", min = 50, max = 150, step = 1,
        get = function()
            local settings = Settings()
            return settings and math.floor((settings.scale or 1) * 100 + 0.5)
        end,
        set = function(value) return TakeOver() and NS.MicroMenuSkin.SetOption("scale", value / 100) end,
    },
    EditOption("padding", "Space around", 0, 16, 1),
    OrientationToggle("vertical", "Vertical"),
    OrientationToggle("horizontal", "Horizontal"),
}

local editElement = {
    id = EDIT_ID, labelKey = "Micro Bar", groupKey = "MSUF Suite", order = 450,
    -- Its size is the Size (%) field; the host's read-only W/H line never shows.
    sizeSummary = false,
    getFrame = function()
        if IsOwnedMode(Settings()) then return bar end
        return NativeMenu()
    end,
    isEnabled = function()
        if not IsOwnedMode(Settings()) then return NativeMenu() ~= nil end
        return owner.active and not owner.suspended and NS.DB.skins.microMenu ~= false
    end,
    captureState = EditState,
    restoreState = function(state)
        local settings = Settings()
        if not settings or not ValidEditState(state) or NS.IsCombatLocked() then return false end
        -- TakeOver turned the Blizzard look into a custom one with the engine.
        if settings.layoutMode ~= state.layoutMode then
            settings.layoutMode, settings.preset = state.layoutMode, state.preset
            local base = NS.DB and NS.DB.theme and NS.DB.theme.classColorBase
            if base and state.priorBar ~= nil then base.microPreset = state.priorBar end
        end
        settings.layoutPoint, settings.layoutRelativePoint = state.point, state.relativePoint
        settings.layoutX, settings.layoutY = state.x, state.y
        settings.positionPreset = state.positionPreset
        settings.orientation = state.orientation
        settings.buttonsPerLine = state.buttonsPerLine
        settings.spacing = state.spacing
        settings.scale = state.scale
        settings.padding = state.padding
        Visibility.SetEditSession(session)
        local refreshed = true
        if NS.MicroMenuSkin.active then
            refreshed = NS.MicroMenuSkin.RefreshActive()
        elseif owner.active then
            refreshed = applyOwned(settings)
        end
        return refreshed ~= false and refreshed ~= nil
    end,
    movePosition = function(request)
        local state = request and request.state
        if not ValidEditState(state) then return false end
        local deltaX, deltaY = tonumber(request.deltaX) or 0, tonumber(request.deltaY) or 0
        local commit = request.phase == "commit"
        if not IsOwnedMode(Settings()) then
            -- A click on the mover is a drag that goes nowhere.
            if not commit and math.abs(deltaX) < 1 and math.abs(deltaY) < 1 then return true end
            if not TakeOver() then return false end
        end
        local scale = ReadNumber(bar, "GetScale", 1)
        if scale <= 0 then scale = 1 end
        local point, relativePoint, x, y = StartSpot(state)
        return PlaceEditPosition(point, relativePoint, x + deltaX / scale, y + deltaY / scale, commit)
    end,
    resetPosition = function()
        local defaults = NS.Defaults.icons.microMenu
        local settings = Settings()
        if not IsOwnedMode(settings) or NS.IsCombatLocked() then return false end
        settings.layoutPoint = defaults.layoutPoint
        settings.layoutRelativePoint = defaults.layoutRelativePoint
        settings.layoutX, settings.layoutY = defaults.layoutX, defaults.layoutY
        settings.positionPreset = defaults.positionPreset
        return place(settings)
    end,
    onSessionChanged = function(enabled)
        session = enabled == true
        Visibility.SetEditSession(enabled)
        if owner.active and not owner.suspended then
            ApplyVisibility(Settings())
        end
    end,
    extraControls = editControls,
    openSettings = function()
        local open = _G.MSUF2_Open
        if type(open) ~= "function" then return false end
        open("suite_skin")
        return true
    end,
}

local function LocalizeEditElement()
    local L = NS.L
    editElement.label, editElement.group = L[editElement.labelKey], L[editElement.groupKey]
    for index = 1, #editControls do
        local control = editControls[index]
        control.label = L[control.labelKey]
    end
end

-- Registers the element once MSUF Edit Mode is loaded.
function EditMode.Register()
    if EditMode.registered then return true end
    local api = EditAPI()
    if not api then return false end
    LocalizeEditElement()
    EditMode.registered = api.RegisterElement(EDIT_OWNER, editElement) == true
    return EditMode.registered
end

function EditMode.RefreshOwner()
    local api = session and EditMode.registered and EditAPI()
    if api and api.RefreshOwner then api.RefreshOwner(EDIT_OWNER) end
end

function EditMode.Enter()
    local api = EditAPI()
    return api and api.EnterEditMode and api.EnterEditMode(EDIT_OWNER, EDIT_ID) == true
end
