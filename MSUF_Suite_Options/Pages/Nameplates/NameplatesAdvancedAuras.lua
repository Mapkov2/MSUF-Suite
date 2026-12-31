local _, P = ...
local UI = {}
P.NameplatesAdvancedAuras = UI
local Model, DotColors = P.Suite.NameplateAuraDisplay, P.NameplatesAuraUI
local Tr = P.Tr
local PAGE, ID = "suite_nameplates", "nameplates"
local SECTION = PAGE .. "_auraWorkspace"
-- The DoT health color settings of a plate type, by the names they had before every type got its own copy.
local DOT_COLOR_NAMES = { "auraColorsEnabled", "auraColorsNoneEnabled", "auraColorsIndividual", "auraColorsAll", "auraColorsNone" }
local LIST_LABELS = {
    custom = { add = "Add allowed aura",
        empty = "No spells tracked. Add up to 40 exact SpellIDs." },
    dots = { add = "Add custom tracked aura",
        empty = "No DoT selected. Choose one above or add a custom Spell ID." },
}
local catalogRules = P.catalog[ID].rules
-- Every plate type is its own scope: the Nameplates page's type tab and this workspace's scope are the same.
local view = { scope = "enemy", container = "buff", tools = {} }
local function Container() return Model.Container(view.container) end
local function Tool(container) return view.tools[container.key] or Model.Tools[container.kind][1] end

local function Containers()
    local list = {}
    for _, row in ipairs(Model.NativeRows) do list[#list + 1] = row end
    for _, row in ipairs(Model.Containers) do list[#list + 1] = row end
    return list
end

-- The stored keys of settings every plate type owns (Model.Own), for the plate types that have them.
local function OwnKeys(scope, names)
    local keys = {}
    for _, name in ipairs(names) do
        local key = Model.Own(scope, name)
        if catalogRules[key] then keys[#keys + 1] = key end
    end
    return keys
end

-- The same for every plate type, one type after the other.
local function EveryOwnKeys(names)
    local keys = {}
    for _, scope in ipairs(Model.Scopes) do
        for _, key in ipairs(OwnKeys(scope, names)) do keys[#keys + 1] = key end
    end
    return keys
end

local selectView, revealWorkspace

-- plate: the plate type the Nameplates page shows (side: its side, which the type does not need).
function UI.SelectSide(side, plate)
    plate = plate or side
    local scope = Model.Scope(plate)
    if not scope or plate == view.scope then return end
    view.scope = plate
    if scope.helpful then view.dotColors = false end
    if selectView then selectView() end
end

local function WorkspaceKeys()
    local keys, seen = {}, {}
    local function Add(key)
        if not seen[key] then keys[#keys + 1], seen[key] = key, true end
    end
    for _, list in ipairs({ Model.NativeShared, EveryOwnKeys(Model.AppearanceKeys), EveryOwnKeys(DOT_COLOR_NAMES) }) do
        for _, key in ipairs(list) do Add(key) end
    end
    for _, scope in ipairs(Model.Scopes) do
        for _, container in ipairs(Containers()) do
            for _, tool in ipairs(Model.Tools[container.kind]) do
                for _, key in ipairs(Model.ToolKeys(scope, container, tool)) do Add(key) end
            end
        end
    end
    return keys
end

-- Every aura setting is reached from this one workspace.
function UI.Append(sections)
    sections[#sections + 1] = { key = "auraWorkspace", area = "auras", title = "Auras", keys = WorkspaceKeys(),
        colors = EveryOwnKeys(Model.ColorKeys), build = UI.Build, prepare = UI.PrepareSearch }
end

function UI.Lookup(query)
    if not P.Suite.Public(query) or type(query) ~= "string" or #query > 128 then return end
    query = query:match("^%s*(.-)%s*$")
    if query == "" then return end
    local id = tonumber(query)
    if id and not query:match("^%d+$") then return end
    id = id or C_Spell.GetSpellIDForSpellIdentifier(query)
    if not P.Suite.Public(id) or type(id) ~= "number" or id < 1 or id >= 2147483648 or id ~= math.floor(id) then return end
    local name, icon = C_Spell.GetSpellName(id), C_Spell.GetSpellTexture(id)
    if not P.Suite.Public(name) or type(name) ~= "string" then
        -- Exact aura IDs may have no spellbook entry on this client.
        return { value = id, text = string.format(Tr("Manual aura ID (unconfirmed): %d"), id), icon = 134400 }
    end
    return { value = id, text = string.format(Tr("%s (Aura %d)"), name, id), icon = P.Suite.Public(icon) and icon or 134400 }
end

local function Suggestions()
    local values, seen = {}, {}
    -- The same curated/native DoT suggestions as the aura-color picker.
    for _, row in ipairs(P.Suite.NameplateAuraColors.Suggestions()) do
        if not seen[row.id] then
            local value = UI.Lookup(tostring(row.id))
            if value then values[#values + 1], seen[row.id] = value, true end
        end
    end
    return values
end

-- A list edit writes this client's list only (Model.ListKey). Adding a custom
-- DoT also selects the custom list as the container's source.
local function CanEditList(scope)
    if P.Combat() or not P.Get(ID, "enabled") then return false end
    return P.NameplatesPreviewState.Setting(scope.key, "look") ~= 2 and P.Get(ID, scope.side)
end

local function ChangeList(scope, container, id, action)
    if not CanEditList(scope) then return end
    local key = Model.ListKey(scope, container)
    local ids, set = Model.IDs(P.Get(ID, key))
    if action == "add" then
        if set[id] then return false, "duplicate" end
        if #ids >= Model.MAX_ICONS then return false, "full" end
        ids[#ids + 1] = id
    else
        if not set[id] then return end
        for index, spell in ipairs(ids) do
            if spell == id then
                if action == "remove" then
                    table.remove(ids, index)
                else
                    local dest = index + (action == "up" and -1 or 1)
                    if not ids[dest] then return end
                    ids[index], ids[dest] = ids[dest], ids[index]
                end
                break
            end
        end
    end
    local value = table.concat(ids, ",")
    local source = Model.Prefix(scope, container) .. "Source"
    if action == "add" and P.catalog[ID].rules[source] then return P.SetMany(ID, { [key] = value, [source] = 2 }) end
    return P.Set(ID, key, value)
end

local function AddChoice(scope, container, label)
    local key = Model.ListKey(scope, container)
    local row = P.Meta(PAGE, ID, "action." .. key .. "add", "action", SECTION)
    row.id, row.label, row.kind = key .. "add", Tr(label), "dropdown"
    row.get = function() return nil end
    row.values = Suggestions
    row.set = function(id)
        if P.Suite.Public(id) and type(id) == "number" and #Model.IDs(tostring(id), 1) == 1 then
            ChangeList(scope, container, id, "add")
        end
    end
    return row
end

local function SpellEntry(panel, width, scope, container)
    local frame = CreateFrame("Frame", nil, panel)
    frame:SetWidth(width)
    local entry = { frame = frame }
    entry.icon = frame:CreateTexture(nil, "ARTWORK")
    entry.icon:SetSize(22, 22)
    entry.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -4)
    local x = width - 170
    entry.label = P.Text(frame, "", 30, -7, x - 38)
    local function Action(action, label, left, size)
        local move = action ~= "remove"
        local button = P.T.Button(frame, move and "" or Tr(label), size, 24, { history = false, noSearch = true })
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", left, -3)
        if move then
            P.ArrowIcon(button, action)
            P.M.AddTooltip(button, Tr(label), nil, { hook = true })
            button:HookScript("OnHide", P.M.HideOwnedTooltip)
        end
        button:SetScript("OnClick", function()
            if entry.id then ChangeList(scope, container, entry.id, action) end
        end)
        entry[action] = button
    end
    Action("up", "Move aura up", x, 26)
    Action("down", "Move aura down", x + 32, 26)
    Action("remove", "Remove", x + 64, 106)
    return entry
end

-- Keep every stored ID reachable, including unknown spells. Reuse rows and resize the scroll range when the list changes.
local function SpellRows(panel, width, y, scope, container, resize)
    local key, displayKey = Model.ListKey(scope, container), Model.Prefix(scope, container) .. "Display"
    local title = P.Text(panel, "", 16, y, width)
    local pool, shown, shownDisplay, wasEnabled, bottom = {}, nil, nil, nil, nil
    panel.spellRows = pool
    return function(enabled)
        local stored, display = P.Get(ID, key), P.Get(ID, displayKey)
        if shown == stored and shownDisplay == display and wasEnabled == enabled then return bottom end
        if P.Combat() then return bottom end
        shown, shownDisplay, wasEnabled = stored, display, enabled
        local ids = Model.IDs(stored)
        local text = Tr("Spell list") .. "  " .. #ids .. "/" .. Model.MAX_ICONS
        if #ids == 0 then
            text = container.kind == "custom" and display == 2 and stored == ""
                and Tr("An empty list shows all active auras that match the filters. Add spell IDs to hide verified duplicates.")
                or Tr(LIST_LABELS[container.kind].empty)
        end
        P.SetTranslatedText(title, text)
        local nextY = y - math.max(24, math.ceil(title:GetStringHeight()) + 8)
        for i, id in ipairs(ids) do
            local row = pool[i] or SpellEntry(panel, width, scope, container)
            pool[i], row.id = row, id
            local spell = UI.Lookup(tostring(id))
            row.icon:SetTexture(spell.icon)
            P.SetTranslatedText(row.label, spell.text)
            local height = math.max(32, math.ceil(row.label:GetStringHeight()) + 14)
            row.frame:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, nextY)
            row.frame:SetHeight(height)
            row.up:SetEnabled(enabled and i > 1)
            row.down:SetEnabled(enabled and i < #ids)
            row.remove:SetEnabled(enabled)
            row.frame:Show()
            nextY = nextY - height
        end
        for i = #ids + 1, #pool do
            pool[i].id = nil
            pool[i].frame:Hide()
        end
        local previous = bottom
        bottom = nextY - 8
        if previous and bottom ~= previous and resize then resize(bottom) end
        return bottom
    end
end

-- Enter and the Add button use the typed name or ID. The dropdown is only a shortcut to the curated suggestions.
local function SpellList(ctx, panel, y, width, scope, container, plate, resize)
    scope = plate and Model.Scope(plate) or scope
    local key, query = Model.ListKey(scope, container), ""
    local icon = panel:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, y - 60)
    icon:SetTexture(134400)
    local found = P.Text(panel, "Enter a spell name or valid aura ID.", 42, y - 63, width - 28)
    local input
    local function Commit(value)
        if not CanEditList(scope) or not P.Suite.Public(value) or type(value) ~= "string" then return end
        query = value
        local match = UI.Lookup(query)
        icon:SetTexture(match and match.icon or 134400)
        local text = Tr("No results")
        if match then
            local ok, reason = ChangeList(scope, container, match.value, "add")
            text = match.text
            if reason == "duplicate" then text = string.format(Tr("%s - Already added"), text)
            elseif reason == "full" then text = Tr("Spell list") .. "  " .. Model.MAX_ICONS .. "/" .. Model.MAX_ICONS end
            if ok then
                query = ""
                input:SetText("")
            end
        end
        P.SetTranslatedText(found, text)
    end
    input = P.M.BindTextInputAt(ctx, panel, Tr("Find aura by name or ID"), 16, y, width - 128,
        function() return query end, Commit, false, P.Meta(PAGE, ID, "action." .. key .. "Lookup", "action", SECTION))
    input:SetOnValueCommitted(Commit)
    input:SetMaxLetters(128)
    panel.spellInput = input
    panel.spellAdd = P.Button(ctx, panel, "Add", 16 + width - 120, y - 22, 120, function() Commit(input:GetText()) end,
        function() return CanEditList(scope) end, P.Meta(PAGE, ID, "action." .. key .. "Insert", "action", SECTION))
    local choice = AddChoice(scope, container, LIST_LABELS[container.kind].add)
    local grid = P.W.SettingsRows(ctx, panel, { x = 16, y = y - 98, width = width, columns = 1, rows = { choice } })
    local paint = SpellRows(panel, width, grid.bottomY - 8, scope, container, resize)
    local function Refresh()
        local enabled = CanEditList(scope)
        input:SetEnabled(enabled)
        grid.controls[choice.id]:SetEnabled(enabled)
        return paint(enabled)
    end
    P.M.TrackRefresh(ctx, Refresh)
    return Refresh()
end
UI.SpellList = SpellList
local function Short(rule)
    if not rule.short then return rule end
    return setmetatable({ label = rule.short }, { __index = rule })
end

local function Grid(ctx, panel, keys, y, width, columns)
    local rules, catalog = {}, P.catalog[ID].rules
    for _, key in ipairs(keys) do
        local rule = catalog[key]
        if rule and not key:match("[XY]$") and P.catalog[ID].controlAvailable(rule) then
            rules[#rules + 1] = Short(rule)
        end
    end
    if #rules == 0 then return y end
    return (P.RuleGrid(ctx, panel, PAGE, ID, rules, y, width, nil, SECTION, columns))
end

local function Heading(panel, text, y, width)
    local heading = P.Text(panel, text, 16, y, width, nil, P.T.EditorRole("editorSection", "section"))
    heading:SetJustifyH("CENTER")
    return y - math.max(28, math.ceil(heading:GetStringHeight() or 0) + 4), heading
end

local function Card(parent)
    local theme = P.T
    return theme.Panel(parent, nil, theme.colors.panel2, theme.colors.borderSoft)
end

local STYLE_PARTS = {
    { title = "Basics", keys = { "Zoom", "Tooltip", "Clickthrough", "Alpha", "Padding", "Dispel", "IconSkin" } },
    { title = "Stack count", keys = { "StackText", "StackSize", "StackPoint" } },
    { title = "Cooldown text", keys = { "TimeText", "Swipe", "TimeSize", "TimePoint", "TimeDecimals", "SwipeDirection" } },
    { title = "Duration bar", keys = { "DurationBar", "DurationBarHeight", "DurationBarDisplay", "DurationBarPosition",
        "DurationBarDirection", "DurationBarColor" } },
    { title = "Pandemic", keys = { "Pandemic" } },
}

local function AddStyle(parts, prefix)
    for _, section in ipairs(STYLE_PARTS) do
        local keys = {}
        for _, field in ipairs(section.keys) do keys[#keys + 1] = prefix .. field end
        parts[#parts + 1] = { key = prefix .. section.title, build = function(ctx, panel, width)
            local y = Grid(ctx, panel, keys, Heading(panel, section.title, -12, width), width, 2)
            if section.title == "Duration bar" then
                local rule = P.catalog[ID].rules[prefix .. "DurationBarColor"]
                P.AttachRuleColors(panel, section.title, ID, { rule })
            end
            return y
        end }
    end
end

local function BuildTool(ctx, panel, width, scope, container, tool, resize)
    local prefix = Model.Prefix(scope, container)
    local keys = Model.ToolKeys(scope, container, tool, true)
    local fallback, suffix = Tr(container.label), " - " .. Tr(Model.ToolLabels[tool])
    local y, heading = Heading(panel, fallback .. suffix, -12, width)
    if container.kind == "custom" then
        local key, shown = prefix .. "Name"
        local function RefreshTitle()
            if not panel:IsShown() then return end
            local name = Model.CustomName(P.S.Config(ID), key)
            if name == shown then return end
            shown = name
            P.SetTranslatedText(heading, (name or fallback) .. suffix)
        end
        P.M.TrackRefresh(ctx, RefreshTitle)
        RefreshTitle()
    end
    if tool == "layout" then
        local numbers = {}
        for i = 3, #keys do numbers[#numbers + 1] = keys[i] end
        y = Grid(ctx, panel, { prefix .. "Anchor", prefix .. "Growth" }, y, width, 2)
        return Grid(ctx, panel, numbers, y, width, width >= 620 and 4 or 2)
    elseif tool == "setup" and container.kind == "dots" then
        local setup = {}
        for _, key in ipairs(keys) do if key ~= prefix .. "Source" then setup[#setup + 1] = key end end
        return Grid(ctx, panel, setup, y, width)
    elseif tool == "whitelist" then
        if container.kind == "dots" and not scope.helpful then
            y = Grid(ctx, panel, { prefix .. "Source", Model.Own(scope, "auraSunder") }, y, width, 2)
        end
        return SpellList(ctx, panel, y - 6, width, scope, container, nil, resize)
    end
    return Grid(ctx, panel, keys, y, width)
end

-- A Blizzard row the plate type has no visibility switch for.
local function Unsupported(scope, container)
    return container.kind == "native" and #Model.VisibilityKeys(scope, container) == 0
end

local function NativeSwitch(key, column)
    return { key = "visible:" .. key, column = column, build = function(ctx, panel, width)
        local rule = P.catalog[ID].rules[key]
        local row = P.RuleRow(PAGE, ID, rule, nil, SECTION)
        local columnWidth = width >= 560 and width / 2 or width
        local button = P.M.BindSwitchAt(ctx, panel, row.label, 16, 0, columnWidth - 32, row.get, row.set, row)
        P.GateControls(ctx, ID, { { widget = button, rule = rule, checked = row.get } })
        P.HM.SetSearchTargetPrepare(button, function() UI.PrepareSearch(key) end)
        return -28
    end }
end

local function NativePart(scope, container, tool)
    return function(ctx, panel, width)
        local title = Tr(container.label) .. " - " .. Tr(Model.ToolLabels[tool])
        local y = Heading(panel, title, -12, width)
        if tool == "layout" then
            y = y - (width >= 560 and 32 or 60)
            local keys = Model.ToolKeys(scope, container, tool, true)
            y = Grid(ctx, panel, keys, y, width, width >= 620 and 4 or 2)
            local note = P.Text(panel, "The game keeps the anchor, growth, spacing and icon limit for this row.", 16, y - 4, width)
            return y - 14 - math.ceil(note:GetStringHeight() or 14)
        end
        y = Grid(ctx, panel, Model.ToolKeys(scope, container, tool, true), y, width, 2)
        local message = container.key == "control"
        local note = P.Text(panel, message and "The game selects, filters and orders the auras in this row."
            or "A visible tracked slot can hide its matching icon here. Restricted auras stay visible.", 16, y - 4, width)
        return y - 14 - math.ceil(note:GetStringHeight() or 14)
    end
end

local function Parts(scope, container, tool)
    if Unsupported(scope, container) then
        return { { key = "unsupported:" .. container.key, build = function(_, panel, width)
            local note = P.Description(panel, "This aura row is unavailable for friendly NPCs.", 16, -8, width, Tr(container.label))
            return -24 - math.max(14, math.ceil(note:GetStringHeight() or 14))
        end } }
    end
    local parts, prefix = {}, Model.Prefix(scope, container)
    if container.kind == "native" then
        parts[#parts + 1] = { key = prefix .. tool, build = NativePart(scope, container, tool) }
        if tool == "layout" then
            for column, key in ipairs(Model.VisibilityKeys(scope, container)) do parts[#parts + 1] = NativeSwitch(key, column) end
        end
    elseif tool == "style" then
        AddStyle(parts, prefix)
    else
        parts[#parts + 1] = { key = prefix .. tool, build = function(ctx, panel, width, resize)
            return BuildTool(ctx, panel, width, scope, container, tool, resize)
        end }
    end
    return parts
end

local function Values(list, key, label)
    local values = {}
    for _, item in ipairs(list) do values[#values + 1] = { value = key and item[key] or item, text = label and label(item) or item.label } end
    return values
end

local function Kind()
    return Model.Container(view.container).kind
end

local function ToolValues(kind)
    return Values(Model.Tools[kind], nil, function(tool) return Model.ToolLabels[tool] end)
end

local function SetBarShown(bar, shown)
    bar:SetShown(shown)
    bar.label:SetShown(shown)
    for _, button in ipairs(bar.buttons) do button:SetShown(shown) end
end

-- MSUF's Container and Edit bars (7.0 hosts). select: shows the view.
local function Bars(ctx, body, width, select)
    local W, top = P.W, -28
    local function Bar(label, values, centerY, get, set)
        local bar = W.ScopeOverrideBar(ctx, body, { values = values, width = width + 32, startX = 88, maxRight = width + 12,
            label = label, labelWidth = 72,
            centerY = centerY, getValue = get, setValue = function(value)
                set(value)
                select()
            end })
        local metrics = bar:GetLayoutMetrics()
        return bar, metrics and metrics.bottomY or centerY - 14
    end
    local _, bottom = Bar("Container:", Values(Containers(), "key"), top, function() return view.container end,
        function(value) view.container, view.appearance, view.dotColors = value, false, false end)
    top = math.min(top - 34, bottom - 22)
    local tools, lowest = {}, top
    for _, kind in ipairs({ "native", "custom" }) do
        tools[kind], bottom = Bar("Edit:", ToolValues(kind), top, function() return Tool(Container()) end,
            function(value) view.tools[view.container], view.appearance, view.dotColors = value, false, false end)
        lowest = math.min(lowest, bottom)
    end
    return lowest - 2, function()
        for kind, bar in pairs(tools) do SetBarShown(bar, (kind == "native") == (Kind() == "native")
            and not Unsupported(Model.Scope(view.scope), Container())) end
    end
end

-- Hosts without that bar get the same three choices as dropdown rows.
local function Dropdowns(ctx, body, width, select)
    local function Row(key, label, values, get, set)
        local row = P.Meta(PAGE, ID, "action.auraWorkspace." .. key, "action", SECTION)
        row.id, row.label, row.kind, row.values, row.get = "auraWorkspace" .. key, Tr(label), "dropdown", values, get
        row.set = function(value)
            set(value)
            select()
        end
        return row
    end
    local rows = {
        Row("Container", "Container", function() return Values(Containers(), "key") end,
            function() return view.container end, function(value) view.container, view.appearance, view.dotColors = value, false, false end),
        Row("Tool", "Edit", function() return ToolValues(Kind()) end, function() return Tool(Container()) end,
            function(value) view.tools[view.container], view.appearance, view.dotColors = value, false, false end),
    }
    local grid = P.W.SettingsRows(ctx, body, { x = 16, y = -18, width = width, columns = width >= 560 and 3 or 1, rows = rows })
    return grid.bottomY, function() end
end

local function Footer(ctx, body, width, y, select)
    P.Button(ctx, body, "Global aura appearance", 16, y - 4, 170, function()
        view.appearance, view.dotColors = not view.appearance, false
        select()
    end, nil, P.Meta(PAGE, ID, "action.auraWorkspace.appearance", "action", SECTION))
    if not DotColors then return y - 36 end
    local nextRow = width < 370
    P.Button(ctx, body, "DoT health colors", nextRow and 16 or 194, y - 4 - (nextRow and 36 or 0), 168, function()
        view.dotColors, view.appearance = not view.dotColors, false
        select()
    end, function() return not Model.Scope(view.scope).helpful end, P.Meta(PAGE, ID, "action.auraWorkspace.dotColors", "action", SECTION))
    return y - (nextRow and 72 or 36)
end

local function Appearance(ctx, panel, width)
    local scope = Model.Scope(view.scope)
    local y = Heading(panel, "Shared aura appearance", -12, width)
    y = Grid(ctx, panel, Model.NativeShared, y, width, 2)
    y = Heading(panel, "Tracked auras", y - 8, width)
    y = Grid(ctx, panel, OwnKeys(scope, Model.AppearanceKeys), y, width, 2)
    if not P.NameplatesHostOptions.registered then return y end
    P.Button(ctx, panel, "Text Colors", 16, y - 8, 180, function()
        P.NameplateFonts.OpenColors("msufsuite.nameplates." .. Model.Own(scope, "auraTimeColor"))
    end)
    return y - 42
end

local function ContainerOf()
    return Model.Scope(view.scope), Model.Container(view.container)
end

-- The color shortcut lists the enemy type's aura colors and follows the type shown: a color's key is the key
-- of the same setting in the scope the workspace shows.
local function ColorShortcut(body)
    local colors, names = {}, {}
    local enemy = Model.Scope("enemy")
    for _, name in ipairs(Model.ColorKeys) do
        local rule = catalogRules[Model.Own(enemy, name)]
        if not P.NameplateFonts.OwnsColor(rule) then colors[#colors + 1], names[rule.key] = rule, name end
    end
    P.AttachRuleColors(body, Tr("Auras"), ID, colors, function(key)
        return Model.Own(Model.Scope(view.scope), names[key])
    end, nil, DotColors and function()
        return not Model.Scope(view.scope).helpful and DotColors.ColorTargets(view.scope) or {}
    end, DotColors and P.Suite.NameplateAuraColors.LIMIT + 2)
end

-- The DoT health colors of one plate type (enemy and neutral plates have them).
local function DotPart(scope)
    return { key = "dotColors:" .. scope.key, build = function(ctx, panel, width, resize)
        return DotColors.Build(ctx, panel, width, resize, scope.key)
    end }
end

local function Content(ctx, builder, body)
    local width = math.max(240, (P.HM.GetSectionWidth(body) or builder.width or 720) - 32)
    local built = {}
    local header = Card(body)
    header:SetPoint("TOPLEFT", body, "TOPLEFT", 0, 0)
    header:SetWidth(width + 32)
    local top, showTools
    local select
    local function Part(part)
        if not built[part.key] and not P.Combat() then
            local frame = part.column and CreateFrame("Frame", nil, body) or Card(body)
            frame:SetSize(part.column and width / 2 or width + 32, 100)
            local height = -part.build(ctx, frame, width, function(bottom)
                frame:SetHeight(-bottom)
                local entry = built[part.key]
                if entry then
                    entry.height = -bottom
                    if view.dotColors then select()
                    elseif frame:IsShown() then P.FinishBody(builder, body, select(true)) end
                end
            end)
            frame:SetHeight(height)
            built[part.key] = { frame = frame, height = height }
        end
        return built[part.key]
    end
    select = function(first)
        local scope, container = ContainerOf()
        local y, shown, cardY = top, {}, top
        local parts = view.dotColors and DotColors and { DotPart(scope) }
            or view.appearance and { { key = "appearance:" .. scope.key, build = Appearance } }
            or Parts(scope, container, Tool(container))
        for _, part in ipairs(parts) do
            local entry = Part(part)
            if entry then
                entry.frame:ClearAllPoints()
                if part.column then
                    local index = part.column - 1
                    local columnX = width >= 560 and index * (width / 2) or 0
                    local rowY = width >= 560 and 0 or index * entry.height
                    entry.frame:SetFrameLevel(header:GetFrameLevel() + 2)
                    entry.frame:SetPoint("TOPLEFT", body, "TOPLEFT", columnX, cardY - 37 - rowY)
                else
                    entry.frame:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
                    cardY, y = y, y - entry.height - 8
                end
                shown[entry] = true
            end
        end
        for _, entry in pairs(built) do entry.frame:SetShown(shown[entry] == true) end
        showTools()
        if not first then
            P.FinishBody(builder, body, y - 14)
            P.Refresh()
        end
        return y - 14
    end
    selectView = function() select() end
    if P.W.ScopeOverrideBar then
        top, showTools = Bars(ctx, header, width, selectView)
    else
        top, showTools = Dropdowns(ctx, header, width, selectView)
    end
    top = Footer(ctx, header, width, top - 8, selectView)
    header:SetHeight(-top + 4)
    top = top - 12
    ColorShortcut(body)
    return select(true)
end

-- Restore the original layout and the dragged position. The display
-- switches remain independent of a layout reset.
local function ResetView()
    if view.dotColors and DotColors then
        DotColors.ResetColors(view.scope)
        return true
    end
    local scope, container = ContainerOf()
    local prefix = Model.Prefix(scope, container)
    local rules = P.SectionRules(ID, prefix)
    if view.appearance then
        local keys = {}
        for _, list in ipairs({ Model.NativeShared, OwnKeys(scope, Model.AppearanceKeys), OwnKeys(scope, Model.ColorKeys) }) do
            for _, key in ipairs(list) do
                if not P.NameplateFonts.OwnsColor(catalogRules[key]) then keys[#keys + 1] = key end
            end
        end
        return P.ResetRules(ID, {}, nil, keys)
    end
    local offsets = container.kind == "native" and P.NameplateAuraPositionKeys(scope.key, { container.element })
    return P.ResetRules(ID, rules, nil, offsets or nil)
end

-- A search hit or a preview click on an aura setting opens its view. scopes: the plate types that list the
-- setting (the Blizzard visibility switches and the shared native rows belong to several).
local index
local function AddTarget(key, scope, container, tool, flags)
    local target = index[key]
    if target and not (flags and flags.replace) then
        target.scopes[scope.key] = true
        return
    end
    index[key] = { scope = scope.key, container = container, tool = tool, scopes = { [scope.key] = true },
        appearance = flags and flags.appearance, dotColors = flags and flags.dotColors }
end

local function BuildIndex()
    index = {}
    for _, scope in ipairs(Model.Scopes) do
        for _, key in ipairs(OwnKeys(scope, DOT_COLOR_NAMES)) do
            AddTarget(key, scope, "dots", "setup", { dotColors = true })
        end
        for _, list in ipairs({ Model.NativeShared, OwnKeys(scope, Model.AppearanceKeys), OwnKeys(scope, Model.ColorKeys) }) do
            for _, key in ipairs(list) do AddTarget(key, scope, "buff", "layout", { appearance = true }) end
        end
        for _, container in ipairs(Containers()) do
            for _, tool in ipairs(Model.Tools[container.kind]) do
                for _, key in ipairs(Model.ToolKeys(scope, container, tool)) do AddTarget(key, scope, container.key, tool) end
            end
            if container.kind == "dots" and not scope.helpful then
                for _, key in ipairs({ Model.Prefix(scope, container) .. "Source", Model.Own(scope, "auraSunder") }) do
                    AddTarget(key, scope, container.key, "whitelist", { replace = true })
                end
            end
        end
    end
end

function UI.PrepareSearch(key)
    if not index then BuildIndex() end
    local target = index[key]
    if not target then return end
    local workspace = P.NameplatesWorkspace
    local kind = workspace and workspace.Kind()
    local scope = target.scopes[kind] and kind or target.scope
    view.scope, view.container = scope, target.container
    view.tools[view.container], view.appearance, view.dotColors = target.tool, target.appearance == true, target.dotColors == true
    if workspace and kind ~= scope then workspace.Open(scope) end
    if P.ShowNameplatesAuraSample and (key:match("^enemyNpc") or key:match("^enemyPlayer")) then P.ShowNameplatesAuraSample(key) end
    if revealWorkspace then revealWorkspace() end
end

-- Whether Blizzard shows a kind of aura on the plate type, by any of its visibility switches.
local function NativeAny(scope, kind)
    for _, group in ipairs(Model.NativeGroups[scope.key]) do
        if Model.NativeShown(P.NameplatesPreviewState.View(scope.key), group, kind) then return true end
    end
    return false
end

function UI.Summary()
    local scope = Model.Scope(view.scope)
    if not P.Get(ID, "enabled") then return nil end
    local buffs, debuffs = NativeAny(scope, "Buffs"), NativeAny(scope, "Debuffs")
    if buffs and debuffs then return Tr("Buffs and debuffs") end
    if buffs then return Tr("Buffs") end
    if debuffs then return Tr("Debuffs") end
    if NativeAny(scope, "Control") then return Tr("Control effects") end
end

function UI.Build(ctx, builder, spec)
    local pageEntry = P.M.cache and P.M.cache[PAGE]
    selectView, revealWorkspace = nil, nil
    return P.LazySection(builder, SECTION, Tr(spec.title), spec.open == true, {
        head = P.NameplatesSectionsLayout.Header(ctx, spec, SECTION),
        content = function(body) return Content(ctx, builder, body) end,
        shell = function(body)
            revealWorkspace = function()
                if P.M.cache and P.M.cache[PAGE] ~= pageEntry or P.Combat() then return end
                local entry = P.HM.GetSectionEntry(body)
                local reveal = entry and P.HM.GetSectionEnsureVisible(entry)
                if reveal then reveal() end
                if not selectView then P.EnsureSectionContent(body) end
                if selectView then selectView() end
            end
            P.AttachSectionReset(ctx, body, Tr(spec.title), ResetView)
        end,
        finish = function(body, y) P.FinishBody(builder, body, y) end,
    })
end
