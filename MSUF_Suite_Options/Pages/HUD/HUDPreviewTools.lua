local _, P = ...
-- The HUD sample previews' tools (Suite pattern v2, owner rules 2, 3 and 7), for HUDPreview.lua:
--   Tools.Toolbar(ui, parent, width)  the preview toolbar: the Sample menu (which example the sample shows;
--                                     view only, nothing is saved), above the canvas
--   Tools.Geometry(ui)                the tab's meta handles (HUDPreviewMeta) over the drawn elements through
--                                     Pages/HUD/HUDPreviewGeometry.lua: a click selects the exact part in the
--                                     inspector, grips resize, the strip in the selection bar has the numbers
--   Tools.Sync(ui)                    after a paint: the hit buttons follow the drawn elements (the renderers
--                                     tag what they draw: V.Tag / V.Area, HUDPreview.lua)
--   Tools.Show(ui, partKey)           the sample that shows a part (a list click, Select in preview)
--   Tools.Animate(ui)                 the one PreviewMotion driver: clocks tick, the notice and the banner
--                                     replay, the AFK model turns; only while visible and out of combat
--   Tools.Chips(ui)                   the "Show me" chips at the foot of the sample: the common samples of the
--                                     Sample menu one click away (view only); the menu keeps every sample
-- Performance: the hit buttons move on a paint only; the driver ticks only while the sample animates.
local V, Tr = P.HUDPreview, P.Tr
local Tools = {}
V.Tools = Tools
local GLOBAL = { objectives = "tracker", announcements = "banner", questProgress = "card",
    afkScreen = "afk" }
-- Hit levels above the canvas: the whole object under its blocks, blocks under their texts.
local LEVEL = { tracker = 1, card = 1, afk = 1, mythic = 3, raid = 3, quests = 3, world = 3, scenario = 3,
    achievements = 3, collectibles = 3, zone = 3, travelersLog = 3, endeavors = 3, focused = 3, campaign = 3,
    important = 3, complete = 3, bonus = 3, recipes = 3, countdown = 8, timerBar = 7, forcesBar = 7, questItem = 8, floatingItem = 8 }
-- The sample that shows a part (parts that every sample shows are missing); a list: any of these samples
-- shows it (the first is the one a part switches to).
local SAMPLE = {
    objectives = { regular = "quests", world = "world", scenario = "scenario", achievements = "achievements",
        collectibles = "collectibles", zoneEvents = "zone", travelersLog = "travelersLog", endeavors = "endeavors",
        focused = "focused", campaign = "campaign", important = "important", readyGroup = "complete", bonus = "bonus",
        recipes = "recipes", mythic = "mythic", mythicTimer = "mythic", mythicForcesText = "mythic",
        mythicForcesBar = "mythic", observedPull = "mythic", mythicBosses = "mythic", raid = "raid",
        questItems = { "quests", "world", "focused", "campaign", "important", "bonus" } },
    announcements = { zoneType = "zone", questType = "quest", achievementType = "achievement", levelType = "level",
        scenarioType = "scenario", eventType = "notice", biome = "zone" },
    questProgress = { completedNotice = "complete", readyNotice = "complete" },
}
local QUEST_GROUPS = { "quests", "world", "scenario", "achievements", "collectibles", "zone", "travelersLog",
    "endeavors", "focused", "campaign", "important", "complete", "bonus", "recipes" }
for _, part in ipairs({ "groupHeadings", "questTitles", "objectiveLines", "countdowns" }) do SAMPLE.objectives[part] = QUEST_GROUPS end
function Tools.TrackerArt(tile)
    local strip = tile:CreateTexture(nil, "ARTWORK")
    tile.strip = strip
    strip:SetSize(4, 18)
    strip:SetPoint("TOPLEFT", tile, "TOPLEFT", 10, -8)
    tile.paintArt = function() strip:SetColorTexture(V.TrackerColor(SAMPLE.objectives[tile.part.key])) end
    return 31
end

local ZOOM_STEP, ZOOM_MIN, ZOOM_MAX = 0.1, 0.1, 2
local REPLAY_GAP, CLOCK_LOOP, TURN = 1.5, 600, .35

------------------------------------------------------------------ toolbar
local function SampleAvailable(ui, choice)
    return not V.SampleOn or V.SampleOn(ui.id, P.S.Config(ui.id), choice[1])
end

local function HasSamples(ui)
    local found = false
    for _, choice in ipairs(V.Choices[ui.id] or {}) do
        if SampleAvailable(ui, choice) then
            if found then return true end
            found = true
        end
    end
    return false
end

local function SampleMenu(ui, menu)
    for _, choice in ipairs(V.Choices[ui.id] or {}) do
        if SampleAvailable(ui, choice) then
            local value = choice[1]
            menu:CreateRadio(Tr(choice[2]), function() return V.Mode(ui.id) == value end,
                function() V.SetMode(ui, value) end)
        end
    end
end

-- A zoom set by hand keeps the pan and stays until Fit; Fit centres the sample again. Both end a part's zoom.
local function Zoom(ui, value)
    local view = ui.view
    ui.zoom = value and math.max(ZOOM_MIN, math.min(ZOOM_MAX, value))
    view.part, view.hand = nil, value ~= nil
    if not value then view.x, view.y = 0, 0 end
    ui.Paint(ui)
end

-- The view onto a part picked in the list or found by the search (P.PreviewToolbar.FocusPart, Tools.Focus): a zoom
-- of its own in ui.zoom, the sample moved by x, y in the clipping host (HUDPreview Paint).
local function NewView(ui)
    local view = { canvas = ui.host, x = 0, y = 0 }
    function view.Step(direction) Zoom(ui, (ui.scale or 1) + direction * ZOOM_STEP) end
    function view.Fit() return ui.fit or ui.scale or 1 end
    function view.Current() return ui.scale or 1 end
    function view.Set(zoom)
        ui.zoom, view.x, view.y, view.hand = zoom, 0, 0, nil
        ui.Paint(ui)
    end
    function view.Pan(x, y)
        view.x, view.y = x, y
        local scale = ui.scale or 1
        ui.canvas:ClearAllPoints()
        ui.canvas:SetPoint("CENTER", ui.host, "CENTER", x / scale, (y + (ui.chipRoom or 0) / 2) / scale)
    end
    return view
end

-- A list pick or a search hit (HUDPageAdapter Focus): the part's shown handles come into view; partKey nil: Fit.
function Tools.Focus(ui, partKey)
    local geo = ui.geo
    if not (geo and ui.host:IsVisible()) then return end
    if ui.id == "announcements" and partKey == "artwork" then partKey = nil end
    local handles = {}
    for _, button in pairs(geo.buttons) do
        if partKey and button:IsShown() and button.entry and button.entry.part == partKey then handles[#handles + 1] = button end
    end
    P.PreviewToolbar.FocusPart(ui.view, partKey, handles)
end

function Tools.Toolbar(ui, parent, width)
    ui.view = NewView(ui)
    ui.toolbar = P.PreviewToolbar.New(parent, {
        sample = { shown = function() return ui.id and HasSamples(ui) end,
            menu = function(menu) SampleMenu(ui, menu) end },
        actions = P.PreviewToolbar.ZoomActions({
            fit = function() Zoom(ui) end,
            step = ui.view.Step,
            one = function() Zoom(ui, 1) end,
            percent = function() return ("%d%%"):format(math.floor((ui.scale or 1) * 100 + .5)) end,
        }),
        onHeight = function() if ui.Layout then ui:Layout() end end,
    })
    ui.toolbar:SetPoint("TOPLEFT", parent, "TOPLEFT", P.PreviewToolbar.INSET, -P.PreviewToolbar.INSET)
    ui.toolbar:Refresh()
    ui.toolbar:Layout(width)
end

------------------------------------------------------------------ geometry
local function PartLabel(ui, entry)
    local mod = P.EditorRegistry.Modules()[ui.id]
    local part = mod and mod.registry and entry and mod.registry.Part(entry.part)
    return part and part.label or P.catalog[ui.id].title
end

function Tools.Geometry(ui)
    if ui.geo then return ui.geo end
    ui.geo = ui.geometries[ui.id]
    if ui.geo then
        ui.geo:SetValuesWidth(ui.width)
        return ui.geo
    end
    local meta = P.HUDPreviewMeta.Handles(ui.id) or {}
    local whole = meta.tracker or meta.banner
    ui.geo = P.HUDPreviewGeometry.New({ module = ui.id, defaultEntry = whole, meta = meta, layer = ui.canvas, gripLayer = ui.host,
        input = ui.view.input,
        paint = function() ui.Paint(ui) end,
        picked = function(_, button)
            local entry = button and button.entry
            local global = whole and (entry == whole or not (entry and (entry.move or entry.resize)))
            local label = global and (meta.tracker and "Tracker" or "Banner") or button and PartLabel(ui, entry)
            P.PreviewInteraction.Select(ui.selection, button, label, nil, 0)
            if ui.resetPlace then ui.resetPlace:SetShown(global or false) end
        end })
    if whole then
        local reset = P.T.Button(ui.selection, "Reset", 70, 22)
        reset:SetPoint("RIGHT", ui.selection, "RIGHT", 0, 0)
        reset:SetScript("OnClick", function()
            if P.Combat() then return end
            local keys = { meta.tracker and "width" or "scale", "x", "y" }
            if meta.tracker and P.Get(ui.id, "dockBelowMinimap") then keys[4] = "minimapDockGap" end
            -- The banner's X and Y count from its anchor and from the frame Edit Mode attached it to.
            if meta.banner then keys[4], keys[5] = "anchor", "frameAnchor" end
            P.ResetRules(ui.id, nil, nil, keys)
        end)
        ui.resetPlace = reset
    end
    ui.geometries[ui.id] = ui.geo
    local strip = ui.geo:Values(ui.ctx, ui.parent, ui.width, function(height)
        ui.fieldsHeight = height
        ui:Layout()
    end)
    strip:SetPoint("TOPLEFT", ui.selection, "BOTTOMLEFT", 0, -4)
    return ui.geo
end

------------------------------------------------------------------ Show me
-- The chips per tab: { sample, label } (V.Choices values); a sample that is off hides its chip, as in the menu.
local CHIPS = {
    objectives = { { "quests", "Questing" }, { "scenario", "In a dungeon" }, { "mythic", "Mythic+" }, { "raid", "In a raid" },
        { "focused", "In combat" } },
    announcements = { { "zone", "New zone" }, { "quest", "Quest done" }, { "achievement", "Achievement" },
        { "level", "Level up" }, { "scenario", "Delve done" } },
    questProgress = { { "progress", "Progress" }, { "complete", "Objective done" }, { "stack", "Several at once" } },
}
local CHIP_H, CHIP_INSET = 22, 8

local function ChipChoice(ui, value)
    for _, choice in ipairs(V.Choices[ui.id] or {}) do
        if choice[1] == value then return choice end
    end
end

function Tools.SnapButton(parent)
    return P.PreviewSnap.Button(parent, 78, CHIP_H)
end

function Tools.SnapDrag(controller, layer)
    local snap = P.PreviewSnap.New({ layer = layer,
        targets = function(handle) return P.PreviewSnap.Targets(handle, controller.list, layer) end })
    local drag = controller.opts.drag
    controller.opts.snap = function(_, dx, dy, scale) return snap:Apply(dx, dy, scale) end
    controller.opts.drag = function(handle, phase, moved)
        if phase == "start" then snap:Begin(handle)
        elseif phase == "done" or phase == "cancel" then snap:End() end
        drag(handle, phase, moved)
    end
end

local function BuildChips(ui, list)
    local row = CreateFrame("Frame", nil, ui.host)
    row:SetPoint("BOTTOMLEFT", ui.host, "BOTTOMLEFT", CHIP_INSET, CHIP_INSET)
    row:SetSize(1, CHIP_H)
    row:SetFrameLevel(ui.canvas:GetFrameLevel() + 20)
    local withSnap = ui.id == "announcements" or ui.id == "objectives"
    row.buttons, row.widest = {}, 0
    for index, chip in ipairs(list) do
        local button = P.PreviewCanvas.FitToolbarButton(P.T.Button(row, chip[2], 40, CHIP_H))
        P.HM.SkipHistoryCheckpoint(button)
        P.HM.AllowCombatClick(button)
        button.value = chip[1]
        button:SetScript("OnClick", function() V.SetMode(ui, chip[1]) end)
        row.buttons[index] = button
        if withSnap then
            local width = button:GetWidth()
            button.chipWidth = P.Suite.Finite(width) and width or 40
            row.widest = math.max(row.widest, button.chipWidth)
        end
    end
    if withSnap then
        row.snap = Tools.SnapButton(row)
        row.snap.layoutSnap = function(changed)
            row.widest = 0
            for _, button in ipairs(row.buttons) do
                local label = P.HM.GetControlLabel(button)
                local size = (label.GetUnboundedStringWidth or label.GetStringWidth)(label)
                if P.Suite.Finite(size) then
                    local width = math.max(40, math.ceil(size) + 10)
                    if width ~= button.chipWidth then
                        button.chipWidth = width
                        button:SetWidth(width)
                        changed = true
                    end
                end
                row.widest = math.max(row.widest, button.chipWidth)
            end
            if changed and row:IsVisible() then ui:Paint() end
        end
    end
    return row
end

-- Shown chips stand in a row after "Show me"; the chosen sample's chip is marked.
function Tools.Chips(ui)
    local list = ui.id and CHIPS[ui.id]
    ui.chipRows = ui.chipRows or {}
    for id, row in pairs(ui.chipRows) do row:SetShown(id == ui.id) end
    if not list then return 0 end
    local row = ui.chipRows[ui.id] or BuildChips(ui, list)
    ui.chipRows[ui.id] = row
    local mode = V.Mode(ui.id)
    for _, button in ipairs(row.buttons) do
        local shown = ChipChoice(ui, button.value) ~= nil and SampleAvailable(ui, { button.value })
        button:SetShown(shown)
        if shown then button:SetAlpha(mode == button.value and 1 or .72) end
    end
    row:Show()
    local width, extra = ui.width - 2 * CHIP_INSET, 0
    if row.snap then
        local room = width - row.snap.snapWidth - 6
        local stacked = room < row.widest
        if stacked then extra = CHIP_H + 4 else width = room end
        if row.stacked ~= stacked then
            row.stacked = stacked
            row:SetPoint("BOTTOMLEFT", ui.host, "BOTTOMLEFT", CHIP_INSET, CHIP_INSET + extra)
            row.snap:ClearAllPoints()
            if stacked then row.snap:SetPoint("TOPRIGHT", row, "BOTTOMRIGHT", 0, -4)
            else row.snap:SetPoint("BOTTOMLEFT", row, "BOTTOMRIGHT", 6, 0) end
        end
    end
    return P.PreviewToolbar.LayoutChips(row, math.max(1, width)) + extra + 2 * CHIP_INSET
end

function Tools.Sync(ui)
    local geo = ui.geo
    if not geo then return end
    for id, rect in pairs(ui.bounds) do
        geo:Rect(id, rect[1], rect[2], rect[3] - rect[1], rect[2] - rect[4], LEVEL[id] or 6)
    end
    for id, button in pairs(geo.buttons) do
        if not ui.bounds[id] and not button._hudAdopted then geo:Hide(id) end
    end
    geo:Refresh()
end

-- An existing hit region of the sample (banner text, notice part) as the meta handle id.
function Tools.Adopt(ui, id, region)
    local geo = Tools.Geometry(ui)
    local handle = geo:Adopt(id, region)
    if handle then handle._hudAdopted = true end
    return handle
end

function Tools.Global(ui) return GLOBAL[ui.id] end

-- The sample that shows the part, then its element selected (quiet: the inspector already shows it).
function Tools.Show(ui, partKey, key)
    local sample, current = SAMPLE[ui.id] and SAMPLE[ui.id][partKey], V.Mode(ui.id)
    if type(sample) == "table" then
        local config, shown = ui.config or P.S.Config(ui.id), sample[1]
        for _, choice in ipairs(sample) do
            if choice == current and V.SampleOn(ui.id, config, choice) then shown = choice end
        end
        sample = shown
    end
    if ui.id == "objectives" and sample == "mythic" and current == "mythicLate" then sample = current end
    if ui.id == "objectives" and sample and not V.SampleOn(ui.id, ui.config, sample) then sample = "quests" end
    if sample and current ~= sample then V.SetMode(ui, sample) end
    if ui.finished then V.Stop(ui) end
    local geo = ui.geo
    if not geo then return false end
    if geo:Focus(key, partKey) then return true end
    -- A banner/notice type selects the example as a whole; its text, art and other visual parts keep their own handles.
    if sample and (ui.id == "announcements" or ui.id == "questProgress") then
        return geo:Select(GLOBAL[ui.id], true) ~= nil
    end
    return false
end

------------------------------------------------------------------ motion
-- The tracker samples with a clock, by the switch that shows their view (else the quest countdowns).
local TICKING = { mythic = "showMythicPlus", mythicLate = "showMythicPlus", raid = "showRaid" }

-- Clocks of the tracker sample (countdowns, the Mythic+ run, the raid pull): one repaint a second.
local function Clock(ui)
    local acc = 0
    return function(dt)
        acc = acc + dt
        if acc < 1 then return true end
        acc = 0
        ui.clock = ((ui.clock or 0) + 1) % CLOCK_LOOP
        ui.Paint(ui)
        return true
    end
end

-- The notice and the banner play as in the game (fade in, hold, fade out), then again after a short gap.
local function Replay(ui)
    local idle = ui.id == "announcements" and 0 or REPLAY_GAP
    return function(dt)
        if ui.playing then
            idle = 0
            return true
        end
        idle = idle + dt
        if idle >= REPLAY_GAP then
            idle = 0
            V.Play(ui, true)
        end
        return true
    end
end

local function Turn(ui)
    local facing = 0
    return function(dt)
        local model = ui.afk and ui.afk.model
        if not model then return true end
        facing = (facing + dt * TURN) % (2 * math.pi)
        model:SetRotation(facing)
        return true
    end
end

local MOVERS = { objectives = Clock, questProgress = Replay, announcements = Replay, afkScreen = Turn }

function Tools.Animate(ui)
    if not ui.config or not ui.host:IsVisible() then return end
    local motion, mover = ui.motion, MOVERS[ui.id]
    if mover == Turn and ((ui.config.layout or 1) > 1 or P.Combat() or not (ui.afk and ui.afk.loaded)
        or ui.config.classicCamera == false) then mover = nil end
    if mover == Clock and not (ui.bounds.countdown or ui.config[TICKING[V.Mode(ui.id)]]) then mover = nil end
    if mover and P.Suite.HostBridge.MenuReducedMotion() then mover = nil end
    if not mover then
        if motion and ui.mover then
            motion:Untrack("sample")
            motion:Stop()
            ui.mover = nil
        end
        return
    end
    if not motion then
        motion = P.PreviewMotion.New(ui.host, {
            paused = function() return not ui.id or ui.geo and ui.geo.resizing or ui.handles and ui.handles.drag end,
            rest = function() if ui.playing or ui.finished then V.Stop(ui) end end })
        ui.motion = motion
    end
    if ui.mover ~= mover then
        ui.mover = mover
        motion.step = mover == Clock and 1 or 1 / 20
        motion:Track("sample", mover(ui))
    end
    motion:Refresh()
end
