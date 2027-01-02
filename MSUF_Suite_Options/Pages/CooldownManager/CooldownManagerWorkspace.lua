local _, P = ...
local Page, CDM, M, Tr = P.CDMPage, P.Suite.CDM, P.M, P.Tr
local ID, PAGE = Page.ID, Page.PAGE
local rules, data = P.catalog[ID].rules, P.CooldownManagerHomesData
-- A custom bar answers with the name the player gave it.
local scopes, labels = { "all" }, setmetatable({ all = "All bars" }, {
    __index = function(_, slot) if CDM.KEYS[slot] then return Page.BarName(slot) end end })
local short = { ess = "Essential", uti = "Utility", ext = "Potions" }
for _, info in ipairs(CDM.SLOTS) do
    scopes[#scopes + 1] = info.key
    if not info.custom then labels[info.key] = info.title end
end
scopes[#scopes + 1], labels.multiDot = "multiDot", "Multi-DoT"
function Page.ShortName(slot)
    if short[slot] then return Tr(short[slot]) end
    if Page.SlotInfo(slot).custom then
        local name, number = P.Get(ID, CDM.KEYS[slot].name), tonumber(slot:sub(2))
        if name == "" or name == Tr(Page.DefaultNames[Page.Kind(slot)]):format(number) then return Tr("Custom %d"):format(number) end
    end
    return Page.BarName(slot)
end

local tabs
local function State()
    tabs = tabs or P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_CooldownTabs")
    return tabs
end
local function Scope() return State().tab or "all" end
local function Selected(ui)
    local scope = Scope()
    return ui.inspectedKey or (scope == "all" and "general" or scope == "multiDot" and "multiDot" or "spells")
end
local function Change(ui, scope, looks)
    if P.Combat() then return end
    local state = State()
    if ui.cdmScope ~= scope or looks then
        Page.CommitFocus()
        Page.ClosePopups()
        if ui.drag then Page.CancelPreviewDrag(ui.drag) end
        ui.inspectedKey = nil -- the scope's first home (Selected), as the shell does on a scope that lacks the part
    end
    state.tab, state.shared = scope, scope == "all" and not looks
    ui.scope, ui.cdmScope = scope, scope
    if CDM.KEYS[scope] then Page.PaintChoices() end
    if ui.looks then
        local changed = ui.looks.active ~= looks
        ui.cdmChanging = true
        ui.looks:SetActive(looks)
        if not changed and not looks then ui:Paint() end
        ui.cdmChanging = nil
        Page.PaintTabs(ui)
        if ui.live then ui.PaintPreview() end
    end
end

function Page.ShowBar(slot)
    local ui = Page.ui
    if ui and ui.looks and ui.live then
        Change(ui, slot, false)
    else
        local state = State()
        state.tab, state.shared = slot, false
    end
end
local function SetScope(scope)
    local ui = Page.ui
    if CDM.KEYS[scope] then return Page.Select(scope) end
    if ui and ui.looks then Change(ui, scope, false) end
end
local function Expand(ui)
    if ui.looks and ui.looks.active then Change(ui, Scope(), false) end
end
function Page.OpenHome(key, scope)
    local ui = Page.ui
    if not ui or not ui.looks or P.Combat() then return false end
    return ui.mod.nav.SelectPart(key, { kind = scope, view = true })
end
local legacy = { basics = "rows", layout = "rows", look = "icons", text = "number", effects = "cooldown",
    buffs = "buffs", barstyle = "timer", visibility = "visibility", spells = "spells", bars = "rows",
    cooldownManager_module = "general", preview = "spells" }
function Page.FocusHome(id)
    local key = legacy[id] or id
    local home = data.byKey[key]
    return Page.OpenHome(key, home and home.dot and "multiDot" or home and home.shared and "all" or Page.selected)
end
local function Legacy()
    local result = {}
    for id, key in pairs(legacy) do result[id] = key .. " look" end
    return result
end

-- Some cooldown rows have conversion, confirmation or dependency logic in
-- addition to their catalog rule. Keep the same builders and write paths.
local function Special(env, row, spec)
    local rule = rules[spec.keys[1]]
    local width, y = env.controlWidth, 0
    if rule.suffix == "iconShape" then
        y = Page.SkinStatus(env.ctx, row.frame, y, width)
        if y < 0 and width < 480 then y = y - 20 end
    end
    local bottom, entries = Page.SpecialGrid(env.ctx, row.frame, { rule }, y, width, env.sectionId)
    for _, entry in ipairs(entries) do row.widgets[#row.widgets + 1] = entry.widget end
    if rule.suffix == "name" then
        env.ui.nameInputs = env.ui.nameInputs or {}
        env.ui.nameInputs[rule.slot] = row.widgets[1]
    end
    if rule.suffix == "anchor" then bottom = Page.Tools().CopyButton(env.ctx, row.frame, bottom, width, env.sectionId) end
    if rule.key == "blizzard" then
        local button = P.Button(env.ctx, row.frame, "Open Blizzard's Cooldown Settings", 16, bottom, width,
            Page.OpenBlizzardSettings, Page.CanOpenBlizzardSettings, P.Meta(PAGE, ID, "action.blizzard", "action", env.sectionId))
        P.HM.SkipHistoryCheckpoint(button)
        return bottom - 34
    end
    return bottom
end
local function Toggle(env, row, spec)
    local key = spec.keys[1]
    local rule = rules[key]
    local dataRow = P.RuleRow(PAGE, ID, rule, nil, env.sectionId)
    dataRow.set = function(on) return Page.SetBarEnabled(rule.slot, on) end
    dataRow.get = function() return P.Get(ID, "enabled") and Page.IsOn(rule.slot) end
    local grid = P.W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = env.controlWidth, columns = 1, rows = { dataRow } })
    row.widgets[1] = grid.controls[key]
    P.GateControls(env.ctx, ID, { { rule = rule, widget = row.widgets[1] } }, nil, true)
    return grid.bottomY
end
local function Native(env, row)
    local owner = "nativeCooldownVisibility"
    local rule = P.catalog[owner].rules.enabled
    local native = P.RuleRow(PAGE, owner, rule, nil, env.sectionId)
    local grid = P.W.SettingsRows(env.ctx, row.frame, { x = 16, y = 0, width = env.controlWidth, rows = { native }, columns = 1 })
    row.widgets[1] = grid.controls.enabled
    P.GateControls(env.ctx, owner, { { rule = rule, widget = row.widgets[1] } })
    return grid.bottomY
end
local function Position(env, row)
    return Page.PositionNote(row.frame, 0, env.controlWidth, Page.AssistPosition)
end

local function MultiDotSpells(env, row)
    local width = env.controlWidth
    local grid = Page.CreateTileGrid(env.ctx, row.frame, 16, 0, width, true, true)
    local band = CreateFrame("Frame", nil, row.frame)
    band:SetSize(width + 32, 114)
    local input = Page.MultiDotInput(env.ctx, band, 0, width, env.sectionId, grid.plus)
    P.StyleMenuControl(input)
    P.SetTextPlaceholder(input, "589, 34914, 335467")
    row.widgets[1] = input
    local last = 0
    local function Refresh()
        if P.Combat() then return -last - 114 end
        env.ui.dotGrid = grid
        local height = Page.RefreshDots(grid)
        if height ~= last then
            band:ClearAllPoints()
            band:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, -height)
            if row.height then
                row.height = row.height + height - last
                row.frame:SetHeight(row.height)
            end
            last = height
        end
        return -height - 114
    end
    M.TrackRefresh(env.ctx, Refresh)
    return Refresh()
end

-- These shortcuts use the same reveal path as a spell-option search. The
-- popover still owns all overrides, sound choices and moves between bars.
local function SpellLinks(grid, frame, width)
    local links = CreateFrame("Frame", nil, frame)
    links:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -390)
    links:SetSize(width, 132)
    local name = Page.Label(links, "GameFontHighlight")
    name:SetPoint("TOPLEFT")
    name:SetWidth(width)
    local function Open(button)
        local tile = grid:Tile(grid.picked)
        if not tile or P.Combat() then return end
        Page.ClosePopups()
        Page.searchSpellOption, Page.searchSpellSlot = button.field, Page.selected
        Page.TogglePopover(tile, button)
    end
    -- A flat row: arrow, the setting, its current value in grey, a line under it.
    local function Link(label, field, y)
        local button = CreateFrame("Button", nil, links)
        button:SetSize(width, 34)
        button:SetPoint("TOPLEFT", links, "TOPLEFT", 0, y)
        button:SetScript("OnClick", Open)
        P.HM.SkipHistoryCheckpoint(button)
        button.field = field
        local arrow = P.ArrowIcon(button, "right", 8)
        arrow:ClearAllPoints()
        arrow:SetPoint("LEFT", button, "LEFT", 4, 0)
        local text = Page.Label(button, "GameFontHighlight", label)
        text:SetPoint("LEFT", button, "LEFT", 22, 0)
        button.value = Page.Label(button, "GameFontHighlightSmall", "", "muted")
        button.value:SetPoint("RIGHT", button, "RIGHT", 0, 0)
        button.value:SetJustifyH("RIGHT")
        local line, color = button:CreateTexture(nil, "BORDER"), P.T.colors.borderSoft or P.T.colors.border
        line:SetPoint("BOTTOMLEFT")
        line:SetPoint("BOTTOMRIGHT")
        line:SetHeight(1)
        line:SetColorTexture(color[1], color[2], color[3], 1)
        local hover = button:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.04)
        return button
    end
    grid.glow = Link("Its own glow", "glowStyle", -26)
    grid.sound = Link("Its own sound", "sound", -60)
    grid.move = Link("Show on another bar", 2, -94)
    function grid:Pick(tile)
        self.picked = tile and tile.key
        links:SetShown(tile ~= nil)
        if not tile then return end
        Page.SetRaw(name, Page.Plain(tile.name) or tile.key)
        local spells = Page.EffectiveSpells()
        local owner, source = Page.PlaceOwner(tile.key)
        local ov, look = spells[tile.key], spells[source or tile.key]
        local style = type(look) == "table" and look.glowStyle
        local glows = rules[CDM.KEYS.ess.glowStyle].choices
        -- Built-in aura lists have no style setting. Like K.GlowSpec,
        -- fall back to Blizzard alert unless this spell has its own style.
        local styleKey = CDM.KEYS[Page.selected].glowStyle
        if styleKey and (not style or style == 0) then style = P.Get(ID, styleKey) end
        Page.SetRaw(grid.glow.value, owner and source ~= tile.key and Page.PlaceText(tile) or Tr(glows[style] or glows[1]))
        local soundKey = "sound"
        Page.SetRaw(grid.sound.value, Page.SoundLabel(type(ov) == "table" and ov[soundKey] or nil))
        Page.SetRaw(grid.move.value, Page.ShortName(Page.selected))
    end
end

local function Spells(env, row)
    local ui, frame, width = env.ui, row.frame, env.width - 32
    local caption = P.Text(frame, "Same order as on your bar, where you can also drag the icons.", 16, 0, width, P.T.colors.muted)
    caption:SetWordWrap(true)
    local scroll, content = Page.ScrollArea(frame, width - 18)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -42)
    scroll:SetSize(width - 18, 336)
    local actions = Page.Button(frame, "List actions", width, 26, Page.OpenListActions)
    actions:SetPoint("TOPLEFT", frame, "TOPLEFT", 16, -528)
    Page.Chevron(actions)
    M.RegisterControlMetadata(actions, P.Meta(PAGE, ID, "spells.actions", "action", env.sectionId), "List actions", "button")
    local grid = Page.CreateTileGrid(env.ctx, content, 0, 0, width - 18, true)
    grid.ui, grid.scroll, ui.grid = ui, scroll, grid
    Page.ForwardWheel(grid.plus, scroll)
    SpellLinks(grid, frame, width)
    M.RegisterControlMetadata(grid.plus, P.Meta(PAGE, ID, "spells.add", "action", env.sectionId), "Add spells", "button")
    local function RefreshSpells()
        if P.Combat() then return end
        ui.grid = grid
        if grid.mSlot ~= Page.selected then
            grid.picked = nil
            scroll:SetVerticalScroll(0)
        end
        content:SetHeight(grid:Refresh())
        grid:Pick(grid:Tile(grid.picked) or grid.count > 0 and grid.tiles[1] or nil)
        actions:SetEnabled(not Page.EditorBlocked())
        Page.RevealPendingSpellEntry()
    end
    M.TrackRefresh(env.ctx, RefreshSpells)
    if not env.ctx.hiddenBuild and not grid.mSlot then RefreshSpells() end
    return -562
end

local function Listed(part, scope)
    local home = data.byKey[part.key]
    if scope == "multiDot" or home.dot then return scope == "multiDot" and home.dot == true end
    if scope == "all" then return home.shared == true end
    if home.shared then return false end
    if part.key == "spells" then return true end
    for _, suffix in ipairs(home.suffixes) do
        if Page.Relevant(scope, suffix) then return true end
    end
    return false
end
local function RowShown(spec, scope)
    local rule = rules[spec.keys[1]]
    if rule and rule.suffix then return Page.Relevant(scope, rule.suffix) end
    return true
end
local function WritePresence(part, scope, on, keys)
    if scope == "multiDot" and part.key == "multiDot" then return Page.SetMultiDot(on) end
    if part.key == "general" and on then return Page.SetBarEnabled(Page.selected, true) end
    if not keys[1] then return false end
    return P.Set(ID, keys[1], on)
end
local function SelectInPreview(_, key, ui)
    ui.PaintPreview()
    if key and ui.geometry:BoxFor(key) then ui.geometry:FocusField(key) end
    return true
end
-- A built-in bar keeps its type: a setting that type never uses has no hit (it could not open). A custom bar can
-- change type, so all its settings stay found.
local function Searchable(rule)
    local slot = rule.slot
    return not slot or Page.SlotInfo(slot).custom or Page.Relevant(slot, rule.suffix, true)
end
-- Keep one sidebar hit per family, as the original picker did. A saved
-- exact key and the in-page search can still address any individual slot.
local representatives = {}
local function SidebarSearchable(key)
    local rule = rules[key]
    if not rule or not rule.suffix then return true end
    local suffix = rule.suffix
    if not representatives[suffix] then
        for _, info in ipairs(CDM.SLOTS) do
            local actual = CDM.KEYS[info.key][suffix]
            if actual and not rules[actual].hidden and Searchable(rules[actual]) then representatives[suffix] = actual break end
        end
    end
    return key == representatives[suffix]
end
local function RevealTarget(key, opts)
    local rule = rules[key]
    if not rule or not rule.slot then return end
    local suffix = rule.suffix
    if Page.Relevant(rule.slot, suffix) then return end
    if Page.Relevant(Page.selected, suffix) then
        opts.kind = Page.selected
        return Page.Key(suffix)
    end
    for _, info in ipairs(CDM.SLOTS) do
        if Page.Listed(info.key) and Page.Relevant(info.key, suffix) then
            opts.kind = info.key
            return CDM.KEYS[info.key][suffix]
        end
    end
    if suffix == "barChargeSegments" or suffix == "barChargeDim" then
        opts.kind = rule.slot
        return CDM.KEYS[rule.slot].cooldownDuration
    end
end
local function TargetKey(target)
    local id = target.controlId or ""
    if id:find("spells.", 1, true) then return "listsData" end
    if id:find("editor.add", 1, true) or id:find("editor.selected", 1, true) then return Page.Key("on") end
    if id:find("editor.copyLayout", 1, true) then return Page.Key("anchor") end
    if id:find("editor.pickFrame", 1, true) then return Page.Key("anchorFrame") end
    if id:find("action.blizzard", 1, true) then return "blizzard" end
    if id:find("editor.actions", 1, true) or id:find("editor.reset", 1, true) then return Page.Key("on") end
end
local adapter = {
    Scope = Scope, SetScope = SetScope, Expand = Expand, CurrentPart = Selected, WritePresence = WritePresence,
    Editors = { special = Special, spells = Spells, toggle = Toggle, native = Native, position = Position,
        ready = Page.ReadyEditor, pulsePosition = Page.PulsePosition, multiDotSpells = MultiDotSpells },
    HostLabels = { ["nativeCooldownVisibility:enabled"] = P.catalog.nativeCooldownVisibility.title },
    Listed = Listed, RowShown = RowShown, SelectInPreview = SelectInPreview, Searchable = Searchable,
    SidebarSearchable = SidebarSearchable,
    TargetKey = TargetKey, RevealTarget = RevealTarget,
}
local _, mod = P.EditorShell.Register(ID, {
    global = "spells", page = PAGE, scopeTabs = false, scopes = scopes, scopeLabels = labels,
    legacy = Legacy, feeds = { "nativeCooldownVisibility" }, data = { data.Registry },
    homes = function() return data end,
}, adapter)

-- A numeric edit opts this bar in. The switch can also pin the current
-- global value, or resume inheritance without dragging through zero.
local function ZoomOverride(env, row, rule, bottom)
    local key = rule.key
    local toggle = { id = key, kind = "toggle", label = "Override icon zoom",
        get = function() return P.Get(ID, key) ~= CDM.INHERIT_ZOOM end,
        set = function(on) return P.Set(ID, key, on and P.Get(ID, "globalZoom") or CDM.INHERIT_ZOOM) end }
    local grid = P.W.SettingsRows(env.ctx, row.frame, { x = 16, y = bottom, width = env.controlWidth, columns = 1, rows = { toggle } })
    local widget = grid.controls[key]
    row.widgets[#row.widgets + 1] = widget
    P.GateControls(env.ctx, ID, { { rule = rule, widget = widget } })
    return grid.bottomY
end

-- Keep the mode and its slider on one setting. Zero hides the bar, positive
-- values are the user's fade target. Opening the editor never writes a default.
local function HideBehavior(env, row, rule)
    local key, ctx = rule.key, env.ctx
    local mode = P.Meta(PAGE, ID, key, "setting", env.sectionId)
    mode.id, mode.kind, mode.label = key, "dropdown", Tr("When a hide rule applies")
    mode.values = {
        { value = 1, text = Tr("Hide completely") },
        { value = 2, text = Tr("Fade to opacity") },
    }
    local last = 20
    mode.get = function() return P.Get(ID, key) > 0 and 2 or 1 end
    mode.set = function(value)
        if not P.RuleEnabled(ID, rule) or value == mode.get() then return end
        if value == 1 then
            last = P.Get(ID, key)
            return P.Set(ID, key, 0)
        elseif value == 2 then
            return P.Set(ID, key, last)
        end
    end
    local grid = P.W.SettingsRows(ctx, row.frame, { x = 16, y = 0, width = env.controlWidth, columns = 1, rows = { mode } })
    local band = CreateFrame("Frame", nil, row.frame)
    band:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, grid.bottomY)
    -- Only the always-visible dropdown owns the exact favorite/search identity.
    local slider = P.Meta(PAGE, ID, key .. ".target", "setting", env.sectionId)
    slider.settingKey = nil
    slider.id, slider.kind, slider.label = key .. ".target", "slider", Tr("Target opacity (%)")
    slider.min, slider.max, slider.step, slider.default = 1, rule.max, 1, last
    slider.get = function() return math.max(1, P.Get(ID, key)) end
    slider.set = function(value) return P.Set(ID, key, math.max(1, tonumber(value) or last)) end
    local target = P.W.SettingsRows(ctx, band, { x = 16, y = 0, width = env.controlWidth, columns = 1, rows = { slider } })
    band:SetSize(env.width, -target.bottomY)
    row.widgets[1], row.widgets[2] = grid.controls[key], target.controls[slider.id]
    P.GateControls(ctx, ID, { { rule = rule, widget = row.widgets[1] }, { rule = rule, widget = row.widgets[2] } })
    local extra = 0
    local function Refresh()
        local fading = mode.get() == 2
        band:SetShown(fading)
        local height = fading and -target.bottomY or 0
        if row.height and height ~= extra then
            row.height = row.height + height - extra
            row.frame:SetHeight(row.height)
        end
        extra = height
        return grid.bottomY - extra
    end
    M.TrackRefresh(ctx, Refresh)
    return Refresh()
end

local catalogRow = mod.rows.CatalogRow
function mod.rows.CatalogRow(env, row, spec)
    local rule = rules[spec.keys[1]]
    if rule and rule.suffix == "hiddenAlpha" then return HideBehavior(env, row, rule) end
    local bottom = catalogRow(env, row, spec)
    if not rule then return bottom end
    if rule.suffix == "zoom" or rule.key == "assistIconZoom" then return ZoomOverride(env, row, rule, bottom) end
    if rule.key == "globalZoom" then
        local info = Page.ZoomInfo(row.frame)
        info:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16, bottom)
        M.TrackRefresh(env.ctx, function() if info:IsVisible() then info:Refresh() end end)
        return bottom - 22
    end
    -- Give the long resource checkbox its own line above the requirement link.
    if rule.suffix ~= "readyResources" then return bottom end
    row.needsY = math.min(-20, bottom)
    return row.needsY - 18
end

-- A list reset belongs to the confirmed list actions, never to the generic
-- reset mark (the backing string holds every bar and every specialization).
-- A bar's name, type and on/off belong to the bar actions too: a section reset
-- keeps them, as Reset <bar> does (a reset type or switch would free a custom bar).
local changed, own = mod.rows.Changed, { name = true, kind = true, on = true }
function mod.rows.Changed(key)
    local rule = rules[key]
    return key ~= "listsData" and key ~= "spellsData" and not (rule and own[rule.suffix]) and changed(key)
end
-- Every reset of the selected bar's settings: the column's, its rows' and the bar menu's.
function Page.ResetMove(values)
    Page.ResetAnchor(values)
    Page.HoldPlace(values, Page.selected)
end

local reset = mod.rows.Reset
function mod.rows.Reset(keys)
    local slot = CDM.KEYS[Page.selected]
    for _, key in ipairs(keys) do
        if key == slot.anchor or key == slot.grow or key == slot.vertical or key == slot.fillAxis then
            return P.ResetRules(ID, nil, nil, keys, Page.ResetMove)
        end
    end
    return reset(keys)
end

-- The catalog describes all three types of a custom bar. Refine this
-- page's list model for the type in use, including its presence switches.
local function BindBarList(panel)
    local model = panel.model
    local applies, label = model.Applies, model.PresenceLabel
    function model.Applies(ui, def)
        return Listed(def.home, Scope()) and applies(ui, def)
    end
    function model.PresenceLabel(ui, def)
        if def.home.key == "spells" and ui.grid and ui.grid.mSlot == Page.selected then return tostring(ui.grid.count) end
        return label(ui, def)
    end
end
local presence, none = mod.rows.Presence, {}
function mod.rows.Presence(part, scope)
    local keys, on, mixed = presence(part, scope)
    local rule = keys[1] and rules[keys[1]]
    if rule and rule.suffix and not Page.Relevant(scope, rule.suffix) then return none end
    return keys, on, mixed
end

-- Menu2 can reveal the page before its anchored editor has a visible
-- rectangle. Keep the pending check tied to that page, including on resize.
local Activate
local function Ready(ui)
    if not ui.columns or not ui.live or not ui.looks then return false end
    if ui.looks.active then return not ui.looks.built or (ui.looks.cardWidth ~= nil and not ui.looks.paintPending) end
    return ui.elementPanel.contentHeight ~= nil and ui.inspector.part ~= nil
end
local function SyncVisible(ui, needsLayout)
    if ui.looks and ui.looks.active and (not ui.looks.cardWidth or ui.looks.paintPending) then
        Page.RefreshLooks(ui)
        ui.looks:Layout()
    elseif ui.elementPanel:IsVisible() and not ui.elementPanel.contentHeight then
        P.ElementList.Layout(ui.elementPanel)
    end
    if needsLayout or (ui.head:GetWidth() or 0) ~= ui.tabsHeadWidth then Page.PaintTabs(ui) end
    if needsLayout or Page.PreviewSizeChanged(ui) then ui.PaintPreview() end
end
local function PageOpen(ui)
    return not P.Combat() and P.EditorShell.PageAttached(ui) and ui.body:IsShown()
        and (ui.ctx.wrapper or ui.body):IsVisible()
end
local function BodySize(body)
    local _, _, width, height = body:GetRect()
    if P.Suite.Finite(width) and P.Suite.Finite(height) then return width, height end
end
local function QueueLayoutCheck(ui)
    if ui.cdmLayoutPending or not P.EditorShell.PageAttached(ui) then return end
    local delay = .05
    local function Check()
        if ui.cdmLayoutPending ~= Check then return end
        if not PageOpen(ui) then
            ui.cdmLayoutPending = nil
            return
        end
        local visible = ui.body:IsVisible() and not (M.frame and P.HM.IsWindowLayoutAnimating(M.frame))
        -- The header changes the viewport during Show. Resolve both axes
        -- before laying out children, outside the parent's size callbacks.
        if visible and ui.fitViewport then ui.fitViewport() end
        -- StackLayout already fits its full preview band.
        if visible and not ui.stackPreview and ui.fitPage then ui.fitPage() end
        local width, height
        if visible then width, height = BodySize(ui.body) end
        if width and width >= 200 and height > 0 then
            -- SyncVisible below owns the paint after a layout. Its wrapper can
            -- deliver size notifications synchronously while fitting the columns.
            ui.sizingPreview = true
            local pw, ph = Page.PreviewSize(ui)
            local needsLayout = not ui.columns or width ~= ui.laidWidth or height ~= ui.laidHeight or pw <= 0 or ph <= 0
            if needsLayout then ui:Layout() end
            ui.sizingPreview = nil
            if ui.previewBody:IsVisible() then
                if not ui.live then Activate(ui) else SyncVisible(ui, needsLayout) end
                if Ready(ui) then
                    ui.cdmLayoutPending, ui.cdmShownRevision = nil, nil
                    return
                end
            end
        end
        -- A detached or permanently unplaced frame must not poll forever.
        -- OnShow and the next resize can start a fresh check.
        if delay > 2 then
            ui.cdmLayoutPending = nil
            return
        end
        C_Timer.After(delay, Check)
        delay = delay * 2
    end
    ui.cdmLayoutPending = Check
    C_Timer.After(0, Check)
end

local function RequestResize(ui)
    if ui.live and not ui.cdmLayoutPending and PageOpen(ui) then QueueLayoutCheck(ui) end
end

Activate = function(ui)
    if not ui.looks or not PageOpen(ui) then return end
    QueueLayoutCheck(ui)
    if ui.live or not ui.body:IsVisible() or not ui.previewBody:IsVisible() then return end
    Page.ui, ui.live = ui, true
    local state = State()
    if CDM.KEYS[state.tab] then Page.selected = state.tab end
    ui.host:Activate()
    if ui.grid then ui.grid.valid = false end
    Change(ui, Scope(), Scope() == "all" and not state.shared)
    if ui.columns then ui.cdmShownRevision = P.dataRevision end
    if Page.pendingFocus and Page.FocusSection(Page.pendingFocus) then Page.pendingFocus = nil end
end

-- Rows come and go with what the bar is set to (Page.Relevant: its type, timer display, attachment). After a write that
-- changed this for the shown home, the home lays its rows out again, as MergedRows.Watch does on the other pages.
function Page.FollowBarShape(ui)
    local slot, panel = Page.selected, mod.allSettings.Current(ui)
    if ui.looks.active or not panel or panel.kind ~= slot then return end
    local shape = {}
    for index, suffix in ipairs(data.byKey[panel.part.home.key].suffixes) do
        shape[index] = Page.Relevant(slot, suffix) and "1" or "0"
    end
    shape = table.concat(shape)
    if panel.shownSignature == shape then return end
    mod.allSettings.Layout(ui, panel)
    panel.shownSignature = shape
end

function Page.BuildWorkspace(ctx)
    local state = State()
    if state.tab and state.tab ~= "all" and state.tab ~= "multiDot" and not CDM.KEYS[state.tab] then state.tab = nil end
    if CDM.KEYS[state.tab] and not ctx.hiddenBuild then
        Page.selected = state.tab
        Page.PaintChoices()
    end
    M.TrackRefresh(ctx, function() if not P.Combat() and CDM.KEYS[Scope()] then Page.PaintChoices() end end)
    local ui = P.EditorShell.Attach(ctx, { module = ID, previewMinimum = 320, title = "Cooldown Manager", height = 640,
        requestResize = RequestResize, room = function() return 12 end, actions = Page.BuildTabs, preview = Page.BuildColumn })
    -- The shared shell reserves previewContentHeight on a stacked page.
    -- Match the actual preview band before either host computes page height.
    local layout = ui.Layout
    function ui:Layout()
        self.previewContentHeight = self.stackPreview and self.compactHeight or 360
        return layout(self)
    end
    -- A part pick repaints the inspector only: picking Stacks or Cooldown number (or leaving it) also swaps the
    -- preview's fields.
    local paint, TEXT_PARTS = ui.Paint, { stacks = true, number = true }
    function ui:Paint()
        paint(self)
        local part = TEXT_PARTS[self.inspectedKey] and self.inspectedKey or false
        if self.live and not P.Combat() and part ~= (self.fieldPart or false) then
            self.fieldPart = part
            self.PaintPreview()
        end
    end
    BindBarList(ui.elementPanel)
    Page.AttachLooks(ui)
    ui.body:HookScript("OnHide", function() ui.cdmLayoutPending = nil end)
    -- The preview can show before its section, while the header is docking.
    -- SetActive runs Layout and can resize that section. Let the host refresh
    -- activate the page after Show returns, or the queued check on a cache hit.
    ui.previewBody:HookScript("OnShow", function() QueueLayoutCheck(ui) end)
    M.TrackRefresh(ctx, function()
        if P.Combat() then return end
        if not ui.live then Activate(ui) end
        if not ui.live or not ui.previewBody:IsVisible() then return end
        Page.FollowBarShape(ui)
        -- Activation already painted these settings. Never skip a subsequent edit.
        if ui.cdmShownRevision == P.dataRevision then
            ui.cdmShownRevision = nil
            return
        end
        Page.PaintTabs(ui)
        Page.RefreshLooks(ui)
        ui.PaintPreview()
    end)
    ui.ShowLooks = function()
        if P.Combat() then return end
        Change(ui, "all", true)
        P.Refresh()
    end
    ui.looks.OpenLooks = ui.ShowLooks
    P.EditorNav.SetScopeValidator(ctx, function(scope) return scope == "all" or scope == "multiDot" or Page.Listed(scope) end)
    if not ctx.hiddenBuild and not ui.live then Activate(ui) end
end
