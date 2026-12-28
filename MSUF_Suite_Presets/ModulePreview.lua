local _, Suite = ...
local Samples = Suite.InstallerSamples
local List, Text = Suite.InstallerModules, Suite.Text
local Scene = {}
Scene.__index = Scene
Scene.PaintPanel = Samples.Panels.Place
local PAGE, WIDTH, HEIGHT = 12, 628, 282
local theme = Suite.InstallerAppearance
local ceil, max, min = math.ceil, math.max, math.min

-- The installer already filtered these rows for the current client. The
-- legacy Core preset picker has no such list, so it uses the same predicate.
function Samples.Attach(layout, profile, overrides, rows, selected, fitted)
    local self = setmetatable({ layout = layout, enabled = {}, ids = {}, index = {}, selected = selected }, Scene)
    for _, row in ipairs(rows or Suite.SuiteOrder) do
        local id = rows and row.id or row
        if (rows or List.Offered(Suite.SuiteCatalog[id]))
            and List.Enabled(profile, id, overrides) then
            self.ids[#self.ids + 1] = id
            self.index[id] = #self.ids
            self.enabled[id] = fitted and fitted[id] or profile.suite.modules[id]
        end
    end
    if not self.enabled[selected] then self.selected = nil end
    layout.samples = self
end

function Samples.FromPreset(layout, item)
    if not item.moduleProfile then
        local raw = Suite.ProfileIO.PrepareProfile(Suite.Presets.Layout(item.key, "Module"), false)
        if not raw then return end
        item.moduleProfile = Suite.Presets.SetupProfile(raw, item.key)
    end
    local fitted = Suite.InstallerPreviewModel.FitModules(item.moduleProfile, item.key, nil, layout)
    Samples.Attach(layout, item.moduleProfile, nil, nil, nil, fitted)
end

local function Title(id)
    return Text(Suite.SuiteCatalog[id].title)
end

-- Only opt-in sample renderers with stage-local state. Each stage is reused
-- for its own owner, never for another module or the live options panel.
local exports = {
    glimmer = "Glimmer", xpBar = "ExperienceBar", skyriding = "Skyriding", lootRolls = "LootRoll",
    lootWindow = "LootWindow", lootToastFilter = "LootToastFilter", actionTracker = "ActionTracker",
    battleRes = "BattleRes", enemyCastStack = "EnemyCastStack", combatMovementCue = "MovementCue",
    combatPetStatus = "PetStatus", procAlerts = "ProcAlerts", flightTimer = "FlightTimer",
}

local onScreen = { skyriding = true, flightTimer = true, lootRolls = true, lootWindow = true,
    lootToastFilter = true, glimmer = true, combatPetStatus = true, combatMovementCue = true, procAlerts = true }
local intervals = { skyriding = .2, flightTimer = 1, lootRolls = .1 }

local function Tick(clock)
    local stage = clock.stage
    if not clock.active then return end
    if not stage.frame:IsVisible() or Suite.InCombat() then
        clock:Deactivate()
        return
    end
    local now = GetTime()
    stage.tick(stage.frame, stage.roll and now or now - stage.start)
end

local function NativeStage(ui, id, name, api, zoom)
    local key = ui.scene.inline and "inlineLoot" or id
    local screen = onScreen[id] and not ui.scene.inline and not zoom
    local target = screen and ui.layer or ui.stage
    local existing = ui.stages[key]
    if existing then
        if existing.screen ~= screen then
            local frame = existing.frame
            frame:ClearAllPoints()
            frame:SetParent(target)
            frame:SetAllPoints(target)
            frame:SetFrameLevel(target:GetFrameLevel() + 1)
            existing.screen = screen
        end
        return existing
    end
    local frame = CreateFrame("Frame", nil, target)
    frame:SetAllPoints(target)
    frame:Hide()
    local stage = { frame = frame, screen = screen, release = api["Hide" .. name .. "Preview"] }
    if intervals[id] then
        stage.tick = api["Tick" .. name .. "Preview"]
        stage.clock = Suite.PreviewKit.NewHost(nil, { frame = frame, interval = intervals[id], animate = Tick })
        stage.clock.stage, stage.roll = stage, id == "lootRolls"
    end
    ui.stages[key] = stage
    return stage
end

local function Release(ui)
    local stage = ui.current
    if stage then
        if stage.clock then stage.clock:Deactivate() end
        if stage.release then stage.release(stage.frame) end
        if stage.covered then
            stage.covered:Show()
            stage.covered = nil
        end
        stage.frame:Hide()
        ui.current = nil
    end
    ui.art:Reset()
    ui.detail:Hide()
end

-- Compare screen coordinates, not unscaled template sizes. Move the controls
-- only when the sample would be hidden behind them, never the sample itself.
local function AvoidToolbar(ui, host)
    local panel = ui.panel
    local top, bottom, left, right = host:GetTop(), host:GetBottom(), host:GetLeft(), host:GetRight()
    if not (Suite.Finite(top) and Suite.Finite(bottom) and Suite.Finite(left) and Suite.Finite(right)) then return end
    local ratio = host:GetEffectiveScale() / panel:GetEffectiveScale()
    if top * ratio > panel:GetBottom() and bottom * ratio < panel:GetTop()
        and right * ratio > panel:GetLeft() and left * ratio < panel:GetRight() then
        ui.dock(not ui.bottom)
    end
end

local function Position(ui, stage, id, c, host, dx, dy, slot)
    host:ClearAllPoints()
    if not stage.screen then
        host:SetPoint("CENTER", stage.frame, "CENTER", dx or 0, dy or 0)
    else
        if slot then
            stage.covered = slot
            slot:Hide()
            host:SetScale(slot:GetScale())
            host:SetPoint("TOPLEFT", slot, "TOPLEFT")
            host:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT")
        else
            local point = Suite.AnchorPoints[c.point] or "CENTER"
            if id == "flightTimer" or id == "lootToastFilter" then host:SetScale((c.scale or 100) / 100) end
            host:SetPoint(point, stage.frame, point, (c.x or 0) + (dx or 0), (c.y or 0) + (dy or 0))
        end
        ui.detail:Hide()
    end
    host:Show()
    if stage.screen then AvoidToolbar(ui, host) end
end

local function Native(ui, id, config, step)
    local name = exports[id]
    if not name or Suite.InCombat() then return false end
    local owner, api = Suite.SuiteCatalog[id].addon, Suite.Suite
    if not Suite.Client.IsAddOnLoaded(owner) then C_AddOns.LoadAddOn(owner) end
    local draw = api["Draw" .. name .. "Preview"]
    if not draw then return false end
    -- These four painters accept a second sample. The others take the
    -- same draft into a fitted close-up, reusing the original stage.
    local zoom = step == 1 and id ~= "xpBar" and id ~= "skyriding" and id ~= "flightTimer" and id ~= "lootToastFilter"
    local stage = NativeStage(ui, id, name, api, zoom)
    local parent = stage.frame
    if stage.screen then parent:SetFrameLevel(ui.panel:GetFrameLevel() - 12)
    else ui.detail:Show() end
    parent:Show()
    local c = Suite.CopyValue(config)
    c.enabled = true
    local scale = (c.scale or 100) / 100
    if not stage.screen then scale = scale * UIParent:GetEffectiveScale() / ui.stage:GetEffectiveScale() end
    if zoom then scale = scale * 1.75 end
    local sample, viewport = {}, { width = parent:GetWidth(), height = parent:GetHeight(), scale = scale }
    -- For card-only samples the first fit must leave room to zoom, even
    -- when the configured list would already fill the entire card.
    if step == 0 and (id == "actionTracker" or id == "battleRes" or id == "enemyCastStack") then
        viewport.width, viewport.height = viewport.width * .75, viewport.height * .75
    end
    local slot
    if id == "xpBar" then sample.xp, sample.rested = 62 + step * 18, 19 - step * 12
    elseif id == "skyriding" then sample.vigor, sample.speed = 4.5 - step * 2, 760 + step * 260
    elseif id == "flightTimer" then
        sample.names, sample.destination = { "Ratchet", "Crossroads", "Orgrimmar" }, "Orgrimmar"
        viewport = false
        slot = c.displayStyle == 2 and c.replaceXPBar and ui.anchors.experience
    elseif id == "lootToastFilter" then
        viewport = stage.screen
        sample = { id = 19019, kind = "item", quality = 5, name = "Thunderfury", icon = 132344, quantity = 1 + step }
    end
    local host, _, _, dx, dy = draw(parent, c, sample, viewport, slot)
    if not host then parent:Hide() return false end
    if (id == "lootToastFilter" or id == "flightTimer") and not host:IsShown() then
        parent:Hide()
        Samples.Notice(ui.art, id, id == "lootToastFilter" and "No matching loot" or "Hidden")
        return true
    end
    ui.current = stage
    Position(ui, stage, id, c, host, dx, dy, slot)
    if stage.clock and stage.tick then
        stage.start = GetTime() - (id == "flightTimer" and step * 60 or step * 5)
        stage.clock:Activate()
        stage.clock:SetAnimate(true)
        Tick(stage.clock)
    end
    return true
end

local function Flip(ui, delta)
    local scene = ui.scene
    local pos = ui.pos == 0 and delta < 0 and 1 or ui.pos
    scene:Show((pos - 1 + delta) % #scene.ids + 1)
end

local function Button(parent, x, y, w, text, click)
    local button = theme.Button(parent, x, y, w, text, click)
    button.caption:SetWordWrap(false)
    button.caption:SetWidth(w - 8)
    return button
end

local function BuildToolbar(ui, panel)
    local bar = CreateFrame("Frame", nil, panel)
    ui.bar = bar
    bar:SetSize(602, 30)
    bar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 12, 4)
    ui.browse = Button(bar, 0, 0, 154, "", function()
        if ui.picker and ui.picker:IsShown() then ui.scene:Close() else ui.scene:Browse() end
    end)
    ui.prev = Button(bar, 160, 0, 34, "<", function() Flip(ui, -1) end)
    ui.pick = Button(bar, 200, 0, 316, "", function()
        if ui.id and not (ui.picker and ui.picker:IsShown()) then ui.scene:Show(ui.pos, 1 - ui.step)
        else ui.scene:Browse() end
    end)
    ui.next = Button(bar, 522, 0, 34, ">", function() Flip(ui, 1) end)
    ui.close = Button(bar, 562, 0, 34, "X", function() ui.scene:Close() end)
end

local function BuildPicker(ui)
    local box = theme.Panel(ui.bar, 0, 0, WIDTH, HEIGHT)
    box:EnableMouse(true)
    ui.picker, ui.rows = box, {}
    for i = 1, PAGE do
        local x, y = 10 + ((i - 1) % 2) * 308, HEIGHT - 40 - math.floor((i - 1) / 2) * 37
        local row = Button(box, x, y, 300, "", function() ui.scene:Show((ui.page - 1) * PAGE + i) end)
        row.caption:SetFontObject("GameFontHighlightSmall")
        ui.rows[i] = row
    end
    ui.pageBack = Button(box, 10, 10, 80, "<", function() ui.scene:Browse(ui.page - 1) end)
    ui.pageNext = Button(box, WIDTH - 90, 10, 80, ">", function() ui.scene:Browse(ui.page + 1) end)
    ui.pageText = theme.Label(box, "GameFontNormal", 100, -HEIGHT + 34, WIDTH - 200, 20)
    ui.pageText:SetJustifyH("CENTER")
end

local function BuildDetail(ui, parent)
    local box = theme.Panel(parent, 0, 0, WIDTH, HEIGHT)
    ui.detail = box
    box:SetScript("OnMouseUp", function()
        if ui.scene.inline then ui.scene:Close() end
    end)
    ui.title = theme.Label(box, "GameFontNormalLarge", 16, -12, WIDTH - 32, 24, "section")
    ui.title:SetJustifyH("CENTER")
    ui.stage = CreateFrame("Frame", nil, box)
    ui.stage:SetSize(WIDTH - 24, 178)
    ui.stage:SetPoint("TOPLEFT", box, "TOPLEFT", 12, -38)
    ui.stage:SetClipsChildren(true)
    ui.art = Samples.Canvas(ui.stage)
    ui.desc = theme.Label(box, "GameFontHighlight", 20, -222, WIDTH - 40, 54)
    ui.desc:SetJustifyH("CENTER")
    box:Hide()
end

-- Reserve the rows at the selected edge. On small screens an 816-wide
-- toolbar can span a side panel even when the centre is clear. Try the
-- neighbouring columns too, without moving a single preset frame.
local function ToolbarInset(scene, panel, bottom, scale)
    local width, height = panel:GetWidth() * scale, panel:GetHeight() * scale
    local center = (scene.width - width) / 2
    local limit = scene.height - height - (HEIGHT + 12) * max(1, scale)
    local gap = 5 * scale
    local best, inset, shift = math.huge, 14, 0
    local function Try(left, edge)
        if edge > limit then return end
        local y = bottom and scene.height - edge - height or edge
        local hidden = 0
        for _, r in ipairs(scene) do
            local w = min(left + width, r.x + r.width) - max(left, r.x)
            local h = min(y + height, r.y + r.height) - max(y, r.y)
            if w > 0 and h > 0 then
                -- Prefer unused space, then a small part of a large panel
                -- over a whole row of controls or an entire unit frame.
                local controls = r.module == "actionbars" or r.key == "experience" or r.key == "buffReminders"
                    or r.key == "minimap" or r.module == "damageMeter" or r.key == "chat"
                hidden = hidden + w * h / (r.width * r.height) + (controls and 100 or 0)
                if hidden >= best then return end
            end
        end
        -- Even a partial overlap with the first boss warrants checking the
        -- side columns. Keep any unobstructed placement ahead of occupied ones.
        local score = (hidden > 0 and 1 + hidden or 0) + (edge + math.abs(left - center) / 3) / (scene.width + scene.height)
        if score < best then best, inset, shift = score, edge / scale, (left - center) / scale end
    end
    local function Column(left)
        Try(left, 14 * scale)
        for _, r in ipairs(scene) do
            if r.x + r.width > left and r.x < left + width then
                local edge = bottom and scene.height - r.y or r.y + r.height
                Try(left, edge + gap)
            end
        end
    end
    Column(center)
    if best >= 1 and center > 10 then
        local map, tracker = scene.minimap, scene.quests
        if map and map.x > width + 2 * gap then Column(map.x - width - gap) end
        if tracker and tracker.x > width + 2 * gap then Column(tracker.x - width - gap) end
        Column(center / 2)
        Column(center * 1.5)
        Column(8)
        Column(2 * center - 8)
    end
    return inset, shift, best
end

local function PlaceBox(self, ui, box, bottom)
    if not box then return end
    box:ClearAllPoints()
    if self.inline then
        box:SetPoint("CENTER", ui.layer, "CENTER")
        box:SetScale(min(self.layout.width / (WIDTH + 40), self.layout.height / (HEIGHT + 40)) * .82)
    else
        box:SetScale(1)
        box:SetPoint(bottom and "BOTTOM" or "TOP", ui.panel, bottom and "TOP" or "BOTTOM", 0, bottom and 6 or -6)
    end
end

function Scene:Dock(bottom)
    local ui = self.ui
    ui.bottom = bottom
    PlaceBox(self, ui, ui.detail, bottom)
    PlaceBox(self, ui, ui.picker, bottom)
    if self.inline then return end
    local panel = ui.panel
    local current = panel:GetScale()
    local base = ui.compressedScale == current and ui.basePanelScale or current
    ui.basePanelScale, ui.compressedScale = base, nil
    local inset, shift, score = ToolbarInset(self.layout, panel, bottom, base)
    -- Only compress the controls when no clear slot exists at base size.
    -- The preset and its inspector keep their own scale.
    if score >= 1 then
        local y, x, compact = ToolbarInset(self.layout, panel, bottom, base * .75)
        if compact < 1 or compact + .5 < score then
            panel:SetScale(base * .75)
            -- Read back: the client rounds a scale to single precision.
            ui.compressedScale = panel:GetScale()
            return y, x
        end
    end
    if current ~= base then panel:SetScale(base) end
    return inset, shift
end

function Scene:Close()
    local ui = self.ui
    if ui.picker then ui.picker:Hide() end
    Release(ui)
    ui.pos, ui.step, ui.id = 0, 0, nil
    if not self.inline then
        ui.pick.caption:SetText(Text("Preview"))
        ui.close:SetEnabled(false)
        theme.Style(ui.browse, false)
    end
end

function Scene:Browse(page)
    local ui = self.ui
    if not self.visible or #self.ids == 0 then return end
    if not ui.picker then
        BuildPicker(ui)
        self:Dock(ui.bottom)
    end
    Release(ui)
    local last = ceil(#self.ids / PAGE)
    ui.page = min(last, max(1, page or ceil(ui.pos / PAGE)))
    for i, button in ipairs(ui.rows) do
        local pos = (ui.page - 1) * PAGE + i
        local id = self.ids[pos]
        button:SetShown(id ~= nil)
        if id then
            button.caption:SetText(Title(id))
            theme.Style(button, ui.pos == pos)
        end
    end
    ui.pageBack:SetEnabled(ui.page > 1)
    ui.pageNext:SetEnabled(ui.page < last)
    ui.pageText:SetText(Text("Modules") .. "    " .. ui.page .. " / " .. last)
    ui.close:SetEnabled(true)
    ui.pick.caption:SetText(Text("Choose modules"))
    theme.Style(ui.browse, true)
    ui.picker:Show()
end

function Scene:Show(pos, step)
    local id = self.ids[pos]
    if not id or not self.visible or Suite.InCombat() then return end
    local ui = self.ui
    if ui.picker then ui.picker:Hide() end
    Release(ui)
    ui.id, ui.pos, ui.step = id, pos, step or 0
    local spec = Suite.SuiteCatalog[id]
    ui.title:SetText(Title(id))
    ui.desc:SetText(spec.description and Text(spec.description) or "")
    if not self.inline then
        theme.Style(ui.browse, false)
        ui.close:SetEnabled(true)
        ui.pick.caption:SetText("|cff87dab0" .. Text("On") .. "|r   " .. Title(id) .. "    " .. pos .. " / " .. #self.ids)
    end
    local config = self.enabled[id]
    if not Samples.Panels.Detail(ui, id, config, ui.step)
        and ((self.inline and id ~= "lootToastFilter") or not Native(ui, id, config, ui.step)) then
        Samples.Example(ui.art, id, config, ui.step, self.enabled)
    end
    if not (ui.current and ui.current.screen) then ui.detail:Show() end
end

local function AdvanceHUD(clock)
    if not clock.active then return end
    if not clock.frame:IsVisible() or Suite.InCombat() then
        clock:Deactivate()
        return
    end
    local elapsed = GetTime() - clock.start
    local hud = clock.hud
    hud:Advance(elapsed)
    if hud.panels then Samples.Panels.Advance(hud.panels, elapsed, hud.stages.damageMeter) end
end

local function AnimateHUD(hud, visible)
    if not visible or not (hud.count > 0 or hud.lockout or hud.panelMotion) then
        if hud.clock then hud.clock:Deactivate() end
        return
    end
    if not hud.clock then
        hud.clock = Suite.PreviewKit.NewHost(nil, { frame = hud.frame, interval = .1, animate = AdvanceHUD })
        hud.clock.hud = hud
    end
    -- Each mounted scene owns one time origin, including its paint
    -- deadlines. A temporary module toggle only stops the ticker.
    hud.clock.start = hud.clock.start or GetTime()
    hud.clock:Activate()
    hud.clock:SetAnimate(true)
end

function Scene:SetVisible(on)
    local ui = self.ui
    self.visible = on
    AnimateHUD(ui.hud, on and not self.inline)
    if not on then self:Close() end
    if not self.inline then
        for _, b in ipairs({ ui.browse, ui.prev, ui.pick, ui.next }) do b:SetEnabled(on and #self.ids > 0) end
    end
end

function Scene:Mount(layer, panel, inline, bottom, visible, anchors, dock)
    local ui = rawget(layer, "suiteSamples")
    if not ui then
        ui = { hud = Samples.Canvas(layer), panel = panel, layer = layer, stages = {} }
        layer.suiteSamples = ui
        BuildDetail(ui, layer)
    end
    ui.scene, self.ui, self.inline = self, ui, inline
    ui.anchors, ui.dock = anchors, dock
    if not inline and not ui.bar then BuildToolbar(ui, panel) end
    if ui.bar then ui.bar:SetShown(not inline) end
    if not inline then
        ui.bar:SetFrameLevel(panel:GetFrameLevel() + 1)
        ui.browse.caption:SetText(Text("Modules") .. "  (" .. #self.ids .. ")")
    end
    ui.detail:SetParent(inline and layer or ui.bar)
    ui.detail:SetFrameLevel(panel:GetFrameLevel() + 3)
    ui.detail:EnableMouse(true)
    if inline then self:Dock(bottom) else dock(bottom) end
    local panels = layer.setupPanels
    ui.hud.panels, ui.hud.stages = panels, ui.stages
    ui.hud.panelMotion = panels and (panels.chat and panels.chat.frame:IsShown() or panels.w1 and panels.w1.frame:IsShown())
    ui.hud.casts = ui.hud.casts or {}
    Samples.HUD(ui.hud, self.layout, self.enabled)
    self:Close()
    self:SetVisible(visible)
    if self.selected then self:Show(self.index[self.selected]) end
end

function Scene:Detach()
    local ui = self.ui
    self:Close()
    if ui.compressedScale and ui.panel:GetScale() == ui.compressedScale then ui.panel:SetScale(ui.basePanelScale) end
    ui.basePanelScale, ui.compressedScale = nil, nil
    if ui.bar then ui.bar:Hide() end
    if ui.compressedScale and ui.basePanelScale and ui.panel and ui.panel:GetScale() == ui.compressedScale then
        ui.panel:SetScale(ui.basePanelScale)
    end
    ui.basePanelScale, ui.compressedScale = nil, nil
    AnimateHUD(ui.hud, false)
    if ui.hud.clock then ui.hud.clock.start = nil end
    if ui.hud.panels then
        for _, stage in pairs(ui.hud.panels) do
            if stage.release then stage.release(stage.frame) end
            stage.frame:Hide()
        end
    end
    ui.hud:Reset()
    self.ui, ui.scene, self.visible = nil, nil, false
end
