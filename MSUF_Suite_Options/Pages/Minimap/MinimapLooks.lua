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

-- Apply the installer's layout to a private copy of the bundled look, then hide duplicate styles.
local blizzard
local function BlizzardValues()
    if blizzard ~= nil then return blizzard or nil end
    local compact = Suite.Presets.Layout(BLIZZARD, "Module")
    local source = compact and P.LookPage.BlizzardModule(compact, ID)
    if not source then return nil end
    local modules = { [ID] = source }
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

local GRID_SPAN = 13 -- Two five-unit steps plus one three-unit dot.
function Looks.DrawerGrid(item, looks)
    local button = item.button
    if looks and not item.grid then
        item.grid = CreateFrame("Frame", nil, button)
        item.grid:SetAllPoints(button)
        button.previewDrawerGrid = item.grid
        for i = 0, 8 do
            local dot = item.grid:CreateTexture(nil, "ARTWORK")
            dot:SetColorTexture(1, 1, 1, 1)
            dot:SetSize(3, 3)
            dot:SetPoint("CENTER", item.grid, "CENTER", (i % 3 - 1) * 5, (math.floor(i / 3) - 1) * 5)
        end
    end
    if item.grid then item.grid:SetShown(looks == true) end
end

local function TagWidth(tag, mail)
    local label = tag.label
    local width = (label.GetUnboundedStringWidth or label.GetStringWidth)(label)
    local height = mail and label:GetStringHeight()
    if width > 0 and (not mail or height > 0) then
        if tag.pending then
            tag.probe:SetScript("OnSizeChanged", nil)
            tag.probe:ClearAllPoints()
            tag.pending = nil
        end
        return math.ceil(width) + 12, width, height
    end
    -- A cold FontString can still be empty at the first visible fit. Observe its size only until it resolves.
    if not tag.pending then
        tag.pending = true
        tag.probe = tag.probe or CreateFrame("Frame", nil, tag)
        tag.probe:SetAllPoints(label)
        tag.probe:SetScript("OnSizeChanged", tag.refresh)
    end
    return tag.natural, tag.inkWidth or 0, tag.inkHeight or 0
end

local function DrawerHeight(tag)
    return tag.wrap > 0 and math.max(20, math.ceil(tag.label:GetStringHeight()) + 4) or 20
end

local function BindTag(ui, tag, label)
    tag.label, tag.natural, tag.wrap = label, tag:GetWidth(), 0
    local drawer = tag == ui.lookTags.drawer
    if drawer then
        label:SetWordWrap(true)
        label:SetNonSpaceWrap(true)
    end
    tag.refresh = function()
        if P.Combat() or not ui.body:IsVisible() or not tag:IsVisible() then return end
        if not drawer then
            local _, w, h = TagWidth(tag, true)
            if w ~= tag.inkWidth or h ~= tag.inkHeight then Looks.LayoutDrawerTag(ui, true) end
            return
        end
        if TagWidth(tag) == tag.natural and DrawerHeight(tag) == tag:GetHeight() then return end
        if ui.state.autoFit then ui.Paint() else Looks.LayoutDrawerTag(ui) end
    end
    local track = P.T.TrackZoomTabLayout or P.T.TrackTabLayout
    if track then track(tag, tag.refresh) end
end

-- Read the painted grips and their captions once, in the same screen units as preview snapping.
local function AddRect(rects, n, frame, grid)
    local l, b, r, t = P.PreviewSnap.ScreenRect(frame)
    if not l then return n end
    if grid then
        -- The three dots span 5 + 5 + 3 even when the drawer button scales below that size.
        local dx, dy = math.max(0, grid - (r - l)) / 2, math.max(0, grid - (t - b)) / 2
        l, b, r, t = l - dx, b - dy, r + dx, t + dy
    end
    rects[n + 1], rects[n + 2], rects[n + 3], rects[n + 4] = l, b, r, t
    return n + 4
end

-- Return the first free top edge in either direction. Each move clears at least one more obstacle.
local function FreeTop(rects, n, left, right, top, bottom, height, gap, up)
    local y = up and bottom + gap + height or top - gap
    for _ = 1, n / 4 + 1 do
        local before = y
        for i = 1, n, 4 do
            if rects[i] < right and rects[i + 2] > left and rects[i + 1] < y and rects[i + 3] > y - height then
                y = up and rects[i + 3] + gap + height or rects[i + 1] - gap
            end
        end
        if y - height < bottom or y > top then return end
        if y == before then return y end
    end
end

-- Share one set of grips for both captions. Ring pickers cover the map interior too.
local function GripRects(ui, scale)
    local rects = ui.lookRects
    if rects.grips then return rects.grips end
    local n = rects.labels
    for _, handle in ipairs(ui.handles) do
        if handle ~= ui.map and not handle.previewMapRing then
            n = AddRect(rects, n, handle, handle.previewKey == "drawer" and GRID_SPAN * scale)
        end
    end
    n = AddRect(rects, n, ui.snap)
    rects.grips = AddRect(rects, n, ui.animate)
    return rects.grips
end

local function DrawerSlot(ui, width, height)
    local l, b, r, t = P.PreviewSnap.ScreenRect(ui.art.stage)
    if not l then return 0, -2 end
    local scale = (r - l) / ui.fitWidth
    local rects, n = ui.lookRects, GripRects(ui, scale)
    n = AddRect(rects, n, ui.map)
    if ui.rings then
        for _, ring in ipairs(ui.rings) do n = AddRect(rects, n, ring) end
    end
    if ui.lookTags.mail then n = AddRect(rects, n, ui.lookTags.mail) end
    local room = math.max(0, (ui.fitWidth - width) / 2 - 8)
    for i = 0, 2 do
        local x = i == 0 and 0 or i == 1 and -room or room
        local left = (l + r) / 2 + (x - width / 2) * scale
        local y = FreeTop(rects, n, left, left + width * scale, t, b + (ui.snap:GetHeight() + 8) * scale, height * scale, 2 * scale)
        if y then return x, (y - t) / scale end
        if room == 0 then break end
    end
    return 0, -2
end

local function Occupied(rects, n, l, b, r, t)
    for i = 1, n, 4 do
        if rects[i] < r and rects[i + 2] > l and rects[i + 1] < t and rects[i + 3] > b then return true end
    end
    return false
end

-- A tall grip can cut across all three columns. Only then try its sides and the other exposed edges.
local function SideSlot(rects, n, center, left, right, w, h, down, up, pad)
    local x, y, best
    for i = 1, n, 4 do
        for side = 1, 2 do
            local start = side == 1 and rects[i] - pad - w or rects[i + 2] + pad
            local distance = math.abs(start - center)
            if start >= left and start + w <= right and (not best or distance < best or distance == best and start < x) then
                if down and not Occupied(rects, n, start, down - h, start + w, down) then x, y, best = start, -8, distance
                elseif up and not Occupied(rects, n, start, up, start + w, up + h) then x, y, best = start, 8, distance end
            end
        end
    end
    return x, y
end

-- Test the original left anchor, independent of the last choice. The upper drawer caption is placed afterwards.
local function MailOffset(ui, tag)
    local button, drawer = tag:GetParent(), ui.lookTags.drawer
    local grid = drawer and drawer:GetParent().previewDrawerGrid
    if not grid then return end
    local gl, gb, gr, gt = P.PreviewSnap.ScreenRect(grid)
    if not gl then return end
    local l, b, r, t = P.PreviewSnap.ScreenRect(button)
    local scale = button:GetEffectiveScale()
    if not l or not Suite.Number(scale) or scale <= 0 then return end
    local w, h = tag:GetWidth() * scale, tag:GetHeight() * scale
    local gap, span = 8 * scale, GRID_SPAN * scale
    local x, y = l - gap - w / 2, (b + t) / 2
    local hit = math.abs(2 * x - gl - gr) < tag.inkWidth * scale + span and math.abs(2 * y - gb - gt) < tag.inkHeight * scale + span
    local rects = ui.lookRects
    local left, bottom, right, top = P.PreviewSnap.ScreenRect(ui.canvas)
    if not left or l >= right or r <= left or t <= bottom or b >= top then return end
    if w > right - left or h > top - bottom then return nil, nil, true end
    local safeLeft = not hit and x - w / 2 >= left and y - h / 2 >= bottom and y + h / 2 <= top
    if safeLeft and not Occupied(rects, rects.labels, x - w / 2, y - h / 2, x + w / 2, y + h / 2) then return end

    local n = GripRects(ui, scale)
    -- The player arrow is a texture on the map clip, not a kit handle.
    local ax, ay, aw, ah = ui.art.arrow:GetRect()
    if Suite.Number(ax) and Suite.Number(ay) and Suite.Number(aw) and Suite.Number(ah) then
        rects[n + 1], rects[n + 2], rects[n + 3], rects[n + 4] = ax * scale, ay * scale, (ax + aw) * scale, (ay + ah) * scale
        n = n + 4
    end
    local centerLeft, down, up = (l + r - w) / 2, b - gap, t + gap
    local below, above = down - h >= bottom, up + h <= top
    local bestX, bestY
    -- Prefer all immediate neighbours before jumping past grips. Compare vertical gaps across the three columns.
    for pass = 1, 2 do
        for i = 0, 2 do
            local start = i == 0 and centerLeft or i == 1 and l - gap - w or r + gap
            start = math.max(left, math.min(right - w, start))
            local dx = (start - centerLeft) / scale
            if pass == 1 then
                if below and not Occupied(rects, n, start, down - h, start + w, down) then return dx, -8 end
                if above and not Occupied(rects, n, start, up, start + w, up + h) then return dx, 8 end
            else
                local pad = 2 * scale
                local low = below and FreeTop(rects, n, start, start + w, down + pad, bottom, h, pad)
                local high = above and FreeTop(rects, n, start, start + w, top, up - pad, h, pad, true)
                local dy = low and low - b
                if high and (not dy or high - h - t < -dy) then dy = high - h - t end
                if dy and (not bestY or math.abs(dy) < math.abs(bestY)) then bestX, bestY = dx, dy end
            end
        end
    end
    if bestY then return bestX, bestY / scale end

    local pad = 2 * scale
    local start, dy = SideSlot(rects, n, centerLeft, left, right, w, h, below and down, above and up, pad)
    if start then return (start - centerLeft) / scale, dy end

    -- No clear slot. Keep the text visible and off the dots even if another obstacle cannot be cleared.
    if safeLeft then return nil, nil, true end
    local fallback = (math.max(left, math.min(right - w, centerLeft)) - centerLeft) / scale
    local low = math.min(down, (gb + gt - span) / 2 - pad)
    local high = math.max(up, (gb + gt + span) / 2 + pad)
    if low - h >= bottom then return fallback, (low - b) / scale, true end
    if high + h <= top then return fallback, (high - t) / scale, true end
    return nil, nil, true
end

local function LayoutMailTag(ui, deferred)
    local tag = ui.lookTags.mail
    local visible = tag and tag:IsVisible()
    if not visible and not deferred then return end
    local rects, n = ui.lookRects, 0
    for _, other in pairs(ui.lookTags) do
        if other ~= tag and other ~= deferred then n = AddRect(rects, n, other) end
    end
    rects.labels, rects.grips = n, nil
    if not visible then return end
    local width, textWidth, textHeight = TagWidth(tag, true)
    tag.inkWidth, tag.inkHeight = textWidth, textHeight
    local height = math.max(20, math.ceil(textHeight) + 4)
    local resized = tag.natural ~= width or tag:GetHeight() ~= height
    if resized then
        tag.natural = width
        tag:SetSize(width, height)
    end
    local x, y, noSpace
    if textWidth > 0 and textHeight > 0 then x, y, noSpace = MailOffset(ui, tag) end
    tag.noSpace = noSpace
    if tag.dx == x and tag.dy == y then return resized end
    tag.dx, tag.dy = x, y
    tag:ClearAllPoints()
    if not y then tag:SetPoint("RIGHT", tag:GetParent(), "LEFT", -8, 0)
    elseif y < 0 then tag:SetPoint("TOP", tag:GetParent(), "BOTTOM", x, y)
    else tag:SetPoint("BOTTOM", tag:GetParent(), "TOP", x, y) end
    return true
end

-- Place only after every grip has its current anchor. Pan then moves the entire stage without remeasuring.
function Looks.LayoutDrawerTag(ui, mailOnly)
    local tag = ui.lookTags.drawer
    if not tag or not tag:IsVisible() then return LayoutMailTag(ui) end
    local above = ui.state.autoFit and tag.above
    if not ui.state.autoFit then tag.natural = TagWidth(tag) end
    local width = above and math.min(tag.natural, ui.fitWidth - 16) or tag.natural
    local wrap = width < tag.natural and width - 12 or 0
    if wrap ~= tag.wrap then
        tag.wrap = wrap
        tag.label:SetWidth(wrap)
    end
    local height = DrawerHeight(tag)
    local resized = tag:GetWidth() ~= width or tag:GetHeight() ~= height
    if resized then tag:SetSize(width, height) end
    if not above then
        if tag.dx then
            local spec = TAGS.drawer
            tag.dx, tag.dy = nil, nil
            tag:ClearAllPoints()
            tag:SetPoint(spec[2], tag:GetParent(), spec[3], spec[4], spec[5])
        end
        return LayoutMailTag(ui)
    end
    local moved = LayoutMailTag(ui, tag)
    if mailOnly and not moved and not resized then return end
    local x, y = DrawerSlot(ui, width, height)
    if x == tag.dx and y == tag.dy then return end
    tag.dx, tag.dy = x, y
    tag:ClearAllPoints()
    tag:SetPoint("TOP", ui.art.stage, "TOP", x, y)
end

function Looks.BuildPreview(ui)
    ui.lookRects = {}
    for _, ring in ipairs(ui.rings or {}) do ring.previewMapRing = true end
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
            if handle.previewKey == "drawer" or handle.previewKey == "mail" then BindTag(ui, tag, label) end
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
    local roomX, roomY = ui.fitWidth - 16, ui.fitHeight - 48
    local zoom, left = ui.art:FitZoom(ui, config, room, roomX, roomY)
    local tag = ui.lookTags.drawer
    if tag and ui.state.autoFit then tag.above = false end
    if left and tag and tag:IsShown() and roomX > 12 and roomY > 0 then
        local width = TagWidth(tag)
        local available = roomX / 2 + TAGS.drawer[4] - width
        -- Keep the side anchor unless fitting this caption would crowd out the intended map.
        local above = available + left * zoom < 0 and available < room / 2
        if ui.state.autoFit then tag.above, tag.natural = above, width end
        if not above and left < 0 then zoom = math.min(zoom, available / -left) end
    end
    return math.max(0.01, zoom)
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
