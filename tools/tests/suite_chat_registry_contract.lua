-- Chat editor registry contract (pattern v2): every catalog rule of the five
-- modules the Chat page shows is in exactly one part and group, or dropped on
-- that client with a user-facing reason; the global part stays within its
-- limits; old section ids land; geometry keys are preview-edited and every
-- one has a preview handle (ChatPreviewMeta.lua) named after a real handle id.
-- Runs Retail and Forever in one process (each catalog loads in its own
-- environment). Once Menu/EditorRegistry.lua exists, it also checks through
-- the real registry API.
-- usage: lua suite_chat_registry_contract.lua <suite root> [EditorRegistry.lua of another tree]
local root = assert(arg[1], "suite root"):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local PAGE = root .. "/MSUF_Suite_Options/Pages/Chat/"
local MODULES = { "chat", "chatComfort", "chatMessenger", "keywordAlerts", "guildChatPrivacy" }
local HOST = { ["cvar:showTimestamps"] = true, ["cvar:guildMemberNotify"] = true,
    ["skin:theme.nativeSystemChatColor"] = true, ["skin:color.blizzardYellow"] = true }
local ORDER = { size = 1, look = 2, colors = 3, text = 4, shown = 5 }
local GEOMETRY = { x = true, y = true, width = true, height = true, size = true, layer = true }
local AXES = { x = true, y = true, width = true, height = true, font = true }
local checks = 0
local function Check(value, text)
    checks = checks + 1
    assert(value, text)
end

local function ReadFile(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

-- The catalog rules of the Chat page's modules on one flavor.
local function Catalog(flavor)
    local env = setmetatable({ MSUF_NS = {}, WOW_PROJECT_ID = 1, WOW_PROJECT_MAINLINE = 1, SlashCmdList = {},
        InCombatLockdown = function() return false end }, { __index = _G })
    env._G = env
    if flavor == "Forever" then env.GameEvent = { RegisterCamelotEvents = function() end } end
    local ns, addon = {}, "MSUF_Suite"
    for _, file in ipairs(Support.TocFiles(root, addon)) do
        if file:match("%.lua$") then
            local chunk = assert(loadfile(root .. "/" .. addon .. "/" .. file))
            setfenv(chunk, env)(addon, ns)
        end
        if file == "Core/Suite.lua" then break end
    end
    Check(ns.Client and ns.Client.isForever == (flavor == "Forever"), "catalog loaded the wrong client: " .. flavor)
    local rules = {}
    for _, id in ipairs(MODULES) do
        local spec = assert(ns.SuiteCatalog[id], "catalog module missing: " .. id)
        rules[id] = {}
        for _, rule in ipairs(spec.controls) do rules[id][rule.key] = rule end
    end
    return rules, ns
end

-- The registry spec through stub registers (EditorRegistry or EditorShell).
local function Spec(flavor)
    local captured
    local P = { Suite = { Client = { isForever = flavor == "Forever" } }, ChatEditor = { adapter = {}, Install = function() end } }
    local function Capture(id, spec) captured = { id = id, spec = spec } return {} end
    P.EditorRegistry, P.EditorShell = { Register = Capture }, { Register = Capture }
    assert(loadfile(PAGE .. "ChatRegistryData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "ChatRegistry.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "ChatPreviewMeta.lua"))("MSUF_Suite_Options", P)
    Check(captured and captured.id == "chat", "the Chat registry is not registered under its catalog id")
    return captured.spec, P.ChatPreviewMeta
end

-- Rows as Menu/EditorRegistry.lua builds them (a group row with the part's
-- last group id continues that group).
local function Rows(spec)
    local index = { parts = {}, byKey = {}, owner = {} }
    local part
    for _, chunk in ipairs(spec.data) do
        for _, row in ipairs(chunk({ all = 1 }, 1)) do
            if type(row[2]) == "string" then
                part = { key = row[1], row = row, groups = {}, groupById = {} }
                index.parts[#index.parts + 1], index.byKey[part.key] = part, part
            else
                local last = part.groups[#part.groups]
                local group = last and last.id == row[1] and last
                if not group then
                    group = { id = row[1], records = {} }
                    part.groups[#part.groups + 1], part.groupById[group.id] = group, group
                end
                for i = 2, #row do
                    local record = row[i]
                    Check(record[2] == 1, "a Chat setting is not scoped ALL: " .. tostring(record[1]))
                    Check(not index.owner[record[1]], "a Chat setting is listed twice: " .. tostring(record[1]))
                    group.records[#group.records + 1] = record
                    index.owner[record[1]] = { part = part, group = group, record = record }
                end
            end
        end
    end
    return index
end

local function Resolve(key)
    if HOST[key] then return "host", key end
    local module, rule = key:match("^(%w+):(.+)$")
    if module then return module, rule end
    return "chat", key
end

-- Every rule once on this client: mapped, or dropped there with a reason.
local function Coverage(spec, index, rules, client)
    local dropped = {}
    for _, entry in ipairs(spec.dropped()) do
        Check(type(entry[2]) == "string" and #entry[2] > 10, "a Chat drop has no user-facing reason")
        for i = 3, #entry do
            for key in entry[i]:gmatch("%S+") do dropped[key] = entry end
        end
    end
    for key, entry in pairs(index.owner) do
        local module, rule = Resolve(key)
        Check(module == "host" or rules[module] and rules[module][rule], "unknown Chat registry key: " .. key)
        Check(not entry.record.client or entry.record.client == "retail" or entry.record.client == "forever", key)
    end
    local mapped = 0
    for _, id in ipairs(MODULES) do
        for key in pairs(rules[id]) do
            local full = id == "chat" and key or id .. ":" .. key
            local entry, drop = index.owner[full], dropped[full]
            local here = entry and (not entry.record.client or entry.record.client == client)
            local dropHere = drop and (not drop.client or drop.client == client)
            Check(here or dropHere, "Chat rule has no part on " .. client .. ": " .. full)
            Check(not (here and dropHere), "Chat rule is mapped and dropped on " .. client .. ": " .. full)
            if here then mapped = mapped + 1 end
        end
    end
    return mapped, dropped
end

-- All settings rows the Nameplates way: one geometry row per group, one per
-- overlay or shared control; no-control and hidden keys do not count.
local function Count(part, client, rules)
    local rows, count = {}, 0
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do
            local shown = (not record.client or record.client == client) and not record.noControl
                and not (record.hidden == true and not record.editor)
            local id, key = record[1]:match("^(%a+):(.+)$")
            local rule = (rules[id or "chat"] or {})[key or record[1]]
            local switch = record.presence and not record.gate and not record.editor and not part.row.locked
                and rule and (rule.choices and #rule.choices <= 2 or type(rule.default) == "boolean")
            if shown and not record.geometry and not record.color and not (rule and rule.color and not record.editor) and not switch then
                local id = record.editor and record.editor:find("^overlay:") and record.editor or record.control or record[1]
                if not rows[id] then rows[id], count = true, count + 1 end
            end
        end
    end
    return count
end

local function Limits(spec, index, rules, client)
    local titles = " " .. table.concat(spec.groupTitles, " ") .. " "
    Check(index.parts[1].key == spec.global and spec.global == "chat", "Whole chat is not the first part")
    for _, part in ipairs(index.parts) do
        local basics, last = 0, 0
        Check(#part.groups > 0, "empty Chat part " .. part.key)
        for _, group in ipairs(part.groups) do
            local rank = ORDER[group.id]
            Check(not rank or rank > last, "Chat group order in " .. part.key)
            Check(rank or titles:find(" " .. group.id .. " ", 1, true), "Chat group without a title: " .. group.id)
            last = rank or 99
            for _, record in ipairs(group.records) do
                if record.basics then basics = basics + 1 end
                local module, key = Resolve(record[1])
                local rule = rules[module] and rules[module][key]
                if record.geometry then
                    Check(GEOMETRY[record.geometry] and not record.basics, "bad Chat geometry key " .. record[1])
                end
                if record.geometry or record.number then
                    Check(rule and type(rule.default) == "number", "geometry or number flag on a non-number: " .. record[1])
                end
            end
        end
        Check(basics <= 8, "more than 8 Basics in Chat part " .. part.key)
        local presence = part.row.presence and index.owner[part.row.presence]
        Check(not part.row.presence or presence and presence.part == part and presence.record.presence,
            "Chat part switch is not its own presence setting: " .. part.key)
    end
    local global = Count(index.parts[1], client, rules)
    Check(global <= 25 and #index.parts[1].groups <= 4, "Whole chat is over its limits")
    return global
end

-- Every old section id of the page (topics, module cards, the coordinate
-- section, former QoL cards) and every setting's own section lands.
local function Legacy(spec, index)
    local legacy = spec.legacy()
    -- The section ids of the retired topic workspace (ChatWorkspace.lua, removed in phase 2).
    local old = { "chatMessenger_module", "preview", "suite_qualityOfLife_guildChatPrivacy_guild_privacy",
        "suite_qualityOfLife_dailyComfort_daily_comfort" }
    for id in ("chat_module window chatComfort_module look tabs sidebar bubbles input tools historyRules "
        .. "spamFilterRules text sounds highlight keywordAlerts_module idleVisibility messageVisibility "
        .. "comfortVisibility"):gmatch("%S+") do old[#old + 1] = id end
    local function Lands(id)
        local partKey, groupId = (legacy[id] or ""):match("^(%S+) (%S+)$")
        return partKey and index.byKey[partKey] and index.byKey[partKey].groupById[groupId] ~= nil
    end
    for _, id in ipairs(old) do Check(Lands(id), "old Chat section id does not land: " .. id) end
    for id in pairs(legacy) do Check(Lands(id), "Chat legacy entry does not land: " .. id) end
    for key, entry in pairs(index.owner) do
        local section = entry.record[3]
        Check(section == false or legacy[section] or section:find(":", 1, true), "Chat section without a landing: " .. key)
    end
    local hints = spec.hints()
    for key, entry in pairs(index.owner) do
        Check(not entry.record.hint or hints[entry.record.hint], "missing Chat hint on " .. key)
    end
    return old
end

-- The preview handle ids the page really creates (ui.targets keys).
local function RealHandles()
    local real = {}
    for prefix in ReadFile(PAGE .. "ChatPreviewPositions.lua"):gmatch('prefix = "(%w+)",') do real[prefix] = true end
    for index = 1, 5 do real["sidebarButton" .. index] = true end
    local links = ReadFile(PAGE .. "ChatPreviewLinks.lua")
    for key in (links:match("TOOL_KEYS = (%b{})") or ""):gmatch('"(%w+)"') do real[key] = true end
    for key in links:gmatch('Link%(ui, [^,]+, "(%w+)"%)') do real[key] = true end
    for id in ReadFile(PAGE .. "ChatPreview.lua"):gmatch('{ id = "(%w+)"') do real[id] = true end
    -- The other views (ChatPreviewExtras.lua): the messenger and one bubble per source.
    local extras = ReadFile(PAGE .. "ChatPreviewExtras.lua")
    for id in extras:gmatch('addHandle%(ui, [%w%.]+, { id = "(%w+)",') do real[id] = true end
    if extras:find('{ id = "bubble" .. source.key', 1, true) then
        for _, key in ipairs({ "Nearby", "Yell", "Party", "Raid", "Creature", "Emote" }) do real["bubble" .. key] = true end
    end
    return real
end

local function Handles(index, meta)
    local real, covered = RealHandles(), {}
    for name in pairs(real) do Check(meta.handles[name], "Chat preview handle missing from ChatPreviewMeta: " .. name) end
    for name, handle in pairs(meta.handles) do
        local part = index.byKey[handle.part]
        Check(real[name], "ChatPreviewMeta names no real preview handle: " .. name)
        Check(part and (" " .. (part.row.handles or "") .. " "):find(" " .. name .. " ", 1, true),
            "Chat preview handle is not listed on its part: " .. name)
        for _, list in ipairs({ handle.move or {}, handle.resize or {} }) do
            for axis, key in pairs(list) do
                if AXES[axis] then
                    local entry = index.owner[key]
                    Check(entry and entry.record.geometry and entry.part == part, "not a geometry key of its part: " .. key)
                    covered[key] = true
                elseif axis == "shared" or axis == "sharedFont" then
                    -- A bubble's shared width and text size belong to the Speech bubbles part (the bubbles' part).
                    local entry = index.owner[key]
                    Check(entry and entry.record.geometry and entry.part == part, "shared width: " .. key)
                    covered[key] = true
                end
            end
        end
        Check(not handle.moved or index.owner[handle.moved] and index.owner[handle.moved].record.noControl,
            "Chat moved flag has a control: " .. tostring(handle.moved))
    end
    for key, entry in pairs(index.owner) do
        Check(not entry.record.geometry or covered[key], "Chat geometry key without a preview handle: " .. key)
    end
end

-- Through the real registry once the framework is in this tree.
local function Framework(flavor, index, global, old, rules)
    local path = arg[2] or root .. "/MSUF_Suite_Options/Menu/EditorRegistry.lua"
    local file = io.open(path, "rb")
    if not file then return false end
    file:close()
    -- The framework reads the catalog (RowId: a catalog color has no row, MSUF's ::: is its entry).
    local P = { Suite = { Client = { isForever = flavor == "Forever" } }, catalog = {},
        ChatEditor = { adapter = {}, Install = function() end } }
    for id, list in pairs(rules) do P.catalog[id] = { rules = list } end
    assert(loadfile(path))("MSUF_Suite_Options", P)
    P.EditorShell = { Register = function(id, spec) return P.EditorRegistry.Register(id, spec) end }
    assert(loadfile(PAGE .. "ChatRegistryData.lua"))("MSUF_Suite_Options", P)
    assert(loadfile(PAGE .. "ChatRegistry.lua"))("MSUF_Suite_Options", P)
    local registry = assert(P.EditorRegistry.Get("chat"), "the framework did not register Chat")
    -- A part of one client only (row.client) is listed on that client only.
    local listed, here = 0, flavor == "Forever" and "forever" or "retail"
    for _, part in ipairs(index.parts) do
        if not part.row.client or part.row.client:lower() == here then listed = listed + 1 end
    end
    Check(#registry.Duplicates() == 0 and #registry.Parts() == listed, "framework Chat parts differ")
    Check(registry.Count("chat") == global, "framework Whole chat count differs")
    for _, id in ipairs(old) do
        local part, group = registry.LegacySection("suite_chat_" .. id)
        -- Guild chat privacy is a Retail-only part (row.client), so its old id has no home on Forever.
        Check(part and group or here == "forever" and id:find("guildChatPrivacy", 1, true) ~= nil,
            "framework LegacySection misses suite_chat_" .. id)
    end
    for key, entry in pairs(index.owner) do
        Check(not entry.record.geometry or registry.PreviewEdited(entry.record), "framework builds a slider for " .. key)
    end
    return true
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local client = flavor == "Forever" and "forever" or "retail"
    local rules = Catalog(flavor)
    local spec, meta = Spec(flavor)
    Check(spec.page == "suite_chat" and spec.prefix == "suite_chat_", "Chat registry page or prefix")
    local index = Rows(spec)
    local mapped = Coverage(spec, index, rules, client)
    local global = Limits(spec, index, rules, client)
    local old = Legacy(spec, index)
    Handles(index, meta)
    local real = Framework(flavor, index, global, old, rules)
    print(("Chat registry %s: %d rules mapped, %d parts, Whole chat %d rows%s"):format(
        flavor, mapped, #index.parts, global, real and ", framework checked" or ""))
end
print(("Chat registry contract: %d checks passed"):format(checks))
