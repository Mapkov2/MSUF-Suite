local root = assert(arg[1], "repository root required")
local ID = "floatingCombatText"
local function Load(path, ns)
    assert(loadfile(root .. "/" .. path))("MSUF_Suite", ns)
end

local Frame = {}
Frame.__index = Frame
local function New(parent) return setmetatable({ parent = parent, shown = true }, Frame) end
function Frame:SetWidth(width) self.width = width end
function Frame:SetHeight(height) self.height = height end
function Frame:GetHeight() return self.height or 26 end
function Frame:GetStringHeight() return 16 end
function Frame:SetShown(shown) self.shown = shown end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Frame:GetParent() return self.parent end
function Frame:ClearAllPoints() end
function Frame:SetPoint(...) self.anchor = { ... } end
function Frame:HookScript(script, callback) self[script] = callback end
function Frame:SetFrameLevel(level) self.level = level end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetSize(width, height) self.width, self.height = width, height end
function Frame:SetAllPoints(region) self.all = region end
function Frame:SetJustifyH() end
function Frame:SetWordWrap() end
CreateFrame = function(_, _, parent) return New(parent) end

local SECTION_NAMES = { "floating_combat_text", "floating_combat_text_hits", "floating_combat_text_gains" }
local GAIN_KEYS = { "showXP", "showLevelUp", "showReputation", "showHonor", "showPower" }

local function Run(forever)
    local ns = { Client = { isForever = forever }, Text = function(text) return text end }
    Load("MSUF_Suite/Core/SuiteCatalog.lua", ns)
    Load("MSUF_Suite/Core/Catalog/QualityOfLifeCombatText.lua", ns)
    local spec = ns.SuiteCatalog[ID]
    local sections, values = {}, {}
    for _, section in ipairs(SECTION_NAMES) do
        local rules = {}
        for _, rule in pairs(spec.rules) do
            if rule.section == section then
                rules[#rules + 1] = rule
                values[rule.key] = rule.default
            end
        end
        sections[#sections + 1] = { key = section, rules = rules }
    end

    local actions, batches, controls, sizes, sampleTabs, sets = {}, {}, {}, {}, {}, {}
    local combat, choose, picker, tabs = false
    local P = { catalog = ns.SuiteCatalog, Tr = ns.Text, M = {}, T = { colors = { text = { 1, 1, 1 } }, Font = function(p) return New(p) end } }
    P.Combat = function() return combat end
    P.Get = function(_, key) return values[key] end
    P.RuleEnabled = function(_, _, _, _, editWhileOff) return not combat and editWhileOff end
    P.SetMany = function(id, batch)
        assert(id == ID and not combat)
        batches[#batches + 1] = batch
        for key, value in pairs(batch) do values[key] = value end
        return true
    end
    P.Button = function(_, panel, label, _, _, _, onClick, enabled)
        local button = New(panel)
        button.click, button.enabled = onClick, enabled
        actions[label] = button
        return button
    end
    P.M.AddTooltip = function(button, _, _, opts) button.tooltip = opts.enabled end
    P.Text = function() return New() end
    P.RuleGrid = function(_, panel, page, id, rules, y, _, _, section)
        assert(page == "gameplay" and id == ID and section == "fct")
        local entries = {}
        for _, rule in ipairs(rules) do entries[#entries + 1] = { widget = New(panel), rule = rule } end
        return y - #rules * 34, entries
    end
    Load("MSUF_Suite_Options/Menu/Workspace.lua", P)
    P.MenuWorkspace.WrappingTabs = function(state, items, select)
        picker, tabs, choose = state, items, select
        return New(state.header), select
    end
    -- UX11: the preview's drags and fields (QoLPreviewFields.lua, real) edit the lanes and the enemy hits' offset.
    local handles, built, moved = {}, nil, nil
    P.Set = function(id, key, value)
        assert(id == ID and not combat)
        sets[#sets + 1] = key
        values[key] = value
        return true
    end
    P.HM = { SkipHistoryCheckpoint = function() end }
    P.M.TrackRefresh = function(_, refresh) P.refresh = refresh end
    P.QoLView = { FindFeature = function(id) return { id = id, reveal = function() return true end } end,
        GetFeaturePage = function() return "gameplay" end, FeatureSectionId = function() return "fct" end }
    P.PreviewInteraction = { Outline = function() end, Handles = function(_, opts)
        local controller = { opts = opts, entries = {} }
        function controller:Add(key, region, read, write, info)
            self.entries[key] = { region = region, read = read, write = write, info = info }
        end
        function controller:Select(region)
            self.selected = region
            opts.select(region)
        end
        handles[#handles + 1] = controller
        return controller
    end }
    Load("MSUF_Suite_Options/Menu/PreviewGroup.lua", P)
    Load("MSUF_Suite_Options/Pages/QualityOfLife/QoLPreviewFields.lua", P)
    P.QoLPreviewFields.Build = function(owner, spec)
        built, owner.sizeViews = { owner = owner, spec = spec }, {}
        for _, set in ipairs(spec.sets) do owner.sizeViews[set.key] = New() end
        return spec.y - 30
    end
    Load("MSUF_Suite_Options/Pages/FloatingCombatTextSettings.lua", P)
    local content = New()
    local preview = { stage = New(), content = content, plate = New(content), laneWidth = 60, laneHeight = 120,
        display = { sides = { [2] = New(content), [3] = New(content) } },
        Move = function(...) moved = { ... } end,
        BuildSamples = function(_, tab, y)
            sampleTabs[tab] = true
            return tab == "appearance" and y or y - 29
        end }
    local bottom = P.BuildFloatingCombatTextSettings({}, New(), -330, 540, "gameplay", "fct", sections, preview,
        function(entries, prepare)
            for _, entry in ipairs(entries) do
                local key = entry.rule.key
                assert(not controls[key], "duplicated " .. key)
                controls[key] = { widget = entry.widget, prepare = prepare }
            end
        end, function(height) sizes[#sizes + 1] = height end)
    local inPreview = { sideOffset = "lanes", screenY = "lanes", offset = "plate" }
    for key in pairs(values) do
        local set = inPreview[key]
        assert(set and not controls[key] or controls[key], "lost setting " .. key)
    end
    assert(built and built.spec.id == ID and built.spec.sets[1].key == "lanes" and built.spec.sets[1].keys[1] == "sideOffset"
        and built.spec.sets[1].keys[2] == "screenY" and built.spec.sets[2].keys[1] == "offset" and built.owner.sizeShown == "lanes",
        "the lanes and the enemy hits' offset need their fields under the preview in place of their rows")
    assert(#tabs == 4 and picker.selected == "appearance" and bottom < -330)
    assert(sampleTabs.appearance and sampleTabs.hits and sampleTabs.gains and sampleTabs.combat)
    assert(controls.font.widget:IsVisible() and not controls.showHits.widget:IsVisible())

    local enable, disable = actions["Enable all"], actions["Disable all"]
    assert(not enable:IsVisible() and not disable:IsVisible())
    controls.xpSide.prepare()
    assert(picker.selected == "gains" and enable:IsVisible() and disable:IsVisible())
    local damage = controls.hideBlizzard.widget
    local worldText = controls.hideBlizzardWorldText and controls.hideBlizzardWorldText.widget
    assert(damage:IsVisible() and (not worldText or worldText:IsVisible()), "Gains must show the Blizzard controls")
    assert((worldText ~= nil) == forever, "World text availability follows the client")
    local blizzard = damage:GetParent()
    local gains = controls.xpSide.widget:GetParent()
    assert(blizzard.anchor[2] == gains and -blizzard.anchor[5] + blizzard:GetHeight() <= gains:GetHeight(),
        "Gains must reserve room for the Blizzard controls")
    controls.hideBlizzard.prepare()
    assert(picker.selected == "hits" and damage:IsVisible() and (not worldText or worldText:IsVisible()),
        "Exact search must show the same Blizzard controls in Enemy hits")
    local hits = controls.showHits.widget:GetParent()
    assert(blizzard.anchor[2] == hits and -blizzard.anchor[5] + blizzard:GetHeight() <= hits:GetHeight(),
        "Enemy hits must reserve room for the Blizzard controls")
    choose("gains")
    assert(damage:IsVisible() and blizzard.anchor[2] == gains and (not worldText or worldText:IsVisible()))
    assert(enable.enabled() and disable.enabled())
    enable.click()
    assert(#batches == 1 and not enable.enabled() and disable.enabled())
    for _, key in ipairs(GAIN_KEYS) do assert(values[key] == true, key) end
    enable.click()
    assert(#batches == 1, "unchanged gains must not write")
    if forever then values.hideBlizzardWorldText = true end
    disable.click()
    assert(#batches == 2 and not disable.enabled())
    for _, key in ipairs(GAIN_KEYS) do assert(values[key] == false, key) end
    assert(values.showHits == true and values.showCombatState == false and values.hideBlizzard == forever)
    if forever then
        assert(values.hideBlizzardWorldText == true and disable.tooltip() == true,
            "bulk disable must preserve and explain the force-XP exception")
        controls.hideBlizzardWorldText.prepare()
        assert(picker.selected == "hits" and controls.hideBlizzardWorldText.widget:IsVisible())
    else
        assert(values.hideBlizzardWorldText == nil)
    end
    controls.combatSide.prepare()
    assert(picker.selected == "combat" and controls.showCombatState.widget:IsVisible() and not enable:IsVisible())
    assert(not damage:IsVisible() and (not worldText or not worldText:IsVisible()))
    assert(#sizes > 0 and sizes[#sizes] > bottom, "the shorter Combat tab should shrink its section")
    choose("gains")
    combat = true
    enable.click()
    assert(#batches == 2 and not enable.enabled(), "combat must block profile writes")
    combat = false
    local moves = handles[#handles].entries
    local left, right, plate = moves.left, moves.right, moves.plate
    assert(left.region.anchor[1] == "RIGHT" and left.region.anchor[2] == preview.display.sides[2]
        and right.region.anchor[2] == preview.display.sides[3] and right.region.width == 60 and left.region.height == 120
        and plate.region.all == preview.plate, "the drag handles do not cover the lanes and the nameplate")
    local x, y = left.read()
    assert(x == -124 and y == 0)
    left.info.follow(left.region, -10, 6)
    assert(moved[1] == 134 and moved[2] == 6 and moved[3] == 5, "a lane drag must draw both lanes live")
    assert(left.write(-201, 31) and values.sideOffset == 202 and values.screenY == 32,
        "a lane drag must write both values on the rule's step")
    assert(right.write(500, -500) and values.sideOffset == 360 and values.screenY == -220,
        "a lane drag must stay within the rules' ranges")
    x, y = plate.read()
    assert(x == 0 and y == -5)
    plate.info.follow(plate.region, 3, -4)
    assert(moved[1] == 360 and moved[3] == 9, "a nameplate drag must draw the enemy hits' offset live, vertically only")
    assert(plate.write(9, -20) and values.offset == 20 and sets[#sets] == "offset", "a nameplate drag must write the offset")
    assert(plate.write(0, 40) and values.offset == 0 and not plate.write(0, 0),
        "the offset must stay within its range, and an unchanged drag must not write")
    assert(built.spec.prepare("plate")() and handles[#handles].selected == plate.region and built.owner.sizeShown == "plate",
        "a search hit on the offset field must select the nameplate and show its field")
    combat = true
    assert(not left.write(0, 0) and values.sideOffset == 360, "combat must block preview drags")
end

Run(false)
Run(true)
-- Without the QoL runtime there is no preview: the rows stay the editor of these settings.
do
    local ns = { Client = { isForever = false }, Text = function(text) return text end }
    Load("MSUF_Suite/Core/SuiteCatalog.lua", ns)
    Load("MSUF_Suite/Core/Catalog/QualityOfLifeCombatText.lua", ns)
    local rules, rows = {}, {}
    for _, rule in pairs(ns.SuiteCatalog[ID].rules) do
        if rule.section == SECTION_NAMES[1] or rule.section == SECTION_NAMES[2] then rules[#rules + 1] = rule end
    end
    local P = { catalog = ns.SuiteCatalog, Tr = ns.Text, M = {}, Text = function() return New() end,
        Button = function() return New() end }
    P.RuleGrid = function(_, _, _, _, list, y)
        for _, rule in ipairs(list) do rows[rule.key] = true end
        return y - #list * 34, {}
    end
    Load("MSUF_Suite_Options/Menu/Workspace.lua", P)
    P.MenuWorkspace.WrappingTabs = function(state, _, select) return New(state.header), select end
    Load("MSUF_Suite_Options/Menu/PreviewGroup.lua", P)
    Load("MSUF_Suite_Options/Pages/QualityOfLife/QoLPreviewFields.lua", P)
    Load("MSUF_Suite_Options/Pages/FloatingCombatTextSettings.lua", P)
    P.BuildFloatingCombatTextSettings({}, New(), -330, 540, "gameplay", "fct",
        { { key = SECTION_NAMES[1], rules = rules } }, nil, function() end, function() end)
    assert(rows.sideOffset and rows.screenY and rows.offset, "without a preview the positions lost their rows")
end
print("Floating combat text tabs, exact routes, preserved controls, and bulk gains passed on both clients")
