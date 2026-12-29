local _, P = ...
-- Preview columns use the Menu2 committed-resize callback. The controls are built
-- once so their selection, input, and search targets survive every change of layout.
local Columns = {}
P.QoLColumns = Columns
local STACK_BELOW, SETTINGS_WIDTH = 760, 360
local TOP, SIDE_STAGE_HEIGHT = -16, 300

local function Column(parent, width)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, 1)
    return frame
end

local function AttachLayout(ctx, origin, ui, shared, position, paint)
    local details, pairsOnPage = origin:GetParent(), ctx.previewLayouts or {}
    ctx.previewLayouts, pairsOnPage[origin] = pairsOnPage, position
    local button, reset
    local function Refresh()
        for frame, apply in pairs(pairsOnPage) do
            if (frame ~= origin or not reset) and frame:IsVisible() then apply() end
        end
    end
    if shared.PairLayoutButton then
        button, reset = shared.PairLayoutButton(details, Refresh, paint)
    else
        button = shared.LayoutButton(details, Refresh, true)
    end
    button:SetPoint("TOPRIGHT", details, "TOPRIGHT", -54, -6)
    if ui then ui.layoutButton = button end
    origin:HookScript("OnShow", position)
    return reset
end

function Columns.Build(ctx, details, width, resize, spec)
    -- The host resizes full-width descendants. Only the side-by-side editors
    -- manage their own geometry, including the sample and its hit targets.
    local origin = Column(details, spec.stacked and width or 1)
    local shared = P.HM.EditorShell
    local header = shared and shared.PreviewFirst and 28 or 0
    origin:SetPoint("TOPLEFT", details, "TOPLEFT", 0, -header)
    local settingsWidth = spec.stacked and width or math.min(SETTINGS_WIDTH, width)
    local side = not spec.stacked and width >= STACK_BELOW
    local previewWidth = side and width - settingsWidth or width
    local preview, settings = Column(origin, previewWidth), Column(origin, settingsWidth)
    preview:SetPoint("TOPLEFT")
    local previewBottom, ui = spec.preview(preview, TOP, previewWidth, side and SIDE_STAGE_HEIGHT)
    local settingsBottom
    local reset
    local function Paint(fraction)
        preview:ClearAllPoints()
        settings:ClearAllPoints()
        if fraction > 0 and fraction < 1 then
            local rest = 1 - fraction
            preview:SetPoint("TOPLEFT", origin, "TOPLEFT", side and settingsWidth * rest or 0, side and 0 or settingsBottom * rest)
            settings:SetPoint("TOPLEFT", origin, "TOPLEFT", side and previewWidth * fraction or 0, side and 0 or previewBottom * fraction)
            return
        end
        local first = fraction == 1
        local a, b = first and preview or settings, first and settings or preview
        a:SetPoint("TOPLEFT", origin, "TOPLEFT", 0, 0)
        if side then b:SetPoint("TOPLEFT", a, "TOPRIGHT", 0, 0)
        else b:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, 0) end
    end
    local function Position()
        preview:SetHeight(math.max(1, -previewBottom))
        if reset then reset() else Paint((header == 0 or shared.PreviewFirst()) and 1 or 0) end
    end
    local function Bottom()
        return (side and math.min(previewBottom, settingsBottom) or previewBottom + settingsBottom) - header
    end
    local function Resized(bottom)
        settingsBottom = bottom
        settings:SetHeight(math.max(1, -bottom))
        if resize then resize(Bottom()) end
    end
    if header > 0 then reset = AttachLayout(ctx, origin, ui, shared, Position, Paint) end
    Position()
    settingsBottom = spec.settings(settings, TOP, settingsWidth, Resized, ui)
    settings:SetHeight(math.max(1, -settingsBottom))
    local function Reflow()
        local available = details:GetWidth()
        if available < 1 or math.abs(available - width) < 1 then return end
        width, side = available, not spec.stacked and available >= STACK_BELOW
        if spec.stacked then settings:SetWidth(width) end
        previewWidth = side and width - settingsWidth or width
        preview:SetWidth(previewWidth)
        if ui and ui.ReflowPreview then previewBottom = ui.ReflowPreview(previewWidth, side and SIDE_STAGE_HEIGHT) end
        Position()
        if resize then resize(Bottom()) end
    end
    if ctx.AddResizeCallback then ctx:AddResizeCallback(Reflow)
    else details:HookScript("OnSizeChanged", Reflow) end
    return Bottom()
end

-- Combine a switch and its only value while binding both old search identities to the same widget.
local gloss = { glossEnabled = { "glossStrength" } }
local PAIRS = {
    actionTracker = gloss, battleRes = gloss, enemyCastStack = gloss, skyriding = gloss,
    groupDeathAlert = { screen = { "scale" } },
    cursorEffects = { showDot = { "dotSize" } },
    navigationHUD = { showCompass = { "compassWidth" } },
    popupAttention = { dialogFont = { "fontSize" } },
    procAlerts = { pulse = { "pulseSpeed" } },
    navigation = { navigator = { "navigatorStyle", "Off-screen direction display", "choice" } },
    lootRolls = { showResults = { "resultSeconds" },
        urgentTimer = { "urgentSeconds" },
        fontShadow = { "fontShadowDistance", "Text shadow", "choice" } },
    lootWindow = { fontShadow = { "fontShadowDistance", "Text shadow", "choice" } },
}

local SHADOW_KEYS = { "fontShadow", "fontShadowOpacity" }

local function PairData(id, row, pair, switch, rule)
    row.label = P.Tr(pair[2] or rule.label)
    if pair[3] ~= "choice" then
        P.MergedRows.OffSlider(row, id, switch.key, rule, true, false)
        return
    end
    row.kind, row.values = "dropdown", { { value = 0, text = P.Tr("Off") } }
    for i, label in ipairs(rule.choices) do row.values[#row.values + 1] = { value = i, text = P.Tr(label) } end
    row.get = function() return P.Get(id, switch.key) and P.Get(id, rule.key) or 0 end
    P.MapDropdown(row, id, rule.key, function(value)
        value = tonumber(value)
        if not value then return end
        if value == 0 then return { [switch.key] = false }, switch.key end
        return { [switch.key] = true, [rule.key] = math.max(rule.min or 1, value) }
    end)
end

local CURSOR = "cursorEffects"
local Cursor = {}
P.CursorSettings = Cursor

local function Placement()
    if P.Get(CURSOR, "gcdDetached") then return 3 end
    return P.Get(CURSOR, "gcdOutside") and 2 or 1
end

local function PlacementValues(value)
    value = tonumber(value)
    if value and value >= 1 and value <= 3 then
        return { showGCD = true, gcdDetached = value == 3, gcdOutside = value == 2 }
    end
end

function Cursor.Place(value)
    local values = PlacementValues(value)
    if values and not P.Combat() then P.SetMany(CURSOR, values) end
end

local function AutoSize(value)
    if value == 0 then return P.Tr("Auto") end
    return tostring(value)
end

local function CursorRow(row, key)
    if key == "gcdDetached" then
        row.kind, row.get = "dropdown", Placement
        P.MapDropdown(row, CURSOR, key, PlacementValues)
        row.values = {
            { value = 1, text = P.Tr("Inside") }, { value = 2, text = P.Tr("Outside") },
            { value = 3, text = P.Tr("Free positioning") },
        }
    elseif key == "gcdStyle" then
        -- The outer swipe is always hollow. Keep the saved inner style.
        row.get = function() return Placement() == 2 and 2 or P.Get(CURSOR, "gcdStyle") end
    elseif key == "castSize" or key == "gcdCursorSize" or key == "trailDotSize" then
        row.format, row.valueBoxWidth = AutoSize, 88
    elseif key == "opacity" then
        row.label = P.Tr("Overall opacity (%)")
    end
end

function Columns.HasPairs(id) return PAIRS[id] ~= nil end

function Columns.RuleGrid(ctx, parent, page, id, rules, y, width, section, resized)
    local built = P.RuleRows(page, id, rules, nil, section)
    local linked = {}
    for i, rule in ipairs(built.pending) do
        if id == CURSOR then CursorRow(built.rows[i], rule.key) end
        local pair = PAIRS[id] and PAIRS[id][rule.key]
        local value = pair and P.catalog[id].rules[pair[1]]
        if value then
            PairData(id, built.rows[i], pair, rule, value)
            linked[value.key] = true
        end
    end
    for i = #built.pending, 1, -1 do
        if linked[built.pending[i].key] then table.remove(built.pending, i) table.remove(built.rows, i) end
    end
    if not linked.fontShadowDistance then
        return P.RuleGrid(ctx, parent, page, id, rules, y, width, nil, section, nil, built, true)
    end
    local shadows = {}
    for i = #built.pending, 1, -1 do
        local key = built.pending[i].key
        if key == "fontShadow" or key == "fontShadowOpacity" then
            shadows[key] = { rows = { table.remove(built.rows, i) }, pending = { table.remove(built.pending, i) }, strings = {} }
        end
    end
    local bottom, entries = P.RuleGrid(ctx, parent, page, id, rules, y, width, nil, section, nil, built, true)
    local frames = {}
    for _, key in ipairs(SHADOW_KEYS) do
        local data = shadows[key]
        if data then
            local frame = Column(parent, width)
            local endY, widgets = P.RuleGrid(ctx, frame, page, id, data.pending, 0, width, nil, section, 1, data, true)
            frame:SetHeight(math.max(1, -endY))
            frames[key] = frame
            for _, entry in ipairs(widgets) do entries[#entries + 1] = entry end
        end
    end
    local last, priorShown, priorOpacity
    local function Reflow()
        local shown = P.Get(id, "fontRendering") ~= P.Suite.FontRendering.SLUG
        local opacity = shown and P.Get(id, "fontShadow") == true
        if shown == priorShown and opacity == priorOpacity then return end
        priorShown, priorOpacity = shown, opacity
        local nextY = bottom
        for _, key in ipairs(SHADOW_KEYS) do
            local frame = frames[key]
            if frame then
                local visible = shown and (key == "fontShadow" or opacity)
                frame:SetShown(visible)
                if visible then
                    frame:ClearAllPoints()
                    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, nextY)
                    nextY = nextY - frame:GetHeight()
                end
            end
        end
        if last ~= nil and last ~= nextY and resized then resized(nextY) end
        last = nextY
    end
    Reflow()
    P.M.TrackRefresh(ctx, function() if parent:IsVisible() then Reflow() end end)
    parent:HookScript("OnShow", Reflow)
    return last, entries
end

-- Bookmarks and cold searches for the old value key land on the merged control.
local function ResolvePair(page, target)
    if page ~= "suite_qualityOfLife" and page ~= "gameplay" or type(target) ~= "table" then return end
    local id, key = (target.settingKey or ""):match("^msufsuite%.([^.]+)%.(.+)$")
    id = id or target.suiteModuleId or (target.sectionId or ""):match("^suite_qualityOfLife_([^_]+)_")
    if not (id and PAIRS[id]) then return end
    if not key and target.controlId then
        for switch, pair in pairs(PAIRS[id]) do
            for _, candidate in ipairs({ switch, pair[1] }) do
                local meta = P.Meta(page, id, candidate, "setting", target.sectionId)
                if meta.controlId == target.controlId then key = candidate break end
            end
            if key then break end
        end
    end
    local owner
    if id == CURSOR and (key == "gcdSize" or key == "gcdOpacity") and Placement() ~= 3 then
        owner = "gcdDetached"
    end
    if key == "fontShadow" or key == "fontShadowDistance" or key == "fontShadowOpacity" then
        if P.Get(id, "fontRendering") == P.Suite.FontRendering.SLUG then
            owner = "fontRendering"
        elseif key == "fontShadowOpacity" and not P.Get(id, "fontShadow") then
            owner = "fontShadow"
        end
    end
    for switch, pair in pairs(PAIRS[id]) do
        if key == pair[1] then owner = owner or switch end
    end
    if owner then return page, P.Meta(page, id, owner, "setting", target.sectionId), {} end
end
P.EditorTargets.QoLCombinedValues = ResolvePair

-- Keep each set of controls alive so search, undo and layout changes all
-- reach the same widget. The settings tabs never write to the profile.
local CURSOR_PANELS = {
    { "ring", "Ring", "look ringShape size ringThickness ringOpacity" },
    { "gcd", "Global cooldown", "showGCD gcdDetached gcdStyle gcdThickness gcdCursorSize gcdCursorOpacity" },
    { "dot", "Center dot", "showDot dotSize dotStyle dotThickness dotOpacity" },
    { "cast", "Casts", "showCast castStyle castSize castThickness castOpacity castSpark castEdgeScale" },
    { "trail", "Mouse trail", "showTrail trailStyle trailWidth trailDuration trailDotSize trailDotSpacing trailOpacity" },
    { "visibility", "Visibility", "opacity combatOnly zone cameraHoldOnly ringWhen gcdWhen castWhen" },
}

local function FreeCircle(ui, frame, bottom, width, page, section, register, reveal, footer)
    local extra = Column(frame, width + 32)
    ui.freeControls = extra
    extra:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, bottom)
    local rules = P.catalog[CURSOR].rules
    local nextY, entries = Columns.RuleGrid(ui.ctx, extra, page, CURSOR, { rules.gcdSize, rules.gcdOpacity }, 0, width, section)
    register(entries, reveal)
    local edit = Column(extra, width + 32)
    edit:SetPoint("TOPLEFT", extra, "TOPLEFT", 0, nextY - 6)
    edit:SetHeight(-footer(edit))
    extra:SetHeight(-nextY + 6 + edit:GetHeight())
    local shown
    local function Update()
        local free = Placement() == 3
        if free == shown then return end
        shown = free
        extra:SetShown(free)
        frame:SetHeight(-bottom + (free and extra:GetHeight() or 0))
        if ui.group == "gcd" then ui.ResizeSettings() end
    end
    Update()
    P.M.TrackRefresh(ui.ctx, Update)
end

local function CursorPanel(ui, column, y, width, page, section, spec, register, footer)
    local frame = Column(column, width + 32)
    frame:SetPoint("TOPLEFT", column, "TOPLEFT", 0, y)
    local rules = {}
    for key in spec[3]:gmatch("%S+") do rules[#rules + 1] = P.catalog[CURSOR].rules[key] end
    local bottom, entries = Columns.RuleGrid(ui.ctx, frame, page, CURSOR, rules, 0, width, section)
    local function Reveal() ui.SelectGroup(spec[1]) end
    register(entries, Reveal)
    frame:SetHeight(math.max(1, -bottom))
    if spec[1] == "gcd" then
        FreeCircle(ui, frame, bottom, width, page, section, register, Reveal, footer)
    end
    return frame
end

function Cursor.BuildSettings(ui, column, y, width, page, section, register, footer, resize)
    ui.settingsTitle = P.Text(column, "Settings", 16, y, width, P.T.colors.accent)
    local tabs, panels = {}, {}
    ui.tabs, ui.panels = tabs, panels
    local half, step = math.floor((width - 6) / 2), 32
    y = y - 24
    ui.ResizeSettings = function()
        if resize then resize(y - panels[ui.group]:GetHeight() - 10) end
    end
    local function Select(key, fromPad)
        local previous = ui.group
        if key == previous then return end
        ui.group = key
        ui.sample.group = key
        for name, panel in pairs(panels) do
            panel:SetShown(name == key)
            tabs[name]:SetActive(name == key)
        end
        if previous then
            ui.ResizeSettings()
            if not fromPad then ui.Paint() end
        end
    end
    ui.SelectGroup = Select
    for i, spec in ipairs(CURSOR_PANELS) do
        local key = spec[1]
        local x = 16 + (i - 1) % 2 * (half + 6)
        tabs[key] = P.Button(ui.ctx, column, spec[2], x, y, half, function() Select(key) end, nil, nil, { wrap = true })
        if i % 2 == 0 then
            local prior = tabs[CURSOR_PANELS[i-1][1]]
            local height = math.max(prior:GetHeight(), tabs[key]:GetHeight())
            prior:SetHeight(height)
            tabs[key]:SetHeight(height)
            y = y - math.max(step, height + 6)
        end
    end
    y = y - 4
    for _, spec in ipairs(CURSOR_PANELS) do
        panels[spec[1]] = CursorPanel(ui, column, y, width, page, section, spec, register, footer)
    end
    Select("ring")
    return y - panels[ui.group]:GetHeight() - 10
end
