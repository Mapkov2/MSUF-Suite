-- A closed menu runs no Suite options code (M6.3b zero idle), on the real 7.0 host window. After a Suite page
-- opened and the window closed: no menu task waits, no Suite options frame listens for an event, the Suite
-- publishes no Suite.Options.RefreshAll and the pages hear no profile notification. A setting written while
-- closed repaints once at the next open and shows its new value; a profile switch made while closed reaches
-- the pages at that open. A profile switch that flips the quest tracker asks for the reload at once, open or
-- closed, and only once. arg[2] is the client flavor (Mainline by default).
local root = assert(arg[1]):gsub("\\", "/")
local MW = assert(loadfile(root .. "/../MidnightSimpleUnitFrames-7.0/tools/tests/menu_core_world.lua"))()
local P, mw = dofile(root .. "/tools/tests/suite_test_support.lua").MenuOptions(root, arg[2])
local M, world = mw.M, mw.world
local Suite, runtime = mw.env.MSUFSuite, mw.M.MenuRuntime
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    if not ok then error(message, 2) end
end
-- Frames a Suite options file registered for an event, as "file event".
local function Listening()
    local found = {}
    for _, frame in ipairs(world.widgets.frames) do
        local event = frame.events and next(frame.events)
        local handler = event and frame:GetScript("OnEvent")
        local source = handler and debug.getinfo(handler, "S").source or ""
        if source:find("MSUF_Suite_Options", 1, true) then found[#found + 1] = source:match("[^/\\]+$") .. " " .. event end
    end
    return found
end
-- The client fires OnShow and OnHide on every visible descendant when the window shows or hides; the shared
-- stubs fire them on the window only.
local function InWindow(frame)
    local parent = frame:GetParent()
    while parent do
        if parent == mw.win then return true end
        parent = parent:GetParent()
    end
    return false
end
local function Visible(script)
    local list = {}
    for _, frame in ipairs(world.widgets.frames) do
        local scripted = frame.scripts and frame.scripts[script] or frame._clientHooks and frame._clientHooks[script]
        if scripted and frame:IsVisible() and InWindow(frame) then list[#list + 1] = frame end
    end
    return list
end
local function Open()
    Check(M.Open("suite_minimap") ~= false, "the menu did not open")
    for _, frame in ipairs(Visible("OnShow")) do MW.FireScript(frame, "OnShow") end
    mw:RunTimers(1000)
end
local function Close()
    local shown = Visible("OnHide")
    M.HideSlashMenuAndMinibar(mw.win)
    for _, frame in ipairs(shown) do MW.FireScript(frame, "OnHide") end
    mw:RunTimers(1000)
    Check(not mw.win:IsShown(), "the window did not close")
end
-- A part's switch: its row in the parts list, or on a homes page (Menu/EditorHomes.lua) its tile's tick in the
-- settings column of its picker home.
local function Switch(key)
    local ui = assert(P.EditorRegistry.Module("minimap").nav.ui, "the page is not on the editor shell")
    for _, row in ipairs(ui.elementPanel.rows) do if row.def.key == key then return row.switch end end
    local found
    local function Walk(frame)
        if frame.part and frame.part.key == key and frame.tick then found = frame.tick end
        for _, child in ipairs({ frame:GetChildren() }) do Walk(child) end
    end
    Walk(ui.inspector)
    return found
end

M.GetContentMetrics = function() return 1300, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
Check(Suite.Client.isForever == (arg[2] == "Forever"), "the Suite runs on the wrong client")
-- The controller runs as in the client, so a profile switch applies through it (Suite.lua ApplyProfile).
Suite.Suite.Start()
local config = Suite.Suite.Config("minimap")
config.enabled, config.showTracking = true, true
-- Open: the Suite attached while the window showed.
Check(type(Suite.Options.RefreshAll) == "function", "an open menu has no Suite.Options.RefreshAll")
Check(M.SelectPage("suite_minimap"), "could not open Minimap settings")
mw:RunTimers(1000)
-- A homes page opens on Looks: the tracking button's tile shows once its home is picked (before the close, so the
-- reopen below repaints it without a pick).
local mod = P.EditorRegistry.Module("minimap")
if P.EditorHomes.Of(mod) then
    Check(mod.nav.SelectPart("tracking"), "could not pick the tracking button")
    mw:RunTimers(1000)
end
local tracking = assert(Switch("tracking"), "the tracking button has no switch")
Check(tracking.on == true, "the open page does not show the tracking button on")
local heard = {}
P.listeners[heard] = function(_, domain) heard[#heard + 1] = domain end

-- Closed: nothing of the Suite options waits or is published; the pages hear no profile switch.
Close()
Check(runtime:PendingTaskCount() == 0, "a menu task waits after the close: " .. runtime:PendingTaskCount())
Check(Suite.Options.RefreshAll == nil, "a closed menu still publishes Suite.Options.RefreshAll")
Suite.Registry.NotifyListeners("profile", "closed")
Check(#heard == 0, "a page heard a profile notification while the menu was closed")
Check(Suite.Suite.Set("minimap", "showTracking", false) and config.showTracking == false, "the closed write failed")
Check(Suite.Options.stale == true, "a closed write did not mark the menu stale")
Check(runtime:PendingTaskCount() == 0, "a closed write queued a menu task")
-- A closed profile switch that flips the quest tracker asks for the reload at once, not at the next open.
local asked, confirm = {}, P.Confirm
P.Confirm = function(key) asked[#asked + 1] = key end
local original, tracker = Suite.Database.GetActiveProfileName(), P.Get("objectives", "enabled") == true
Check(Suite.Database.Create("Closed switch", true), "could not copy the profile")
Suite.Database.GetProfile("Closed switch").suite.modules.objectives.enabled = not tracker
Check(Suite.Database.Activate("Closed switch"), "the closed profile switch failed")
Check(#asked == 1 and asked[1] == "quest-tracker-reload",
    "a closed profile switch that flips the quest tracker did not ask for a reload at once")

-- Reopen: one repaint shows the closed write, and the missed profile switch reaches the pages.
local requests, request = 0, M.RequestRefresh
M.RequestRefresh = function(...)
    requests = requests + 1
    return request(...)
end
Open()
M.RequestRefresh = request
Check(type(Suite.Options.RefreshAll) == "function" and Suite.Options.stale == nil, "the reopen did not take the menu back")
Check(requests >= 1, "the reopen did not repaint the stale menu")
tracking = assert(Switch("tracking"), "the reopened page has no tracking switch")
Check(tracking.on == false, "the reopened page does not show the closed write")
Check(#heard == 1 and heard[1] == "profile", "the reopen did not replay the missed profile switch to the pages")
Check(#asked == 1, "the reopen asked the quest tracker question again")
-- Returning to the loaded tracker needs no reload. Switching away again asks exactly once.
Check(Suite.Database.Activate(original), "the open profile switch failed")
Check(#heard == 2, "an open page missed a profile notification")
Check(#asked == 1, "returning to the loaded quest tracker asked for a reload")
Check(Suite.Database.Activate("Closed switch") and #asked == 2, "the next change did not ask exactly once")
Check(Suite.Database.Activate(original) and #asked == 2, "restoring the original tracker asked again")
P.Confirm = confirm
Check(#Listening() > 0, "the open page hears no event, so the closed check below would prove nothing")
-- Closed again: no Suite options frame listens for an event either.
Close()
local listening = Listening()
Check(#listening == 0, "Suite options frames still listen: " .. table.concat(listening, ", "))
Check(runtime:PendingTaskCount() == 0 and Suite.Options.RefreshAll == nil, "the second close left Suite options work behind")
P.listeners[heard] = nil
print("Suite closed menu state: " .. checks .. " checks passed")
