local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local module, notices, combat = nil, {}, false
local suite = {
    Install = function(_, value) module = value end,
    Public = function(value) return value ~= "secret" end,
    PublicText = function(value) return type(value) == "string" and value ~= "secret" and value or nil end,
    Finite = function(value) return type(value) == "number" and value == value end,
    Text = function(value) return value end,
    Print = function(value) notices[#notices + 1] = value end,
    -- MSUF_Suite_Modules/MicroMenu.lua: out of combat lockdown (Retail only).
    CanOpenNativeWindow = function() return not combat end,
}
local slash = Support.SlashRegistry()
local placed, tracked, mapOpened = nil, false, false
suite.ShowPanel = function(panel) mapOpened = panel == "worldMap" and not combat end
WorldMapFrame = { shown = true,
    IsShown = function(self) return self.shown end,
    GetMapID = function() return 11 end,
}
local mapReads = 0
C_Map = {
    GetBestMapForUnit = function() mapReads = mapReads + 1 return 22 end,
    CanSetUserWaypointOnMap = function(mapID) return mapID == 11 or mapID == 22 end,
    SetUserWaypoint = function(point) placed = point; return true end,
}
UiMapPoint = { CreateFromCoordinates = function(mapID, x, y)
    return { mapID = mapID, x = x, y = y }
end }
C_SuperTrack = { SetSuperTrackedUserWaypoint = function(value) tracked = value end }
ToggleWorldMap = function() error("/way ran Blizzard's world map opener from the Suite's call") end
assert(loadfile(root .. "/MSUF_Suite_Modules/SlashCommands.lua"))("MSUF_Suite_QualityOfLife", { Suite = suite })
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Navigation/Waypoints.lua"))("MSUF_Suite_QualityOfLife",
    { Suite = suite, NS = { InCombat = function() return combat end } })
local events = {}
module.context = {
    Event = function(_, event, callback) events[event] = callback end,
    RemoveEvent = function(_, event) events[event] = nil end,
}
module.config = { superTrack = true, openMap = true }

-- A waypoint addon owns /way and the player already typed in chat, so the
-- client moved its command out of SlashCmdList into the hash and proxy.
local tomtomRuns = 0
local function TomTom() tomtomRuns = tomtomRuns + 1 end
SLASH_TOMTOM_WAY1 = "/way"
SlashCmdList.TOMTOM_WAY = TomTom
slash.Import()
module.active = true
module:Enable()
assert(slash.Type("/way 40 40") and tomtomRuns == 1 and placed == nil,
    "the helper took an imported /way from another addon")
assert(slash.Type("/msufway 30 30") and placed and placed.x == .3, "/msufway did not work beside another /way")
module:Refresh()
assert(slash.Type("/way 41 41") and tomtomRuns == 2, "a settings refresh reclaimed another addon's /way")

-- Disabling releases the typed command, not only the pending list entry.
module.active = false
module:Disable()
assert(not slash.Type("/msufway 10 10") and SLASH_MSUFSUITEWAY1 == nil
    and slash.proxy.MSUFSUITEWAY == nil and rawget(SlashCmdList, "MSUFSUITEWAY") == nil,
    "the disabled helper kept /msufway bound")
assert(slash.Type("/way 42 42") and tomtomRuns == 3, "disabling the helper removed another addon's /way")

-- Without another owner the helper claims /way.
SLASH_TOMTOM_WAY1, slash.proxy.TOMTOM_WAY, hash_SlashCmdList["/WAY"] = nil, nil, nil
module.active = true
module:Enable()
assert(slash.Type("/way 12.5 34,5") and placed.mapID == 11 and placed.x == 0.125 and placed.y == 0.345
    and tracked and not mapOpened, "a free /way did not place a waypoint on the visible map")
-- A comma beside a space separates the numbers; one inside a number is a decimal comma.
for _, case in ipairs({
    { "/way 12.3, 45.6", 11, .123, .456 }, { "/way 12.3 ,45.6", 11, .123, .456 },
    { "/way 12.3,45.6", 11, .123, .456 }, { "/way 12,3 45,6", 11, .123, .456 },
    { "/way 12,3, 45,6", 11, .123, .456 }, { "/way 22 12.3, 45.6", 22, .123, .456 },
}) do
    placed = nil
    slash.Type(case[1])
    assert(placed and placed.mapID == case[2] and math.abs(placed.x - case[3]) < 1e-9
        and math.abs(placed.y - case[4]) < 1e-9, case[1] .. " did not place the waypoint")
end
WorldMapFrame.shown = false
tracked = false
assert(slash.Type("/msufway 22 75 20") and placed.mapID == 22 and placed.x == .75 and placed.y == .2
    and tracked and mapOpened, "explicit map waypoint was not tracked")
-- In combat Blizzard's panel manager refuses the Suite's call:
-- the waypoint is placed and the map is left alone.
mapOpened, combat = false, true
assert(slash.Type("/msufway 22 50 50") and placed.x == .5 and not mapOpened,
    "the waypoint command opened the world map from the Suite's code in combat")
combat = false
local oldPoint = placed
slash.Type("/way 101 20")
assert(placed == oldPoint and #notices == 1, "out of range coordinates were accepted")
slash.Type("/way secret")
assert(placed == oldPoint and #notices == 2, "unreadable command text was parsed")

-- Blizzard loads dozens of addons on demand without a /way: the helper
-- neither reads the imported commands again nor registers again.
for i = 1, 200 do
    _G["SLASH_BLIZZARD" .. i .. "1"] = "/blizzard" .. i
    SlashCmdList["BLIZZARD" .. i] = function() end
end
slash.Import()
local slashReads, registers, register = 0, 0, suite.RegisterSlash
suite.RegisterSlash = function(...) registers = registers + 1; return register(...) end
setmetatable(_G, { __index = function(_, key)
    if type(key) == "string" and key:find("^SLASH_") then slashReads = slashReads + 1 end
end })
for _ = 1, 10 do events.ADDON_LOADED(module, "ADDON_LOADED", "Blizzard_Collections") end
setmetatable(_G, nil)
suite.RegisterSlash = register
assert(slashReads == 0 and registers == 0,
    "an unrelated addon load read " .. slashReads .. " slash aliases and registered " .. registers .. " times")
assert(slash.Type("/way 45 45") and placed.x == .45, "the helper lost a free /way")
oldPoint = placed
-- An addon loaded later registers /way: it gets the alias at once.
SLASH_TOMTOM_WAY1 = "/way"
SlashCmdList.TOMTOM_WAY = TomTom
events.ADDON_LOADED(module, "ADDON_LOADED", "TomTom")
assert(SLASH_MSUFSUITEWAY1 == "/msufway" and SLASH_MSUFSUITEWAY2 == nil,
    "the helper still lists /way beside the addon that just took it")
assert(slash.Type("/way 43 43") and tomtomRuns == 4 and placed == oldPoint,
    "a later waypoint addon lost /way to the helper")
module.active = false
module:Disable()
assert(slash.Type("/way 44 44") and tomtomRuns == 5 and not slash.Type("/msufway 5 5"),
    "disable did not leave exactly the other addon's /way")

local filters, linkHandler = {}, nil
ChatFrameUtil = {
    AddMessageEventFilter = function(event, filter) filters[event] = filter end,
    RemoveMessageEventFilter = function(event) filters[event] = nil end,
}
LinkUtil = { RegisterLinkHandler = function(kind, callback) assert(kind == "msufway"); linkHandler = callback end }
C_ChatInfo = { IsChatLineCensored = function(id) return id == 99 end }
module.active, module.config.chatLinks = true, true
module:Enable()
local function Chat(text, lineID)
    return filters.CHAT_MSG_PARTY(nil, "CHAT_MSG_PARTY", text, nil, nil, nil, nil, nil, nil, nil, nil, nil, lineID)
end
local _, linked = Chat("Try /way 42.6, 31.8 here", 1)
assert(linked and linked:find("|Hmsufway:22 42.6 31.8|h", 1, true))
local _, explicit = Chat("/way #11 12,5 30", 2)
assert(explicit and explicit:find("|Hmsufway:11 12,5 30|h", 1, true))
mapReads = 0
local _, mapTriple = Chat("go /way 1411 45 60 now", 5)
assert(mapTriple == "go |Hmsufway:1411 45 60|h[/way 1411 45 60]|h now",
    "/way mapID x y, the form the usage line names, is no link in chat: " .. tostring(mapTriple))
assert(mapReads == 0, "an explicit map link read the local map")
local _, pairWithNote = Chat("/way 45 60 3 mobs", 6)
assert(pairWithNote == "|Hmsufway:22 45 60|h[/way 45 60]|h 3 mobs",
    "a local /way pair followed by a number in the note changed meaning: " .. tostring(pairWithNote))
local _, mixed = Chat("/way #37 40 60 and /way 2248 12,5 30", 7)
assert(mixed == "|Hmsufway:37 40 60|h[/way #37 40 60]|h and |Hmsufway:2248 12,5 30|h[/way 2248 12,5 30]|h",
    "a line with two explicit maps lost or nested one of its links")
local _, border = Chat("/way 100 30 4 mobs and /way 101 30 4", 8)
assert(border == "|Hmsufway:22 100 30|h[/way 100 30]|h 4 mobs and |Hmsufway:101 30 4|h[/way 101 30 4]|h",
    "a boundary coordinate became a map or an unambiguous map stayed a coordinate")
assert(Chat("/way 150 30", 3) == nil and Chat("/way 30 30", 99) == nil)
assert(Chat("|Hitem:1|h[Item]|h /way 30 30", 4) == nil)
-- LinkUtil.ProcessLink calls handler(link, text, { type, options }, contextData).
linkHandler("msufway:11 12,5 30", "[/way #11 12,5 30]", { type = "msufway", options = "11 12,5 30" })
assert(placed and placed.mapID == 11 and placed.x == .125 and placed.y == .3, "a chat link did not place its waypoint")
oldPoint = placed
combat = true
linkHandler("msufway:22 10 10", "[/way 10 10]", { type = "msufway", options = "22 10 10" })
assert(placed == oldPoint)
combat, module.active = false, false
module:Disable()
assert(not next(filters))

local points, opened, editor, changes = {}, nil, nil, 0
local character = { points = points }
suite.CharacterData = function() return character end
suite.ToolListWindow = {
    Open = function(_, spec) opened = spec end,
    Edit = function(_, spec) editor = spec end,
    Refresh = function() end,
}
C_Map.GetMapInfo = function(id) return { name = "Zone " .. id } end
local private = { NS = { InCombat = function() return combat end }, Suite = suite }
for _, file in ipairs({ "WaypointLists", "NavigationModel", "NavigationTargets" }) do
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Navigation/" .. file .. ".lua"))("MSUF_Suite_QualityOfLife", private)
end
suite.Navigation.Changed = function() changes = changes + 1 end
module.active = true
module:Open()
opened.actions[3].run()
assert(editor.multiline)
local accepted, reason = editor.onSave(module, "/way #11 40 Camp\n/way #11 50")
assert(accepted == false and reason == "0 new waypoints, 2 invalid lines, 0 duplicates." and #points == 0,
    "a map ID with only one coordinate became a local waypoint")
assert(editor.onSave(module, "/way #11 12.3 45.6\r\n/way 1000 5 5\n/way 11 12,3 45,6\n/way 20 30"
    .. "\n/way #11 40 Camp\n/way #11 40,5 60 Inn\n/way 11 40 Camp"))
local preview = opened.rows()
assert(opened.help == "4 new waypoints, 2 invalid lines, 1 duplicates." and #preview == 4
    and preview[2].label:find("^4%.") and preview[3].label == "6. Inn" and preview[4].label == "7. Camp"
    and #points == 0 and placed == oldPoint,
    "the preview did not preserve source lines or allowed an early save")
combat = true
opened.actions[1].run()
assert(#points == 0 and changes == 0, "an import was saved after combat began")
combat = false
opened.actions[1].run()
assert(#points == 4 and points[1].map == 11 and points[1].name == "12.3, 45.6"
    and points[2].map == 22 and points[2].x == .2 and points[2].y == .3
    and points[3].map == 11 and points[3].x == .405 and points[3].y == .6 and points[3].name == "Inn"
    and points[4].map == 22 and points[4].x == .11 and points[4].y == .4 and points[4].name == "Camp"
    and points[1].list == "Imported waypoints" and opened.title == "Saved waypoint lists" and changes == 1,
    "the preview did not save exactly the accepted waypoints")

-- The coordinates end after y: a number behind them starts the place's name, typed and in both imports.
-- '#' or a number above 100 is a map ID, a fraction is x; a whole number up to 100 can be either.
local numbered = {
    { "#11 45.2 60.1 3 Rare nests", 11, "3 Rare nests" }, { "#11 45.2 60.1 1. Cave", 11, "1. Cave" },
    { "#11 45.2, 60.1, 3", 11, "3" }, { "1411 45.2 60.1 3 Rare", 1411, "3 Rare" },
    { "45.2 60.1 3 Rare nests", 22, "3 Rare nests" }, { "45,2 60,1 3", 22, "3" }, { "45.2,60.1 3.5,4", 22, "3.5,4" },
    { "11 45.2 60.1 Rare nests 3", 11, "Rare nests 3" },
}
local list = {}
for i, case in ipairs(numbered) do
    local map, x, y, named = suite.ParseSuiteWaypoint(case[1], 22)
    assert(map == case[2] and math.abs(x - .452) < 1e-9 and math.abs(y - .601) < 1e-9 and named.name == case[3],
        "/way " .. case[1] .. " did not set " .. case[3])
    list[i] = "/way " .. case[1]
end
assert(not suite.ParseSuiteWaypoint("45 60 3 5 mobs", 22), "a line with an open meaning set a waypoint")
for i = #points, 1, -1 do points[i] = nil end
local imported, message = suite.Navigation.Import(table.concat(list, "\n"))
assert(imported and #points == #numbered and points[1].name == "3 Rare nests", message)

-- PTR 12.2 build 71601. SuperTrackedFrame delegates registration to its
-- forbidden partition. CallbackRegistry.lua:150 cannot be called from addon Lua.
do
    local env = dofile(root .. "/tools/tests/comfort_fixture.lua").New(root, false)
    local function Noop() end
    local function No() return false end
    UIParent, SuperTrackedFrame = env.Frame(), env.Frame()
    C_AddOns, C_Navigation = { LoadAddOn = Noop }, {}
    IsPlayerMoving, UnitOnTaxi, UnitInVehicle = No, No, No
    IsInInstance = function() return true end
    Enum = { SuperTrackingType = { UserWaypoint = 1, Quest = 2 } }
    C_SuperTrack.GetHighestPrioritySuperTrackingType = function() return 1 end
    local pin
    C_Map.GetUserWaypoint = function() return pin end
    local callbacks, advances = {}, 0
    local function Subscribe(event)
        return function(_, callback, owner)
            assert(not callbacks[event], "duplicate " .. event)
            callbacks[event] = function(value) callback(owner, value) end
            return { Unregister = function() error(event .. " indexed a forbidden table while tainted") end }
        end
    end
    SuperTrackedFrame.AddDestinationReachedCallback = Subscribe("OnDestinationReached")
    SuperTrackedFrame.AddDistanceUpdatedCallback = Subscribe("OnDistanceUpdated")
    SuperTrackedFrame.IsProtected = No
    for _, key in ipairs({ "Icon", "Arrow", "DistanceText", "IconBorder" }) do
        local art = env.Frame()
        function art:GetAlpha() return self.alpha or 1 end
        SuperTrackedFrame["Get" .. key] = function() return art end
    end
    env:Load("MSUF_Suite_QualityOfLife/Navigation/NavigationModel.lua")
    local nav = env.P.Navigation
    function nav.QueueNext() advances = advances + 1 end
    function nav.Paint(view, model) view.distance = model.distance end
    function nav.Hide(view) view.distance = nil end
    env.S.ToolListWindow = { Close = Noop, Refresh = Noop }
    for _, name in ipairs({ "RegisterCommand", "UnregisterCommand", "EnableLinks", "EnableMap", "EnableTaxi",
        "RefreshMap", "RefreshMapInput", "RefreshGuides", "RefreshTaxi", "PauseMap", "PauseGuides", "ResumeMap", "DisableMap",
        "DisableTaxi", "DisableGuides", "Style" }) do nav[name] = Noop end
    env:Load("MSUF_Suite_QualityOfLife/Navigation/NavigationSources.lua")
    local function LoadNavigation()
        env:Load("MSUF_Suite_QualityOfLife/Navigation/Navigation.lua")
        local m = env.modules.navigation
        m.host, m.driver, m.view = env.Frame(), env.Frame(), { root = env.Frame() }
        function m.host:GetParent() return self.parent end
        function m.host:SetParent(parent) self.parent = parent end
        m.driver.SetParent = m.host.SetParent
        m.context = env:Context()
        m.config = { autoNext = true, trackPins = true, display = 2, hideDistance = 0, soundDistance = 5 }
        function m.context:UnprotectedProperty(region, _, setter, value) region[setter](region, value) end
        function m.context:RestoreProperty(region, setter) region[setter](region, 1) end
        return m
    end
    local m = LoadNavigation()
    local icon = SuperTrackedFrame:GetIcon()
    local function Distance(value)
        callbacks.OnDistanceUpdated(value)
        assert(m.repaint.pending and m.host:GetParent() == SuperTrackedFrame)
        m.repaint:Cancel()
        m.repaint.fn(m)
        assert(m.view.distance == value and icon:GetAlpha() == 0)
    end
    local function Enable()
        m.active = true
        m:Enable()
        assert(not m.context.events.NAVIGATION_DESTINATION_REACHED, "two arrival paths")
    end
    local function Disable()
        m.active = false -- Suite.Stop, including an installer profile change
        m:Disable()
        assert(not nav.owner and m.host:GetParent() == UIParent and not m.publicDistance)
        assert(not m.view.distance and icon:GetAlpha() == 1, "native marker not restored")
    end
    Enable()
    assert(not m.supported and callbacks.OnDestinationReached and not callbacks.OnDistanceUpdated)
    Disable()
    callbacks.OnDestinationReached(false)
    assert(advances == 0 and not m.refresh.pending, "arrival woke disabled navigation")

    pin = { uiMapID = 11, position = { x = .3, y = .4 } }
    Enable()
    Distance(42)
    env:Combat(true)
    env:Emit(m, "PLAYER_REGEN_DISABLED")
    callbacks.OnDistanceUpdated(31)
    assert(m.paused and not m.publicDistance and not m.repaint.pending and m.host:GetParent() == UIParent)
    assert(not m.view.distance and icon:GetAlpha() == 1)
    env:Combat(false)
    env:Emit(m, "PLAYER_REGEN_ENABLED")
    assert(m.refresh.pending)
    m.refresh:Cancel()
    m.refresh.fn(m)
    Distance(30)
    m.config.trackPins = false
    m:Refresh()
    callbacks.OnDistanceUpdated(25)
    assert(not m.publicDistance and not m.repaint.pending, "lost target still consumed distance")
    m.config.trackPins = true
    m:Refresh()
    Distance(14)
    Disable()
    callbacks.OnDistanceUpdated(10)
    assert(not m.publicDistance and not m.repaint.pending, "distance woke disabled navigation")
    Enable()
    assert(not m.view.distance and icon:GetAlpha() == 1, "stale distance after re-enable")
    Distance(8)
    callbacks.OnDestinationReached(true)
    assert(advances == 0)
    callbacks.OnDestinationReached(false)
    assert(advances == 1 and m.refresh.pending)
    Disable()

    -- Older clients still deliver arrivals through the context's event.
    C_Navigation.GetFrame, pin = Noop, nil
    m = LoadNavigation()
    m.active = true
    m:Enable()
    env:Emit(m, "NAVIGATION_DESTINATION_REACHED", false)
    assert(advances == 2 and m.refresh.pending, "legacy arrival event lost")
    Disable()
end
print("Suite waypoint command lifecycle passed")
