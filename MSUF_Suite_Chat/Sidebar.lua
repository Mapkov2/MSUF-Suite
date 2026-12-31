local _, P = ...
local S = P.Suite
local C = P.Chat
-- Suite glyphs over the primary chat controls. The dropdown keeps its native press.
local M = C.M
local GLYPHS = "Interface\\AddOns\\MSUF_Suite_Chat\\Media\\MSUFChatGlyphs.png"
local MENU_INDEX = 4
local SIDEBAR_BUTTONS = {
    { native = "QuickJoinToastButton", title = S.Text("Friends"), glyph = 0, panel = true },
    { native = "ChatFrameChannelButton", title = S.Text("Channels and voice"), glyph = 1, panel = true },
    { native = "TextToSpeechButton", title = S.Text("Text to speech"), glyph = 2, panel = true },
    { native = "ChatFrameMenuButton", title = S.Text("Chat menu"), glyph = 3, menu = true },
    { title = S.Text("Newest messages"), glyph = 4, scroll = true },
    { title = S.Text("Dungeon portals"), option = "sidebarTravel", icon = "Interface\\Icons\\Spell_Arcane_TeleportStormWind" },
    { title = S.Text("Durability"), option = "sidebarGear", icon = "Interface\\Icons\\Trade_BlackSmithing" },
}
local NATIVE_BUTTONS = {
    "QuickJoinToastButton", "ChatFrameChannelButton", "TextToSpeechButton",
    "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton",
}
local Fill, Tint, ShowTooltip, HideTooltip = C.Fill, C.Tint, C.ShowTooltip, C.HideTooltip
local OwnBorderedParts = C.OwnBorderedParts
local HeaderTop, DockSelection = C.HeaderTop, C.DockSelection
local RGB = S.RGB

-- The window the sidebar stands at. SELECTED_DOCK_FRAME follows only clicks on tabs, not a closed tab or the
-- dock's overflow list.
local function ShownWindow() return DockSelection() or _G.ChatFrame1 end

local function SidebarClassColor(c)
    if not c.sidebarClassColor then return end
    local _, token = UnitClass("player")
    return C.ClassHex(token)
end

function C.RefreshSidebarButton(self, entry)
    local c = self.config
    local hovered = entry.button.hovered
    -- The header's icons share the art, not the sidebar's class color.
    local classColor = not entry.header and self.sidebarClassColor
    local color = classColor or (hovered and c.accentColor or c.tabActiveColor)
    local r, g, b = RGB(color)
    if entry.definition.option then r, g, b = 1, 1, 1 end
    entry.glyph:SetVertexColor(r, g, b, (hovered or entry.header) and 1 or 0.94)
    Tint(entry.highlight, classColor or c.accentColor, hovered and 20 or 0)
end

local RefreshSidebarButton = C.RefreshSidebarButton
C.SidebarClassColor = SidebarClassColor

function C.SidebarFriendsText()
    local _, bn = BNGetNumFriends()
    local wow = C_FriendList.GetNumOnlineFriends()
    if not S.Number(bn) or not S.Number(wow) then return end
    local total = bn + wow
    return total > 99 and "99+" or tostring(total)
end

-- Friend events also fire in combat; the count label is plain suite text.
local function UpdateFriendsCount(self)
    local label, count = self.sidebarFriendCount, self.headerFriendCount
    if not label and not count then return end
    local value = C.SidebarFriendsText()
    if not value then return end
    if label and label.lastValue ~= value then
        label:SetText(value)
        label.lastValue = value
    end
    if count and count.lastValue ~= value then
        count:SetText(value)
        count.lastValue = value
    end
end
C.UpdateFriendsCount = UpdateFriendsCount

local hoveredMenu

local function UpdateMenuInput()
    local button = hoveredMenu
    if not button then return end
    local native = button.menuTarget
    local blocked = button.dragging or IsShiftKeyDown() or S.GamepadUI() or not native or P.NS.Safety.IsForbidden(native)
    if not blocked then
        local visible, mouse = native:IsVisible(), native:IsMouseClickEnabled()
        blocked = not S.Public(visible) or not visible or not S.Public(mouse) or not mouse
    end
    button.menuGuard:SetShown(blocked)
end

local function StopMenuInput(button)
    if not hoveredMenu or hoveredMenu ~= button then return end
    hoveredMenu = nil
    button.menuGuard:Show()
    M.context:RemoveEvent("MODIFIER_STATE_CHANGED")
    M.context:RemoveEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    M.context:RemoveEvent("GAME_PAD_ACTIVE_CHANGED")
end

-- The dropdown builds its responders during the press, so Blizzard must receive it directly.
local function PlaceMenuTarget(context, native, button)
    if not P.NS.Safety.CanAnchor(native) then return end
    local protected = native:IsProtected()
    if not S.Public(protected) or protected then return end
    local scale, nativeScale = button:GetEffectiveScale(), native:GetEffectiveScale()
    if not S.Finite(scale) or not S.Finite(nativeScale) or scale <= 0 or nativeScale <= 0 then return end
    context:Anchor(native, "CENTER", button, "CENTER", 0, 0)
    local _, relative = native:GetPoint(1)
    if not S.Public(relative) or relative ~= button then return end
    local size = button:GetWidth() * scale / nativeScale
    local sidebar = button:GetParent()
    local level = sidebar:GetFrameLevel()
    context:Tuple(native, "GetSize", "SetSize", size, size)
    -- Keep the native hit target on the original chat-relative level.
    context:Property(native, "GetFrameLevel", "SetFrameLevel", (sidebar.chatLevel or level) + 2)
    context:Alpha(native, 0)
    context:RestoreProperty(native, "EnableMouse")
    button:SetFrameLevel(level + 3)
    return native
end

-- Load-on-demand parts (Blizzard_QuickJoin) may not have built theirs yet.
local function Native(definition)
    return definition.native and _G[definition.native]
end

local function SyncNativeControls(self, hidden, button)
    local context, native = self.context, Native(SIDEBAR_BUTTONS[MENU_INDEX])
    for i = 1, #NATIVE_BUTTONS do context:HideControl(_G[NATIVE_BUTTONS[i]], hidden) end
    OwnBorderedParts(context, _G.ChatFrame1.buttonFrame, hidden)
    if button then
        button.menuTarget = native and PlaceMenuTarget(context, native, button)
        if hoveredMenu then UpdateMenuInput() end
        if button.menuTarget then return end
    else
        StopMenuInput(hoveredMenu)
    end
    if native then
        context:RestorePoints(native)
        context:RestoreTuple(native, "SetSize")
        context:RestoreProperty(native, "SetFrameLevel")
        context:HideControl(native, hidden)
    end
end

-- Hands the native buttons and the button frame's chrome back, and lets go
-- of the panel delegate (below).
local function ReleaseNativeControls(self)
    SyncNativeControls(self, false)
    C.ReleasePanelDelegate()
end
C.ReleaseNativeControls = ReleaseNativeControls

function C.SidebarButtonAvailable(index, c)
    local definition = SIDEBAR_BUTTONS[index]
    if definition.option then
        return (c or M.config)[definition.option] == true and (index ~= 6 or not P.NS.Client.isForever)
    end
    return definition.scroll or Native(definition) ~= nil
end

local AttachDelegate, WatchCombat

local function SidebarClick(button, mouseButton)
    local definition = button.entry.definition
    if definition.option then
        if P.NS.InCombat() then
            S.Print(P.NS.RestrictedNotice())
            return
        end
        if definition.option == "sidebarGear" then
            if S.GamepadUI() then return AttachDelegate(button) end
            return S.TogglePanel("character")
        end
        if S.TogglePortalFlyout and S.TogglePortalFlyout(button) then return end
        return S.Open("dungeonPortals")
    end
    if definition.scroll then
        ShownWindow():ScrollToBottom()
        return
    end
    if definition.menu then return end
    -- In combat a panel icon has no secure delegate (below), and Blizzard's
    -- panel manager refuses the Suite's ShowUIPanel.
    if definition.panel and P.NS.InCombat() then
        S.Print(P.NS.RestrictedNotice())
        return
    end
    -- A panel icon opens its panel only through the secure delegate (below):
    -- Blizzard's button clicked from here would run ToggleFriendsFrame and the
    -- others in the Suite's call (S18-K4). A click that reaches the icon
    -- found it detached (the pointer rested there since before combat
    -- ended), so the delegate attaches for the next click.
    if definition.panel then
        AttachDelegate(button)
        return
    end
    local native = Native(definition)
    if native then native:Click(mouseButton or "LeftButton") end
end

local function MenuHandlesGlobalMouse(_, mouseButton, event)
    return event == "GLOBAL_MOUSE_DOWN" and mouseButton == "LeftButton"
end

-- Shift-drag moves one icon; its offset from the sidebar center is saved.
-- A drag still held when combat starts ends at PLAYER_REGEN_DISABLED, before
-- the lockdown, where S.CommitEditPosition still saves it (KS-3).
local draggingIcon
local function SidebarDragStart(button)
    if not M.active or not IsShiftKeyDown() or P.NS.IsCombatLocked() then return end
    button.dragging = true
    button:StartMoving()
    draggingIcon = button
    WatchCombat()
end

local function SidebarDragStop(button)
    if not button.dragging then return end
    button:StopMovingOrSizing()
    button.dragging = nil
    if hoveredMenu == button then UpdateMenuInput() end
    if draggingIcon == button then draggingIcon = nil end
    local x, y = button:GetCenter()
    local sidebarX, sidebarY = button:GetParent():GetCenter()
    if S.Finite(x) and S.Finite(y) and S.Finite(sidebarX) and S.Finite(sidebarY) then
        local prefix = "sidebarButton" .. button.sidebarIndex
        S.CommitEditPosition("chat", {
            [prefix .. "X"] = x - sidebarX, [prefix .. "Y"] = y - sidebarY, [prefix .. "Moved"] = true,
        })
    end
end

------------------------------------------------------------------ panel delegate
-- Friends, Channels and Text to speech open Blizzard panels through
-- ShowUIPanel (ToggleFriendsFrame, ToggleChannelFrame,
-- ToggleTextToSpeechFrame). From the icon's own click that runs tainted: the
-- panel manager refuses it in combat and is left tainted out of combat. So,
-- as the minimap's information texts do (MSUF_Suite_Minimap/InfoInput.lua),
-- the icon under the pointer borrows one secure delegate in UIParent out of
-- combat: its "click" action (SecureTemplates.lua, live and forever) clicks
-- Blizzard's button from secure code. The sidebar follows the selected tab
-- in combat, so no protected frame may depend on it then:
-- PLAYER_REGEN_DISABLED, before the lockdown, lets the delegate go and a
-- "[combat] hide" state driver backs that up. The delegate passes Shift-drags
-- on to its icon and keeps the icon's hover look and tooltip. The header's
-- "New tab" (Toolbar.lua) borrows it to run a macro instead.
local delegate

local function Unhover(button)
    button.hovered = nil
    if not button.sidebarIndex then C.ToolbarHover(button, false) end
    RefreshSidebarButton(M, button.entry)
    HideTooltip(button)
end

-- Out of lockdown the delegate also drops its points; in lockdown it is
-- hidden already and only its owner is forgotten.
local resumeIcon
local function ReleaseDelegate()
    if resumeIcon then
        P.NS.CombatGate.Cancel("chat:sidebar-delegate")
        resumeIcon = nil
    end
    local owner = delegate and delegate.owner
    if not owner then return end
    delegate.owner = nil
    if owner.dragging then SidebarDragStop(owner) end
    WatchCombat()
    if P.NS.IsCombatLocked() then return end
    delegate:Hide()
    delegate:ClearAllPoints()
end
C.ReleasePanelDelegate = ReleaseDelegate

-- PLAYER_REGEN_DISABLED, before the lockdown: the held drag ends and is
-- saved, the delegate is let go, and after combat the icon still under the
-- pointer gets it back.
local function FinishCombatResume()
    local button = resumeIcon
    resumeIcon = nil
    if not (M.active and M.context and button and button.hovered) or P.NS.InCombat() then return end
    if not button:IsVisible() then return end
    local over = button:IsMouseOver()
    if S.Public(over) and over == true then AttachDelegate(button) end
end
local function CombatEnd()
    M.context:RemoveEvent("PLAYER_REGEN_ENABLED")
    if not resumeIcon then return end
    if P.NS.InCombat() and not P.NS.IsCombatLocked() then
        P.NS.CombatGate.RunOrDefer("chat:sidebar-delegate", FinishCombatResume)
        return
    end
    FinishCombatResume()
end

local function CombatStart()
    if draggingIcon then SidebarDragStop(draggingIcon) end
    local owner = delegate and delegate.owner
    ReleaseDelegate()
    WatchCombat()
    if owner and owner.hovered and M.context then
        resumeIcon = owner
        C.ListenInCombat(M.context, "PLAYER_REGEN_ENABLED", CombatEnd)
    end
end

-- The combat start is watched while a drag or the delegate needs it.
function WatchCombat()
    if not M.context then return end
    if draggingIcon or delegate and delegate.owner then
        C.ListenInCombat(M.context, "PLAYER_REGEN_DISABLED", CombatStart)
    else
        M.context:RemoveEvent("PLAYER_REGEN_DISABLED")
    end
end

local function Covered(button)
    return delegate ~= nil and delegate.owner == button and delegate:IsShown() and delegate:IsMouseOver() == true
end
C.DelegateCovers = Covered

local function DelegateLeave(self)
    local owner = self.owner
    if not owner or owner.dragging then return end
    ReleaseDelegate()
    if owner.macro then C.LeaveNewTab(owner) else Unhover(owner) end
end

local function DelegateDragStart(self)
    if self.owner and self.owner.sidebarIndex then SidebarDragStart(self.owner) end
end

local function DelegateDragStop(self)
    if self.owner then SidebarDragStop(self.owner) end
end

local function PanelDelegate()
    if delegate then return delegate end
    delegate = S.CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    -- Every mouse button, on the release, as the icon took them.
    delegate:SetAttribute("type", "click")
    delegate:SetAttribute("useOnKeyDown", false)
    delegate:RegisterForClicks("AnyUp")
    delegate:RegisterForDrag("LeftButton")
    delegate:SetScript("OnDragStart", DelegateDragStart)
    delegate:SetScript("OnDragStop", DelegateDragStop)
    delegate:SetScript("OnLeave", DelegateLeave)
    delegate:Hide()
    RegisterStateDriver(delegate, "visibility", "[combat] hide")
    M.panelDelegate = delegate
    return delegate
end

-- button.macro: the delegate runs it instead of clicking a button of Blizzard's.
function AttachDelegate(button)
    local macro, native = button.macro, nil
    if not macro then
        local definition = button.entry.definition
        local gear = definition.option == "sidebarGear" and S.GamepadUI()
        if not (definition.panel or gear) or P.NS.InCombat() then return end
        native = gear and S.PanelButton("character") or Native(definition)
        if not native then return end
    elseif P.NS.InCombat() then
        return
    end
    local frame = PanelDelegate()
    frame.owner = button
    if frame.macro ~= macro then
        frame.macro = macro
        frame:SetAttribute("type", macro and "macro" or "click")
        frame:SetAttribute("macrotext", macro)
    end
    frame:SetAttribute("clickbutton", native)
    frame:SetFrameStrata(button:GetFrameStrata())
    frame:SetFrameLevel(button:GetFrameLevel() + 5)
    frame:ClearAllPoints()
    frame:SetAllPoints(button)
    frame:Show()
    WatchCombat()
end
C.AttachPanelDelegate = AttachDelegate

-- Sidebar buttons share these scripts; button.entry holds their definition.
-- A header icon (no sidebarIndex) keeps the header awake as its other tools do.
local function SidebarEnter(button)
    button.hovered = true
    if not button.sidebarIndex then C.ToolbarHover(button, true) end
    RefreshSidebarButton(M, button.entry)
    local title = button.entry.definition.title
    if button.entry.definition.option == "sidebarGear" then
        local low = S.ReadInfoSource("durability")
        if S.Finite(low) then title = title .. "  " .. math.floor(low * 100) .. "%" end
    end
    ShowTooltip(button, title)
    if button.menuGuard then
        hoveredMenu = button
        C.ListenInCombat(M.context, "MODIFIER_STATE_CHANGED", UpdateMenuInput)
        if P.NS.Client.isForever then
            C.ListenInCombat(M.context, "INPUT_DEVICE_INTERFACE_TRANSITION", UpdateMenuInput)
            C.ListenInCombat(M.context, "GAME_PAD_ACTIVE_CHANGED", UpdateMenuInput)
        end
        UpdateMenuInput()
    else
        AttachDelegate(button)
    end
end

-- The pointer moving onto the icon's own delegate is no leave.
local function SidebarLeave(button)
    if Covered(button) then return end
    if button.menuGuard then StopMenuInput(button) end
    if delegate and delegate.owner == button then ReleaseDelegate() end
    Unhover(button)
end

function C.CreateSidebarArt(button, index)
    local definition = SIDEBAR_BUTTONS[index]
    button:SetSize(24, 24)
    local highlight = Fill(button, "BACKGROUND")
    highlight:SetAllPoints(button)
    local glyph = S.CreateTexture(button, nil, "ARTWORK")
    glyph:SetTexture(definition.icon or GLYPHS)
    if definition.icon then
        S.PrepareIconTexture(glyph, true)
    else
        glyph:SetTexCoord(definition.glyph / 8, (definition.glyph + 1) / 8, 0, 1)
    end
    glyph:SetPoint("CENTER", button, "CENTER", 0, definition.glyph == 0 and 2 or 0)
    glyph:SetSize(definition.glyph == 0 and 24 or 25, definition.glyph == 0 and 24 or 25)
    if definition.icon then glyph:SetSize(18, 18) end
    local entry = { button = button, glyph = glyph, highlight = highlight, definition = definition }
    button.entry, button.hovered = entry, false
    if index == 1 then
        entry.count = S.CreateFontString(button, nil, "OVERLAY", "GameFontHighlightSmall")
        entry.count:SetPoint("BOTTOM", button, "BOTTOM", 0, -2)
        entry.count:SetText("0")
    end
    return entry
end

-- Header buttons share the same secure panel delegates as the sidebar.
-- Their positions belong to the header, so they have no drag handlers.
function C.PaintHeaderIcons(owner, c, live)
    if not owner.social then
        owner.social = {}
        for i = 1, 3 do
            local button = S.CreateFrame("Button", nil, owner)
            local entry = C.CreateSidebarArt(button, i)
            entry.header = true
            button:SetPoint("LEFT", owner, "LEFT", (i - 1) * 26, 0)
            entry.glyph:SetSize(16, 16)
            if live then
                button:RegisterForClicks("AnyUp")
                button:SetScript("OnEnter", SidebarEnter)
                button:SetScript("OnLeave", SidebarLeave)
                button:SetScript("OnHide", HideTooltip)
                button:SetScript("OnClick", SidebarClick)
            else
                button:EnableMouse(false)
            end
            owner.social[i] = entry
        end
    end
    local r, g, b = RGB(c.tabActiveColor)
    for i, entry in ipairs(owner.social) do
        entry.button:Show()
        local available = not live or C.SidebarButtonAvailable(i)
        entry.button:SetAlpha(available and 1 or .45)
        if live then entry.button:SetEnabled(available) end
        entry.glyph:SetVertexColor(r, g, b, 1)
        Tint(entry.highlight, c.accentColor, 0)
    end
    local count = owner.social[1].count
    count:ClearAllPoints()
    count:SetPoint("BOTTOMRIGHT", owner.social[1].button, "BOTTOMRIGHT", 1, 1)
    local font = S.GlobalFontPath()
    if owner.countFont ~= font then
        count:SetFont(font, 9, "OUTLINE")
        owner.countFont = font
    end
    count:SetTextColor(r, g, b)
    if live then
        M.headerFriendCount = count
        UpdateFriendsCount(M)
    else
        count:SetText("3")
    end
end

local function PaintDurability(self)
    local label = self.durabilityLabel
    if not label then return end
    local low = S.ReadInfoSource("durability")
    if not S.Finite(low) then
        label:SetText("")
        return
    end
    label:SetText(math.floor(low * 100) .. "%")
    if low <= .2 then label:SetTextColor(1, .34, .25)
    else
        label:SetTextColor(1, 1, 1)
    end
end

local function GearShown(button)
    M.durabilityLabel = button.durability
    if not M.durabilityLabel then
        local label = S.CreateFontString(button, nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("BOTTOM", button, "BOTTOM", 0, -3)
        button.durability, M.durabilityLabel = label, label
    end
    C.ListenInCombat(M.context, "UPDATE_INVENTORY_DURABILITY", PaintDurability)
    C.ListenInCombat(M.context, "PLAYER_EQUIPMENT_CHANGED", PaintDurability)
    PaintDurability(M)
end

local function GearHidden(button)
    HideTooltip(button)
    if delegate and delegate.owner == button then ReleaseDelegate() end
    M.durabilityLabel = nil
    M.context:RemoveEvent("UPDATE_INVENTORY_DURABILITY")
    M.context:RemoveEvent("PLAYER_EQUIPMENT_CHANGED")
end

local function CreateSidebarButton(sidebar, definition, index)
    local button = S.CreateFrame("Button", nil, sidebar)
    local entry = C.CreateSidebarArt(button, index)
    button:SetScript("OnHide", HideTooltip)
    if definition.option == "sidebarGear" then
        button:Hide()
        button:SetScript("OnShow", GearShown)
        button:SetScript("OnHide", GearHidden)
    end
    button:RegisterForClicks("AnyUp")
    button:SetScript("OnEnter", SidebarEnter)
    button:SetScript("OnLeave", SidebarLeave)
    button:SetScript("OnClick", SidebarClick)
    if definition.menu then
        -- Keep hover and non-left clicks on the glyph. The guard catches Shift-drags and disabled presses.
        button:SetPassThroughButtons("LeftButton")
        button.HandlesGlobalMouseEvent = MenuHandlesGlobalMouse
        button:SetScript("OnHide", function(self)
            HideTooltip(self)
            StopMenuInput(self)
        end)
        local guard = S.CreateFrame("Button", nil, button)
        guard.owner, button.menuGuard = button, guard
        guard:SetAllPoints(button)
        guard:RegisterForDrag("LeftButton")
        guard:SetScript("OnDragStart", DelegateDragStart)
        guard:SetScript("OnDragStop", DelegateDragStop)
        guard:SetMouseClickEnabled(true)
        guard:SetMouseMotionEnabled(false)
    end
    button:SetMovable(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", SidebarDragStart)
    button:SetScript("OnDragStop", SidebarDragStop)
    return entry
end

local function CreateSidebar(self, visual)
    local sidebar = S.CreateFrame("Frame", nil, UIParent)
    sidebar:EnableMouse(false)
    -- Taller than a low window: at the top of the screen it moves down instead of leaving it.
    sidebar:SetClampedToScreen(true)
    visual.sidebarFrame = sidebar
    visual.buttons = {}
    for i, definition in ipairs(SIDEBAR_BUTTONS) do
        local entry = CreateSidebarButton(sidebar, definition, i)
        visual.buttons[i] = entry
        entry.button.sidebarIndex = i
        if i == 1 then
            visual.friendCount = entry.count
        end
    end
    return sidebar
end

local function Slot(index, c)
    if index <= 5 then return index - 1 end
    return index == 7 and C.SidebarButtonAvailable(6, c) and 5 or 4
end

-- The height the icons at their own places need, "Newest messages" below the others.
local function IconsHeight(c)
    local rows, scroll, gap = 0, 0, c.sidebarGap or 2
    for index, definition in ipairs(SIDEBAR_BUTTONS) do
        if not c["sidebarButton" .. index .. "Moved"] and C.SidebarButtonAvailable(index, c) then
            if not definition.scroll then
                rows = math.max(rows, Slot(index, c) + 1)
            elseif c.scrollButtonPlace ~= 2 then
                scroll = 1
            end
        end
    end
    return 9 - gap + (rows + scroll) * (24 + gap)
end

-- How far the sidebar reaches above the window. Beside a low one it grows upwards: below, the screen may end.
function C.SidebarTop(c, frame)
    local top, height = math.max(24, HeaderTop(c, frame)), frame:GetHeight()
    if S.Finite(height) then top = math.max(top, IconsHeight(c) - height - c.padding) end
    return top
end

-- Follows the selected docked window (RefreshSelection calls this on tab changes).
function C.PlaceSidebar(self, sidebar, frame)
    local c = self.config
    local top = C.SidebarTop(c, frame)
    sidebar:ClearAllPoints()
    if c.sidebarSide == 2 then
        sidebar:SetPoint("TOPLEFT", frame, "TOPRIGHT", c.padding, top)
        sidebar:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", c.padding, -c.padding)
    else
        sidebar:SetPoint("TOPRIGHT", frame, "TOPLEFT", -c.padding, top)
        sidebar:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", -c.padding, -c.padding)
    end
    sidebar:SetWidth(c.sidebarWidth)
    if hoveredMenu and self == M then UpdateMenuInput() end
end
local PlaceSidebar = C.PlaceSidebar

-- After the window's height changed.
function C.FitSidebar()
    local primary = M.visuals[_G.ChatFrame1]
    local sidebar = primary and primary.sidebarFrame
    if not sidebar or not sidebar:IsShown() then return end
    PlaceSidebar(M, sidebar, ShownWindow())
    C.UpdateWindowMoverBounds(M)
end

-- Shared by the live sidebar and the owned menu sample.
function C.PlaceSidebarButton(button, c, index, sidebar, frame, scroll)
    local prefix = "sidebarButton" .. index
    button:ClearAllPoints()
    if c[prefix .. "Moved"] then
        button:SetPoint("CENTER", sidebar, "CENTER", c[prefix .. "X"] or 0, c[prefix .. "Y"] or 0)
    elseif scroll and c.scrollButtonPlace == 2 then
        button:SetPoint("BOTTOMRIGHT", frame or ShownWindow(), "BOTTOMRIGHT", -4, 4)
    elseif scroll then
        button:SetPoint("BOTTOM", sidebar, "BOTTOM", 0, 4)
    else
        button:SetPoint("TOP", sidebar, "TOP", 0, -5 - Slot(index, c) * (24 + (c.sidebarGap or 2)))
    end
end

local function LayoutButtons(self, sidebar, visual)
    local c = self.config
    for i, entry in ipairs(visual.buttons) do
        local button = entry.button
        C.PlaceSidebarButton(button, c, i, sidebar, nil, entry.definition.scroll)
        C.ShapeFill(entry.highlight, C.ControlShape(24, c))
        local available = C.SidebarButtonAvailable(i)
        button:SetShown(available)
        if i == 1 then self.sidebarFriendCount = available and entry.count end
        RefreshSidebarButton(self, entry)
    end
end

function C.ApplySidebar(self, visual, frame)
    local c = self.config
    if not (c.sidebarPanel and c.panelAlpha > 0) then
        if visual.sidebar then visual.sidebar:Hide() end
        if visual.sidebarFrame then visual.sidebarFrame:Hide() end
        C.ReleasePanelDelegate()
        SyncNativeControls(self, c.hideNativeButtons == true or c.headerToolbar == true)
        return
    end
    self.sidebarClassColor = SidebarClassColor(c)
    local sidebar = visual.sidebarFrame or CreateSidebar(self, visual)
    if visual.friendCount then
        local r, g, b = RGB(self.sidebarClassColor or c.tabActiveColor)
        visual.friendCount:SetTextColor(r, g, b, 1)
    end
    if not visual.sidebar then
        -- The primary Blizzard chat frame is hidden while another docked tab
        -- is selected. Keep the background with the UIParent sidebar buttons.
        visual.sidebar = Fill(sidebar, "BACKGROUND")
        visual.sidebar:SetAllPoints(sidebar)
    end
    -- A narrow strip: corners of at most 8 px whatever the strength.
    C.ShapeFill(visual.sidebar, C.PanelShape(8, c))
    Tint(visual.sidebar, c.sidebarColor or c.panelColor, c.sidebarAlpha or math.min(100, c.panelAlpha + 8))
    visual.sidebar:Show()
    PlaceSidebar(self, sidebar, DockSelection() or frame)
    -- The clamp acts at the top only: elsewhere it watches the window's own edge, or it would push the strip over the text.
    local pad, reach = c.padding, c.sidebarWidth + c.padding
    if c.sidebarSide == 2 then
        sidebar:SetClampRectInsets(-pad, -reach, 0, pad)
    else
        sidebar:SetClampRectInsets(reach, pad, 0, pad)
    end
    sidebar:SetFrameStrata("MEDIUM")
    sidebar.chatLevel = frame:GetFrameLevel() + 3
    sidebar:SetFrameLevel(S.OwnedElementLevel(c.sidebarLayer, 0) or sidebar.chatLevel)
    LayoutButtons(self, sidebar, visual)
    sidebar:Show()
    SyncNativeControls(self, true, visual.buttons[MENU_INDEX].button)
    -- The separate header is painted next and seeds both counts with one sample.
    if not (c.headerToolbar and c.separateHeader) then UpdateFriendsCount(self) end
end
