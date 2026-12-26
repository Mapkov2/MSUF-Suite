local _, Private = ...
local NS = assert(_G.MSUFSuite, "MSUF_Suite is required")
local S = NS.Suite
Private.NS, Private.Suite = NS, S
S.editMode = _G.MSUF_UnitEditModeActive == true

-- Release restores only the context's own native frame and CVar changes, preserving later external edits.
local Context = {}
Context.__index = Context
-- Timers.lua adds the deferred-work methods (ctx:After, Coalesce, Ticker).
Private.Context = Context

-- Platform.lua owns secret-safe reads, translation and error isolation.
S.Public, S.Number, S.Finite = NS.Public, NS.Number, NS.Finite
S.PublicText, S.ReadText, S.Text = NS.PublicText, NS.ReadText, NS.Text
S.Dispatch, S.Finish, S.Print = NS.Dispatch, NS.Finish, NS.Print
-- Records a character collects (MSUF_Suite/Core/CharacterData.lua).
S.CharacterData = NS.CharacterData
-- Share the 150 nameplate tokens and their reverse lookup on both clients (UnitSharedDocumentation).
do
    local units, isUnit = {}, {}
    for i = 1, 150 do
        units[i] = "nameplate" .. i
        isUnit[units[i]] = true
    end
    S.NameplateUnits, S.NameplateUnit = units, isUnit
end
local Public, Dispatch, type, select = S.Public, S.Dispatch, type, select

local function Accessible(frame)
    return frame and not NS.Safety.IsForbidden(frame)
end

-- Clear each mark before dispatch so a callback can queue itself again. A failure leaves other units runnable.
-- After iteration, settle() restores failed marks once. A second failure drops the unit.
-- Only failures allocate. reset() clears pending retries.
function S.NewUnitRunner()
    local Finish = NS.Finish
    local failSets, failKeys, failValues, failCount = {}, {}, {}, 0
    -- set -> key -> true: units whose mark came back after they raised.
    local retried, retrying = {}, 0

    local function run(set, key, value, fn, a, b)
        if Dispatch(Finish, fn, a, b) then
            if retrying > 0 then
                local seen = retried[set]
                if seen and seen[key] then
                    seen[key] = nil
                    retrying = retrying - 1
                end
            end
            return
        end
        failCount = failCount + 1
        failSets[failCount], failKeys[failCount], failValues[failCount] = set, key, value
    end

    local function remark(set, key, value)
        local seen = retried[set]
        if seen and seen[key] then
            seen[key] = nil
            retrying = retrying - 1
            return
        end
        if not seen then
            seen = {}
            retried[set] = seen
        end
        seen[key] = true
        retrying = retrying + 1
        if not set[key] then set[key] = value end
    end

    local function settle()
        if failCount == 0 then return false end
        for i = 1, failCount do
            remark(failSets[i], failKeys[i], failValues[i])
            failSets[i], failKeys[i], failValues[i] = nil, nil, nil
        end
        failCount = 0
        return true
    end

    local function reset()
        for i = 1, failCount do failSets[i], failKeys[i], failValues[i] = nil, nil, nil end
        failCount, retrying = 0, 0
        for set in pairs(retried) do retried[set] = nil end
    end

    return run, settle, reset
end

------------------------------------------------------------------ CVar ownership
-- Retail and Forever both have C_CVar; its functions are looked up per call.
local CVars = C_CVar

-- Per-character recovery survives crashes and disabled module addons.
local recoveryKey, legacyKey
local function Recovery(create)
    local root = NS.RootDB
    if not root then return nil end
    if not recoveryKey then
        local name, surname = UnitName("player")
        local realm = GetRealmName()
        if not Public(name) or not Public(realm) or not name or not realm then return nil end
        local key = realm .. "/" .. name
        if NS.Client.isForever then
            if not Public(surname) or not surname or surname == "" then return nil end
            local suffix = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR .. surname
            if name:sub(-#suffix) ~= suffix then legacyKey, key = key, key .. suffix end
        end
        recoveryKey = key
    end
    if type(root.suiteRecovery) ~= "table" then
        if not create then return nil end
        root.suiteRecovery = {}
    end
    if legacyKey and not root.suiteRecovery[recoveryKey] then
        root.suiteRecovery[recoveryKey], root.suiteRecovery[legacyKey] = root.suiteRecovery[legacyKey], nil
    end
    legacyKey = nil
    local recovery = root.suiteRecovery[recoveryKey]
    if type(recovery) ~= "table" then
        if not create then return nil end
        recovery = {}
        root.suiteRecovery[recoveryKey] = recovery
    end
    return recovery
end

-- Ownership includes the always-loaded catalog and the runtime module's M.cvars.
local function OwnsCVar(id, key)
    local spec = S.catalog[id]
    if spec and spec.cvars and spec.cvars[key] then return true end
    local instance = S.instances[id]
    return instance ~= nil and instance.cvars ~= nil and instance.cvars[key] == true
end

local function RecoveryVersion(id, key)
    local spec = S.catalog[id]
    return spec and spec.cvarRecoveryVersions and spec.cvarRecoveryVersions[key]
end

local function ValidRecord(entry, id, key)
    return type(entry) == "table" and type(entry.before) == "string" and #entry.before < 64
        and type(entry.applied) == "string" and entry.version == RecoveryVersion(id, key)
end

-- The Blizzard value under a still-owned override. An external edit after
-- the Suite's write has already taken precedence over the recovery record.
function S.CVarBaseline(id, key, current)
    if not Public(current) or type(current) ~= "string" then return nil end
    local recovery = Recovery(false)
    local owned = recovery and recovery[id]
    local entry = type(owned) == "table" and owned[key]
    if ValidRecord(entry, id, key) and current == entry.applied then return entry.before end
    return current
end

-- Hands saved CVars back to their previous value. A record is dropped only
-- once it is resolved: restored, overridden by a later change, or malformed.
-- Unknown owners and unreadable values keep their record for a later attempt.
function S.RestoreSaved(id, onlyKey)
    local recovery = Recovery(false)
    local saved = recovery and recovery[id]
    if saved == nil then return end
    if type(saved) ~= "table" then
        recovery[id] = nil
    else
        for key, entry in pairs(saved) do
            if not onlyKey or key == onlyKey then
                if not ValidRecord(entry, id, key) then
                    saved[key] = nil
                elseif OwnsCVar(id, key) then
                    local current = CVars.GetCVar(key)
                    if Public(current) and type(current) == "string" then
                        local taken = S.catalog[id] and S.catalog[id].cvarTakenOver
                        if current == entry.applied and not (taken and taken(key, entry)) then CVars.SetCVar(key, entry.before) end
                        saved[key] = nil
                    end
                end
            end
        end
        if not next(saved) then recovery[id] = nil end
    end
    if not next(recovery) then NS.RootDB.suiteRecovery[recoveryKey] = nil end
end

function S.RestoreCVar(id, key)
    S.RestoreSaved(id, key)
end

-- A deliberate native setting change belongs to the player. Drop the old
-- temporary override without restoring a value from before that decision.
function S.ForgetCVar(id, key)
    if not OwnsCVar(id, key) then return false end
    local recovery = Recovery(false)
    local saved = recovery and recovery[id]
    if type(saved) == "table" then
        saved[key] = nil
        if not next(saved) then recovery[id] = nil end
        if not next(recovery) then NS.RootDB.suiteRecovery[recoveryKey] = nil end
    end
    return true
end

-- A confirmed batch the controller undoes (MSUF_Suite/Core/Suite.lua,
-- SetMany) gives the module its records back as they were before the batch,
-- so an override keeps the Blizzard value from before it.
function S.CVarRecords(id)
    local recovery = Recovery(false)
    local saved = recovery and recovery[id]
    return NS.CopyValue(type(saved) == "table" and saved or {})
end

function S.SetCVarRecords(id, records)
    local recovery = Recovery(next(records) ~= nil)
    if not recovery then return end
    recovery[id] = next(records) and NS.CopyValue(records) or nil
    if not next(recovery) then NS.RootDB.suiteRecovery[recoveryKey] = nil end
end

function S.CommitCVar(id, key, value)
    if NS.InCombat() or not OwnsCVar(id, key) then return false end
    local current = CVars.GetCVar(key)
    if not Public(current) or type(current) ~= "string" then return false end
    if not Public(value) or type(value) ~= "string" then return false end
    S.ForgetCVar(id, key)
    if current ~= value then CVars.SetCVar(key, value) end
    local applied = CVars.GetCVar(key)
    return Public(applied) and applied == value
end

-- Sets a CVar the module declared. The first value seen is kept as the one
-- to restore; adoptCurrent remembers a later external edit before reapplying.
function Context:CVar(key, value, adoptCurrent)
    if not OwnsCVar(self.id, key) then return false end
    local current = CVars.GetCVar(key)
    if not Public(current) or current == nil then return false end
    local recovery = Recovery(true)
    if not recovery then return false end
    value = tostring(value)
    local owned = recovery[self.id]
    if type(owned) ~= "table" then
        owned = {}
        recovery[self.id] = owned
    end
    local record = owned[key]
    if not ValidRecord(record, self.id, key) then
        record = { before = current, version = RecoveryVersion(self.id, key) }
        owned[key] = record
    end
    if adoptCurrent then record.before = current end
    record.applied = value
    if current ~= value then CVars.SetCVar(key, value) end
    local applied = CVars.GetCVar(key)
    if Public(applied) and type(applied) == "string" then record.applied = applied end
    return true
end

------------------------------------------------------------------ contexts
function S.NewContext(id)
    return setmetatable({ id = id, properties = {}, points = {}, callbacks = {}, combatEvents = {} },
        Context)
end

function Context:Skin()
    return NS.Skin.Acquire(self.id)
end

-- Single-value getter/setter pairs such as GetScale/SetScale.
local function SetOwnedProperty(self, frame, getter, setter, value)
    if not Accessible(frame) or type(frame[getter]) ~= "function" or type(frame[setter]) ~= "function" then
        return false
    end
    local current = frame[getter](frame)
    if not Public(current) then return false end
    local properties = self.properties[frame]
    if not properties then
        properties = {}
        self.properties[frame] = properties
    end
    local record = properties[setter]
    if not record then
        record = { getter = getter, before = current }
        properties[setter] = record
    end
    if current == value then
        record.applied = current
    else
        frame[setter](frame, value)
        local applied = frame[getter](frame)
        record.applied = Public(applied) and applied or value
    end
    return true
end

-- Protected frames refuse these writes in combat; the module applies again
-- after it.
function Context:Property(frame, getter, setter, value)
    if NS.IsCombatLocked() then
        S.Queue(self.id)
        return
    end
    SetOwnedProperty(self, frame, getter, setter, value)
end

local function Unprotected(frame)
    if not Accessible(frame) then return false end
    local protected = frame:IsProtected()
    return Public(protected) and protected == false
end

-- Explicit ownership for native frames that remain unprotected in combat.
-- Other modules keep the ordinary deferred Property/Anchor entry points.
function Context:UnprotectedProperty(frame, getter, setter, value)
    if NS.IsCombatLocked() and not Unprotected(frame) then return false end
    return SetOwnedProperty(self, frame, getter, setter, value)
end

function Context:Scale(frame, value) self:Property(frame, "GetScale", "SetScale", value) end
function Context:Alpha(frame, value) self:Property(frame, "GetAlpha", "SetAlpha", value) end
-- Leaves a later foreign change alone: only our applied value is undone.
function Context:RestoreProperty(frame, setter)
    local properties = self.properties[frame]
    local record = properties and properties[setter]
    if not record then return end
    if Accessible(frame) then
        local current = frame[record.getter](frame)
        if Public(current) and current == record.applied then frame[setter](frame, record.before) end
    end
    properties[setter] = nil
    if not next(properties) then self.properties[frame] = nil end
end

local tupleBefore, tupleWanted = { n = 0 }, { n = 0 }
local function FillTuple(dest, ...)
    local n, old = select("#", ...), dest.n or 0
    dest.n = n
    for i = 1, n do dest[i] = select(i, ...) end
    for i = n + 1, old do dest[i] = nil end
    return dest
end
local function CopyTuple(dest, src)
    local n, old = src.n, dest.n or 0
    dest.n = n
    for i = 1, n do dest[i] = src[i] end
    for i = n + 1, old do dest[i] = nil end
    return dest
end
local function SameTuple(a, b)
    if a.n ~= b.n then return false end
    for i = 1, a.n do
        if not Public(a[i]) or not Public(b[i]) or a[i] ~= b[i] then return false end
    end
    return true
end
-- Font triples and texture coordinates are cold configuration, never sampled
-- from action/cooldown events. Preserve foreign changes when releasing ownership.
function Context:Tuple(frame, getter, setter, ...)
    if NS.IsCombatLocked() then
        S.Queue(self.id)
        return
    end
    if not Accessible(frame) or type(frame[getter]) ~= "function" or type(frame[setter]) ~= "function" then
        return
    end
    local before = FillTuple(tupleBefore, frame[getter](frame))
    for i = 1, before.n do
        if not Public(before[i]) then return end
    end
    local wanted = FillTuple(tupleWanted, ...)
    self.tuples = self.tuples or {}
    local values = self.tuples[frame]
    if not values then
        values = {}
        self.tuples[frame] = values
    end
    local record = values[setter]
    if not record then
        record = { getter = getter, before = CopyTuple({}, before) }
        values[setter] = record
    end
    local applied = before
    if not SameTuple(before, wanted) then
        frame[setter](frame, unpack(wanted, 1, wanted.n))
        applied = FillTuple(tupleBefore, frame[getter](frame))
    end
    record.applied = CopyTuple(record.applied or {}, applied)
end
function Context:TextColor(frame, r, g, b, a)
    if not NS.IsCombatLocked() then return self:Tuple(frame, "GetTextColor", "SetTextColor", r, g, b, a) end
    local values = self.tuples and self.tuples[frame]
    local record = values and values.SetTextColor
    if not record or not Accessible(frame) then return end
    frame:SetTextColor(r, g, b, a)
    local applied = record.applied
    applied[1], applied[2], applied[3], applied[4] = r, g, b, a
end
function Context:RestoreTuple(frame, setter)
    local values = self.tuples and self.tuples[frame]
    local record = values and values[setter]
    if not record then return end
    if Accessible(frame) and SameTuple(FillTuple(tupleBefore, frame[record.getter](frame)), record.applied) then
        frame[setter](frame, unpack(record.before, 1, record.before.n))
    end
    values[setter] = nil
    if not next(values) then self.tuples[frame] = nil end
end

-- Adopts a foreign change of one owned tuple value as the value to restore:
-- when value `index` of the tuple differs from the one this context applied
-- (for example Blizzard's chat menu resizing a font we set), `current`
-- replaces the saved original. Returns true and the saved original values,
-- or false while this context does not own the tuple.
function Context:UpdateTupleBefore(frame, setter, index, current, explicit)
    local values = self.tuples and self.tuples[frame]
    local record = values and values[setter]
    if not record then return false end
    local before, applied = record.before, record.applied
    -- A saved pre-reload baseline can equal the current override.
    if applied and Public(current) and Public(applied[index]) and (explicit or current ~= applied[index]) then
        before[index] = current
    end
    return true, unpack(before, 1, before.n)
end

-- Hides a native control without Hide(), so Blizzard's own show logic keeps
-- working and the control returns exactly as it was.
function Context:HideControl(frame, hidden)
    if not frame then return end
    if hidden then
        self:Alpha(frame, 0)
        self:Property(frame, "IsMouseEnabled", "EnableMouse", false)
    else
        self:RestoreProperty(frame, "SetAlpha")
        self:RestoreProperty(frame, "EnableMouse")
    end
end

------------------------------------------------------------------ muted native frames
-- Keep Blizzard alerts and banners under a shown, transparent host scaled
-- down to remove hit area and anchor spacing. Hide() or a hidden parent would
-- run OnHide (pool release or banner queue) in addon code and taint it.
-- Only move unprotected frames without changing visibility, optionally from one parent.
local MUTE_SCALE = .001
local muteHost

local function MuteHost()
    if not muteHost then
        muteHost = S.CreateFrame("Frame", nil, UIParent)
        -- Covers UIParent: an anchor Blizzard sets on the parent of a muted frame keeps its place after the unmute.
        muteHost:SetAllPoints()
        muteHost:SetAlpha(0)
        muteHost:SetScale(MUTE_SCALE)
        muteHost:EnableMouse(false)
    end
    return muteHost
end

local function KeepsVisibility(frame, parent)
    return frame:IsVisible() == (frame:IsShown() and parent:IsVisible())
end

function Context:Mute(frame, fromParent)
    if not Unprotected(frame) then return false end
    local host, parent = MuteHost(), frame:GetParent()
    if not Public(parent) or not parent then return false end
    if parent == host then return not fromParent or (self.muted and self.muted[frame] ~= nil) end
    if (fromParent and parent ~= fromParent) or not KeepsVisibility(frame, host) then return false end
    self.muted = self.muted or {}
    self.muted[frame] = { parent = parent, strata = frame:GetFrameStrata(), level = frame:GetFrameLevel() }
    frame:SetParent(host)
    if not fromParent then return true end
    local actual = frame:GetParent()
    return Public(actual) and actual == host
end

-- Gives a muted frame its parent back. When Blizzard moved it already, or
-- the move would change its visibility, it stays: Blizzard sets the parent
-- of its pooled frames again when it shows them.
function Context:Unmute(frame)
    local saved = self.muted and self.muted[frame]
    if not saved then return end
    local parent = saved.parent
    self.muted[frame] = nil
    local current = Unprotected(frame) and frame:GetParent()
    if Public(current) and current == muteHost and KeepsVisibility(frame, parent) then
        frame:SetParent(parent)
        frame:SetFrameStrata(saved.strata)
        frame:SetFrameLevel(saved.level)
    end
end

-- HideControl for a native frame that is not protected: its alpha and mouse
-- are not restricted, so this applies in combat too.
function Context:HideUnprotected(frame, hidden)
    if not Unprotected(frame) then return end
    if hidden then
        SetOwnedProperty(self, frame, "GetAlpha", "SetAlpha", 0)
        SetOwnedProperty(self, frame, "IsMouseEnabled", "EnableMouse", false)
    else
        self:RestoreProperty(frame, "SetAlpha")
        self:RestoreProperty(frame, "EnableMouse")
    end
end

local function PublicAnchor(point, relative, relativePoint, x, y)
    return Public(point) and Public(relative) and Public(relativePoint) and Public(x) and Public(y)
end

local function SetOwnedAnchor(self, frame, point, relative, relativePoint, x, y)
    if not Accessible(frame) or not frame.GetNumPoints then return end
    -- A temporary whisper edit box can expose secret anchor data in instances.
    local count = frame:GetNumPoints()
    if not S.Number(count) then return end
    local record = self.points[frame]
    local before = not record and {}
    local same
    for i = 1, count do
        local nativePoint, nativeRelative, nativeEdge, nativeX, nativeY = frame:GetPoint(i)
        if not PublicAnchor(nativePoint, nativeRelative, nativeEdge, nativeX, nativeY) then return end
        if before then
            before[i] = { nativePoint, nativeRelative, nativeEdge, nativeX, nativeY }
        end
        if count == 1 and PublicAnchor(point, relative, relativePoint, x, y) then
            same = nativePoint == point and nativeRelative == relative and nativeEdge == relativePoint
                and nativeX == x and nativeY == y
        end
    end
    if before then
        record = { before = before }
        self.points[frame] = record
    end
    if same then
        record.point, record.relative, record.relativePoint, record.x, record.y = point, relative, relativePoint, x, y
        return
    end
    frame:ClearAllPoints()
    frame:SetPoint(point, relative, relativePoint, x, y)
    local actualPoint, actualRelative, actualRelativePoint, actualX, actualY = frame:GetPoint(1)
    if PublicAnchor(actualPoint, actualRelative, actualRelativePoint, actualX, actualY) then
        record.point, record.x, record.y = actualPoint, actualX, actualY
        record.relative, record.relativePoint = actualRelative, actualRelativePoint
    end
end

function Context:Anchor(frame, point, relative, relativePoint, x, y)
    if NS.IsCombatLocked() then
        S.Queue(self.id)
        return
    end
    SetOwnedAnchor(self, frame, point, relative, relativePoint, x, y)
end

function Context:UnprotectedAnchor(frame, point, relative, relativePoint, x, y)
    if NS.IsCombatLocked() and not Unprotected(frame) then return false end
    SetOwnedAnchor(self, frame, point, relative, relativePoint, x, y)
    return true
end

function Context:Position(frame, point, x, y)
    self:Anchor(frame, point, UIParent, point, x, y)
end

function Context:RestorePoints(frame)
    local record = self.points[frame]
    if not record or not Accessible(frame) then return end
    local count = frame:GetNumPoints()
    if not S.Number(count) then return end
    if count == 1 then
        local point, relative, relativePoint, x, y = frame:GetPoint(1)
        if not PublicAnchor(point, relative, relativePoint, x, y) then return end
        if point == record.point and relative == record.relative and relativePoint == record.relativePoint
            and x == record.x and y == record.y then
            frame:ClearAllPoints()
            for i = 1, #record.before do frame:SetPoint(unpack(record.before[i], 1, 5)) end
        end
    end
    self.points[frame] = nil
end

------------------------------------------------------------------ events
-- Geometry modules re-apply after combat instead of moving frames in it.
local function DeferGeometry(ctx, event)
    if ctx.combatEvents[event] or not NS.IsCombatLocked() then return false end
    S.Queue(ctx.id)
    return true
end

-- The client is the error boundary for the single callback. Use Dispatch
-- where other work must continue after a raise (runners, Release, data ticks).
-- A plain call keeps RouteEvent in the error stack.
local function RouteEvent(frame, event, ...)
    local module = frame.module
    if not module.active then return end
    if event == "ADDON_LOADED" and module.addons and not module.addons[(...)] then return end
    if module.geometry and DeferGeometry(frame.context, event) then return end
    local callback = frame.callbacks[event]
    if callback then callback(module, event, ...) end
end

-- A direct frame skips RouteEvent's filters. Its single callback is the
-- error boundary. A fixed script owns the whole frame and checks activity
-- itself. Keep dynamic callbacks on DirectEvent (including diagnostics).
local function DirectEvent(frame, event, ...)
    local module = frame.module
    if not module.active then return end
    local callback = frame.callbacks[event]
    if callback then callback(module, event, ...) end
end

local function RoutingFrame(ctx, onEvent)
    local frame = S.CreateFrame("Frame")
    frame.context = ctx
    -- The context keeps this table for its lifetime (Release empties it).
    frame.callbacks = ctx.callbacks
    -- Install owns this instance for the context's lifetime.
    local module = S.instances[ctx.id]
    frame.module = module
    local handler = onEvent
    if not handler then
        handler = (module and (module.geometry or module.addons)) and RouteEvent or DirectEvent
    end
    frame.onEvent = handler
    frame:SetScript("OnEvent", handler)
    return frame
end

-- One RegisterUnitEvent filters at most Constants.UnitEventConstants
-- .MAX_UNIT_TOKENS_IN_EVENT (4) units, and a second call on the same frame
-- replaces the first filter. A longer unit list therefore gets one extra
-- routing frame per further chunk of four.
local UNITS_PER_FRAME = 4

local function RegisterUnitList(ctx, event, units)
    for first = 1, #units, UNITS_PER_FRAME do
        local chunk = (first - 1) / UNITS_PER_FRAME
        local frame = ctx.frame
        if chunk > 0 then
            ctx.unitFrames = ctx.unitFrames or {}
            frame = ctx.unitFrames[chunk] or RoutingFrame(ctx, ctx.unitScript)
            ctx.unitFrames[chunk] = frame
        end
        frame:RegisterUnitEvent(event, unpack(units, first, math.min(#units, first + UNITS_PER_FRAME - 1)))
    end
end

-- callback(module, event, ...). options.inCombat (or true) bypasses
-- geometry deferral. unit accepts one token or a list. options.direct
-- reserves the direct frame for unfiltered combat events. With single,
-- callback(frame, event, ...) is its only script for the context lifetime.
-- A unitScript owns only overflow frames with one shared handler. It must
-- check activity and accept either the module or the frame as first argument.
function Context:Event(event, callback, options, unit)
    if not NS.Client.SupportsEvent(event) then return end
    if type(callback) == "table" then callback = callback:EventFunction() end
    local inCombat, direct = options, false
    if options and options ~= true then inCombat, direct = options.inCombat, options.direct == true end
    local registered = self.callbacks[event]
    if direct and (not inCombat or unit ~= nil or event == "ADDON_LOADED") then error("a direct event needs inCombat, no unit") end
    if direct and options.single then
        local fast = self.directFrame
        if not fast then
            assert(not registered, "event already routed")
            fast = RoutingFrame(self, callback)
            self.directFrame, self.directEvents, self.singleEvent = fast, {}, event
        elseif self.singleEvent ~= event or fast.onEvent ~= callback then
            error("fixed event binding changed")
        end
        if not registered then
            self.directEvents[event], self.combatEvents[event], self.callbacks[event] = true, true, callback
            fast:RegisterEvent(event)
        end
        return
    end
    if self.singleEvent and (direct or self.singleEvent == event) then error("fixed event binding changed") end
    local frame = self.frame
    if not frame then
        frame = RoutingFrame(self)
        self.frame = frame
    elseif frame.onEvent ~= RouteEvent then
        local module = frame.module
        if (module and (module.geometry or module.addons))
            or (self.unitScript and (registered == self.unitScript or (unit and type(unit) == "table"))
                and (not inCombat or options == true or callback ~= self.unitScript or options.unitScript ~= callback)) then
            self.unitScript = nil
            frame.onEvent = RouteEvent
            frame:SetScript("OnEvent", RouteEvent)
            if self.unitFrames then
                for _, unitFrame in ipairs(self.unitFrames) do
                    if unitFrame.onEvent ~= RouteEvent then
                        unitFrame.onEvent = RouteEvent
                        unitFrame:SetScript("OnEvent", RouteEvent)
                    end
                end
            end
        end
    end
    self.combatEvents[event] = inCombat or nil
    self.callbacks[event] = callback
    if registered then return end
    if direct then
        if not self.directFrame then self.directFrame, self.directEvents = RoutingFrame(self, DirectEvent), {} end
        self.directEvents[event] = true
        self.directFrame:RegisterEvent(event)
    elseif unit and type(unit) == "table" then
        if not self.unitFrames and frame.onEvent == DirectEvent then
            self.unitScript = inCombat and options ~= true and options.unitScript == callback and callback or nil
        end
        RegisterUnitList(self, event, unit)
    elseif unit and frame.RegisterUnitEvent then
        frame:RegisterUnitEvent(event, unit)
    else
        frame:RegisterEvent(event)
    end
end

function Context:RemoveEvent(event)
    if self.callbacks[event] == nil then return end
    self.callbacks[event] = nil
    self.combatEvents[event] = nil
    local directEvents = self.directEvents
    if directEvents and directEvents[event] then
        directEvents[event] = nil
        self.directFrame:UnregisterEvent(event)
        return
    end
    if self.frame then self.frame:UnregisterEvent(event) end
    if self.unitFrames then
        for _, frame in ipairs(self.unitFrames) do frame:UnregisterEvent(event) end
    end
end

-- EventRegistry callbacks. callback(module).
function Context:Callback(event, callback)
    self.registryCallbacks = self.registryCallbacks or {}
    if self.registryCallbacks[event] then return true end
    local id = self.id
    local function Invoke()
        local module = S.instances[id]
        if not module.active then return end
        if module.geometry and NS.IsCombatLocked() then
            S.Queue(id)
            return
        end
        callback(module)
    end
    self.registryCallbacks[event] = Invoke
    EventRegistry:RegisterCallback(event, Invoke, self)
    return true
end

function Context:RemoveCallback(event)
    local callbacks = self.registryCallbacks
    if not callbacks or not callbacks[event] then return end
    EventRegistry:UnregisterCallback(event, self)
    callbacks[event] = nil
end

------------------------------------------------------------------ release
local function ReleaseEvents(self)
    if self.frame then self.frame:UnregisterAllEvents() end
    if self.directFrame then
        self.directFrame:UnregisterAllEvents()
        for key in pairs(self.directEvents) do self.directEvents[key] = nil end
    end
    if self.unitFrames then
        for _, frame in ipairs(self.unitFrames) do frame:UnregisterAllEvents() end
    end
    for key in pairs(self.callbacks) do self.callbacks[key] = nil end
    for key in pairs(self.combatEvents) do self.combatEvents[key] = nil end
    if self.registryCallbacks then
        for event in pairs(self.registryCallbacks) do self:RemoveCallback(event) end
    end
end
-- Undoes everything this context changed: native frame state, events, the
-- skin client and saved CVars. Every record (one tuple or property setter,
-- one frame's anchor points) is restored on its own through
-- Dispatch: a restore that raises is reported, every other record is still
-- restored and the CVars are always handed back. A record is dropped once
-- its restore finished, so one whose native setter raised stays for the
-- next release.
function Context:Release()
    -- Pending timers (Timers.lua) go first: nothing deferred runs after this.
    if self.timers then Dispatch(Context.CancelTimers, self) end
    if self.tuples then
        for frame, values in pairs(self.tuples) do
            for setter in pairs(values) do Dispatch(Context.RestoreTuple, self, frame, setter) end
        end
    end
    Dispatch(ReleaseEvents, self)
    for frame, properties in pairs(self.properties) do
        for setter in pairs(properties) do Dispatch(Context.RestoreProperty, self, frame, setter) end
    end
    for frame in pairs(self.points) do Dispatch(Context.RestorePoints, self, frame) end
    if self.muted then
        for frame in pairs(self.muted) do Dispatch(Context.Unmute, self, frame) end
    end
    Dispatch(NS.Skin.Release, self.id)
    S.RestoreSaved(self.id)
end
local function NoopRefresh() end
function S.Install(id, module)
    assert(S.catalog[id] and not S.instances[id], "Invalid suite module")
    -- Event-only modules keep their registrations when an active profile is reapplied.
    module.Refresh = module.Refresh or NoopRefresh
    module.id = id
    S.instances[id] = module
end
