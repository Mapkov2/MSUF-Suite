local _, P = ...
local D = { present = {}, sample = "all" }
P.NameplatesAuraDraft = D
local NS, S, A = P.Suite, P.S, P.Suite.NameplateAuraColors
local Kinds = NS.NameplateKinds
-- The DoT health colors of the plate types that draw them (enemy and neutral plates), by the names the settings had
-- before every type got its own copy. A stored key is Kinds.Key(plate type, name); a function that takes a plate
-- type uses the one the Nameplates page shows when it gets none.
local NAMES = { "auraColorsEnabled", "auraColorsAll", "auraColorsNoneEnabled", "auraColorsNone",
    "auraColorsIndividual", "auraColorsData" }
local SCOPES, DOT_SCOPE = {}, {}
for _, scope in ipairs(Kinds.List) do
    if P.catalog.nameplates.rules[Kinds.Key(scope, NAMES[1])] then SCOPES[#SCOPES + 1], DOT_SCOPE[scope] = scope, true end
end
local KEYS = {}
for _, scope in ipairs(SCOPES) do
    for _, name in ipairs(NAMES) do KEYS[#KEYS + 1] = Kinds.Key(scope, name) end
end
local draft, watcher, cachedText, cachedData
local colorEpoch = 0

local function Current()
    return NS.DB, S.Config("nameplates")
end

local function Owns()
    if not draft then return false end
    local profile, config = Current()
    if profile ~= draft.profile or config ~= draft.config then return false end
    for _, key in ipairs(KEYS) do if config[key] ~= draft.base[key] then return false end end
    return true
end

-- The plate type whose DoT colors the page shows: the current type when it has DoT colors, else the first that has.
function D.Scope(scope)
    if scope then return scope end
    local workspace = P.NameplatesWorkspace
    local kind = workspace and workspace.Kind()
    return DOT_SCOPE[kind] and kind or SCOPES[1]
end

function D.Key(name, scope) return Kinds.Key(D.Scope(scope), name) end

function D.Enabled(scope)
    return DOT_SCOPE[scope] == true and D.Get(Kinds.Key(scope, "auraColorsEnabled")) == true
end

-- key: a stored key.
function D.Get(key)
    if draft and not Owns() then draft = nil end
    if draft and draft.values[key] ~= nil then return draft.values[key] end
    return P.Get("nameplates", key)
end

function D.Pending() return draft ~= nil and Owns() end

function D.Discard()
    draft = nil
    if watcher then watcher:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    if P.Suite.CombatGate then P.Suite.CombatGate.Cancel("nameplates:aura-draft") end
    P.Refresh()
end

local function Flush()
    if P.Combat() then
        if P.Suite.CombatGate and not P.Suite.IsCombatLocked() then
            if watcher then watcher:UnregisterEvent("PLAYER_REGEN_ENABLED") end
            P.Suite.CombatGate.RunOrDefer("nameplates:aura-draft", Flush)
        end
        return
    end
    local pending = draft
    if not pending then
        if watcher then watcher:UnregisterEvent("PLAYER_REGEN_ENABLED") end
        return
    end
    local valid = Owns()
    draft = nil
    if valid then P.SetMany("nameplates", pending.values) end
    if watcher then watcher:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    -- Combat may have ended after the window closed: then the menu repaints at its next open.
    S.MenuChanged()
end

function D.Set(key, value)
    if not P.Combat() then return P.Set("nameplates", key, value) end
    if not Owns() then
        local profile, config = Current()
        draft = { profile = profile, config = config, base = {}, values = {} }
        for _, field in ipairs(KEYS) do draft.base[field] = config[field] end
    end
    draft.values[key] = value
    if not watcher then
        watcher = CreateFrame("Frame")
        watcher:SetScript("OnEvent", Flush)
    end
    watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    P.Refresh()
    return true
end

function D.Spec()
    local current = A.Spec()
    if D.current ~= current then D.selected, D.current = current, current end
    if not D.selected then D.selected = current end
    return D.selected
end

function D.Rows(scope)
    local text = D.Get(D.Key("auraColorsData", scope))
    if cachedText ~= text then cachedText, cachedData = text, A.Decode(text) end
    return cachedData[D.Spec()] or {}
end

local function EditFor(spec, callback, scope)
    if not spec then return false end
    local key = D.Key("auraColorsData", scope)
    local data = A.Decode(D.Get(key))
    data[spec] = data[spec] or {}
    if callback(data[spec]) == false then return false end
    return D.Set(key, A.Encode(data))
end

function D.Edit(callback, scope) return EditFor(D.Spec(), callback, scope) end

-- A color popup can outlive a reorder or a spec selector change. Bind it
-- to an aura identity and profile epoch, never to a changing list index.
function D.BindColor(key, entry, scope)
    local dataKey = D.Key("auraColorsData", scope)
    local profile, config = Current()
    local epoch, selected, id = colorEpoch, D.Spec(), entry and entry.id
    local last = entry and entry.color or D.Get(key)
    local function Owned()
        local active, current = Current()
        return active == profile and current == config and epoch == colorEpoch
    end
    local function Find(rows)
        for _, row in ipairs(rows) do if row.id == id then return row end end
    end
    local function Get()
        if not Owned() then return last end
        if not id then return D.Get(key) end
        local row = Find(A.Decode(D.Get(dataKey))[selected] or {})
        return row and row.color or last
    end
    local function Set(hex)
        if not Owned() or Get() ~= last then return false end
        if not id then
            last = hex
            return D.Set(key, hex)
        end
        return EditFor(selected, function(rows)
            local row = Find(rows)
            if not row then return false end
            row.color, last = hex, hex
        end, scope)
    end
    return Get, Set
end

function D.Add(row, scope)
    return D.Edit(function(rows)
        for _, entry in ipairs(rows) do if entry.id == row.id then return end end
        if #rows < A.LIMIT then
            row.enabled = true
            rows[#rows + 1] = row
        end
    end, scope)
end

function D.ShowsFlameShockSetup()
    if not P.Suite.Client.isForever then return false end
    local _, class = UnitClass("player")
    return NS.Public(class) and class == "SHAMAN"
end

local FLAME_SHOCK = 8050
function D.CanTrackFlameShock(scope)
    if P.Combat() or D.Pending() or P.Get("nameplates", D.Key("look", scope)) == 2 or not D.ShowsFlameShockSetup() then return false end
    local spec = D.Spec()
    if not spec or spec ~= A.Spec() then return false end
    local rows = D.Rows(scope)
    if #rows < A.LIMIT then return true end
    for _, row in ipairs(rows) do if row.id == FLAME_SHOCK then return true end end
    return false
end

local function AddFlameRanks(row)
    local present = {}
    for _, id in ipairs(row.ids) do present[id] = true end
    for _, id in ipairs(NS.HostBridge.ForeverAuraAliases(FLAME_SHOCK) or {}) do
        if not present[id] then
            row.ids[#row.ids + 1] = id
            present[id] = true
        end
    end
end

function D.TrackFlameShock(scope)
    if not D.CanTrackFlameShock(scope) then return false end
    local spec = D.Spec()
    local data = A.Decode(D.Get(D.Key("auraColorsData", scope)))
    local rows = data[spec] or {}
    local flame, others
    for _, row in ipairs(rows) do
        if row.id == FLAME_SHOCK then
            flame = row
        elseif row.enabled ~= false then
            others = true
        end
    end
    local new = not flame
    if new then
        flame = { id = FLAME_SHOCK, ids = { FLAME_SHOCK }, color = A.DEFAULT_COLOR }
        rows[#rows + 1] = flame
    end
    AddFlameRanks(flame)
    flame.enabled = true
    data[spec] = rows
    local values = { [D.Key("auraColorsEnabled", scope)] = true, [D.Key("auraColorsData", scope)] = A.Encode(data) }
    if new and not others then values[D.Key("auraColorsNoneEnabled", scope)] = true end
    return P.SetMany("nameplates", values)
end

-- A plate type's DoT colors under the names the color preview reads (NameplateAuraColors.lua Preview).
function D.Config(scope)
    local out = {}
    for _, name in ipairs(NAMES) do out[name] = D.Get(D.Key(name, scope)) end
    return out
end

function D.Color(scope)
    if not D.Get(D.Key("auraColorsEnabled", scope)) then return nil end
    local rows = D.Rows(scope)
    if D.Spec() == A.Spec() then rows = A.Selected(rows)
    else
        local enabled = {}
        for _, row in ipairs(rows) do if row.enabled ~= false then enabled[#enabled + 1] = row end end
        rows = enabled
    end
    local present = {}
    for i, row in ipairs(rows) do
        present[row.id] = D.sample == "all" or D.sample == "partial" and i == 1
            or D.sample == "custom" and D.present[row.id] == true
    end
    return A.Preview(rows, present, D.Config(scope))
end

function D.ResetColors(scope)
    local data = A.Decode(D.Get(D.Key("auraColorsData", scope)))
    for _, row in ipairs(data[D.Spec()] or {}) do row.color = A.DEFAULT_COLOR end
    local values = { [D.Key("auraColorsAll", scope)] = "48af97", [D.Key("auraColorsNone", scope)] = "d9ab4b",
        [D.Key("auraColorsData", scope)] = A.Encode(data) }
    if not P.Combat() then return P.SetMany("nameplates", values) end
    for key, value in pairs(values) do D.Set(key, value) end
end

P.listeners[D] = function(_, domain)
    if domain ~= "profile" then return end
    draft, D.selected = nil, nil
    colorEpoch = colorEpoch + 1
    if watcher then watcher:UnregisterEvent("PLAYER_REGEN_ENABLED") end
end
