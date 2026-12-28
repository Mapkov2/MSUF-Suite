local _, Suite = ...
local PixelLayoutRegion = Suite.PixelLayoutRegion or function(region) return region end
local Preview = {}
Suite.InstallerPreview = Preview
local WHITE = "Interface\\Buttons\\WHITE8X8"
local max, min = math.max, math.min
local Text, Appearance = Suite.Text, Suite.InstallerAppearance
local ICONS = { "Interface\\Icons\\Spell_Holy_WordFortitude", "Interface\\Icons\\Spell_Holy_Renew",
    "Interface\\Icons\\Spell_Frost_FrostNova", "Interface\\Icons\\Spell_Nature_Lightning" }

local function Texture(parent, layer)
    local texture = PixelLayoutRegion(parent:CreateTexture(nil, layer or "ARTWORK"))
    texture:SetTexture(WHITE)
    return texture
end

local function Hover(frame, entered)
    local panel = frame.panel
    local info = panel.zoom and panel.zoom:IsShown() and panel.zoom.info or panel.info
    info:SetText(entered and Text(frame.label) or panel.selectionText)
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
        local panel = frame.panel
        panel.selectedModule = frame.module
        if panel.navigate then panel.navigate(frame.module) end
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

-- The canvas and its pooled buttons move together. Reproject the original
-- scene, so a two-pixel minimum on the thumbnail never inflates a hit area.
local function Draw(panel, zoom)
    local scene, meter = panel.layoutScene, panel.meter
    local color, background, border = meter.barColor or "e6ecf2", meter.bgColor or "101010", meter.borderColor or "575b58"
    local w, h = 312, 175.5
    if zoom then w, h = max(1, zoom:GetWidth() - 28), max(1, zoom:GetHeight() - 58) end
    local scale = min(w / scene.width, h / scene.height)
    local width, height = scene.width * scale, scene.height * scale
    panel.canvas:SetSize(width, height)
    panel.canvas:ClearAllPoints()
    panel.canvas:SetPoint("TOPLEFT", zoom or panel, "TOPLEFT", 14 + (w - width) / 2, -44 - (h - height) / 2)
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
    for index, item in ipairs(scene) do
        local region = panel.kit:Acquire("region", index)
        region.panel, region.label, region.module = panel, item.label, item.module
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", panel.canvas, "TOPLEFT", item.x * scale, -item.y * scale)
        region:SetSize(max(2, item.width * scale), max(2, item.height * scale))
        if interactive then
            -- Hit targets stay above the shared scene, including in the enlarged view.
            region:SetFrameLevel(panel.canvas:GetFrameLevel() + 120)
        else
            Body(region, item, color, background, panel.selectedModule == item.module and color or border)
            Details(region, item, color)
            if zoom or region.zoomName then ZoomName(region, item, zoom) end
        end
    end
    panel.kit:ReleaseAll("region", #scene + 1)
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

local function Enlarge(panel)
    if Suite.InCombat() or not panel.layoutScene or not panel.canvas:IsShown() then return end
    local zoom = panel.zoom
    if not zoom then
        zoom = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
        panel.zoom = zoom
        zoom:Hide()
        zoom:SetPoint("CENTER", UIParent, "CENTER")
        zoom:SetFrameLevel(600)
        zoom:EnableMouse(true)
        local shade = Texture(zoom, "BACKGROUND")
        shade:SetAllPoints(zoom)
        shade:SetColorTexture(.025, .035, .045, .98)
        zoom.info = Appearance.Label(zoom, "GameFontNormal", 14, -12, 1, 24, "section")
        local function Close() zoom:Hide() end
        zoom.close = Appearance.Button(zoom, 0, 0, 116, "-  " .. Text("Close"), Close)
        zoom.close:ClearAllPoints()
        zoom.close:SetPoint("TOPRIGHT", zoom, "TOPRIGHT", -14, -7)
        zoom.close:SetFrameLevel(zoom:GetFrameLevel() + 1)
        zoom:SetScript("OnHide", function()
            DockCanvas(panel, panel)
            if panel.layoutScene then Draw(panel) end
            panel.info:SetText(panel.selectionText)
        end)
        Suite.PreviewKit.Handles(panel.kit, { owner = zoom, escape = Close })
        Suite.Client.AttachControllerWindow(zoom)
    end
    zoom:SetScale(1 / panel.window:GetScale())
    zoom:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
    zoom.info:SetWidth(max(1, zoom:GetWidth() - 160))
    zoom.info:SetText(panel.selectionText)
    zoom:SetPropagateKeyboardInput(true)
    DockCanvas(panel, zoom)
    Draw(panel, zoom)
    zoom:Show()
    Suite.Client.ResumeControllerWindow(zoom)
end

local function ClearScene(panel)
    panel.source = nil
    panel.layoutScene, panel.meter, panel.draft = false, false, nil
    if panel.zoom then panel.zoom:Hide() end
end

-- Both sizes and the fitting room use the exact same staged options, including
-- module overrides, per-preset fitting, frame colors and the pending UI scale.
local function Stage(panel, layout)
    local profile, overrides, options = panel.profile(layout)
    local frames
    if options and options.keepFrames then frames = Suite.HostBridge.CurrentFramePreview()
    else frames = panel.frames(layout) end
    frames = Suite.InstallerFrameColors.Preview(frames)
    local renderer = panel.window.setupPreview
    -- Normalize once, before fitting. Every resize starts with the same
    -- private input so scaling back never compounds offsets or imports again.
    local base = renderer and frames and (frames.player or frames.target or frames.focus) and renderer.Prepare(frames)
    return { profile = profile, overrides = overrides, options = options, frames = frames, base = base }
end

local function Project(panel, layout, source)
    source = source or Stage(panel, layout)
    local options = source.options
    if options and options.pixelScale then options.scale = options.pixelScale() end
    local viewport = Suite.InstallerPreviewModel.Viewport(source.options)
    if source.options then
        viewport.look, viewport.useRaidEssentials = source.options.look, source.options.useRaidEssentials
    end
    local scene, fitted, modules = Suite.InstallerPreviewModel.Build(source.profile, source.base or source.frames,
        layout, source.overrides, viewport)
    local samples = Suite.Presets.samples
    if samples and source.base and source.profile then
        local opts = source.options
        samples.Attach(scene, source.profile, source.overrides, panel.window.moduleRows,
            opts and opts.modulesStep and panel.selectedModule, modules)
    end
    return source.base and fitted, scene, source.profile, source.overrides, source.options, viewport, source.frames
end

function Preview.TryLayout(window, layout)
    if Suite.InCombat() or not window:IsVisible() then return end
    local panel = window.layoutPreview
    local choices = {}
    for i, entry in ipairs(Suite.InstallerProfiles.Layouts) do
        choices[i] = { key = entry[1], value = entry[1], label = Text(entry[2]) }
    end
    local function Restore() Suite.Installer.Refresh() end
    window.setupPreview.Open(choices, layout, true, function(item)
        return Project(panel, item.key)
    end, function(item) window.chooseLayout(item.key) end, Restore, window)
end

function Preview.Build(window, profile, frames, navigate)
    window.setupPreview = rawget(window, "setupPreview") or false
    local panel
    if window.setupPreview then
        panel = window.setupPreview.PreviewPanel(window, Appearance.Panel, Appearance.Label, PixelLayoutRegion, CreateFrame)
    else
        panel = Appearance.Panel(window, 564, 58, 340, 390)
        panel.title = Appearance.Label(panel, "GameFontNormal", 14, -12, 312, 24, "section")
        panel.canvas = PixelLayoutRegion(CreateFrame("Frame", nil, panel))
        panel.canvas:SetPoint("TOPLEFT", panel, "TOPLEFT", 14, -44)
        panel.canvas:SetSize(312, 175.5)
        panel.canvas:SetClipsChildren(true)
    end
    panel.title:SetText(Text("Layout preview"))
    local background = Texture(panel.canvas, "BACKGROUND")
    background:SetAllPoints(panel.canvas)
    background:SetColorTexture(.025, .035, .045, 1)
    panel.kit = Suite.PreviewKit.NewHost(nil, { frame = panel,
        pools = { region = function() return Region(panel.canvas, window.setupPreview) end } })
    panel.regions = panel.kit:List("region")
    panel.viewport = Appearance.Label(panel, "GameFontHighlightSmall", 14, -226, 312, 18)
    panel.frameSource = Appearance.Label(panel, "GameFontHighlightSmall", 14, -248, 312, 18)
    panel.info = Appearance.Label(panel, "GameFontHighlightSmall", 14, -274, 312, 18, "section")
    panel.note = Appearance.Label(panel, "GameFontHighlightSmall", 14, -298, 312, 44)
    panel.modules = Appearance.Button(panel, 14, 12, 312, Text("Choose modules"), function()
        if panel.browse then Preview.TryLayout(window, panel.layoutScene.layout)
        elseif panel.navigate then panel.navigate() end
    end)
    panel.window = window
    if window.setupPreview then
        panel.unavailable = Appearance.Label(panel.canvas, "GameFontHighlightSmall", 0, -62, 312, 44)
        panel.unavailable:SetText(Text("MSUF frame preview unavailable"))
        panel.unavailable:SetJustifyH("CENTER")
        panel.unavailable:Hide()
        panel.canvas:SetScript("OnShow", function()
            if panel.layoutScene then
                local zoom = panel.zoom
                Draw(panel, zoom and panel.canvas:GetParent() == zoom and zoom)
            end
        end)
    end
    panel.navigate = navigate
    window.layoutPreview = panel
    panel.profile, panel.frames = profile, frames
    panel.refit = function()
        Preview.Show(window, true, panel.layoutScene.layout, panel.source)
    end
    Suite.InstallerFrameColors.Build(panel)
    panel.zoom = false
    panel.zoomIn = Appearance.Button(panel, 296, 350, 30, "+", function() Enlarge(panel) end)
    panel.zoomIn:HookScript("OnEnter", function() panel.info:SetText(Text("Zoom in")) end)
    panel.zoomIn:HookScript("OnLeave", function() panel.info:SetText(panel.selectionText) end)
    Suite.InstallerScreenshot.Build(panel, function() Suite.Installer.Refresh() end)
    panel:Hide()
    return panel
end

function Preview.Close(window)
    local panel = window.layoutPreview
    ClearScene(panel)
    if panel.screenshotZoom then panel.screenshotZoom:Hide() end
end

local function Context(panel, profile, overrides, options, viewport, scene)
    local id = panel.selectedModule
    local spec = id and Suite.SuiteCatalog[id]
    local enabled = spec and profile and Suite.InstallerModules.Enabled(profile, id, overrides)
    panel.selectionText = spec and Text("%s - %s"):format(Text(spec.title), enabled and Text("On") or Text("Off"))
        or Text("Click an element to choose its module.")
    panel.info:SetText(panel.selectionText)
    local scaleText = options and options.useScale and Text("%d x %d - UI scale %.0f%%")
        or Text("%d x %d - Current UI scale %.0f%%")
    panel.viewport:SetText(scaleText:format(
        viewport.physicalWidth, viewport.physicalHeight, viewport.scale * 100))
    panel.frameSource:SetText(not scene.frameSettingsAvailable and Text("MSUF frame preview unavailable")
        or options and options.frameSourceLabel or Text("Factory MSUF frames"))
    panel.note:SetText(scene.externalFrames and Text("Externally anchored frames are not shown. Icons use sample values.")
        or Text("Module choices and UI scale update here. Icons use sample values."))
end

function Preview.Show(window, shown, layout, source)
    local panel = window.layoutPreview
    if not panel then return end
    ClearScene(panel)
    window:SetWidth(shown and 940 or 580)
    panel:SetShown(shown)
    local width, height = _G.UIParent:GetWidth(), _G.UIParent:GetHeight()
    local scale = min(1, max(.1, (width - 32) / window:GetWidth()), max(.1, (height - 32) / window:GetHeight()))
    window:SetScale(scale)
    if not shown then
        Suite.InstallerFrameColors.Show(panel, false)
        return
    end
    panel.source = source or Stage(panel, layout)
    local draft, scene, profile, overrides, options, viewport, frames = Project(panel, layout, panel.source)
    panel.browse = scene.samples and options and options.modulesStep or false
    panel.modules:SetShown(panel.browse or not (options and (options.modulesStep or options.reviewStep)))
    panel.modules.caption:SetText(panel.browse and Text("Preview") or Text("Choose modules"))
    panel.layoutScene, panel.draft = scene, draft or false
    panel.meter = profile and profile.suite and profile.suite.modules.damageMeter or {}
    Draw(panel)
    Context(panel, profile, overrides, options, viewport, panel.layoutScene)
    Suite.InstallerFrameColors.Show(panel, options and options.frameColorsStep, options and options.plan, frames)
    Suite.InstallerScreenshot.Show(panel, layout, options)
end
