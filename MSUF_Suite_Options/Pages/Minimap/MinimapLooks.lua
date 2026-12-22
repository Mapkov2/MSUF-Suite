local _, P = ...
-- The Minimap page's tabs: Looks (Menu/LookPage.lua), Minimap (the editor) and Compass and arrows (the navigation
-- settings on the Quality of Life page). The look cards are the style presets (Catalog/Minimap.lua look) and the
-- Blizzard look of the "MSUF Blizzard" setup preset; each card writes the look's visual keys and the style preset,
-- one undo step. The chips under the cards are the parts' own list switches. Card pictures are painted by the
-- preview's map painter (MinimapPreviewArt.lua). Cold path only: built on the first show of the Looks tab.
local Suite, Tr = P.Suite, P.Tr
local ID, PAGE = "minimap", "suite_minimap"
local Looks = {}
P.MinimapLooks = Looks
local TAB_STATE, LOOKS, EDITOR, COMPASS = "MSUF_Suite_MinimapTab", "looks", "minimap", "compass"
local BLIZZARD, FOREVER = "blizzard", 7
-- The cards in the drawn order (stylePreset values). MSUF Forever shows only when the Blizzard look is missing or
-- matches a preset; it stays a choice of the Style preset row in the Map home either way.
local CARDS = {
    { key = 9, name = "Midnight Dark" }, { key = 8, name = "Midnight Blue" }, { key = 11, name = "Clean Modern" },
    { key = 2, name = "Clean" }, { key = 12, name = "Class Style" }, { key = 3, name = "Arcane" },
    { key = 4, name = "Ember" }, { key = 5, name = "Astral" }, { key = 6, name = "Steel" },
    { key = 10, name = "Antique Map" }, { key = BLIZZARD, name = "Blizzard", note = "The game's own" },
    { key = FOREVER, name = "MSUF Forever" },
}
-- "Show on the minimap": the part whose list switch each chip is.
local CHIPS = {
    { "clock", "Clock" }, { "location", "Zone name" }, { "coordinates", "Coordinates" }, { "fps", "FPS" },
    { "latency", "Latency" }, { "durability", "Durability" }, { "weather", "Weather" }, { "calendar", "Calendar" },
    { "mail", "Mail" }, { "tracking", "Tracking" }, { "drawer", "Addon buttons" }, { "difficulty", "Difficulty" },
    { "queueStatus", "Queue" }, { "zoom", "Zoom buttons" },
}
-- The map shapes of its own after the Shape row's four (ShapeRow.lua; the Shapes page's dropdown too); a family sets
-- the map Square again. Like the Map shape setting, they show only while the Suite can shape the map (Minimap.lua).
local function CanShape() return not P.S.CanShapeMinimap or P.S.CanShapeMinimap() end
local MAP_SHAPES = { key = "shape",
    { name = "Circle", value = Suite.MinimapShape.CIRCLE, available = CanShape, width = 10, height = 10,
        picture = "Interface\\AddOns\\MSUF_Suite\\Media\\PressRound.tga" },
    { name = "Wide", value = Suite.MinimapShape.WIDE, available = CanShape, width = 16, height = 7,
        picture = "Interface\\Buttons\\WHITE8X8" } }
P.ShapeOwnShapes(ID, MAP_SHAPES)
-- The map's share of a card picture's height (room for a ring, a glow and the shadow around it).
local MAP_SHARE = 0.6

local function Module() return P.EditorRegistry.Module(ID) end
local function Scope() return P.EditorRegistry.Scope(Module()) or "all" end

------------------------------------------------------------------ values
local keys
local function Keys()
    if keys then return keys end
    keys = { P.catalog[ID].look.key }
    for key in pairs(P.catalog[ID].look.visualKeys) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

-- A style preset's values for every look key (the preset holds them all; the catalog default fills a gap).
local function PresetValues(index)
    local preset = P.catalog[ID].look.presets[index]
    if not preset then return nil end
    local rules, values = P.catalog[ID].rules, {}
    for _, key in ipairs(Keys()) do
        local value = preset[key]
        if value == nil then value = rules[key].default end
        values[key] = value
    end
    return values
end

local function Same(a, b)
    for key, value in pairs(a) do
        if b[key] ~= value then return false end
    end
    return true
end

-- The minimap look of the "MSUF Blizzard" setup preset, read once through the setup preset reader (the installer's:
-- decode, then the layout's symbol pair). nil when the presets cannot load (combat, addon missing) or the look is
-- one of the style presets.
local blizzard
local function BlizzardValues()
    if blizzard ~= nil then return blizzard or nil end
    local compact = Suite.Presets.Layout(BLIZZARD, "Module")
    local source = compact and Suite.ProfileIO.RawModule(compact, ID)
    if not source then return nil end
    local modules = { [ID] = Suite.CopyValue(source) }
    Suite.Presets.ApplyLayout(modules, { layout = BLIZZARD })
    local rules, values = P.catalog[ID].rules, {}
    for _, key in ipairs(Keys()) do
        local value = modules[ID][key]
        if type(value) ~= type(rules[key].default) then value = rules[key].default end
        values[key] = value
    end
    blizzard = values
    for index in pairs(P.catalog[ID].look.presets) do
        if Same(values, PresetValues(index)) then blizzard = false end
    end
    return blizzard or nil
end
Looks.BlizzardValues = BlizzardValues

local function Values(key)
    if key == BLIZZARD then return BlizzardValues() end
    if key == FOREVER and BlizzardValues() then return nil end
    return PresetValues(key)
end

------------------------------------------------------------------ pictures
-- One terrain sample for all pictures, read by the first picture after the page is built.
-- shortcut: a zone change shows in the pictures after the page is built again, read it on a Looks show if missed.
local terrain
local NONE = {}

-- Whether the saved settings a picture read when it was painted still hold.
local function Holds(read, saved)
    for key, value in pairs(read) do
        local now = saved[key]
        if (now == nil and NONE or now) ~= value then return false end
    end
    return true
end

-- A card picture: the preview's own map art in the card, painted with the card's values over the saved settings.
-- It paints again only when what it read changed: its values, the saved settings it read, its size (a clock
-- switch repaints none) or the Shapes page changed.
local function Paint(_, frame, values)
    local art = frame.minimapArt
    if not art then
        art = P.CreateMinimapPreviewArt(frame)
        art.map:EnableMouse(false)
        frame.minimapArt = art
    end
    if terrain == nil then
        art:RefreshTerrain()
        terrain = art.terrain or false
    end
    art.terrain = terrain or nil
    local saved = P.S.Config(ID)
    local scale = math.max(0.1, (frame:GetHeight() or 0) * MAP_SHARE / math.max(100, tonumber(saved.size) or 100))
    local last = frame.minimapPainted
    local Shape = Suite.Shape
    local shape = Shape.Family(ID) .. Shape.Size(ID) .. Shape.Lean(ID)
    if last and last.values == values and last.scale == scale and last.shape == shape and Holds(last.read, saved) then
        return
    end
    local read = {}
    frame.minimapPainted = { values = values, scale = scale, read = read, shape = shape }
    art:Paint(setmetatable({}, { __index = function(_, key)
        local value = values and values[key]
        if value == nil then
            value = saved[key]
            read[key] = value == nil and NONE or value
        end
        return value
    end }), scale)
end

------------------------------------------------------------------ chips
-- A switched-on setting that keeps the part's element hidden besides its own switch (Queue: "Hide queue status
-- eye"), as the list's switch names it (adapter.Blocker).
local function Hider(part)
    local key = Module().adapter.Blocker(nil, part)
    return type(key) == "string" and P.Get(ID, key) == true and key or nil
end

-- A chip shows what the map shows; on also clears what hides the element, one undo step.
local function Chip(entry)
    local partKey = entry[1]
    local function Part() return Module().registry.Part(partKey) end
    return { key = "chip." .. partKey, name = entry[2],
        available = function()
            local part = Part()
            return part ~= nil and Module().registry.HasScope(part.applies, Scope())
        end,
        get = function()
            local part = Part()
            return select(2, Module().rows.Presence(part, Scope())) == true and not Hider(part)
        end,
        set = function(on)
            local part = Part()
            local hider = on and Hider(part)
            if not hider then return Module().rows.SetPresence(part, Scope(), on == true) end
            return P.WithHistory(Tr("%s, %s"):format(Tr("Minimap"), Tr(entry[2])), "suite:minimap.look", function()
                if not select(2, Module().rows.Presence(part, Scope())) then Module().rows.SetPresence(part, Scope(), true) end
                return P.Set(ID, hider, false)
            end)
        end }
end

function Looks.Spec()
    local chips = {}
    for index, entry in ipairs(CHIPS) do chips[index] = Chip(entry) end
    return { id = ID, page = PAGE, scope = "Minimap", title = "Pick a look for the minimap",
        caption = "Shape, frame and colors. What it shows you choose below.", columns = 3, stone = true, minCardWidth = 160, cardHeight = 124,
        looks = CARDS, keys = Keys, values = Values, paint = Paint,
        rows = { { kind = "chips", title = "Show on the minimap", items = chips }, P.ShapeRow(ID) } }
end

------------------------------------------------------------------ tabs
local TAGS = {
    infoClock = { "Clock", "BOTTOM", "TOP", 0, 8 },
    infoLocation = { "Zone name", "TOP", "BOTTOM", 0, -8 },
    infoDifficulty = { "Difficulty", "LEFT", "RIGHT", 8, 0 }, difficulty = { "Difficulty", "LEFT", "RIGHT", 8, 0 },
    tracking = { "Tracking" }, calendar = { "Calendar" }, mail = { "Mail" },
    drawer = { "Addon buttons", "TOPRIGHT", "BOTTOMLEFT", -8, -6 },
}

function Looks.DrawerGrid(item, looks)
    local button = item.button
    if looks and not item.grid then
        item.grid = CreateFrame("Frame", nil, button)
        item.grid:SetAllPoints(button)
        for i = 0, 8 do
            local dot = item.grid:CreateTexture(nil, "ARTWORK")
            dot:SetColorTexture(1, 1, 1, 1)
            dot:SetSize(3, 3)
            dot:SetPoint("CENTER", item.grid, "CENTER", (i % 3 - 1) * 5, (math.floor(i / 3) - 1) * 5)
        end
    end
    if item.grid then item.grid:SetShown(looks == true) end
end

function Looks.BuildPreview(ui)
    local T = P.T
    ui.lookHint = T.Font(ui.body, "GameFontNormal", "Click something on the map to change it", T.colors.title, T.EditorRole("editorSection"))
    ui.lookHint:SetPoint("TOPLEFT", ui.body, "TOPLEFT", 12, 0)
    ui.lookHint:SetPoint("TOPRIGHT", ui.body, "TOPRIGHT", -12, 0)
    ui.lookHint:SetJustifyH("LEFT")
    ui.snap = P.PreviewSnap.Button(ui.body)
    ui.snap:SetPoint("BOTTOMRIGHT", ui.canvas, "BOTTOMRIGHT", -8, 8)
    ui.animate = T.Button(ui.body, "Animate", 84, 24)
    ui.animate:SetPoint("RIGHT", ui.snap, "LEFT", -6, 0)
    P.HM.SkipHistoryCheckpoint(ui.animate)
    ui.animate:SetScript("OnClick", function()
        if P.Combat() then return end
        ui.motionPaused = not ui.motionPaused
        ui.animate:SetActive(not ui.motionPaused)
        ui.tools.motion:Refresh()
    end)
    ui.animate:SetActive(true)
    ui.lookTags = {}
    for _, handle in ipairs(ui.handles) do
        local spec = TAGS[handle.previewKey]
        if spec then
            local tag = CreateFrame("Frame", nil, handle, "BackdropTemplate")
            T.ApplyBackdrop(tag, T.colors.panel, T.colors.borderSoft)
            local label = T.Font(tag, "GameFontHighlightSmall", spec[1], T.colors.text)
            label:SetPoint("CENTER")
            tag:SetSize(math.ceil(label:GetStringWidth()) + 12, 20)
            tag:SetPoint(spec[2] or "RIGHT", handle, spec[3] or "LEFT", spec[4] or -8, spec[5] or 0)
            ui.lookTags[handle.previewKey] = tag
        end
    end
    ui.SetLooks = function(on)
        if ui.looks == on then return end
        ui.looks = on
        ui.lookHint:SetShown(on)
        ui.animate:SetShown(on)
        for _, tag in pairs(ui.lookTags) do tag:SetShown(on) end
        ui.groupHelp:SetShown(not on)
        ui.selection:SetShown(not on)
        if on then
            ui.sample = "default"
            ui.kit:Release()
            ui.suspendedSelection, ui.state.selected = nil, nil
        else
            ui.suspendedSelection = ui.shell.inspectedKey
        end
        ui.toolbar:Refresh()
        ui.Place()
        ui.Fit()
    end
end

function Looks.Fit(ui, config)
    local room = math.min(ui.fitWidth * 0.58, ui.fitHeight * 0.72)
    return math.max(0.01, ui.art:FitZoom(ui, config, room, ui.fitWidth - 16, ui.fitHeight - 48))
end

local function TabState() return Suite.HostBridge.GetPersistentMenuState(P.M, TAB_STATE) end
-- The tab that shows: Looks on the first visit, afterwards the last one.
local function Current() return TabState().tab == EDITOR and EDITOR or LOOKS end
Looks.Current = Current
-- The tab this copy of the page shows now (EditorHomesList asks it: every home is on the Minimap tab).
function Looks.Tab(ui) return ui.minimapLooks and ui.minimapLooks.active and LOOKS or EDITOR end

local function Show(ui, tab)
    TabState().tab = tab
    if ui.minimapLooks then ui.minimapLooks:SetActive(tab == LOOKS) end
    if ui.minimapTabs then ui.minimapTabs:SetValue(tab) end
    ui.minimapPreview.SetLooks(tab == LOOKS)
    if ui.topActions then ui.topActions.resetMap:SetShown(tab == EDITOR) end
    if ui.refreshActions then ui.refreshActions() end
end
Looks.Show = Show

-- The compass, map overlay and waypoint arrow: Quality of Life's Travel features (map overlay and compass, and
-- navigation next to it). Menu.Open builds that page first when the menu has not shown it yet.
function Looks.OpenNavigation() return Suite.Menu.Open("suite_qualityOfLife", "navigationHUD") end

local function Choose(ui, tab)
    if tab ~= COMPASS then return Show(ui, tab) end
    Looks.OpenNavigation()
    -- That tab is another page: the mark stays on the tab this page shows.
    if ui.minimapTabs then ui.minimapTabs:SetValue(Looks.Tab(ui)) end
end

-- The tab row at the head's left edge (built with the head, before the editor's columns exist).
function Looks.Tabs(ctx, head, ui)
    local values = { { value = LOOKS, text = Tr("Looks") }, { value = EDITOR, text = Tr("Minimap") },
        { value = COMPASS, text = Tr("Compass and arrows") } }
    local bar = P.W.Segment(head, "", values, 420, { compact = true })
    bar:ClearAllPoints()
    bar:SetPoint("LEFT", head, "TOPLEFT", 16, -27)
    local pick = P.EditorNav.Tabs(ctx, Current, function(tab) Choose(ui, tab) end, values)
    P.M.BindSegment(ctx, bar, Current, pick, P.Meta(PAGE, ID, "view.tab", "ephemeral"))
    bar:SetValue(Current())
    ui.minimapTabs = bar
    return bar
end

-- The Looks tab on the built editor; it shows when it was the last tab, also when a cached copy of the page shows
-- again after another copy (a maximized window) chose a tab.
function Looks.Attach(ctx, ui)
    local model = ui.elementPanel.model
    local label = model.PresenceLabel
    function model.PresenceLabel(shell, def)
        local key = def.home.key
        if key == "map" or key == "art" or key == "border" then return "" end
        return label(shell, def)
    end
    local page = P.LookPage.AttachShell(ui, Looks.Spec())
    ui.minimapLooks = page
    terrain = nil
    P.M.TrackRefresh(ctx, function() page:Refresh() end)
    ui.body:HookScript("OnShow", function() Show(ui, Current()) end)
    Show(ui, Current())
    return page
end
