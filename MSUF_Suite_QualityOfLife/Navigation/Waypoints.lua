local _, P = ...
local NS, S = P.NS, P.Suite

local M = {}
local COMMAND, ALIAS = "MSUFSUITEWAY", "/way"
local LINK = "msufway"
local CHAT_EVENTS = {
    "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_CHANNEL",
}

-- False once a piece is no number or a fourth value appears.
local function Add(words, text)
    local value = tonumber(text)
    if not S.Finite(value) then return false end
    words[#words + 1] = value
    return #words <= 3
end

-- A comma at the edge of a word separates numbers ("12.3, 45.6"), as does
-- one beside a period ("12.3,45.6"); one inside a plain number ("12,3 45,6")
-- is a decimal comma.
local function Coordinates(message)
    if not S.PublicText(message) then return nil end
    local words = {}
    for word in message:gmatch("%S+") do
        word = word:gsub("^,+", ""):gsub(",+$", "")
        if word:find(".", 1, true) then
            for piece in word:gmatch("[^,]+") do
                if not Add(words, piece) then return nil end
            end
        elseif word ~= "" and not Add(words, (word:gsub(",", "."))) then
            return nil
        end
    end
    if #words == 2 then return nil, words[1], words[2] end
    if #words == 3 and words[1] % 1 == 0 then return words[1], words[2], words[3] end
    return nil
end

local function Parse(message, current)
    if not S.PublicText(message) then return end
    local mapID, x, y = Coordinates(message)
    local named = S.Navigation and S.Navigation.Parse(message, current)
    if named then return named.map, named.x, named.y, named end
    if not x or x < 0 or x > 100 or y < 0 or y > 100 then return end
    return mapID or current, x / 100, y / 100
end
S.ParseSuiteWaypoint = Parse

local function Refuse()
    S.Print(S.Text("A waypoint cannot be set on this map"))
end

local function Place(message)
    if not M.active then return end
    local mapShown = WorldMapFrame:IsShown()
    local current = mapShown and WorldMapFrame:GetMapID() or C_Map.GetBestMapForUnit("player")
    local mapID, x, y, named = Parse(message, current)
    if not x then
        S.Print(S.Text("Usage: /way x y or /way mapID x y"))
        return
    end
    if not S.Finite(mapID) then return Refuse() end
    local allowed = C_Map.CanSetUserWaypointOnMap(mapID)
    if not S.Public(allowed) or allowed ~= true then return Refuse() end
    local placed = C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    if not S.Public(placed) or placed ~= true then return Refuse() end
    if named then S.Navigation.Remember(named, "manual") end
    if M.config.superTrack then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
    -- ToggleWorldMap would run the map's display-state code in this call
    -- (S.ShowPanel). In combat the waypoint is placed and the map stays shut.
    if M.config.openMap and not mapShown then S.ShowPanel("worldMap") end
end

local function MakeChatLink(command, explicitMap, x, y)
    local nx, ny = tonumber((x:gsub(",", "."))), tonumber((y:gsub(",", ".")))
    if not S.Finite(nx) or nx > 100 or not S.Finite(ny) or ny > 100 then return command end
    local mapID = explicitMap ~= "" and tonumber(explicitMap) or C_Map.GetBestMapForUnit("player")
    if not S.Finite(mapID) or mapID < 1 or mapID > 2147483647 or mapID % 1 ~= 0 then return command end
    return ("|H%s:%d %s %s|h[%s]|h"):format(LINK, mapID, x, y, command)
end

local function MapLink(command, prefix, map, x, y)
    -- A small first number can be a local coordinate followed by a numeric note.
    if prefix == "#" or tonumber(map) > 100 then return MakeChatLink(command, map, x, y) end
end

local function LocalLink(command, x, y)
    return MakeChatLink(command, "", x, y)
end

local function LinkChat(_, _, message, ...)
    message = S.PublicText(message)
    if not message or #message > 512 or not message:find("/way", 1, true) or message:find("|", 1, true) then return end
    local lineID = select(10, ...)
    if not S.Finite(lineID) or lineID <= 0 then return end
    local censored = C_ChatInfo.IsChatLineCensored(lineID)
    if not S.Public(censored) or censored ~= false then return end
    local linked = message:gsub("(%f[/%w_]/way%s+(#?)(%d+)%s+(%d+[.,]?%d*),?%s+(%d+[.,]?%d*)%f[%W])", MapLink)
    linked = linked:gsub("(%f[/%w_]/way%s+(%d+[.,]?%d*),?%s+(%d+[.,]?%d*)%f[%W])", LocalLink)
    if linked ~= message then return false, linked, ... end
end

local function ClickLink(_, _, linkData)
    if M.active and M.config.chatLinks and not NS.InCombat() then Place(S.PublicText(linkData.options)) end
end

local function SyncChat(self, enabled)
    if self.chatLinks == enabled then return end
    if enabled and not self.registeredLink then
        LinkUtil.RegisterLinkHandler(LINK, ClickLink)
        self.registeredLink = true
    end
    local apply = enabled and ChatFrameUtil.AddMessageEventFilter or ChatFrameUtil.RemoveMessageEventFilter
    for _, event in ipairs(CHAT_EVENTS) do apply(event, LinkChat) end
    self.chatLinks = enabled
end

-- /way stays with a waypoint addon (TomTom and others) whenever one owns it.
local function Register()
    M.aliased = S.SlashAliasFree(ALIAS, COMMAND, Place)
    if M.aliased then
        S.RegisterSlash(COMMAND, Place, "/msufway", ALIAS)
    else
        S.RegisterSlash(COMMAND, Place, "/msufway")
    end
end

-- An addon loaded later may register /way; it keeps the alias. Blizzard
-- loads many addons on demand: only what a new addon can have added is read.
local function AddonLoaded()
    if M.aliased and S.SlashAliasNewlyClaimed(ALIAS, COMMAND, Place) then Register() end
end

function M:Enable()
    self:Refresh()
    self.context:Event("ADDON_LOADED", AddonLoaded)
end

function M:Refresh()
    Register()
    local enabled = self.config.chatLinks == true
    if enabled or self.chatLinks then SyncChat(self, enabled) end
end

function M:Disable()
    S.UnregisterSlash(COMMAND, Place)
    if self.chatLinks then SyncChat(self, false) end
end

S.Install("waypoints", M)
