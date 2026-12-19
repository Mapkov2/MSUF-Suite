local _, P = ...
local ID = "floatingCombatText"
local TABS = {
    { "appearance", "Appearance" },
    { "hits", "Enemy hits" },
    { "gains", "Gains and notifications" },
    { "combat", "Combat" },
}
local SECTION_TAB = {
    floating_combat_text = "appearance",
    floating_combat_text_hits = "hits",
    floating_combat_text_gains = "gains",
}
local BLIZZARD = { hideBlizzard = true, hideBlizzardWorldText = true }
local COMBAT = { showCombatState = true, combatSide = true, combatColor = true }
local GAINS = { "showXP", "showLevelUp", "showReputation", "showHonor", "showPower" }
local Fields = P.QoLPreviewFields
-- The preview's lanes and nameplate: drags and the fields under it edit these, not rows (UX11). The lane
-- anchors are FloatingTextDisplay's sides 2 (left) and 3 (right).
local IN_PREVIEW = { sideOffset = true, screenY = true, offset = true }
local PLATE, LANE_SIDES = "plate", { [-1] = 2, [1] = 3 }
local SETS = { { key = "lanes", keys = { "sideOffset", "screenY" } }, { key = PLATE, keys = { "offset" } } }

local function GroupRules(sections, inPreview)
    local groups = { appearance = {}, hits = {}, gains = {}, combat = {}, blizzard = {} }
    for _, section in ipairs(sections) do
        for _, rule in ipairs(Fields.Without(section.rules, inPreview)) do
            local tab = BLIZZARD[rule.key] and "blizzard" or COMBAT[rule.key] and "combat"
                or SECTION_TAB[section.key] or "appearance"
            local rules = groups[tab]
            rules[#rules + 1] = rule
        end
    end
    return groups
end

local function CanSetGain(key, enabled)
    return P.Get(ID, key) ~= enabled and P.RuleEnabled(ID, P.catalog[ID].rules[key], nil, false, true)
end

local function AddGainActions(view, panel, y)
    local width = (view.width - 8) / 2
    for index, label in ipairs({ "Enable all", "Disable all" }) do
        local enabled = index == 1
        local function CanSet()
            for _, key in ipairs(GAINS) do
                if CanSetGain(key, enabled) then return true end
            end
            return false
        end
        local function Set()
            if P.Combat() then return end
            local values = {}
            for _, key in ipairs(GAINS) do
                if CanSetGain(key, enabled) then values[key] = enabled end
            end
            if next(values) then P.SetMany(ID, values) end
        end
        local button = P.Button(view.ctx, panel, label, 16 + (index - 1) * (width + 8), y, width, Set, CanSet)
        local worldText = P.catalog[ID].rules.hideBlizzardWorldText
        if not enabled and worldText then
            P.M.AddTooltip(button, P.Tr(worldText.label), P.Tr(worldText.tooltip), {
                hook = true, enabled = function() return P.Get(ID, worldText.key) end,
            })
        end
    end
    return y - 36
end

local function Grid(view, panel, rules, y, prepare)
    local bottom, entries = P.RuleGrid(view.ctx, panel, view.page, ID, rules, y,
        view.width, nil, view.section, nil, nil, true)
    view.register(entries, prepare)
    return bottom
end

local function BuildPanel(view, panel, key, groups, preview, prepare)
    local y = 0
    if preview and preview.BuildSamples then y = preview.BuildSamples(panel, key, y) end
    if key == "gains" then y = AddGainActions(view, panel, y) end
    y = Grid(view, panel, groups[key], y, prepare)
    panel:SetHeight(math.max(1, -y))
end

local function BuildBlizzardSettings(view, body, panels, rules, prepare)
    if #rules == 0 then return end
    -- Both tabs display the same bound widgets. Exact search still opens Enemy hits.
    local blizzard = CreateFrame("Frame", nil, body)
    blizzard:SetWidth(view.width + 32)
    local title = P.Text(blizzard, "Blizzard", 16, -8, view.width, nil, "editorSection")
    local y = -math.max(16, math.ceil(title:GetStringHeight() or 16)) - 16
    local height = -Grid(view, blizzard, rules, y, prepare)
    blizzard:SetHeight(height)

    local offsets = { hits = -panels.hits:GetHeight(), gains = -panels.gains:GetHeight() }
    for key, top in pairs(offsets) do panels[key]:SetHeight(height - top) end
    return function(key)
        local top = offsets[key]
        if top then
            blizzard:ClearAllPoints()
            blizzard:SetPoint("TOPLEFT", panels[key], "TOPLEFT", 0, top)
        end
        blizzard:SetShown(top ~= nil)
    end
end

-- A drag handle over the preview. read() -> its x, y; values(x, y) -> the settings that position means.
local function AddHandle(editor, key, parent, level, read, values)
    local preview, rules = editor.preview, P.catalog[ID].rules
    local handle = CreateFrame("Button", nil, parent)
    handle:SetFrameLevel(preview.content:GetFrameLevel() + level)
    handle.set = key == PLATE and PLATE or "lanes"
    handle._label = rules[key == PLATE and "offset" or "sideOffset"].label
    P.HM.SkipHistoryCheckpoint(handle)
    local function At(drawn, name) return (Fields.Clamp(drawn[name] or P.Get(ID, name), rules[name])) end
    editor.moves:Add(key, handle, read, function(x, y) return Fields.Write(ID, values(x, y)) end, {
        follow = function(_, dx, dy)
            local x, y = read()
            local drawn = values(x + dx, y + dy)
            preview.Move(At(drawn, "sideOffset"), At(drawn, "screenY"), At(drawn, "offset"))
        end })
    return handle
end

local function PlaceLanes(editor)
    local preview = editor.preview
    local placed = preview.laneHeight ~= nil and preview.display ~= nil
    for side, handle in pairs(editor.lanes) do
        if placed then
            handle:ClearAllPoints()
            handle:SetPoint(side < 0 and "RIGHT" or "LEFT", preview.display.sides[LANE_SIDES[side]], "CENTER")
            handle:SetSize(preview.laneWidth, preview.laneHeight)
        end
        handle:SetShown(placed)
    end
end

local function GroupSpec(editor)
    local rules = P.catalog[ID].rules
    local leftRule = { min = -rules.sideOffset.max, max = -rules.sideOffset.min }
    local rightRule = { min = rules.sideOffset.min, max = rules.sideOffset.max }
    local plateRule = { min = -rules.offset.max, max = -rules.offset.min }
    local function At(value, name) return (Fields.Clamp(value, rules[name])) end
    return P.PreviewGroup.Options(ID, {
        member = function(handle)
            if handle == editor.plate then return handle end
            local group = editor.moves and editor.moves.group
            if group then
                if group[editor.lanes[-1]] then return editor.lanes[-1] end
                if group[editor.lanes[1]] then return editor.lanes[1] end
            end
            return handle
        end,
        limits = function(handle)
            if handle == editor.plate then return false, plateRule end
            return handle == editor.lanes[1] and rightRule or leftRule, rules.screenY
        end,
        place = function(move, dx, dy)
            local sideOffset, screenY, offset = P.Get(ID, "sideOffset"), P.Get(ID, "screenY"), P.Get(ID, "offset")
            for _, item in ipairs(move) do
                if item.region == editor.plate then
                    offset = At(-(item.y + dy * item.my), "offset")
                else
                    local side = item.region == editor.lanes[1] and 1 or -1
                    sideOffset = At(side * (item.x + dx * item.mx), "sideOffset")
                    screenY = At(item.y + dy * item.my, "screenY")
                end
            end
            editor.preview.Move(sideOffset, screenY, offset)
        end,
    })
end

-- A drag on a lane moves both (they mirror); a drag on the nameplate sets the enemy hits' offset.
local function BuildPreviewEditor(view, body, y, preview)
    local editor = { preview = preview, lanes = {} }
    editor.groupHint = P.PreviewGroup.Hint(preview.stage)
    editor.moves = Fields.Drag(preview.stage, function() end, {
        group = GroupSpec(editor),
        select = function(handle) Fields.Show(editor, handle and handle.set or "lanes") end,
    })
    for side in pairs(LANE_SIDES) do
        editor.lanes[side] = AddHandle(editor, side < 0 and "left" or "right", preview.content, 20,
            function() return side * P.Get(ID, "sideOffset"), P.Get(ID, "screenY") end,
            function(x, laneY) return { sideOffset = side * x, screenY = laneY } end)
    end
    editor.plate = AddHandle(editor, PLATE, preview.plate, 21, function() return 0, -P.Get(ID, "offset") end,
        function(_, plateY) return { offset = -plateY } end)
    editor.plate:SetAllPoints(preview.plate)
    y = Fields.ForFeature(editor, view.ctx, ID, body, y, view.width, SETS, function(set)
        local handle = set == PLATE and editor.plate or editor.lanes[-1]
        editor.moves:Select(handle:IsVisible() and handle or nil)
        Fields.Show(editor, set)
    end)
    Fields.Show(editor, "lanes")
    -- The preview paints on show and on every refresh before these run (its scripts and refresher come first).
    preview.stage:HookScript("OnShow", function() PlaceLanes(editor) end)
    P.M.TrackRefresh(view.ctx, function() PlaceLanes(editor) end)
    PlaceLanes(editor)
    return y - 8
end

function P.BuildFloatingCombatTextSettings(ctx, body, y, width, page, section, sections, preview, register, resize)
    local view = { ctx = ctx, width = width, page = page, section = section, register = register }
    if preview then y = BuildPreviewEditor(view, body, y, preview) end
    local groups = GroupRules(sections, preview and IN_PREVIEW)
    local values, panels = P.MenuWorkspace.FeatureTabPanels(body, width, TABS)
    local choose
    for _, tab in ipairs(TABS) do
        local key, panel = tab[1], panels[tab[1]]
        BuildPanel(view, panel, key, groups, preview, function() choose(key) end)
    end
    local selectBlizzard = BuildBlizzardSettings(view, body, panels, groups.blizzard, function() choose("hits") end)

    local bottom
    bottom, choose = P.MenuWorkspace.FeatureTabs(ctx, body, page, ID, width, y, values, panels, resize, selectBlizzard)
    return bottom
end
