local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
-- The live scene of the setup. A preset is read and prepared once per visible
-- session; a repaint happens only when what the scene shows has changed.
local Preview = {}
Suite.InstallerPreview = Preview
local WHITE = "Interface\\Buttons\\WHITE8X8"
local max, min = math.max, math.min
local Text, A = Suite.Text, Suite.InstallerAppearance
local ICONS = { "Interface\\Icons\\Spell_Holy_WordFortitude", "Interface\\Icons\\Spell_Holy_Renew",
    "Interface\\Icons\\Spell_Frost_FrostNova", "Interface\\Icons\\Spell_Nature_Lightning" }
local TAG_HEIGHT, NONE = 22, {}
local FRAME_FOCUS = { "player", "party", "party1", "party2", "party3", "party4" }

local function Texture(parent, layer)
    local texture = PixelLayoutRegion(parent:CreateTexture(nil, layer or "ARTWORK"))
    texture:SetTexture(WHITE)
    return texture
end

-- The name of an element sits on the element itself, below it where the scene ends.
local function PlaceTag(panel, region, text)
    local tag = panel.tag
    tag:SetShown(region ~= false)
    if not region then return end
    panel.info:SetText(text)
    tag:SetWidth(max(40, min(320, (panel.info:GetUnboundedStringWidth() or 0) + 16)))
    tag:ClearAllPoints()
    if region.top >= TAG_HEIGHT then tag:SetPoint("BOTTOMLEFT", region, "TOPLEFT", 0, 0)
    else tag:SetPoint("TOPLEFT", region, "BOTTOMLEFT", 0, 0) end
end

local function ShowSelection(panel)
    local region = panel.selectedRegion
    panel.mark:SetShown(region ~= false)
    if region then panel.mark:SetAllPoints(region) end
    PlaceTag(panel, region, panel.selectionText)
end

local function Hover(frame, entered)
    if entered then PlaceTag(frame.panel, frame, Text(frame.label))
    else ShowSelection(frame.panel) end
end

local function Region(canvas, interactive)
    local frame = PixelLayoutRegion(CreateFrame("Button", nil, canvas))
    frame:EnableMouse(true)
    local hover = Texture(frame, "HIGHLIGHT")
    hover:SetAllPoints(frame)
    hover:SetColorTexture(1, 1, 1, .24)
    frame:SetScript("OnEnter", function() Hover(frame, true) end)
    frame:SetScript("OnLeave", function() Hover(frame, false) end)
    frame:SetScript("OnClick", function()
        if frame.panel.navigate then frame.panel.navigate(frame.module) end
    end)
    if interactive then return frame end
    frame.edge = Texture(frame, "BACKGROUND")
    frame.edge:SetAllPoints(frame)
    frame.shaped, frame.panelBack, frame.panelShape, frame.zoomName = false, false, false, false
    frame.fill = Texture(frame)
    frame.fill:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    frame.fill:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    frame.details = {}
    for index = 1, 12 do frame.details[index] = Texture(frame, "OVERLAY") end
    return frame
end

local function Tint(region, hex, alpha)
    region:SetVertexColor(Suite.RGB(hex or "e6ecf2"))
    region:SetAlpha(alpha or 1)
end

local function GridCell(texture, region, item, index, width, height, color)
    local sx, sy = width / item.width, height / item.height
    local column, row = (index - 1) % item.columns, math.floor((index - 1) / item.columns)
    texture:SetTexture(item.barMask or WHITE)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetSize(max(1, item.cellWidth * sx), max(1, item.cellHeight * sy))
    texture:SetPoint("TOPLEFT", region, "TOPLEFT",
        column * (item.cellWidth + item.gap) * sx, -row * (item.cellHeight + item.gap) * sy)
    Tint(texture, item.fillColor or color)
end

-- The printed artwork extends past the bar. Keep its extra area out of
-- the interactive region, just as on the unit frame in game.
local function FramePlate(region, item, width, height)
    local c, plate = item.config, region.details[1]
    local sx, sy = width / item.width, height / item.height
    plate:ClearAllPoints()
    plate:SetPoint("CENTER", region, "CENTER", c.texLayerOffsetX * sx, c.texLayerOffsetY * sy)
    plate:SetSize(c.texLayerWidth * sx, c.texLayerHeight * sy)
    plate:SetTexture(item.plate)
    plate:SetTexCoord(c.texLayerMirrorH and 1 or 0, c.texLayerMirrorH and 0 or 1, 0, 1)
    Tint(plate, "ffffff")
    plate:Show()
    if c.showPower and c.powerBarHeight then
        local stripe = region.details[2]
        stripe:ClearAllPoints()
        stripe:SetPoint("BOTTOM", region, "BOTTOM", 0, 0)
        stripe:SetSize(width - 1, max(1, c.powerBarHeight * sy - .5))
        stripe:SetTexture(WHITE)
        stripe:SetTexCoord(0, 1, 0, 1)
        Tint(stripe, "4ba9ea")
        stripe:Show()
    end
end

local function Panel(region, item)
    local key, c = item.panelKey, item.config
    local back = region.panelBack
    if not key then
        if back then back:Hide() end
        return
    end
    if not back then
        back = Texture(region, "BACKGROUND")
        region.panelBack = back
    end
    local sx, sy = region:GetWidth() / item.width, region:GetHeight() / item.height
    local r, g, b = Suite.RGB(c[key .. "BackgroundColor"])
    back:ClearAllPoints()
    back:SetPoint("CENTER", region, "CENTER", c[key .. "BackgroundX"] * sx, c[key .. "BackgroundY"] * sy)
    back:SetSize(region:GetWidth() + 2 * c[key .. "BackgroundPaddingX"] * sx,
        region:GetHeight() + 2 * c[key .. "BackgroundPaddingY"] * sy)
    region.panelShape = Suite.Skin.PaintBarFill(back, c[key .. "BackgroundShape"] or 1, region.panelShape,
        r, g, b, c[key .. "BackgroundAlpha"] / 100)
    back:Show()
end

local function PowerStripe(region, item, width, height)
    local stripe = region.details[1]
    stripe:ClearAllPoints()
    stripe:SetPoint("BOTTOM", region, "BOTTOM", 0, 0)
    stripe:SetSize(width, max(1, item.config.powerBarHeight * height / item.height))
    stripe:SetTexture(WHITE)
    stripe:SetTexCoord(0, 1, 0, 1)
    Tint(stripe, item.powerStripe)
    stripe:Show()
end

local function Details(region, item, color)
    local icons, grid = item.kind == "icons", item.kind == "grid"
    local rows = grid and item.count
        or item.kind == "meter" and 5 or item.kind == "list" and 8 or icons and (item.count or 12) or 0
    for index = #region.details + 1, rows do region.details[index] = Texture(region, "OVERLAY") end
    local width, height = region:GetWidth(), region:GetHeight()
    for index, texture in ipairs(region.details) do
        texture:SetShown(index <= rows)
        if index <= rows then
            texture:ClearAllPoints()
            if grid then
                GridCell(texture, region, item, index, width, height, color)
            elseif icons then
                local columns, lines = item.columns or rows, item.rows or 1
                local cellW, cellH = width / columns, height / lines
                local iconWidth = item.iconWidth and item.iconWidth * width / item.width or min(cellW, cellH)
                local iconHeight = item.iconHeight and item.iconHeight * height / item.height or min(cellW, cellH)
                local stepX = item.iconWidth and (item.iconWidth + item.gap) * width / item.width or cellW
                local stepY = item.iconHeight and (item.iconHeight + item.gap) * height / item.height or cellH
                iconWidth, iconHeight = max(1, iconWidth - 1), max(1, iconHeight - 1)
                local x, y = .06, .06
                if iconWidth > iconHeight then
                    y = .5 - .88 * iconHeight / iconWidth / 2
                elseif iconHeight > iconWidth then
                    x = .5 - .88 * iconWidth / iconHeight / 2
                end
                texture:SetTexture(ICONS[(index - 1) % #ICONS + 1])
                texture:SetSize(iconWidth, iconHeight)
                texture:SetTexCoord(x, 1 - x, y, 1 - y)
                texture:SetPoint("TOPLEFT", region, "TOPLEFT", ((index - 1) % columns) * stepX,
                    -math.floor((index - 1) / columns) * stepY)
                texture:SetVertexColor(1, 1, 1, 1)
                texture:SetAlpha(1)
            else
                texture:SetTexture(WHITE)
                texture:SetTexCoord(0, 1, 0, 1)
                texture:SetSize(max(1, width * (1 - (index - 1) * .07) - 4), max(1, height / (rows + 2) - 1))
                texture:SetPoint("TOPLEFT", region, "TOPLEFT", 2, -2 - (index - 1) * height / (rows + 1))
                Tint(texture, color, .8)
            end
        end
    end
    if item.plate then FramePlate(region, item, width, height) end
    if item.powerStripe then PowerStripe(region, item, width, height) end
    if item.compassArt then
        local trim = region.details[1]
        trim:ClearAllPoints()
        trim:SetPoint("BOTTOMLEFT", region, "BOTTOMLEFT", 0, -height * 2 / 34)
        trim:SetSize(width, height * 16 / 34)
        trim:SetTexture(item.compassArt)
        trim:SetTexCoord(0, 1, 0, 1)
        trim:SetVertexColor(1, 1, 1, 1)
        trim:SetAlpha(1)
        trim:Show()
    end
    if item.artwork then
        local art = region.details[1]
        art:ClearAllPoints()
        art:SetAllPoints(region.fill)
        art:SetTexture(item.artwork)
        art:SetTexCoord(0, 1, 0, 1)
        art:SetVertexColor(1, 1, 1, 1)
        art:SetAlpha(1)
        art:Show()
    end
end

local function Body(region, item, color, background, border)
    if item.panelKey or region.panelBack then Panel(region, item) end
    local visible = item.kind ~= "grid" and not item.compassArt and not item.plateLabel and not item.panelKey
    local shaped = item.barEdge ~= nil
    region.edge:SetShown(visible)
    region.fill:SetShown(visible)
    if not visible then return end
    if region.shaped ~= shaped then
        region.shaped = shaped
        region.fill:ClearAllPoints()
        if shaped then
            region.fill:SetAllPoints(region)
            region.edge:SetDrawLayer("OVERLAY", 1)
        else
            region.fill:SetPoint("TOPLEFT", region, "TOPLEFT", 1, -1)
            region.fill:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", -1, 1)
            region.edge:SetDrawLayer("BACKGROUND")
        end
    end
    Tint(region.edge, border)
    Tint(region.fill, item.fillColor or ((item.kind == "bar" or item.kind == "resource") and color or background))
    region.edge:SetTexture(item.barEdge or WHITE)
    region.fill:SetTexture(item.barMask or (item.kind == "map" and "Interface\\Minimap\\UI-Minimap-Background") or WHITE)
end

-- Label one member of each stack. Keep the small layout and icons clear.
local NAMED = { player = true, target = true, pet = true, focus = true, boss = true,
    party = true, party1 = true, raid = true, minimap = true, chat = true }
local function ZoomName(region, item, zoom)
    local label = region.zoomName
    if not zoom or not NAMED[item.key] or region:GetWidth() < 68 or region:GetHeight() < 20 then
        if label then label:Hide() end
        return
    end
    if not label then
        label = PixelLayoutRegion(region:CreateFontString(nil, "OVERLAY", "GameFontHighlight", 4))
        region.zoomName = label
        label:SetPoint("CENTER")
        label:SetWordWrap(false)
        label:SetShadowColor(0, 0, 0, 1)
        label:SetShadowOffset(1, -1)
    end
    label:SetWidth(region:GetWidth() - 6)
    label:SetText(Text(item.label))
    label:Show()
end

-- One axis of the scene on the stage: centered while it fits, else around a point and never past its ends.
local function Along(room, size, point)
    if size <= room or not point then return (room - size) / 2 end
    return max(room - size, min(0, room / 2 - point))
end

-- Colors are chosen for the player and the group: bring those close enough to read.
local function Near(scene, w, h, whole)
    local left, top, right, bottom
    for _, key in ipairs(FRAME_FOCUS) do
        local item = scene[key]
        if item then
            left, top = min(left or item.x, item.x), min(top or item.y, item.y)
            right, bottom = max(right or 0, item.x + item.width), max(bottom or 0, item.y + item.height)
        end
    end
    local scale = left and max(whole, min(w / (right - left + 120), h / (bottom - top + 120), whole * 2.4)) or whole
    return scale, Along(w, scene.width * scale, left and (left + right) / 2 * scale),
        Along(h, scene.height * scale, left and (top + bottom) / 2 * scale)
end

-- The canvas and its pooled buttons move together. Reproject the original
-- scene, so a two-pixel minimum on the thumbnail never inflates a hit area.
local function Draw(panel, zoom)
    local scene, meter = panel.layoutScene, panel.meter
    local color, background, border = meter.barColor or "e6ecf2", meter.bgColor or "101010", meter.borderColor or "575b58"
    local w, h = panel:GetWidth(), panel:GetHeight()
    if zoom then w, h = max(1, zoom:GetWidth() - 28), max(1, zoom:GetHeight() - 58) end
    local scale = min(w / scene.width, h / scene.height)
    local x, y = (w - scene.width * scale) / 2, (h - scene.height * scale) / 2
    if zoom then x, y = x + 14, y + 44
    elseif panel.near then scale, x, y = Near(scene, w, h, scale) end
    panel.canvas:SetSize(scene.width * scale, scene.height * scale)
    panel.canvas:ClearAllPoints()
    panel.canvas:SetPoint("TOPLEFT", zoom or panel, "TOPLEFT", x, -y)
    panel.selectedRegion = false
    local interactive = panel.window.setupPreview
    if interactive then
        if not panel.canvas:IsVisible() then return end
        local ready = interactive.Render(panel.canvas, panel.draft, scene, panel.refit)
        panel.unavailable:SetShown(not ready)
        if not ready then
            panel.kit:ReleaseAll("region", 1)
            return
        end
    end
    local above = panel.canvas:GetFrameLevel() + 120
    for index, item in ipairs(scene) do
        local region = panel.kit:Acquire("region", index)
        region.panel, region.label, region.module, region.top = panel, item.label, item.module, item.y * scale + y
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", panel.canvas, "TOPLEFT", item.x * scale, -item.y * scale)
        region:SetSize(max(2, item.width * scale), max(2, item.height * scale))
        if panel.marking and item.module == panel.selectedModule and not panel.selectedRegion then panel.selectedRegion = region end
        if interactive then
            -- Hit targets stay above the shared scene, including in the enlarged view.
            region:SetFrameLevel(above)
        else
            Body(region, item, color, background, panel.selectedModule == item.module and color or border)
            Details(region, item, color)
            if zoom or region.zoomName then ZoomName(region, item, zoom) end
        end
    end
    panel.kit:ReleaseAll("region", #scene + 1)
    panel.mark:SetFrameLevel(above + 1)
    panel.tag:SetFrameLevel(above + 2)
    ShowSelection(panel)
end

local function DockCanvas(panel, parent)
    local canvas = panel.canvas
    canvas:ClearAllPoints()
    canvas:SetParent(parent)
    local level = parent:GetFrameLevel() + 1
    if canvas:GetFrameLevel() ~= level then canvas:SetFrameLevel(level) end
    for _, button in ipairs(panel.kit:List("region")) do
        if button:GetFrameLevel() ~= level + 1 then button:SetFrameLevel(level + 1) end
    end
end

local function BuildZoom(panel)
    local zoom = PixelLayoutRegion(CreateFrame("Frame", nil, panel.window))
    panel.zoom = zoom
    zoom:Hide()
    zoom:SetPoint("CENTER", UIParent, "CENTER")
    zoom:SetFrameLevel(panel.window:GetFrameLevel() + 200)
    zoom:EnableMouse(true)
    local shade = Texture(zoom, "BACKGROUND")
    shade:SetAllPoints(zoom)
    shade:SetColorTexture(A.RGB("inset"))
    zoom.info = A.Text(zoom, 15, 16, 12, 1, 24)
    local function Close() zoom:Hide() end
    zoom.close = A.Action(zoom, 0, 0, 116, 30, Text("Close"), Close)
    zoom.close:ClearAllPoints()
    zoom.close:SetPoint("TOPRIGHT", zoom, "TOPRIGHT", -14, -7)
    zoom:SetScript("OnHide", function()
        if Suite.InCombat() then
            panel.dockOwed = true
            return
        end
        panel.dockOwed = false
        DockCanvas(panel, panel)
        if panel.layoutScene then Draw(panel) end
    end)
    Suite.PreviewKit.Handles(panel.kit, { owner = zoom, escape = Close })
    Suite.Client.AttachControllerWindow(zoom)
    return zoom
end

local function FitZoom(panel, zoom)
    zoom:SetScale(1 / panel.window:GetScale())
    zoom:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
    zoom.info:SetWidth(max(1, zoom:GetWidth() - 160))
end

local function Enlarge(panel)
    if Suite.InCombat() or not panel.layoutScene or not panel.canvas:IsShown() then return end
    local zoom = panel.zoom or BuildZoom(panel)
    FitZoom(panel, zoom)
    -- Only the later steps have modules to choose; a preset in the gallery or a profile is just looked at.
    zoom.info:SetText(not panel.browse and panel.layoutScene.layout and Text("Click an element to choose its module.") or "")
    zoom:SetPropagateKeyboardInput(true)
    DockCanvas(panel, zoom)
    Draw(panel, zoom)
    zoom:Show()
    Suite.Client.ResumeControllerWindow(zoom)
end

-- The whole screen: a preset is tried on there, any later step only looks closer.
function Preview.FullScreen(window, layout)
    local panel = window.layoutPreview
    if window.setupPreview and panel.browse then return Preview.TryLayout(window, layout) end
    -- A preset still being read is read to its end now: its picture would close the large one again.
    if panel.loading then
        panel.known[layout] = true
        Suite.Installer.Refresh()
    end
    Enlarge(panel)
end

local function ClearScene(panel)
    panel.source, panel.key, panel.layoutScene, panel.meter, panel.draft, panel.selectedRegion = false, false, false, false, false, false
    if panel.zoom then panel.zoom:Hide() end
end

-- Normalizing the frames is the slow half of a preset: once per source, before any
-- fitting, so scaling back never compounds offsets. Colors go on a copy of it.
-- Weak: the frames of an imported text go with the text.
local BASES = { __mode = "k" }
local function NewBases() return setmetatable({}, BASES) end
local function Base(panel, frames)
    local renderer = panel.window.setupPreview
    if not (renderer and frames and (frames.player or frames.target or frames.focus)) then return end
    local base = panel.bases[frames]
    if base == nil then
        base = renderer.Prepare(frames) or false
        panel.bases[frames] = base
    end
    return base or nil
end

-- Both sizes and the fitting room use the exact same staged options, including
-- module overrides, per-preset fitting, frame colors and the pending UI scale.
local function Source(panel, layout, options)
    if options and options.keepFrames then return Suite.HostBridge.CurrentFramePreview() end
    return panel.frames(layout)
end

local function Stage(panel, layout)
    local profile, overrides, options = panel.profile(layout)
    local frames = Source(panel, layout, options)
    local base = Base(panel, frames)
    local painted = Suite.InstallerFrameColors.Preview(base or frames)
    return { profile = profile, overrides = overrides, options = options, frames = painted, ready = base ~= nil }
end

local function Viewport(options)
    local viewport = Suite.InstallerPreviewModel.Viewport(options)
    if options then viewport.look, viewport.useRaidEssentials = options.look, options.useRaidEssentials end
    return viewport
end

local function Project(panel, layout, source, viewport)
    source = source or Stage(panel, layout)
    viewport = viewport or Viewport(source.options)
    local scene, fitted, modules = Suite.InstallerPreviewModel.Build(source.profile, source.frames,
        layout, source.overrides, viewport)
    local samples = Suite.Presets.samples
    if samples and source.ready and source.profile then
        samples.Attach(scene, source.profile, source.overrides, panel.window.moduleRows, nil, modules)
    end
    return source.ready and fitted, scene, source.profile, source.overrides, source.options, viewport, source.frames
end

function Preview.TryLayout(window, layout)
    if Suite.InCombat() or not window:IsVisible() then return end
    local panel = window.layoutPreview
    local choices = {}
    for i, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        choices[i] = { key = entry[1], value = entry[1], label = Text(entry[2]) }
    end
    local function Restore()
        panel.key = false
        Suite.Installer.Refresh()
    end
    -- A preset still being read would draw the small preview and so close the large one.
    panel.loading = false
    panel.still:Hide()
    window.setupPreview.Open(choices, layout, true, function(item)
        return Project(panel, item.key)
    end, function(item)
        panel.key = false
        window.chooseLayout(item.key)
    end, Restore, window)
end

local function BuildMarks(panel)
    local canvas = panel.canvas
    panel.mark = CreateFrame("Frame", nil, canvas)
    panel.mark:EnableMouse(false)
    for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 2 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 2 },
        { "TOPLEFT", "BOTTOMLEFT", 2, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 2, 0 } }) do
        local edge = Texture(panel.mark, "OVERLAY")
        edge:SetPoint(side[1], panel.mark, side[1], 0, 0)
        edge:SetPoint(side[2], panel.mark, side[2], 0, 0)
        if side[3] > 0 then edge:SetWidth(side[3]) else edge:SetHeight(side[4]) end
        edge:SetColorTexture(A.RGB("accent"))
    end
    panel.mark:Hide()
    panel.tag = CreateFrame("Frame", nil, canvas)
    panel.tag:SetSize(40, TAG_HEIGHT)
    panel.tag:SetClampedToScreen(true)
    A.Fill(panel.tag, 0, 0, 40, TAG_HEIGHT, "dim"):SetAllPoints(panel.tag)
    panel.info = A.Text(panel.tag, 13, 8, 0, 320, TAG_HEIGHT, "onAccent")
    panel.info:SetJustifyV("MIDDLE")
    panel.info:SetWordWrap(false)
    panel.tag:Hide()
end

-- profile(layout, preload) reads only the factory during preload. Staging also requests choices and options.
-- frames(layout) supplies the preset's MSUF frames. navigate(module) handles a click in the scene.
function Preview.Build(window, profile, options, frames, navigate)
    window.setupPreview = rawget(window, "setupPreview") or false
    local panel = PixelLayoutRegion(CreateFrame("Frame", nil, window))
    panel:SetClipsChildren(true)
    local ground = Texture(panel, "BACKGROUND")
    ground:SetAllPoints(panel)
    ground:SetColorTexture(A.RGB("inset"))
    panel.canvas = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
    panel.canvas.setupWindow = window
    panel.canvas:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    panel.canvas:SetSize(A.STAGE_WIDTH, A.STAGE_HEIGHT)
    panel.kit = Suite.PreviewKit.NewHost(nil, { frame = panel,
        pools = { region = function() return Region(panel.canvas, window.setupPreview) end } })
    panel.regions = panel.kit:List("region")
    BuildMarks(panel)
    -- The preset's own picture stands in while a preset is read for the first time.
    panel.still = CreateFrame("Frame", nil, panel)
    panel.still:SetAllPoints(panel)
    panel.still.art = PixelLayoutRegion(panel.still:CreateTexture(nil, "ARTWORK"))
    panel.still.art:SetAllPoints(panel.still)
    panel.still:Hide()
    panel.note = A.Text(panel, 12, 8, 6, 500, 32, "soft")
    panel.window, panel.selectionText, panel.bases, panel.known = window, "", NewBases(), {}
    panel.zoom, panel.near, panel.browse, panel.marking, panel.dockOwed = false, false, false, false, false
    panel.layoutScene, panel.meter, panel.draft, panel.source, panel.key = false, false, false, false, false
    panel.selectedRegion, panel.selectedModule, panel.loading = false, false, false
    if window.setupPreview then
        panel.unavailable = A.Text(panel, 14, 24, 24, 400, 44, "soft")
        panel.unavailable:SetText(Text("MSUF frame preview unavailable"))
        panel.unavailable:Hide()
        panel.canvas:SetScript("OnShow", function()
            if panel.layoutScene and not Suite.InCombat() then
                local zoom = panel.zoom
                Draw(panel, zoom and panel.canvas:GetParent() == zoom and zoom)
            end
        end)
    end
    panel.navigate, panel.profile, panel.options, panel.frames = navigate, profile, options, frames
    window.layoutPreview = panel
    panel.refit = function()
        -- A late viewer callback must leave zoom and any pending card selection intact.
        if not panel.loading and panel:IsVisible() and panel.source and not Suite.InCombat() then
            Suite.Installer.ScreenChanged(window)
        end
    end
    panel:Hide()
    return panel
end

function Preview.Close(window)
    local panel = window.layoutPreview
    ClearScene(panel)
    panel.bases, panel.known, panel.loading = NewBases(), {}, false
    panel.still:Hide()
end

-- Everything the picture depends on. The tables are the session's own caches, so
-- the same table always means the same content.
local function Key(panel, layout, source, viewport)
    local options = source.options or NONE
    local parts = { tostring(layout), tostring(source.profile), tostring(source.frames), tostring(viewport.width),
        tostring(viewport.height), tostring(options.keepFrames), tostring(options.look), tostring(options.useRaidEssentials),
        tostring(panel.near), panel.marking and tostring(panel.selectedModule) or "", tostring(panel:GetWidth()) }
    for _, row in ipairs(panel.window.moduleRows) do
        local override = source.overrides and source.overrides[row.id]
        if override ~= nil then parts[#parts + 1] = row.id .. tostring(override) end
    end
    return table.concat(parts, ";")
end

local function Describe(panel, source)
    local id = panel.selectedModule
    local spec = id and Suite.SuiteCatalog[id]
    local enabled = spec and source.profile and Suite.InstallerModules.Enabled(source.profile, id, source.overrides)
    panel.selectionText = spec and Text("%s - %s"):format(Text(spec.title), enabled and Text("On") or Text("Off")) or ""
end

-- The gallery shows the scene beside the other presets; every later step gives it the stage.
local function Place(panel, options)
    local gallery = options and options.layoutStep
    panel:ClearAllPoints()
    if gallery then
        local choices = Suite.InstallerGallery
        panel:SetPoint("TOPLEFT", panel.window, "TOPLEFT", choices.PreviewX, -choices.PreviewY)
        panel:SetSize(choices.PreviewWidth, choices.PreviewWidth * 9 / 16)
    else
        panel:SetPoint("TOPLEFT", panel.window, "TOPLEFT", A.RAIL, -A.HEAD)
        panel:SetSize(A.STAGE_WIDTH - 1, A.STAGE_HEIGHT)
    end
    panel.near = options and options.near == true or false
    panel.browse = gallery == true
    panel.marking = options and options.modulesStep == true or false
end

-- A preset seen for the first time: its picture at once, then one part per screen
-- frame - modules, frames, the prepared copy - and the scene. The last click wins.
local function Load(panel, layout, options)
    local job, frames = {}, nil
    panel.loading = job
    Suite.InstallerGallery.Picture(panel.still.art, layout)
    panel.still:SetFrameLevel(panel.canvas:GetFrameLevel() + 130)
    panel.still:Show()
    local steps = {
        function() panel.profile(layout, true) end,
        function() frames = Source(panel, layout, options) end,
        function() Base(panel, frames) end,
        function()
            panel.known[layout] = true
            Suite.Installer.Refresh()
        end,
    }
    local function Step()
        if panel.loading ~= job or not panel.window:IsShown() or Suite.InCombat() then return end
        table.remove(steps, 1)()
        if steps[1] then C_Timer.After(0, Step) end
    end
    C_Timer.After(0, Step)
end

local function Present(panel, layout, source, viewport, zoom)
    local key = Key(panel, layout, source, viewport)
    panel.source, panel.viewport = source, viewport
    if key == panel.key then
        if zoom then Draw(panel, zoom) end
        return
    end
    local draft, scene, profile = Project(panel, layout, source, viewport)
    panel.layoutScene, panel.draft = scene, draft or false
    panel.meter = profile and profile.suite and profile.suite.modules.damageMeter or {}
    Draw(panel, zoom)
    panel.key = panel.canvas:IsVisible() and key or false
    panel.note:SetText(scene.externalFrames and Text("Externally anchored frames are not shown. Icons use sample values.") or "")
end

function Preview.Resize(panel)
    -- Page navigation can already have drawn a different screen without a resize event.
    local old, view = panel.viewport, Viewport(panel.source.options)
    if old.width == view.width and old.height == view.height and old.scale == view.scale
        and old.physicalWidth == view.physicalWidth and old.physicalHeight == view.physicalHeight
        and old.currentScale == view.currentScale then return false end
    local zoom = panel.zoom and panel.zoom:IsShown() and panel.zoom
    if zoom then FitZoom(panel, zoom) end
    Present(panel, panel.layoutScene.layout, panel.source, view, zoom)
    return true
end

function Preview.Show(window, shown, layout, source)
    local panel = window.layoutPreview
    if not panel then return end
    if panel.zoom then panel.zoom:Hide() end
    if panel.dockOwed and not Suite.InCombat() then
        panel.dockOwed = false
        DockCanvas(panel, panel)
    end
    panel.loading = false
    panel.still:Hide()
    if not shown then
        ClearScene(panel)
        panel:Hide()
        return
    end
    local options = source and source.options or panel.options()
    Place(panel, options)
    panel:Show()
    if not source and not panel.known[layout] then return Load(panel, layout, options) end
    source = source or Stage(panel, layout)
    Describe(panel, source)
    Present(panel, layout, source, Viewport(source.options))
end

-- A saved or imported profile as it is, without a preset's fitting or the staged choices.
function Preview.ShowProfile(window, profile, frames)
    local panel = window.layoutPreview
    local options = { keepFrames = true }
    local base = Base(panel, frames)
    Preview.Show(window, true, nil, { profile = profile or { suite = { modules = {} } }, overrides = NONE, options = options,
        frames = base or frames, ready = base ~= nil })
end
