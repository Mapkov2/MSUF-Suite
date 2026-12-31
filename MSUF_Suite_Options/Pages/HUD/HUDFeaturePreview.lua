local _, P = ...
-- Center canvas used by the planner, dimming, flight timer and loot notice. Each scene binds
-- stable preview regions to parts in the HUD registry. Picking from the list is a silent selection.
local Feature = { scenes = {} }
P.HUDFeaturePreview = Feature
local Methods = {}
Methods.__index = Methods
local INSET, GAP, STAGE_HEIGHT = 8, 8, 292

local function SetHeight(ui)
    local height = ui.toolbarHeight + STAGE_HEIGHT + ui.fieldHeight + INSET * 2 + GAP * 2
    if ui.height == height then return end
    ui.height = height
    if ui.onHeight then ui.onHeight(height) end
end

function Methods:Paint()
    if not self.stage:IsVisible() or self.geometry.resizing or self.handles.drag then return end
    self.scene.paint(self, P.PreviewConfig(self.id, self.stage, Methods.Paint, self))
    local target = self.targets[self.part]
    if target and target:IsVisible() and self.handles:Selected() ~= target and not self.handles:Typing() then
        self.handles:Select(target)
    end
    self.toolbar:Refresh()
end

local function ShowFields(ui)
    local keys = ui.scene.fields and ui.scene.fields[ui.part]
    ui.fieldHeight = ui.fields and ui.fields:ShowFields(keys, ui.width) or 0
    SetHeight(ui)
end

function Methods:SelectPart(key)
    if not key then return end
    local changed = self.part ~= key
    self.part = key
    if changed and self.scene.select then self.scene.select(self, key) end
    if changed then
        ShowFields(self)
        self:Paint()
    end
    local target = self.targets[key]
    self.handles:Select(target and target:IsVisible() and target or nil)
    return true
end

function Methods:RevealKey(key)
    local part = self.fieldParts[key]
    if not part then return false end
    self:SelectPart(part)
    return self.fields:FocusField(key) ~= nil
end

function Methods:Resize(width)
    local room = math.max(1, width - INSET * 2)
    if room == self.width then return end
    self.width = room
    self.toolbarHeight = self.toolbar:Layout(self.width)
    self.clip:ClearAllPoints()
    self.clip:SetPoint("TOPLEFT", self.frame, "TOPLEFT", INSET, -INSET - self.toolbarHeight - GAP)
    self.clip:SetSize(self.width, STAGE_HEIGHT)
    self.stage:SetSize(self.width, STAGE_HEIGHT)
    ShowFields(self)
    self:Paint()
end

-- Regions can be recreated by a runtime painter. The hit target and its search/selection identity stay put.
function Methods:Target(key, region, level)
    local button = self.targets[key]
    if not button then
        button = CreateFrame("Button", nil, self.stage)
        button.key = key
        self.targets[key] = button
        P.HM.SkipHistoryCheckpoint(button)
        local move = self.scene.move and self.scene.move[key]
        local read, write, opts
        if move then
            read = function() return P.Get(self.id, "x"), P.Get(self.id, "y") end
            write = function(x, y) return self.geometry:Write({ x = x, y = y }) end
            opts = { scale = function() return self.stage:GetEffectiveScale() * self.positionUnit end,
                follow = function(_, dx, dy)
                    local x, y = read()
                    self:Place(self.display, self.anchor, x + dx, y + dy, self.displayScale, self.ownScale)
                end }
        end
        self.handles:Add(key, button, read, write, opts)
        self.geometry:Adopt(key, button)
        if self.scene.hover then
            button:HookScript("OnEnter", function() self.scene.hover(self, key, true) end)
            button:HookScript("OnLeave", function() self.scene.hover(self, key, false) end)
        end
    end
    button:SetFrameLevel(self.stage:GetFrameLevel() + (level or 12))
    if region and button.region ~= region then
        button.region = region
        button:ClearAllPoints()
        button:SetAllPoints(region)
    end
    button:SetShown(region and region:IsShown() or false)
    return button
end

local function Choose(ui, button, moved)
    if not button or P.Combat() then return end
    ui:SelectPart(button.key)
    -- Only a direct click opens the surface settings. A drag keeps the placement controls.
    local settings = not moved and ui.scene.clickSetting
    if ui.selectPart then ui.selectPart(button.key, settings and settings[button.key]) end
end

local function BuildHandles(ui)
    local meta = {}
    for part, shape in pairs(ui.scene.meta or {}) do
        meta[part] = { part = part, resize = shape, unit = function() return ui.displayScale end }
    end
    ui.geometry = P.HUDPreviewGeometry.New({ module = ui.id, layer = ui.stage, meta = meta,
        paint = function() ui:Paint() end })
    ui.host = P.Suite.PreviewKit.NewHost(nil, { frame = ui.stage, paint = function() ui:Paint() end })
    ui.handles = P.PreviewInteraction.Handles(ui.host, { owner = ui.stage,
        overlap = {
            label = function(button) return P.PreviewInteraction.PartLabel(ui.id, button.key) end,
            groupKey = function(button) return button.key end,
        },
        mark = function(button, selected) P.PreviewInteraction.Outline(button, selected) end,
        select = function(button) ui.geometry:Select(button and button.key, true) end,
        click = function(button, _, moved) if not moved then Choose(ui, button) end end,
        drag = function(button, phase, moved) if phase == "done" and moved then Choose(ui, button, moved) end end,
        tip = function(button, enter)
            if ui.handles:Selected() ~= button then P.PreviewInteraction.Outline(button, enter) end
        end })
end

local function BuildFields(ui)
    if not ui.scene.fields then return end
    ui.fields = P.PreviewFields.New(ui.ctx, ui.frame, { indent = 8, columns = P.PreviewFields.Columns })
    ui.fields:SetPoint("TOPLEFT", ui.clip, "BOTTOMLEFT", 0, -GAP)
    for part, keys in pairs(ui.scene.fields) do
        for _, key in ipairs(keys) do
            ui.fieldParts[key] = part
            local rule = P.catalog[ui.id].rules[key]
            local data = P.PreviewFields.Rule(ui.id, key, {
                enabled = function() return P.RuleEnabled(ui.id, rule, nil, false, true) ~= false end })
            ui.fields:Field(key, data)
        end
    end
end

-- Screen offsets retain their direction and units even when the preview shrinks a display to fit: they count
-- in the display's own scale, as in the game.
-- Clamp the visible sample at the canvas edge so a saved off-screen position remains editable.
function Methods:Place(frame, anchor, x, y, scale, ownScale)
    local w, h = self.stage:GetWidth(), self.stage:GetHeight()
    local fw, fh = frame:GetWidth() * scale, frame:GetHeight() * scale
    local fx, fy = P.PreviewResize.Fraction(anchor)
    local unit = math.min(w / math.max(1, UIParent:GetWidth()), h / math.max(1, UIParent:GetHeight())) * ownScale
    local px = math.max(fw / 2, math.min(w - fw / 2, fx * (w - fw) + fw / 2 + x * unit))
    local py = math.max(fh / 2, math.min(h - fh / 2, fy * (h - fh) + fh / 2 + y * unit))
    frame:SetScale(scale)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", self.stage, "BOTTOMLEFT", px / scale, py / scale)
    self.display, self.anchor, self.displayScale, self.ownScale, self.positionUnit = frame, anchor, scale, ownScale, unit
end

function Feature.Build(ctx, holder, id, width, selectPart, onHeight)
    local scene = Feature.scenes[id]
    if not scene then return nil end
    local ui = setmetatable({ ctx = ctx, id = id, scene = scene, frame = holder, selectPart = selectPart, onHeight = onHeight,
        targets = {}, fieldParts = {}, part = scene.global, sample = scene.initial, toolbarHeight = 0, fieldHeight = 0 }, Methods)
    ui.clip = CreateFrame("Button", nil, holder)
    ui.clip:SetClipsChildren(true)
    ui.stage = CreateFrame("Frame", nil, ui.clip)
    local back = ui.clip:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(.035, .05, .07, .88)
    ui.clip:SetScript("OnClick", function()
        if not P.Combat() then ui:SelectPart(scene.global) if selectPart then selectPart(scene.global) end end
    end)
    BuildHandles(ui)
    BuildFields(ui)
    local samples = scene.samples and { items = scene.samples, get = function() return ui.sample end,
        set = function(key) ui.sample = key or scene.initial ui:Paint() end }
    local actions = P.PreviewCanvas.ZoomStage(ui, ui.clip, ui.stage, P.HUDIndicatorPreview.ActivityActions(ui))
    ui.zoom.input:Handles(ui.handles)
    ui.toolbar = P.PreviewToolbar.New(holder, { sample = samples, actions = actions })
    ui.toolbar:SetPoint("TOPLEFT", holder, "TOPLEFT", INSET, -INSET)
    if scene.build then scene.build(ui) end
    ui.stage:SetScript("OnShow", function()
        ui.host:Activate()
        ui.stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        ui.stage:RegisterEvent("PLAYER_REGEN_DISABLED")
        ui:Paint()
    end)
    ui.stage:SetScript("OnEvent", function(_, event, ...)
        if scene.event and not scene.event(ui, event, ...) then return end
        if event == "PLAYER_REGEN_DISABLED" then ui.handles:Release() ui.geometry.grips:Hide() end
        ui:Paint()
    end)
    ui.stage:SetScript("OnHide", function()
        P.HUDIndicatorPreview.StopActivity(ui)
        ui.stage:UnregisterAllEvents()
        ui.host:Deactivate()
        ui.geometry.grips:Hide()
        if scene.hide then scene.hide(ui) end
    end)
    ui:Resize(width)
    P.M.TrackRefresh(ctx, function() ui:Paint() end)
    if ui.stage:IsVisible() then
        ui.host:Activate()
        ui.stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        ui.stage:RegisterEvent("PLAYER_REGEN_DISABLED")
    end
    return ui
end
