local _, P = ...
-- The lines MSUF adds to a tooltip, as the Tooltips editor's one "lines" row (registry flag
-- editor = "lines", TooltipsRegistryData.lua): a picture tile per line in the order the tooltip draws
-- them, with a sample value, the line's name and a tick; a click turns the line on or off. A line whose
-- setting is a choice (Targeted by: Group or Visible nameplates) keeps its dropdown under the tiles. A
-- line the kind lets you reorder (the unit's guild rank, target, zone, threat and "targeted by" lines,
-- the item's stack size and icon ID) is listed under "Order" with Move earlier / Move later; the
-- buttons write the kind's saved order (TooltipContentOrder.lua) and the tiles follow it. A line that a
-- hide rule keeps (Faction line ...) shows while its tile is ticked. Built once per row; a page refresh
-- repaints the ticks, the gates, the buttons and, when the saved order changed, the places.
local M, T, W, Tr = P.M, P.T, P.W, P.Tr
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local ID, DETAILS, ORDER_KEYS = "tooltipAppearance", "tooltipDetails", "ContentOrder$"
local mod = P.EditorRegistry.Module(ID)
local rows, registry = mod.rows, mod.registry
mod.adapter.titleRole = "section"
local Keys, Content, Adapter = P.TooltipsKeys, P.Suite.TooltipContent, P.TooltipsAdapter
local LINE_HEIGHT, MOVE_WIDTH, MOVE_HEIGHT, GAP, EDGE = 28, 22, 20, 4, 16
local COLUMNS, TILE_HEIGHT, TILE_GAP, HEADING = 3, 58, 6, 26
-- What each line shows in the sample (by its field or module); samples, not live data.
local SAMPLES = {
    titles = "Keeper", hideRealm = "Ysera", hideFaction = "Alliance", hideGuild = "Moonlight", hidePvP = "PvP",
    unitIdentityIcons = "Druid", unitCombatStatus = "In combat", target = "Mapko", unitFaction = "Alliance",
    guildRank = "Officer", itemLevel = "642", spec = "Balance", unitLocation = "Dornogal", unitMount = "Swift Cat",
    unitMountOwned = "Collected", unitClassification = "Elite", unitThreatStatus = "Tanking", unitThreatPercent = "78%",
    mythicForces = "4.2%", maxStack = "20", ownedMount = "Collected", iconID = "133754", unitTargeters = "3 players",
    tooltipIDs = "ID 2061", itemCounts = "12 in bags", tooltipMPlusScore = "2,814", auctionPriceTooltip = "12g 40s",
    gatheringTooltips = "Skill 150",
}

-- The Tooltip details field of a line key ("tooltipDetails:target" -> "target"), else nil.
local function FieldOf(key) return key:match("^" .. DETAILS .. ":(.+)$") end

-- The name the preview's samples know a line by: its field, or its module ("tooltipIDs:enabled" -> "tooltipIDs").
local function SampleKey(key) return FieldOf(key) or key:match("^(%w+):enabled$") end

-- The reorderable group of each line field of a kind (Content groups), built once per kind.
local groupMaps = {}
local function GroupMap(kind)
    local map = groupMaps[kind]
    if map then return map end
    map = {}
    for _, group in ipairs(Content.Groups(kind) or {}) do
        for _, field in ipairs(group[3]) do map[field] = group[1] end
    end
    groupMaps[kind] = map
    return map
end

local function IsOrdered(kind, key)
    local field = FieldOf(key)
    return field ~= nil and Content.Fields[kind] ~= nil and GroupMap(kind)[field] ~= nil
end

-- The line keys of a row (the registry's order setting keys hold the saved order, they are no lines).
local function LineKeys(keys)
    local lines = {}
    for _, key in ipairs(keys) do
        if not key:find(ORDER_KEYS) then lines[#lines + 1] = key end
    end
    return lines
end

-- The lines in the order the preview draws them: the reorderable lines fill the places the
-- reorderable lines take, sorted by their group's saved rank (TooltipPreviewBody.lua does the same).
local function Sequence(kind, keys)
    if not Content.Fields[kind] or kind == "unit" and (P.TooltipLineOrder.Saved(kind) or "") == "" then return keys end
    local ranks = Content.Priorities(kind, P.TooltipLineOrder.Saved(kind))
    local slots, moved = {}, {}
    for index, key in ipairs(keys) do
        local rank = IsOrdered(kind, key) and ranks[FieldOf(key)]
        if rank then
            slots[#slots + 1] = index
            moved[#moved + 1] = { key = key, rank = rank, index = index }
        end
    end
    table.sort(moved, function(a, b)
        if a.rank == b.rank then return a.index < b.index end
        return a.rank < b.rank
    end)
    local result = { unpack(keys) }
    for position, entry in ipairs(moved) do result[slots[position]] = entry.key end
    return result
end

------------------------------------------------------------------ gate
-- Why a line cannot be changed now (a reason, "" without one), or nil when it can.
local function Blocked(line)
    if not line.rule then return Tr("Unavailable on this client.") end
    local enabled, reason = P.RuleEnabled(ID, line.rule, nil, true)
    if not enabled then return reason or "" end
    local need = line.record.needs
    if need and not Adapter.Holds(need) then
        local needed = registry.Setting(need:match("^([^=]+)="))
        return Tr("Turn on \"%s\" to change this."):format(Tr(needed.label))
    end
end

------------------------------------------------------------------ one tile
local function PaintTile(tile, on)
    local colors = T.colors
    local edge = on and colors.accent or colors.borderSoft or colors.border
    T.ApplyBackdrop(tile, on and colors.header or colors.panel, edge)
    local value = on and colors.accent or colors.muted
    tile.value:SetTextColor(value[1], value[2], value[3], 1)
    local box = on and colors.accent or colors.borderSoft or colors.border
    tile.box:SetColorTexture(box[1], box[2], box[3], 1)
    tile.tick:SetShown(on)
end

function mod.adapter.HomeValue(home, scope)
    if scope ~= "unit" then return end
    if home.key == "style" then
        local layout = P.Get(ID, "tooltipLayout")
        local style = layout and layout.unitStyle
        return Tr(style == "custom" and "Custom" or style == "suite" and "Suite style" or "Like all")
    elseif home.key == "shown" then
        if not P.Get("tooltipVisibility", "enabled") or not P.Get("tooltipVisibility", "hideUnits") then return Tr("Always") end
        return Tr("Hidden")
    elseif home.key == "lines" then
        local count = 0
        local part = registry.Part("lines")
        for _, group in ipairs(registry.GroupsFor(part, scope)) do
            for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                if registry.Setting(key).editor == "lines" and not key:find(ORDER_KEYS) and Adapter.LineOn(key) then
                    count = count + 1
                end
            end
        end
        return Tr("%d on"):format(count)
    end
end

local function Tile(env, row, line)
    local key, label = line.key, Tr(line.record.label)
    local tile = PixelLayoutRegion(CreateFrame("Button", nil, row.frame, "BackdropTemplate"))
    tile:RegisterForClicks("LeftButtonUp")
    P.HM.SkipHistoryCheckpoint(tile)
    tile.value = T.Font(tile, "GameFontNormalLarge", SAMPLES[SampleKey(key)] or "", T.colors.accent)
    tile.value:SetPoint("TOPLEFT", tile, "TOPLEFT", 4, -10)
    tile.value:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -22, -10)
    tile.value:SetJustifyH("CENTER")
    tile.value:SetWordWrap(false)
    tile.name = T.Font(tile, "GameFontHighlightSmall", label, T.colors.text)
    tile.name:SetPoint("BOTTOMLEFT", tile, "BOTTOMLEFT", 6, 8)
    tile.name:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -6, 8)
    tile.name:SetWordWrap(false)
    tile.box = tile:CreateTexture(nil, "ARTWORK")
    tile.box:SetSize(12, 12)
    tile.box:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -6, -6)
    tile.tick = tile:CreateTexture(nil, "OVERLAY")
    tile.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    tile.tick:SetSize(16, 16)
    tile.tick:SetPoint("CENTER", tile.box, "CENTER")
    tile:SetScript("OnClick", function()
        if Blocked(line) ~= nil then return end
        local on = not Adapter.LineOn(key)
        local step = P.SwitchStepLabel(line.record.label, on, mod.spec.scopeLabels[env.scope])
        if P.WithHistory(step, "suite:" .. key, function() return Adapter.WriteLine(key, on) end) ~= false then
            P.TooltipsPage.RevealLine(SampleKey(key))
        end
    end)
    local _, module, rule = Keys.Split(key)
    local meta = P.Meta(mod.page, module, rule, "setting", env.sectionId)
    meta.label = label
    M.RegisterControlMetadata(tile, meta, label, "checkbox")
    if W.SetControlDisabledReason then W.SetControlDisabledReason(tile, function() return Blocked(line) end) end
    line.refreshers[#line.refreshers + 1] = function()
        local enabled = Blocked(line) == nil
        W.SetControlEnabled(tile, enabled)
        tile:SetAlpha(enabled and 1 or 0.5)
        PaintTile(tile, enabled and Adapter.LineOn(key) == true)
    end
    line.tile = tile
    return tile
end

-- A line whose setting is a choice (Targeted by: Off, Group, Visible nameplates) is its rule's own dropdown.
local function Choice(env, line, frame, width)
    local module = select(2, Keys.Split(line.key))
    local y, entries = P.RuleGrid(env.ctx, frame, mod.page, module, { rows.Proxy(line.rule) }, 0, width, nil, env.sectionId, 1)
    return -y, entries and entries[1] and entries[1].widget
end

local function MoveButton(frame, direction, x, step)
    local button = T.Button(frame, "", MOVE_WIDTH, MOVE_HEIGHT, { noSearch = true, history = false })
    button:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -4)
    P.ArrowIcon(button, direction)
    P.HM.SkipHistoryCheckpoint(button)
    M.AddTooltip(button, direction == "up" and "Move earlier" or "Move later", nil, { hook = true })
    button:SetScript("OnClick", step)
    return button
end

-- A line's place in the Order list: its name and the two buttons.
local function OrderLine(env, row, kind, line)
    local frame = PixelLayoutRegion(CreateFrame("Frame", nil, row.frame))
    frame:SetSize(env.controlWidth + EDGE, LINE_HEIGHT)
    local name = T.Font(frame, "GameFontHighlight", line.record.label, T.colors.text)
    name:SetPoint("LEFT", frame, "LEFT", EDGE, 0)
    local field, left = FieldOf(line.key), EDGE + env.controlWidth - 2 * MOVE_WIDTH - GAP
    line.up = MoveButton(frame, "up", left, function() P.TooltipLineOrder.Move(kind, field, -1) end)
    line.down = MoveButton(frame, "down", left + MOVE_WIDTH + GAP, function() P.TooltipLineOrder.Move(kind, field, 1) end)
    line.orderFrame = frame
end

local function BuildLine(env, row, kind, key)
    local line = { key = key, rule = rows.Rule(key), record = registry.Setting(key), refreshers = {} }
    row.widgets[#row.widgets + 1] = Tile(env, row, line)
    if line.rule and line.rule.choices then
        line.choiceFrame = PixelLayoutRegion(CreateFrame("Frame", nil, row.frame))
        line.choiceFrame:SetSize(env.controlWidth + EDGE, LINE_HEIGHT)
        local height, widget = Choice(env, line, line.choiceFrame, env.controlWidth)
        line.choiceFrame:SetHeight(height)
        if widget then row.widgets[#row.widgets + 1] = widget end
    end
    if IsOrdered(kind, key) then OrderLine(env, row, kind, line) end
    return line
end

------------------------------------------------------------------ the list
-- The reorder buttons: enabled while the line's group can still move that way (and Tooltip details is on).
local function PaintMoves(kind, line)
    if not line.up then return end
    local place, count = P.TooltipLineOrder.Place(kind, FieldOf(line.key))
    local free = place ~= nil and not P.Combat() and Adapter.Holds(DETAILS .. ":enabled=true")
    line.up:SetEnabled(free and place > 1 or false)
    line.down:SetEnabled(free and place < count or false)
end

local function Heading(row, text)
    local heading = T.Font(row.frame, "GameFontNormal", text, T.colors.title)
    heading:SetJustifyH("LEFT")
    return heading
end

-- Tiles in the drawn order, then the choice dropdowns, then the Order list.
local function Place(env, row, order, lines)
    local top = row.enableDetails and row.enableDetails:IsShown() and LINE_HEIGHT or 0
    local width = math.floor((env.controlWidth - TILE_GAP * (COLUMNS - 1)) / COLUMNS)
    for index, key in ipairs(order) do
        local tile = lines[key].tile
        local column, line = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
        tile:ClearAllPoints()
        tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", EDGE + column * (width + TILE_GAP), -top - line * (TILE_HEIGHT + TILE_GAP))
        tile:SetSize(width, TILE_HEIGHT)
    end
    local y = -top - math.ceil(#order / COLUMNS) * (TILE_HEIGHT + TILE_GAP) - GAP
    if row.allLines then
        row.allLines:SetPoint("TOPLEFT", row.frame, "TOPLEFT", EDGE, y - 8)
        y = y - 8 - HEADING
    end
    for _, key in ipairs(order) do
        local frame = lines[key].choiceFrame
        if frame then
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, y)
            y = y - frame:GetHeight()
        end
    end
    if row.orderHeading then
        row.orderHeading:ClearAllPoints()
        row.orderHeading:SetPoint("TOPLEFT", row.frame, "TOPLEFT", EDGE, y - 8)
        y = y - 8 - HEADING
        for _, key in ipairs(order) do
            local frame = lines[key].orderFrame
            if frame then
                frame:ClearAllPoints()
                frame:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 0, y)
                y = y - LINE_HEIGHT
            end
        end
    end
    return y
end

-- The row builder of editor = "lines": every line on the scope in its place, then the repaints.
local function Build(env, row, spec)
    local kind, keys, lines = env.scope, LineKeys(spec.keys), {}
    for _, key in ipairs(keys) do
        lines[key] = BuildLine(env, row, kind, key)
        if lines[key].orderFrame and not row.orderHeading then row.orderHeading = Heading(row, "Order") end
    end
    if kind == "unit" then row.allLines = Heading(row, "All lines") end
    if lines["tooltipDetails:target"] then
        row.enableDetails = P.Button(env.ctx, row.frame, Tr("Turn on Tooltip details to edit lines"), EDGE, 0,
            env.controlWidth, function() P.Set(DETAILS, "enabled", true) end, function() return P.Available(DETAILS) end)
        P.HM.SkipHistoryCheckpoint(row.enableDetails)
    end
    local y = Place(env, row, Sequence(kind, keys), lines)
    local placed = P.TooltipLineOrder.Saved(kind) or ""
    local function Repaint()
        local saved = P.TooltipLineOrder.Saved(kind) or ""
        local locked = row.enableDetails and not P.Get(DETAILS, "enabled")
        if saved ~= placed or row.enableDetails and row.enableDetails:IsShown() ~= locked then
            if row.enableDetails then row.enableDetails:SetShown(locked) end
            placed = saved
            Place(env, row, Sequence(kind, keys), lines)
        end
        for _, key in ipairs(keys) do
            local line = lines[key]
            for _, refresh in ipairs(line.refreshers) do refresh() end
            PaintMoves(kind, line)
        end
    end
    Repaint()
    M.TrackRefresh(env.ctx, Repaint)
    return y
end

rows.EDITORS.lines = Build
