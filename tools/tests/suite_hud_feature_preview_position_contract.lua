-- Loot notice and Flight timer (HUD page): the preview stands where the game draws the display, and a drag stores the
-- offset that moves it as far there. A frame's anchor offsets count in its own scale, in the game (S.PlaceHost,
-- FlightTimer.lua Place) and in this fixture. The real scenes and canvas run over the real S.PlaceHost.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local SCREEN_W, SCREEN_H, STAGE_W = 1920, 1080, 960

local function Widget(parent)
    local w = { parent = parent, scale = 1, width = 0, height = 0, shown = true, points = {} }
    for _, name in ipairs({ "SetScript", "HookScript", "SetClipsChildren", "SetFrameLevel", "SetAllPoints", "RegisterEvent",
        "UnregisterEvent", "SetColorTexture", "SetJustifyH", "SetText" }) do w[name] = function() end end
    function w:CreateTexture() return Widget(self) end
    w.CreateFontString = w.CreateTexture
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:GetWidth() return self.width end
    function w:GetHeight() return self.height end
    function w:SetScale(scale) self.scale = scale end
    function w:GetEffectiveScale() return self.scale * (self.parent and self.parent:GetEffectiveScale() or 1) end
    function w:GetFrameLevel() return 1 end
    function w:ClearAllPoints() self.points = {} end
    function w:SetPoint(...) self.points[1] = { ... } end
    function w:SetShown(shown) self.shown = shown end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    w.IsVisible = w.IsShown
    return w
end
UIParent = Widget()
UIParent:SetSize(SCREEN_W, SCREEN_H)
CreateFrame = function(_, _, parent) return Widget(parent) end

local S = { Text = function(text) return text end, CreateFrame = CreateFrame, instances = {} }
Support.QoLStyleFixture(root, S)
S.DrawLootToastFilterPreview = function(stage)
    stage.sample = stage.sample or Widget(stage)
    stage.sample:SetSize(280, 54)
    return stage.sample
end
S.DrawFlightTimerPreview = function(stage)
    stage.sample = stage.sample or Widget(stage)
    stage.sample.bar = stage.sample.bar or Widget(stage.sample)
    stage.sample:SetSize(340, 80)
    return stage.sample
end
local config = {}
local P = { S = S, Tr = S.Text, Combat = function() return false end, HM = { SkipHistoryCheckpoint = function() end },
    M = { TrackRefresh = function() end },
    Suite = { AnchorPoints = Support.AnchorPoints(root), PreviewKit = { NewHost = function() return { Activate = function() end } end } },
    Get = function(_, key) return config[key] end, PreviewConfig = function() return config end,
    PreviewCanvas = { Runtime = function() return true end, ZoomStage = function(ui)
        ui.zoom = { input = { Handles = function() end } }
    end },
    HUDIndicatorPreview = { ActivityActions = function() end },
    PreviewFields = { New = function() return { SetPoint = function() end, Field = function() end, ShowFields = function() return 24 end } end,
        Rule = function() end },
    catalog = setmetatable({}, { __index = function() return { rules = {} } end }),
    PreviewToolbar = { New = function() return { SetPoint = function() end, Layout = function() return 20 end, Refresh = function() end } end },
    HUDPreviewGeometry = { New = function() return { Adopt = function() end, Write = function(_, values)
        for key, value in pairs(values) do config[key] = value end
        return true
    end } end } }
P.PreviewInteraction = { Handles = function()
    return { drags = {}, Add = function(self, key, _, read, write, opts) self.drags[key] = opts and { read = read, write = write, opts = opts } end,
        Selected = function() end, Typing = function() return false end, Select = function() end }
end }
for _, path in ipairs({ "Menu/PreviewResize", "Pages/HUD/HUDFeaturePreview", "Pages/HUD/HUDFeaturePreviewTravel" }) do
    assert(loadfile(root .. "/MSUF_Suite_Options/" .. path .. ".lua"))("MSUF_Suite_Options", P)
end

-- How far the stored offset moves the display on the screen, in UI units.
local function Live(fallback)
    local host = Widget(UIParent)
    S.PlaceHost(host, config, fallback)
    return host.points[1][4] * host.scale, host.points[1][5] * host.scale
end
local function Sample(ui)
    local point = ui.display.points[1]
    return point[4] * ui.display.scale, point[5] * ui.display.scale
end
local function Near(a, b) return math.abs(a - b) < .01 end

for _, case in ipairs({ { "lootToastFilter", "lootNotice", 5 }, { "flightTimer", "flightTimer" } }) do
    local id, part = case[1], case[2]
    config = { point = case[3], x = 0, y = 0, scale = 100 }
    local ui = P.HUDFeaturePreview.Build({}, Widget(UIParent), id, STAGE_W + 16)
    -- The preview's screen: UI units to stage units.
    local unit = math.min(ui.stage:GetWidth() / SCREEN_W, ui.stage:GetHeight() / SCREEN_H)
    for _, scale in ipairs({ 100, 200, 50 }) do
        local text = ("%s at %d%%"):format(id, scale)
        config.scale, config.x, config.y = scale, 0, 0
        ui:Paint()
        local fromX, fromY = Sample(ui)
        config.x, config.y = -120, 40
        ui:Paint()
        local x, y = Sample(ui)
        local liveX, liveY = Live("CENTER")
        assert(Near((x - fromX) / unit, liveX) and Near((y - fromY) / unit, liveY),
            ("%s: the preview shows the display at %.0f, %.0f, the game at %.0f, %.0f"):format(text, (x - fromX) / unit,
                (y - fromY) / unit, liveX, liveY))
        -- A drag as Core/PreviewKit.lua runs it: pixels over the handle's scale, followed, then written.
        local drag = ui.handles.drags[part]
        local dx, dy = 30 / drag.opts.scale(), -12 / drag.opts.scale()
        drag.opts.follow(nil, dx, dy)
        local heldX, heldY = Sample(ui)
        assert(Near(heldX - x, 30) and Near(heldY - y, -12), text .. ": the dragged sample left the pointer")
        local oldX, oldY = drag.read()
        drag.write(oldX + dx, oldY + dy)
        ui:Paint()
        x, y = Sample(ui)
        assert(Near(x, heldX) and Near(y, heldY), text .. ": the sample jumped at the end of the drag")
        local endX, endY = Live("CENTER")
        assert(Near((endX - liveX) * unit, 30) and Near((endY - liveY) * unit, -12),
            ("%s: a drag over %.0f units of the screen moves the display %.0f"):format(text, 30 / unit, endX - liveX))
    end
end
print("suite_hud_feature_preview_position_contract: OK (loot notice and flight timer at 50, 100 and 200%)")
