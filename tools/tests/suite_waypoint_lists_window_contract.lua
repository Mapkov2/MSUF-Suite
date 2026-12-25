-- An open list of saved places follows every edit made elsewhere (a Ctrl-click on a pin of the world map, /msufnav
-- save), and its buttons act on the highlighted place, never on the one that moved into its position. Both windows:
-- "Saved waypoint lists" (WaypointLists.lua) and /msufnav list (NavigationTargets.lua), with the shipped list window.
local root = assert(arg[1], "repository root required")
local F = dofile(root .. "/tools/tests/suite_inventory_tools_fixture.lua")
local MAP = 84
local failures = {}
local function Noop() end
local function Check(ok, message) if not ok then failures[#failures + 1] = message end end

local function Session(forever, window)
    local E = F.New(root, forever)
    local S, NS = E.S, E.NS
    local methods = getmetatable(E.frames[1]).__index
    for _, key in ipairs({ "SetAtlas", "SetScale", "SetFrameLevel", "EnableMouse" }) do methods[key] = Noop end
    methods.GetFrameLevel = function() return 1 end
    ---------------------------------------------------------------- the client: one map pin, the open world map
    local session = { reads = 0 }
    GameTooltip = { IsOwned = function(self, owner) return self.owner == owner end,
        Hide = function(self) self.owner = nil end }
    Enum.SuperTrackingType = { Quest = 0, UserWaypoint = 1, Corpse = 2, Scenario = 3, Content = 4, PartyMember = 5, MapPin = 6, Vignette = 7 }
    EventRegistry, hooksecurefunc = { TriggerEvent = Noop }, Noop
    IsControlKeyDown = function() return session.control == true end
    UiMapPoint = { CreateFromCoordinates = function(map, x, y) return { uiMapID = map, position = { x = x, y = y } } end }
    C_Map = { GetBestMapForUnit = function() return MAP end, CanSetUserWaypointOnMap = function() return true end,
        GetMapInfo = function() return { name = "Stormwind" } end, GetUserWaypoint = function() return session.pin end,
        GetPlayerMapPosition = function() return { x = .5, y = .5 } end,
        SetUserWaypoint = function(point) session.pin = point return true end }
    C_SuperTrack = { SetSuperTrackedUserWaypoint = Noop }
    C_AddOns = { LoadAddOn = function() return true end }
    Minimap, WorldMapFrame = S.CreateFrame("Frame"), S.CreateFrame("Frame")
    local canvas = S.CreateFrame("Frame", nil, WorldMapFrame)
    canvas.GetSize = function() return 1000, 700 end
    function WorldMapFrame:GetPinFrameLevelsManager() return self end
    function WorldMapFrame:GetValidFrameLevel() return 5 end
    function WorldMapFrame:GetMapID() return MAP end
    function WorldMapFrame:GetCanvas() return canvas end
    function WorldMapFrame:GetCanvasScale() return 1 end
    ---------------------------------------------------------------- the Suite
    NS.Safety = { IsForbidden = function() return false end, HookScript = function(frame, script, fn) frame:HookScript(script, fn) end }
    S.Dispatch = function(fn, ...) return fn(...) end
    S.BlizzardText = function(_, text) return text end
    S.Print, S.UnregisterSlash = Noop, Noop
    S.RegisterSlash = function(_, command) session.command = command end
    S.Confirm = function(_, question) session.question = question end
    local data = { points = {} }
    for i, name in ipairs({ "Anvil", "Bank", "Cooking trainer" }) do
        data.points[i] = { map = MAP, x = i / 10, y = i / 10, name = name, list = "Weekly" }
    end
    local records = { waypointLists = data, navigation = {} }
    S.CharacterData = function(id) return assert(records[id], id) end
    for _, file in ipairs({ "WaypointLists", "NavigationModel", "NavigationSources", "NavigationTargets", "NavigationMap" }) do
        E:Load("MSUF_Suite_QualityOfLife/Navigation/" .. file .. ".lua")
    end
    local navigation = S.Navigation
    local lists = E:Start("waypointLists", { superTrack = true })
    function session.GuideWhileOff()
        navigation.owner = nil
        records.navigation.guidePin = { map = MAP, x = .2, y = .2 }
        return records.navigation
    end
    local owner = { active = true, config = { mapPins = true, autoTrackPins = true, pinSize = 20 } }
    owner.context = { Event = Noop, RemoveEvent = Noop, Cancel = Noop, Ticker = Noop,
        Coalesce = function(_, _, fn) return { Request = function() fn(owner) end } end }
    owner.refresh = { Request = Noop }
    navigation.owner = owner
    navigation.RegisterCommand()
    navigation.EnableMap(owner)
    navigation.RefreshMap(owner)
    ---------------------------------------------------------------- the player
    local edit
    local Edit = S.ToolListWindow.Edit
    S.ToolListWindow.Edit = function(who, spec) edit = spec return Edit(who, spec) end
    function session.Open()
        session.window = window == "/msufnav list" and navigation.OpenPlaces() or lists:Open()
        local spec = session.window.spec
        local Rows = spec.rows
        spec.rows = function(...) session.reads = session.reads + 1 return Rows(...) end
        return session.window
    end
    function session.Choose(name)
        for _, button in ipairs(session.window.buttons) do
            if button:IsShown() and button.text:GetText():find(name, 1, true) then return button:Click() end
        end
        error(name .. " is not listed")
    end
    function session.Press(label)
        for i, action in ipairs(session.window.spec.actions) do
            if action.label == label then return session.window.actions[i]:Click() end
        end
        error("no button " .. label)
    end
    function session.Listed()
        local names = {}
        for i, button in ipairs(session.window.buttons) do
            if button:IsShown() then names[#names + 1] = session.window.filtered[i].point.name end
        end
        return table.concat(names, ", ")
    end
    function session.Highlighted()
        local row = session.window:Selected()
        return row and row.point.name or "nothing"
    end
    -- "Ctrl-click: Remove" on the place's own pin.
    function session.RemoveOnMap(name)
        for _, frame in ipairs(E.frames) do
            if frame.point and frame.point.name == name and frame:IsShown() then
                session.control = true
                frame:Click()
                session.control = nil
                return
            end
        end
        error(name .. " has no pin on the map")
    end
    function session.SaveHere(name)
        session.command("save")
        assert(edit.onSave(owner, name), "the place was not saved")
    end
    function session.At()
        return session.pin and ("%.1f"):format(session.pin.position.x) or "no pin"
    end
    return session
end

for _, forever in ipairs({ false, true }) do
    for _, window in ipairs({ "Saved waypoint lists", "/msufnav list" }) do
        local label = (forever and "Forever, " or "Retail, ") .. window .. ": "
        local function New()
            local session = Session(forever, window)
            session.Open()
            assert(session.Listed() == "Anvil, Bank, Cooking trainer", label .. "the saved places are not listed")
            session.Choose("Bank")
            session.reads = 0
            return session
        end
        if window == "Saved waypoint lists" then
            local session = New()
            local record = session.GuideWhileOff()
            session.Press("Activate waypoint")
            Check(session.At() == "0.2" and not record.guidePin, label .. "a guide still owns Bank after a manual choice with Navigation off")
        end
        -- A place above the highlighted one goes on the map: the highlight stays with its place.
        local session = New()
        session.RemoveOnMap("Anvil")
        Check(session.Listed() == "Bank, Cooking trainer", label .. "after a removal on the map it lists " .. session.Listed())
        Check(session.reads == 1, label .. "one removal on the map drew the list " .. session.reads .. " times")
        Check(session.Highlighted() == "Bank", label .. "the highlight moved from Bank to " .. session.Highlighted())
        session.Press("Activate waypoint")
        Check(session.At() == "0.2", label .. "\"Activate waypoint\" with Bank highlighted led to " .. session.At())
        session.Press("Remove waypoint")
        Check(session.question and session.question.text_arg1 == "Bank", label .. "\"Remove waypoint\" with Bank highlighted asked for "
            .. tostring(session.question and session.question.text_arg1))
        -- A removal in the list itself draws it once as well and highlights no other place.
        session.reads = 0
        session.question.callback()
        Check(session.Listed() == "Cooking trainer" and session.Highlighted() == "nothing",
            label .. "after a removal in the list it shows " .. session.Listed() .. ", highlighted " .. session.Highlighted())
        Check(session.reads == 1, label .. "one removal in the list drew it " .. session.reads .. " times")
        -- The highlighted place itself goes: the buttons have nothing to act on.
        session = New()
        session.RemoveOnMap("Bank")
        Check(session.Highlighted() == "nothing", label .. "a removed place handed the highlight to " .. session.Highlighted())
        session.Press("Activate waypoint")
        session.Press("Remove waypoint")
        Check(session.At() == "no pin" and not session.question, label .. "the buttons acted without a highlighted place")
        -- A place saved elsewhere appears.
        session = New()
        session.SaveHere("Dye shop")
        Check(session.Listed() == "Anvil, Bank, Cooking trainer, Dye shop" and session.Highlighted() == "Bank" and session.reads == 1,
            label .. "after a save elsewhere it lists " .. session.Listed())
        -- Closed, the list is not read for an edit on the map.
        session = New()
        session.window:Hide()
        session.RemoveOnMap("Anvil")
        Check(session.reads == 0, label .. "a closed list was read again")
        session.Open()
        Check(session.Listed() == "Bank, Cooking trainer", label .. "a reopened list is stale")
    end
end
assert(#failures == 0, table.concat(failures, "\n"))
print("PASS saved waypoint windows: they follow edits on the map and act on the highlighted place")
