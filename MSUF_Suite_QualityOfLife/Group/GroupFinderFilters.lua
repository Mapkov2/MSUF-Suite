local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Filters = {}
P.GroupFinderFilters = Filters
local ID = "groupFinderTools"
local DIFFICULTIES = { "difficultyNormal", "difficultyHeroic", "difficultyMythic", "difficultyMythicPlus" }
-- The native filter fields this helper owns; Signature compares them.
local FLAGS = { "difficultyNormal", "difficultyHeroic", "difficultyMythic", "difficultyMythicPlus",
    "hasTank", "hasHealer", "needsTank", "needsHealer", "needsDamage", "needsMyClass" }
-- opening: the search that opens the panel, which runs before the panel shows.
local function Eligible(opening)
    local frame = LFGListFrame
    return not NS.InCombat() and (opening or frame.SearchPanel:IsVisible())
        and frame.CategorySelection.selectedCategory == GROUP_FINDER_CATEGORY_ID_DUNGEONS
        and GameRulesUtil.IsPlayerAtEffectiveMaxLevel()
end
Filters.Eligible = Eligible
local function Groups(text)
    local ids, seen = {}, {}
    for token in (text or ""):sub(1, 400):gmatch("%d+") do
        local id = tonumber(token)
        if id > 0 and id < 2147483647 and not seen[id] and #ids < 64 then
            ids[#ids + 1], seen[id] = id, true
        end
    end
    return ids, seen
end
Filters.Groups = Groups

-- The activities text with one dungeon added or removed.
function Filters.Toggle(text, id)
    local ids, seen = Groups(text)
    if seen[id] then
        for i = #ids, 1, -1 do if ids[i] == id then table.remove(ids, i) end end
    elseif #ids < 64 then
        ids[#ids + 1] = id end
    return table.concat(ids, ",")
end

local function On(value) return S.Public(value) and value == true end

-- My ticked roles that I may play, keyed TANK/HEALER/DAMAGER, and the role
-- when exactly one is ticked. Unreadable roles count as not ticked.
function Filters.Roles()
    local _, tank, healer, damage = GetLFGRoles()
    local canTank, canHeal, canDamage = C_LFGList.GetAvailableRoles()
    local roles = { TANK = On(tank) and On(canTank), HEALER = On(healer) and On(canHeal),
        DAMAGER = On(damage) and On(canDamage) }
    local single, count = nil, 0
    for role, ticked in pairs(roles) do
        if ticked then single, count = role, count + 1 end
    end
    return roles, count == 1 and single or nil
end

-- The native filter values the profile asks for.
local function Desired(c)
    local d = {}
    for index, key in ipairs(DIFFICULTIES) do d[key] = c.difficulty == 1 or c.difficulty == index + 1 end
    d.minimumRating, d.activities = c.minimumRating, Groups(c.activities)
    -- Blizzard ANDs Has tank with my own tank seat: it steps aside while I or my party bring one.
    local covers = P.GroupFinderResultData.Me().covers
    d.hasTank, d.hasHealer = c.hasTank and not covers.TANK, c.hasHealer and not covers.HEALER
    d.needsMyClass = c.needsMyClass == true
    -- Blizzard combines needsTank/Healer/Damage with AND (LFGList.lua
    -- EntryStillSatisfiesFilters), so only one role fits the search. Several
    -- ticked roles are judged on the listings (GroupFinderRules.Room).
    local _, single = Filters.Roles()
    local role = c.needsRole and single
    d.needsTank, d.needsHealer, d.needsDamage = role == "TANK", role == "HEALER", role == "DAMAGER"
    return d
end

local function Signature(d)
    local parts, ids = {}, {}
    for i, key in ipairs(FLAGS) do parts[i] = S.PublicField(d, key) == true and "1" or "0" end
    local rating, list = S.PublicField(d, "minimumRating"), S.PublicField(d, "activities")
    parts[#parts + 1] = S.Finite(rating) and rating or 0
    if type(list) == "table" then
        for _, id in ipairs(list) do if S.Finite(id) then ids[#ids + 1] = id end end
    end
    table.sort(ids)
    parts[#parts + 1] = table.concat(ids, ",")
    return table.concat(parts, ";")
end

-- Records the native filter the last search used (DoSearch hook, first show).
function Filters.Searched()
    local native = C_LFGList.GetAdvancedFilter()
    Filters.searched = S.Public(native) and type(native) == "table" and Signature(native) or nil
end

-- A failed search used no filter: whatever the profile asks for waits for the next one.
function Filters.Failed()
    Filters.searched = ""
end

-- The server-side filter the profile asks for, as one comparable string.
function Filters.Wanted(c)
    return Signature(Desired(c))
end

-- True while the profile asks for a server-side filter the last search did not use.
function Filters.Pending(c)
    return Filters.searched ~= nil and Filters.Wanted(c) ~= Filters.searched
end

function Filters.Apply(opening)
    local m = S.instances[ID]
    if not m.active or not m.config.filters or not Eligible(opening) then return false end
    local native = C_LFGList.GetAdvancedFilter()
    if not S.Public(native) or type(native) ~= "table" then return false end
    -- The API returns data, not a native frame. Preserve every field this
    -- helper does not own (playstyle and future native filter fields).
    local data = {}
    for key, value in pairs(native) do data[key] = value end
    for key, value in pairs(Desired(m.config)) do data[key] = value end
    -- The next search the player starts uses the saved filter. Running
    -- LFGListSearchPanel_DoSearch from here would taint the search panel
    -- fields Blizzard reads when it handles the results.
    C_LFGList.SaveAdvancedFilter(data)
    return true
end

-- The dungeons the panel offers, { id, name }: this season's as Blizzard's own
-- filter lists them, then the picks of the activities text it does not list (an
-- earlier season, Options, an import). They limit the search too, so none is left out.
function Filters.Dungeons(text)
    local list, listed = {}, {}
    local function Add(id, picked)
        local name = S.Finite(id) and S.PublicText((C_LFGList.GetActivityGroupInfo(id)))
        if picked and not name then name = "#" .. id end
        if name and not listed[id] then list[#list + 1], listed[id] = { id = id, name = name }, true end
    end
    local groups = C_LFGList.GetAvailableActivityGroups(GROUP_FINDER_CATEGORY_ID_DUNGEONS,
        bit.bor(Enum.LFGListFilter.CurrentSeason, Enum.LFGListFilter.PvE))
    if S.Public(groups) and type(groups) == "table" then
        for i = 1, math.min(#groups, 24) do Add(groups[i]) end
    end
    for _, id in ipairs((Groups(text))) do Add(id, true) end
    return list
end
