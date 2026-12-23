local _, P = ...
local D, S, NS = P.DamageMeter, P.Suite, P.NS
local M, Public, Finite = D.M, S.Public, S.Finite
local partyUnits = { "player", "party1", "party2", "party3", "party4" }
local identities, rosterClasses, rosterGUIDs = {}, {}, {}
local changedSpecs, inspectQueue, members = {}, {}, {}
local inspectGUID, inspectPriority, inspectAfter, issuingInspect, inspectHooked = nil, nil, 0, false, false
local INSPECT_QUIET, INSPECT_TIMEOUT = 5, 10
-- Higher priority wins. A failed request gets one retry at the next lower priority.
local SWITCH, JOIN = 4, 2
local InspectNext, retriedUnavailable

local function GroupUnit(guid)
    local unit = S.PublicText(UnitTokenFromGUID(guid))
    if not unit or S.PublicText(UnitGUID(unit)) ~= guid then return end
    local member = UnitInAnyGroup(unit)
    if Public(member) and member == true then return unit end
end

local function OutsideCombat()
    return not M.inCombat and not M.inEncounter and not NS.InCombat()
end

local function ResumeSpecInspects()
    if M.autoInspectSpecs and not inspectGUID and next(inspectQueue) and OutsideCombat() then
        M.context:Coalesce(math.max(.1, inspectAfter - GetTime()), InspectNext):Request()
    end
end

local function NativeInspectBusy()
    local spells = PlayerSpellsFrame
    -- Even an old hidden token can name another player when INSPECT_READY arrives.
    local unit = InspectFrame and InspectFrame.unit
    return InspectFrame and (InspectFrame:IsShown() or not Public(unit) or unit ~= nil) or spells and spells:IsInspecting()
end

local function Requeue(guid, priority)
    if not inspectQueue[guid] then inspectQueue[guid] = priority end
end

local function Retry(guid, priority)
    if priority == SWITCH or priority == JOIN then Requeue(guid, priority - 1) end
end

-- The native Inspect buffer is shared. Give manual and other addon requests
-- priority, and discard our in-flight result if someone takes over the buffer.
local function InspectTraffic()
    if not M.autoInspectSpecs then return end
    inspectAfter = GetTime() + INSPECT_QUIET
    if issuingInspect then return end
    if inspectGUID then
        Requeue(inspectGUID, inspectPriority)
        inspectGUID = nil
        M.context:Cancel(InspectNext)
    end
    ResumeSpecInspects()
end

local function PickInspect()
    local best, token, priority = nil, nil, 0
    for guid, queued in pairs(inspectQueue) do
        if queued > priority then
            local unit = GroupUnit(guid)
            local allowed = unit and CanInspect(unit, true)
            if Public(allowed) and allowed == true then
                best, token, priority = guid, unit, queued
                if priority == SWITCH then break end
            end
        end
    end
    return best, token, priority
end

InspectNext = function()
    if inspectGUID then
        if OutsideCombat() then Retry(inspectGUID, inspectPriority) else Requeue(inspectGUID, inspectPriority) end
        inspectGUID = nil
    end
    if not M.autoInspectSpecs or not OutsideCombat() then return end
    if GetTime() < inspectAfter then ResumeSpecInspects() return end
    if NativeInspectBusy() then return end
    local guid, unit, priority = PickInspect()
    if not guid then
        if not retriedUnavailable and next(inspectQueue) then
            retriedUnavailable = true
            M.context:Coalesce(INSPECT_QUIET, InspectNext):Request()
        end
        return
    end
    retriedUnavailable = nil
    inspectQueue[guid] = nil
    inspectGUID, inspectPriority, issuingInspect = guid, priority, true
    local sent = S.Dispatch(NS.Finish, NotifyInspect, unit)
    issuingInspect = false
    if sent then
        M.context:Coalesce(INSPECT_TIMEOUT, InspectNext):Request()
    else
        inspectGUID = nil
        Retry(guid, priority)
        ResumeSpecInspects()
    end
end

local function RepaintLiveSpecs()
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.sessionID and win.meterType ~= D.THREAT then win.dirty = true end
    end
    D.RequestPaint()
end

-- Current and overall can disagree. Each session remembers its own stale
-- native icon. False means it has caught up and can paint normally.
local function SpecSnapshot(guid, icon)
    local entry = { icon = icon }
    local repaint = false
    for i = 1, M.config.windowCount do
        local win = D.windows[i]
        if win and win.shown and not win.sessionID and win.meterType ~= D.THREAT then
            local sources = win.session and win.session.combatSources
            for j = 1, D.Count(sources) do
                local source = sources[j]
                if S.PublicText(source.sourceGUID) == guid then
                    local spec = source.specIconID
                    if Finite(spec) and spec > 0 then
                        entry[win.sessionType] = icon ~= spec and spec
                        if icon ~= spec then repaint = true end
                    elseif icon > 0 then
                        repaint = true
                    elseif M.autoInspectSpecs and NS.IsSecret(spec) then
                        entry[win.sessionType], repaint = 0, true
                    end
                    break
                end
            end
        end
    end
    if icon == 0 and not entry[D.CURRENT] and not entry[D.OVERALL] then return end
    if entry[D.CURRENT] == false and entry[D.OVERALL] == false then return end
    return entry, repaint
end

-- The painter handles an unchanged stale icon directly. Newly visible
-- sessions only inherit confirmed inspect results, never a pending switch.
function D.ResolveNewSpec(entry, session, spec, valid)
    if not entry[session] and entry.icon == 0 then return spec, valid end
    if valid and spec > 0 then
        if entry[session] or entry.icon == spec then
            entry[session] = false
            return spec, true
        end
        entry[session] = spec
    end
    return entry.icon, true
end

local function SetLiveSpec(guid, icon)
    local entry, repaint = SpecSnapshot(guid, icon)
    if changedSpecs[guid] then repaint = true elseif not entry then return end
    local previous = M.remoteSpecs
    changedSpecs[guid] = entry
    members[guid] = M.autoInspectSpecs or entry and true
    M.remoteSpecs = next(changedSpecs) and changedSpecs
    if previous ~= M.remoteSpecs and not M.autoInspectSpecs then D.UpdateEvents() end
    if repaint then RepaintLiveSpecs() end
end

function D.RemoteSpecChanged(unit)
    if not M.trackRemoteSpecs then return end
    local guid = S.PublicText(UnitGUID(unit))
    local own = S.PublicText(UnitGUID("player"))
    if not guid or not own or guid == own then return end
    local member = UnitInAnyGroup(unit)
    if not Public(member) or member ~= true then return end
    if M.autoInspectSpecs then
        members[guid], inspectQueue[guid], retriedUnavailable = true, SWITCH, nil
        if not inspectGUID then M.context:Cancel(InspectNext) end
        ResumeSpecInspects()
    end
    SetLiveSpec(guid, 0)
end

local function InspectIcon(guid)
    local unit = GroupUnit(guid)
    local id = unit and C_SpecializationInfo.GetInspectSpecialization(unit)
    if Finite(id) and id > 0 then
        local icon = select(4, GetSpecializationInfoByID(id))
        if Finite(icon) and icon > 0 then return icon end
    end
end

function D.RemoteSpecReady(_, _, guid)
    if not S.PublicText(guid) then return end
    if guid ~= inspectGUID then
        -- A manual inspection can correct the meter without sending a request.
        local unit = InspectFrame and S.PublicText(InspectFrame.unit)
        if not unit or not InspectFrame:IsShown() or not OutsideCombat() or S.PublicText(UnitGUID(unit)) ~= guid then return end
        local own = S.PublicText(UnitGUID("player"))
        if not own or own == guid then return end
        local icon = InspectIcon(guid)
        if icon then
            inspectQueue[guid] = nil
            SetLiveSpec(guid, icon)
        end
        return
    end
    inspectGUID = nil
    M.context:Cancel(InspectNext)
    if not OutsideCombat() then Requeue(guid, inspectPriority) return end
    -- A new change while the request was in flight supersedes its reply.
    if not inspectQueue[guid] then
        local icon = InspectIcon(guid)
        if icon then SetLiveSpec(guid, icon) else Retry(guid, inspectPriority) end
    end
    ResumeSpecInspects()
end

function D.ClearRemoteSpecs()
    retriedUnavailable = nil
    M.trackRemoteSpecs, M.autoInspectSpecs, M.remoteSpecs, inspectGUID = nil, nil, nil, nil
    for guid in pairs(members) do
        members[guid], changedSpecs[guid], inspectQueue[guid] = nil, nil, nil
    end
    M.context:Cancel(InspectNext)
end

local function QueueNewMembers()
    local own = S.PublicText(UnitGUID("player"))
    if not own then return end
    local raid = IsInRaid()
    if not Public(raid) then return end
    local count = 4
    if raid then count = GetNumGroupMembers() end
    if not Finite(count) then return end
    for i = 1, count do
        local guid = S.PublicText(UnitGUID(raid and "raid" .. i or partyUnits[i + 1]))
        if guid and guid ~= own and not members[guid] then
            members[guid], inspectQueue[guid], retriedUnavailable = true, JOIN, nil
        end
    end
end

function D.PruneRemoteSpecs()
    if not (M.autoInspectSpecs or M.remoteSpecs) or not OutsideCombat() then return end
    if M.autoInspectSpecs and not inspectHooked then
        hooksecurefunc("NotifyInspect", InspectTraffic)
        hooksecurefunc("ClearInspectPlayer", InspectTraffic)
        inspectHooked = true
    end
    local changed = false
    for guid in pairs(members) do
        if not GroupUnit(guid) then
            if changedSpecs[guid] then changed = true end
            members[guid], changedSpecs[guid], inspectQueue[guid] = nil, nil, nil
            if inspectGUID == guid then
                inspectGUID = nil
                M.context:Cancel(InspectNext)
            end
        end
    end
    if M.autoInspectSpecs and not NS.Client.isForever then QueueNewMembers() end
    if M.remoteSpecs and not next(changedSpecs) then
        M.remoteSpecs = nil
        if not M.autoInspectSpecs then D.UpdateEvents() end
    end
    if changed then RepaintLiveSpecs() end
    ResumeSpecInspects()
end

function D.TrackRemoteSpecs(enabled)
    local automatic = enabled and M.config.inspectRemoteSpecs or false
    enabled = automatic or enabled and not NS.Client.isForever or false
    if enabled ~= M.trackRemoteSpecs or automatic ~= M.autoInspectSpecs then
        if M.trackRemoteSpecs then D.ClearRemoteSpecs() end
        M.trackRemoteSpecs, M.autoInspectSpecs = enabled, automatic
        if automatic then D.PruneRemoteSpecs() end
    end
    return enabled
end

function D.WantsGroupDetails()
    local _, kind = IsInInstance()
    return M.config.combatDetails and kind == "party"
end

function D.ClearIdentities()
    for key in pairs(identities) do identities[key] = nil end
    for key in pairs(rosterClasses) do rosterClasses[key] = nil end
    for key in pairs(rosterGUIDs) do rosterGUIDs[key] = nil end
end

-- Only a class represented by ONE current party member can bridge a secret
-- row. Spec-only uniqueness is insufficient: another same-class player may
-- first enter the native meter mid-pull. Raids and identity-restricted zones
-- stay on the ordinary plain-identity path.
local function ReadParty()
    if not D.WantsGroupDetails() then return false end
    for i = 1, #partyUnits do
        local unit = partyUnits[i]
        local guid, class = UnitGUID(unit), UnitClassBase(unit)
        if Public(guid) and type(guid) == "string" and Public(class) and type(class) == "string" then
            rosterGUIDs[guid] = class
            if rosterClasses[class] ~= nil then rosterClasses[class] = false else rosterClasses[class] = guid end
        end
    end
    return true
end

function D.SnapshotIdentities()
    if M.inCombat or NS.IsCombatLocked() then return end
    D.ClearIdentities()
    if not M.anyShown or not M.dataVisible or not ReadParty() then return end
    local session = C_DamageMeter.GetCombatSessionFromType(D.OVERALL, D.TYPE.DamageDone)
    local sources = session and session.combatSources
    for i = 1, D.Count(sources) do
        local source = sources[i]
        local guid, class, spec = source.sourceGUID, source.classFilename, source.specIconID
        -- A combat row has only its class to go by, so every source of a class counts, whatever its icon.
        if Public(class) and type(class) == "string" then
            if identities[class] ~= nil then
                identities[class] = false
            elseif Public(guid) and type(guid) == "string"
                and rosterClasses[class] == guid and rosterGUIDs[guid] == class then
                identities[class] = { guid = guid, spec = Finite(spec) and spec or nil }
            else
                identities[class] = false
            end
        end
    end
end

function D.GroupIdentity(source, win)
    -- The snapshot covers live damage sources only. A historical or healing
    -- row can refer to a departed player absent from that source set.
    if not win or win.sessionID or not D.damageTypes[win.meterType] or not M.config.combatDetails then return nil end
    local _, kind = IsInInstance()
    if kind ~= "party" then return nil end
    local class, spec = source.classFilename, source.specIconID
    if not Public(class) or type(class) ~= "string" then return nil end
    -- A creature shown with a player class is not the party member. Its ID can be secret; nil may be compared.
    local entry = source.sourceCreatureID == nil and identities[class]
    -- The spec icon is secret in combat; a readable one must still match.
    if entry and (NS.IsSecret(spec) or entry.spec == spec) then return entry.guid end
end

function D.PositionTip(frame, win, row)
    frame:ClearAllPoints()
    local anchor = (win.menuConfig or M.config).tooltipAnchor
    if anchor == 2 then frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    elseif anchor == 3 then frame:SetPoint("TOPRIGHT", win.frame, "TOPLEFT", -4, 0)
    elseif anchor == 4 then frame:SetPoint("TOPLEFT", win.frame, "TOPRIGHT", 4, 0)
    else frame:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 0, 4) end
end
