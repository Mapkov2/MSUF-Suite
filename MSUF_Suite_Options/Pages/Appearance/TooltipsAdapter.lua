local _, P = ...
-- The Tooltips editor's adapter (pattern v2): how the shared editor (Menu/Editor*.lua) reads,
-- writes, gates and finds the page's settings. The framework reads catalog rules of the
-- page's own module; the tooltip parts also hold rules of nine other catalog modules, card
-- fields and MSUF host settings (TooltipsKeys.lua). This file
--   * gives the rows their rule (Rule), value text (Format), control (CatalogRow, HostRow)
--     and switch (Presence, WritePresence) for every key kind;
--   * sends a tagged rule to its own module where the shared code asks with the page's
--     module id (P.RuleRow, P.RuleEnabled; untagged rules pass through unchanged);
--   * feeds both searches (HostLabels, HostAvailable, TargetKey: old identities land);
--   * says what keeps a part off (Blocker, ReasonText), what its Colors chip edits and what a
--     part applies to on a tab (AppliesText).
-- The preview hooks (Select, CurrentPart, SelectInPreview, OnScope) are the page's
-- (TooltipsPreviewHooks.lua). Nothing here runs per frame: all of it answers a paint or a click.
local M, Tr, Rows, Keys = P.M, P.Tr, P.TooltipRows, P.TooltipsKeys
local ID = "tooltipAppearance"
local mod = P.EditorRegistry.Module(ID)
local rows, registry, adapter = mod.rows, mod.registry, mod.adapter
local Adapter = {}
P.TooltipsAdapter = Adapter
-- The Look preset is the module rule itemTooltipStyle: a dropdown on the card, found by the search.
local PRESET_KEY = "itemTooltipStyle"

------------------------------------------------------------------ tagged rules
-- A position choice (a source's Position dropdown) moves the preview to that source while the Position
-- part is open: what you change is what the sample shows.
local function FollowSource(row, source)
    local write = row.set
    row.set = function(value)
        write(value)
        local preview = P.TooltipsPage.preview
        if preview and preview.root:IsVisible() and not P.Combat() and P.TooltipPreview.AnchorEditing(preview) then
            P.TooltipsPage.EditSource(source)
        end
    end
end

local BaseRuleRow = P.RuleRow
function P.RuleRow(pageKey, id, rule, keyFn, sectionId)
    local module, field, host = rule._tooltipModule, rule._tooltipCard, rule._tooltipHost
    if module then
        local row = BaseRuleRow(pageKey, module, rule, keyFn or P.TooltipPositionPreview.PointKey, sectionId)
        local source = row and P.TooltipPositionPreview.SourceOfKey(rule._tooltipKey)
        if source then FollowSource(row, source) end
        if row and rule._tooltipKey == "tooltipDetails:inspectHovered" then
            row.label = Tr("Inspect hovered players for item level")
        elseif row and rule._tooltipKey == "tooltipDetails:growth" then
            row.label = Tr("Anchor point")
        end
        return row
    end
    if field then
        local skin = select(2, Keys.Card())
        -- A section's ::: asks for the picker's target, as P.RuleRow gives it for a catalog color.
        if rule.color and rule.pickerEnabled then return Rows.ColorTarget(skin, field, sectionId) end
        local row = Rows.Card(skin, field, sectionId)
        if row then row.id = rule.key end
        return row
    end
    if host then return Adapter.HostRowData(host, sectionId, rule.key) end
    return BaseRuleRow(pageKey, id, rule, keyFn, sectionId)
end

local HOST_ANCHOR = { ["general.unitTooltipAnchor"] = true }
local HOST_KEY = "general.unitTooltipModifier"
-- The key to hold counts while a tooltip kind asks for it (3 in combat, 4 always).
P.Gates.tooltipVisibility = function(rule)
    if rule.key ~= "revealModifier" then return end
    for _, shows in ipairs({ "showItems", "showSpells", "showUnits" }) do
        local choice = P.Get("tooltipVisibility", shows)
        if choice == 3 or choice == 4 then return end
    end
    return false, (registry.Hint("T6"))
end
local BaseRuleEnabled = P.RuleEnabled
function P.RuleEnabled(id, rule, resolve, explain, editWhileOff)
    if rule._tooltipModule then
        return BaseRuleEnabled(rule._tooltipModule, rule, nil, explain, editWhileOff)
    end
    if rule._tooltipCard or rule._tooltipHost then
        if P.Combat() then return false, explain and Tr("Finish combat before editing the suite") or nil end
        local ready = rule._tooltipCard and Keys.Card() ~= nil or rule._tooltipHost and P.Suite.HostBridge.UnitFrameTooltipAPI()
        if not ready then return false, explain and Tr("Unavailable on this client.") or nil end
        -- MSUF's own unit frame tooltip position counts only while the Suite places tooltips (its Position row).
        if HOST_ANCHOR[rule.key] and P.Get("tooltipDetails", "enabled") == true then
            return false, explain and Tr("Set in \"%s\""):format(Tr("Position")) or nil
        end
        if rule.key == HOST_KEY and not Adapter.Holds(registry.Setting(HOST_KEY).requires) then
            return false, explain and Tr((registry.Hint("T6"))) or nil
        end
        return true
    end
    return BaseRuleEnabled(id, rule, resolve, explain, editWhileOff)
end

------------------------------------------------------------------ rows
local baseRule, baseChanged, baseFormat = rows.Rule, rows.Changed, rows.Format
local baseLook, baseCatalog, baseHost, baseReset = rows.LookValue, rows.CatalogRow, rows.HostRow, rows.Reset

local function Own(key) return Keys.Split(key) == "own" end

function rows.Rule(key)
    if Own(key) then return baseRule(key) end
    return Keys.Available(key) and Keys.Rule(key) or nil
end
-- Changed markers and resets follow the Look: the page's own rules through the framework, another
-- catalog module's rule through that module's Look (its preset value, else the default). Card
-- fields (their Look is the tooltip layout preset) and MSUF host settings show no marker.
local function ModuleLook(key)
    local kind, module, name = Keys.Split(key)
    local catalog = kind == "module" and P.catalog[module]
    local rule = catalog and catalog.rules[name]
    if not rule then return nil end
    local look = catalog.look
    local preset = look and look.presets and look.presets[P.Get(module, look.key)]
    local value = preset and preset[name]
    if value == nil then value = rule.default end
    return value, module, name
end

function rows.Changed(key)
    -- The preset writes the layout with it: no marker that would reset one without the other.
    if Own(key) then return key ~= PRESET_KEY and baseChanged(key) end
    local look, module, name = ModuleLook(key)
    if not module or P.Available(module) ~= true or not P.Edited(module, name) then return false end
    return not P.EditorSettingRows.SameValue(P.Get(module, name), look, P.catalog[module].rules[name])
end
function rows.ResetValues(key)
    if Own(key) then return P.Get(ID, key), baseLook(key) end
    local default, module, name = ModuleLook(key)
    if module then return P.Get(module, name), default end
end
function rows.LookValue(key)
    if Own(key) then return baseLook(key) end
    return (ModuleLook(key))
end
function rows.Format(key, value)
    if Own(key) then return baseFormat(key, value) end
    return Keys.Format(key, value)
end
-- One reset per module (P.ResetRules: one history step each).
function rows.Reset(keys)
    local own, modules, order = {}, {}, {}
    for _, key in ipairs(keys) do
        local _, module, name = ModuleLook(key)
        if Own(key) then own[#own + 1] = key
        elseif module then
            if not modules[module] then modules[module], order[#order + 1] = {}, module end
            table.insert(modules[module], name)
        end
    end
    local function Reset()
        local ok = #own > 0 and baseReset(own) or false
        for _, module in ipairs(order) do ok = P.ResetRules(module, nil, nil, modules[module]) or ok end
        return ok
    end
    if #order + (#own > 0 and 1 or 0) < 2 then return Reset() end
    return P.WithHistory(Tr("Reset"), "suite:tooltipAppearance.lines", Reset, "provider:MSUF_Suite")
end

-- A setting without its control here: its name, then MSUF's Misc tooltips page for a host
-- setting (the host has no tooltip API) or a note for a card field (no Tooltips engine yet).
local function MissingRow(env, row, key, kind)
    row.label = P.Text(row.frame, Keys.Label(key), 16, -4, env.controlWidth - 96)
    if kind ~= "host" then
        -- The note stands one line (16) under the name; the row ends as far under it as under a control.
        P.Text(row.frame, "Unavailable on this client or in combat.", P.T.indent, -20, env.controlWidth - P.T.indent)
        return -40
    end
    row.widgets[#row.widgets + 1] = P.Button(env.ctx, row.frame, Tr("Open in MSUF"), env.controlWidth - 72, 0, 88,
        function()
            if not P.Combat() then P.Suite.HostBridge.OpenExactMenuSetting(M, "opt_misc", "misc_tooltips", key) end
        end, nil, P.Meta(mod.page, mod.id, "link." .. key, "action", env.sectionId))
    return -P.EditorSettingRows.BUTTON_LINE
end

-- The Look row: the layout preset dropdown.
local function PresetRow(env, row, spec)
    local card, skin = Keys.Card()
    if not card then return MissingRow(env, row, PRESET_KEY, "card") end
    return rows.PlainRows(env, row, { Rows.Preset(skin) }, spec.keys)
end
rows.EDITORS.layoutPreset = PresetRow
adapter.BasicsRows = adapter.BasicsRows or {}
adapter.BasicsRows.layoutPreset = function()
    local card, skin = Keys.Card()
    return card and { Rows.Preset(skin) } or nil
end

-- A rule of another catalog module: its own grid row, identity and gate (msufsuite.<module>.<rule>).
function rows.CatalogRow(env, row, spec)
    local key = spec.keys[1]
    local kind, module = Keys.Split(key)
    if kind ~= "module" then return baseCatalog(env, row, spec) end
    local rule = rows.Rule(key)
    if not rule then return 0 end
    local y, entries = P.RuleGrid(env.ctx, row.frame, mod.page, module, { rows.Proxy(rule) }, 0, env.controlWidth, nil,
        env.sectionId, 1)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    -- Line options link to their module's tile on a separate line below the checkbox.
    local switch = registry.Setting(module .. ":enabled")
    if switch and switch.editor == "lines" and rule.key ~= "enabled" then
        row.needsY, row.needsKey = y, module .. ":enabled"
        return y - 18
    end
    return y
end

-- The MSUF host's unit-frame tooltip setting: its row, or nil without the host's API.
function Adapter.HostRowData(field, sectionId, key)
    local host = P.Suite.HostBridge.UnitFrameTooltipAPI()
    if not host then return nil end
    for _, spec in ipairs(Rows.hostSpecs) do
        if spec[1] == field then
            local data = Rows.Host(host, "unit_tooltips", spec)
            data.id, data.sectionId = key or data.id, sectionId or data.sectionId
            return data
        end
    end
end

-- Card fields (one Kit row each; line thickness a number field) and host settings.
function rows.HostRow(env, row, spec)
    local key = spec.keys[1]
    local kind, owner = Keys.Split(key)
    local data
    if kind == "card" then data = Rows.Card(select(2, Keys.Card()), owner, env.sectionId)
    elseif kind == "host" then data = Adapter.HostRowData(owner, env.sectionId, key) end
    if not data then
        if kind == "host" or kind == "card" then return MissingRow(env, row, key, kind) end
        return baseHost(env, row, spec)
    end
    if kind == "card" and owner == "paletteDirection" then
        local dirs = { vertical = 4, horizontal = 2, down = 8, left = 1 }
        local names = { [4] = "vertical", [2] = "horizontal", [8] = "down", [1] = "left" }
        local function Read() return dirs[data.get()] or 4 end
        local function Write(bit) data.set(names[bit]) end
        local function Enabled()
            local card = Keys.Card()
            return not P.Combat() and card and card.Setting("palette") and card.Setting("paletteGradient"), Tr("Shaded surfaces")
        end
        local function Meta(button, suffix)
            if suffix == "Up" then M.RegisterControlMetadata(button, data, data.label, "button") end
        end
        local _, height = P.MergedRows.DirectionPad(env.ctx, row.frame, 16, -4, env.controlWidth, {
            read = Read, write = Write, enabled = Enabled, meta = Meta, widgets = row.widgets, single = true,
        })
        return -10 - height
    end
    if data.kind == "number" then
        local y = rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = data.min,
            max = data.max, step = data.step, enabled = function() return not P.Combat() end })
        M.RegisterControlMetadata(row.box, data, data.label, "textinput")
        return y
    end
    local bottom = rows.PlainRows(env, row, { data }, spec.keys)
    if key == HOST_KEY then P.GateControls(env.ctx, ID, { { widget = row.widgets[#row.widgets], rule = rows.Rule(key) } }) end
    return bottom
end

------------------------------------------------------------------ presence
local function StyleToken(scope) return scope == "creature" and "unit" or scope or "item" end

local function Holds(condition, scope)
    if not condition then return true end
    local key, wanted = condition:match("^([^=]+)=(.+)$")
    if not key then return true end
    local value = Keys.Get((key:gsub("@", StyleToken(scope))))
    if value == nil then return false end
    if wanted == "true" or wanted == "false" then return value == (wanted == "true") end
    return ("|" .. wanted .. "|"):find("|" .. tostring(value) .. "|", 1, true) ~= nil
end
Adapter.Holds = Holds

local function OffValue(record)
    if record.off == nil then return false end
    return record.off
end

local function PresenceOn(key, record, value)
    local _, field = Keys.Split(key)
    if value == nil then value = Keys.Get(key) end
    if field == "unitHealth" then return value ~= nil and value ~= "hide" end
    if field == "unitHealthTextFormat" then
        local card = Keys.Card()
        return value ~= nil and value ~= "" and value ~= "off" or value == "" and card ~= nil and card.Setting("unitValueText") == true
    end
    if value == nil then return false end
    return value ~= OffValue(record)
end

-- The part's switch keys on this scope (their gates hold), whether it is on, whether they differ.
function rows.Presence(part, scope)
    local keys, on, differ = {}, nil, false
    for _, key in ipairs(registry.PresenceFor(part, scope)) do
        local record = registry.Setting(key)
        if record and rows.Rule(key) and Holds(record.gate, scope) then keys[#keys + 1] = key end
    end
    for index, key in ipairs(keys) do
        local record = registry.Setting(key)
        local state = PresenceOn(key, record)
        if index == 1 then on = state elseif state ~= on then differ, on = true, on or state end
    end
    -- The module's own answer for the whole part (REGISTRY_FORMAT's Presence) wins.
    local own = adapter.Presence and adapter.Presence(part, scope)
    if own ~= nil then on, differ = own == true, false end
    return keys, on, differ
end

local remembered = setmetatable({}, { __mode = "k" })
local function SwitchValue(key, record, on)
    local profile = P.Suite.DB
    local modes = remembered[profile]
    if not on then
        local current = Keys.Get(key)
        if PresenceOn(key, record, current) then
            modes = modes or {}
            modes[key], remembered[profile] = current, modes
        end
        return OffValue(record)
    end
    local last = modes and modes[key]
    if last ~= nil and PresenceOn(key, record, last) then return last end
    if record.on ~= nil then return record.on end
    local rule = Keys.Rule(key)
    if type(rule and rule.default) == "boolean" or record.off == nil then return true end
    return rule and rule.default ~= OffValue(record) and rule.default or 2
end

-- A line of the lines list (TooltipsLines.lua): whether it shows, and the write that turns it on or off.
function Adapter.LineOn(key)
    local record = registry.Setting(key)
    return PresenceOn(key, record)
end

function Adapter.WriteLine(key, on)
    if P.Combat() then return false end
    return Keys.Write({ [key] = SwitchValue(key, registry.Setting(key), on) })
end

function adapter.WritePresence(_, _, on, keys)
    if P.Combat() then return false end
    -- Unit bars are outside the look. Returning to the original state restores even an absent field.
    local key = keys[1]
    if key == "skin:theme.tooltipLayout.unitHealth" or key == "skin:theme.tooltipLayout.unitPower" then
        local profile, field = P.S.Config(ID), select(2, Keys.Split(key))
        local layout = P.Suite.CopyValue(profile.tooltipLayout)
        local switches, db = P.Suite.ProfileWorkbenchBridge.partSwitches, P.Suite.DB
        local saved, record = switches[db] or {}, registry.Setting(key)
        local previous, configured = saved[field], true
        if PresenceOn(key, record) == on then return true end
        if previous and layout[field] == previous.applied then
            layout[field] = previous.mode
            configured = previous.configured or next(layout) ~= nil
        else
            local value = on and (record.on or true) or OffValue(record)
            local other = saved[field == "unitPower" and "unitHealth" or "unitPower"]
            local initial = profile.configured
            if other then initial = other.configured end
            previous = { mode = layout[field], configured = initial, applied = value }
            layout[field] = value
        end
        return P.WithHistory(Tr(Keys.Label(key)), "suite:" .. key, function()
            local ok, reason = P.S.SetMany(ID, { tooltipLayout = layout, configured = configured })
            if ok then
                saved[field] = previous
                switches[db] = next(saved) and saved or nil
            end
            return ok, reason
        end, "provider:MSUF_Suite")
    end
    local values = {}
    for _, key in ipairs(keys) do
        local record = registry.Setting(key)
        if record then values[key] = SwitchValue(key, record, on) end
    end
    if not next(values) then return false end
    return Keys.Write(values)
end

------------------------------------------------------------------ blockers
local LOOT_STYLE = "skin:theme.tooltipLayout.lootStyle"

-- What keeps a part off apart from its own switch: a setting key, or nil.
function adapter.Blocker(_, part)
    local scope = P.EditorRegistry.Scope(mod)
    for _, key in ipairs((rows.Presence(part, scope))) do
        local record = registry.Setting(key)
        local need = record.requires and record.requires:match("^([^=]+)=")
        if need and not Holds(record.requires, scope) then return need end
    end
    local card = Keys.Card()
    -- The Loot tooltip draws the item level and type only in the Tooltip builder style.
    if part.key == "meta" and scope == "loot" and card and card.TypeStyle("loot") ~= "custom" then return LOOT_STYLE end
    if part.key == "healthText" and card and card.Setting("unitHealth") ~= "show" then return "skin:theme.tooltipLayout.unitHealth" end
    if part.key == "powerText" and card then
        if not card.Setting("unitPower") then return "skin:theme.tooltipLayout.unitPower" end
        if not card.Setting("unitValueText") then return "skin:theme.tooltipLayout.unitValueText" end
    end
    if part.key == "health" and card and card.Setting("unitHealth") == "native" and Holds("tooltipDetails:enabled=true")
        and Holds("tooltipDetails:hideHealth=true") then return "tooltipDetails:hideHealth" end
end

function adapter.ReasonText(reason)
    local label = type(reason) == "string" and Keys.Label(reason)
    if label then return Tr("Off because: %s"):format(Tr(label)) end
    return Tr("Unavailable with the current settings.")
end

------------------------------------------------------------------ search
-- growth has its row's name, so its one search entry also holds cursorPoint.
adapter.HostLabels = setmetatable({ ["tooltipDetails:growth"] = "Anchor point" }, { __index = function(_, key) return Keys.Label(key) end })
adapter.LinkLabels = adapter.HostLabels
function adapter.HostAvailable(key) return not Own(key) and Keys.Available(key) end
-- The Look preset is a hidden catalog rule with a row here.
function adapter.SearchHidden(_, key) return key == PRESET_KEY end
-- Words the lines and positions are found by besides their names (the lines are one part now).
adapter.Words = {
    tooltip = "module switch look details detail key layout preset custom colors",
    header = "accent line rule texture card background",
    lines = "titles realm faction guild rank pvp class icons combat status target specialization zone mount classification " ..
        "threat forces maximum stack icon id ids item counts mythic score auction price gathering skill targeted by order " ..
        "inspect self",
    -- "where tooltips appear": the part's former name.
    position = "where tooltips appear cursor fixed corner growth world units objects unit frames buttons windows side offset position",
    visibility = "hide reveal key ctrl alt shift in combat",
    -- The parts list's former group title.
    health = "unit bars", healthText = "unit bars", power = "unit bars", powerText = "unit bars",
}

-- Old identities: msufsuite.skin.theme.tooltipLayout.<field>, msufsuite.<module>.<rule>,
-- msufsuite.skin.<host field> (the old Unitframe tooltips rows) and general.<host field>.
function adapter.TargetKey(target)
    local setting = type(target) == "table" and target.settingKey
    if type(setting) ~= "string" then return nil end
    local key = setting:match("^general%.") and setting
    local rest = setting:match("^msufsuite%.(.+)$")
    if rest then
        local field = rest:match("^skin%.(theme%.tooltipLayout%..+)$")
        local host = rest:match("^skin%.(unitTooltip%a+)$")
        local module, rule = rest:gsub("^tooltipVisibility%.hide", "tooltipVisibility.show"):match("^(%w+)%.(.+)$")
        key = field and ("skin:" .. field) or host and ("general." .. host) or module and (module .. ":" .. rule)
    end
    return key and registry.Setting(key) and key or nil
end

------------------------------------------------------------------ chips
-- The part's colors in one picker (the ::: in the inspector header, their only entry): the card
-- colors through their rows (one Kit.Change each), the page's own color rules. None of the other
-- tooltip modules has a color rule.
function adapter.Colors(part, scope)
    local rules, card = {}, {}
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            local rule = rows.Rule(key)
            if rule and rule.color and rule._tooltipCard then card[#card + 1] = rule._tooltipCard
            elseif rule and rule.color and not rule._tooltipModule and not rule._tooltipHost and not registry.Dropped(key) then
                rules[#rules + 1] = rule
            end
        end
    end
    if #rules == 0 and #card == 0 then return nil end
    return rules, nil, function()
        local skin, targets = select(2, Keys.Card()), {}
        for _, field in ipairs(card) do targets[#targets + 1] = Rows.ColorTarget(skin, field) end
        return targets
    end
end

------------------------------------------------------------------ applies to
local ALL_SCOPE = "all"

-- The tooltip kinds any setting of the part on `scope` reaches (the Items part's Type row also reaches Spells).
local function Reached(part, scope)
    local reached = {}
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            local _, bits = registry.Setting(key)
            for _, kind in ipairs(registry.Scopes()) do
                if kind ~= ALL_SCOPE and registry.HasScope(bits, kind) then reached[kind] = true end
            end
        end
    end
    return reached
end

-- State the kinds only when these settings affect other kinds too (Units and Enemy unit share their bars):
-- "Applies to: Items, Spells and Loot tooltips".
function adapter.AppliesText(part, scope)
    if scope == ALL_SCOPE then return end
    local labels, names, reached = mod.spec.scopeLabels, {}, Reached(part, scope)
    for _, kind in ipairs(registry.Scopes()) do
        if reached[kind] then names[#names + 1] = Tr(labels[kind]) end
    end
    if #names < 2 then return end
    local last = table.remove(names)
    return Tr("Applies to: %s and %s tooltips"):format(table.concat(names, ", "), last)
end
