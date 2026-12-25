-- Real ChatState -> Controller -> shared live/preview geometry. No direct
-- call to the repair function substitutes for native event delivery.
local root, flavor, host = assert(arg[1]), arg[2] or "Mainline", assert(arg[3])
local mode = arg[4]
local saved = arg
arg = { root, flavor, host, "native" }
local preview = dofile(root .. "/tools/tests/suite_chat_preview_contract.lua")
arg = { root, flavor, host, "geometry" }
local F = dofile(root .. "/tools/tests/suite_chat_contract.lua")
arg = saved
local C, NS, S, M = F.Chat, F.NS, F.Suite, F.module
local c, frame = M.config, ChatFrame1
S.WindowGrip = { Bind = function(button, art) button.originalGrip = art end }
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end
function UIParent:GetLeft() return 0 end
function UIParent:GetBottom() return 0 end
function frame:GetLeft() return select(4, self:GetPoint(1)) or 0 end
function frame:GetBottom() return select(5, self:GetPoint(1)) or 0 end
function frame:GetTop() return self:GetBottom() + self:GetHeight() end
function frame:GetRight() return self:GetLeft() + self:GetWidth() end
function frame:IsResizable() return self.resizable ~= false end
function frame:SetResizable(value) self.resizable = value end
GetChatWindowSavedDimensions = function() end -- nothing stored yet
c.lockWindowPosition, c.windowX, c.windowY = true, 32, 95
c.lockWindowSize, c.windowWidth, c.windowHeight = true, 496, 148
c.inputWidth, c.inputHeight, c.inputX, c.inputY, c.inputTop = 0, 0, -1, 223, false
c.headerToolbar, c.toolbarLocked = false, true
frame:SetSize(420, 180)
frame.editBox:SetHeight(32)
M:Enable()
F.flush()
Check(frame:GetWidth() == 496 and frame.editBox:GetWidth() == 504,
    "input followed the pre-lock width and needs a second refresh/reload: "
        .. frame:GetWidth() .. "/" .. frame.editBox:GetWidth() .. "; " .. tostring(F.reports[1]))

do
    c.compactChat = true
    M:Refresh()
    F.flush()
    C.HoverEnded(frame)
    local small = frame:GetHeight()
    Check(small < 148 and small >= 64 and frame:GetWidth() == 496, "idle chat did not shrink")
    Check(not C.WindowGeometryChanged(frame), "size lock fights compact chat")
    C.HoverStarted(frame)
    Check(frame:GetHeight() == 148, "hover did not expand the locked chat")
    local tool = {}
    C.ToolbarHover(tool, true)
    C.HoverEnded(frame)
    Check(frame:GetHeight() == 148 and not frame:GetFading(), "toolbar hover allowed messages to fade")
    C.FadeInput("focus", frame.editBox)
    C.FadeInput("release", frame.editBox)
    Check(not frame:GetFading(), "losing input focus over the toolbar resumed fading")
    C.ToolbarHover(tool, false)
    Check(frame:GetHeight() == small and frame:GetFading(), "leaving toolbar kept idle chat active")
    C.ToolbarHover(tool, true)
    Check(frame:GetHeight() == 148 and not frame:GetFading(), "direct toolbar hover did not wake messages")
    C.HoverStarted(frame)
    C.ToolbarHover(tool, false)
    Check(not frame:GetFading(), "returning from toolbar to text resumed fading")
    C.FadeInput("focus", frame.editBox)
    frame.editBox.focused = true
    C.HoverEnded(frame)
    Check(frame:GetHeight() == 148, "typing lost expanded chat")
    frame.editBox.focused = false
    C.FadeInput("release", frame.editBox)
    Check(frame:GetHeight() == small, "input release did not collapse chat")
    S.editMode = true
    M:OnEditModeChanged()
    Check(frame:GetHeight() == 148, "mover captured the collapsed height")
    S.editMode = false
    M:OnEditModeChanged()
    Check(frame:GetHeight() == small, "edit mode exit did not collapse chat")
    local tab, log = F.Frame("ChatFrame3"), F.Frame("ChatFrame2")
    local previousLog = ChatFrame2
    ChatFrame2 = log
    tab.isDocked, log.isDocked = 1, 1
    tab.editBox, log.editBox = F.Frame("TabInput"), F.Frame("LogInput")
    M.visuals[tab], M.visuals[log] = { frame = tab }, { frame = log }
    GENERAL_CHAT_DOCK.selected = log
    C.UpdateMinimalChrome(M.visuals[log])
    Check(frame:GetHeight() == 148, "combat log inherited a collapsed dock")
    GENERAL_CHAT_DOCK.selected = tab
    C.UpdateMinimalChrome(M.visuals[tab])
    Check(frame:GetHeight() == small, "secondary dock tab did not compact")
    C.HoverStarted(tab)
    Check(frame:GetHeight() == 148, "docked tab did not expand the primary")
    C.HoverEnded(tab)
    M.visuals[log], ChatFrame2, GENERAL_CHAT_DOCK.selected = nil, previousLog, frame
    tab.isDocked = nil
    tab:SetHeight(212)
    C.HoverEnded(tab)
    Check(tab:GetHeight() == 106 and frame:GetHeight() == small, "floating window changed the primary chat")
    tab.isDocked = "secret"
    C.ApplyWindowGeometry(M, M.visuals[tab], tab, true)
    Check(tab:GetHeight() == 106, "restricted dock status released the floating height")
    tab.isDocked = nil
    C.HoverStarted(tab)
    Check(tab:GetHeight() == 212, "floating height was lost")
    M.visuals[tab] = nil
    c.compactChat = false
    M:Refresh()
    F.flush()
    Check(frame:GetHeight() == 148 and c.windowHeight == 148, "compact mode overwrote the full height")
    c.lockWindowSize, c.compactChat = false, true
    M:Refresh()
    F.flush()
    Check(frame:GetHeight() == 90, "unlock lost the native height")
    c.compactChat = false
    M:Refresh()
    F.flush()
    Check(frame:GetHeight() == 180, "disabling compact mode did not restore the native height")
    c.lockWindowSize = true
    M:Refresh()
    F.flush()
end
-- Blizzard's window store and the mover's undo state keep the full window,
-- whatever the compact chat shows while they are written.
do
    local queue, moving, hostMovers = S.Queue, NS.ChatState.IsMoving, S.RefreshOwnedMovers
    local function DetachedTab(id)
        local name = "ChatFrame" .. id
        local tab = F.Frame(name)
        _G[name], _G[name .. "Tab"], tab.editBox = tab, F.Frame(name .. "Tab"), F.Frame(name .. "EditBox")
        _G[name .. "Tab"].Text = _G[name .. "Tab"]:CreateFontString()
        CHAT_FRAMES[#CHAT_FRAMES + 1] = name
        function tab:GetID() return id end
        -- Both edges follow the one anchor, as in the client.
        function tab:GetBottom()
            local point, _, _, _, y = self:GetPoint(1)
            return point:find("TOP") and 768 + y - self:GetHeight() or y
        end
        function tab:GetLeft() return (select(4, self:GetPoint(1))) end
        tab:SetSize(420, 212)
        tab:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 500, 200)
        return tab
    end
    local stored, saves, reads, writes = {}, 0, 0, 0
    function FCF_SavePositionAndDimensions(window)
        stored[window] = { width = window:GetWidth(), height = window:GetHeight(), bottom = window:GetBottom() }
        saves = saves + 1
    end
    function GetChatWindowSavedDimensions(id)
        reads = reads + 1
        local size = stored[_G["ChatFrame" .. id]]
        if size then return size.width, size.height end
    end
    function SetChatWindowSavedDimensions(id, width, height)
        local size = stored[_G["ChatFrame" .. id]]
        Check(size and size.width == width, "the saved width changed")
        writes = writes + 1
        size.height = height
    end
    local queues = 0
    S.Queue, S.RefreshOwnedMovers = function() queues = queues + 1 end, function() end
    NS.ChatState.IsMoving = function() return MOVING_CHATFRAME ~= nil end
    local tab, second = DetachedTab(3), DetachedTab(4)
    c.compactChat = true
    M:Refresh()
    F.flush()
    Check(tab:GetHeight() == 106 and second:GetHeight() == 106, "fixture: detached windows did not collapse")
    -- FCF_StopDragging saves before it clears MOVING_CHATFRAME.
    local function Drag(window)
        MOVING_CHATFRAME = window
        C.HoverStarted(window)
        FCF_SavePositionAndDimensions(window)
        MOVING_CHATFRAME = nil
        F.state.owners[M].moved(M, window)
        C.HoverEnded(window)
        F.flush()
    end
    Drag(tab)
    Check(stored[tab].height == 212, "a quick drag stored the collapsed height: " .. stored[tab].height)
    Check(tab:GetHeight() == 106, "the saved window stayed open")
    Check(saves == 2, "a quick drag saved " .. saves .. " times, not Blizzard's save and one of the full window")
    C.HoverStarted(tab)
    saves = 0
    Drag(tab)
    Check(stored[tab].height == 212 and saves == 1, "a drag of an open window was saved again: " .. saves)
    saves, reads = 0, 0
    F.combat(true)
    Drag(tab)
    Drag(second)
    Check(stored[tab].height == 212 and stored[second].height == 212,
        "reload before combat ends would keep a collapsed drag: " .. stored[tab].height .. "/" .. stored[second].height)
    Check(reads == 2 and writes == 2 and saves == 2, "combat drag touched another window or saved its position")
    Check(tab:GetHeight() == 106, "a drag resized the window in combat")
    F.combat(false)
    M:Refresh() -- the combat queue replays the module refresh
    F.flush()
    Check(stored[tab].height == 212 and stored[second].height == 212,
        "a drag in combat stored the collapsed height: " .. stored[tab].height .. "/" .. stored[second].height)
    Check(saves == 4, "two drags in combat saved " .. saves .. " times, not 4")
    M:Refresh()
    Check(saves == 4, "a settings refresh saved the window again")
    -- The fight ends while the next window hangs on the mouse.
    saves = 0
    F.combat(true)
    Drag(tab)
    MOVING_CHATFRAME = second
    F.combat(false)
    M:Refresh()
    F.flush()
    Check(tab:GetHeight() == 106, "a window opened during another window's drag")
    FCF_SavePositionAndDimensions(second)
    MOVING_CHATFRAME = nil
    F.state.owners[M].moved(M, second)
    F.flush()
    Check(stored[tab].height == 212 and stored[second].height == 212,
        "a drag across the end of a fight left a collapsed height: " .. stored[tab].height .. "/" .. stored[second].height)
    Check(saves == 4, "two drags across the end of a fight saved " .. saves .. " times, not 4")

    for _, point in ipairs({ "BOTTOMLEFT", "TOPLEFT" }) do
        tab:ClearAllPoints()
        tab:SetPoint(point, UIParent, point, 500, point == "TOPLEFT" and -150 or 200)
        local native = C.FloatingMoverSpec(3).nativePosition
        local state = native.capture()
        S.editMode = true
        M:OnEditModeChanged()
        local bottom = tab:GetBottom()
        Check(native.move({ state = native.capture(), deltaX = 0, deltaY = 15 }), "fixture: the move was refused")
        S.editMode = false
        M:OnEditModeChanged()
        Check(native.restore(state) and stored[tab].height == 212, "discard stored the collapsed height")
        Check(stored[tab].bottom == bottom, point .. " window: discard stored bottom " .. stored[tab].bottom .. ", not " .. bottom)
    end

    -- The resize grip's OnMouseUp saves without a new size. The mouse is gone before the window opens.
    local function Grip(window)
        FCF_SavePositionAndDimensions(window)
        F.state.owners[M].released(M)
    end
    saves = 0
    Grip(tab)
    Check(stored[tab].height == 212, "a click on the resize grip kept the collapsed height: " .. stored[tab].height)
    Check(tab:GetHeight() == 106 and saves == 2, "the grip left the window open or saved " .. saves .. " times, not 2")
    saves = 0
    F.state.owners[M].released(M)
    C.HoverStarted(tab)
    C.HoverEnded(tab)
    Check(saves == 0, "an ordinary click or mouse-over saved the window")
    for key, value in pairs({ isTemporary = true, isDocked = 1 }) do
        saves, tab[key] = 0, value
        Grip(tab)
        tab[key] = nil
        Check(saves == 1, "a window with " .. key .. " was saved again")
    end
    Grip(tab)
    -- While hovered, the last compact base is still 212 after a native resize to 260.
    C.HoverStarted(tab)
    Check(tab:GetHeight() == 212, "fixture: resize did not start open")
    saves = 0
    tab:SetHeight(260)
    Grip(tab)
    for i = 1, 5 do F.state.owners[M].released(M) end
    Check(saves == 1 and stored[tab].height == 260, "hover resize and five clicks saved " .. saves .. " times")
    tab:SetHeight(212)
    Grip(tab)
    C.HoverEnded(tab)
    -- A real new size stays, also from the collapsed window.
    tab:SetHeight(260)
    Grip(tab)
    C.HoverStarted(tab)
    Check(stored[tab].height == 260 and tab:GetHeight() == 260, "a resize was undone: " .. stored[tab].height)
    tab:SetHeight(212)
    Grip(tab)
    C.HoverEnded(tab)
    -- A click in combat, and compact chat switched off in the same fight.
    F.combat(true)
    Grip(tab)
    Check(stored[tab].height == 212 and tab:GetHeight() == 106,
        "reload before combat ends would keep a collapsed grip: " .. stored[tab].height)
    F.combat(false)
    c.compactChat = false
    M:Refresh()
    F.flush()
    Check(tab:GetHeight() == 212 and stored[tab].height == 212,
        "compact chat switched off kept the collapsed height: " .. stored[tab].height)
    reads = 0
    M:Refresh()
    F.flush()
    Check(not F.state.owners[M].released and reads == 0, "inactive compact chat still inspected saved windows")
    -- If the settings change during another drag, its release finishes the deferred save.
    c.compactChat = true
    M:Refresh()
    F.flush()
    F.combat(true)
    Grip(tab)
    MOVING_CHATFRAME = second
    F.combat(false)
    c.compactChat = false
    M:Refresh()
    MOVING_CHATFRAME = nil
    F.state.owners[M].moved(M, second)
    F.flush()
    Check(stored[tab].height == 212, "turning Compact off during another drag lost the pending height")
    -- The same with the whole module switched off.
    c.compactChat = true
    M:Refresh()
    F.flush()
    F.combat(true)
    Grip(tab)
    F.combat(false)
    M.active = false
    M:Disable()
    Check(tab:GetHeight() == 212 and stored[tab].height == 212,
        "chat switched off kept the collapsed height: " .. stored[tab].height)
    M.active = true
    M:Enable()
    F.flush()
    Check(tab:GetHeight() == 106, "fixture: chat did not start again")

    -- Dropped on the dock while collapsed: the dock's anchors answer for its own height.
    local own, previous = tab.GetHeight, c.windowHeight
    c.windowHeight = 180
    M:Refresh()
    F.flush()
    tab.GetHeight, tab.isDocked = function() return frame:GetHeight() end, 1
    -- FCFDock_UpdateTabs shows the selected tab and hides the primary frame.
    GENERAL_CHAT_DOCK.selected, frame.shown = tab, false
    Check(tab:IsShown() and not frame:IsShown(), "fixture: the dropped tab should be the only visible window")
    FCF_SavePositionAndDimensions(tab)
    Check(stored[tab].height == 90, "fixture: the dock did not collapse to 90")
    F.state.owners[M].moved(M, tab)
    M:Refresh()
    tab.GetHeight, tab.isDocked = own, nil
    GENERAL_CHAT_DOCK.selected, frame.shown = frame, true
    Check(tab:GetHeight() == 212, "docking a collapsed window lost its height: " .. tab:GetHeight())
    M:Refresh() -- menu undock reports UPDATE_CHAT_WINDOWS without another save
    F.flush()
    Check(stored[tab].height == 180, "menu undock did not keep the open dock height: " .. stored[tab].height)
    c.windowHeight = previous

    -- Reload while docked skips restoring the floating size. Menu undock centers the XML template.
    for _, height in ipairs({ 180, 260 }) do
        local fresh = DetachedTab(5)
        fresh.isDocked = 1
        fresh:SetHeight(120)
        stored[fresh] = { width = 420, height = height, bottom = 200 }
        saves, writes = 0, 0
        M:Refresh()
        fresh.isDocked = nil
        fresh:ClearAllPoints()
        fresh:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 470, 324)
        M:Refresh()
        F.flush()
        F.state.owners[M].released(M)
        Check(fresh:GetHeight() == 64, "fixture: undock did not use the 120-high template")
        Check(saves == 0 and writes == 0 and stored[fresh].height == height and stored[fresh].bottom == 200,
            "menu undock replaced saved height " .. height .. " or its bottom")
        M.visuals[fresh], ChatFrame5, ChatFrame5Tab, CHAT_FRAMES[#CHAT_FRAMES] = nil, nil, nil, nil
    end

    -- A different saved height alone does not belong to Compact, even after a combat repair.
    F.combat(true)
    Grip(tab)
    F.combat(false)
    stored[tab] = { width = 410, height = 260 }
    saves, writes = 0, 0
    M:Refresh()
    M:Refresh()
    Check(saves == 0 and writes == 0 and stored[tab].height == 260, "a refresh overwrote another saved size")
    for _, size in ipairs({ { width = 410 }, { height = 106 }, { width = 0/0, height = 106 },
        { width = "secret", height = 106 }, { width = 410, height = "secret" }, { width = 410, height = 90 },
        { width = 0, height = 106 }, { width = 410, height = 210.75 } }) do
        stored[tab] = size
        F.combat(true)
        F.state.owners[M].released(M)
        F.combat(false)
        M:Refresh()
        Check(saves == 0 and writes == 0, "invalid dimensions or an old dock height triggered a save")
    end

    -- A clean or unreadable store needs no replay on leaving combat.
    F.combat(true)
    local getID, visual = tab.GetID, M.visuals[tab]
    queues, reads = 0, 0
    tab.GetID = function() return "secret" end
    C.FloatingDragStopped(tab)
    tab.GetID = getID
    Check(reads == 0 and queues == 0, "an unreadable ID reached the store or queued a repair")
    stored[tab] = { width = 420, height = 212 }
    C.FloatingDragStopped(tab)
    Check(queues == 0, "an unchanged combat drag queued a repair")
    local full = visual.fullHeight
    visual.fullHeight = 0/0
    stored[tab].height = 106
    C.FloatingDragStopped(tab)
    visual.fullHeight = full
    Check(writes == 0 and queues == 0, "a non-finite full height reached the store")
    stored[tab].height = 106.5
    C.FloatingDragStopped(tab)
    Check(writes == 1 and queues == 1 and stored[tab].height == 212, "a rounded combat save missed its repair")
    F.combat(false)
    c.compactChat = false
    M:Refresh()
    F.flush()
    Check(tab:GetHeight() == 212 and second:GetHeight() == 212, "disabling compact mode kept a small window")
    for id = 3, 4 do
        M.visuals[_G["ChatFrame" .. id]], _G["ChatFrame" .. id], _G["ChatFrame" .. id .. "Tab"] = nil, nil, nil
        CHAT_FRAMES[#CHAT_FRAMES] = nil
    end
    S.Queue, NS.ChatState.IsMoving, S.RefreshOwnedMovers = queue, moving, hostMovers
end
local function PreviewParity()
    local parts = preview.ui.parts
    parts.sample:SetSize(c.windowWidth, c.windowHeight)
    parts.nativeInputHeight = 32
    preview.Suite.Suite.ChatPaintMenuPreview(parts, c)
    Check(parts.input:GetWidth() == frame.editBox:GetWidth(), "runtime/preview input widths differ")
    Check(parts.input:GetHeight() == frame.editBox:GetHeight(), "runtime/preview input heights differ")
    local p, _, edge, x, y = frame.editBox:GetPoint(1)
    local pp, _, pe, px, py = parts.input:GetPoint(1)
    Check(p == pp and edge == pe and x == px and y == py, "runtime/preview input origins differ")
end
PreviewParity()

do
    local oldBar, oldSide = frame.buttonFrame, frame.buttonSide
    local oldX, sidebar, hidden = c.windowX, c.sidebarPanel, c.hideNativeButtons
    frame.buttonFrame, frame.buttonSide = { GetWidth = function() return 29 end }, "left"
    c.windowX, c.sidebarPanel, c.hideNativeButtons = 12, false, false
    local function Place()
        C.ApplyWindowPosition(M, M.visuals[frame], frame, true)
        Check(not C.WindowGeometryChanged(frame), "native strip margin triggered another layout")
        return frame:GetLeft()
    end
    Check(Place() >= 35 and c.windowX == 12, "native chat buttons clipped or saved position changed")
    frame.buttonSide = "right"
    Check(Place() == 12, "right-side native buttons left an empty margin")
    frame.buttonSide, c.hideNativeButtons = "left", true
    Check(Place() == 12, "hidden buttons left an empty margin")
    c.sidebarPanel, c.hideNativeButtons = true, false
    Check(Place() == 12, "custom sidebar inherited the native margin")
    frame.buttonFrame, frame.buttonSide = oldBar, oldSide
    c.windowX, c.sidebarPanel, c.hideNativeButtons = oldX, sidebar, hidden
    Place()
end

local now, timers, created = 0, {}, {}
GetTime = function() return now end
IsMouseButtonDown = function() return false end
C_Timer = {
    After = function(_, callback) timers[#timers + 1] = callback end,
    NewTicker = function() return { Cancel = function() end } end,
}
local rawCreate = CreateFrame
CreateFrame = function(...)
    local object = rawCreate(...)
    object.nativeEvents = {}
    function object:RegisterEvent(event) self.nativeEvents[event] = true end
    function object:GetScript(script) return self.scripts and self.scripts[script] end
    created[#created + 1] = object
    return object
end
local registry = { callbacks = {} }
function registry:RegisterCallback(event, callback, owner)
    self.callbacks[event] = function(...) return callback(owner, ...) end
end
EventRegistry = registry
for i = 1, 10 do
    local native = _G["ChatFrame" .. i]
    if native and native.editBox then
        native.editBox.HookScript = function(_, script) Check(script == "OnKeyDown", "native geometry hook was added") end
    end
end
Check(type(preview.Suite.Public) == "function" and type(preview.Suite.Finite) == "function"
    and type(preview.Suite.Client.SupportsEvent) == "function", "productive Core geometry exports are absent")
NS.Public, NS.Finite, NS.Client = preview.Suite.Public, preview.Suite.Finite, preview.Suite.Client
local handlers = F.state.owners[M]
assert(loadfile(root .. "/MSUF_Suite/Core/ChatState.lua"))("MSUF_Suite", NS)
NS.ChatState.Watch(M, handlers)
local follower, events = created[1], created[2]
local function Step()
    now = now + .016
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do callback() end
    if follower:IsShown() then follower:GetScript("OnUpdate")(follower, .016) end
end
local function Settle() for _ = 1, 150 do Step() end end
local function Fire(event, ...)
    Check(events.nativeEvents[event], event .. " was not registered")
    events:GetScript("OnEvent")(events, event, ...)
end
local function AtSaved()
    local p, relative, edge, x, y = frame:GetPoint(1)
    return frame:GetNumPoints() == 1 and p == "BOTTOMLEFT" and relative == UIParent and edge == "BOTTOMLEFT"
        and x == c.windowX and y == c.windowY
end
local function NativeReset()
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 300, -200)
    frame:SetSize(640, 220)
end
Settle()
if mode ~= "toolbar" then
for _, event in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_LEVEL_CHANGED", "PLAYER_ENTERING_WORLD",
    "LOADING_SCREEN_DISABLED", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_SPECIALIZATION_CHANGED" }) do
    Fire(event, "player")
    for _ = 1, 20 do Step() end
    NativeReset() -- later than the event's first deferred drain
    Settle()
    Check(AtSaved(), event .. " left the locked window displaced")
    Check(frame:GetWidth() == 496 and frame:GetHeight() == 148, event .. " lost the size lock")
    PreviewParity()
    Check(not follower:IsShown(), event .. " left permanent polling")
end

-- A size-only reset must recover even when the input uses an explicit width.
c.inputWidth = 380
M.messageWindows = { Request = function() end }
M:Refresh()
Settle()
Fire("EDIT_MODE_LAYOUTS_UPDATED")
frame:SetSize(640, 220)
Settle()
Check(AtSaved() and frame:GetWidth() == 496 and frame:GetHeight() == 148,
    "size-only reset with fixed input width escaped the size lock")
PreviewParity()
c.inputWidth = 0
M:Refresh()
Settle()

-- Native dragging owns its transient anchors until the mouse is released.
local secondary = F.Frame("PendingSecondaryChat")
secondary.editBox = F.Frame("PendingSecondaryInput")
local secondaryVisual = { frame = secondary }
M.visuals[secondary] = secondaryVisual
C.ApplyInputLayout(M, secondaryVisual, secondary, secondary.editBox)
secondary.editBox:SetWidth(secondary.editBox:GetWidth() + 50)
handlers.geometry(M, secondary)
Fire("PLAYER_LEVEL_UP")
MOVING_CHATFRAME = frame
NativeReset()
Fire("UPDATE_CHAT_WINDOWS")
for _ = 1, 40 do Step() end
Check(not AtSaved() and frame:GetWidth() == 640 and M.nativeDragRefreshPending,
    "native refresh fought the native chat drag")
MOVING_CHATFRAME = nil
Settle()
Check(AtSaved() and frame:GetWidth() == 496, "native drag release did not recover the locks")
Check(secondary.editBox:GetWidth() == secondary:GetWidth() + 2*c.padding,
    "native drag release dropped a pending secondary input repair")
Check(not M.nativeDragRefreshPending, "native drag refresh stayed pending after release")
M.visuals[secondary] = nil
PreviewParity()

-- Opening the input can rebuild only its native anchor and width.
frame.editBox:ClearAllPoints()
frame.editBox:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", -5, -2)
frame.editBox:SetWidth(333)
registry.callbacks["ChatFrame.OnEditBoxShow"](frame.editBox)
Settle()
PreviewParity()

-- Width, height and placement changes must match the preview immediately.
c.windowWidth, c.windowHeight, c.inputHeight, c.inputTop = 572, 205, 38, true
M.messageWindows = { Request = function() end }
M:Refresh()
PreviewParity()
Settle()
PreviewParity()
c.inputHeight = 0
M:Refresh()
Check(frame.editBox:GetHeight() == 32, "native input height did not return without reload")
PreviewParity()

local queued = 0
S.Queue = function(id) Check(id == "chat", "wrong combat recovery owner") queued = queued + 1 end
F.combat(true)
Fire("PLAYER_LEVEL_UP")
NativeReset()
Settle()
Check(not AtSaved() and queued > 0, "combat detection moved the window or failed to queue recovery")
F.combat(false)
M:Refresh() -- the existing Core combat queue replays the module refresh
Settle()
Check(AtSaved() and frame:GetWidth() == 572 and frame:GetHeight() == 205, "combat replay lost locked geometry")
PreviewParity()
end

-- Refresh during an existing toolbar gesture must finish with the locks.
c.headerToolbar, c.toolbarLocked = true, false
M:Refresh()
Settle()
local proxy = F.Frame("GeometryToolbarProxy")
proxy:SetSize(frame:GetWidth(), frame:GetHeight())
function proxy:UnregisterEvent() end
M.toolbarProxy, M.toolbarGesture = proxy, { context = M.context, config = c }
M.context:Anchor(frame, "BOTTOMLEFT", proxy, "BOTTOMLEFT", 0, 0)
M:Refresh()
Check(not M.toolbarGesture and AtSaved(), "toolbar cancellation undid final window placement")
PreviewParity()

-- Native discovery (for example a new whisper window) waits for a live drag.
M.toolbarGesture = { context = M.context, config = c }
M.context:Anchor(frame, "BOTTOMLEFT", proxy, "BOTTOMLEFT", 0, 0)
local gesture = M.toolbarGesture
F.context.callbacks.UPDATE_CHAT_WINDOWS(M, "UPDATE_CHAT_WINDOWS")
Check(M.toolbarGesture == gesture and M.toolbarRefreshPending, "native discovery interrupted an active drag")
C.StopToolbarGesture(false)
Settle()
Check(not M.toolbarRefreshPending and AtSaved(), "deferred native refresh was not applied after the gesture")
PreviewParity()

-- Committing a native-interrupted drag must store the intended geometry and
-- consume the deferred refresh rather than restoring the old position.
S.CommitEditPosition = function(id, values)
    Check(id == "chat", "wrong toolbar commit owner")
    for key, value in pairs(values) do c[key] = value end
    M:Refresh()
    return true
end
M.toolbarGesture = { context = M.context, config = c }
M.context:Anchor(frame, "BOTTOMLEFT", proxy, "BOTTOMLEFT", 0, 0)
F.context.callbacks.UPDATE_CHAT_WINDOWS(M, "UPDATE_CHAT_WINDOWS")
C.StopToolbarGesture(true)
Settle()
Check(not M.toolbarRefreshPending and not M.toolbarRefreshContext and AtSaved(), "committed drag lost its deferred refresh")
PreviewParity()

-- A forced FCFDock_UpdateTabs can finish while the follower sleeps. No
-- selection, leftTab, window event, mouse input or whisper accompanies it.
if mode ~= "toolbar" then
    local dock, child = GENERAL_CHAT_DOCK, F.Frame("GeneralDockScrollChild")
    function dock:GetBottom() return 100 end
    function child:GetBottom() return 102.5 end
    dock.scrollFrame = { GetScrollChild = function() return child end }
    local loot, tab = F.Frame("ChatFrame4"), F.Frame("ChatFrame4Tab")
    ChatFrame4, ChatFrame4Tab = loot, tab
    loot.isDocked, loot.editBox = 1, F.Frame("ChatFrame4EditBox")
    CHAT_FRAMES[2], dock.DOCKED_CHAT_FRAMES[2] = "ChatFrame4", loot
    tab.Text = tab:CreateFontString()
    tab.Text:SetText("Loot / Trade")
    c.tabPanel, c.tabHeight, c.tabPadding = true, 18, 8
    c.headerToolbar, c.tabClassColor = false, false
    -- Deliver size changes only to frames spanning the child and tab.
    local function BoundsChanged(height)
        for _, region in ipairs(created) do
            local changed = region:GetScript("OnSizeChanged")
            if changed and select(2, region:GetPoint(1)) == child and select(2, region:GetPoint(2)) == tab then
                changed(region, tab:GetWidth(), height)
            end
        end
    end
    local function NativeTabs()
        tab:ClearAllPoints()
        tab:SetPoint("LEFT", child, "LEFT", 0, -1)
        tab:SetWidth(90)
        tab.Text:SetTextColor(1, .82, 0)
        ChatFrame1Tab.Text:SetTextColor(1, .82, 0)
        BoundsChanged(21)
    end
    NativeTabs()
    M:Refresh()
    Settle()
    local function Aligned()
        local p, parent, edge, _, y = tab:GetPoint(1)
        return p == "BOTTOMLEFT" and parent == child and edge == p and child:GetBottom() + y == dock:GetBottom()
    end
    Check(Aligned() and not follower:IsShown(), "fixture did not settle on the joined header")
    local width = tab:GetWidth()
    NativeTabs()
    Check(not Aligned() and tab.Text.color[2] == .82, "chat was restyled inside the native layout")
    Step()
    Check(Aligned() and tab:GetWidth() == width, "idle native layout left Loot / Trade above the shared row")
    Check(tab.Text.color[2] == select(2, S.RGB(c.tabInactiveColor))
        and ChatFrame1Tab.Text.color[2] == select(2, S.RGB(c.tabActiveColor)), "native yellow survived the dock layout")
    Settle()
    BoundsChanged(15.5)
    Check(not follower:IsShown(), "the applied row woke its own layout observer")
    dock.leftTab = 1
    NativeTabs()
    Step()
    Check(not Aligned(), "the tab moved during a pending native resize")
    dock.leftTab = nil
    Step()
    Check(Aligned(), "the second native layout was missed")
    local deferred = false
    S.Queue = function(id) if id == "chat" then deferred = true end end
    F.combat(true)
    NativeTabs()
    Settle()
    Check(not Aligned() and deferred, "the native tab reset bypassed combat deferral")
    F.combat(false)
    M:Refresh()
    Settle()
    Check(Aligned(), "combat replay did not recover the dock")
    c.tabPanel = false
    M:Refresh()
    Settle()
    NativeTabs()
    Check(not follower:IsShown() and not Aligned(), "the released row still watched native tab changes")
end
Check(#F.reports == 0, "a geometry callback raised an isolated error")
print("Chat geometry event recovery and immediate input preview parity: " .. checks .. " checks (" .. flavor .. ")")
