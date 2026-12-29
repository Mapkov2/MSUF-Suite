local _, NS = ...

-- Blizzard owns the selector, icon data, editing and all macro commands.
-- Only decorate the named controls and the selector's verified template art.
local MacroWindow = { states = setmetatable({}, { __mode = "k" }) }
NS.MacroWindow = MacroWindow
local loadFrame = CreateFrame("Frame")
local requestedOwner

local Safety = NS.Safety
local Read = Safety.Read
local Public = Safety.Public
local Dispatch = Safety.Dispatch
local Kit = NS.AdapterKit

local MACRO_ADDON = "Blizzard_MacroUI"
local divider = "interface\\classtrainerframe\\ui-classtrainer-horizontalbar"
local slotBackdrop = "interface\\buttons\\ui-emptyslot-disabled"

-- Surface keeps a reference to its spec, so these are shared and unchanged.
local SLOT_SPEC = {
    role = "button", activeRole = "navigationActive",
    shape = "continuous", radius = 4, inset = -2,
    forceEdge = true, activeEdge = true, interactive = true,
    allowImplicitProtected = true,
}
local FRAME_SPEC = {
    role = "popup", shape = "continuous", radius = 8, windowCorners = true,
    border = 1, fillAlphaScale = 1.10,
    inset = 0, allowImplicitProtected = true,
}
local INSET_SPEC = {
    role = "panel", shape = "continuous", radius = 6,
    inset = 0, allowImplicitProtected = true,
}
local GRID_SPEC = {
    role = "card", shape = "continuous", radius = 6,
    inset = -1, forceEdge = true, allowImplicitProtected = true,
}
local TEXT_SPEC = {
    role = "input", shape = "continuous", radius = 6,
    inset = 0, forceEdge = true, allowImplicitProtected = true,
}
local SAVE_SPEC = { role = "buttonPrimary", useControlShape = true, pillHeight = 22, inset = 1 }
local NAME_SPEC = { role = "input", useControlShape = true, pillHeight = 22, inset = -2 }
local textSettings = { color = { text = true, muted = true } }

-- Resolve load-on-demand widgets only after their template is available.
local function MacroWidget(name)
    local widget = _G[name]
    if Public(widget) and type(widget) == "table" and not Safety.IsForbidden(widget) then return widget end
end

local function RefreshColors()
    if NS.IsCombatLocked() then return end
    for _, state in pairs(MacroWindow.states) do
        if state.active then Kit.RefreshTextColors(state.textColors) end
    end
end

local function StyleText(state)
    local colors = state.textColors
    Kit.SetTextColor(colors, MacroWidget("MacroFrameText"), "text")
    Kit.SetTextColor(colors, MacroWidget("MacroFrameEnterMacroText"), "text")
    Kit.SetTextColor(colors, MacroWidget("MacroFrameCharLimitText"), "muted")
    -- The window pass may already own the native gold on GameFontNormalLarge.
    -- Keep its original color in the same record until the skin is released.
    NS.BlizzardYellow.SetSettingsText(state.titles, MacroWidget("MacroFrameSelectedMacroName"), "title")
    NS.Registry.WatchSettings(RefreshColors, textSettings)
end

-- MacroFrame's native art is laid out above its background. Keep exact
-- original alpha values like Bags does, so the adapter can restore them when
-- Blizzard-window skinning is disabled without depending on another owner.
local function HideNative(state, region)
    if not Public(region) or not region or not Safety.HasMethod(region, "SetAlpha")
        or not Safety.CanDecorate(region, true) then
        return false
    end
    local alpha = Read(region, "GetAlpha")
    if type(alpha) ~= "number" then return false end
    -- Hidden already, here or by the window pass, which then keeps the native value itself.
    if alpha == 0 then return true end
    if state.nativeAlpha[region] == nil then state.nativeAlpha[region] = alpha end
    region:SetAlpha(0)
    return true
end

local function RestoreNative(state)
    for region, alpha in pairs(state.nativeAlpha) do
        if Safety.CanDecorate(region, true) and Read(region, "GetAlpha") == 0 then region:SetAlpha(alpha) end
        state.nativeAlpha[region] = nil
    end
end

local function HideDialogPiece(region, state)
    HideNative(state, region)
end

local function StyleIconHint(state, label, font)
    if not state.active or not Public(font) or not Kit.CanPaint(label) then return end
    local role = font and font == GameFontDisableSmall and "disabled" or "text"
    NS.BlizzardYellow.SetSettingsText(state.titles, label, role)
end

local function StyleNameDialog(state)
    local box = Safety.Field(MacroWidget("MacroPopupFrame"), "BorderBox")
    if not Public(box) or not Kit.CanPaint(box) then return end
    -- SelectionFrameTemplate is itself a NineSlice, not its parent.
    NS.Cosmetics.VisitNineSlice(box, HideDialogPiece, state)
    local colors = state.textColors
    Kit.SetTextColor(colors, box.EditBoxHeaderText, "text")
    Kit.SetTextColor(colors, box.IconSelectionText, "text")
    local details = Kit.Path(box, "SelectedIconArea", "SelectedIconText")
    if Public(details) and Kit.CanPaint(details) then
        NS.BlizzardYellow.SetSettingsText(state.titles, details.SelectedIconHeader, "title")
        local hint = details.SelectedIconDescription
        if Public(hint) and Kit.CanPaint(hint) then
            -- The popup changes fonts when an icon is absent from the filter.
            StyleIconHint(state, hint, Read(hint, "GetFontObject"))
            if not state.hintHooked then
                state.hintHooked = Kit.HookFunction(hint, "SetFontObject", state.styleHint)
            end
        end
    end
    local input = box.IconSelectorEditBox
    if not Public(input) or not Kit.SkinControl(state, input, NAME_SPEC, "ApplySearchBox") then return end
    Kit.SetTextColor(colors, input, "text")
    HideNative(state, input.IconSelectorPopupNameLeft)
    HideNative(state, input.IconSelectorPopupNameMiddle)
    HideNative(state, input.IconSelectorPopupNameRight)
end

local function TexturePath(region)
    local path = Read(region, "GetTexture")
    if type(path) ~= "string" then return nil end
    return path:gsub("/", "\\"):lower():gsub("%.blp$", "")
end

-- The divider's right half is an anonymous texture anchored to the named
-- left half; secret anchors are never compared.
local function FollowsDividerLeft(region)
    local point, relativeTo, relativePoint = Safety.Call(region, "GetPoint", 1)
    if not Public(point) or not Public(relativeTo) or not Public(relativePoint) then return false end
    return point == "LEFT" and relativeTo ~= nil and relativeTo == MacroWidget("MacroHorizontalBarLeft")
        and relativePoint == "RIGHT"
end

local function StyleFrameRegions(state, ...)
    local title = NS.SuiteCore().PublicText(_G.CREATE_MACROS)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if Safety.HasMethod(region, "GetTexture")
            and (TexturePath(region) == divider or FollowsDividerLeft(region)) then
            HideNative(state, region)
        elseif title and Read(region, "GetObjectType") == "FontString"
            and Read(region, "GetText") == title then
            NS.BlizzardYellow.SetSettingsText(state.titles, region, "title")
        end
    end
end

local function HasTemplateCoords(region)
    -- GetTexture can return a file ID. GetTexCoord returns four XY pairs
    -- (UL, LL, UR, LR), unlike the four arguments of SetTexCoord.
    local a, b, c, d, e, f, g, h = Safety.Call(region, "GetTexCoord")
    local low, high = 0.140625, 0.84375
    return Public(a) and Public(b) and Public(c) and Public(d) and Public(e) and Public(f) and Public(g) and Public(h)
        and a == low and b == low and c == low and d == high and e == high and f == low and g == high and h == high
end

-- SelectorButtonTemplate has one BACKGROUND texture for the empty slot. Its
-- icon is the NormalTexture, so it remains Blizzard-owned and visible.
local function FadeBackgroundRegions(state, ...)
    for index = 1, select("#", ...) do
        local region = select(index, ...)
        if Read(region, "GetDrawLayer") == "BACKGROUND"
            and (TexturePath(region) == slotBackdrop or HasTemplateCoords(region)) then
            HideNative(state, region)
        end
    end
end

-- The picker uses SelectorButtonTemplate too. Keep its own selection,
-- drag and hover feedback. Only its static empty-slot bezel needs removal.
local function StylePickerIcon(state, button)
    if not state.active or NS.IsCombatLocked() or not Kit.CanPaint(button) or state.pickerIcons[button] then return end
    FadeBackgroundRegions(state, Safety.Call(button, "GetRegions"))
    state.pickerIcons[button] = true
end

local function StylePicker(state)
    local popup = MacroWidget("MacroPopupFrame")
    if not popup then return end
    StylePickerIcon(state, Kit.Path(popup, "BorderBox", "SelectedIconArea", "SelectedIconButton"))
    local scrollBox = Kit.Path(popup, "IconSelector", "ScrollBox")
    if not Kit.CanPaint(scrollBox) then return end
    if not state.pickerEvent then
        state.pickerScrollBox = scrollBox
        state.pickerEvent = Kit.RegisterRowCallback(scrollBox, StylePickerIcon, state)
    end
    Kit.ForEachRow(scrollBox, state.stylePickerIcon)
end

local function Selected(button)
    return Read(button and button.SelectedTexture, "IsShown") == true
end

-- True while a pooled slot still carries the art and surface of this pass.
-- A slot whose surface another skin replaced meanwhile takes a new one.
local function SlotStyled(state, button)
    local surface = state.slotSurfaces[button]
    return state.styledSlots[button] == state.pass and surface ~= nil
        and surface.spec == SLOT_SPEC and surface.visible ~= false
end

local function StyleSlot(state, button)
    if not state.active or NS.IsCombatLocked() or not button
        or not Safety.CanCreateRegions(button, true)
        or not button.Icon or not button.SelectedTexture then
        return false
    end
    -- Blizzard initializes pooled slots on every scroll and Update; a slot
    -- styled in this pass only follows the selection.
    if SlotStyled(state, button) then
        NS.Surface.SetActive(button, Selected(button))
        return true
    end
    FadeBackgroundRegions(state, Safety.Call(button, "GetRegions"))
    HideNative(state, button.SelectedTexture)
    HideNative(state, button.Highlight)
    local surface = NS.Surface.Attach(button, SLOT_SPEC)
    if not surface then return false end
    -- The icon is native ARTWORK. Put the transparent edge above it while
    -- retaining Blizzard's normal icon, name, drag and click behavior.
    surface.edge:SetDrawLayer("OVERLAY", 2)
    Kit.SetTextColor(state.textColors, button.Name, "text")
    state.buttons[button] = true
    state.slotSurfaces[button] = surface
    state.styledSlots[button] = state.pass
    NS.Surface.SetActive(button, Selected(button))
    return true
end

local function SyncSelection(state, button)
    if SlotStyled(state, button) then NS.Surface.SetActive(button, Selected(button)) end
end

-- The native marker is hidden, so a macro picked or a list scrolled in combat
-- gets its marks, and a slot created there its skin, in one pass after it.
local function FinishAfterCombat(state)
    NS.CombatGate.RunOrDefer("macro-window:selection", state.refresh)
end

local function RefreshVisibleSelection(state)
    if not state.active then return end
    if NS.IsCombatLocked() then return FinishAfterCombat(state) end
    Kit.ForEachRow(state.scrollBox, state.syncSelection)
end

local function StyleFrame(state, frame)
    local previous = NS.Registry.GetSurface(frame)
    if NS.Surface.Attach(frame, FRAME_SPEC) and not previous then state.rootOwned = true end
    HideNative(state, frame.Bg)
    HideNative(state, frame.NineSlice)
    HideNative(state, MacroWidget("MacroFramePortrait"))
    local portraitContainer = frame.PortraitContainer
    HideNative(state, portraitContainer)
    HideNative(state, portraitContainer and portraitContainer.portrait)
    HideNative(state, MacroWidget("MacroFrameSelectedMacroBackground"))
    HideNative(state, MacroWidget("MacroHorizontalBarLeft"))
    StyleFrameRegions(state, Safety.Call(frame, "GetRegions"))
    local inset = frame.Inset
    if inset and Safety.CanCreateRegions(inset, true) then
        HideNative(state, inset.Bg)
        HideNative(state, inset.NineSlice)
        if NS.Surface.Attach(inset, INSET_SPEC) then state.inset = inset end
    end
    local background = MacroWidget("MacroFrameTextBackground")
    if background and Safety.CanCreateRegions(background, true) then
        HideNative(state, background.NineSlice)
        if NS.Surface.Attach(background, TEXT_SPEC) then state.textBackground = background end
    end
    Kit.SkinControl(state, MacroWidget("MacroSaveButton"), SAVE_SPEC)
    StyleText(state)
    StyleNameDialog(state)
    StylePicker(state)
    StyleSlot(state, frame.SelectedMacroButton)
end

-- CallbackRegistry passes the registration owner first: the frame state.
local function OnRowInitialized(state, button)
    if not state.active then return end
    if NS.IsCombatLocked() then return FinishAfterCombat(state) end
    StyleSlot(state, button)
end

-- Styles the window chrome once per pass, then the visible slots. The first
-- pass waits until Blizzard shows the window: ADDON_LOADED fires while the
-- hidden MacroFrame still has no selector view.
local function Refresh(state)
    local frame = state.frame
    if not state.active or NS.IsCombatLocked() or not Safety.CanCreateRegions(frame, true) then
        return false
    end
    if Safety.HasMethod(frame, "IsShown") and Read(frame, "IsShown") ~= true then return true end
    if state.chromePass ~= state.pass then
        StyleFrame(state, frame)
        state.chromePass = state.pass
    end
    local selector = frame.MacroSelector
    local scrollBox = selector and selector.ScrollBox
    -- The selector can finish initializing after ADDON_LOADED. OnShow retries
    -- once Blizzard has built it.
    if not Safety.HasMethod(scrollBox, "ForEachFrame") then return true end
    if state.gridPass ~= state.pass then
        if NS.Surface.Attach(selector, GRID_SPEC) then state.grid, state.gridPass = selector, state.pass end
    end
    state.scrollBox = scrollBox
    if not state.event then
        state.event = Kit.RegisterRowCallback(scrollBox, OnRowInitialized, state)
    end
    -- ForEachRow waits for Blizzard's list view; the row callback covers the
    -- rows Blizzard initializes once the view exists.
    Kit.ForEachRow(scrollBox, state.styleSlot)
    return true
end

-- Per-frame state; its callbacks are built once, never per row or click.
local function FrameState(frame)
    local state = MacroWindow.states[frame]
    if state then return state end
    state = {
        buttons = setmetatable({}, { __mode = "k" }),
        textColors = Kit.NewTextColors(),
        titles = Kit.WeakSet(),
        pickerIcons = Kit.WeakSet(),
        nativeAlpha = setmetatable({}, { __mode = "k" }),
        -- pooled slot -> the pass that styled it, and its surface
        styledSlots = setmetatable({}, { __mode = "k" }),
        slotSurfaces = setmetatable({}, { __mode = "k" }),
        pass = 0,
    }
    state.styleSlot = function(button) StyleSlot(state, button) end
    state.stylePickerIcon = function(button) StylePickerIcon(state, button) end
    state.styleHint = function(label, font) Dispatch(StyleIconHint, state, label, font) end
    state.syncSelection = function(button) SyncSelection(state, button) end
    state.refreshSelection = function() Dispatch(RefreshVisibleSelection, state) end
    -- Blizzard's OnShow and Update run this inside their own call chain.
    state.refresh = function() Dispatch(Refresh, state) end
    MacroWindow.states[frame] = state
    return state
end

local function HookFrame(state, frame)
    if not state.showHooked and Safety.HasMethod(frame, "HookScript") then
        Safety.HookScript(frame, "OnShow", state.refresh)
        state.showHooked = true
    end
    -- Blizzard rebuilds the macro selector on opening, tab changes and
    -- UPDATE_MACROS. As with Bags:UpdateItems, finish its native Update first.
    if not state.updateHooked and Kit.HookFunction(frame, "Update", state.refresh) then
        state.updateHooked = true
    end
    -- Each tab selects the first macro after Update. SelectMacro covers
    -- clicks and deletions too, once after the selector updates its textures.
    if not state.selectionHooked and Kit.HookFunction(frame, "SelectMacro", state.refreshSelection) then
        state.selectionHooked = true
    end
end

-- A full pass: each enable, and the catalog pass (GenericWindows applies this
-- again after its own pass over the window). Blizzard's OnShow and Update
-- only style what the current pass has not styled yet.
function MacroWindow.Apply(frame, owner)
    if not frame or NS.IsCombatLocked() or not Safety.CanCreateRegions(frame, true) then
        return false
    end
    local state = FrameState(frame)
    state.active, state.owner, state.frame = true, owner, frame
    state.pass = state.pass + 1
    HookFrame(state, frame)
    -- Register the top-level window before the load-on-demand panel opens.
    -- Its popup skin remains the template for the chrome.
    state.openingMotion = state.openingMotion or NS.ContentMotion.Watch(frame, state, true)
    state.geometryMotion = state.geometryMotion or NS.WindowMotion.Watch(frame, state)
    return Refresh(state)
end

function MacroWindow.Start(owner)
    requestedOwner = owner
    local frame = MacroWidget("MacroFrame")
    if frame then
        loadFrame:UnregisterEvent("ADDON_LOADED")
        return MacroWindow.Apply(frame, owner)
    end
    if NS.Client.HasAddOn(MACRO_ADDON) == false then
        return false
    end
    loadFrame:RegisterEvent("ADDON_LOADED")
    return true
end

loadFrame:SetScript("OnEvent", function(self, event, addon)
    if event ~= "ADDON_LOADED" or addon ~= MACRO_ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    local frame = MacroWidget("MacroFrame")
    if requestedOwner and frame then
        MacroWindow.Apply(frame, requestedOwner)
    end
end)

local function ReleaseState(state)
    state.active = false
    if state.openingMotion then
        NS.ContentMotion.Unwatch(state, state.frame)
        state.openingMotion = nil
    end
    if state.geometryMotion then
        NS.WindowMotion.Unwatch(state.frame, state)
        state.geometryMotion = nil
    end
    if state.event then
        Kit.UnregisterRowCallback(state.scrollBox, state.event, state)
        state.event = nil
    end
    if state.pickerEvent then
        Kit.UnregisterRowCallback(state.pickerScrollBox, state.pickerEvent, state)
        state.pickerEvent = nil
    end
    state.pickerIcons = Kit.WeakSet()
    RestoreNative(state)
    Kit.RestoreTextColors(state.textColors)
    NS.BlizzardYellow.ReleaseSettings(state.titles)
    for button in pairs(state.buttons) do NS.Surface.SetVisible(button, false) end
    if state.rootOwned then NS.Surface.SetVisible(state.frame, false) end
    if state.inset then NS.Surface.SetVisible(state.inset, false) end
    if state.grid then NS.Surface.SetVisible(state.grid, false) end
    if state.textBackground then NS.Surface.SetVisible(state.textBackground, false) end
end

function MacroWindow.Disable(owner)
    if NS.IsCombatLocked() then return false end
    if requestedOwner == owner then
        requestedOwner = nil
        loadFrame:UnregisterEvent("ADDON_LOADED")
    end
    for _, state in pairs(MacroWindow.states) do
        if state.owner == owner and state.active then
            ReleaseState(state)
        end
    end
    return true
end

return MacroWindow
