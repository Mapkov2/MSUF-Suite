local root = assert(arg[1])
local function loadModule(path, private)
    assert(loadfile(root .. "/" .. path))("MSUF_Suite_Nameplates", private)
end

local function noop() end
local function public(value) return value ~= "secret" end
local side = { enemy = "enemy", neutral = "enemy", friendly = "friendly", friendlyNpc = "friendly" }
local ofUnit = { enemyNpc = "enemy", neutralNpc = "neutral", friendlyPlayer = "friendly", friendlyNpc = "friendlyNpc" }
local views, styles = {}, {}
for scope, prefix in pairs(side) do
    views[scope] = { look = 1, [prefix] = true }
    styles[scope .. "Cast"] = { time = { size = 10 } }
end
local private = {
    NS = { IsSecret = function(value) return not public(value) end,
        NameplateKinds = { OfUnit = ofUnit, Side = side, Views = views }, Public = public, Client = {},
        Safety = { IsForbidden = function(frame) return frame.forbidden end }, IsCombatLocked = function() return false end,
        Dispatch = function(fn, ...) return fn(...) end },
    Suite = { Public = public }, Text = { styles = styles }, FriendlyNames = { plain = {} },
}
loadModule("MSUF_Suite_Nameplates/Modes.lua", private)
loadModule("MSUF_Suite_Nameplates/CastTime.lua", private)
local module = { castTimes = {}, pendingPlates = {} }
private.CastTime.Bind(module)
local label = { SetPoint = noop, SetJustifyH = noop, SetTextColor = noop, Hide = noop }
local cast = { CreateFontString = function() return label end }
local binding = { SetFontString = noop, SetUpdateInterval = noop, SetZeroDurationText = noop,
    SetExpiredText = noop, Disable = noop, SetFormatter = noop }
C_DurationUtil = { CreateDurationTextBinding = function() return binding end }
C_StringUtil = { CreateSecondsFormatter = function()
    return { SetMaxInterval = noop, SetDefaultAbbreviation = noop, SetMillisecondsThreshold = noop }
end }
Enum = { SecondsFormatterInterval = { Seconds = 1 }, SecondsFormatterAbbreviation = { OneLetter = 1 } }
UnitCastingDuration, UnitChannelDuration, UnitEmpoweredChannelDuration = noop, noop, noop
local uf, unit = {}, "nameplate1"
for _, kind in ipairs({ "enemyNpc", "neutralNpc", "friendlyPlayer", "friendlyNpc" }) do
    private.UnitKinds[uf] = kind
    local scope = private.PlateScope(uf)
    local prefix = private.PlatePrefix(uf)
    private.CastTime.Paint(cast, prefix, unit, uf, views[scope], scope)
    local state = assert(module.castTimes[cast])
    assert(state.timeStyle == styles[scope .. "Cast"].time, "wrong startup cast time style on " .. scope)
    private.CastTime.Paint(cast, prefix, unit, uf)
    assert(state.timeStyle == styles[scope .. "Cast"].time, "wrong direct paint style on " .. scope)
end
local reads, duration, bound = 0, {}, nil
local timer = {
    active = false, label = { Show = noop, Hide = noop },
    binding = {
        SetDuration = function(_, value)
            assert(public(value), "restricted cast duration reached the timer")
            bound = value
        end,
        Enable = noop, Disable = function() bound = nil end,
    },
}
UnitCastingDuration = function()
    reads = reads + 1
    return duration
end
private.CastTime.Refresh(timer, unit, "UNIT_SPELLCAST_START")
assert(reads == 1 and timer.active and bound == duration, "public cast did not start its timer")
duration = "secret"
private.CastTime.Refresh(timer, unit, "UNIT_SPELLCAST_DELAYED")
assert(reads == 2 and not timer.active and bound == nil, "restricted update kept the public timer")
UnitCastingDuration = noop
private.UnitKinds[uf] = nil
uf.isFriend = "secret"
private.CastTime.Paint(cast, nil, unit, uf)
assert(module.castTimes[cast].unit == nil, "recycled cast timer stayed bound without a public plate type")
local blocked = { forbidden = true }
private.UnitKinds[uf] = "enemyNpc"
private.CastTime.Paint(blocked, "enemy", unit, uf, views.enemy, "enemy")
assert(module.castTimes[blocked] == nil, "forbidden castbar acquired a timer")
print("Nameplate cast-time style: startup and direct paint for four types, recycled and forbidden plates passed")
