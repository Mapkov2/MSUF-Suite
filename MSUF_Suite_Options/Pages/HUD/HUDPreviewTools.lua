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
        scenarioType = "scenario", eventType = "notice" },
    questProgress = { completedNotice = "complete", readyNotice = "complete" },
}
local QUEST_GROUPS = { "quests", "world", "scenario", "achievements", "collectibles", "zone", "travelersLog",
    "endeavors", "focused", "campaign", "important", "complete", "bonus", "recipes" }
for _, part in ipairs({ "groupHeadings", "questTitles", "objectiveLines", "countdowns" }) do SAMPLE.objectives[part] = QUEST_GROUPS end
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
    function view.Fit() return ui.fit or ui.scale or 1 end
    function view.Current() return ui.scale or 1 end
    function view.Set(zoom)
        ui.zoom, view.x, view.y = zoom, 0, 0
        ui.Paint(ui)
    end
    function view.Pan(x, y)
        view.x, view.y = x, y
        ui.Paint(ui)
    end
    return view
end

-- A list pick or a search hit (HUDPageAdapter Focus): the part's shown handles come into view; partKey nil: Fit.
function Tools.Focus(ui, partKey)
    local geo = ui.geo
    if not (geo and ui.host:IsVisible()) then return end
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
            step = function(direction) Zoom(ui, (ui.scale or 1) + direction * ZOOM_STEP) end,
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
    ui.geo = P.HUDPreviewGeometry.New({ module = ui.id, meta = meta, layer = ui.canvas, gripLayer = ui.host,
        paint = function() ui.Paint(ui) end,
        picked = function(_, button)
            P.PreviewInteraction.Select(ui.selection, button, button and PartLabel(ui, button.entry) or nil, nil, 0)
        end })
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
local CHIP_H, CHIP_GAP, CHIP_INSET = 22, 4, 8
-- The room the chips keep at the foot of the sample; HUDPreview Paint fits the sample above it.
function Tools.ChipRoom(id) return CHIPS[id] and CHIP_H + 2 * CHIP_INSET or 0 end

local function ChipChoice(ui, value)
    for _, choice in ipairs(V.Choices[ui.id] or {}) do
        if choice[1] == value then return choice end
    end
end

local function BuildChips(ui, list)
    local row = CreateFrame("Frame", nil, ui.host)
    row:SetPoint("BOTTOMLEFT", ui.host, "BOTTOMLEFT", CHIP_INSET, CHIP_INSET)
    row:SetSize(1, CHIP_H)
    row:SetFrameLevel(ui.canvas:GetFrameLevel() + 20)
    row.label = P.T.Font(row, "GameFontHighlightSmall", "", P.T.colors.muted)
    row.label:SetPoint("LEFT", row, "LEFT", 0, 0)
    P.SetTranslatedText(row.label, Tr("Show me"))
    row.buttons = {}
    for index, chip in ipairs(list) do
        local button = P.PreviewCanvas.FitToolbarButton(P.T.Button(row, chip[2], 40, CHIP_H))
        P.HM.SkipHistoryCheckpoint(button)
        P.HM.AllowCombatClick(button)
        button.value = chip[1]
        button:SetScript("OnClick", function() V.SetMode(ui, chip[1]) end)
        row.buttons[index] = button
    end
    return row
end

-- Shown chips stand in a row after "Show me"; the chosen sample's chip is marked.
function Tools.Chips(ui)
    local list = ui.id and CHIPS[ui.id]
    ui.chipRows = ui.chipRows or {}
    for id, row in pairs(ui.chipRows) do row:SetShown(id == ui.id) end
    if not list then return end
    local row = ui.chipRows[ui.id] or BuildChips(ui, list)
    ui.chipRows[ui.id] = row
    local x = math.ceil(row.label:GetStringWidth() or 40) + CHIP_GAP * 2
    local mode = V.Mode(ui.id)
    for _, button in ipairs(row.buttons) do
        local shown = ChipChoice(ui, button.value) ~= nil and SampleAvailable(ui, { button.value })
        button:SetShown(shown)
        if shown then
            button:ClearAllPoints()
            button:SetPoint("LEFT", row, "LEFT", x, 0)
            x = x + button:GetWidth() + CHIP_GAP
            button:SetAlpha(mode == button.value and 1 or .72)
        end
    end
    row:SetWidth(x)
    row:Show()
end

function Tools.Sync(ui)
    Tools.Chips(ui)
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
    local idle = REPLAY_GAP
    return function(dt)
        if ui.playing then
            idle = 0
            return true
        end
        idle = idle + dt
        if idle >= REPLAY_GAP then
            idle = 0
            V.Play(ui)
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
