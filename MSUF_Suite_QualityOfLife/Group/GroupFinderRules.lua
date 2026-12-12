local _, P = ...
if P.NS.Client.isForever then return end
-- The client-side listing rules of the group finder panel (A3a section 3).
-- Pure: they read plain tables, never the game. nil means unknown, and an
-- unknown value never fails a listing.
local Rules = {}
P.GroupFinderRules = Rules
local ROLES = { "TANK", "HEALER", "DAMAGER" }
Rules.ROLES = ROLES
Rules.BRINGS = {
    battleRes = { DRUID = true, DEATHKNIGHT = true, WARLOCK = true, PALADIN = true },
    bloodlust = { SHAMAN = true, MAGE = true, HUNTER = true, EVOKER = true },
}

-- true when a class in classes (class file -> count) brings kind, false when
-- the list holds every member and none does, else nil.
function Rules.Brings(classes, complete, kind)
    local bringers = Rules.BRINGS[kind]
    for class in pairs(classes) do
        if bringers[class] then return true end
    end
    if complete then return false end
end

-- Room for me. left: open seats per role, or nil while unreadable. me.size 1
-- (solo): a seat for any picked role; no picked role judges nothing. In a
-- party: every role's need fits its open seats and the seats hold everyone.
function Rules.Room(left, me)
    if not left then return nil end
    if me.size <= 1 then
        local picked
        for _, role in ipairs(ROLES) do
            if me.roles[role] then
                if left[role] > 0 then return true end
                picked = true
            end
        end
        if picked then return false end
        return nil
    end
    local open = 0
    for _, role in ipairs(ROLES) do
        if me.need[role] > left[role] then return false end
        open = open + left[role]
    end
    return open >= me.size
end

-- Whether a client-side rule the player switched on is in use.
function Rules.Active(config)
    return config.needsRole or config.battleRes or config.bloodlust
end

-- True when a known value of the listing breaks a switched-on rule. An
-- unreadable listing (data nil) always passes.
function Rules.Fails(data, config, me)
    if not data then return false end
    if config.needsRole and Rules.Room(data.left, me) == false then return true end
    for kind in pairs(Rules.BRINGS) do
        if config[kind] and not me.brings[kind] and Rules.Brings(data.classes, data.complete, kind) == false then
            return true
        end
    end
    return false
end
