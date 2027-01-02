local _, P = ...

local Kit, M, HM, Tr = P.SkinPageKit, P.M, P.HM, P.Tr
local Interaction, Layout = P.PreviewInteraction, P.TooltipPreviewLayout
local Preview = {}
P.TooltipPreview = Preview
local LAYOUT = "theme.tooltipLayout."
local ITEM, SPELL, UNIT, QUEST, LOOT, ENEMY, STACK, MOUNT, RIDER = 1, 2, 3, 4, 5, 6, 7, 8, 9
local PLAYER_ROWS = { { "Night Elf Druid", "" }, { "Alliance", "" }, { "", "" } }
local function SampleSpec(palette, border)
    return { role = "popup", radius = 0, border = border, motion = false, depth = false, media = "background",
        resolveFill = palette.Fill, appearanceToken = "tooltipPalette" }
end
local SAMPLES = {
    [ITEM] = { id = "item", label = "Items", name = function() return Tr("Trailblazer's cloak") end,
        icon = 133754, kind = function() return Tr("Back") end, level = 60, color = 3,
        rows = { { "Armor", "38" }, { "Intellect", "+12" }, { "Stamina", "+9" } } },
    [SPELL] = { id = "spell", label = "Spells", name = function() return Tr("Frostbolt") end,
        icon = 135846, kind = function() return Tr("Spell") end,
        rows = { { "Cast time", "2.0 s" }, { "Range", function() return Tr("40 yd") end },
            { "School", function() return Tr("Frost") end } } },
    [UNIT] = { id = "unit", label = "Units", own = true, name = function() return Tr("Thrynn") end,
        color = { r = 1, g = .49, b = .04 }, rows = PLAYER_ROWS },
    [QUEST] = { id = "quest", label = "Quests", name = function() return Tr("Quest objective progress") end,
        color = { r = 1, g = .82, b = .2 },
        rows = { { "Quests", "" }, { "Progress", "3/4" }, { "", "" } } },
    [LOOT] = { id = "loot", label = "Loot", name = function() return Tr("Trailblazer's cloak") end,
        icon = 133754, kind = function() return Tr("Back") end, level = 60, color = 3 },
    [ENEMY] = { id = "unit", enemy = true, keystone = true, label = "Enemy unit", name = function() return Tr("Boss Enemy") end,
        color = { r = .95, g = .28, b = .22 }, rows = { { "Level", "??" }, { "Humanoid", "Elite" }, { "", "" } } },
    [STACK] = { id = "item", stack = "3", label = "Consumables", name = function() return Tr("Healthstone") end,
        icon = 538745, rows = { { "Consumables", "" }, { "", "" }, { "", "" } } },
    [MOUNT] = { id = "spell", mount = true, label = "Mount", name = function() return Tr("Mount") end,
        icon = 132261, rows = { { "Mount", "" }, { "", "" }, { "", "" } } },
    [RIDER] = { id = "unit", mounted = true, own = true, label = "Mounted", name = function() return Tr("Thrynn") end,
        color = { r = 1, g = .49, b = .04 }, rows = PLAYER_ROWS },
}
-- Show me chips: { label, sample, chip width }. own: you, whose data the game reads directly; group: a group
-- member, whose zone Blizzard gives; any other player shows item level and spec only through the confirmed inspect. npc: in the friendly reaction color.
local UNIT_CHOICES, STRANGER = { { "Player", UNIT, 64 } }, nil
for _, data in ipairs({
    { "Group member", "Elara", "Night Elf Druid", 112, group = true }, { "Other player", "Kaelith", "Draenei Shaman", 100 },
    { "NPC", "Innkeeper", "Humanoid", 52, npc = true }, { "Pet", "Swift Cat", "Beast", 52, npc = true },
    { "Dead", "Thrynn", "Dead", 52, own = true },
}) do
    local index = #SAMPLES + 1
    SAMPLES[index] = { id = "unit", label = data[1], nonPlayer = data.npc, dead = data[1] == "Dead", own = data.own,
        group = data.group, name = function() return Tr(data[2]) end, color = data.npc and { r = 0, g = .6, b = .1 } or SAMPLES[UNIT].color,
        rows = { { data[3], "" }, { data.npc and "" or "Alliance", "" }, { "", "" } } }
    UNIT_CHOICES[#UNIT_CHOICES + 1] = { data[1], index, data[4] }
    if not (data.npc or data.own or data.group) then STRANGER = index end
end
Preview.UnitChoices = UNIT_CHOICES
local DETAIL_SAMPLES = {
    titles = UNIT, itemLevel = UNIT, inspectHovered = STRANGER, spec = UNIT, guildRank = UNIT,
    target = UNIT, unitCombatStatus = UNIT, unitIdentityIcons = UNIT, unitFaction = UNIT, unitLocation = UNIT,
    unitTargeters = UNIT, hideHealth = UNIT, hideFaction = UNIT, hidePvP = UNIT, hideRealm = UNIT, hideGuild = UNIT,
    selfTarget = ENEMY, unitClassification = ENEMY, unitThreatStatus = ENEMY, unitThreatPercent = ENEMY, mythicForces = ENEMY,
    ownedMount = MOUNT, unitMount = RIDER, unitMountOwned = RIDER, maxStack = STACK, iconID = ITEM,
    tooltipIDs = ITEM, itemCounts = ITEM, tooltipMPlusScore = UNIT, auctionPriceTooltip = ITEM,
}
local NEEDS_NORMAL = {
    titles = true, inspectHovered = true, ownedMount = true, unitMount = true, unitMountOwned = true, unitTargeters = true,
    maxStack = true, iconID = true, hideFaction = true, hidePvP = true, hideRealm = true, hideGuild = true,
    tooltipIDs = true, itemCounts = true, tooltipMPlusScore = true, auctionPriceTooltip = true,
}
local LAYERS = {
    { "header", "Header", "headerTexture", "height" }, { "title", "Title", "tint", "offset" },
    { "icon", "Icon", "icon", "iconSize" }, { "data", "Details", "level" },
    { "rule", "Accent line", "rule" }, { "border", "Tooltip frame", "borderMode" },
    { "background", "Background", "backgroundTexture" },
}

local VITAL_LAYERS = {
    { "health", "Health bar", "unitHealth", "unitHealth" },
    { "healthText", "Health text", "unitHealthTextFormat", "unitHealthText" },
    { "power", "Resource bar", "unitPower", "unitPower" },
    { "powerText", "Power text", "unitPowerTextFont", "unitPowerText" },
}

-- True preview: the custom card shows only while the kind's style draws it in the game.
function Preview.Setting(preview, field)
    if field == preview.sampleField then return preview.sampleValue end
    return preview.card.Setting(field)
end

local function IsDetailed(preview, sample)
    local choice
    if preview.sampleField == sample.id .. "Style" then choice = preview.sampleValue end
    return preview.card.TypeStyle(sample.id, choice) == "custom"
end

local Paint, SelectTitle
-- The tooltip kind a sample shows: ENEMY stands for every non-player unit.
local function KindOf(sample)
    return sample.enemy and "creature" or sample.id
end
local KIND_SAMPLES = { item = ITEM, spell = SPELL, unit = UNIT, creature = ENEMY, quest = QUEST, loot = LOOT }
-- The kind's other samples (a consumable, a mount spell, a player on a mount): the Sample menu's choices.
local VARIANTS = { item = { ITEM, STACK }, spell = { SPELL, MOUNT }, unit = { UNIT, RIDER } }
local function IsVariant(index) return index >= STACK end

local function SelectSample(preview, index, nativeUnit)
    preview.kit:Release()
    preview.selected, preview.nativeUnit = index, nativeUnit or index == RIDER
    Paint(preview)
end

local function SetScenario(preview, value)
    preview.kit:Release()
    preview.scenario, preview.restricted = value, value == "restricted"
    Paint(preview)
end

-- Whether the position editing shows: a Position part is selected in the editor (the
-- page's AnchorEditing). The frame is then the anchor's handle.
function Preview.AnchorEditing(preview)
    local editing = preview.ui.AnchorEditing
    return editing ~= nil and editing() == true
end

-- Shows the sample that demonstrates the detail `key`; with `keepKind` one of
-- the current kind's own samples.
local function RevealSample(preview, key, keepKind)
    local index, current = DETAIL_SAMPLES[key], preview.selected
    if not index then return end
    local sample = SAMPLES[current]
    if key == "iconID" and (current == SPELL or current == STACK)
        or (key == "target" or key == "unitCombatStatus" or key == "unitTargeters" or key == "hideHealth") and sample.id == "unit" then
        index = current
    end
    if keepKind then
        if key == "iconID" and KindOf(sample) == "spell" then index = SPELL
        elseif KindOf(SAMPLES[index]) ~= KindOf(sample) then index = current end
    end
    local lifted = NEEDS_NORMAL[key] and preview.restricted
    if index == current and not lifted then return end
    if lifted then preview.scenario, preview.restricted = "normal", false end
    SelectSample(preview, index, SAMPLES[index].id == "unit")
end

local function RevealDetail(ui, key)
    local preview = ui.tooltipPreview
    if not preview or not preview.root:IsVisible() then return end
    RevealSample(preview, key)
end

function P.BindTooltipDetailPreview(ui, rows)
    for _, row in ipairs(rows) do
        if DETAIL_SAMPLES[row.id] then
            local key, read, write = row.id, row.get, row.set
            row.set = function(value)
                local previous = read()
                write(value)
                if read() ~= previous then RevealDetail(ui, key) end
            end
        end
    end
end

-- A bar value opens its font menu. Other handles open their part in All settings.
local function Open(preview, spec)
    if (spec[1] == "healthText" or spec[1] == "powerText") and P.OpenTooltipHealthTextMenu(preview, spec[1]) then return true end
    local open = preview.ui.OpenHandle
    return open ~= nil and open(spec) == true
end

-- The native painter anchors bars below its parent. Inset that edge inside both sample frames.
function Preview.CreateInsetVitals(vitals, frame)
    local inset = CreateFrame("Frame", nil, frame)
    inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 10, 0)
    inset:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -10, 0)
    inset:SetHeight(1)
    return vitals.CreatePreview(inset)
end

function Preview.FitVitals(frame, view, depth)
    local height = frame:GetHeight()
    view.parent:SetHeight(height)
    if depth > 0 then frame:SetHeight(height + depth + 8) end
end

local function Sample(preview)
    local frame = CreateFrame("Frame", nil, preview.stage)
    frame:SetPoint("CENTER")
    preview.skin.Surface.Attach(frame, preview.paintChrome)
    preview.frame, preview.surfaceSpec = frame, preview.paintChrome
    if preview.skin.TooltipVitals then preview.vitals = Preview.CreateInsetVitals(preview.skin.TooltipVitals, frame) end
    local card = preview.card.Create(frame)
    card.frame:SetPoint("TOPLEFT")
    card.frame:SetPoint("TOPRIGHT")
    preview.header = card
    preview.outline = preview.card.CreateOutline(frame)
    preview.outline.frame:SetFrameLevel(frame:GetFrameLevel() + 8)
    local compact = frame:CreateFontString(nil, "OVERLAY", "GameTooltipHeaderText")
    compact:SetPoint("TOPLEFT", 14, -11)
    compact:SetPoint("TOPRIGHT", -12, -11)
    compact:SetJustifyH("LEFT")
    compact:SetWordWrap(false)
    preview.compact = compact
    local lootFill = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
    lootFill:SetAllPoints()
    lootFill:SetAtlas("looting_itemcard_bg")
    local lootEdge = frame:CreateTexture(nil, "BORDER")
    lootEdge:SetAllPoints()
    lootEdge:SetAtlas("looting_itemcard_stroke_normal")
    local lootIcon = P.Suite.PrepareIconTexture(frame:CreateTexture(nil, "ARTWORK"), true)
    lootIcon:SetPoint("LEFT", 6, 0)
    lootIcon:SetSize(36, 36)
    preview.lootFill, preview.lootEdge, preview.lootIcon = lootFill, lootEdge, lootIcon
    local body = CreateFrame("Frame", nil, frame)
    body:SetPoint("TOPLEFT", 14, -57)
    body:SetPoint("BOTTOMRIGHT", -14, 9)
    preview.body = body
    local rows = {}
    for index = 1, 20 do
        local y = -(index - 1) * 19
        local label = body:CreateFontString(nil, "OVERLAY", "GameTooltipText")
        local value = body:CreateFontString(nil, "OVERLAY", "GameTooltipText")
        label:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
        label:SetPoint("TOPRIGHT", body, "TOPRIGHT", -58, y)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
        value:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, y)
        value:SetTextColor(.62, .83, 1)
        rows[index] = { label, value }
    end
    preview.rows = rows
end

local function LayerTargets(preview)
    local header = preview.header
    local targets = { header = header.frame, title = header.title, icon = header.icon, data = preview.body,
        rule = header.rule, border = preview.outline.edges[1], background = preview.frame }
    if preview.vitals then
        for _, spec in ipairs(VITAL_LAYERS) do targets[spec[1]] = preview.vitals[spec[1]] end
    end
    return targets
end

local function PlaceHit(handle, region) handle:ClearAllPoints() handle:SetAllPoints(region) end

local Position = P.TooltipPositionPreview
local ReadAnchor, WriteAnchor = Position.Read, Position.Write
local PlaceAnchor, DragAnchor, Clamp = Position.Place, Position.Drag, Position.Clamp

local function Movable(preview, handle)
    if not handle or not handle:IsVisible() then return false end
    if Position.IsAnchor(preview, handle) then return Position.CanMove(preview) end
    if handle == preview.scaleButton then return not preview.usesPanel and P.Get("tooltipVisibility", "enabled") == true end
    local key = handle.spec[1]
    if key == "health" then return preview.card.Setting("unitHealth") == "show" end
    if key == "power" then return preview.card.Setting("unitPower") == true end
    if key == "healthText" or key == "powerText" then return true end
    return handle.spec[4] ~= nil and SAMPLES[preview.selected].id ~= "loot" and preview.header.frame:IsShown()
end

local function BarPrefix(handle)
    local field = handle and handle.spec[4]
    if field == "unitHealth" or field == "unitPower" or field == "unitHealthText" or field == "unitPowerText" then return field end
end

local function SizeField(handle)
    local field = handle and handle.spec[4]
    return (field == "iconSize" or field == "height") and field or nil
end

-- The name bar under the preview shows only while it has something to say: the selected element
-- the selection bar does not name (one that cannot move), or that the game hides this tooltip.
-- Returns whether its shown state changed.
local function ShowBar(preview, named)
    local bar = preview.bar
    preview.barNamed = named
    local show = named or bar.hint ~= nil
    if bar:IsShown() == show then return false end
    bar:SetShown(show)
    return true
end

local function Highlight(preview, handle)
    if handle then preview.inspectedKey = nil end
    local selection = preview.selection
    if selection then
        local show = Movable(preview, handle)
        local changed = ShowBar(preview, handle ~= nil and not show)
        if selection:IsShown() ~= show or changed then
            selection:SetShown(show)
            Layout.Place(preview)
        end
        if show then
            local single = SizeField(handle) or handle == preview.scaleButton
            local scalar = single == "height" and "H" or single == "iconSize" and "S" or "%"
            selection.axisX.title:SetText(single and scalar or "X")
            selection.axisY.title:SetText("Y")
            selection.axisY:SetShown(not single)
            M.PreviewSelectionBar.Refresh(preview.stage)
        end
    end
    local open = handle and handle.open
    Interaction.Select(preview.bar, handle, handle and handle.spec[2], open, 0)
    local refresh = preview.ui.Refresh
    if refresh then refresh(preview) end
end

local function ReadOffsets(preview, handle)
    if Position.IsAnchor(preview, handle) then return ReadAnchor(preview) end
    if handle and handle == preview.scaleButton then return Position.Scale(preview, true), 0 end
    local prefix = BarPrefix(handle)
    if prefix then return preview.card.Setting(prefix .. "X"), preview.card.Setting(prefix .. "Y") end
    local size = SizeField(handle)
    if size then return preview.card.Setting(size), 0 end
    return preview.card.Setting("x"), preview.card.Setting("y")
end

local function WriteOffsets(preview, x, y, handle)
    if Position.IsAnchor(preview, handle) then return WriteAnchor(preview, x, y) end
    if P.Combat() or not preview.root:IsVisible() then return false end
    if handle and handle == preview.scaleButton then return Position.WriteScale(preview, x) end
    local prefix = BarPrefix(handle)
    if prefix then
        local yKey = P.TooltipsPreviewGrips.Fitted(preview, handle) and prefix .. "Y"
        if yKey then
            local current = preview.card.Setting(yKey)
            if y ~= current then y = Clamp(y, preview.card.Range(yKey)) end
            if y == current then return false end
        end
        return Kit.Change(preview.skin, handle.spec[2], LAYOUT .. prefix .. "Position", function()
            if yKey then return preview.card.Set(yKey, y) end
            return preview.card.SetUnitBarOffsets(prefix, x, y)
        end)
    end
    local kind, size = SAMPLES[preview.selected].id, SizeField(handle)
    if size then
        local min, max = preview.card.Range(size)
        return Kit.Change(preview.skin, handle.spec[2], LAYOUT .. size, function()
            return preview.card.Set(size, Clamp(x, min, max), kind)
        end)
    end
    return Kit.Change(preview.skin, "Tooltip builder", LAYOUT .. "position", function()
        return preview.card.SetOffsets(x, y, kind)
    end)
end

local function BindAnchorHandle(preview, key, button)
    button.spec = { "anchor", "Tooltip anchor" }
    button.open = function() return Open(preview, button.spec) end
    button:Hide()
    preview.kit:Add(key, button, function() return ReadAnchor(preview) end, function(x, y, dragged)
        if dragged and not (preview.dragProfile and preview.dragProfile() and preview.dragMode == Position.Mode(preview)) then
            return false
        end
        -- An arrow press moves the tooltip on screen as a drag does, by one unit a step.
        local startX, startY = ReadAnchor(preview)
        return WriteAnchor(preview, DragAnchor(preview, x - startX, y - startY, not dragged))
    end, {
        can = function() return Movable(preview, button) end,
        scale = function() return preview.stage:GetEffectiveScale() end,
        follow = function(_, dx, dy)
            if preview.anchorMode and preview.anchorMode == Position.Mode(preview) then
                PlaceAnchor(preview, DragAnchor(preview, dx, dy))
            end
        end,
    })
    HM.SkipHistoryCheckpoint(button)
end

-- The tooltip frame itself is the anchor's handle (no "Tooltip anchor" caption on the canvas).
local function BuildAnchorHandle(preview)
    local surface = CreateFrame("Button", nil, preview.frame)
    surface:SetAllPoints(preview.frame)
    surface:SetFrameLevel(preview.stage:GetFrameLevel() + 14)
    preview.anchorSurface = surface
    BindAnchorHandle(preview, "anchorSurface", surface)
end

-- The whole tooltip's scale: the frame's box (no mouse of its own, so the parts under it keep
-- their clicks). The inspector's "Select in preview" selects it for the exact value; the shared
-- resize grips (TooltipsPreviewGrips.lua) sit on its corners while the whole tooltip is inspected.
local function BuildScaleHandle(preview)
    local button = CreateFrame("Button", nil, preview.stage)
    button:SetAllPoints(preview.frame)
    button:SetFrameLevel(preview.stage:GetFrameLevel() + 40)
    button.spec = { "scale", "Main tooltip scale (%)" }
    button.open = function() return Open(preview, button.spec) end
    preview.scaleButton = button
    button:Hide()
    preview.kit:Add("scale", button, function() return Position.Scale(preview, true), 0 end,
        function(x) return Position.WriteScale(preview, x) end, { can = function() return Movable(preview, button) end })
    button:EnableMouse(false)
    HM.SkipHistoryCheckpoint(button)
end

local function BindDrag(preview, handle)
    local field = handle.spec[4]
    local card = preview.card
    local offset = field == "offset"
    local vertical = field == "height"
    local function Read()
        if offset then return ReadOffsets(preview) end
        local value = card.Setting(field)
        return value, 0
    end
    local function Clamp(value)
        local min, max = card.Range(field)
        return math.max(min, math.min(max, math.floor(value + .5)))
    end
    local function Write(x, y, dragged)
        if dragged and not (preview.dragProfile and preview.dragProfile() and preview.dragDatabase == preview.skin.DB) then
            return false
        end
        if vertical then x = dragged and card.Setting(field) - y or x + y end
        return WriteOffsets(preview, x, y, handle)
    end
    local function Follow(_, dx, dy)
        local x, y = Read()
        if offset then
            local minX, maxX = card.Range("x")
            local minY, maxY = card.Range("y")
            card.PlaceContent(preview.header, math.max(minX, math.min(maxX, x + dx)),
                math.max(minY, math.min(maxY, y + dy)))
        else
            preview.dragSize = preview.dragSize or {}
            preview.dragSize[field] = Clamp(vertical and x - dy or x + dx)
            Paint(preview)
        end
    end
    return Read, Write, Follow
end

-- A bar's X/Y offsets (its width and height are the shared resize grips).
local function BindBarDrag(preview, handle)
    local card, prefix = preview.card, BarPrefix(handle)
    local keyA, keyB = prefix .. "X", prefix .. "Y"
    local ax, bx = card.Range(keyA)
    local ay, by = card.Range(keyB)
    local function Read() return card.Setting(keyA), card.Setting(keyB) end
    local function Write(x, y, dragged)
        if dragged and not (preview.dragProfile and preview.dragProfile() and preview.dragDatabase == preview.skin.DB) then return false end
        if not Movable(preview, handle) then return false end
        return WriteOffsets(preview, x, y, handle)
    end
    local function Follow(_, dx, dy)
        preview.dragSize = preview.dragSize or {}
        local drag, draft = preview.kit.drag, preview.dragSize[prefix] or {}
        preview.dragSize[prefix] = draft
        draft.x = drag and not P.TooltipsPreviewGrips.Fitted(preview, handle) and Clamp(drag.ox + dx, ax, bx) or nil
        draft.y = drag and Clamp(drag.oy + dy, ay, by) or nil
        Paint(preview)
    end
    return Read, Write, Follow
end

local function GroupMember(preview, handle)
    if not (handle and Movable(preview, handle)) then return nil end
    if BarPrefix(handle) or (handle.spec and handle.spec[4] == "offset") then return handle end
end

local function GroupLimits(preview, handle)
    local card, prefix = preview.card, BarPrefix(handle)
    local minY, maxY = card.Range(prefix and prefix .. "Y" or "y")
    if P.TooltipsPreviewGrips.Fitted(preview, handle) then return false, { min = minY, max = maxY } end
    local minX, maxX = card.Range(prefix and prefix .. "X" or "x")
    return { min = minX, max = maxX }, { min = minY, max = maxY }
end

local function GroupTarget(preview, handle)
    local key = handle and handle.spec and handle.spec[1]
    local targets = key and LayerTargets(preview)
    return targets and targets[key] or handle
end

local function TooltipGroup(preview)
    return P.PreviewGroup.Options("tooltipAppearance", {
        member = function(handle) return GroupMember(preview, handle) end,
        limits = function(handle) return GroupLimits(preview, handle) end,
        target = function(handle) return GroupTarget(preview, handle) end,
        rides = function(handle, set)
            local h = preview.handles
            local bar = handle == h.healthText and h.health or handle == h.powerText and h.power
            if not bar or not set[bar] then return false end
            return P.TooltipsPreviewGrips.Fitted(preview, bar) and "y" or true
        end,
        guard = function()
            local db, profile = preview.skin and preview.skin.DB, P.ProfileGuard()
            return function() return profile() and preview.skin and preview.skin.DB == db and preview.root:IsVisible() end
        end,
        batch = function(fn)
            if P.Combat() or not preview.skin then return false end
            local prev = Kit.batch
            Kit.batch = true
            local ok = P.WithHistory(Tr("Tooltip builder"), "suite:skin." .. LAYOUT .. "multiple", fn)
            Kit.batch = prev
            if not Kit.batch then P.Refresh() end
            return ok
        end,
    })
end

local function BuildHandles(preview)
    local stage = preview.stage
    local snapper = P.PreviewSnap.New({ layer = stage,
        targets = function(handle) return P.PreviewSnap.Targets(handle, preview.kit.list, stage) end })
    preview.kit = Interaction.Handles(preview.host, {
        snap = function(_, dx, dy, scale)
            if snapper.active then return snapper:Apply(dx, dy, scale) end
            return dx, dy
        end,
        owner = stage, manualDrag = true, escape = function() preview.kit:Release() end,
        group = TooltipGroup(preview),
        mark = function(handle, selected) Interaction.Outline(handle, selected) end,
        overlap = {
            label = function(handle) return handle.spec[2] end,
            select = function(handle)
                preview.kit:Select(handle)
                handle.open()
            end,
        },
        pointerHeld = function() return IsMouseButtonDown("LeftButton") end,
        click = function(handle, button, moved)
            if not moved and not P.Combat() and (button == "RightButton" or not Movable(preview, handle)) then return handle.open() end
        end,
        select = function(handle) Highlight(preview, handle) end,
        tip = function(handle, entered)
            if preview.kit:Selected() ~= handle and not preview.kit:Grouped(handle) then
                Interaction.Outline(handle, entered, 1)
            end
        end,
        drag = function(handle, phase)
            if phase == "start" and not preview.anchorMode and P.TooltipKinds.Current() == "unit" then
                snapper:Begin(handle)
            end
            if phase == "press" then
                preview.dragProfile, preview.dragDatabase = P.ProfileGuard(), preview.skin.DB
                preview.dragMode = preview.anchorMode
            end
            if phase == "done" or phase == "cancel" then
                snapper:End()
                preview.dragProfile, preview.dragDatabase, preview.dragMode = nil, nil, nil
                if preview.dragSize then
                    preview.dragSize = nil
                    Paint(preview)
                end
            end
        end,
    })
    local targets = LayerTargets(preview)
    for index, spec in ipairs(preview.layerSpecs) do
        local key = spec[1]
        local handle = CreateFrame("Button", nil, preview.frame)
        handle:SetFrameLevel(stage:GetFrameLevel() + (key == "background" and 13 or 14 + index))
        handle.spec, handle.open = spec, function() return Open(preview, spec) end
        if SizeField(handle) then handle.openSize = function() return Open(preview, { key, spec[2], spec[4] }) end end
        PlaceHit(handle, targets[key])
        preview.handles[key] = handle
        local read, write, follow
        if BarPrefix(handle) then read, write, follow = BindBarDrag(preview, handle)
        elseif spec[4] then read, write, follow = BindDrag(preview, handle) end
        local controls = follow and { follow = follow, can = function() return Movable(preview, handle) end }
        if key == "healthText" or key == "powerText" then controls.clicks = { "LeftButtonUp", "RightButtonUp" } end
        preview.kit:Add(key, handle, read, write, controls)
        HM.SkipHistoryCheckpoint(handle)
    end
end

local function RefreshAnchorMode(preview, sampling)
    local mode, source
    local layout = Preview.AnchorEditing(preview)
    if layout then mode, source = Position.Mode(preview, sampling and P.PreviewValue or nil) end
    if layout == preview.anchorEditor and mode == preview.anchorMode
        and source == preview.anchorSource and preview.lastSource == preview.positionSource
        and (sampling or preview.anchorSurface:IsShown() == Position.CanMove(preview)) then return end
    preview.anchorMode, preview.anchorSource, preview.lastSource, preview.anchorEditor = mode, source, preview.positionSource, layout
    if not sampling then
        local movable = Position.CanMove(preview)
        preview.anchorSurface:SetShown(movable)
        if not movable and Position.IsAnchor(preview, preview.kit:Selected()) then preview.kit:Release() end
    end
    Layout.Place(preview)
end

local function FitTextHandle(preview, key, bar)
    local text, handle = preview.vitals[key], preview.handles[key]
    local shown = bar:IsShown() and text:IsShown()
    handle:SetShown(shown)
    if not shown then return end
    local align = text:GetJustifyH()
    if align ~= "CENTER" and align ~= "RIGHT" then align = "LEFT" end
    handle:ClearAllPoints()
    handle:SetPoint(align, text, align)
    handle:SetSize(math.max(14, math.min(text:GetStringWidth(), text:GetWidth()) + 3), math.max(10, text:GetStringHeight()))
end

local function PaintVitals(preview, sample, sampling)
    if not preview.vitals then return end
    local unit = sample.id == "unit"
    local panel = preview.usesPanel
    local legacyHidden = P.TooltipDetailsEnabled() and P.Get("tooltipDetails", "hideHealth")
    -- True preview: the bars draw exactly as their settings say (no preview-only hide flags).
    local height = preview.skin.TooltipVitals.PaintPreview(preview.vitals, unit, panel, legacyHidden,
        true, true, preview.dragSize, preview.restricted, preview.shapeTrial)
    Preview.FitVitals(preview.frame, preview.vitals, height)
    if sample.dead then
        preview.vitals.health:SetValue(0)
        preview.vitals.healthText:SetText(Tr("Dead"))
    end
    if not sampling then
        FitTextHandle(preview, "healthText", preview.vitals.health)
        FitTextHandle(preview, "powerText", preview.vitals.power)
        preview.handles.health:SetShown(preview.vitals.health:IsShown())
        preview.handles.power:SetShown(preview.vitals.power:IsShown())
    end
    if preview.insetHeight ~= height then
        preview.insetHeight = height
        Layout.Place(preview)
    end
end

-- The part of the frame the Tooltip frame element selects: the outline's top edge, the loot
-- row's stroke, or - with Keep, where the outline is off - the top of the frame's own border.
local function PaintBorderHandle(preview, loot, outlined)
    local handle, lootEdge, outline = preview.handles.border, preview.lootEdge, preview.outline
    local kept = outlined and not loot and not outline.frame:IsShown()
    if loot and lootEdge:IsShown() or kept then
        local edge = kept and preview.frame or lootEdge
        handle:ClearAllPoints()
        handle:SetPoint("TOPLEFT", edge)
        handle:SetPoint("TOPRIGHT", edge)
        handle:SetHeight(3)
    else PlaceHit(handle, outline.edges[1]) end
    handle:SetShown(outline.frame:IsShown() or loot and lootEdge:IsShown() or kept)
end

local function PaintCard(preview, sampling)
    if not preview.root:IsVisible() then return end
    sampling = sampling or P.PreviewChoice("tooltipDetails") ~= nil
    RefreshAnchorMode(preview, sampling)
    for i, chip in ipairs(preview.chips or {}) do chip:SetActive(UNIT_CHOICES[i][2] == preview.selected) end
    local sample, card, header = SAMPLES[preview.selected], preview.card, preview.header
    preview.usesPanel = sample.id == "unit" and P.TooltipPreviewUsesPanel(preview)
    preview.scaleButton:SetShown(not preview.usesPanel
        and P.Available("tooltipVisibility") == true and P.Get("tooltipVisibility", "enabled") == true)
    if preview.scaleLink then preview.scaleLink:SetShown(preview.scaleButton:IsShown()) end
    local draft = P.PreviewChoice("tooltipAppearance")
    preview.shapeTrial = draft and draft.config.uiShape
    local loot, rich = sample.id == "loot", IsDetailed(preview, sample)
    local matching = loot and card.MatchesLootSurface(Preview.Setting(preview, "lootSurface"), rich and "custom" or "suite")
    local extra = P.PaintTooltipPreviewSample(preview, sample, rich, matching, sampling)
    if preview.bodyExtra ~= extra then
        preview.bodyExtra = extra
        Layout.Place(preview)
    end
    PaintVitals(preview, sample, sampling)
    local scale = preview.usesPanel and 1 or Position.Scale(preview) / 100
    if preview.nativeScale ~= scale then
        preview.nativeScale = scale
        Layout.Place(preview)
    end
    PlaceAnchor(preview)
    local outline = preview.outline
    -- Tooltip details' border color wins over the title's. The game tints Blizzard's edge, which only a card's own outline covers.
    local r, g, b = P.TooltipPreviewBorderColor(preview, sample)
    local outlined = rich or matching or not loot and preview.palette.IsActive() or r ~= nil
    if outlined then
        local mode = Preview.Setting(preview, "borderMode")
        if r then mode = rich and (mode == "suite" and "tint" or mode ~= "native" and mode) or "title"
        elseif rich then r, g, b = header.r, header.g, header.b
        else r, g, b = preview.compact:GetTextColor() end
        card.PaintOutline(outline, preview.frame, preview.frame, r, g, b, preview.cardShape, mode)
    else outline.frame:Hide() end
    -- Tooltip visibility hides this kind in the game: the sample dims, the bar says why.
    local hidden, key = P.TooltipPreviewHidden(preview, sample)
    preview.frame:SetAlpha(hidden and .35 or 1)
    preview.bar.hint = hidden and (key and Tr("Hidden in the game · hold %s", true):format(Tr(key)) or "Hidden in the game") or nil
    -- Hiding an editor handle invokes its OnHide and can clear the selection.
    -- A temporary sample only paints the card, never its editing controls.
    if sampling then return end
    local handles = preview.handles
    PlaceHit(handles.title, rich and header.title or preview.compact)
    PlaceHit(handles.header, rich and header.frame or preview.compact)
    handles.header:SetShown(rich)
    handles.title:Show()
    PlaceHit(handles.icon, loot and preview.lootIcon or header.icon)
    PlaceHit(handles.data, loot and header.meta or preview.body)
    handles.icon:SetShown(loot and preview.lootIcon:IsShown() or header.icon:IsShown())
    handles.rule:SetShown(header.rule:IsShown())
    handles.data:SetShown(not loot or rich)
    PaintBorderHandle(preview, loot, outlined)
    handles.background:Show()
    if ShowBar(preview, preview.barNamed) then Layout.Place(preview) end
    Interaction.Refresh(preview.bar)
    if preview.selection and preview.selection:IsShown() then M.PreviewSelectionBar.Refresh(preview.stage) end
    -- The commit or the end of a drag paints once more: the list and the inspector follow then, not per frame.
    if preview.kit.drag then return end
    preview.kit:CheckGroup()
    local refresh = preview.ui.Refresh
    if refresh then refresh(preview) end
end
Paint = function(preview, sampling)
    if preview.sampleField then return preview.card.PaintSample(preview.sampleField, preview.sampleValue, PaintCard, preview) end
    PaintCard(preview, sampling)
end
SelectTitle = function(preview)
    if P.Combat() or not preview.root:IsVisible() then return false end
    if not preview.frame:IsShown() then SetScenario(preview, "normal") end
    -- The title as the kind draws it: the card's title, or the Suite style's name (never a forced card).
    preview.kit:Release()
    Paint(preview)
    preview.kit:Select(preview.handles.title)
    return true
end

function Position.SelectSource(preview, source)
    preview.kit:Release()
    preview.positionSource = source
    Paint(preview)
    local handle = preview.anchorSurface
    if handle:IsVisible() and not P.Combat() then preview.kit:Select(handle) end
end

-- Card settings are owned by the tooltip engine, independently of catalog
-- settings. Keep the trial on the options card and leave the inspector alone.
function Preview.Try(field, value)
    local preview = P.TooltipsPage.preview
    if not preview then return end
    if field == "paletteDirection" and value then value = value:upper() end
    preview.sampleField, preview.sampleValue = value ~= nil and field or nil, value
    if not P.Combat() then Paint(preview, true) end
end

local function Build(ui, skin)
    local root = CreateFrame("Frame", nil, ui.header)
    root:SetAllPoints(ui.header)
    local stage = CreateFrame("Frame", nil, root)
    P.LookPage.Stone(stage)
    local preview = { ui = ui, skin = skin, card = skin.ItemTooltipCard, root = root, stage = stage,
        selected = ITEM, scenario = "normal", positionSource = "default", handles = {}, rowSettings = {}, rowAlias = {},
        palette = skin.TooltipPalette, samples = SAMPLES, center = CreateFrame("Frame", nil, root), movable = Movable }
    P.PreviewChoice("tooltipDetails", root, Paint, preview, true)
    P.PreviewChoice("tooltipAppearance", root, Paint, preview, true)
    P.PreviewChoice("tooltipVisibility", root, Paint, preview, true)
    preview.positionReference = stage:CreateTexture(nil, "ARTWORK")
    preview.positionReference:SetSize(24, 16)
    preview.positionReference:SetColorTexture(.31, .47, .59, 1)
    preview.positionReference:Hide()
    preview.paintChrome, preview.paintFill = SampleSpec(preview.palette), SampleSpec(preview.palette, 0)
    preview.host = P.Suite.PreviewKit.NewHost(nil, { frame = stage, paint = function() Paint(preview) end })
    Sample(preview)
    preview.layerSpecs = LAYERS
    if preview.vitals then
        preview.layerSpecs = { unpack(LAYERS) }
        for _, spec in ipairs(VITAL_LAYERS) do preview.layerSpecs[#preview.layerSpecs + 1] = spec end
    end
    preview.bar = Interaction.Bar(ui.ctx, root, ui.width - 32, nil, true)
    BuildHandles(preview)
    BuildAnchorHandle(preview)
    BuildScaleHandle(preview)
    Position.BuildDetailHandles(preview, Open)
    Position.BuildSelection(preview, Movable, ReadOffsets, WriteOffsets, BarPrefix, SizeField)
    preview.bar:Hide()
    P.TooltipPreviewTools.Build(preview)
    local function OnMedia(_, domain)
        if domain == "tooltipMedia" and root:IsVisible() then Paint(preview) end
    end
    local function Activate()
        root:RegisterEvent("PLAYER_REGEN_DISABLED")
        preview.host:Activate()
        skin.Registry.AddListener(preview, OnMedia)
        if preview.stale then
            preview.stale = nil
            Paint(preview)
        end
    end
    root:HookScript("OnShow", Activate)
    root:HookScript("OnHide", function()
        root:UnregisterEvent("PLAYER_REGEN_DISABLED")
        preview.host:Deactivate()
        skin.Registry.RemoveListener(preview)
        preview.sampleField, preview.sampleValue, preview.stale = nil, nil, true
    end)
    root:SetScript("OnEvent", function() preview.kit:Release() end)
    M.TrackRefresh(ui.ctx, function() if root:IsVisible() then Paint(preview) end end)
    ui.header:HookScript("OnSizeChanged", function(_, width)
        if preview.width == width then return end
        preview.width = width
        Layout.Place(preview)
    end)
    preview.activate = Activate
    return preview
end

-- Builds the preview into `host` (the page's view, TooltipsPreviewHooks.lua: ctx, header = the
-- column frame, width and the editor hooks Refresh, OpenHandle, AnchorEditing).
function Preview.Build(host, skin)
    local preview = Build(host, skin)
    host.tooltipPreview = preview
    if preview.root:IsVisible() then preview.activate() end
    Layout.Place(preview)
    Paint(preview)
    return preview
end

-- What the editor (TooltipsPreviewHooks.lua) asks of the preview.
Preview.SAMPLES, Preview.KIND_SAMPLES, Preview.KindOf = SAMPLES, KIND_SAMPLES, KindOf
Preview.VARIANTS, Preview.IsVariant = VARIANTS, IsVariant
Preview.SelectSample, Preview.SetScenario, Preview.RevealSample = SelectSample, SetScenario, RevealSample
Preview.Paint, Preview.Open, Preview.LAYER_SPECS, Preview.SelectTitle = Paint, Open, {}, SelectTitle
for _, list in ipairs({ LAYERS, VITAL_LAYERS }) do
    for _, spec in ipairs(list) do Preview.LAYER_SPECS[spec[1]] = spec end
end
