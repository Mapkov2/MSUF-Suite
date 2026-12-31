local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
-- Lifecycle, the chat window walk and Suite.ChatState's reports. Chat window
-- reports restyle every window; a tab selection only recolors the old and new
-- tab labels and moves the sidebar. Nothing here runs inside Blizzard's chat
-- code: no FCF_* post-hook, no script hook on a chat frame or edit box.
local M = C.M
local MAX_FRAMES = 64
local HOST_CHAT = "external:msuf.blizzard:chat"
local FRIEND_EVENTS = {
    "FRIENDLIST_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE",
    "BN_FRIEND_ACCOUNT_OFFLINE", "BN_CONNECTED", "BN_DISCONNECTED",
}
-- The addons that own the chat windows themselves: the module's conflicts in
-- Core/Catalog/Chat.lua. One that loads late takes the module out of service.
-- GW2_UI, LUI and SpartanUI always load at login and are not listed again here.
local CHAT_ADDONS = {
    DaylightUI_Chat = true, EllesmereUIChat = true, ElvUI = true, Glass = true, Glassy = true,
    ["Prat-3.0"] = true, Chattynator = true, Chatter = true,
}
local ApplyWindow, ReleaseWindow, ColorTab, TabSelected = C.ApplyWindow, C.ReleaseWindow, C.ColorTab, C.TabSelected
local PlaceSidebar, ReleaseNativeControls, UpdateFriendsCount = C.PlaceSidebar, C.ReleaseNativeControls, C.UpdateFriendsCount
local HideCopyDialog, DockSelection = C.HideCopyDialog, C.DockSelection
local Dispatch = S.Dispatch

-- Built-in chat frames plus Blizzard's list of temporary windows, each once.
-- A window that fails to style (another addon may have replaced its parts)
-- is reported and the remaining windows are still styled.
local visited = {}
local function Visit(frame, count, callback, arg)
    if not frame or visited[frame] or count >= MAX_FRAMES then return count end
    visited[frame] = true
    Dispatch(callback, arg, frame)
    return count + 1
end

-- NUM_CHAT_WINDOWS is only a deprecation alias of this constant.
local function ForEachChatFrame(callback, arg)
    for frame in pairs(visited) do visited[frame] = nil end
    local count = 0
    local builtIn = math.min(Constants.ChatFrameConstants.MaxChatWindows, MAX_FRAMES)
    for i = 1, builtIn do count = Visit(_G["ChatFrame" .. i], count, callback, arg) end
    for _, name in pairs(_G.CHAT_FRAMES) do
        if count >= MAX_FRAMES then break end
        count = Visit(_G[name], count, callback, arg)
    end
end

local function SetMouseThrough(self, region, through)
    if not S.Public(region) or not region or NS.Safety.IsForbidden(region) then return end
    if through then
        self.context:Property(region, "IsMouseClickEnabled", "SetMouseClickEnabled", false)
        self.context:Property(region, "IsMouseMotionEnabled", "SetMouseMotionEnabled", false)
    else
        self.context:RestoreProperty(region, "SetMouseClickEnabled")
        self.context:RestoreProperty(region, "SetMouseMotionEnabled")
    end
end

local function InputOverlapsMessages(frame, input)
    local x, y, width, height = frame:GetRect()
    local inputX, inputY, inputWidth, inputHeight = input:GetRect()
    local scale, inputScale = frame:GetEffectiveScale(), input:GetEffectiveScale()
    local finite = S.Finite
    if not (finite(x) and finite(y) and finite(width) and finite(height) and finite(scale) and scale > 0
        and finite(inputX) and finite(inputY) and finite(inputWidth) and finite(inputHeight)
        and finite(inputScale) and inputScale > 0) then return false end
    return inputX * inputScale < (x + width) * scale and (inputX + inputWidth) * inputScale > x * scale
        and inputY * inputScale < (y + height) * scale and (inputY + inputHeight) * inputScale > y * scale
end

local function UpdateInputClicks(self, frame)
    if NS.Safety.IsForbidden(frame) then return end
    local protect = self.config.inputKeepLinksClear
    -- The native IM button covers the whole transcript when its editor is inactive.
    SetMouseThrough(self, frame.clickAnywhereButton, protect)
    local input = frame.editBox
    if not S.Public(input) or not input or NS.Safety.IsForbidden(input) then return end
    local through = protect and not C.InputHasFocus(frame) and InputOverlapsMessages(frame, input)
    SetMouseThrough(self, input, through)
end

local function ReconcileWindow(self, frame)
    C.ApplyMessages(self, frame)
    UpdateInputClicks(self, frame)
end

-- Window events can fire inside Blizzard's pop-out/whisper setup, before the
-- native copy loop finishes. Reconcile hooks and mouse input after that stack unwinds.
local function ReconcileWindows(self, pending)
    local full = pending.full
    pending.full = nil
    if NS.InCombat() then
        S.Queue("chat")
        return
    end
    ForEachChatFrame(full and ReconcileWindow or UpdateInputClicks, self)
end

local function ApplyNativeWindow(self, frame) ApplyWindow(self, frame, true) end

local function SyncFriendEvents(self, wasListening)
    local wanted = self.sidebarFriendCount or self.headerFriendCount
    if (not wanted) == (not wasListening) then return end
    for _, event in ipairs(FRIEND_EVENTS) do
        if wanted then
            C.ListenInCombat(self.context, event, UpdateFriendsCount)
        else
            self.context:RemoveEvent(event)
        end
    end
end

local function ApplyAll(self, nativeRefresh)
    if C.LayoutLocked() then
        S.Queue("chat")
        return
    end
    if nativeRefresh and NS.ChatState.IsMoving() then
        self.nativeDragRefreshPending = true
        return
    end
    -- Native window discovery must not interrupt a player's drag. Settings
    -- refreshes cancel before applying the final geometry, never afterward.
    if self.toolbarGesture then
        if nativeRefresh then
            self.toolbarRefreshPending = true
            return
        end
        C.StopToolbarGesture(false, true)
    end
    self.toolbarRefreshPending, self.toolbarRefreshContext, self.nativeDragRefreshPending = nil, nil, nil
    -- An adopted tab menu size applied every window through its setting.
    if C.SyncStoredFontSizes(self, true) then return end
    if nativeRefresh then C.NoteNativeWindowPosition() end
    C.ApplyClockSettings()
    local wasListening = self.sidebarFriendCount or self.headerFriendCount
    self.sidebarFriendCount, self.headerFriendCount = nil, nil
    ForEachChatFrame(nativeRefresh and S.editMode and ApplyNativeWindow or ApplyWindow, self)
    if self.config.headerToolbar or self.toolbar then C.ApplyToolbar() end
    SyncFriendEvents(self, wasListening)
    C.DockGeometry()
    C.UpdateWindowMoverBounds(self)
    if C.UpdateFloatingMoverBounds(self) and not nativeRefresh then S.RefreshOwnedMovers("chat") end
    self.selectedChat = _G.SELECTED_CHAT_FRAME
    self.selectedDock = DockSelection()
    C.RefreshClocks()
    self.windowUpdates:Add("full")
    NS.ChatState.RequestGeometry()
    C.StoreFullWindows()
end

local function NativeWindowsUpdated(self)
    -- Blizzard (re)loaded its window store: its sizes are no menu choice.
    C.ClearPrivateReplays(true)
    C.SyncStoredFontSizes(self, false)
    ApplyAll(self, true)
    if S.editMode and not NS.InCombat() then S.RefreshOwnedMovers("chat") end
end

local function RecolorTab(self, frame, chat, dock)
    local visual = frame and self.visuals[frame]
    if visual and visual.tabLabel then ColorTab(self, visual, TabSelected(frame, chat, dock)) end
end

local function RefreshSelection(self)
    -- Dock selection changes do not change panel geometry or colors. Touch
    -- only the old and new tab labels instead of restyling every chat window.
    local chat, dock = _G.SELECTED_CHAT_FRAME, DockSelection()
    if chat == self.selectedChat and dock == self.selectedDock then return end
    local oldChat, oldDock = self.selectedChat, self.selectedDock
    self.selectedChat, self.selectedDock = chat, dock
    if dock then
        C.ChatActivity(dock)
        if self.visuals[dock] then C.UpdateMinimalChrome(self.visuals[dock]) end
    end
    RecolorTab(self, oldChat, chat, dock)
    if oldDock ~= oldChat then RecolorTab(self, oldDock, chat, dock) end
    if chat ~= oldChat and chat ~= oldDock then RecolorTab(self, chat, chat, dock) end
    if dock ~= chat and dock ~= oldChat and dock ~= oldDock then RecolorTab(self, dock, chat, dock) end
    if self.config.headerToolbar then C.UpdateToolbarHover() end
    local primary = self.visuals[_G.ChatFrame1]
    if self.config.sidebarPanel and self.config.panelAlpha > 0
        and primary and primary.sidebarFrame and dock then
        PlaceSidebar(self, primary.sidebarFrame, dock)
    end
    if dock == oldDock then return end
    -- Tab strip, sidebar and header tools fade with the dock's selected window (Fade.lua);
    -- the selection counts as activity for both windows.
    if self.visuals[oldDock] then C.ApplyInactivity(self, self.visuals[oldDock]) end
    if self.visuals[dock] then C.ApplyInactivity(self, self.visuals[dock]) end
end

-- Other chat addons change the module's availability; Blizzard's quick join,
-- chat and combat log addons add parts the windows restyle around.
local function AddonLoaded(_, _, name)
    if CHAT_ADDONS[name] then S.Apply("chat") end
    if name == "Blizzard_QuickJoin" or name == "Blizzard_ChatFrame" or name == "Blizzard_CombatLog" then
        ApplyAll(M, true)
    end
end

-- A temporary whisper window opens inside the whisper event's handling; the
-- report that follows arrives on the next frame (Suite.ChatState), so its
-- message hook catches up on the lines Blizzard already gave it. Docking or
-- undocking any window made Blizzard build its whisper and group lines again.
local function ApplyReportedMessages(self, frame)
    if S.Public(frame.isTemporary) and frame.isTemporary then
        C.ApplyMessages(self, frame, true)
    else
        C.RestoreMessages(frame)
    end
end

-- Every styled tab after a Blizzard layout pass, which recolored them
-- (FCFTab_UpdateColors). Their alpha needs nothing: the held tab regions
-- ignore the tab frame's alpha that FCFTab_UpdateAlpha and the fades write.
local function RestyleTabs(self)
    local chat, dock = SELECTED_CHAT_FRAME, DockSelection()
    for frame, visual in pairs(self.visuals) do
        if visual.tabLabel then ColorTab(self, visual, TabSelected(frame, chat, dock)) end
        C.ResizeInput(frame)
    end
end

local function WindowsReported(self)
    C.ScanFloatingClosures()
    if not self.active then return end
    ApplyAll(self, true)
    -- Also in combat: the message hook changes no layout, and the restyle that would add it waits.
    ForEachChatFrame(ApplyReportedMessages, self)
    C.CheckWindowPosition()
end

local function SelectionReported(self)
    if self.active then RefreshSelection(self) end
end

local function LayoutReported(self)
    if not self.active then return end
    C.DockGeometry()
    RestyleTabs(self)
    C.CheckWindowPosition()
    if self.config.inputKeepLinksClear then self.windowUpdates:Request() end
end

local function MovedReported(self, frame)
    C.FloatingDragStopped(frame)
    if self.active then
        -- A tab dropped on the dock may have left it for this drag only: the dock looks unchanged, its lines are new.
        if frame.isDocked then C.RestoreMessages(frame, true) end
        if self.nativeDragRefreshPending then ApplyAll(self, true) end
        C.CheckWindowGeometry()
        if self.config.inputKeepLinksClear then self.windowUpdates:Request() end
    end
end

local function ReleasedReported(self)
    if self.active then C.StoreFullWindows() end
end

local function ResizedReported(self, frame)
    if self.active then
        C.ResizeInput(frame)
        C.FitSidebar()
        C.CheckWindowGeometry(frame)
        if self.config.inputKeepLinksClear then self.windowUpdates:Request() end
    end
end

local function GeometryReported(self, frame)
    if not self.active then return end
    C.CheckWindowGeometry(frame)
    if self.config.inputKeepLinksClear then self.windowUpdates:Request() end
end

local function HoverReported(self, frame, hovered)
    if not self.active then return end
    if hovered then C.HoverStarted(frame) else C.HoverEnded(frame) end
end

local function BoxReported(self, kind, box)
    if not self.active then return end
    C.FadeInput(kind, box)
    C.InputAnimationEvent(kind, box)
    C.HistoryBox(kind, box)
    -- Blizzard publishes focus and visibility during its own edit-box updates.
    if self.config.inputKeepLinksClear then self.windowUpdates:Request() end
end

local function KeyReported(self, box, key)
    if self.active then C.HistoryKey(box, key) end
end

local CHAT_WATCH = {
    windows = WindowsReported, selection = SelectionReported, layout = LayoutReported, moved = MovedReported,
    resized = ResizedReported, geometry = GeometryReported, box = BoxReported, key = KeyReported,
}
-- Hover is asked for only while a feature reacts to it (C.HoverWanted): the
-- core then reads Blizzard's hover flags on a ticker; otherwise idle chat
-- runs no Suite code at all.
local HOVER_WATCH = setmetatable({ hover = HoverReported }, { __index = CHAT_WATCH })
local COMPACT_WATCH = setmetatable({ released = ReleasedReported }, { __index = HOVER_WATCH })
local function Watch(self)
    local watch = self.config.compactChat and COMPACT_WATCH or C.HoverWanted() and HOVER_WATCH or CHAT_WATCH
    if self.chatWatch == watch then return end
    self.chatWatch = watch
    NS.ChatState.Watch(self, watch)
end

function M:Enable()
    self.geometry = true
    self.windowUpdates = self.context:Coalesce(0, ReconcileWindows)
    self.context:Event("UPDATE_CHAT_WINDOWS", NativeWindowsUpdated)
    self.context:Event("UPDATE_FLOATING_CHAT_WINDOWS", NativeWindowsUpdated)
    self.context:Event("ADDON_LOADED", AddonLoaded)
    C.ScanFloatingClosures()
    self:Refresh()
end

function M:Refresh()
    C.MessagesRefresh(self)
    C.SpamFilterRefresh(self)
    C.BubblesRefresh(self)
    if self.copyDialog or self.savedCopyDialog then C.RefreshCopyStyle() end
    ApplyAll(self)
    Watch(self)
end

local function ApplyInputClamp(self, frame)
    if NS.Safety.IsForbidden(frame) then return end
    local input = frame.editBox
    if not S.Public(input) or not input or NS.Safety.IsForbidden(input) then return end
    if self.config.lockWindowPosition or S.editMode then
        self.context:Property(input, "IsClampedToScreen", "SetClampedToScreen", true)
    else
        self.context:RestoreProperty(input, "SetClampedToScreen")
    end
end

-- Edit Mode only toggles screen clamping, active toolbar gestures, mover bounds and
-- locked-window recovery; skipping full message, spam-filter, bubble and chrome rebuilds
-- avoids a large frame spike on enter/exit.
function M:OnEditModeChanged()
    if C.LayoutLocked() then
        S.Queue("chat")
        return false
    end
    if self.toolbarGesture then C.StopToolbarGesture(false, true) end
    local c, context, frame = self.config, self.context, self.positionFrame
    if frame and not NS.Safety.IsForbidden(frame) then
        if c.lockWindowPosition or S.editMode then
            context:Property(frame, "IsClampedToScreen", "SetClampedToScreen", false)
        else
            context:RestoreProperty(frame, "SetClampedToScreen")
        end
    end
    ForEachChatFrame(ApplyInputClamp, self)
    if c.compactChat then
        for _, visual in pairs(self.visuals) do C.UpdateMinimalChrome(visual) end
    end
    C.UpdateWindowMoverBounds(self)
    if C.UpdateFloatingMoverBounds(self) then S.RefreshOwnedMovers("chat") end
    if not S.editMode then C.CheckWindowPosition() end
end

function M:Disable()
    self.sidebarFriendCount, self.headerFriendCount = nil, nil
    self.chatWatch = nil
    NS.ChatState.Unwatch(self)
    self.toolbarRefreshPending, self.toolbarRefreshContext, self.nativeDragRefreshPending = nil, nil, nil
    S.SuppressHostElement("chat", HOST_CHAT, false)
    self.hostChatClaim = nil
    if self.moverFrame then self.moverFrame:Hide() end
    C.HideFloatingMovers(self)
    if self.toolbar or self.toolbarDockOwned then C.ReleaseToolbar() end
    C.StopInputAnimations()
    C.DisableClock()
    self.windowUpdates:Cancel()
    C.MessagesDisable()
    C.SpamFilterDisable()
    -- Faded alpha goes back before the context restores the tabs it owns.
    C.FadeDisable()
    C.BubblesDisable()
    C.HistoryDisable()
    -- Before the context restores the fonts it owns.
    C.ReleaseStoredFontSizes(self)
    C.ReleaseCombatLogTab()
    for _, visual in pairs(self.visuals) do ReleaseWindow(self, visual) end
    C.StoreFullWindows()
    ReleaseNativeControls(self)
    HideCopyDialog(self.copyDialog)
end

local function ReadWindowDimension(getter)
    local frame = ChatFrame1
    if not frame or NS.Safety.IsForbidden(frame) then return end
    local value = frame[getter](frame)
    if S.Finite(value) and value > 0 then return math.floor(value) end
end

local function WindowSizeControl(key, label, getter, otherKey, otherGetter)
    local rule = S.catalog.chat.rules[key]
    return {
        id = key, label = label, kind = "number", min = rule.min, max = rule.max, step = rule.step,
        get = function() return ReadWindowDimension(getter) end,
        set = function(value)
            local current = ReadWindowDimension(getter)
            local other = ReadWindowDimension(otherGetter)
            if not (current and other) then return false end
            value = math.floor(value)
            if value == current then return true end
            -- Adopt the current size on the untouched axis when taking ownership.
            return S.SetMany("chat", { [key] = value, [otherKey] = other, lockWindowSize = true })
        end,
    }
end

local windowSizeControls

-- The active Suite chat always has one MSUF mover. Until its first move,
-- Blizzard keeps the position; a drag adopts the Suite anchor and Undo keeps
-- the previous ownership flag alongside the original native layout.
function M:RegisterMovers()
    if not windowSizeControls then
        windowSizeControls = {
            WindowSizeControl("windowWidth", S.Text("Width"), "GetWidth", "windowHeight", "GetHeight"),
            WindowSizeControl("windowHeight", S.Text("Height"), "GetHeight", "windowWidth", "GetWidth"),
        }
    end
    local registered = S.RegisterOwnedMover("chat", "window", {
        label = "Chat window", order = 870,
        getFrame = C.GetWindowMoverFrame, screenPosition = true, precisePosition = true,
        xKey = "windowX", yKey = "windowY", point = "BOTTOMLEFT", capture = C.CaptureWindowPosition,
        -- Numeric edits retain the other visible axis after a native layout change.
        moveValues = { lockWindowPosition = true },
        extraControls = windowSizeControls,
        historyKeys = { "lockWindowPosition", "lockWindowSize", "windowWidth", "windowHeight" },
        resetKeys = { "lockWindowPosition" }, place = C.PlaceWindowPosition,
    })
    for index = 2, C.MaxFloatingWindows() do
        local id = C.FloatingMoverID(index)
        if not S.HasOwnedMover("chat", id) then S.RegisterOwnedMover("chat", id, C.FloatingMoverSpec(index)) end
    end
    local claimed = registered == true
    S.SuppressHostElement("chat", HOST_CHAT, claimed)
    if (self.hostChatClaim == true) ~= claimed then
        self.hostChatClaim = claimed
        S.RefreshOwnedMovers("chat")
    end
end

S.Install("chat", M)
