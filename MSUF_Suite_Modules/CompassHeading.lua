local _, private = ...
local S = private.Suite
local Heading = {}
S.CompassHeading = Heading

local DEGREES = 180 / math.pi
local FAST_INTERVAL, IDLE_INTERVAL, IDLE_TICKS = .05, .5, 10
local listeners, lastBearings, fixedListeners = {}, {}, {}
local fixedCount, idleTicks = 0, 0
local lastRead, pending, slowPending, hooksInstalled
local Tick

function Heading.Read()
    local facing = GetPlayerFacing and GetPlayerFacing()
    -- WoW's radians increase toward west, bearings increase toward east.
    if S.Finite(facing) then return (-facing * DEGREES) % 360 end
end

local function CanRest()
    if fixedCount > 0 or idleTicks < IDLE_TICKS or not GetUnitSpeed or not IsMouselooking then return false end
    local looking = IsMouselooking()
    if not S.Public(looking) or looking == true then return false end
    local speed = GetUnitSpeed("player")
    return S.Finite(speed) and speed == 0
end

local function Schedule()
    local slow = CanRest()
    slowPending = slow
    pending = S.ScheduleDataTick("compassHeading", slow and IDLE_INTERVAL or FAST_INTERVAL, Tick)
end

local function Wake()
    idleTicks = 0
    if not slowPending or not pending then return end
    pending:Cancel()
    pending, slowPending = nil, false
    if next(listeners) then pending = S.ScheduleDataTick("compassHeading", FAST_INTERVAL, Tick) end
end

local function InstallTurnHooks()
    if hooksInstalled or not hooksecurefunc then return end
    hooksInstalled = true
    if TurnLeftStart then hooksecurefunc("TurnLeftStart", Wake) end
    if TurnRightStart then hooksecurefunc("TurnRightStart", Wake) end
    if TurnOrActionStart then hooksecurefunc("TurnOrActionStart", Wake) end
    if MouselookStart then hooksecurefunc("MouselookStart", Wake) end
    if FlipCameraYaw then hooksecurefunc("FlipCameraYaw", Wake) end
end

Tick = function()
    pending, slowPending = nil, false
    local bearing = Heading.Read()
    local current = bearing or false
    if fixedCount > 0 or current ~= lastRead then
        lastRead, idleTicks = current, 0
        for owner, callback in pairs(listeners) do
            local last = lastBearings[owner]
            if last == nil or last ~= current then
                if last ~= nil then lastBearings[owner] = current end
                S.Dispatch(callback, owner, bearing)
            end
        end
    elseif idleTicks < IDLE_TICKS then
        idleTicks = idleTicks + 1
    end
    if next(listeners) and not pending then Schedule() end
end

-- A display that only needs turns can pass the bearing it has already painted.
-- Map overlays and fit-width data slots also need samples at a fixed heading.
function Heading.Watch(owner, callback, paintedBearing)
    local wasFixed = fixedListeners[owner]
    local isFixed = callback ~= nil and paintedBearing == nil
    if isFixed and not wasFixed then
        fixedListeners[owner], fixedCount = true, fixedCount + 1
    elseif not isFixed and wasFixed then
        fixedListeners[owner], fixedCount = nil, fixedCount - 1
    end
    listeners[owner] = callback
    lastBearings[owner] = paintedBearing
    if callback then
        InstallTurnHooks()
        if paintedBearing ~= lastRead then lastRead = nil end
        idleTicks = 0
        if not pending then
            Schedule()
        elseif slowPending then
            Wake()
        end
    elseif not next(listeners) then
        if pending then pending:Cancel() end
        pending, slowPending, lastRead, idleTicks = nil, false, nil, 0
    end
end
