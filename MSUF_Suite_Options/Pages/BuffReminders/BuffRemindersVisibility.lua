local _, P = ...
local ID = "buffReminders"
local Visibility = {}
P.ReminderVisibility = Visibility

-- The "<kind>_show*" area rules of one kind of reminder (its old section, class/personal/consumable + "Visibility")
-- that matter here: not a greyed one (its area is off for all reminders, or "Show only in dungeons and raids" is on), nor
-- one this client does not have.
local function Locations(section)
    local locations = {}
    for _, rule in ipairs(P.SectionRules(ID, section)) do
        if rule.key:find("_show", 1, true) and not rule.hidden and (not rule.enableKey or P.Get(ID, rule.enableKey))
            and not (rule.disabledBy and P.Get(ID, rule.disabledBy)) then
            locations[#locations + 1] = rule
        end
    end
    return locations
end

-- Whether the kind shows wherever All reminders show (no area of its own is off).
function Visibility.UsesGlobal(section)
    for _, rule in ipairs(Locations(section)) do if P.Get(ID, rule.key) == false then return false end end
    return true
end

function Visibility.Inherit(section)
    local values = {}
    for _, rule in ipairs(Locations(section)) do values[rule.key] = true end
    return P.SetMany(ID, values)
end
