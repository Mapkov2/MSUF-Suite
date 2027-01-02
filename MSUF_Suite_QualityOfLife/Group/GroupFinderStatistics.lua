local _, P = ...
local NS, S = P.NS, P.Suite
if NS.Client.isForever then return end
local Stats = { session = {}, applications = {}, serial = 0, counts = {} }
P.GroupFinderStatistics = Stats
local KEYS = { "applied", "invited", "accepted", "declined", "cancelled", "expired" }
local OUTCOME = { invited = "invited", inviteaccepted = "accepted", declined = "declined", declined_full = "expired",
    invitedeclined = "cancelled", declined_delisted = "expired", failed = "expired", timedout = "expired", cancelled = "cancelled" }
local function Account()
    local root = NS.RootDB
    if type(root) ~= "table" then return end
    if type(root.suiteApplications) ~= "table" then root.suiteApplications = {} end
    return root.suiteApplications
end
function Stats.Data(scope)
    if scope == 1 then return Stats.session end
    if scope == 2 then return NS.CharacterData("applications") end
    return Account()
end
local function Increment(key)
    for scope = 1, 3 do
        local data = Stats.Data(scope)
        if data then
            local old = data[key]
            data[key] = math.min(1000000000, (S.Finite(old) and math.max(0, old) or 0) + 1)
        end
    end
end
local function Identity(id)
    local result = C_LFGList.GetSearchResultInfo(id)
    if not S.Public(result) or type(result) ~= "table" then return end
    local ids = result.activityIDs
    if not S.Public(ids) or type(ids) ~= "table" or not S.Finite(ids[1]) then return end
    local info = C_LFGList.GetActivityInfoTable(ids[1])
    if not S.Public(info) or type(info) ~= "table" then return end
    local mythic = info.isMythicPlusActivity
    if not S.Public(mythic) or mythic ~= true then return end
    return S.PublicText(result.partyGUID) or tostring(id), result, info
end
-- Only an observed rejection with a public party GUID is actionable. Older
-- saved "declined" records include full groups and cannot drive this filter.
-- Result IDs are recycled independently of the party. Keep the last 128
-- rejections in their own ring, indexed only by the public party GUID.
local declines, ring, head, lastExpiry = {}, {}, 0, nil
local function Decline(guid)
    head = head % 128 + 1
    local old = ring[head]
    if old and declines[old.guid] == old then declines[old.guid] = nil end
    lastExpiry = GetTime() + 900
    local entry = { guid = guid, expires = lastExpiry }
    declines[guid], ring[head] = entry, entry
end
function Stats.ClearDeclines()
    if lastExpiry then declines, ring, head, lastExpiry = {}, {}, 0, nil end
end
function Stats.ResetReveals()
    for _, entry in pairs(declines) do entry.revealed = nil end
end
function Stats.DeclineTime()
    if not lastExpiry then return end
    local now = GetTime()
    if now < lastExpiry and next(declines) then return now end
    Stats.ClearDeclines()
end
function Stats.Declined(guid, now)
    local record = guid and declines[guid]
    if record and record.expires > now then return record end
end
local function New(id, identity)
    local oldest, oldestSerial, count
    count = 0
    for key, record in pairs(Stats.applications) do
        count = count + 1
        if not oldestSerial or record.serial < oldestSerial then oldest, oldestSerial = key, record.serial end
    end
    if count >= 128 and not Stats.applications[id] then Stats.applications[oldest] = nil end
    Stats.serial = Stats.serial + 1
    local record = { identity = identity, serial = Stats.serial }
    Stats.applications[id] = record
    return record
end
function Stats.Changed(id, status, old, config)
    if not S.Finite(id) or not S.PublicText(status) or not S.PublicText(old) or status == old then return false end
    local record = Stats.applications[id]
    if status == "applied" then
        local identity, result, info = Identity(id)
        if not identity then return false end
        if record and record.identity == identity and record.status == status then return false end
        -- A new application supersedes a rejection for this party only.
        declines[identity] = nil
        record = New(id, identity)
        record.status = status
        if not config or config.statistics then Increment("applied") end
        if config and config.history then Stats.Remember(record, result, info) end
        return true
    end
    if not record or record.status == status or record.terminal then return false end
    local key = OUTCOME[status]
    record.status = status
    if not key then return false end
    if status ~= "invited" then record.terminal = true end
    if record[key] then return false end
    record[key] = true
    if status == "declined" and old == "applied" then
        local guid = S.PublicText(S.PublicField(C_LFGList.GetSearchResultInfo(id), "partyGUID"))
        if guid and guid == record.identity then Decline(guid) end
    end
    if not config or config.statistics then Increment(key) end
    if config and config.history and record.entry then
        record.entry.outcome = status == "declined_full" and "full" or key
        Stats.Invalidate()
    end
    return true
end
local function Pending(status)
    return status == "applied" or status == "invited"
end
function Stats.Start(config)
    for id in pairs(Stats.applications) do Stats.applications[id] = nil end
    local ids = C_LFGList.GetApplications()
    if not S.Public(ids) or type(ids) ~= "table" then return end
    for i = 1, math.min(#ids, 128) do
        local id = ids[i]
        if S.Finite(id) then
            local identity = Identity(id)
            if identity then
                local _, status = C_LFGList.GetApplicationInfo(id)
                if S.PublicText(status) then
                    if Pending(status) then declines[identity] = nil end
                    local record = New(id, identity)
                    record.status = status
                    if config and config.history and Pending(status) then
                        local entry = Stats.Previous(identity)
                        if entry and Pending(entry.outcome) then record.entry = entry end
                    end
                end
            end
        end
    end
end
function Stats.Reset(scope)
    local data = Stats.Data(scope)
    if data then for _, key in ipairs(KEYS) do data[key] = nil end end
end
-- The six counts of a scope in KEYS order (the panel's cells); unreadable is 0.
function Stats.Counts(scope)
    local data, counts = Stats.Data(scope) or {}, Stats.counts
    for i, key in ipairs(KEYS) do counts[i] = S.Finite(data[key]) and math.floor(math.max(0, data[key])) or 0 end
    return counts
end

-- The saved ring keeps no player name or listing text. Only a public party GUID
-- can match a relisted row. Result IDs alone are recycled by the client.
local LIMIT, recent, store, view = 500, {}, nil, nil
local labels = { applied = "Applied", invited = "Invited", accepted = "Accepted", full = "Group full",
    declined = "Declined", cancelled = "Cancelled", expired = "Expired" }

function Stats.Invalidate()
    view = nil
    S.ToolListWindow.Refresh(Stats)
end

local paused = false
function Stats.HistoryEnabled(enabled)
    if not enabled then
        if store then
            S.ToolListWindow.Close(Stats)
            recent, store, view, paused = {}, nil, nil, true
        end
        return
    end
    if store then return end
    store = NS.CharacterData("applicationHistory")
    if store then
        if not S.Finite(store.head) or store.head < 0 or store.head > LIMIT or store.head % 1 ~= 0 then store.head = 0 end
        for i = 1, LIMIT do
            local entry = store[(store.head - i) % LIMIT + 1]
            if type(entry) == "table" and type(entry.guid) == "string" and not recent[entry.guid] then
                recent[entry.guid] = entry
            end
        end
    end
    if not paused then return end
    paused = false
    -- Statistics can keep tracking while history is paused. Only resume the original pending row.
    for _, record in pairs(Stats.applications) do
        local entry = record.entry
        if entry and (record.terminal or recent[record.identity] ~= entry
            or not Pending(entry.outcome)) then
            record.entry = nil
        end
    end
end

function Stats.Previous(guid)
    return guid and recent[guid]
end

function Stats.Remember(record, result, info)
    if not store then Stats.HistoryEnabled(true) end
    if not store then return end
    local guid = S.PublicText(result.partyGUID)
    local name = S.PublicText(info.fullName) or S.PublicText(info.shortName) or S.Text("Mythic+")
    -- Only explicit levels, never the leader's best run or an arbitrary number in a title.
    local key = S.PublicText(result.name)
    local plus = key and key:match("%+(%d%d?)%f[%D]")
    if plus and not name:find("%+%d") then name = name .. " +" .. plus end
    local nextSlot = store.head % LIMIT + 1
    local old = store[nextSlot]
    if type(old) == "table" and old.guid and recent[old.guid] == old then recent[old.guid] = nil end
    local entry = { guid = guid, at = time(), name = name, outcome = "applied" }
    store[nextSlot], store.head, record.entry = entry, nextSlot, entry
    if guid then recent[guid] = entry end
    Stats.Invalidate()
end

local function Rows()
    if view then return view end
    view = {}
    if not store then return view end
    for i = 1, LIMIT do
        local slot = (store.head - i) % LIMIT + 1
        local e = store[slot]
        if type(e) == "table" and labels[e.outcome] and type(e.name) == "string"
            and S.Finite(e.at) and e.at > 0 and e.at <= 2147483647 then
            local stamp = date("%d.%m.%Y %H:%M", e.at)
            local outcome = S.Text(labels[e.outcome])
            view[#view + 1] = { key = slot, label = stamp .. "   " .. e.name .. "   /   " .. outcome,
                detail = e.name .. "\n" .. stamp .. "   /   " .. outcome }
        end
    end
    return view
end

local function Clear()
    local current = store
    S.Confirm("suite-clear-applications", { text = S.Text("Clear this character's application history?"),
        callback = function()
            if not current or store ~= current then return end
            for i = 1, LIMIT do store[i] = nil end
            store.head, recent = 0, {}
            Stats.ClearDeclines()
            for _, record in pairs(Stats.applications) do record.entry = nil end
            Stats.Invalidate()
            if Stats.repaint then Stats.repaint() end
        end })
end

function Stats.ShowHistory()
    if not store or NS.InCombat() then return end
    S.ToolListWindow.Open(Stats, { title = "Mythic+ application history", rows = Rows,
        help = "Gold marks a previous application. Red marks a rejection in the last 15 minutes.",
        empty = "No applications recorded yet.", actions = { { label = "Clear history", run = Clear } } })
end
