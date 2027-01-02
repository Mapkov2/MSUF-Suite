local _, P = ...
-- The Action bars page on the shared editor shell (pattern v2): the adapter
-- (Menu/EditorShell.lua names the hooks) and the inline editors the registry
-- names (ActionBarsRegistryData.lua `editor = "<id>"`). The scope is the top
-- bar's tab: "all" (All bars, the shared settings) or a bar ("bar1".."bar12",
-- that bar's own settings); the preview (ActionBarsPreview.lua)
-- selects parts through ActionBarsPreviewMeta.lua's handles. Nothing here runs
-- per frame: rows build when their group first opens, repaints follow writes.
local Suite, S, T, Tr, HM = P.Suite, P.S, P.T, P.Tr, P.HM
local ID, PAGE = "actionbars", "suite_actionbars"
local Adapter = { Editors = {}, Overlays = nil }
P.ActionBarsAdapter = Adapter

-- The shared tab owns the style. Only an individual bar has a count and rows.
local barLabels = { actionBar = "Buttons & rows", buttons = "Size & empty slots", keybind = "Keybind text" }
function Adapter.PartLabel(part, scope)
    if scope and scope ~= "all" then return barLabels[part.key] end
end

-- Keep the scope beside the controls while moving between otherwise identical bar tabs.
function Adapter.AppliesText(part, scope)
    if scope and (scope == "all" or part.key ~= "actionBar") then return P.ActionBarsScopeLabel(scope) end
end

function Adapter.Proxy(proxy, rule)
    if rule.key:match("^bar%d+UseGlobalVisibility$") then proxy.label = "Show this bar" end
end

local function Module() return P.EditorRegistry.Module(ID) end
local function Rule(key) return P.catalog[ID].rules[key] end

-- The bar the preview draws: the selected bar tab, else (All bars) the last
-- bar tab shown, bar 1 before any.
local lastBar = 1
function Adapter.Bar()
    local scope = P.EditorRegistry.Scope(Module())
    local index = tonumber(type(scope) == "string" and scope:match("^bar(%d+)$"))
    if index then lastBar = index end
    return index or lastBar
end
-- Whether the All bars tab (the shared settings) shows.
function Adapter.AllBars()
    local scope = P.EditorRegistry.Scope(Module())
    return scope == nil or scope == "all"
end

-- Jump to the original button settings for the selected bar.
local function ButtonShortcut(id, label, suffix)
    return { id = id, label = label, tooltip = { label }, click = function()
        if not Adapter.AllBars() then Module().nav.Reveal("bar" .. Adapter.Bar() .. suffix) end
    end }
end
local emptySlots = { ButtonShortcut("emptySlots", "Empty slots", "ShowEmpty") }
function Adapter.Actions(part, scope)
    if not scope or scope == "all" then return end
    if part.key == "visibility" then return emptySlots end
end

-- The tab a part (or one of its groups) opens on: the current one when it has
-- settings there, else All bars, else the bar the preview draws, else its first tab.
local function TabOf(registry, part, group)
    local function Holds(scope)
        if group then return #registry.SettingsFor(part, group, scope) > 0 end
        return registry.HasScope(part.applies, scope)
    end
    local current = P.EditorRegistry.Scope(Module())
    for _, scope in ipairs({ current, "all", "bar" .. Adapter.Bar() }) do
        if scope and Holds(scope) then return scope end
    end
    for _, scope in ipairs(registry.Scopes()) do
        if Holds(scope) then return scope end
    end
end
function Adapter.ScopeFor(part)
    local registry = Module().registry
    part = registry.Part(part)
    return part and TabOf(registry, part) or P.EditorRegistry.Scope(Module())
end

-- Whether a setting is on the current tab (the preview edits only those).
function Adapter.OnTab(key)
    local registry = Module().registry
    local record, bits = registry.Setting(key)
    local scope = P.EditorRegistry.Scope(Module()) or "all"
    return record ~= nil and registry.HasScope(bits, scope)
end

local function Available(index)
    return not S.ActionBarAvailable or S.ActionBarAvailable(index) and true or false
end
local function BarOff(index, config)
    return Suite.ActionBarVisibilityMode(config or S.Config(ID), index) == Suite.ActionBarEnum.VISIBILITY.NEVER
end
Adapter.Available, Adapter.BarOff = Available, BarOff

-- A quick switch hides a bar without discarding its combat or mouseover rule
-- (the resume mode is a hidden profile setting; Core/Bindings.lua toggles the same way).
function Adapter.SetBarOn(index, on)
    local values = Suite.ActionBarSwitchValues(S.Config(ID), index, on)
    if values then return P.SetMany(ID, values) end
    return false
end

-- The bar switches' reset ("..." menu): the module switch and every bar's switch.
function Adapter.ResetQuick()
    local keys = { "enabled" }
    if P.Get(ID, "globalVisibility") == Suite.ActionBarEnum.VISIBILITY.NEVER then
        keys[#keys + 1] = "globalVisibility"
    end
    for index = 1, Suite.ActionBarCount do
        keys[#keys + 1] = "bar" .. index .. "Visibility"
        keys[#keys + 1] = "bar" .. index .. "ResumeVisibility"
    end
    return P.ResetRules(ID, {}, nil, keys)
end

-- Keep the complete visibility rule, including the conditions that hide an otherwise visible bar.
local KEEP_ON_BAR_RESET = { ResumeVisibility = true, UseGlobalVisibility = true, HideGamepad = true, GroupOnly = true }
for _, suffix in ipairs(Suite.ActionBarVisibilitySuffixes) do KEEP_ON_BAR_RESET[suffix] = true end
-- Bar 1's own settings outside its catalog section (the registry's Bar 1 tab).
local BAR1_OWN = { "pageArrows", "pageArrowSide", "disableFormPaging", "disableMoonkinPaging", "disableSkyridingPaging",
    "pageFriendly", "pageHostile", "pageShift", "pageCtrl", "pageAlt" }
function Adapter.ResetBar(index)
    local prefix = "bar" .. index
    return P.ResetRules(ID, P.SectionRules(ID, prefix, function(rule)
        return not KEEP_ON_BAR_RESET[rule.key:sub(#prefix + 1)]
    end), nil, index == 1 and BAR1_OWN or nil)
end

------------------------------------------------------------------ rows
local function Remember(row, entries)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
end

-- Catalog rules of any module in one grid, one column.
local function Grid(env, row, id, rules, y)
    if #rules == 0 then return y or 0 end
    local page = P.catalog[id].page or PAGE
    local bottom, entries = P.RuleGrid(env.ctx, row.frame, page, id, rules, y or 0, env.controlWidth, nil, env.sectionId, 1)
    Remember(row, entries)
    return bottom
end

local function Own(env, row, spec, y)
    local mod, rules = Module(), {}
    for _, key in ipairs(spec.keys) do
        local rule = Rule(key)
        if rule then rules[#rules + 1] = mod.rows.Proxy(rule) end
    end
    return Grid(env, row, ID, rules, y)
end

-- A row of buttons under a row's controls: { label, onClick, enabled, metaKey }. Equal widths out to the controls'
-- right edge; captions that do not fit side by side stand two buttons to a line (CAPTION_PAD: a button's caption
-- insets).
local BUTTON_PITCH, CAPTION_PAD = T.controlHeights.button + T.spacing.sm, 24
local function Buttons(env, row, y, list)
    local gap, count, widest = T.spacing.sm, #list, 0
    for _, entry in ipairs(list) do widest = math.max(widest, P.EditorTopBar.TextWidth(Tr(entry[1]))) end
    local per = count
    if (env.controlWidth - (count - 1) * gap) / count < widest + CAPTION_PAD then per = math.min(count, 2) end
    local width = math.floor((env.controlWidth - (per - 1) * gap) / per)
    for index, entry in ipairs(list) do
        local column = (index - 1) % per
        if column == 0 and index > 1 then y = y - BUTTON_PITCH end
        -- The last button of a line takes the rounding rest: the line ends on the controls' edge.
        local last = column == per - 1 and env.controlWidth - column * (width + gap) or width
        local meta = entry[4] and P.Meta(PAGE, ID, entry[4], "action", env.sectionId) or nil
        local button = P.Button(env.ctx, row.frame, entry[1], T.indent + column * (width + gap), y, last, entry[2], entry[3], meta)
        row.widgets[#row.widgets + 1] = button
    end
    return y - BUTTON_PITCH
end

-- The catalog calls a hosted tool's switch "Enable module"; the row names what it switches.
local function Named(id, rule)
    if rule.key ~= "enabled" then return rule end
    return setmetatable({ label = P.catalog[id].title }, { __index = rule })
end

-- Settings of another catalog module this page hosts ("keyAudit:enabled").
local function Hosted(env, row, spec)
    local id, key = spec.keys[1]:match("^([^:]+):(.+)$")
    local rule = id and P.catalog[id] and P.catalog[id].rules[key]
    if not rule then return 0 end
    local y = Grid(env, row, id, { Named(id, rule) }, 0)
    if id == "autoUprank" and key == "exceptSpellIDs" then
        y = Buttons(env, row, y - 4, { { "Review placed spell ranks", function()
            local owner = S.instances.autoUprank
            if owner and owner.active then owner:ReviewRanks() end
        end, function() return not P.Combat() and S.instances.autoUprank and S.instances.autoUprank.active == true end,
            "autoUprank.review" } })
    end
    if id == "keyAudit" and key == "onlyIssues" and P.OwnedTools[id] then
        y = Buttons(env, row, y - 4, { { P.OwnedTools[id], function()
            if S.instances[id] and S.instances[id].active then S.instances[id]:Open() end
        end, function() return not P.Combat() and S.instances[id] and S.instances[id].active == true end, "keyAudit.open" } })
    end
    return y
end

-- One number per trigger. A dormant page from an old profile (or this user's last off switch)
-- is named at its usual place in the menu so the player can restore that choice in one click.
local function TriggerPageData(key, section, basic)
    local rule = Rule(key)
    local data = P.RuleRow(PAGE, ID, rule, nil, section)
    local saved = "savedPage" .. key:sub(5)
    data.kind = "dropdown"
    data.values = function()
        local previous = P.Get(ID, key) == 0 and P.Get(ID, saved) or nil
        local values = { { value = 0, text = Tr("No change"), translate = false } }
        local config = S.Config(ID)
        local claims = Suite.ActionBarPageClaims(config)
        for page = 1, rule.max do
            local label = page == previous and Tr("%d (saved page)"):format(page) or tostring(page)
            -- A page another bar owns never runs (ActionBars/Paging.lua): greyed, with its owner named.
            local allowed, reason, a, b = Suite.ActionBarPagingPageAllowed(config, 1, page, claims)
            values[#values + 1] = { value = page, text = label, translate = false,
                disabled = not allowed, tooltip = not allowed and Tr(reason):format(a, b) or nil }
        end
        return values
    end
    local function Enabled(explain) return P.RuleEnabled(ID, rule, nil, explain) end
    if basic then data.isEnabled = Enabled end -- The full editor gates this rule through RuleGrid.
    data.set = function(value)
        value = tonumber(value)
        if not value or not Enabled() then return end
        local current = P.Get(ID, key)
        if value == 0 and current > 0 then return P.SetMany(ID, { [key] = 0, [saved] = current }) end
        local config = S.Config(ID)
        if value > 0 and not Suite.ActionBarPagingPageAllowed(config, 1, value, Suite.ActionBarPageClaims(config)) then return end
        return P.Set(ID, key, value)
    end
    return data, rule
end
local function TriggerPage(env, row, spec)
    local data, rule = TriggerPageData(spec.keys[1], env.sectionId)
    local built = { rows = { data }, pending = { rule }, strings = {} }
    local y, entries = P.RuleGrid(env.ctx, row.frame, PAGE, ID, { rule }, 0, env.controlWidth, nil, env.sectionId, 1, built)
    Remember(row, entries)
    return y
end
Adapter.BasicsRows = { triggerPage = function(key) return { (TriggerPageData(key, PAGE .. "_paging_bar1", true)) } end }

local PRESETS = { { "row", "One row" }, { "double", "Two rows" }, { "grid", "Three rows" }, { "column", "One column" } }
local function Preset(index, kind)
    local p = "bar" .. index
    local maxButtons = Rule(p .. "Buttons").max
    local rows = kind == "double" and 2 or kind == "grid" and 3 or kind == "column" and maxButtons or 1
    P.SetMany(ID, { [p .. "Buttons"] = maxButtons, [p .. "Rows"] = rows, [p .. "Vertical"] = kind == "column", [p .. "Start"] = 1 })
end
-- A preset rewrites the bar's button count, rows, direction and first button: it asks first (N10).
local function AskPreset(index, kind, label)
    if P.Combat() then return end
    P.Confirm("actionbars-preset", Tr("Apply \"%s\" to %s?\n\nThis bar's button count, rows, direction and first button "
        .. "change."):format(Tr(label), P.ActionBarsScopeLabel("bar" .. index)), function()
        if not P.Combat() then Preset(index, kind) end
    end, Tr("Apply"))
end

-- Find my bar shows where the bar stands: an accent flash over its place on the screen, out of combat; it moves
-- nothing. The flash copies the bar's rect instead of anchoring to the secure bar, so it never turns protected.
local flash
local function Flash()
    if flash then return flash end
    flash = CreateFrame("Frame", nil, UIParent)
    flash:SetFrameStrata("TOOLTIP")
    local fill, color = flash:CreateTexture(nil, "OVERLAY"), T.colors.accent
    fill:SetAllPoints()
    fill:SetColorTexture(color[1], color[2], color[3], 0.55)
    flash:SetAlpha(0)
    local group = flash:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(1.6)
    group:SetScript("OnFinished", function() flash:Hide() end)
    flash.fade = group
    return flash
end
-- The bar's secure header (MSUF_Suite_ActionBars/Bars.lua NewHeader), read when asked: the bars build late.
local function Header(index)
    return ({ MSUFSuiteBar1, MSUFSuiteBar2, MSUFSuiteBar3, MSUFSuiteBar4, MSUFSuiteBar5, MSUFSuiteBar6, MSUFSuiteBar7,
        MSUFSuiteBar8, MSUFSuiteBar9, MSUFSuiteBar10, MSUFSuiteBar11, MSUFSuiteBar12 })[index]
end
function Adapter.FindBar()
    local index = Adapter.Bar()
    if P.Combat() or not P.Get(ID, "enabled") or not Available(index) then return false end
    local bar = Header(index)
    if not bar then return false end
    local left, bottom, width, height = bar:GetRect()
    if not left then return false end
    local scale = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local frame = Flash()
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * scale, bottom * scale)
    frame:SetSize(math.max(8, width * scale), math.max(8, height * scale))
    frame:Show()
    frame.fade:Stop()
    frame.fade:Play()
    return true
end

-- Whole action bar > Size: growth direction, the layout presets and Find my bar (the bar moves in MSUF Edit Mode).
local function BarTools(env, row, spec)
    local y = Own(env, row, spec, 0) - 4
    local presets = {}
    for index, preset in ipairs(PRESETS) do
        local kind, label = preset[1], preset[2]
        presets[index] = { label, function() AskPreset(Adapter.Bar(), kind, label) end,
            function() return S.Availability(ID) and true or false end, "editor.preset." .. kind }
    end
    y = Buttons(env, row, y, presets)
    return Buttons(env, row, y, {
        { "Find my bar", Adapter.FindBar, function() return P.Get(ID, "enabled") and Available(Adapter.Bar()) end, "editor.find" },
    })
end

-- Rows and size > Arrangement: one tile per shape, drawn and written for the bar's button count (n): the rows
-- setting R gives ceil(n / ceil(n / R)) rows, or R rows while it fills columns first (Suite.ActionBarGrid), so
-- "2 columns" is R = ceil(n / 2) and "1 column" R = n in both fill directions. The Rows row under the tiles keeps
-- every other value. A tile whose shape the button count cannot make (4 rows of 9 buttons lay out 3x3) is off; the
-- first tile with the bar's grid is marked; a click is one undo step.
local ARRANGEMENTS = {
    { "1 row", function() return 1 end, 1 }, { "2 rows", function() return 2 end, 2 },
    { "3 rows", function() return 3 end, 3 }, { "4 rows", function() return 4 end, 4 },
    { "2 columns", function(n) return math.ceil(n / 2) end, nil, 2 }, { "1 column", function(n) return n end, nil, 1 },
}
local TILE_H, TILE_GAP, CELL, PICTURE_H = 62, 6, 5, 32
local function ArrangementState(key)
    local n = P.Get(ID, (key:gsub("Rows$", "Buttons")))
    return n, P.Get(ID, key), P.Get(ID, (key:gsub("Rows$", "Vertical"))) == true
end
-- The tile's grid for n buttons and whether it is the shape the tile names.
local function TileGrid(tile, n, vertical)
    local columns, rows, r = Suite.ActionBarGrid(n, tile.rows(n), vertical)
    return columns, rows, r, rows == (tile.wantRows or rows) and columns == (tile.wantColumns or columns)
end
local function PaintArrangement(tile, n, vertical, start, nowColumns, nowRows, marked)
    local columns, rows, r, possible = TileGrid(tile, n, vertical)
    local active = not marked and possible and columns == nowColumns and rows == nowRows
    tile:SetEnabled(possible)
    tile:SetAlpha(possible and 1 or 0.4)
    tile.marked = active
    T.ApplyBackdrop(tile, active and T.colors.header or T.colors.panel, active and T.colors.accent or T.colors.borderSoft)
    local pitch = math.max(3, math.min(CELL + 2, math.floor((tile:GetWidth() - 16) / columns), math.floor(PICTURE_H / rows)))
    local left, top, accent = -columns * pitch / 2, -8 - math.floor((PICTURE_H - rows * pitch) / 2), T.colors.accent
    for i, cell in ipairs(tile.cells) do
        cell:SetShown(i <= n)
        if i <= n then
            local col, row = Suite.ActionBarCell(i - 1, columns, rows, r, vertical, start)
            cell:SetSize(pitch - 1, pitch - 1)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", tile, "TOP", left + col * pitch, top - row * pitch)
            -- The first two buttons show the starting corner and fill direction even on a full grid.
            cell:SetColorTexture(accent[1], accent[2], accent[3], i == 1 and 1 or i == 2 and .74 or .48)
        end
    end
    return marked or active
end
-- The bar's button count as its slots, under the tiles: the filled ones show, a click on the nth keeps n buttons (the number
-- under How many writes the same setting). A slot under the pointer shows the count its click gives.
local SLOT_H, SLOT_GAP, STRIP_H = 18, 3, 40
local function CountStrip(env, frame, key, top)
    local rule, slots, over = Rule(key), {}, nil
    local data = P.RuleRow(PAGE, ID, rule, nil, env.sectionId)
    local max = rule.max or 12
    local width = math.floor((env.controlWidth - (max - 1) * SLOT_GAP) / max)
    P.Text(frame, rule.label, T.indent, top, env.controlWidth, T.colors.muted)
    local function Paint()
        local n, enabled, accent = P.Get(ID, key), P.RuleEnabled(ID, rule) == true, T.colors.accent
        for index, slot in ipairs(slots) do
            local kept = index <= (enabled and over or n)
            slot:SetEnabled(enabled)
            slot:SetAlpha(enabled and 1 or 0.4)
            T.ApplyBackdrop(slot, T.colors.panel, index == n and accent or T.colors.borderSoft)
            slot.countMark:SetColorTexture(accent[1], accent[2], accent[3], over and enabled and 0.55 or 0.85)
            slot.countMark:SetShown(kept)
        end
    end
    for index = 1, max do
        local slot = CreateFrame("Button", nil, frame, "BackdropTemplate")
        slot:SetSize(width, SLOT_H)
        slot:SetPoint("TOPLEFT", frame, "TOPLEFT", T.indent + (index - 1) * (width + SLOT_GAP), top - 17)
        slot.countMark = slot:CreateTexture(nil, "ARTWORK")
        slot.countMark:SetPoint("TOPLEFT", slot, "TOPLEFT", 2, -2)
        slot.countMark:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", -2, 2)
        HM.SkipHistoryCheckpoint(slot)
        slot:SetScript("OnEnter", function() over = index Paint() end)
        slot:SetScript("OnLeave", function() over = nil Paint() end)
        slot:SetScript("OnHide", function() over = nil end)
        slot:SetScript("OnClick", function()
            if P.Combat() or P.RuleEnabled(ID, rule) ~= true or index == P.Get(ID, key) then return end
            data.set(index)
        end)
        slots[index] = slot
    end
    Paint()
    P.M.TrackRefresh(env.ctx, Paint)
end
local function Arrangement(env, row, spec)
    local key = spec.keys[1]
    local startKey = key:gsub("Rows$", "Start")
    local width = math.floor((env.controlWidth - 2 * TILE_GAP) / 3)
    local tiles = {}
    for index, entry in ipairs(ARRANGEMENTS) do
        local tile = CreateFrame("Button", nil, row.frame, "BackdropTemplate")
        tile.rows, tile.wantRows, tile.wantColumns, tile.cells = entry[2], entry[3], entry[4], {}
        tile:SetSize(width, TILE_H)
        tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", T.indent + (index - 1) % 3 * (width + TILE_GAP),
            -math.floor((index - 1) / 3) * (TILE_H + TILE_GAP))
        for i = 1, 12 do tile.cells[i] = tile:CreateTexture(nil, "ARTWORK") end
        local label = T.Font(tile, "GameFontHighlightSmall", "", T.colors.text)
        label:SetPoint("BOTTOM", tile, "BOTTOM", 0, 7)
        P.SetTranslatedText(label, Tr(entry[1]))
        HM.SkipHistoryCheckpoint(tile)
        tile:SetScript("OnClick", function()
            local n, _, vertical = ArrangementState(key)
            if P.Combat() or not select(4, TileGrid(tile, n, vertical)) then return end
            local rule = Rule(key)
            local value = math.min(math.max(tile.rows(n), rule.min or 1), rule.max or 12)
            if value == P.Get(ID, key) then return end
            local title = P.ActionBarsScopeLabel(key:match("^(bar%d+)"))
            P.WithHistory(Tr("%s, Arrangement: %s"):format(Tr(title), Tr(entry[1])), "suite:" .. ID .. ".arrangement",
                function() return P.SetMany(ID, { [key] = value }) == true end, "provider:MSUF_Suite")
        end)
        tiles[index], row.widgets[#row.widgets + 1] = tile, tile
    end
    local function Paint()
        local n, current, vertical = ArrangementState(key)
        local nowColumns, nowRows = Suite.ActionBarGrid(n, current, vertical)
        local start, marked = P.Get(ID, startKey), false
        for _, tile in ipairs(tiles) do
            marked = PaintArrangement(tile, n, vertical, start, nowColumns, nowRows, marked)
        end
    end
    Paint()
    P.M.TrackRefresh(env.ctx, Paint)
    CountStrip(env, row.frame, (key:gsub("Rows$", "Buttons")), -2 * (TILE_H + TILE_GAP) - 4)
    return -2 * (TILE_H + TILE_GAP) - 4 - STRIP_H
end

-- Blizzard owns the extra action and zone ability buttons and moves them in
-- its Edit Mode only; the secure overlay runs /editmode (P.SecureMacroButton). The label says which Edit Mode opens.
local function ExtraMove(env, row, spec)
    local y = Own(env, row, spec, 0) - 4
    local button = P.SecureMacroButton(env.ctx, row.frame, "Move in Blizzard's Edit Mode", 16, y, env.controlWidth, "/editmode",
        function() return EditModeManagerFrame:CanEnterEditMode() == true end,
        P.Meta(PAGE, ID, "editor.extraAbility", "action", env.sectionId))
    row.widgets[#row.widgets + 1] = button
    return y - 34
end

local function FlyoutsReady()
    local api = S.ActionBarFlyouts
    return api and api.OpenPresets and api.Ready() == true
end

local function FlyoutTools(env, row, spec)
    local y = Own(env, row, spec, 0) - 6
    local help = P.Text(row.frame, "Group spells, items and macros on one action button. Drag a spell, item or macro onto the + "
        .. "that appears on an action button; drag actions into or out of an open flyout.", 16, y, env.controlWidth, T.colors.muted)
    y = y - math.max(18, math.ceil(help:GetStringHeight() or 18)) - 6
    local presets, saved
    presets = { "Presets", function() S.ActionBarFlyouts.OpenPresets(row.widgets[#row.widgets - 1]) end, FlyoutsReady, "flyouts.presets" }
    saved = { "Saved flyouts", function() S.ActionBarFlyouts.OpenSaved(row.widgets[#row.widgets]) end, FlyoutsReady, "flyouts.saved" }
    return Buttons(env, row, y, { presets, saved })
end

local function PagingRules(env, row, spec)
    local y = Own(env, row, spec, 0) - 4
    local holder, bottom = CreateFrame("Frame", nil, row.frame), nil
    holder:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, y)
    holder:SetSize(env.controlWidth + 16, 160)
    -- The row grows and shrinks with its status text. The panel's own refresh places its rows again; browsing the
    -- triggers writes nothing, so nothing else would.
    P.ActionBarPagingPage.Editor(env.ctx, holder, Adapter.Bar, env.controlWidth, function(now, browsed)
        if row.height then
            row.height = row.height + bottom - now
            row.frame:SetHeight(row.height)
        end
        bottom = now
        holder:SetHeight(-bottom + 4)
        if browsed then env.ui.mod.allSettings.Layout(env.ui, env.ui.mod.allSettings.Current(env.ui)) end
    end)
    return y + bottom - 4
end

-- One On / Off / Mixed dropdown over a switch every bar has on its own (record.suffix: "Keybind" is bar1Keybind
-- .. bar12Keybind; the host id of the record is its row, it has no setting of its own). Bars this client lacks
-- and bars without that switch are left out.
local function AllBarsSwitch(env, row, spec)
    local keys = {}
    for index = 1, Suite.ActionBarCount do
        local key = "bar" .. index .. spec.record.suffix
        local rule = Rule(key)
        if rule and not rule.hidden and Available(index) then keys[#keys + 1] = key end
    end
    if #keys == 0 then return 0 end
    return P.MergedRows.Editors.aggregate(env, row, { keys = keys, record = spec.record })
end

local function SharedVisibilityLink(env, row)
    local y = Buttons(env, row, 0, { { "Shared visibility rules", function()
        local mod = Module()
        mod.adapter.SetScope("all")
        mod.nav.SelectPart("visibility")
    end } })
    for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, row.frame) end
    return y
end

-- What a bar's visibility does, as three small bars under its choice: at rest, in combat and under the pointer, each as bright as
-- the bar is then (ActionBarsPreviewMotion.OverviewRule, the All bars picture's own reading) and empty while it is hidden.
local SCENES = { { "Out of combat", "atRest" }, { "In combat", "inCombat" }, { "Mouseover", "overRest" } }
local SCENE_CELLS, SCENE_CELL, SCENE_H = 6, 9, 38
local function VisibilityScenes(env, row, index, y)
    local width, bar, scenes = math.floor(env.controlWidth / #SCENES), { index = index }, {}
    for i, entry in ipairs(SCENES) do
        local left, cells = T.indent + (i - 1) * width, {}
        for c = 1, SCENE_CELLS do
            local cell = row.frame:CreateTexture(nil, "ARTWORK")
            cell:SetSize(SCENE_CELL, SCENE_CELL)
            cell:SetPoint("TOPLEFT", row.frame, "TOPLEFT", left + (c - 1) * (SCENE_CELL + 2), y - 2)
            cells[c] = cell
        end
        scenes[i] = { field = entry[2], cells = cells, label = P.Text(row.frame, entry[1], left, y - 15, width - 6, T.colors.muted) }
        scenes[i].label:SetWordWrap(false)
    end
    local function Paint()
        P.ActionBarsPreviewMotion.OverviewRule(bar, S.Config(ID), "bar" .. index)
        -- When neither hover nor combat alone gives the combined state, show it in the hover sample.
        local hover = scenes[3]
        local together = bar.overCombat ~= bar.inCombat and bar.overCombat ~= bar.overRest
        local field = together and "overCombat" or "overRest"
        if hover.field ~= field then
            hover.field = field
            local icon = together and "|A:UI-HUD-UnitFrame-Player-CombatIcon:14:14|a " or ""
            P.SetTranslatedText(hover.label, icon .. Tr("Mouseover"))
        end
        for _, scene in ipairs(scenes) do
            local alpha = bar[scene.field]
            local on = alpha > 0
            local fill, text = on and T.colors.accent or T.colors.muted, on and T.colors.text or T.colors.muted
            for _, cell in ipairs(scene.cells) do cell:SetColorTexture(fill[1], fill[2], fill[3], on and 0.3 + 0.6 * alpha or 0.16) end
            scene.label:SetTextColor(text[1], text[2], text[3], 1)
        end
    end
    Paint()
    P.M.TrackRefresh(env.ctx, Paint)
    return y - SCENE_H
end
local function Choice(env, row, spec)
    local y = P.MergedRows.Editors.choice(env, row, spec)
    local index = y ~= 0 and tonumber(spec.keys[1]:match("^bar(%d+)UseGlobalVisibility$"))
    return index and VisibilityScenes(env, row, index, y) or y
end

-- Rows and size opens with the bar's own "Show this bar" (When shown): a bar laid out here may only show on mouseover.
local function ShownHere(env, row, spec)
    local visibility = spec.keys[1]:gsub("%.layout$", "")
    local keys = { (visibility:gsub("Visibility$", "UseGlobalVisibility")), visibility }
    local y = Choice(env, row, { keys = keys, record = env.ui.mod.registry.Setting(keys[1]) })
    -- The setting's own row under When shown is its one search target.
    for _, widget in ipairs(row.widgets) do HM.ExcludeFromSearch(widget, row.frame) end
    return y
end

-- The icon skin comes from MSUF's Icon Skins page: the status row names it and opens that page.
local function IconSkin(env, row) return P.EditorSettingRows.IconSkinStatus(env, row, ID) end

Adapter.Editors = { triggerPage = TriggerPage, hosted = Hosted, spellIdList = Hosted, barTools = BarTools, extraMove = ExtraMove,
    flyoutTools = FlyoutTools, pagingRules = PagingRules, iconSkinStatus = IconSkin, allBarsSwitch = AllBarsSwitch,
    sharedVisibilityLink = SharedVisibilityLink, shownHere = ShownHere, arrangement = Arrangement }
-- The merged controls (choice, numberOff, pickOrOff, mirror, aggregate) and the rows that come and go with a value.
for id, build in pairs(P.MergedRows.Editors) do Adapter.Editors[id] = build end
Adapter.Editors.choice = Choice
Adapter.RowShown = P.MergedRows.RowShown(ID)

------------------------------------------------------------------ hooks
-- Hosted parts switch with their own module's rule (the list switch).
local SHARED_SWITCH = { cooldownText = "cooldownNumbers", cost = "spellCosts", flyouts = "flyoutArrow" }
local HOSTED_SWITCH = { keyAudit = "keyAudit", autoUprank = "autoUprank" }
local function HostedRule(part)
    local id = HOSTED_SWITCH[part and part.key or ""]
    local rule = id and P.catalog[id] and P.catalog[id].rules.enabled
    if rule and P.Available(id) then return id, rule end
end
function Adapter.PresenceKey(part)
    local key = SHARED_SWITCH[part.key]
    if key then return key, Rule(key) end
    local id, rule = HostedRule(part)
    if id then return id .. ":enabled", rule end
end
function Adapter.Presence(part)
    local key = SHARED_SWITCH[part.key]
    if key then return P.Get(ID, key) == true end
    local id = HostedRule(part)
    if id then return P.Get(id, "enabled") == true end
end

-- The list names the mode a bar runs: the shared one while it follows All bars.
function Adapter.HomeValue(home, scope)
    local index = home.key == "shown" and tonumber(scope:match("^bar(%d+)$"))
    if index then return Module().rows.Format(Suite.ActionBarVisibilityPrefix(S.Config(ID), index) .. "Visibility") end
end

-- The bar's switch is its visibility mode (Never = off); on restores the mode it had.
function Adapter.SetPresence(part, scope, on)
    local key = SHARED_SWITCH[part.key]
    if key and scope ~= "all" then
        if P.Combat() then return false end
        return P.Set(ID, key, on == true) ~= false
    end
    local hosted = HostedRule(part)
    if hosted then
        if P.Combat() then return false end
        return P.Set(hosted, "enabled", on == true) ~= false
    end
    if part.key ~= "actionBar" then return nil end
    local index = tonumber(type(scope) == "string" and scope:match("^bar(%d+)$"))
    if not index or not Available(index) then return false end
    return Adapter.SetBarOn(index, on == true)
end

-- The module switched off dims every part; a bar this client lacks, its tab's parts.
function Adapter.Blocker()
    if not P.Get(ID, "enabled") then return "enabled" end
    if not Adapter.AllBars() and not Available(Adapter.Bar()) then return "unavailable" end
end

function Adapter.ReasonText(reason)
    if reason == "unavailable" then return Tr("Not available on this client") end
    if reason == "enabled" then return Tr("Off because: %s"):format(Tr(Rule("enabled").label)) end
    local rule = type(reason) == "string" and Rule(reason)
    return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
end

-- MSUF's search rows for the bar switches ("Pet bar", "Action bar 3": Menu/SearchActions.lua
-- quick.barN) land on that bar's switch, its visibility mode, on that bar's tab.
local quickBars
function Adapter.TargetKey(target)
    if type(target.controlId) ~= "string" then return nil end
    if not quickBars then
        quickBars = {}
        for index = 1, 12 do
            local id = P.Meta(PAGE, ID, "quick.bar" .. index, "action", PAGE .. "_actionbars_module").controlId
            if id then quickBars[id] = index end
        end
    end
    local index = quickBars[target.controlId]
    return index and Available(index) and "bar" .. index .. "Visibility" or nil
end

function Adapter.Outline(part)
    if part.key == "buttons" then return "borderSize" end
    if part.key == "background" then return "bar" .. Adapter.Bar() .. "BackgroundBorder" end
end

Adapter.Words = {
    actionBar = "action bar actionbar hotbar bar layout visibility",
    leftEndcap = "gryphon endcap ornament", rightEndcap = "gryphon endcap ornament",
    paging = "page bonus bar paging", pageArrows = "page arrows",
    keybind = "hotkey keybind binding", cooldownText = "countdown cooldown numbers", count = "stack charges items",
    procGlow = "proc alert glow", assist = "assisted highlight rotation",
}

-- The registry record of a row the page builds over every bar's switch ("allBars.keybind"), else nil.
local function AllBarsRecord(key)
    local record = type(key) == "string" and key:find(".", 1, true) and Module().registry.Setting(key)
    return record and record.suffix and record or nil
end

-- Hosted settings carry another module's rule, the all-bars switches their own label: their names for the search.
-- A hosted tool's switch is named by the tool (the catalog's "Enable module" says nothing).
-- Searches and saved links for the old switches reveal the first field of their group.
local PAGING_ALIASES = { pagingTarget = "Page bar 1 by friendly or hostile target", pagingModifiers = "Page bar 1 with Shift, Ctrl and Alt" }
Adapter.HostLabels = setmetatable(PAGING_ALIASES, { __index = function(_, key)
    local own = AllBarsRecord(key)
    if own then return own.label end
    local id, name = tostring(key):match("^([^:]+):(.+)$")
    local rule = id and P.catalog[id] and P.catalog[id].rules[name]
    if rule and name == "enabled" then return P.catalog[id].title end
    return rule and rule.label or nil
end })
-- SearchActions supplies the global rows with the original setting IDs. The Parts search keeps these aliases.
function Adapter.SidebarSearchable(key) return rawget(PAGING_ALIASES, key) == nil end
function Adapter.HostAvailable(key)
    if rawget(PAGING_ALIASES, key) or AllBarsRecord(key) then return true end
    local id = key:match("^([^:]+):")
    return id ~= nil and P.Available(id) == true
end

------------------------------------------------------------------ navigation
-- The tab an old section id opens (spec.sectionScope, EditorNav's SectionKind):
-- nil for a bar's own old id ("bar3", the navigation reads the tab from it).
function Adapter.SectionScope(sectionId)
    local mod = Module()
    if type(sectionId) ~= "string" or not mod.nav then return nil end
    local registry = mod.registry
    if registry.Bit((sectionId:gsub("^" .. mod.prefix, ""))) then return nil end
    local part, group = mod.nav.ParseSection(sectionId)
    if not part then part, group = registry.LegacySection(sectionId) end
    return part and TabOf(registry, part, group) or nil
end

------------------------------------------------------------------ layer
-- The Layer shortcut (EditorChips) names the bar's MSUF layer (-1 = Auto) for MSUF's layer overview, on the
-- bar's own tab. The preview shows one bar, so the overview selects that bar.
function Adapter.LayerOptions()
    local ui = Adapter.preview
    local bar = Adapter.Bar()
    local key = "bar" .. bar .. "Layer"
    local rule = Rule(key)
    local canvas = ui and ui.canvas
    if not (rule and canvas and canvas:IsShown()) or not Adapter.OnTab(key) then return nil end
    local title = Tr(Module().spec.scopeLabels("bar" .. bar))
    return {
        module = ID, selected = canvas,
        candidates = function() return { canvas } end,
        layer = function()
            local value = tonumber(P.Get(ID, key)) or rule.default
            return P.PreviewLayerMenu.Number(key, value)
        end,
        label = function() return title end,
        scope = function() return title end,
        write = function(_, value) if not P.Combat() then P.SetMany(ID, { [key] = value }) end end,
        select = function() Module().nav.SelectPart("actionBar") end,
    }
end

-- The Suite's own layer menu (an older host): the bar's layer at the chip.
function Adapter.OpenLayer(_, anchor)
    local opts = not P.Combat() and Adapter.LayerOptions()
    return opts and P.PreviewLayerMenu.Open(anchor or opts.selected, opts) or false
end
