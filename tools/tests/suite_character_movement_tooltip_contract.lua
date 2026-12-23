-- WoW Forever's movement speed: its texts cut the fraction off (%d), and the client hands speeds over as 32 bit floats, so a
-- 60% mount arrives as 159.99999%. Blizzard adds .5 first (Camelot/PaperDollFrame.lua, MovementSpeed_OnEnter). Real reader.
local root = assert(arg[1], "Suite root required")
local BASE = 7
local function Noop() end
local function Float(value)
    local mantissa, exponent = math.frexp(value)
    return math.ldexp(math.floor(mantissa * 2 ^ 24 + .5) / 2 ^ 24, exponent)
end

local ground, flight, swim
local function Open(forever)
    local env = setmetatable({ MSUF_NS = { Client = { Flavor = "Mainline", IsForever = forever } } }, { __index = _G })
    env._G = env
    env.issecretvalue = function() return false end
    env.InCombatLockdown, env.UnitAffectingCombat = env.issecretvalue, env.issecretvalue
    env.BASE_MOVEMENT_SPEED, env.Enum = BASE, { PowerType = { Mana = 0 } }
    env.STAT_MOVEMENT_SPEED = "Movement Speed"
    env.STAT_MOVEMENT_GROUND_TOOLTIP, env.STAT_MOVEMENT_FLIGHT_TOOLTIP, env.STAT_MOVEMENT_SWIM_TOOLTIP =
        "Run Speed: %d%%", "Flight Speed: %d%%", "Swim Speed: %d%%"
    env.GetUnitSpeed = function() return 0, Float(ground), Float(flight), Float(swim) end
    env.UnitPowerMax = function() return 0 end
    local host, NS = {}, {}
    env.MSUFSuite = host
    local function Load(path, addon, space) setfenv(assert(loadfile(root .. "/" .. path)), env)(addon, space) end
    Load("MSUF_Suite/Core/Platform.lua", "MSUF_Suite", host)
    host.Suite = {}
    Load("MSUF_Suite_CharacterPanel/Bootstrap.lua", "MSUF_Suite_CharacterPanel", NS)
    Load("MSUF_Suite_CharacterPanel/Stats.lua", "MSUF_Suite_CharacterPanel", NS)
    return function()
        local shown
        NS.Stats.General({}, function(_, label, value, _, tooltip)
            assert(not shown and label == "Movement Speed", "an unexpected row was read")
            shown = { value = value, tooltip = tooltip }
        end)
        if not shown then return end
        local lines = {}
        shown.tooltip({ AddLine = function(_, text) lines[#lines + 1] = text end, AddDoubleLine = Noop })
        return shown.value, table.concat(lines, "|")
    end
end

local Read = Open(true)
local function Check(run, fly, dive)
    ground, flight, swim = BASE * run / 100, BASE * fly / 100, BASE * dive / 100
    local value, tooltip = Read()
    assert(value == ("%.2f%%"):format(run), ("a speed of %.2f%% is shown as %s"):format(run, tostring(value)))
    local expected = ("Run Speed: %d%%"):format(run + .5) .. (fly > 0 and ("|Flight Speed: %d%%"):format(fly + .5) or "")
        .. ("|Swim Speed: %d%%"):format(dive + .5)
    assert(tooltip == expected, ("the tooltip says %s instead of %s"):format(tooltip, expected))
end
Check(160, 0, 67)
for percent = 30, 420 do Check(percent, percent + 7, percent + 3) end
-- A real fraction is rounded, not raised to the next number.
Check(104.4, 0, 66.6)
Check(104.6, 310.2, 66.4)

ground, flight, swim = 7, 7, 7
assert(Open(false)() == nil, "Retail got Forever's movement speed row")
print("Character movement speed: row and tooltip agree at every speed on Forever")
