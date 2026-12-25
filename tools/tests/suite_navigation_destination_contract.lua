-- Where the Suite leads while other targets come between its stops: a tracked rare, a flight master or the player's
-- own map pin (NavigationSources.lua, NavigationTargets.lua, NavigationRoutes.lua). The shipped runtime and navigation
-- files run on a frame clock; map pins, tracking and arrivals behave as the client and Blizzard's marker have them.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local FilePath = dofile(root .. "/tools/tests/addon_file.lua")
-- SuperTrackManagerSharedDocumentation.lua, the same on every client.
local Types = { Quest = 0, UserWaypoint = 1, Corpse = 2, Scenario = 3, Content = 4, PartyMember = 5, MapPin = 6, Vignette = 7 }
local PinTypes = { AreaPOI = 0, QuestOffer = 1, TaxiNode = 2, DigSite = 3, HousingPlot = 4 }
local MAP, SECRET = 84, {}
local failures = {}
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end
local function Noop() end
local function Constant(value) return function() return value end end
local function Public(value) return value ~= SECRET end
local function Finite(value) return Public(value) and type(value) == "number" and value == value and math.abs(value) < math.huge end
local function PublicText(value) return Public(value) and type(value) == "string" and value or nil end
-- Every scenario starts the files anew; each is read once.
local chunks = {}
local function Load(path, addon, private)
    chunks[path] = chunks[path] or assert(loadfile(root .. "/" .. path .. ".lua"))
    chunks[path](addon, private)
end

-- Drawing is not under test: a widget keeps its scripts, events and whether it is shown, and takes every other call.
local READS = { GetEffectiveScale = 1, GetAlpha = 1, GetRotation = 0, GetFrameLevel = 1, IsProtected = false, IsMouseOver = false }
local methods = {
    SetShown = function(self, on) self.shown = on == true end, IsShown = function(self) return self.shown end,
    IsVisible = function(self) return self.shown end, GetSize = function() return 1920, 1080 end,
    GetWidth = Constant(1920), GetHeight = Constant(1080), GetCenter = function() return 960, 540 end,
}

-- options: settings that differ from their defaults; forever: the 1.60.2 client; suiteFirst: the Suite hears an
-- arrival before Blizzard's marker does.
local saved = {}
local function Client(forever, suiteFirst, options)
    local clock, frames = Support.Clock(), Support.EventFrames()
    local world = { printed = {}, placed = 0 }
    local function Widget()
        local widget = frames.Create()
        widget.shown = true
        return setmetatable(widget, { __index = function(_, key)
            if methods[key] then return methods[key] end
            if READS[key] ~= nil then return Constant(READS[key]) end
            return type(key) == "string" and key:match("^%u") and Noop or nil
        end })
    end
    for _, key in ipairs({ "CreateTexture", "CreateFontString", "CreateAnimationGroup", "CreateAnimation" }) do methods[key] = Widget end
    ---------------------------------------------------------------- the client
    Enum = { SuperTrackingType = Types, SuperTrackingMapPinType = PinTypes,
        NavigationState = { Invalid = 0, Occluded = 1, InRange = 2, Disabled = 3 } }
    UIParent, WorldFrame, SuperTrackedFrame, GameTooltip = Widget(), Widget(), Widget(), Widget()
    for _, key in ipairs({ "Icon", "Arrow", "DistanceText", "IconBorder" }) do SuperTrackedFrame[key] = Widget() end
    EventRegistry = { TriggerEvent = Noop, RegisterCallback = Noop, UnregisterCallback = Noop }
    hooksecurefunc, PlaySound, SOUNDKIT = Noop, Noop, { MAP_PING = 1 }
    CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    IsInInstance, IsPlayerMoving, UnitOnTaxi, UnitInVehicle, IsMouselooking = Constant(false), Constant(false),
        Constant(false), Constant(false), Constant(false)
    GetUnitSpeed, C_GamePad, C_AddOns = Constant(0), {}, { LoadAddOn = Constant(true) }
    -- 1.60.2 keeps the projection to Blizzard's secure code.
    C_Navigation = forever and { GetNextWaypointForMap = Noop } or { GetFrame = function() return SuperTrackedFrame end,
        HasValidScreenPosition = Constant(true), GetDistance = Constant(400), WasClampedToScreen = Constant(false),
        GetTargetState = Constant(Enum.NavigationState.InRange) }
    -- SUPER_TRACKING_CHANGED is a UniqueEvent (once, in the next frame); the pin and arrival events come at once.
    local due = false
    local function Track(kind, detail)
        if world.kind == kind and world.detail == detail then return end
        world.kind, world.detail = kind, detail
        if due then return end
        due = true
        C_Timer.After(0, function() due = false frames.Fire("SUPER_TRACKING_CHANGED") end)
    end
    UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
    C_Map = { GetBestMapForUnit = Constant(MAP), GetMapInfo = Constant({ name = "Zone" }), CanSetUserWaypointOnMap = Constant(true),
        GetUserWaypoint = function()
            if world.pinHidden then return SECRET end
            if world.pin then return world.pin end
        end,
        SetUserWaypoint = function(point)
            world.pin, world.placed = point, world.placed + 1
            frames.Fire("USER_WAYPOINT_UPDATED")
            return true
        end,
        ClearUserWaypoint = function()
            world.pin = nil
            if world.kind == Types.UserWaypoint then Track(nil) end
            frames.Fire("USER_WAYPOINT_UPDATED")
        end }
    C_SuperTrack = { GetHighestPrioritySuperTrackingType = function() return world.kind end,
        IsSuperTrackingUserWaypoint = function() return world.kind == Types.UserWaypoint end,
        SetSuperTrackedUserWaypoint = function(on)
            if on then Track(Types.UserWaypoint) elseif world.kind == Types.UserWaypoint then Track(nil) end
        end,
        SetSuperTrackedQuestID = function(id)
            if id > 0 then Track(Types.Quest, id) elseif world.kind == Types.Quest then Track(nil) end
        end,
        GetSuperTrackedQuestID = function() return world.kind == Types.Quest and world.detail or 0 end,
        ClearAllSuperTracked = function() Track(nil) end, GetSuperTrackedItemName = Constant("Place"),
        GetSuperTrackedVignette = Constant("Vignette-0-1"), GetSuperTrackedMapPin = function() return world.detail, 200 end }
    C_QuestLog = { GetTitleForQuestID = function(id) return "Quest " .. id end, GetLogIndexForQuestID = Constant(0),
        IsComplete = Constant(false) }
    -- Blizzard_QuestNavigation/SuperTrackedFrame.lua, OnDestinationReached: what the marker lets go of on arrival.
    -- The pin itself stays on the map; a quest and a quest offer stay followed.
    function world.OnArrival(callback)
        local frame = frames.Create()
        frame:RegisterEvent("NAVIGATION_DESTINATION_REACHED")
        frame:SetScript("OnEvent", function(_, _, isWaypoint) callback(isWaypoint) end)
    end
    local function Marker()
        world.OnArrival(function(isWaypoint)
            local kind = world.kind
            if not isWaypoint and (kind == Types.UserWaypoint or kind == Types.Vignette
                or kind == Types.MapPin and world.detail ~= PinTypes.QuestOffer) then C_SuperTrack.ClearAllSuperTracked() end
        end)
    end
    ---------------------------------------------------------------- the Suite
    local S = { instances = {}, Queue = Noop, CreateFrame = Widget, CreateTexture = Widget, CreateFontString = Widget,
        RGB = function() return 1, 1, 1 end, ResolveFont = Noop, GlobalFontPath = Constant("font"), SetStyledFont = Noop,
        PlaceEdges = Noop, RegisterSlash = function(_, command) world.command = command end, UnregisterSlash = Noop,
        WaypointPoints = function() return world.points end,
        ToolListWindow = { Open = function(_, spec) world.window = spec end, Refresh = Noop, IsOpen = Noop, Close = Noop } }
    local NS = { Suite = S, Defaults = {}, DB = {}, Client = { isForever = forever, SupportsEvent = Constant(true) },
        Public = Public, Finite = Finite, PublicText = PublicText, Number = Finite, ReadText = PublicText,
        Text = function(text) return text end, Print = function(text) world.printed[#world.printed + 1] = text end,
        Dispatch = function(fn, ...) return fn(...) end, Finish = function(fn, ...) return true, fn(...) end,
        InCombat = Constant(false), IsCombatLocked = Constant(false), Safety = { IsForbidden = Constant(false) },
        Skin = { Acquire = Noop, Release = Noop },
        CharacterData = function(owner) saved[owner] = saved[owner] or {} return saved[owner] end }
    MSUFSuite = NS
    local shared, private = {}, { NS = NS, Suite = S }
    for _, file in ipairs({ "SuiteCatalog", "Catalog/Navigation" }) do Load("MSUF_Suite/Core/" .. file, "MSUF_Suite", NS) end
    S.catalog = NS.SuiteCatalog
    for _, file in ipairs({ "Runtime", "Timers" }) do Load("MSUF_Suite_Modules/" .. file, "MSUF_Suite_Modules", shared) end
    for _, file in ipairs({ "NavigationModel", "NavigationVisuals", "NavigationSources", "NavigationTargets",
        "NavigationGuides", "NavigationRoutes", "NavigationTaxi", "NavigationSleepingBag", "Navigation" }) do
        Load(FilePath(root, "MSUF_Suite_QualityOfLife", file):sub(#root + 2), "MSUF_Suite_QualityOfLife", private)
    end
    local navigation, module = S.Navigation, S.instances.navigation
    -- The pins of the saved places on Blizzard's maps are not under test.
    for _, key in ipairs({ "RefreshMap", "RefreshMapInput", "EnableMap", "DisableMap", "PauseMap", "ResumeMap" }) do navigation[key] = Noop end
    module.config = {}
    for key, rule in pairs(NS.SuiteCatalog.navigation.rules) do module.config[key] = rule.default end
    for key, value in pairs(options or {}) do
        assert(module.config[key] ~= nil, "no navigation setting " .. key)
        module.config[key] = value
    end
    module.context, module.active = S.NewContext("navigation"), true
    if not suiteFirst then Marker() end
    module:Enable()
    if suiteFirst then Marker() end
    ---------------------------------------------------------------- the player
    world.navigation = navigation
    function world.Settle() clock.Advance(.1) end
    function world.At() return world.pin and ("%.2f %.2f"):format(world.pin.position.x, world.pin.position.y) or "no pin" end
    function world.Type(text) world.command(text) world.Settle() end
    -- WaypointLocationDataProvider.lua, HandleClick: the map pin button on a place of the world map.
    function world.PlacePin(x, y)
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(MAP, x, y))
        C_SuperTrack.SetSuperTrackedUserWaypoint(false)
        world.Settle()
    end
    -- A click on a rare, a flight master or the map pin itself: the client follows it, the pin stays.
    function world.Follow(kind, detail) Track(kind, detail) world.Settle() end
    function world.Reach(isWaypoint) frames.Fire("NAVIGATION_DESTINATION_REACHED", isWaypoint == true) world.Settle() end
    world.Settle()
    return world
end

-- Two routes with the same first and second stop. Each prepares the client and returns the player's click that starts it.
local ROUTES = {}
-- "Route planning" with FarstriderLib: from here over the flight master at 10, 10 to the chosen place.
ROUTES["a planned route"] = function(world)
    FarstriderLib_API = { FindTrailTo = function(map, x, y)
        local function Node(nx, ny) return { getLocation = Constant({ mapId = map, isUI = true, pos = { x = nx, y = ny } }) } end
        return 1, { Node(.55, .55), Node(.1, .1), Node(x, y) }
    end }
    world.Type("50 50 Far place")
    return function() assert(world.navigation.PlanRoute(), "the route was not planned") end
end
-- The saved list with "Continue to the next saved route stop on arrival".
ROUTES["a saved list"] = function(world)
    world.points = {}
    for i, name in ipairs({ "Anvil", "Bank", "Cooking trainer" }) do
        world.points[i] = { map = MAP, x = .1 + (i - 1) * .4, y = .1 + (i - 1) * .4, name = name, list = "Weekly" }
    end
    world.Type("list")
    return function() world.window.actions[2].run(nil, world.window.rows()[1]) end
end

for _, client in ipairs({ { "Retail", false, false }, { "Retail, the Suite hears the arrival first", false, true },
    { "Forever", true, false }, { "Forever, the Suite hears the arrival first", true, true } }) do
    for name, Prepare in pairs(ROUTES) do
        local label = client[1] .. ", " .. name .. ": "
        local function New(options)
            options = options or {}
            options.pathfinding, options.autoNext = 2, true
            local world = Client(client[2], client[3], options)
            return world, Prepare(world)
        end
        local function Begin(options)
            local world, Start = New(options)
            Start()
            world.Settle()
            assert(world.At() == "0.10 0.10" and world.kind == Types.UserWaypoint, label .. "the first stop is not followed")
            return world
        end
        -- A reached stop leads to the next one, once, whatever the marker is set to follow.
        for _, options in ipairs({ {}, { trackPins = false, trackPOIs = false } }) do
            local world = Begin(options)
            local placed = world.placed
            world.Reach(true)
            Check(world.placed == placed, label .. "a point on the path to the stop counted as the stop")
            world.Reach()
            Check(world.At() == "0.50 0.50" and world.kind == Types.UserWaypoint and world.placed == placed + 1,
                label .. "the reached stop led to " .. world.At())
            -- A route can start where the player stands: he is there before the client reports what it follows now.
            local Start
            world, Start = New(options)
            world.Follow(Types.Quest, 42)
            Start()
            world.Reach()
            Check(world.At() == "0.50 0.50", label .. "a stop at the player's feet led to " .. world.At())
        end
        -- An addon can take a reached pin off the map in the same event: the planned route goes on.
        if name == "a planned route" then
            local world = Begin()
            world.OnArrival(C_Map.ClearUserWaypoint)
            world.Reach()
            Check(world.At() == "0.50 0.50", label .. "a stop whose pin an addon removed on arrival led to " .. world.At())
        end
        -- Anything else the player follows and reaches on the way leaves the stop open.
        for _, detour in ipairs({ { "a rare", Types.Vignette }, { "another flight master", Types.MapPin, PinTypes.TaxiNode },
            { "a map icon", Types.MapPin, PinTypes.AreaPOI }, { "a quest offer", Types.MapPin, PinTypes.QuestOffer },
            { "a quest", Types.Quest, 42 } }) do
            for _, options in ipairs({ {}, { trackPins = false, trackPOIs = false, trackQuests = false } }) do
                local world = Begin(options)
                world.Follow(detour[2], detour[3])
                world.Reach()
                Check(world.At() == "0.10 0.10", label .. detour[1] .. " reached on the way moved the pin to " .. world.At())
                world.Follow(Types.UserWaypoint)
                world.Reach()
                Check(world.At() == "0.50 0.50", label .. "after " .. detour[1] .. " the stop itself led to " .. world.At())
            end
        end
        -- His own pin on the world map takes the stop's place and stays, reached or not.
        local world = Begin()
        world.PlacePin(.8, .8)
        assert(world.At() == "0.80 0.80" and world.kind == Types.UserWaypoint, "\"Follow a newly placed map pin\" did not follow it")
        world.Reach()
        Check(world.At() == "0.80 0.80", label .. "the player's own reached pin became the stop at " .. world.At())
    end
end
-- A guide leads on from its own pin, whatever ended its last destination. The player's own pin stays. TomTom names no
-- target when its waypoint is reached or removed, before it names the next one.
for _, forever in ipairs({ false, true }) do
    local label, Target = forever and "Forever, guide: " or "Retail, guide: ", nil
    TomTom = { RegisterCallback = function(_, _, callback)
        Target = function(world, x, y) callback("ArrowTargetChanged", x and { MAP, x, y }) world.Settle() end
    end, UnregisterCallback = Noop }
    local function Guide()
        saved = {}
        local world = Client(forever, false, { guideTomTom = true })
        Target(world, .1, .1)
        assert(world.At() == "0.10 0.10" and world.kind == Types.UserWaypoint, label .. "the first destination is not followed")
        return world
    end
    local ends = {
        ["a reached destination"] = function(world) world.Reach() Target(world) return world end,
        ["Stop navigation"] = function(world) world.Type("stop") return world end,
        ["a focused quest"] = function(world) world.navigation.FocusQuest(42) world.Settle() return world end,
        -- The client keeps pin and tracking, the Lua state is new.
        ["a /reload"] = function(before)
            local world = Client(forever, false, { guideTomTom = true })
            world.pin, world.kind = before.pin, before.kind
            return world
        end,
    }
    for name, End in pairs(ends) do
        local world = End(Guide())
        Target(world, .5, .5)
        Check(world.At() == "0.50 0.50" and world.kind == Types.UserWaypoint, label .. "after " .. name .. " the pin is at " .. world.At())
        world = End(Guide())
        world.PlacePin(.8, .8)
        Target(world, .5, .5)
        Check(world.At() == "0.80 0.80", label .. "after " .. name .. " the guide took the player's own pin to " .. world.At())
    end
    -- Its claim ends with its pin: the player's own pin stays, also at the very same place.
    do
        local world = Guide()
        Target(world)
        world.PlacePin(.100005, .1)
        Target(world, .5, .5)
        Check(world.pin.position.x == .100005, label .. "a distinct pin within rounding tolerance was taken")
    end
    do
        local world = Guide()
        Target(world)
        world.pinHidden = true
        Target(world, .4, .4)
        Check(world.pin.position.x == .1, label .. "a guide replaced an unreadable pin")
        world.pinHidden = false
        Target(world, .5, .5)
        Check(world.pin.position.x == .5, label .. "an unreadable pin ended guide ownership")
    end
    local own = {
        ["placed after the guide's was removed"] = function(world) C_Map.ClearUserWaypoint() world.Settle() world.PlacePin(.1, .1) end,
        ["moved away and back"] = function(world) world.PlacePin(.8, .8) world.PlacePin(.1, .1) end,
        ["chosen in the Suite, then Stop navigation"] = function(world) world.Type("10 10") world.Type("stop") end,
    }
    for name, Place in pairs(own) do
        for _, cleared in ipairs({ true, false }) do
            local world = Guide()
            if cleared then Target(world) end
            Place(world)
            Target(world, .5, .5)
            Check(world.At() == "0.10 0.10", ("%sthe player's own pin, %s (target cleared: %s), went to %s"):format(label, name,
                tostring(cleared), world.At()))
        end
    end
    -- A turn-in route is the player's choice as well: its pin never becomes the guide's.
    for _, reload in ipairs({ true, false }) do
        local world = Guide()
        GetQuestUiMapID = Constant(MAP)
        C_QuestLog.IsComplete, C_QuestLog.GetDistanceSqToQuest = Constant(true), function() return 1, true end
        C_QuestLog.GetQuestsOnMap = Constant({ { questID = 42, x = .3, y = .3 } })
        assert(world.navigation.RouteQuests({ 42 }, 1) and world.At() == "0.30 0.30")
        world.Settle()
        if reload then world = ends["a /reload"](world) else world.Type("stop") end
        Target(world, .5, .5)
        Check(world.At() == "0.30 0.30", label .. "a guide took the pin of a turn-in route after " .. (reload and "a /reload" or "Stop navigation"))
    end
    for _, record in ipairs({ true, { map = MAP }, { map = MAP, x = "0.1", y = .1 } }) do
        saved = { navigation = { guidePin = record } }
        local world = Client(forever, false, { guideTomTom = true })
        world.PlacePin(.1, .1)
        Target(world, .5, .5)
        Check(world.At() == "0.10 0.10", label .. "a damaged saved record claimed the player's pin")
    end
end
TomTom = nil
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS navigation destination: only the followed stop of a route is reached")
