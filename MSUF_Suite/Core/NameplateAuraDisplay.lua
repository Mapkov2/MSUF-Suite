local _, NS = ...
-- Settings shared by the options, preview and the tracked aura containers.
-- The built-in nameplate rows are used unless a tracked row requests exclusions.
local Display = { MAX_ICONS = 40, LIST_BYTES = 2048 }
NS.NameplateAuraDisplay = Display
local Public, floor, min, max = NS.Public, math.floor, math.min, math.max

-- Spell lists are client data: Retail and WoW Forever have different auras.
-- Every list is stored once per client under its own key, so a profile
-- imported on the other client keeps the list it arrived with, shows its own
-- list there and returns unchanged.
Display.Clients = {
    { id = "Retail", client = "retail", label = "Retail" },
    { id = "Forever", client = "forever", label = "WoW Forever" },
}
Display.Client = NS.Client.isForever and "Forever" or "Retail"

-- Every plate type owns its aura rows and its aura appearance (NameplateKinds.lua names the stored keys: the
-- scope's id sits in the row keys, auraNeutralCustom1Size, its key in front of the appearance keys, neutralAuraFont).
-- side: the plates' side, which decides the default aura type, the Blizzard rows and the target-only Dots source.
Display.Scopes = {
    { key = "enemy", id = "Enemy", label = "Enemy", side = "enemy", helpful = false },
    { key = "neutral", id = "Neutral", label = "Neutral", side = "enemy", helpful = false },
    { key = "friendly", id = "Friendly", label = "Friendly", side = "friendly", helpful = true },
    { key = "friendlyNpc", id = "FriendlyNpc", label = "Friendly NPC", side = "friendly", helpful = true },
}
Display.NativeRows = {
    { key = "buff", id = "Buff", label = "Buffs", kind = "native", element = "Buffs", native = "Buffs",
        frame = "BuffListFrame" },
    { key = "debuff", id = "Debuff", label = "Debuffs", kind = "native", element = "Auras", native = "Debuffs",
        frame = "DebuffListFrame" },
    { key = "control", id = "Control", label = "Control effects", kind = "native", element = "ControlAura", native = "Control",
        frame = "CrowdControlListFrame", playerFrame = "LossOfControlFrame" },
}
Display.Containers = {
    { key = "custom1", id = "Custom1", label = "Custom 1", kind = "custom", list = "Spells", y = 74, element = "CustomOne" },
    { key = "custom2", id = "Custom2", label = "Custom 2", kind = "custom", list = "Spells", y = 102, element = "CustomTwo" },
    { key = "custom3", id = "Custom3", label = "Custom 3", kind = "custom", list = "Spells", y = 130, element = "CustomThree" },
    { key = "dots", id = "Dots", label = "Dots on target", kind = "dots", list = "IDs", y = 46, element = "Tracked" },
}
-- The Blizzard visibility switches of each plate type; a row without a switch there is not offered for the type.
Display.NativeGroups = { enemy = { "enemyNpc", "enemyPlayer" }, neutral = { "enemyNpc" },
    friendly = { "friendlyPlayer" }, friendlyNpc = { "friendlyNpc" } }
Display.NativeShared = { "auraScaleMode", "auraScalePercent", "auraDebuffPadding", "personalAuras" }
Display.ClickthroughChoices = { "Same as all auras", "On", "Off" }

function Display.Clickthrough(choice, fallback)
    if Public(choice) then
        if choice == 2 then return true end
        if choice == 3 then return false end
    end
    return fallback == true
end

function Display.NativeSetting(group, kind)
    if group == "friendlyNpc" then return kind == "Debuffs" and "friendlyNpcDebuffs" or nil end
    return group and group .. kind
end

function Display.NativeShown(config, group, kind)
    local style = NS.NameplateStyle
    local key = Display.NativeSetting(group, kind)
    if not key then return false end
    local original = config.look == 2
    if group == "friendlyNpc" then
        local mode = config[key]
        if not original and (mode == 2 or mode == 3) then return mode == 2 end
        return style.NativeToggle("nameplateShowDebuffsOnFriendly", false)
    end
    local mode = group .. "AuraMode"
    if not original and config[mode] == 2 then return config[key] == true end
    return style.NativeBit(style.AuraCVar[group], style.AuraBits[kind], true)
end

-- The stored key of a setting every plate type has its own copy of (NameplateKinds.lua).
local function Own(scope, name)
    return NS.NameplateKinds.Key(scope.key, name)
end
Display.Own = Own

function Display.PersonalAuras()
    return NS.NameplateStyle.NativeToggle("nameplateShowAllPersonalAuras", false)
end

Display.Tools = {
    native = { "layout", "style" },
    custom = { "setup", "layout", "ordering", "filters", "whitelist", "style" },
}
Display.Tools.dots = Display.Tools.custom
Display.NativeFields = { layout = { "Scale", "Layer", "Anchor", "Growth", "PerRow", "Gap" }, style = { "Alpha", "Clickthrough" } }
Display.ToolLabels = { setup = "Setup", layout = "Layout", ordering = "Ordering", filters = "Filters",
    whitelist = "Whitelist", style = "Style" }
-- The settings of each tool, in control order. A container lacks the fields
-- its kind does not have (Name on Dots, Source on Custom, Filter off a lane).
Display.ToolFields = {
    setup = { "Visible", "Name", "Type", "Display", "Source", "HideDuplicates", "Missing", "MissingAlpha" },
    layout = { "Anchor", "Growth", "Max", "Size", "HeightPercent", "PerRow", "Gap", "Layer" },
    ordering = { "Sort", "Order" },
    filters = { "OnlyMine", "HidePermanent", "MaxDuration" },
    whitelist = {},
    style = { "IconSkin", "Pandemic", "Zoom", "Alpha", "Tooltip", "Clickthrough", "Padding", "Dispel",
        "StackText", "StackPoint", "StackSize", "StackX", "StackY", "TimeText", "TimePoint", "TimeSize", "TimeX", "TimeY",
        "TimeDecimals", "Swipe", "SwipeDirection",
        "DurationBar", "DurationBarDisplay", "DurationBarHeight", "DurationBarPosition", "DurationBarDirection", "DurationBarColor" },
}
Display.Types = { "Buffs", "Debuffs" }
Display.Displays = { "Fixed slots", "Only active auras" }
Display.Sources = { "DoTs selected for health colors", "Custom aura IDs" }
Display.Sorts = { "Blizzard priority", "Expiration time", "Name", "Application order", "Important first" }
Display.Orders = { "Normal", "Reversed" }
Display.Growth = { "Right then up", "Left then up", "Right then down", "Left then down" }
-- The common appearance of a plate type's tracked containers, by the names the settings had before every type got its own
-- copy: the plate type's stored key is Display.Own(scope, name), and its look (Display.Plan) holds the value under the name.
Display.AppearanceKeys = { "auraFont", "auraTextOutline",
    "auraTextRendering", "auraTextShadow", "auraTextShadowOpacity", "auraTextShadowDistance",
    "auraTimeText", "auraTimeSize", "auraTimePoint", "auraTimeX",
    "auraTimeY", "auraStackText", "auraStackSize", "auraStackPoint", "auraStackX", "auraStackY", "auraSwipe",
    "auraSwipeAlpha", "auraDispelHighlight", "auraEnrageHighlight", "auraPandemicHighlight", "auraHighlightSize" }
Display.ColorKeys = { "auraTimeColor", "auraStackColor", "auraPandemicColor" }
-- What a plate type's look holds besides its appearance, and the settings of every plate type together.
Display.OwnKeys = { "look", "auraSunder", "auraClickthrough", "auraColorsData" }
Display.SharedKeys = { "enemy", "friendly", "personalAuras", "auraScaleMode", "auraScalePercent", "nativeSize" }
-- The Blizzard rows whose style is part of the look's signature.
local STYLED_ROWS, STYLED_FIELDS = { "buff", "debuff" }, { "Scale", "Layer", "Alpha" }

-- Blizzard's maxDuration candidate filter also rejects duration 0, so an
-- unreachable finite ceiling hides permanent auras and keeps every timed one.
local MAX_FINITE_DURATION = 2147483647
local SUNDER = { 7386, 7405, 8380, 11596, 11597, 25225, 47467 }
-- The container point that sits on each health bar anchor (outside the
-- bar) and the direction a lane keeps its distance in.
local ATTACH = { TOPLEFT = { "BOTTOMLEFT", 0, 1 }, TOP = { "BOTTOM", 0, 1 }, TOPRIGHT = { "BOTTOMRIGHT", 0, 1 },
    LEFT = { "RIGHT", -1, 0 }, CENTER = { "CENTER", 0, 0 }, RIGHT = { "LEFT", 1, 0 },
    BOTTOMLEFT = { "TOPLEFT", 0, -1 }, BOTTOM = { "TOP", 0, -1 }, BOTTOMRIGHT = { "TOPRIGHT", 0, -1 } }

function Display.Prefix(scope, container)
    return "aura" .. scope.id .. container.id
end

-- Compile the native row once per settings view. The default has no button work.
-- x/y are measured in icon widths from Blizzard's first slot (bottom corner).
function Display.NativeLayout(config, key, row)
    local anchor, gap, stride = config[key .. "Anchor"] or 1, config[key .. "Gap"] or 0, config[key .. "PerRow"] or 0
    local buff = row.key == "buff"
    local growth = config[key .. "Growth"] or (buff and 2 or 1)
    if anchor == 1 and gap == 0 and stride == 0 and growth == (buff and 2 or 1) then return end
    local left, down = growth == 2 or growth == 4, growth >= 3
    local x, y = 0, 0
    if anchor > 1 then
        x = (buff and 1 or 0) - (left and 1 or 0)
        y = (row.key == "debuff" and 0 or .5) - (anchor <= 4 and 0 or anchor <= 7 and .5 or 1)
    end
    return { anchor = NS.AnchorPoints[anchor - 1], x = x, y = y, dx = left and -1 or 1, dy = down and -1 or 1,
        stride = stride > 0 and stride or nil, gap = gap, point = buff and "BOTTOMRIGHT" or "BOTTOMLEFT",
        adjust = x ~= 0 or y ~= 0 or gap ~= 0 or stride > 0 or left ~= buff or down }
end

-- An empty user label leaves the caller's own localized title in place.
function Display.CustomName(config, key)
    local name = config[key]
    if type(name) == "string" and name ~= "" then return name end
end

-- Cold-built switches used by refresh and preview. Native aura rows have their own visibility.
local visibleKeys = { all = {} }
for _, scope in ipairs(Display.Scopes) do
    local keys = {}
    visibleKeys[scope.key] = keys
    for _, container in ipairs(Display.Containers) do
        local key = Display.Prefix(scope, container) .. "Visible"
        keys[#keys + 1], visibleKeys.all[#visibleKeys.all + 1] = key, key
    end
end

function Display.Active(config, kind)
    for _, key in ipairs(visibleKeys[kind or "all"]) do
        if config[key] == true then return true end
    end
    return false
end

-- The key of a container's spell list on one client (default: this client).
function Display.ListKey(scope, container, clientId)
    return Display.Prefix(scope, container) .. container.list .. (clientId or Display.Client)
end

function Display.Scope(key)
    for _, scope in ipairs(Display.Scopes) do
        if scope.key == key then return scope end
    end
end

function Display.Container(key)
    for _, row in ipairs(Display.NativeRows) do
        if row.key == key then return row end
    end
    for _, container in ipairs(Display.Containers) do
        if container.key == key then return container end
    end
end

-- The scope and container of a preview handle id ("enemy.Tracked").
function Display.Element(id)
    local side, element = tostring(id):match("^(%a+)%.(%a+)$")
    local scope = side and Display.Scope(side)
    if not scope then return end
    for _, container in ipairs(Display.Containers) do
        if container.element == element then return scope, container end
    end
end

function Display.NativeElement(element)
    for _, row in ipairs(Display.NativeRows) do
        if row.element == element then return row end
    end
end

function Display.VisibilityKeys(scope, lane)
    local switches = {}
    for _, group in ipairs(Display.NativeGroups[scope.key]) do
        switches[#switches + 1] = Display.NativeSetting(group, lane.native)
    end
    return switches
end

-- The catalog keys one tool edits, in control order. own: only the
-- container's own controls, without visibility and shared appearance.
function Display.ToolKeys(scope, container, tool, own)
    local keys, rules = {}, NS.SuiteCatalog.nameplates.rules
    local prefix = Display.Prefix(scope, container)
    local function Add(list)
        for _, key in ipairs(list) do
            if rules[key] then keys[#keys + 1] = key end
        end
    end
    local fields = container.kind == "native" and Display.NativeFields or Display.ToolFields
    for _, field in ipairs(fields[tool] or {}) do Add({ prefix .. field }) end
    if own then return keys end
    if container.kind == "native" and tool == "layout" then
        Add(Display.VisibilityKeys(scope, container))
    elseif tool == "whitelist" and container.kind == "dots" and not scope.helpful then
        Add({ prefix .. "Source", Own(scope, "auraSunder") })
    end
    return keys
end

local function ID(value)
    if not Public(value) or type(value) ~= "number" or value < 1 or value >= 2147483648
        or value ~= floor(value) then return end
    return value
end

function Display.IDs(text, limit)
    local list, set = {}, {}
    if not Public(text) or type(text) ~= "string" then return list, set end
    for token in text:sub(1, Display.LIST_BYTES):gmatch("[^,%s;]+") do
        local id = ID(tonumber(token))
        if id and not set[id] then
            list[#list + 1], set[id] = id, true
            if #list == (limit or Display.MAX_ICONS) then break end
        end
    end
    return list, set
end

local function Read(config, key)
    local rule = NS.SuiteCatalog.nameplates.rules[key]
    local value = config[key]
    if not rule then return value end
    if not Public(value) or type(value) ~= type(rule.default) then return rule.default end
    if type(value) == "number" then
        if value ~= value then return rule.default end
        value = max(rule.min, min(rule.max, value))
        return floor(value / (rule.step or 1) + .5) * (rule.step or 1)
    end
    if rule.color and not value:match("^%x%x%x%x%x%x$") then return rule.default end
    if rule.maxLength and #value > rule.maxLength then return value:sub(1, rule.maxLength) end
    return value
end

local function AddRow(rows, used, id, ids, any)
    local set = {}
    for _, spell in ipairs(ids) do
        spell = ID(spell)
        if spell and not used[spell] then set[spell], used[spell] = true, true end
    end
    if next(set) then rows[#rows + 1] = { id = id, ids = set, any = any or nil } end
end

local function AddTrackedRow(rows, used, id, ids)
    if used[id] then return end
    local aliases = NS.Client.isForever and NS.HostBridge.ForeverAuraAliases(id)
    if not aliases then return AddRow(rows, used, id, ids) end
    local merged = { id }
    for _, spell in ipairs(ids) do merged[#merged + 1] = spell end
    for _, spell in ipairs(aliases) do merged[#merged + 1] = spell end
    AddRow(rows, used, id, merged)
end

-- The DoTs the health colors use for this specialization. A preview shows a
-- saved specialization without reading the live one.
local function ColorRows(values, preview)
    local colors = NS.NameplateAuraColors
    if not preview then
        local spec = colors.Spec()
        return spec and colors.Selected(colors.DecodeSpec(values.auraColorsData, spec)) or {}
    end
    local stored = colors.Decode(values.auraColorsData)
    local spec = preview.specID
    if not spec then
        for id in pairs(stored) do if not spec or id < spec then spec = id end end
    end
    local selected = {}
    for _, row in ipairs(stored[spec] or {}) do
        if row.enabled ~= false then selected[#selected + 1] = row end
    end
    return selected
end

-- The auras a Suite-only container tracks, in slot order. any: an aura from
-- every player (Sunder Armor), whatever Only mine says.
function Display.Rows(values, scope, container, preview)
    local rows, used = {}, {}
    local prefix = Display.Prefix(scope, container)
    if container.kind == "dots" and not scope.helpful and values[prefix .. "Source"] == 1 then
        for _, row in ipairs(ColorRows(values, preview)) do AddTrackedRow(rows, used, row.id, row.ids) end
    else
        for _, id in ipairs(Display.IDs(values[Display.ListKey(scope, container)])) do
            AddTrackedRow(rows, used, id, { id })
        end
    end
    if container.kind == "dots" and not scope.helpful and values.auraSunder and NS.Client.isForever then
        -- Host aliases can split Sunder across rows. Keep the first slot and all its ranks.
        local listed, index = nil, 1
        while index <= #rows do
            local row, sunder = rows[index]
            for _, id in ipairs(SUNDER) do
                if row.ids[id] then sunder = true break end
            end
            if sunder and listed then
                for id in pairs(row.ids) do listed.ids[id] = true end
                table.remove(rows, index)
            else
                if sunder then listed = row end
                index = index + 1
            end
        end
        if listed then
            listed.any = true
            for _, id in ipairs(SUNDER) do listed.ids[id] = true end
        else
            AddRow(rows, used, SUNDER[1], SUNDER, true)
        end
    end
    return rows
end

local function Geometry(c)
    local left, down = c.growth == 2 or c.growth == 4, c.growth >= 3
    local columns = max(1, min(c.count, c.perRow))
    local lines = max(1, math.ceil(c.count / c.perRow))
    c.flowPoint = (down and "TOP" or "BOTTOM") .. (left and "RIGHT" or "LEFT")
    c.horizontal, c.vertical = left and "Left" or "Right", down and "Down" or "Up"
    c.dx, c.dy = left and -1 or 1, down and -1 or 1
    local padding = 2 * c.padding
    c.lineSize = c.perRow * (c.width + c.gap) - c.gap
    c.gridWidth = columns * (c.width + c.gap) - c.gap + padding
    c.gridHeight = lines * (c.height + c.gap) - c.gap + padding
end

-- Where icon `index` of a fixed grid sits, from the container's flow corner.
function Display.SlotOffset(c, index)
    local column, line = (index - 1) % c.perRow, floor((index - 1) / c.perRow)
    return (c.padding + column * (c.width + c.gap)) * c.dx, (c.padding + line * (c.height + c.gap)) * c.dy
end

local function Candidate(ids, limit)
    local candidate = { includeSpellIDs = ids }
    if limit then candidate.maxDuration = limit end
    return candidate
end

-- Size and anchor of a container text: its own, or the shared appearance.
function Display.Text(values, prefix, field)
    local point, size = values[prefix .. field .. "Point"], values[prefix .. field .. "Size"]
    local text = { x = 0, y = 0 }
    if point == 1 then
        text.point, text.x, text.y = NS.AnchorPoints[values["aura" .. field .. "Point"]],
            values["aura" .. field .. "X"], values["aura" .. field .. "Y"]
    else
        text.point = NS.AnchorPoints[point - 1]
    end
    text.x = text.x + (values[prefix .. field .. "X"] or 0)
    text.y = text.y + (values[prefix .. field .. "Y"] or 0)
    text.size = size == 0 and values["aura" .. field .. "Size"] or size
    return text
end

local function DurationLimit(values, prefix)
    local duration = values[prefix .. "MaxDuration"]
    return duration > 0 and duration or values[prefix .. "HidePermanent"] and MAX_FINITE_DURATION or nil
end

-- Fixed slots keep one place per aura; Only active auras packs them. A row
-- from every player needs its own filter: its own slot, or the second group.
local function Tracking(c, values, prefix, rows)
    local base = (values[prefix .. "Type"] == 1 and "HELPFUL" or "HARMFUL")
    local mine, limit = values[prefix .. "OnlyMine"], DurationLimit(values, prefix)
    c.anyFilter = base .. "|INCLUDE_NAME_PLATE_ONLY"
    c.filter = mine and base .. "|PLAYER|INCLUDE_NAME_PLATE_ONLY" or c.anyFilter
    c.fixed = values[prefix .. "Display"] == 1
    c.helpful = base == "HELPFUL"
    c.rows, c.count, c.groupCount, c.anyCount = {}, 0, 0, 0
    if c.fixed then
        for index = 1, min(#rows, c.max) do
            local row = rows[index]
            c.rows[index] = { id = row.id, any = row.any, filter = row.any and c.anyFilter or c.filter,
                candidate = Candidate(row.ids, limit) }
        end
        c.count = #c.rows
        return
    end
    local include, any = {}, {}
    for _, row in ipairs(rows) do
        local target = row.any and mine and any or include
        for id in pairs(row.ids) do target[id] = true end
        c.rows[#c.rows + 1] = row
    end
    c.groupCount = (c.filtersOnly or next(include)) and c.max or 0
    if c.filtersOnly then include = nil end
    c.anyCount = next(any) and 1 or 0
    c.count = max(c.groupCount, c.anyCount)
    c.candidate, c.anyCandidate = Candidate(include, limit), Candidate(any, limit)
end

local function Compile(config, values, scope, container, preview, activeOnly)
    local prefix = Display.Prefix(scope, container)
    if activeOnly and Read(config, prefix .. "Visible") ~= true then
        return { key = container.key, kind = container.kind, prefix = prefix, scope = scope.key,
            label = container.label, element = container.element, look = values, enabled = false, sig = "off" }
    end
    local parts = {}
    local function V(field)
        local key = prefix .. field
        if values[key] == nil then values[key] = Read(config, key) end
        parts[#parts + 1] = tostring(values[key])
        return values[key]
    end
    for _, fields in pairs(Display.ToolFields) do
        for _, field in ipairs(fields) do V(field) end
    end
    local listKey = Display.ListKey(scope, container)
    values[listKey] = Read(config, listKey)
    parts[#parts + 1] = tostring(values[listKey])
    local c = { key = container.key, kind = container.kind, prefix = prefix, scope = scope.key, label = container.label,
        element = container.element, look = values }
    local size = values[prefix .. "Size"]
    c.width, c.height = size, max(1, floor(size * values[prefix .. "HeightPercent"] / 100 + .5))
    c.gap, c.perRow, c.growth, c.max, c.layer = values[prefix .. "Gap"], values[prefix .. "PerRow"],
        values[prefix .. "Growth"], values[prefix .. "Max"], values[prefix .. "Layer"]
    local rows = Display.Rows(values, scope, container, preview)
    for _, row in ipairs(rows) do
        local ids = {}
        for id in pairs(row.ids) do ids[#ids + 1] = id end
        table.sort(ids)
        -- Fixed slots use the primary spell for missing art and emphasis even when the alias set stays the same.
        if #ids > 1 and values[prefix .. "Display"] == 1 then parts[#parts + 1] = row.id end
        parts[#parts + 1] = table.concat(ids, ",") .. (row.any and "*" or "")
    end
    c.filtersOnly = container.kind == "custom" and values[prefix .. "Display"] == 2 and values[listKey] == ""
    Tracking(c, values, prefix, rows)
    c.enabled = values[prefix .. "Visible"] == true and (c.filtersOnly or #rows > 0)
    c.hideDuplicates = values[prefix .. "HideDuplicates"]
    parts[#parts + 1] = tostring(c.enabled)
    c.iconSkin, c.padding = values[prefix .. "IconSkin"] == true, values[prefix .. "Padding"]
    Geometry(c)
    local anchor = NS.AnchorPoints[values[prefix .. "Anchor"]]
    c.point, c.relative, c.x, c.y = ATTACH[anchor][1], anchor, V("OffsetX"), V("OffsetY")
    c.sort, c.reverse = values[prefix .. "Sort"], values[prefix .. "Order"] == 2
    c.missing, c.missingAlpha = c.fixed and values[prefix .. "Missing"], values[prefix .. "MissingAlpha"]
    c.crop = .07 + (1 - 100 / values[prefix .. "Zoom"]) * .43
    c.alpha, c.tooltip, c.dispel, c.pandemic, c.swipe = values[prefix .. "Alpha"] / 100, values[prefix .. "Tooltip"],
        values[prefix .. "Dispel"], values[prefix .. "Pandemic"], values[prefix .. "Swipe"]
    c.clickthrough = Display.Clickthrough(values[prefix .. "Clickthrough"], values.auraClickthrough)
    c.swipeReverse = values[prefix .. "SwipeDirection"] ~= 2
    c.durationBar = values[prefix .. "DurationBar"]
    c.barOnly = c.durationBar and values[prefix .. "DurationBarDisplay"] == 2
    c.durationBarHeight = min(c.height, values[prefix .. "DurationBarHeight"])
    c.durationBarTop = values[prefix .. "DurationBarPosition"] == 2
    c.durationBarElapsed = values[prefix .. "DurationBarDirection"] == 2
    c.durationBarColor = values[prefix .. "DurationBarColor"]
    c.timeText, c.stackText, c.timeDecimals = values[prefix .. "TimeText"], values[prefix .. "StackText"],
        values[prefix .. "TimeDecimals"]
    c.text = { Time = Display.Text(values, prefix, "Time"), Stack = Display.Text(values, prefix, "Stack") }
    c.sig = table.concat(parts, "|")
    return c
end

-- A checked row claims its configured spell IDs. Fixed rows only claim IDs
-- from the slots within their visible limit.
local function AddExclusions(ids, source)
    local function Add(candidate)
        for id in pairs(candidate.includeSpellIDs) do ids[id] = true end
    end
    if source.fixed then
        for _, row in ipairs(source.rows) do Add(row.candidate) end
    else
        Add(source.candidate)
        Add(source.anyCandidate)
    end
end

local function AddLaneExclusions(list, destination, helpful)
    local ids = {}
    local row = list[destination]
    for index, source in ipairs(list) do
        local preferred = not row or index ~= destination and row.kind ~= "dots"
            and (index < destination or source.kind == "dots" or not row.hideDuplicates)
        -- A target-only row is not an exclusion source for ordinary tracked
        -- rows: they also run on plates where that DoT row is absent.
        if preferred and (not row or source.kind ~= "dots")
            and source.enabled and source.hideDuplicates and not source.filtersOnly and source.helpful == helpful then
            AddExclusions(ids, source)
        end
    end
    return next(ids) and ids or nil
end

local function HasExclusions(list)
    for _, row in ipairs(list) do
        if row.enabled and row.hideDuplicates and not row.filtersOnly then return true end
    end
    return false
end

function Display.Exclusions(list)
    local rows = {
        debuff = AddLaneExclusions(list, 0, false),
        buff = AddLaneExclusions(list, 0, true),
    }
    for index, row in ipairs(list) do
        if row.enabled then rows[row.key] = AddLaneExclusions(list, index, row.helpful) end
    end
    return rows
end

function Display.Excluding(candidate, ids)
    if not ids then return candidate end
    return { includeSpellIDs = candidate.includeSpellIDs, maxDuration = candidate.maxDuration, excludeSpellIDs = ids }
end

local Emphasis = { flags = { { key = "auraLargeSpells", mask = 1 }, { key = "auraGlowSpells", mask = 2 },
    { key = "auraPandemicSpells", mask = 4 } }, scale = 1.3 }
NS.NameplateAuraEmphasis = Emphasis

-- The emphasized spells of one plate type.
function Emphasis.Compile(config, model, scope)
    local result, signature = {}, {}
    for index, entry in ipairs(Emphasis.flags) do
        local source = config[model.Own(scope, entry.key .. model.Client)]
        signature[index] = source or ""
        if type(source) == "string" and source ~= "" then
            for _, id in ipairs(model.IDs(source)) do result[id] = (result[id] or 0) + entry.mask end
        end
    end
    if next(result) then return result, table.concat(signature, "|") end
end

local function Has(mask, flag)
    return math.floor(mask / flag) % 2 == 1
end

function Emphasis.Appearance(container, mask)
    if not mask then return end
    local scale = Has(mask, 1) and Emphasis.scale or 1
    return { width = math.ceil(container.width * scale), height = math.ceil(container.height * scale),
        spellGlow = Has(mask, 2), spellPandemic = Has(mask, 4) }
end

local function Candidates(include, exclude, base)
    return { includeSpellIDs = include, excludeSpellIDs = exclude, maxDuration = base.maxDuration }
end

local function Packet(name, filter, group, count, candidate, appearance)
    return { name = name, filter = filter, any = group == "any", count = count, candidate = candidate, appearance = appearance }
end

local function Partition(container, rule, root, filter, candidate, limit, out)
    if limit == 0 then return end
    local groups, include = {}, candidate.includeSpellIDs
    local excluded = candidate.excludeSpellIDs
    for id, mask in pairs(rule) do
        if (not include or include[id]) and not (excluded and excluded[id]) then
            local bucket = groups[mask]
            if not bucket then bucket = {} groups[mask] = bucket end
            bucket[#bucket + 1] = id
        end
    end
    if not next(groups) then
        out[#out + 1] = Packet(root, filter, root, limit, candidate)
        return
    end
    local ordinary, reserve = {}, limit
    if excluded then for id in pairs(excluded) do ordinary[id] = true end end
    for mask = 7, 1, -1 do
        local bucket = groups[mask]
        if bucket and reserve > 0 then
            local capacity = math.min(#bucket, reserve)
            if capacity < #bucket then table.sort(bucket) end
            local chosen = {}
            for i = 1, capacity do
                local id = bucket[i]
                ordinary[id], chosen[id] = true, true
            end
            local appearance = Emphasis.Appearance(container, mask)
            out[#out + 1] = Packet(root .. mask, filter, root, capacity, Candidates(chosen, excluded, candidate), appearance)
            reserve = reserve - capacity
        end
    end
    -- A native group reserves capacity even when none of its spells is active.
    -- Keep the normal row's limit and cap the optional emphasis groups separately.
    out[#out + 1] = Packet(root, filter, root, limit, Candidates(include, ordinary, candidate))
end

function Emphasis.Groups(container, rule)
    local packets = {}
    Partition(container, rule, "auras", container.filter, container.groupCandidate, container.groupCount, packets)
    Partition(container, rule, "any", container.anyFilter, container.groupAnyCandidate, container.anyCount, packets)
    return packets
end

function Emphasis.Fixed(container, rule)
    local widest
    for index, row in ipairs(container.rows) do
        local mask = rule[row.id]
        if not mask then
            for id in pairs(row.candidate.includeSpellIDs) do
                if rule[id] then mask = rule[id] break end
            end
        end
        container.fixedSlots[index].appearance = Emphasis.Appearance(container, mask)
        if mask and Has(mask, 1) then widest = true end
    end
    local scale = widest and Emphasis.scale
    container.emphasisGridWidth = scale and math.ceil(container.gridWidth * scale)
    container.emphasisGridHeight = scale and math.ceil(container.gridHeight * scale)
    if not scale then return end
    for _, slot in ipairs(container.fixedSlots) do slot.x, slot.y = slot.x * scale, slot.y * scale end
end

-- A plate type's look: its appearance, by the names the settings had before every type got its own copy, and the
-- settings every type shares. The type's containers add their own values to it (Compile). style: the look's
-- signature, so the runtime restyles the containers a look edit changed.
local function Look(config, scope, shared)
    local look, style = { kind = scope.key, side = scope.side }, { table.concat(shared, "|") }
    for _, list in ipairs({ Display.OwnKeys, Display.AppearanceKeys, Display.ColorKeys }) do
        for _, name in ipairs(list) do
            look[name] = Read(config, Own(scope, name))
            style[#style + 1] = tostring(look[name])
        end
    end
    for _, key in ipairs(STYLED_ROWS) do
        local prefix = Display.Prefix(scope, Display.Container(key))
        for _, field in ipairs(STYLED_FIELDS) do style[#style + 1] = tostring(Read(config, prefix .. field)) end
    end
    look.style = table.concat(style, "|")
    return look
end

-- The immutable plan of every plate type. signature: any change; values: the settings every type shares; looks: the
-- look of each type; scopes: each type's containers (a container's sig: its own settings, so the runtime touches only
-- the containers an edit changed, and its look is c.look); used: the type has an enabled tracked container.
function Display.Plan(config, preview, activeOnly)
    local values, shared, signature = {}, {}, {}
    for _, key in ipairs(Display.SharedKeys) do
        values[key] = Read(config, key)
        shared[#shared + 1] = tostring(values[key])
    end
    local plan = { values = values, looks = {}, scopes = {}, used = {}, targetOnly = {}, always = {}, exclusions = {} }
    plan.iconSkin = false
    local colors, liveDots = NS.NameplateAuraColors, nil
    local liveSpec = not preview and activeOnly and colors.Spec() or nil
    for _, scope in ipairs(Display.Scopes) do
        local look = Look(config, scope, shared)
        local emphasis, emphasisSig = NS.NameplateAuraEmphasis.Compile(config, Display, scope)
        look.emphasis = emphasis
        plan.looks[scope.key], signature[#signature + 1] = look, look.style
        local list = {}
        for _, container in ipairs(Display.Containers) do
            local c = Compile(config, look, scope, container, preview, activeOnly)
            if emphasisSig and c.sig ~= "off" then c.sig = c.sig .. "#" .. emphasisSig end
            list[#list + 1], signature[#signature + 1] = c, c.sig
            if activeOnly and container.kind == "dots" and not scope.helpful and c.sig ~= "off"
                and look[c.prefix .. "Source"] == 1 then
                local decoded = colors.DecodeSpec(look.auraColorsData, liveSpec)
                local selected = colors.Selected(decoded)
                liveDots = liveDots or {}
                liveDots[#liveDots + 1] = { data = look.auraColorsData, decoded = decoded, selected = selected }
            end
            if c.enabled and look.look ~= 2 and values[scope.side] then
                plan.used[scope.key] = true
                if c.kind == "dots" then
                    plan.targetOnly[scope.key] = true
                else
                    plan.always[scope.key] = true
                end
                if c.iconSkin then plan.iconSkin = true end
            end
        end
        plan.scopes[scope.key] = list
        if HasExclusions(list) then
            local exclusions = Display.Exclusions(list)
            plan.exclusions[scope.key] = exclusions
        end
    end
    plan.liveSpec, plan.liveDots = liveSpec, liveDots
    plan.signature = table.concat(signature, "#")
    return plan
end

-- True when live spell/talent/rank inputs that Model.Plan reads may have changed since `plan` was built.
function Display.SpellInputsChanged(config, plan)
    if not plan then return true end
    if NS.Client.isForever then return true end
    local liveDots = plan.liveDots
    if not liveDots then return false end
    local colors = NS.NameplateAuraColors
    if colors.Spec() ~= plan.liveSpec then return true end
    for i = 1, #liveDots do
        local entry = liveDots[i]
        if not colors.SelectUnchanged(entry.decoded, entry.selected) then return true end
    end
    return false
end
