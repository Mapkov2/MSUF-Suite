local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Rules, Filters = P.GroupFinderRules, P.GroupFinderFilters
-- What the panel reads from the game: each listing once, kept by result ID
-- until new results arrive, and my party once per roster or role change.
local Data = { cache = {} }
P.GroupFinderResultData = Data
local ROLES, UNREADABLE = Rules.ROLES, {}

local function Count(value)
    return S.Finite(value) and value >= 0 and value or nil
end

-- Class file -> member count from the per-role class lists, and whether they
-- hold every member (members without a role are not in them).
local function Classes(counts, members)
    local classes, total = {}, 0
    local byRole = S.PublicField(counts, "classesByRole")
    if type(byRole) ~= "table" then return classes, false end
    for _, role in ipairs(ROLES) do
        local list = S.PublicField(byRole, role)
        if type(list) == "table" then
            for class, number in pairs(list) do
                local n = S.PublicText(class) and Count(number)
                if n then classes[class], total = (classes[class] or 0) + n, total + n end
            end
        end
    end
    return classes, members ~= nil and total == members
end

local function Left(counts)
    local left = {}
    for _, role in ipairs(ROLES) do
        left[role] = Count(S.PublicField(counts, role .. "_REMAINING"))
        if not left[role] then return nil end
    end
    return left
end

local function Read(id, historyOnly, ageNow)
    local info = C_LFGList.GetSearchResultInfo(id)
    if not S.Public(info) or type(info) ~= "table" then return UNREADABLE end
    local delisted = info.isDelisted
    local data = { guid = S.PublicText(info.partyGUID), listed = S.Public(delisted) and delisted == false }
    if ageNow then
        local age = Count(info.age)
        data.listedAt = age and ageNow - age or false
    end
    if historyOnly then return data end
    data.score = Count(S.PublicField(info, "leaderOverallDungeonScore"))
    local counts = C_LFGList.GetSearchResultMemberCounts(id)
    if S.Public(counts) and type(counts) == "table" then
        data.left = Left(counts)
        data.classes, data.complete = Classes(counts, Count(S.PublicField(info, "numMembers")))
    else
        data.classes, data.complete = {}, false
    end
    return data
end

-- The listing's readable values, or nil when it cannot be read.
function Data.Read(id, historyOnly, ageNow)
    if not S.Finite(id) then return nil end
    local data = Data.cache[id]
    if not data or data ~= UNREADABLE and (not historyOnly and not data.classes or ageNow and data.listedAt == nil) then
        data = Read(id, historyOnly, ageNow)
        Data.cache[id] = data
    end
    if data ~= UNREADABLE then return data end
end

function Data.Drop(id)
    if S.Finite(id) then Data.cache[id] = nil end
end

function Data.Clear()
    Data.cache = {}
end

local function Member(me, unit, single, classes)
    local _, class = UnitClass(unit)
    class = S.PublicText(class)
    if class then classes[class] = 1 end
    local role = S.PublicText(UnitGroupRolesAssigned(unit))
    if unit == "player" and (not role or role == "NONE") then role = single end
    if role and me.need[role] then me.need[role] = me.need[role] + 1 end
end

-- My side of the room and party rules: group size, ticked roles, the seats my
-- party needs per assigned role, what it already brings and which seat it
-- covers (solo: a ticked role; in a party: an assigned one).
function Data.Me()
    if Data.me then return Data.me end
    local size = GetNumGroupMembers(LE_PARTY_CATEGORY_HOME)
    size = S.Finite(size) and math.max(size, 1) or 1
    local roles, single = Filters.Roles()
    local me, classes = { size = size, roles = roles, need = { TANK = 0, HEALER = 0, DAMAGER = 0 }, brings = {}, covers = {} }, {}
    Member(me, "player", single, classes)
    for i = 1, math.min(size - 1, 4) do Member(me, "party" .. i, nil, classes) end
    for kind in pairs(Rules.BRINGS) do me.brings[kind] = Rules.Brings(classes, true, kind) == true end
    for _, role in ipairs(ROLES) do me.covers[role] = me.need[role] > 0 or size == 1 and roles[role] end
    Data.me = me
    return me
end
