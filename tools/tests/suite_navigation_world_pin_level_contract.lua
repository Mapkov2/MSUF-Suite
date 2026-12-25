-- Saved places on the world map lie on Blizzard's map art, not under it.
-- Every layer of the world map has its own frame level from 2000 up. One of
-- the lowest is as large as the map and carries the art of all explored areas,
-- so a pin at the canvas's level can only be seen where nothing is explored.
local root = assert(arg[1], "suite root required")

local methods = {}
-- The client's rule: a child starts one level above its parent, SetFrameLevel is absolute.
local function Frame(parent, level)
    return setmetatable({ parent = parent, level = level or (parent and parent.level + 1 or 0), shown = true,
        scripts = {}, width = 0, height = 0, levelWrites = 0 }, { __index = methods })
end
for _, name in ipairs({ "SetAllPoints", "RegisterForClicks", "SetAtlas", "SetScale", "EnableMouse" }) do
    methods[name] = function() end
end
function methods:CreateTexture() return Frame(self) end
function methods:SetScript(key, fn) self.scripts[key] = fn end
function methods:HookScript(key, fn)
    local before = self.scripts[key]
    self.scripts[key] = function(...)
        if before then before(...) end
        fn(...)
    end
end
function methods:SetShown(shown)
    if self.shown == shown then return end
    self.shown = shown
    local script = self.scripts[shown and "OnShow" or "OnHide"]
    if script then script(self) end
end
function methods:Show() self:SetShown(true) end
function methods:Hide() self:SetShown(false) end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function methods:SetPoint(...) self.anchor = { ... } end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:GetSize() return self.width, self.height end
function methods:GetFrameLevel() return self.level end
function methods:SetFrameLevel(level)
    self.level = level
    self.levelWrites = self.levelWrites + 1
end

-- WorldMapMixin:AddStandardDataProviders stacks the layers in this order on Retail 12.2 and
-- WoW Forever 1.60; MapCanvasPinFrameLevelsManagerMixin puts each one above the last.
local LAYERS = { "WOW_LABS_AREA", "MAP_EXPLORATION", "PLUNDERSTORM_CIRCLE", "EVENT_OVERLAY", "GARRISON_PLOT", "FOG_OF_WAR",
    "QUEST_BLOB", "SCENARIO_BLOB", "MAP_HIGHLIGHT", "DEBUG", "DIG_SITE", "DUNGEON_ENTRANCE", "DELVE_ENTRANCE", "FLIGHT_POINT",
    "NEIGHBORHOOD_MAP_OBJECTS", "INVASION", "PET_TAMER", "SELECTABLE_GRAVEYARD", "DRAGONRIDING_RACE", "AREA_POI", "GOSSIP",
    "MAP_LINK", "ENCOUNTER", "CONTRIBUTION_COLLECTOR", "VIGNETTE", "QUEST_OFFER", "SCENARIO", "BONUS_OBJECTIVE", "WORLD_QUEST",
    "AREA_POI_EVENT", "QUEST_PING", "TRACKED_CONTENT", "ACTIVE_QUEST", "SUPER_TRACKED_CONTENT", "SUPER_TRACKED_QUEST",
    "VEHICLE_BELOW_GROUP_MEMBER", "BATTLEFIELD_FLAG", "WAYPOINT_LOCATION", "GROUP_MEMBER", "VEHICLE_ABOVE_GROUP_MEMBER",
    "CORPSE", "AREA_POI_BANNER" }
local RANGES = { DEBUG = 4, VIGNETTE = 200, QUEST_OFFER = 100, WORLD_QUEST = 500, ACTIVE_QUEST = 35 }
local COVERS_THE_MAP = { "MAP_EXPLORATION", "FOG_OF_WAR", "QUEST_BLOB", "SCENARIO_BLOB", "MAP_HIGHLIGHT" }
local STAYS_ON_TOP = { "VIGNETTE", "QUEST_OFFER", "WORLD_QUEST", "ACTIVE_QUEST", "WAYPOINT_LOCATION", "GROUP_MEMBER", "CORPSE" }

local function Manager()
    local manager, levels, top = {}, { PIN_FRAME_LEVEL_DEFAULT = 2000 }, 2000
    for _, layer in ipairs(LAYERS) do
        levels["PIN_FRAME_LEVEL_" .. layer] = top + 1
        top = top + (RANGES[layer] or 1)
    end
    function manager:GetValidFrameLevel(kind) return levels[kind] or levels.PIN_FRAME_LEVEL_DEFAULT end
    return manager
end

hooksecurefunc = function(target, name, hook)
    if type(target) ~= "table" then return end
    local before = target[name]
    target[name] = function(...)
        before(...)
        hook(...)
    end
end
EventRegistry = { TriggerEvent = function() end }
C_AddOns = { LoadAddOn = function() return true end }
C_Minimap = { GetViewRadius = function() return 200 end }
C_CVar = { GetCVarBool = function() return false end }
IsControlKeyDown = function() return false end
IsMouselooking = function() return false end

local function Client(name, isForever)
    local currentMap, places, created = 37, {}, {}
    UIParent = Frame()
    Minimap = Frame(UIParent, 2)
    Minimap:SetSize(180, 180)
    WorldMapFrame = Frame(UIParent, 3)
    WorldMapFrame.shown = false
    local manager, canvas = Manager(), Frame(Frame(WorldMapFrame))
    canvas:SetSize(1002, 668)
    function WorldMapFrame:GetCanvas() return canvas end
    function WorldMapFrame:GetMapID() return currentMap end
    function WorldMapFrame:GetCanvasScale() return 1 end
    function WorldMapFrame:GetPinFrameLevelsManager() return manager end
    function WorldMapFrame:OnMapChanged() end
    function WorldMapFrame:OnCanvasScaleChanged() end
    function WorldMapFrame:OnCanvasSizeChanged() end
    C_Map = { GetBestMapForUnit = function() return 37 end, GetPlayerMapPosition = function() return { x = .5, y = .5 } end,
        GetMapWorldSize = function() return 3000, 2000 end }

    local Suite = { Public = function() return true end, Finite = function(value) return type(value) == "number" end,
        PublicText = function(value) return type(value) == "string" and value or nil end, Text = function(text) return text end,
        CreateFrame = function(_, _, parent)
            local frame = Frame(parent)
            created[#created + 1] = frame
            return frame
        end,
        CreateTexture = function(parent) return Frame(parent) end, WaypointPoints = function() return places end }
    local private = { Suite = Suite, NS = { Client = { isForever = isForever }, InCombat = function() return false end,
        Safety = { IsForbidden = function() return false end, HookScript = function(frame, key, fn) frame:HookScript(key, fn) end } } }
    for _, file in ipairs({ "NavigationModel", "NavigationTargets", "NavigationMap" }) do
        assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Navigation/" .. file .. ".lua"))("MSUF_Suite_QualityOfLife", private)
    end
    local navigation = private.Navigation
    local owner = { active = true, config = { mapPins = true, minimapPins = true, minimapPlacement = false, pinSize = 20 } }
    owner.context = { Event = function() end, RemoveEvent = function() end, Cancel = function() end, Ticker = function() end,
        Coalesce = function(_, _, fn) return { Request = function() fn(owner) end } end }
    navigation.owner = owner

    local function Shown(parent)
        local pins = {}
        for _, frame in ipairs(created) do
            if frame.parent == parent and frame.point and frame:IsVisible() then pins[#pins + 1] = frame end
        end
        return pins
    end
    local function Check(count, moment)
        local pins = Shown(canvas)
        assert(#pins == count, ("%s: %d saved places have a pin %s, expected %d"):format(name, #pins, moment, count))
        for _, pin in ipairs(pins) do
            for _, layer in ipairs(COVERS_THE_MAP) do
                local level = manager:GetValidFrameLevel("PIN_FRAME_LEVEL_" .. layer)
                assert(pin:GetFrameLevel() > level, ("%s: a saved place lies under the map's %s layer %s (level %d, layer %d)"):format(
                    name, layer, moment, pin:GetFrameLevel(), level))
            end
            for _, layer in ipairs(STAYS_ON_TOP) do
                assert(pin:GetFrameLevel() < manager:GetValidFrameLevel("PIN_FRAME_LEVEL_" .. layer),
                    ("%s: a saved place covers Blizzard's %s pins %s"):format(name, layer, moment))
            end
        end
        return pins
    end

    places[1] = { map = 37, x = .5, y = .5, name = "Goldshire", list = "My places" }
    places[2] = { map = 37, x = .4, y = .6, name = "Mine", list = "My places" }
    places[3] = { map = 84, x = .5, y = .5, name = "Bank", list = "My places" }
    navigation.EnableMap(owner)
    navigation.RefreshMap(owner)
    WorldMapFrame:Show()
    local first = Check(2, "on the opened map")
    GameTooltip = { owner = first[2], IsOwned = function(self, pin) return self.owner == pin end,
        Hide = function(self) self.owner = nil end }

    -- The level belongs to the pin: zooming and turning the page move pins and never write it again.
    local writes = first[1].levelWrites + first[2].levelWrites
    WorldMapFrame:OnCanvasScaleChanged()
    currentMap = 84
    WorldMapFrame:OnMapChanged()
    assert(not GameTooltip.owner, name .. ": released pin kept its tooltip")
    assert(Check(1, "on another map")[1] == first[1], name .. ": the next map did not reuse the pin")
    currentMap = 37
    WorldMapFrame:OnMapChanged()
    Check(2, "back on the first map")
    assert(first[1].levelWrites + first[2].levelWrites == writes, name .. ": refreshing the map wrote the pins' frame level again")

    -- The minimap has no such layers; its pins keep the level right above it.
    local mini = Shown(Minimap)
    assert(#mini > 0, name .. ": no saved place on the minimap")
    for _, pin in ipairs(mini) do
        assert(pin:GetFrameLevel() < 100, name .. ": a minimap pin took a world map level")
    end
end

Client("Retail", false)
Client("WoW Forever", true)
print("Suite saved places above the world map art passed")
