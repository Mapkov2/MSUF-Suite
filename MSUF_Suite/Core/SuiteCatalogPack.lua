local _, NS = ...
-- Packs static catalog rules into hash-free arrays once all catalog files have
-- declared and adjusted their controls (called at the end of FinalizeCatalog).
-- Zero compression; NS.RuleSchema, NS.CopyRule and every rule field stay exact.
local getmetatable, rawget, setmetatable = getmetatable, rawget, setmetatable
local pairs, ipairs, type, tostring = pairs, ipairs, type, tostring
local EMPTY_TABLE = {}

local function PackedIndex(rule, field)
    if field == "key" then return rawget(rule, 1) end
    if field == "label" then
        local label = rawget(rule, 2)
        return label ~= false and label or nil
    end
    if field == "section" then
        local sec = rawget(rule, 4)
        return sec and sec[1] or nil
    end
    if field == "sectionTitle" then
        local sec = rawget(rule, 4)
        return sec and sec[2] or nil
    end
    local extra = getmetatable(rule)._extra
    if extra then
        local index = extra[field]
        if index then return rawget(rule, index) end
    end
    return rawget(rule, 3)[field]
end

local function PackedCopy(rule, copy)
    for key, value in pairs(rawget(rule, 3)) do copy[key] = value end
    copy.key = rawget(rule, 1)
    local label = rawget(rule, 2)
    copy.label = label ~= false and label or nil
    local sec = rawget(rule, 4)
    if sec then copy.section, copy.sectionTitle = sec[1], sec[2] end
    local extra = getmetatable(rule)._extra
    if extra then
        for key, index in pairs(extra) do copy[key] = rawget(rule, index) end
    end
end

local PACKED_BASE_MT = { _packed = true, __index = PackedIndex, __copy = PackedCopy }
local SCHEMA_KEYS = {
    min = true, max = true, step = true, choices = true, maxLength = true,
    color = true, font = true, texture = true, inheritColor = true, copy = true,
    spells = true, items = true, ids = true, hidden = true, category = true,
    automation = true, profileData = true, otherClient = true, previewOnly = true,
}

local function ValueSig(value)
    local kind = type(value)
    if kind == "string" or kind == "number" or kind == "boolean" then
        return kind:sub(1, 1) .. ":" .. tostring(value)
    end
    return tostring(value)
end

local function InternReq(intern, req)
    if type(req) ~= "table" or not req.key or type(req.values) ~= "table" then return req end
    local parts = {}
    for key, value in pairs(req.values) do parts[#parts + 1] = tostring(key) .. "=" .. tostring(value) end
    table.sort(parts)
    local sig = tostring(req.key) .. "|" .. tostring(req.orKey or "") .. "|" .. table.concat(parts, ",")
    local existing = intern[sig]
    if existing then return existing end
    intern[sig] = req
    return req
end

local function InternSection(intern, sec, title)
    if sec == nil and title == nil then return false end
    local sig = tostring(sec) .. "\0" .. tostring(title)
    local existing = intern[sig]
    if existing then return existing end
    local pair = { sec, title }
    intern[sig] = pair
    return pair
end

local function FallbackDefault(value)
    local kind = type(value)
    if kind == "number" then return 0 end
    if kind == "string" then return "" end
    if kind == "boolean" then return false end
    if kind == "table" then return EMPTY_TABLE end
    return value
end

local function PackPlainRule(rule, reqIntern, secIntern, protoIntern, extraMtIntern)
    local full = NS.CopyRule(rule)
    if full.requiresChoice then full.requiresChoice = InternReq(reqIntern, full.requiresChoice) end
    local pkeys, ekeys = {}, {}
    local defInProto, defVal = false, full.default
    for key, value in pairs(full) do
        if key == "key" or key == "label" or key == "section" or key == "sectionTitle" then
            -- Stored in fixed array slots 1..4 below.
        elseif SCHEMA_KEYS[key] then
            pkeys[#pkeys + 1] = key
        elseif key == "default" and (type(value) == "boolean" or value == "" or value == 0 or value == 1 or value == 100) then
            pkeys[#pkeys + 1] = key
            defInProto = true
        else
            ekeys[#ekeys + 1] = key
        end
    end
    local dummyDef
    if not defInProto and defVal ~= nil then
        dummyDef = FallbackDefault(defVal)
        pkeys[#pkeys + 1] = "default"
    end
    table.sort(pkeys)
    table.sort(ekeys)
    local pparts = {}
    for i = 1, #pkeys do
        local key = pkeys[i]
        local value = (key == "default" and dummyDef ~= nil) and dummyDef or full[key]
        pparts[i] = key .. "=" .. ValueSig(value)
    end
    local psig = table.concat(pparts, "\0")
    local proto = protoIntern[psig]
    if not proto then
        proto = {}
        for i = 1, #pkeys do
            local key = pkeys[i]
            proto[key] = (key == "default" and dummyDef ~= nil) and dummyDef or full[key]
        end
        protoIntern[psig] = proto
    end
    local mt = PACKED_BASE_MT
    if #ekeys > 0 then
        local esig = table.concat(ekeys, "\0")
        mt = extraMtIntern[esig]
        if not mt then
            local extra = {}
            for i = 1, #ekeys do extra[ekeys[i]] = 4 + i end
            mt = { _packed = true, _extra = extra, __index = PackedIndex, __copy = PackedCopy }
            extraMtIntern[esig] = mt
        end
    end
    local secPair = InternSection(secIntern, full.section, full.sectionTitle)
    local arr = { full.key, full.label ~= nil and full.label or false, proto, secPair }
    for i = 1, #ekeys do arr[4 + i] = full[ekeys[i]] end
    return setmetatable(arr, mt), full.key
end

function NS.CompactCatalog()
    local catalog, order = NS.SuiteCatalog, NS.SuiteOrder
    local cloneBases, ctxMetaOk = {}, {}
    for i = 1, #order do
        local controls = catalog[order[i]].controls
        for j = 1, #controls do
            local rule = controls[j]
            local mt = getmetatable(rule)
            if mt and mt.__clone then
                local base = rawget(rule, 2) or rawget(rule, "_b")
                if base then cloneBases[base] = true end
            elseif mt and mt._ctxField and not mt._arr then
                if ctxMetaOk[mt] == nil then ctxMetaOk[mt] = true end
                if ctxMetaOk[mt] then
                    local field = mt._ctxField
                    for key in pairs(rule) do
                        if key ~= "key" and key ~= field and key ~= "default" then
                            ctxMetaOk[mt] = false
                            break
                        end
                    end
                end
            end
        end
    end
    for base in pairs(cloneBases) do
        local mt = getmetatable(base)
        if mt and mt._ctxField then ctxMetaOk[mt] = false end
    end
    local reqIntern, secIntern, protoIntern, extraMtIntern = {}, {}, {}, {}
    for i = 1, #order do
        local spec = catalog[order[i]]
        local controls, rules = spec.controls, spec.rules
        for j = 1, #controls do
            local rule = controls[j]
            local mt = getmetatable(rule)
            if mt and mt._ctxField and not mt._arr and ctxMetaOk[mt] then
                local default = rawget(rule, "default")
                local arr = default ~= nil and { rule.key, rawget(rule, mt._ctxField), default }
                    or { rule.key, rawget(rule, mt._ctxField) }
                setmetatable(arr, mt)
                controls[j], rules[arr[1]] = arr, arr
            elseif (not mt or (not mt._packed and not mt.__clone and not mt._ctxField)) and not cloneBases[rule] then
                local packed, key = PackPlainRule(rule, reqIntern, secIntern, protoIntern, extraMtIntern)
                controls[j], rules[key] = packed, packed
            end
        end
    end
    for mt, ok in pairs(ctxMetaOk) do
        if ok then mt._arr = true end
    end
end
