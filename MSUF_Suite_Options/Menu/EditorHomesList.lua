local _, P = ...
-- The parts list of a homes page (EditorHomes.lua): one flat row per home with its grey sub-line and the switch
-- of its `switch` part (the page's own parts model answers for it) or how many of its parts are on. No group
-- headings, counts, All | On filter or pinned row. adapter.HomesDimmed = { title, Key(ui, home, scope) -> the
-- setting that keeps the home off now }: those homes list below a line with the title, muted and clickable.
-- adapter.HomesTab(ui) / SetHomesTab(ui, tab): a home with data tab = id lists only on that page tab; a jump to
-- a part of another tab switches first. Also the picker tiles of a picker home and the accordion headings
-- (a switch or the first row's value in grey, the ::: of the section's colors).
local M, T, Tr = P.M, P.T, P.Tr
local List = P.ElementList
local HomesList = {}
P.EditorHomesList = HomesList
local TILE_H, TILE_GAP, TICK = 32, 6, 14
local MAIN, DIM = "homes", "dimmed"

local function Scope(mod) return P.EditorRegistry.Scope(mod) or "all" end

-- The setting that keeps the home off on this scope (adapter.HomesDimmed), or nil.
local function Dimmed(mod, ui, home)
    local dim = mod.adapter.HomesDimmed
    return dim and dim.Key(ui, home, Scope(mod)) or nil
end

-- Whether the home lists on the page tab that shows (a home without data tab lists on every tab).
function HomesList.OnTab(mod, ui, home)
    local tab = mod.adapter.HomesTab
    return home.tab == nil or tab == nil or tab(ui) == home.tab
end
local OnTab = HomesList.OnTab

-- Opens the page tab of a part's home, or of `home` (a setting placed in another home), when another tab shows
-- (adapter.SetHomesTab; also away from a page tab that is not a homes tab, like a Looks tab).
function HomesList.ShowTab(mod, ui, part, home)
    local homes = P.EditorHomes.Of(mod)
    home = home or homes and part and homes.HomeOf(part)
    local set = mod.adapter.SetHomesTab
    if home and home.tab and set and not OnTab(mod, ui, home) then set(ui, home.tab) end
end

-- Whether a home shows a row, tile or editor on a scope, its list switch included (its plans are cached): a home
-- without is not listed there.
function HomesList.Shows(mod, home, scope, variant)
    if #mod.homes.PartsOn(home, scope) == 0 then return false end
    local switch = home.switch and mod.registry.Part(home.switch)
    if switch and mod.registry.HasScope(switch.applies, scope) and #mod.registry.PresenceFor(switch, scope) > 0 then
        return true
    end
    for _, group in ipairs(mod.homes.Sections(home.panel, scope, variant)) do
        if group.id ~= "picker" and (#group.plan > 0 or group.dotColors) then return true end
    end
    return false
end

local function Applies(mod, ui, home)
    return OnTab(mod, ui, home) and HomesList.Shows(mod, home, Scope(mod), mod.rows.SuiteFont())
end

-- The part a click on the home selects: the one in focus when it is in the home, else the home's switch part,
-- else its first part on the scope.
local function FocusPart(mod, ui, home)
    local current = mod.inspector.Part(ui)
    if current and mod.homes.HomeOf(current) == home and not home.picker then return current end
    local parts = mod.homes.PartsOn(home, Scope(mod))
    local switch = home.switch and mod.registry.Part(home.switch)
    if switch and mod.registry.HasScope(switch.applies, Scope(mod)) then return switch end
    if home.picker and current and mod.homes.HomeOf(current) == home then return current end
    return parts[1]
end
HomesList.FocusPart = FocusPart

-- The row's grey text: the value of the home's `value` setting, else "N on" (how many of its parts with a switch are
-- on), nothing where no part has one.
local function CountText(mod, home)
    local scope, count, switches = Scope(mod), 0, false
    local key = home.value and mod.homes.KeyOn(home, home.value, scope)
    if key then return mod.rows.Format(key) end
    for _, part in ipairs(mod.homes.PartsOn(home, scope)) do
        if mod.homes.HomeOf(part) == home and #mod.registry.PresenceFor(part, scope) > 0 then
            switches = true
            if select(2, mod.rows.Presence(part, scope)) == true then count = count + 1 end
        end
    end
    return switches and Tr("%d on"):format(count) or ""
end

local function BaseDefs(base)
    local byKey = {}
    for _, def in ipairs(base.LIST or {}) do byKey[def.key] = def end
    if base.GLOBAL then byKey[base.GLOBAL.key] = base.GLOBAL end
    return byKey
end

local function Defs(mod, base)
    local list, byKey = {}, BaseDefs(base)
    for _, home in ipairs(mod.homes.List()) do
        local own = home.switch and byKey[home.switch]
        local key = own and home.switch or "home:" .. home.key
        list[#list + 1] = { key = key, group = MAIN, home = home, base = own, label = home.label, sub = home.sub }
        if mod.adapter.HomesDimmed then
            list[#list + 1] = { key = key .. ":dim", group = DIM, home = home, dim = true, base = own, label = home.label, sub = home.sub }
        end
    end
    return list
end

local function Bound(mod, base, model)
    function model.Applies(ui, def)
        if not Applies(mod, ui, def.home) then return false end
        return (Dimmed(mod, ui, def.home) ~= nil) == (def.dim == true)
    end
    function model.Presence(ui, def)
        if def.base then return base.Presence(ui, def.base) end
    end
    function model.On(ui, def, key, on)
        if def.dim then return false, Dimmed(mod, ui, def.home) end
        if def.base then return base.On(ui, def.base, key, on) end
        return true
    end
    function model.Blocker(ui, def) return def.base and base.Blocker(ui, def.base) or nil end
    function model.Locked(ui, def, ...) return def.base and base.Locked(ui, def.base, ...) or nil end
    function model.SetPresence(ui, def, on) return def.base ~= nil and base.SetPresence(ui, def.base, on) end
    -- A dimmed home keeps its part switch (muted): the setting stays reachable while the name shows alone.
    function model.Control(def) return (not def.dim or def.base) and "switch" or nil end
    local presenceLabel, hover = base.PresenceLabel or function() end, base.Hover or function() end
    function model.PresenceLabel(ui, def)
        if def.base then return presenceLabel(ui, def.base) end
        return CountText(mod, def.home)
    end
    function model.Hover(ui, def, entering)
        if def.base then hover(ui, def.base, entering) end
    end
end

-- The list model of a homes page around the page's parts model `base` (its Presence, On, Locked and SetPresence
-- answer for a home's switch part).
function HomesList.Model(mod, base)
    local dim = mod.adapter.HomesDimmed
    local model = { GROUPS = { { id = MAIN, title = "", bare = true } }, LIST = Defs(mod, base), SEARCH = base.SEARCH,
        OPTIONS = { switches = true, dimOff = true, keyboard = true, noEye = true, titleRole = "card" }, ReasonText = base.ReasonText,
        Enter = base.Enter, Register = base.Register or function() end, Layer = base.Layer, SelectGlobal = base.SelectGlobal,
        parts = base }
    if dim then model.GROUPS[2] = { id = DIM, title = dim.title, caption = true } end
    Bound(mod, base, model)
    local function HomeDef(ui, home)
        local dimmed = home and Dimmed(mod, ui, home) ~= nil
        for _, def in ipairs(model.LIST) do
            if def.home == home and (def.dim == true) == dimmed then return def end
        end
    end
    function model.Current(ui)
        local part = mod.inspector.Part(ui)
        return HomeDef(ui, part and mod.homes.Shown(ui, part))
    end
    -- The row of a part the preview hovers (List.Link): its home's.
    function model.LinkDef(ui, def)
        local part = not def.home and mod.registry.Part(def.key)
        return part and HomeDef(ui, mod.homes.HomeOf(part)) or def
    end
    function model.Inspect(ui, def, show)
        local part = FocusPart(mod, ui, def.home)
        if not part then return false end
        return mod.nav.SelectPart(part.key, { show = show, view = show })
    end
    function model.Label(def) return def.label end
    -- The list's heading: the shown tab (the scope's label), else the module's title.
    function model.Title()
        local labels, scope, catalog = mod.spec.scopeLabels, P.EditorRegistry.Scope(mod), P.catalog[mod.id]
        local label = scope and (type(labels) == "function" and labels(scope) or type(labels) == "table" and labels[scope])
        return Tr(label or catalog and catalog.title or mod.id)
    end
    function model.RightClickDiffers() return false end
    function model.OpenLayer() end
    return model
end

------------------------------------------------------------------ picker
-- The tiles of a picker home: one per part on the scope, its tick the part's switch; a click on the tile picks
-- the part (its settings show below), a click on the tick switches it.
-- Whether a part's switch settings can be written now: one decides, out of combat, and the module (or the setting a
-- rule waits for) lets it change, as the parts list's switch.
local function Writable(mod, keys)
    if P.Combat() or #keys == 0 then return false end
    local rule = mod.rows.Rule(keys[1])
    return rule ~= nil and P.RuleEnabled(mod.id, rule) == true
end

-- A tile's tick: shown for a part with a switch setting this client keeps, taking clicks while one of them decides
-- now (a gate that does not hold leaves nothing to write). Returns shown, enabled, on.
local function TickState(mod, part, scope)
    local registry, any = mod.registry, false
    for _, key in ipairs(registry.PresenceFor(part, scope)) do
        any = any or not registry.Dropped(key) and mod.rows.Rule(key) ~= nil
    end
    local keys, on = mod.rows.Presence(part, scope)
    return any, any and Writable(mod, keys), on == true
end

local function PaintPick(mod, tile, focus, scope)
    local shown, enabled, on = TickState(mod, tile.part, scope)
    local accent = T.colors.accent or T.colors.text
    tile.fill:SetColorTexture(accent[1], accent[2], accent[3], tile.part == focus and 0.22 or 0)
    tile.tick:SetShown(shown)
    List.PaintSwitch(tile.tick, on, enabled)
end

local function PickTile(mod, env, row, part, width)
    local scope = env.scope
    local tile = T.Button(row.frame, Tr(mod.registry.Label(part, scope) or part.label), width, TILE_H)
    tile.part = part
    tile.fill = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
    tile.fill:SetAllPoints(tile)
    tile:SetScript("OnClick", function()
        if not P.Combat() then mod.nav.SelectPart(part.key, { view = true }) end
    end)
    local holder = { texts = { presenceTitle = "On", presenceHelp = "Turning it off keeps its settings." }, ui = env.ui,
        model = { Presence = function() return true, select(2, mod.rows.Presence(part, scope)) == true end,
            Locked = function() return not select(2, TickState(mod, part, scope)) or nil end,
            SetPresence = function(_, _, on) return mod.rows.SetPresence(part, scope, on) end } }
    tile.tick = List.Switch(holder, tile, part)
    tile.tick:SetScale(TICK / tile.tick:GetHeight())
    return tile
end

function HomesList.PickerRow(mod, env, row, spec)
    local parts = {}
    for _, part in ipairs(mod.homes.PartsOn(spec.home, env.scope)) do
        if mod.homes.HomeOf(part) == spec.home then parts[#parts + 1] = part end
    end
    local columns = 3
    local width = math.floor((env.controlWidth - TILE_GAP * (columns - 1)) / columns)
    local tiles = {}
    for index, part in ipairs(parts) do
        local tile = PickTile(mod, env, row, part, width)
        local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
        tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + column * (width + TILE_GAP), -line * (TILE_H + TILE_GAP))
        tiles[index], row.widgets[#row.widgets + 1] = tile, tile
    end
    local function Paint()
        local focus = env.ui and mod.inspector.Part(env.ui)
        for _, tile in ipairs(tiles) do PaintPick(mod, tile, focus, env.scope) end
    end
    Paint()
    M.TrackRefresh(env.ctx, Paint)
    -- EditorAllSettings repaints it on every layout: a new part in focus moves the highlight at once.
    row.repaint = Paint
    return -(math.ceil(#parts / columns) * (TILE_H + TILE_GAP))
end

------------------------------------------------------------------ headings
-- The part whose own switch `key` is on the scope (its presence setting), or nil.
local function SwitchPart(mod, key, scope)
    local part = mod.registry.PartOf(key)
    for _, other in ipairs(part and mod.registry.PresenceFor(part, scope) or {}) do
        if other == key then return part end
    end
end

-- The heading switch's state: a part's switch goes through its presence (both keys of a two-key part, the gate), any
-- other on/off setting through its own value. Returns on, enabled.
local function SwitchState(mod, header)
    local part, scope = header.homePart, header.homeScope
    if part then
        local keys, on = mod.rows.Presence(part, scope)
        return on == true, Writable(mod, keys)
    end
    local rule = mod.rows.Rule(header.homeKey)
    return P.Get(mod.id, header.homeKey) == true, not P.Combat() and rule ~= nil and P.RuleEnabled(mod.id, rule) == true
end

local function HeaderSwitch(mod, header)
    local holder = { texts = { presenceTitle = "On", presenceHelp = "Turns this on or off." }, model = {} }
    holder.model.Presence = function() return header.homeKey, (SwitchState(mod, header)) end
    holder.model.Locked = function() return not select(2, SwitchState(mod, header)) or nil end
    -- A part's switch goes the way its list row went: the page's parts model (it repaints the preview at once).
    holder.model.SetPresence = function(_, _, on)
        local part, ui = header.homePart, mod.nav.ui
        local base = part and P.EditorChips.PartsModel(ui)
        local def = base and base.SetPresence and BaseDefs(base)[part.key]
        local done
        if def then
            done = base.SetPresence(ui, def, on == true)
        elseif part then
            done = mod.rows.SetPresence(part, header.homeScope, on == true)
        else
            done = P.Set(mod.id, header.homeKey, on == true)
        end
        List.PaintSwitch(header.homeSwitch, SwitchState(mod, header))
        return done
    end
    header.homeSwitch = List.Switch(holder, header, {})
    header.homeSwitch:ClearAllPoints()
    header.homeSwitch:SetPoint("RIGHT", header.count, "RIGHT", 0, 0)
end

-- A home accordion's heading: its switch (a section switch that is a part's switch or an on/off setting; a setting
-- of more choices shows its value), else its first row's value, muted. Returns true when it painted the heading
-- (EditorAllSettings' PaintHeader leaves it then).
function HomesList.PaintHeader(mod, group)
    local registry = group.registry
    if not (registry and registry.section) then return false end
    local header, key, scope = group.header, registry.switchKey, Scope(mod)
    local part = key and SwitchPart(mod, key, scope)
    local rule = key and not part and mod.rows.Rule(key)
    local switch = part ~= nil or rule and type(rule.default) == "boolean"
    if header.homeSwitch then header.homeSwitch:SetShown(switch == true) end
    if switch then
        if not header.homeSwitch then HeaderSwitch(mod, header) end
        header.homeKey, header.homePart, header.homeScope = key, part, scope
        group.count:SetText("")
        List.PaintSwitch(header.homeSwitch, SwitchState(mod, header))
        return true
    end
    if rule then
        group.count:SetText(mod.rows.Format(key))
        return true
    end
    local text = ""
    if group.style == "fold" and not group.open then
        local spec = group.plan and group.plan[1]
        local first = spec and not spec.editor and spec.keys[1]
        if first and not first:find(".", 1, true) and mod.rows.Rule(first) then text = mod.rows.Format(first) end
    end
    group.count:SetText(text)
    return true
end

------------------------------------------------------------------ colors
-- A section's colors (EditorHomes group.dotColors) behind MSUF's ::: at the right end of its heading: one picker, each
-- color written as its row would (P.RuleRow, adapter.HostColor). A color a showWhen leaves out is not listed; dots
-- with no usable color are greyed, the reason in the tooltip.
local function ColorTargets(mod, colors, scope)
    local targets, shown, keyFn = {}, mod.adapter.RowShown, mod.adapter.KeyFn
    for _, spec in ipairs(colors.specs) do
        local listed = not (shown and shown(spec, scope) == false)
        -- A host color: one target per control (the keys of one spec share it), as its row had.
        for _, target in ipairs(listed and spec.record.color and P.EditorChips.HostTargets(mod, { spec.keys[1] })() or {}) do
            targets[#targets + 1] = target
        end
        for _, key in ipairs(listed and not spec.record.color and spec.keys or {}) do
            local rule = mod.rows.Rule(key)
            local proxy = mod.rows.Proxy(rule)
            proxy.inlineColorPage = mod.page
            local row = P.RuleRow(mod.page, mod.id, proxy, keyFn, mod.rows.SectionId(spec.part, spec.registryGroup))
            if row and row.get and row.set then
                targets[#targets + 1] = { label = row.label, settingKey = "msufsuite." .. mod.id .. "." .. key, get = row.get,
                    set = row.set, isEnabled = function() return P.RuleEnabled(mod.id, rule, keyFn) == true end }
            end
        end
    end
    return targets
end

-- Whether a color of the section can change now; else why not.
local function Usable(mod, colors, scope)
    if P.Combat() then return false, P.StatusLine("combat") end
    local shown, keyFn, why = mod.adapter.RowShown, mod.adapter.KeyFn, nil
    for _, spec in ipairs(colors.specs) do
        local listed = not (shown and shown(spec, scope) == false)
        if listed and spec.record.color then
            local target, reason = mod.adapter.HostColor(spec.keys[1], spec.record)
            if target then return true end
            why = why or reason or Tr("This color is unavailable with the current settings.")
        end
        if not listed then why = why or Tr("Not used with the current settings.") end
        for _, key in ipairs(listed and not spec.record.color and spec.keys or {}) do
            local on, reason = P.RuleEnabled(mod.id, mod.rows.Rule(key), keyFn, true)
            if on then return true end
            why = why or reason
        end
    end
    return false, why
end

local function NewDots(mod, header)
    local dots
    dots = P.EditorChips.Dots(header, function()
        return dots.greyed and dots.reason or Tr("Open the colors used in this area.")
    end)
    dots:SetScript("OnClick", function(self)
        local group = header.colorGroup
        if P.Combat() or self.greyed or not group then return end
        P.OpenRuleColors(self, group.title, mod.id, {}, nil, function() return ColorTargets(mod, group.dotColors, Scope(mod)) end)
    end)
    header.colorDots = dots
    return dots
end

-- The heading's ::: , left of its switch or value: shown while the section has colors, greyed while none can change.
function HomesList.PaintColors(mod, group)
    local header, colors = group.header, group.registry.dotColors
    local dots = header.colorDots or colors and NewDots(mod, header)
    if not dots then return end
    dots:SetShown(colors ~= nil)
    header.colorGroup = colors and group.registry
    local switch = header.homeSwitch
    dots:ClearAllPoints()
    dots:SetPoint("RIGHT", switch and switch:IsShown() and switch or header.count, "LEFT", -4, 0)
    header.title:SetPoint("RIGHT", colors and dots or header.count, "LEFT", -6, 0)
    if not colors then return end
    local usable, why = Usable(mod, colors, Scope(mod))
    dots.greyed, dots.reason = not usable or nil, why
    dots:SetAlpha(usable and 0.88 or 0.38)
end

-- A jump to a color behind a section's ::: (a search hit, a link): its dots pulse. True when the section holds `key`.
function HomesList.FlashColor(group, key, quiet)
    local colors = group.registry.dotColors
    for _, candidate in ipairs(colors and colors.keys or {}) do
        if candidate == key then
            if not quiet then P.EditorChips.FlashWidget(group.header.colorDots, "warning") end
            return true
        end
    end
    return false
end

function HomesList.Bind(mod, homes)
    homes.ListModel = function(base) return HomesList.Model(mod, base) end
end
