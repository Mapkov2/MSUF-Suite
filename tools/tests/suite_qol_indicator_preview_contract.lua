local root = assert(arg[1])
local function Widget(parent)
    local w = { parent = parent, shown = true, scale = 1, scripts = {}, events = {} }
    function w:SetPoint(...) self.point = { ... } end
    function w:SetAllPoints(region) self.allPoints = region end
    function w:GetFrameLevel() return self.level or (self.parent and self.parent:GetFrameLevel() + 1 or 0) end
    function w:SetFrameLevel(level) self.level = level end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:SetOrientation() end
    function w:EnableMouse() end
    function w:SetMinMaxValues() end
    function w:SetValueStep() end
    function w:SetObeyStepOnDrag() end
    function w:SetThumbTexture() self.thumb = Widget(self) end
    function w:GetThumbTexture() return self.thumb end
    function w:CreateTexture() return Widget(self) end
    function w:SetColorTexture() end
    function w:SetJustifyH() end
    function w:SetText(text) self.text = text end
    function w:SetValue(number)
        self.value = number
        if self.scripts.OnValueChanged then self.scripts.OnValueChanged(self, number) end
    end
    function w:SetWidth(width) self.width = width end
    function w:SetHeight(height) self.height = height end
    function w:GetStringHeight() return self.width < 300 and 42 or 28 end
    function w:SetScale(scale) self.scale = scale end
    function w:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function w:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function w:IsShown() return self.shown end
    function w:SetShown(value) self.shown = value == true end
    function w:SetScript(key, callback) self.scripts[key] = callback end
    function w:RegisterEvent(event) self.events[event] = true end
    function w:UnregisterAllEvents() self.events = {} end
    function w:SetClipsChildren(value) self.clips = value end
    function w:ClearAllPoints() end
    function w:Show() self.shown = true end
    return w
end
UIParent = Widget()
UIParent.scale = .8
CreateFrame = function(_, _, parent) return Widget(parent) end
local configs = { lootRolls = { enabled = false, width = 380, height = 182, scale = 150 },
    xpBar = { enabled = false, width = 800, height = 40, scale = 200 },
    skyriding = { enabled = false, width = 600, height = 300, scale = 200 },
    actionTracker = { enabled = false, width = 360, height = 120, scale = 200 },
    battleRes = { enabled = false, width = 120, height = 48, scale = 200 },
    enemyCastStack = { enabled = false, width = 320, height = 180, scale = 200 },
    glimmer = { enabled = false, width = 160, height = 120, offsetY = -20 },
    lootWindow = { enabled = false, width = 240, height = 140, scale = 200 } }
local combat, loads, draws, skips, glimmerHides = true, 0, 0, 0, 0
local available = true
local S = { Config = function(id) return configs[id] end }
local P = { S = S, PreviewConfig = S.Config, Suite = { Client = { isForever = false }, GlossMaterial = { Available = function() return available end } },
    Gates = {}, T = { colors = { accent = { 1, 1, 1 }, border = { .1, .1, .1 } },
        Button = function(parent)
            local button = Widget(parent)
            function button:SetEnabled(value) self.enabled = value end
            function button:GetHeight() return 26 end
            return button
        end },
    SetButtonText = function(button, text) button.text = text end,
    Combat = function() return combat end, Tr = function(text) return text end,
    Text = function(parent, text, x, y, width)
        local label = Widget(parent)
        label.text, label.width = text, width
        return label
    end,
    SetTranslatedText = function(label, text) label.text = text end,
    HM = { SkipHistoryCheckpoint = function() skips = skips + 1 end },
    M = { AddTooltip = function() end,
        TrackRefresh = function(ctx, callback) ctx.refresh[#ctx.refresh + 1] = callback end }, W = {} }
P.catalog = {}
for id, key in pairs({ lootRolls = "width", xpBar = "displayStyle", skyriding = "width", actionTracker = "rowHeight",
    battleRes = "scale", enemyCastStack = "rowHeight", glimmer = "size", lootWindow = "width" }) do
    P.catalog[id] = { rules = { [key] = { label = key } } }
end
P.catalog.glimmer.rules.offsetY = { key = "offsetY", label = "Vertical offset", default = -20, min = -120, max = 120, step = 2 }
function P.W.SettingsRows() error("sample sliders must not enter profile bindings/history") end
-- Scene loading and viewport policy are isolated here. The real-menu XP
-- editor contract exercises text handles and their actual property controls.
P.XPBarPreviewEditor = { Bind = function() end, Build = function(_, _, y) return y end }
P.LootRollPreviewEditor = { Bind = function() end, Build = function(_, _, y) return y end }
-- UX11: Glimmer's offset is a drag on the effect and a field under the stage (QoLPreviewFields.lua, real).
local handles, fieldSets, sets, opened, moves = {}, {}, {}, {}, {}
P.PreviewInteraction = { Outline = function() end, Handles = function(host, opts)
    local controller = { host = host, opts = opts, entries = {} }
    function controller:Add(key, region, read, write, info)
        self.entries[key] = { region = region, read = read, write = write, info = info }
    end
    handles[#handles + 1] = controller
    return controller
end }
P.Get = function(id, key) return configs[id][key] end
P.Set = function(id, key, value)
    sets[#sets + 1] = { id, key, value }
    configs[id][key] = value
    return true
end
P.QoLView = { FindFeature = function(id) return { id = id, reveal = function() return true end } end,
    GetFeaturePage = function() return "suite_qualityOfLife" end, FeatureSectionId = function() return "section" end }
P.Meta = function(_, id, key) return { settingKey = "msufsuite." .. id .. "." .. key } end
P.M.SearchBridge = { OpenSearchTarget = function(_, _, _, _, _, exact)
    opened[#opened + 1] = exact.settingKey
    return true, true, true
end }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/QualityOfLife/QoLPreviewFields.lua"))("MSUF_Suite_Options", P)
P.QoLPreviewFields.Build = function(owner, spec)
    fieldSets[#fieldSets + 1] = { owner = owner, spec = spec }
    owner.sizeViews = { [spec.sets[1].key] = Widget() }
    return spec.y - 30
end
local function Draw(parent, config, sample, viewport)
    draws = draws + 1
    assert(config.enabled == false, "preview enabled a disabled module")
    parent.host = parent.host or Widget(parent)
    parent.host.effect = parent.host.effect or Widget(parent.host)
    parent.host:SetSize(config.width, config.height + 23)
    parent.host:SetScale(viewport.scale * math.min(1, viewport.width / (config.width * viewport.scale),
        viewport.height / ((config.height + 23) * viewport.scale)))
    parent.sample = sample
    return parent.host, config.width, config.height + 23
end
C_AddOns = { LoadAddOn = function(name)
    assert(name == "MSUF_Suite_QualityOfLife")
    loads = loads + 1
    S.DrawExperienceBarPreview, S.DrawSkyridingPreview = Draw, Draw
    S.DrawActionTrackerPreview, S.DrawBattleResPreview, S.DrawEnemyCastStackPreview = Draw, Draw, Draw
    S.DrawLootRollPreview, S.DrawLootWindowPreview = Draw, Draw
    S.DrawGlimmerPreview = Draw
    S.HideGlimmerPreview = function() glimmerHides = glimmerHides + 1 end
    S.MoveGlimmerPreview = function(_, offsetY) moves[#moves + 1] = offsetY end
end }
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewCanvas.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/PreviewGroup.lua"))("MSUF_Suite_Options", P)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifePreview.lua"))("MSUF_Suite_Options", P)
-- A first open in combat may close before the LoD renderer exists.
do
    local context = { refresh = {} }
    P.BuildQoLIndicatorPreview(context, Widget(UIParent), "glimmer", 260, -42)
    local ui = context.qolIndicatorPreviews.glimmer
    assert(loads == 0 and not S.HideGlimmerPreview and ui.status.text ~= "")
    ui.stage.scripts.OnHide()
    assert(loads == 0 and glimmerHides == 0 and next(ui.stage.events) == nil,
        "cold combat close loaded or called an absent preview renderer")
end
for _, width in ipairs({ 260, 720 }) do
    for _, id in ipairs({ "xpBar", "skyriding", "actionTracker", "battleRes", "enemyCastStack", "glimmer", "lootRolls",
        "lootWindow" }) do
        local parent, ctx = Widget(UIParent), { refresh = {} }
        parent.scale = .7
        local bottom = P.BuildQoLIndicatorPreview(ctx, parent, id, width, -42)
        assert(bottom < -42 and skips > 0)
        local ui = ctx.qolIndicatorPreviews[id]
        if combat then
            assert(loads == 0 and draws == 0 and ui.status.text ~= "")
            combat = false
            ui.stage.scripts.OnEvent()
        end
        assert(ui.stage.host and ui.stage.clips and ui.status.text == "")
        assert(configs[id].width * ui.stage.host.scale <= ui.width + .001)
        assert((configs[id].height + 23) * ui.stage.host.scale <= ui.height + .001)
        local before = draws
        if id == "xpBar" or id == "skyriding" then
            local key = id == "xpBar" and "xp" or "vigor"
            ui.sliders[key]:SetValue(0)
            assert(ui.sample[key] == 0 and draws == before + 1, "sample slider did not repaint")
        else
            assert(next(ui.sliders) == nil, "icon/cast preview showed unrelated flight sample controls")
        end
        assert((configs[id].scale == 200 or id == "lootRolls" and configs[id].scale == 150
            or id == "glimmer" and configs[id].scale == nil)
            and not configs[id].enabled and not configs[id].xp)
        parent.shown = false
        before = draws
        ctx.refresh[1]()
        assert(draws == before, "hidden preview redrew")
        ui.stage.scripts.OnHide()
        assert(next(ui.stage.events) == nil, "hidden preview retained event listeners")
    end
end
assert(loads == 1, "preview repeatedly loaded its renderer")
assert(glimmerHides == 2, "Glimmer preview did not release on hide at both widths")
do
    local ctx = { refresh = {} }
    P.BuildQoLIndicatorPreview(ctx, Widget(UIParent), "glimmer", 720, -42)
    local ui, built = ctx.qolIndicatorPreviews.glimmer, fieldSets[#fieldSets]
    assert(built and built.owner == ui and built.spec.id == "glimmer" and #built.spec.sets == 1 and built.spec.sets[1].keys[1] == "offsetY"
        and #built.spec.sets[1].keys == 1 and ui.inFields.offsetY and ui.sizeShown == "effect",
        "Glimmer's vertical offset needs its field under the preview in place of its row")
    assert(built.spec.prepare("effect")() == true, "a search hit on the Glimmer offset field did not reveal the feature")
    local controller = handles[#handles]
    local entry = controller.entries.effect
    assert(entry and entry.info.select == false and entry.region.allPoints == ui.stage.host.effect
        and controller.opts.keys == false and controller.opts.manualDrag, "Glimmer's effect is not a drag handle")
    local x, y = entry.read()
    assert(x == 0 and y == -20)
    entry.info.follow(entry.region, 9, 7)
    assert(moves[#moves] == -12, "a Glimmer drag must draw the stepped offset live, vertically only")
    assert(entry.write(50, 500) and configs.glimmer.offsetY == 120 and sets[#sets][2] == "offsetY",
        "a Glimmer drag must write its offset within the rule's range")
    assert(entry.write(0, -33) and configs.glimmer.offsetY == -32 and not entry.write(0, -32), "a Glimmer drag ignores the step")
    controller.opts.click(entry.region, "LeftButton", true)
    assert(#opened == 0, "a drag on the Glimmer effect opened a setting")
    controller.opts.click(entry.region, "LeftButton", false)
    assert(opened[#opened] == "msufsuite.glimmer.size", "a click on the Glimmer effect no longer opens its size")
    combat = true
    assert(not entry.write(0, 10) and configs.glimmer.offsetY == -32, "a Glimmer drag wrote in combat")
    combat = false
end
P.Suite.Client.isForever = true
for _, id in ipairs({ "skyriding", "battleRes", "enemyCastStack" }) do
    assert(P.BuildQoLIndicatorPreview({ refresh = {} }, Widget(), id, 720, -42) == -42)
end
assert(P.BuildQoLIndicatorPreview({ refresh = {} }, Widget(), "actionTracker", 720, -42) < -42)
assert(P.BuildQoLIndicatorPreview({ refresh = {} }, Widget(), "lootRolls", 720, -42) < -42)
assert(P.BuildQoLIndicatorPreview({ refresh = {} }, Widget(), "lootWindow", 720, -42) < -42,
    "the loot window preview must exist on Forever")
for _, id in ipairs({ "skyriding", "actionTracker", "battleRes", "enemyCastStack" }) do
    for _, key in ipairs({ "glossEnabled", "glossStrength" }) do
        available = true
        assert(P.Gates[id]({ key = key }))
        available = false
        local ok, reason = P.Gates[id]({ key = key })
        assert(not ok and reason == "This look requires MSUF 7.0.", "old host Gloss gate is not explained")
    end
    assert(P.Gates[id]({ key = "scale" }), "Gloss gate blocked an existing setting")
end
print("QoL previews: eight scenes, combat recovery, disabled modules, scale fitting, host gates and hide lifecycle OK")
