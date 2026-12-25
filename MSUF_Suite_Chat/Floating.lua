local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.Chat
local M, Finite = C.M, P.Suite.Finite
-- Both supported clients currently expose ten persistent chat slots.
local CHAT_WINDOW_LIMIT = 10
local generations = {}

function C.MaxFloatingWindows()
    return math.min(Constants.ChatFrameConstants.MaxChatWindows, CHAT_WINDOW_LIMIT)
end

function C.FloatingMoverID(index)
    return "floating" .. index
end

function C.ChatWindow(index)
    return _G["ChatFrame" .. index]
end

local function WindowOwner(frame, allowDock)
    if not frame or NS.Safety.IsForbidden(frame) then return end
    local docked, temporary, minimized = frame.isDocked, frame.isTemporary, frame.minimized
    if not S.Public(docked) or docked and (not allowDock or NS.Safety.IsForbidden(ChatFrame1)) then return end
    -- Blizzard hides ChatFrame1 while another docked tab is selected.
    if frame:IsShown() and S.Public(temporary) and not temporary
        and S.Public(minimized) and not minimized then return docked and ChatFrame1 or frame end
end

local function Floating(index)
    return WindowOwner(C.ChatWindow(index))
end

local function FloatingTitle(index)
    local title = GetChatWindowInfo(index)
    if S.PublicText(title) and title ~= "" then return title end
    return S.Text("Chat window %d"):format(index)
end

-- The options preview reads geometry and titles only, even when Chat styling is off.
function S.ChatDetachedWindows(rows)
    local count = 0
    for index = 2, C.MaxFloatingWindows() do
        local frame = Floating(index)
        if frame then
            local width, height = frame:GetWidth(), frame:GetHeight()
            if Finite(width) and Finite(height) and width > 0 and height > 0 then
                count = count + 1
                local row = rows[count] or {}
                row.index, row.title, row.width, row.height = index, FloatingTitle(index), width, height
                rows[count] = row
            end
        end
    end
    return count
end

function C.TabGeneration(index)
    return generations[index] or 0
end

-- Only the built-in docked log. Never route it through Editable, PopInWindow
-- or OpenNewWindow. Blizzard uses slot 2 for its filters even when inactive.
local function CombatLogTab()
    local frame = ChatFrame2
    if not S.Public(frame) or not frame or NS.Safety.IsForbidden(frame) then return end
    local log, docked, static = COMBATLOG, frame.isDocked, frame.isStaticDocked
    if not S.Public(log) or log ~= frame or not S.Public(docked) or not docked or not S.Public(static) or not static then return end
    local tab, primary, selected = ChatFrame2Tab, ChatFrame1Tab, GENERAL_CHAT_DOCK.selected
    if not S.Public(selected) or not selected or not S.Public(tab) or not tab or not NS.Safety.CanAnchor(tab) then return end
    if S.Public(primary) and primary and not NS.Safety.IsForbidden(primary) then return tab, primary, selected == frame end
end

function S.ChatCanHideCombatLog()
    if NS.InCombat() or not M.active then return false end
    local tab, _, selected = CombatLogTab()
    return tab ~= nil, selected
end

function C.ReleaseCombatLogTab()
    local tab = M.hiddenCombatLogTab
    if not tab then return end
    M.hiddenCombatLogTab = nil
    local context = M.context
    context:RestorePoints(tab)
    context:RestoreProperty(tab, "SetScale")
    context:RestoreProperty(tab, "SetMouseClickEnabled")
    context:RestoreProperty(tab, "SetMouseMotionEnabled")
    context:RestoreProperty(tab, "SetShown")
end

-- Called only by the existing unlocked dock layout. Blizzard's scroll child
-- follows the right edge of the last static tab even when the button is hidden.
-- Keep that edge at General, without touching the dock list, selection or input.
function C.UpdateCombatLogTab()
    local tab, primary, selected
    if M.config.hideCombatLogTab then tab, primary, selected = CombatLogTab() end
    -- Overflow and gamepad navigation can still select this tab. Let the
    -- player leave it through Blizzard's controls before collapsing it again.
    if selected or M.hiddenCombatLogTab ~= tab then C.ReleaseCombatLogTab() end
    if selected or not tab then return end
    local shown = tab:IsShown()
    if not S.Public(shown) or not shown and not M.hiddenCombatLogTab then return end
    local context = M.context
    if not M.hiddenCombatLogTab then
        -- FCFDock_UpdateTabs can show the button again during lockdown. Its
        -- local scale and mouse flags survive that pass. Use the Suite mute
        -- scale without changing the parent or running any combat handler.
        M.hiddenCombatLogTab = tab
        context:Property(tab, "IsMouseClickEnabled", "SetMouseClickEnabled", false)
        context:Property(tab, "IsMouseMotionEnabled", "SetMouseMotionEnabled", false)
        context:Property(tab, "GetScale", "SetScale", .001)
    end
    if shown then context:Property(tab, "IsShown", "SetShown", false) end
    context:Anchor(tab, "RIGHT", primary, "RIGHT", 0, 0)
    return tab
end

local function Editable(index)
    local frame = C.ChatWindow(index)
    if frame and not NS.Safety.IsForbidden(frame) and not frame.isTemporary
        and not FCF_IsChatWindowIndexReserved(index) and not IsBuiltinChatWindow(frame)
        and FCF_IsChatWindowIndexActive(index) then return frame end
end

local function CurrentTab(row)
    local index = row.index
    local frame = Editable(index)
    if frame and row.generation == C.TabGeneration(index) and row.title == FloatingTitle(index) then return frame end
end

-- The preview's availability check needs only the count. Capture the name and
-- slot generation before offering an action that can outlive the current tab.
function S.ChatDeletableTabs(rows)
    if rows then C.WatchFloatingClosures() end
    local count = 0
    for index = 2, C.MaxFloatingWindows() do
        if Editable(index) then
            count = count + 1
            if rows then
                local row = rows[count] or {}
                row.index, row.title, row.generation = index, FloatingTitle(index), C.TabGeneration(index)
                rows[count] = row
            end
        end
    end
    if rows then
        for i = #rows, count + 1, -1 do rows[i] = nil end
    end
    return count
end

-- The macro a secure button runs to delete tabs: a middle click on a tab is
-- Blizzard's own close (S.ChatTabMenuMacro has the reason). Only windows 4 to
-- 10 can be deleted, so the lines stay below a macro's 255 characters.
function S.ChatDeleteTabsMacro(rows)
    if NS.InCombat() then return end
    local lines = {}
    for _, row in ipairs(rows) do
        if CurrentTab(row) then lines[#lines + 1] = "/click ChatFrame" .. row.index .. "Tab MiddleButton" end
    end
    return lines[1] and table.concat(lines, "\n")
end

-- Follows that click: false while one of the tabs is still there.
function S.ChatTabsDeleted(rows)
    local selected, selectedClosed = FCF_GetCurrentChatFrameID(), false
    for _, row in ipairs(rows) do
        if CurrentTab(row) then return false end
        if selected == row.index then selectedClosed = true end
    end
    C.RefreshTabFilters(selectedClosed)
    return true
end

function S.ChatRenameTab(row, name)
    if NS.InCombat() or not S.PublicText(name) then return false end
    name = name:match("^%s*(.-)%s*$")
    if name == "" then return false end
    local frame = CurrentTab(row)
    if not frame then return false end
    if name ~= row.title then
        FCF_SetWindowName(frame, name)
        FCF_DockUpdate()
        C.RefreshTabFilters(false)
    end
    return true
end

function S.ChatOpenDetachedMover(index)
    local id = C.FloatingMoverID(index)
    if not M.active or NS.InCombat() or not Floating(index) or not S.HasOwnedMover("chat", id) then return false end
    return S.OpenEditMode("chat", id, true)
end

local function Scale(frame)
    local scale, root = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if Finite(scale) and Finite(root) and scale > 0 and root > 0 then return scale / root end
end

local function Bounds(bounds, frame)
    local scale = Scale(frame)
    if not scale then
        bounds:Hide()
        return
    end
    local padding = M.config.padding
    bounds:SetScale(scale)
    bounds:ClearAllPoints()
    bounds:SetPoint("TOPLEFT", frame, "TOPLEFT", -padding, C.HeaderTop(M.config, frame))
    bounds:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", padding, -padding)
    bounds:Show()
end

function C.HideFloatingMovers(self)
    for _, bounds in pairs(self.floatingMovers or {}) do bounds:Hide() end
end

function C.UpdateFloatingMoverBounds(self)
    if not S.editMode then
        if self.floatingMovers then C.HideFloatingMovers(self) end
        return
    end
    self.floatingMovers = self.floatingMovers or {}
    local changed = false
    for index = 2, C.MaxFloatingWindows() do
        local frame, bounds = Floating(index), self.floatingMovers[index]
        if frame then
            if not bounds or not bounds:IsShown() then changed = true end
            if not bounds then
                bounds = S.CreateFrame("Frame", nil, UIParent)
                bounds:EnableMouse(false)
                bounds:SetAlpha(0)
                self.floatingMovers[index] = bounds
            end
            Bounds(bounds, frame)
        elseif bounds and bounds:IsShown() then
            bounds:Hide()
            changed = true
        end
    end
    return changed
end

-- Blizzard's window store and the host's undo states mean the full window:
-- a collapsed one opens while it is read or saved.
local function Opened(frame, callback, owner)
    local visual = owner or M.visuals[frame]
    local collapsed = visual and visual.compactHeight
    if collapsed and visual.frame == ChatFrame1 then
        -- Only the selected tab controls the shared dock height.
        local selected = C.DockSelection() or ChatFrame1
        if not S.Public(selected) then return end
        visual = M.visuals[selected]
        if not visual then return end
    end
    if collapsed then C.UpdateCompactHeight(visual, true) end
    local x, y = callback(frame)
    if collapsed then C.UpdateCompactHeight(visual) end
    return x, y
end

local function ForgetSave(visual)
    visual.savedOwner, visual.savedWidth, visual.savedHeight = nil, nil, nil
end

-- A native drop saves the dock's height under the dragged window's ID.
local function StoreFullWindow(frame, visual, dropped)
    local source = WindowOwner(frame, dropped or visual.savedOwner)
    local owner = source and M.visuals[source]
    if not owner then return end
    if visual.savedOwner and visual.savedOwner ~= owner then ForgetSave(visual) end
    local small, full = owner.smallHeight, owner.fullHeight
    if not small or not Finite(full) or small >= full then return end
    local id = frame:GetID()
    if not Finite(id) then return end
    local width, stored = GetChatWindowSavedDimensions(id)
    if not Finite(stored) or not visual.savedOwner and stored == full then return end
    if not Finite(width) or width <= 0 then return end
    local collapsed = math.abs(stored - small) < 1
    if C.LayoutLocked() then
        if not collapsed then return end
        -- A reload can precede regen. Leave the frame and its anchors alone.
        SetChatWindowSavedDimensions(id, width, full)
        visual.savedOwner, visual.savedWidth, visual.savedHeight = owner, width, full
        return true
    end
    local pending = visual.savedWidth == width and visual.savedHeight == stored and stored == full
    if visual.savedOwner then ForgetSave(visual) end
    if pending or collapsed then Opened(frame, FCF_SavePositionAndDimensions, owner) end
end

-- A grip click stores the collapsed height even if Blizzard reports no resize.
function C.StoreFullWindows()
    if M.active and NS.ChatState.IsMoving() then return end
    local queued, clear = false, not M.active or not M.config.compactChat
    for frame, visual in pairs(M.visuals) do
        if visual.smallHeight or visual.savedOwner then
            if frame ~= ChatFrame1 and StoreFullWindow(frame, visual) then queued = true end
            if clear then
                visual.smallHeight = nil
                ForgetSave(visual)
            end
        end
    end
    if queued then S.Queue("chat") end
end

local function Corner(frame) return frame:GetLeft(), frame:GetBottom() end

local function Capture(index)
    local frame = Floating(index)
    local scale = frame and Scale(frame)
    if not scale then return end
    local x, y = Opened(frame, Corner)
    local rootX, rootY = UIParent:GetLeft(), UIParent:GetBottom()
    if not (Finite(x) and Finite(y) and Finite(rootX) and Finite(rootY)) then return end
    return { x = x * scale - rootX, y = y * scale - rootY, generation = generations[index] or 0 }
end

-- The drag preview moves Suite's own bounds. Blizzard receives one position
-- and one save at commit or history replay, outside combat.
local function Place(index, state, x, y, preview)
    if not M.active or NS.InCombat() or not state or state.generation ~= (generations[index] or 0)
        or not (Finite(x) and Finite(y)) then return false end
    local frame = Floating(index)
    local scale = frame and Scale(frame)
    if not scale then return false end
    local bounds = M.floatingMovers and M.floatingMovers[index]
    if preview then
        if not bounds or not bounds:IsShown() then return false end
        local width, height = bounds:GetWidth(), bounds:GetHeight()
        if not (Finite(width) and Finite(height) and width > 0 and height > 0) then return false end
        local padding = M.config.padding
        bounds:ClearAllPoints()
        bounds:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale - padding, y / scale - padding)
        bounds:SetSize(width, height)
        return true
    end
    local current = Capture(index)
    if not current then return false end
    if math.abs(x - current.x) > .01 or math.abs(y - current.y) > .01 then
        if not (Finite(frame:GetWidth()) and Finite(frame:GetHeight())) then return false end
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale, y / scale)
        Opened(frame, FCF_SavePositionAndDimensions)
    end
    if bounds and S.editMode then Bounds(bounds, frame) end
    return true
end

function C.FloatingMoverSpec(index)
    local sessionGeneration, lateOrigin
    local function Read() return Capture(index) end
    local function Restore(state)
        return state and Place(index, state, state.x, state.y, false) or false
    end
    local function Commit(state, x, y)
        if S.editMode and state.generation ~= sessionGeneration
            and (not lateOrigin or lateOrigin.generation ~= state.generation) then
            local origin = Read()
            if not Place(index, state, x, y, false) then return false end
            lateOrigin = origin
            return true
        end
        return Place(index, state, x, y, false)
    end
    local controls = {}
    for _, axis in ipairs({ "x", "y" }) do
        controls[#controls + 1] = { id = axis, label = axis:upper(), kind = "number",
            min = -5000, max = 5000, step = 1, get = function()
                local state = Read()
                return state and state[axis] or 0
            end, set = function(value)
                local state = Read()
                if not state then return false end
                local x, y = state.x, state.y
                if axis == "x" then x = value else y = value end
                return Commit(state, x, y)
            end }
    end
    return {
        label = S.Text("Chat window %d"):format(index), order = 870 + index,
        getFrame = function()
            local frame = Floating(index)
            local bounds = M.floatingMovers and M.floatingMovers[index]
            if frame then return bounds and bounds:IsShown() and bounds or frame end
        end,
        extraControls = controls,
        nativePosition = {
            capture = Read, restore = Restore,
            -- An undock during Edit Mode can appear after the host snapshot.
            onSessionChanged = function(active, reason)
                if active then
                    local state = Read()
                    sessionGeneration = state and state.generation
                elseif reason == "discard" and lateOrigin then
                    Restore(lateOrigin)
                end
                lateOrigin = nil
            end,
            move = function(request)
                local state = request and request.state
                if not state or not (Finite(state.x) and Finite(state.y)
                    and Finite(request.deltaX) and Finite(request.deltaY)) then return false end
                local x, y = state.x + request.deltaX, state.y + request.deltaY
                if request.phase == "preview" then return Place(index, state, x, y, true) end
                return Commit(state, x, y)
            end,
        },
    }
end

function C.FloatingWindowClosed(frame, fallback)
    frame = fallback or frame or FCF_GetCurrentChatFrame()
    local visual = M.visuals[frame]
    if visual then
        visual.smallHeight = nil
        ForgetSave(visual)
    end
    if M.active and frame and frame ~= DEFAULT_CHAT_FRAME then C.SuspendMessages(frame) end
    if frame and not NS.Safety.IsForbidden(frame) then
        local index = frame:GetID()
        if Finite(index) then generations[index] = (generations[index] or 0) + 1 end
    end
    if M.active and S.editMode and not NS.InCombat() then
        C.UpdateFloatingMoverBounds(M)
        S.RefreshOwnedMovers("chat")
    end
end

-- Closed windows are found by comparing which windows are open after each
-- Suite.ChatState window report (the chat module's and the options
-- preview's watch both scan). A post-hook on FCF_Close would run inside the
-- tab menu's own close and FCF_PopInWindow, and taint the isLocked field
-- FCF_DockFrame writes after it.
local open = setmetatable({}, { __mode = "k" })
local function WindowOpen(frame)
    if frame.isTemporary then return frame.inUse == true end
    local index = frame:GetID()
    local active = Finite(index) and FCF_IsChatWindowIndexActive(index)
    return active == true or active == 1
end

function C.ScanFloatingClosures()
    local frames = _G.CHAT_FRAMES
    if type(frames) ~= "table" then return end
    for index = 1, math.min(#frames, 64) do
        local frame = _G[frames[index]]
        if frame and frame ~= DEFAULT_CHAT_FRAME and not NS.Safety.IsForbidden(frame) then
            local now = WindowOpen(frame)
            if open[frame] and not now then C.FloatingWindowClosed(frame) end
            open[frame] = now
        end
    end
end

C.WatchFloatingClosures = C.ScanFloatingClosures

function C.FloatingDragStopped(frame)
    if not M.active then return end
    local combat = NS.InCombat()
    if frame and not NS.Safety.IsForbidden(frame) then
        local docked, visual = frame.isDocked, M.visuals[frame]
        if S.Public(docked) and not docked and not combat then
            C.ApplyWindow(M, frame, true)
        elseif frame ~= ChatFrame1 and visual and M.config.compactChat and StoreFullWindow(frame, visual, true) then
            S.Queue("chat")
        end
    end
    if combat then return end
    if not M.nativeDragRefreshPending then C.StoreFullWindows() end
    if S.editMode then
        C.UpdateFloatingMoverBounds(M)
        S.RefreshOwnedMovers("chat")
    end
end
