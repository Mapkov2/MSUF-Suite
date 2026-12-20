local _, P = ...
-- The waypoint preview of the Navigation accordion with the current preview
-- UX (owner 2026-12-01): a true preview of the marker for the sample chosen
-- in the toolbar above it (far, near, off-screen), no captions. A click
-- selects an element (outline; the Appearance tab follows), the off-screen
-- direction display moves by drag or arrow keys, the grips size the symbol,
-- beam, card and text, and the fields under the preview hold the exact values
-- (QualityOfLife/QoLPreviewFields.lua). The game's motion plays through one
-- throttled driver (Menu/PreviewMotion.lua) while the preview shows and out of
-- combat: the beam pulse and, off-screen, the arrow turning with the camera.
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Suite, Tr, Fields = P.S, P.Tr, P.QoLPreviewFields
local ID = "navigation"
local searchPreview
local SCENES = { { "Far destination", 450 }, { "Near destination", 25 }, { "Off-screen destination", 450 } }
local DIRECTION = 3
local STAGE_HEIGHT = 230
-- A stage narrower than this lists the sample buttons one per row.
-- Preview elements: { key, view region, fields set / setting, frame level }
local TARGETS = {
    { "beam", "beam", "beamHeight", 21 }, { "card", "card", "cardWidth", 22 },
    { "text", "distance", "fontSize", 23 }, { "name", "name", "fontSize", 23 }, { "symbol", "waypoint", "markerSize", 24 },
}
local SETS = { beam = "beamHeight", card = "cardWidth", text = "fontSize", name = "fontSize", symbol = "markerSize" }
local TURN, SWING = .45, .9

local function Rule(key) return P.catalog[ID].rules[key] end

-- An element is a target only while the painter shows it in this sample.
local function TargetShown(ui, item, region)
    if not (region and region.IsShown and region:IsShown() and ui.view.root:IsShown()) then return false end
    if item[1] == "symbol" then return ui.drawnScene ~= DIRECTION end
    if item[1] == "text" or item[1] == "name" then return (region:GetText() or "") ~= "" end
    return true
end

local function Animate(ui, config)
    local view = ui.view
    if not ui.motion then ui.motion = P.PreviewMotion.New(ui.stage, { fps = 15 }) end
    local pulse = config.beam == true and config.beamPulse == true and view.pulseGroup or nil
    ui.motion:Group("beam", pulse)
    if ui.drawnScene == DIRECTION and view.root:IsShown() and Suite.Navigation.Turn then
        ui.motion:Track("turn", function()
            local t = (GetTime() or 0) - ui.motionStart
            Suite.Navigation.Turn(ui.view, -.65 + math.sin(t * TURN) * SWING)
            return ui.drawnScene == DIRECTION
        end)
    else
        ui.motion:Untrack("turn")
    end
    ui.motion:Refresh()
end

local function Paint(ui)
    if not ui.stage:IsVisible() or ui.resizing or P.Combat() then return end
    if not P.PreviewCanvas.Runtime("MSUF_Suite_QualityOfLife", "DrawNavigationPreview") then return end
    local draft = P.PreviewChoice(ID, ui.stage, Paint, ui)
    local config, scene = draft and draft.config or Suite.Config(ID), ui.scene
    -- Direction controls have no visible effect on a destination inside the screen.
    if draft and draft.key == "navigatorStyle" then scene = DIRECTION end
    ui.drawnScene = scene
    Suite.Navigation.Sample(ui.sample, config, scene, SCENES[scene][2])
    ui.view = Suite.DrawNavigationPreview(ui.stage, config, ui.sample)
    local ratio = math.min(1, ui.width / 800)
    local x = scene == DIRECTION and (110 + config.navigatorX * ratio) or 0
    local y = scene == DIRECTION and (config.navigatorY * ratio) or -28
    ui.anchor:ClearAllPoints()
    ui.anchor:SetPoint("CENTER", ui.stage, "CENTER", x, y)
    ui.view.root:ClearAllPoints()
    ui.view.root:SetPoint("CENTER", ui.anchor, "CENTER")
    ui.view.root:SetScale((ui.view.scale or 1) * math.min(.85, ratio * 1.25))
    ui.direction:ClearAllPoints()
    ui.direction:SetAllPoints(ui.view.root)
    ui.direction:SetShown(ui.view.root:IsShown() and scene == DIRECTION)
    for index, item in ipairs(TARGETS) do
        local region, button = ui.view[item[2]], ui.targets[index]
        button:SetShown(TargetShown(ui, item, region))
        if region and button.region ~= region then
            button:ClearAllPoints()
            button:SetAllPoints(region)
            button.region = region
        end
    end
    ui.toolbar:Refresh()
    local selected = ui.handles:Selected()
    if selected and not draft and not selected:IsShown() then ui.handles:Select(nil) end

    if ui.grips and not ui.grips.active then ui.grips:Attach(ui.handles:Selected()) end
    Animate(ui, config)
end

------------------------------------------------------------------ grips
local function AxisSpec(key, axis)
    local rule = Rule(key)
    local spec = { mode = "wh", axes = axis }
    function spec.read()
        if axis == "x" then return P.Get(ID, key), nil end
        return nil, P.Get(ID, key)
    end
    function spec.clamp(a, b)
        local value, limit = Fields.Clamp(axis == "x" and a or b, rule)
        if axis == "x" then return value, b, limit, false end
        return a, value, limit, false
    end
    function spec.text(a, b) return ("%s %d"):format(Tr(rule.label), (axis == "x" and a or b) or 0) end
    function spec.write(a, b) return P.Set(ID, key, axis == "x" and a or b) end
    return spec
end

local function GripSpecs()
    return { beamHeight = AxisSpec("beamHeight", "y"), cardWidth = AxisSpec("cardWidth", "x"),
        fontSize = Fields.Uniform(ID, "fontSize", Rule("fontSize").label),
        markerSize = Fields.Uniform(ID, "markerSize", Rule("markerSize").label) }
end

local function Selected(ui, handle)
    local key = handle and handle.previewKey
    if key then
        Fields.Show(ui, key == "name" and "text" or key)
        if ui.select then ui.select(key == "direction" and "navigatorX" or SETS[key]) end
    end
    if ui.grips and not ui.grips.active then ui.grips:Attach(handle) end
end

local function Target(ui, key, level)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, ui.stage))
    button.previewKey = key
    button:SetFrameLevel(ui.stage:GetFrameLevel() + level)
    button:Hide()
    P.HM.SkipHistoryCheckpoint(button)
    return button
end

local function Handles(ui)
    ui.host = P.Suite.PreviewKit.NewHost(nil, { frame = ui.stage, paint = function() Paint(ui) end })
    ui.handles = P.PreviewInteraction.Handles(ui.host, {
        owner = ui.stage,
        overlap = {
            label = function(handle) return Rule(SETS[handle.previewKey] or "navigatorX").label end,
            groupKey = function(handle) return SETS[handle.previewKey] or handle.previewKey end,
        },
        select = function(handle) Selected(ui, handle) end,
        mark = function(handle, selected) P.PreviewInteraction.Outline(handle, selected) end,
        tip = function(handle, entering)
            if handle ~= ui.handles:Selected() then P.PreviewInteraction.Outline(handle, entering) end
        end,
    })
    ui.direction = Target(ui, "direction", 20)
    ui.handles:Add("direction", ui.direction,
        function() local config = Suite.Config(ID) return config.navigatorX, config.navigatorY end,
        function(x, y)
            if ui.scene ~= DIRECTION then return false end
            local rx, ry = Rule("navigatorX"), Rule("navigatorY")
            return P.SetMany(ID, { navigatorX = math.max(rx.min, math.min(rx.max, math.floor(x + .5))),
                navigatorY = math.max(ry.min, math.min(ry.max, math.floor(y + .5))) })
        end, {
            can = function() return ui.scene == DIRECTION end,
            scale = function() return ui.stage:GetEffectiveScale() * math.min(1, ui.width / 800) end,
            follow = function(_, dx, dy)
                local config, ratio = Suite.Config(ID), math.min(1, ui.width / 800)
                ui.anchor:ClearAllPoints()
                ui.anchor:SetPoint("CENTER", ui.stage, "CENTER", 110 + (config.navigatorX + dx) * ratio,
                    (config.navigatorY + dy) * ratio)
            end,
        })
    ui.targets = {}
    for index, item in ipairs(TARGETS) do
        ui.targets[index] = Target(ui, item[1], item[4])
        ui.handles:Add(item[1], ui.targets[index], function() return nil end, nil, {})
    end
    local specs = GripSpecs()
    ui.grips = P.PreviewResize.New({ layer = ui.stage,
        spec = function(handle)
            local set = handle and SETS[handle.previewKey]
            return set and not P.Combat() and specs[set] or nil
        end,
        begin = function() ui.resizing = true end,
        finish = function()
            ui.resizing = nil
            Paint(ui)
        end })
end

-- The view switch labels all three destination states and uses the shared menu on a narrow preview.
local function Toolbar(ui, parent, y)
    local views = {}
    for index, scene in ipairs(SCENES) do views[index] = { id = index, label = scene[1] } end
    local bar = P.PreviewToolbar.New(parent, { views = views, view = function() return ui.scene end,
        setView = function(index)
            if ui.scene == index then return end
            ui.scene = index
            ui.handles:Select(nil)
            Paint(ui)
        end })
    ui.toolbar = bar
    bar:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    if P.M.RegisterControlMetadata then
        for index, scene in ipairs(SCENES) do
            P.M.RegisterControlMetadata(bar.views[index], P.Meta("suite_qualityOfLife", ID, "preview." .. index, "action"),
                scene[1], "button")
        end
        P.M.RegisterControlMetadata(bar.viewMenu, P.Meta("suite_qualityOfLife", ID, "preview.views", "ephemeral"), "Preview", "button")
    end
    return y - bar:Layout(ui.width) - P.PreviewToolbar.BELOW
end

local function SearchPrepare(ui, set)
    return function()
        local group = P.QoLView.FindFeature(ID)
        if P.Combat() or (group and group.reveal and group.reveal(true) == nil) then return false end
        if set == "direction" and ui.scene ~= DIRECTION then
            ui.scene = DIRECTION
            Paint(ui)
        end
        for index, item in ipairs(TARGETS) do
            local button = ui.targets[index]
            if SETS[item[1]] == SETS[set] and button:IsShown() then ui.handles:Select(button) break end
        end
        if set == "direction" and ui.direction:IsShown() then ui.handles:Select(ui.direction) end
        Fields.Show(ui, set)
        return true
    end
end

-- y: the top of the preview in parent; height: the stage's height (a taller one while the preview has a column
-- of its own, QualityOfLife/QoLPreviewColumns.lua).
function P.BuildNavigationPreview(ctx, parent, width, select, y, height)
    local ui = { ctx = ctx, width = width - 32, height = height or STAGE_HEIGHT, scene = 1, sample = {}, select = select,
        motionStart = GetTime() or 0 }
    local top = y or -16
    y = Toolbar(ui, parent, top)
    ui.stage = CreateFrame("Frame", nil, parent)
    ui.stage:SetPoint("TOPLEFT", 16, y)
    ui.stage:SetSize(ui.width, ui.height)
    ui.stage:SetClipsChildren(true)
    ui.anchor = CreateFrame("Frame", nil, ui.stage)
    ui.anchor:SetSize(1, 1)
    local background = ui.stage:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.035, .055, .08, .8)
    Handles(ui)
    local group = P.QoLView.FindFeature(ID)
    y = Fields.Build(ui, { ctx = ctx, id = ID, page = "suite_qualityOfLife", section = group and P.QoLView.FeatureSectionId(group),
        parent = parent, y = y - ui.height - 8, width = ui.width, prepare = function(set) return SearchPrepare(ui, set) end,
        sets = { { key = "symbol", keys = { "markerSize" } }, { key = "beam", keys = { "beamHeight" } },
            { key = "card", keys = { "cardWidth" } }, { key = "text", keys = { "fontSize" } },
            { key = "direction", keys = { "navigatorX", "navigatorY" } } } })
    ui.ReflowPreview = function(columnWidth, stageHeight)
        ui.width, ui.height = columnWidth - 32, stageHeight or STAGE_HEIGHT
        local stageY = top - ui.toolbar:Layout(ui.width) - P.PreviewToolbar.BELOW
        ui.stage:ClearAllPoints()
        ui.stage:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, stageY)
        ui.stage:SetSize(ui.width, ui.height)
        local bottom = Fields.Layout(ui, stageY - ui.height - 8, ui.width)
        Paint(ui)
        return bottom - 8
    end
    ui.stage:SetScript("OnShow", function() ui.host:Activate() Paint(ui) end)
    ui.stage:SetScript("OnHide", function()
        ui.host:Deactivate()
        if ui.grips then ui.grips:Hide() end
    end)
    P.M.TrackRefresh(ctx, function() Paint(ui) end)
    ctx.navigationPreview, searchPreview = ui, ui
    if ui.stage:IsVisible() then ui.host:Activate() Paint(ui) end
    return y - 8, ui
end

-- Old view-button bookmarks open the same view control when the toolbar is folded into its narrow menu.
local function ResolveView(page, target)
    if page ~= "suite_qualityOfLife" or type(target) ~= "table" or target.settingKey or not target.controlId then return end
    for index = 1, #SCENES do
        if target.controlId == P.Meta(page, ID, "preview." .. index, "action").controlId then
            local group = P.QoLView.FindFeature(ID)
            local section = P.QoLView.FeatureSectionId(group)
            local ui = group and group.reveal and group.reveal(true) and searchPreview
            if ui and ui.toolbar.viewMenu:IsShown() then
                return page, P.Meta(page, ID, "preview.views", "ephemeral", section), {}
            end
            if target.sectionId ~= section then return page, P.Meta(page, ID, "preview." .. index, "action", section), {} end
            return
        end
    end
end
P.EditorTargets.NavigationPreviewViews = ResolveView
