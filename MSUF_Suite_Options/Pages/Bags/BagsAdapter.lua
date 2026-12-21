local _, P = ...
-- The Bags page adapter for the shared editor shell (Suite editor pattern v2,
-- Menu/EditorShell.lua lists every hook). BagsRegistry.lua hands it to
-- P.EditorShell.Register at load; Bags.lua adds the preview hooks on page build.
--
-- Settings of other catalog modules the page owns ("<module>:<rule>" keys:
-- the inventory tools, currency goals, bank transfer and three QoL helpers)
-- carry editor "tool:<module>": their rows and search names are built here
-- on THAT module, so a value is read and written where it lives and keeps
-- its catalog identity (P.Meta on suite_bags). Each tool is a group of the
-- one "Inventory tools" part, its switch the group's first row, named by the
-- tool; the bank transfer preview is a part of its own (its switch reads and
-- writes its module through Presence / WritePresence).
-- Nothing here runs per frame; the tables below fill on first use.
local Tr = P.Tr
local ID, PAGE = "bags", "suite_bags"
local A = {}
P.BagsAdapter = A
local TOOLS = { "inventoryArchive", "restockPlanner", "craftShopping", "currencyGoals", "inventoryProtection",
    "lootVendorRules", "cheapestItem" }

-- Small versions of the sample items, with just the mark the tile controls.
A.togglePicker = true
function A.HomeSummary(home)
    if home.key == "window" or home.key == "categories" then return "" end
    if home.key == "bagButtons" and P.Get(ID, home.value) == P.Suite.BagsBarVisibility.NEVER then return Tr("Hidden") end
    if home.key == "sorting" and P.Get(ID, "listView") then return Tr("As a list") end
end

local MARKS = {
    itemLevel = { 135274, "450" }, upgradeMarker = { 132529 }, transmog = { 132608, "+" },
    upgradeTrack = { 132727, "6/8" }, bindBadge = { 132574, "BoE" }, setName = { 132608, "Raid" },
    keystone = { 525134, "+10" }, petFood = { 134328, "Food" },
}
function A.PickerArt(tile)
    local sample = MARKS[tile.part.key]
    local icon = tile:CreateTexture(nil, "ARTWORK")
    tile.icon = icon
    icon:SetSize(44, 44)
    icon:SetPoint("TOP", tile, "TOP", 0, -6)
    icon:SetTexture(sample[1])
    local mark
    if sample[2] then
        mark = P.T.Font(tile, "GameFontHighlightSmall", sample[2], P.T.colors.text)
        mark:SetPoint("BOTTOM", icon, "BOTTOM", 0, 2)
    else
        mark = tile:CreateTexture(nil, "OVERLAY")
        mark:SetAtlas("bags-greenarrow", true)
        mark:SetPoint("TOPRIGHT", icon)
    end
    tile.paintArt = function(on)
        icon:SetAlpha(on and 1 or .5)
        mark:SetAlpha(on and 1 or .6)
    end
    return 54
end

-- module, rule key, rule of a "<module>:<rule>" key (nil for a bags key).
local function Foreign(key)
    local module, name = nil, nil
    if type(key) == "string" then module, name = key:match("^(%a+):(.+)$") end
    local spec = module and P.catalog[module]
    if not spec then return nil end
    return module, name, spec.rules[name]
end
A.Foreign = Foreign

-- A tool whose addon is off or missing (P.Available): its group is not built
-- and not searched (BagsRegistryData ToolGroups), as the old page hid its card.
-- Turned off later in the session (an addon switch takes a reload), its rows
-- stay, greyed with the reason (their gate), and nothing of it is written.
local function Off(module) return module ~= nil and module ~= ID and not P.Available(module) end
A.ToolOff = Off

------------------------------------------------------------------ rows
local function Remember(row, entries)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
end

-- The tool's own action under its switch (the old tool card's "Open ..." with
-- the same action id): usable while the tool runs.
local function ToolAction(env, row, module, rule, y)
    local label = rule.key == "enabled" and (P.OwnedTools[module] or module == "inventoryProtection" and "Manage never sell items")
    if not label then return y end
    local function Ready() return not P.Combat() and P.S.instances[module] and P.S.instances[module].active == true end
    local button = P.Button(env.ctx, row.frame, label, 16, y - 4, math.min(260, env.controlWidth - 16), function()
        if Ready() then P.S.instances[module]:Open() end
    end, Ready, P.Meta(PAGE, module, "action.open", "action", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    return y - 34
end

-- The sale rule's item quality picked by the game's own names over the rule's range (ITEM_QUALITY<n>_DESC, as the
-- HUD loot lists do); the stored number stays.
local QUALITY_KEY = "lootVendorRules:maxQuality"
local function QualityChoices(rule)
    local values = {}
    local names = { [0] = ITEM_QUALITY0_DESC, ITEM_QUALITY1_DESC, ITEM_QUALITY2_DESC, ITEM_QUALITY3_DESC }
    for quality = rule.min, rule.max do
        values[#values + 1] = { value = quality, text = names[quality] or tostring(quality), translate = false }
    end
    return values
end

-- One row of another module's rule: its own control on that module. A tool's switch is named
-- by the tool, not "Enable module".
local function ToolRow(env, row, spec)
    local module, name, rule = Foreign(spec.keys[1])
    if not rule or Off(module) then return 0 end
    local built
    local quality = spec.keys[1] == QUALITY_KEY
    if rule.hidden or name == "enabled" or quality then
        local data = P.RuleRow(PAGE, module, rule, nil, env.sectionId)
        if not data then return 0 end
        if name == "enabled" then data.label = Tr(P.catalog[module].title) end
        if quality then data.kind, data.values = "dropdown", QualityChoices(rule) end
        built = { rows = { data }, pending = { rule }, strings = {} }
    end
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, module, { rule }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    Remember(row, entries)
    return ToolAction(env, row, module, rule, y)
end

-- The bank transfer preview's own part (its home on the Bank tab) offers to open the tool.
function A.Actions(part)
    if part.key ~= "bankTransfer" or Off("bankTransfer") then return end
    return { { id = "openBankTransfer", label = P.OwnedTools.bankTransfer, meta = "bankTransfer.open",
        enabled = function()
            local owner = P.S.instances.bankTransfer
            return owner and owner.active and not P.Combat()
        end,
        click = function() P.S.instances.bankTransfer:Open() end } }
end

A.Editors = {}
for id, build in pairs(P.MergedRows.Editors) do A.Editors[id] = build end
for _, module in ipairs(TOOLS) do A.Editors["tool:" .. module] = ToolRow end
-- Rows that come and go with a value (registry showWhen: the shadow opacity, the custom border).
A.RowShown = P.MergedRows.RowShown(ID)

-- Search names of the tool settings (the page search and MSUF's sidebar); a tool's switch is named by the tool.
A.HostLabels = setmetatable({}, { __index = function(labels, key)
    local module, name, rule = Foreign(key)
    local label = rule and not rule.hidden and (name == "enabled" and P.catalog[module].title or rule.label) or false
    rawset(labels, key, label)
    return label or nil
end })
function A.HostAvailable(key)
    local module, _, rule = Foreign(key)
    return rule ~= nil and P.Available(module) ~= false
end

------------------------------------------------------------------ tool values
-- The changed marker, Look value, value text and reset of a "<module>:<rule>"
-- row read and write THAT module (tools have no Look: their default). A tool's
-- reset keeps whether it runs (its enabled is never "changed"), as the old
-- tool card's section reset did. The shell's rows know only the page
-- module's catalog, so Bags.lua wraps this module's rows object once at load
-- (A.ForeignValues); remove it when the framework reads foreign keys itself
-- (framework request, suite2/bags/P3.txt).
local function Same(a, b)
    if type(a) == "number" and type(b) == "number" then return math.abs(a - b) < 0.0001 end
    return a == b
end

local function ForeignText(rule, value)
    if rule.choices then
        local choice = rule.choices[type(value) == "boolean" and (value and 2 or 1) or tonumber(value) or 0]
        if choice then return Tr(choice) end
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) == "number" then return tostring(math.floor(value * 100 + 0.5) / 100) end
    if value == nil or value == "" then return Tr("None") end
    return tostring(value)
end

function A.ForeignValues(rows)
    if not rows or rows.bagsForeignValues then return end
    rows.bagsForeignValues = true
    local changed, lookValue, format, reset = rows.Changed, rows.LookValue, rows.Format, rows.Reset
    function rows.Changed(key)
        local module, name, rule = Foreign(key)
        if not rule then return changed(key) end
        return name ~= "enabled" and not rule.hidden and not Off(module) and not Same(P.Get(module, name), rule.default)
    end
    function rows.ResetValues(key)
        local module, name, rule = Foreign(key)
        if rule then return P.Get(module, name), rule.default end
        return P.Get(ID, key), lookValue(key)
    end
    function rows.LookValue(key)
        local _, _, rule = Foreign(key)
        if rule then return rule.default end
        return lookValue(key)
    end
    function rows.Format(key, value)
        local module, name, rule = Foreign(key)
        if not rule then return format(key, value) end
        if value == nil then value = P.Get(module, name) end
        return ForeignText(rule, value)
    end
    function rows.Reset(keys)
        local own, tools, ok = {}, {}, true
        for _, key in ipairs(keys or {}) do
            local module, name = Foreign(key)
            if module then
                tools[module] = tools[module] or {}
                tools[module][#tools[module] + 1] = name
            else
                own[#own + 1] = key
            end
        end
        if #own > 0 or not next(tools) then ok = reset(own) end
        for module, names in pairs(tools) do ok = P.ResetRules(module, nil, nil, names) and ok end
        return ok
    end
end

------------------------------------------------------------------ switches
local function ForeignSwitch(part)
    local key = part and part.presenceKey
    local module, name, rule = Foreign(key)
    if rule then return key, module, name, rule end
end

-- The checkbox of the bank transfer preview (a checklist item of the Bank part) is that module's own
-- enable rule.
function A.Presence(part)
    local key, module, name = ForeignSwitch(part)
    if key then return P.Get(module, name) == true end
end
function A.WritePresence(part, _, on)
    local key, module, name = ForeignSwitch(part)
    if key and Off(module) then return false end
    if key then return P.Set(module, name, on == true) end
end

-- The separate reagent window cannot be placed while the reagents live in the backpack.
function A.Blocker(_, part)
    if part.key == "reagentWindow" then return P.BagsReagentBlocker() end
end

------------------------------------------------------------------ search
A.Words = {
    window = "bag bags inventory backpack combined window size scale move position columns rows text font",
    border = "edge frame outline backpack skin",
    items = "slot slots item icons marks badges",
    sidebar = "categories category list",
    finance = "gold money currency currencies",
    bank = "warband warbank reagent bank",
    tools = "tool tools archive stock restock never sell protect delete cheapest marked crafting shopping currency goals"
        .. " bag bar micro buttons blizzard",
    reagentWindow = "reagent reagents",
}

------------------------------------------------------------------ preview
-- The preview selects the handle of a part and focuses the field of a key
-- (BagsPreviewPane sets A.preview on page build).
function A.SelectInPreview(partKey, key)
    local preview = A.preview
    if preview and preview.Select then return preview:Select(partKey, key) end
    return false
end

-- A part chosen in the list or the inspector: its handle in the preview
-- (nil: the shell keeps its own selection).
function A.Select(_, part)
    local preview = A.preview
    if preview and preview.Select then preview:Select(part.key) end
end

-- The view onto a list pick or a search hit (EditorNav opts.view; part nil: the whole window).
function A.Focus(_, part)
    local preview = A.preview
    if preview then preview:View(part) end
end

-- A part row under the pointer outlines its element in the preview (BagsPreviewPane Hover).
function A.Hover(_, partKey, entering)
    local preview = A.preview
    if preview then preview:Hover(partKey, entering) end
end

function A.ReasonText(reason)
    if type(reason) == "table" and reason.unavailable then return Tr(reason.unavailable) end
    local rule = type(reason) == "string" and P.catalog[ID].rules[reason]
    return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
end
