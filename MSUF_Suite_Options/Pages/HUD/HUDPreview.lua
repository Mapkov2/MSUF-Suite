local _, P = ...
local Suite, S, M, HM = P.Suite, P.S, P.M, P.HM
local Art = Suite.AnnouncementArt
-- The HUD feature tabs' sample (Suite pattern v2): only what is on, as the game draws it. The preview
-- toolbar's Sample menu picks the example (HUDPreviewTools.lua); a click on an element selects its part in
-- the tab's inspector, grips resize it and the selection bar has its exact numbers (HUDPreviewGeometry.lua);
-- the one animation driver ticks the clocks and replays the notice and the banner (HUDPreviewTools.lua).
local Preview = {}
P.HUDPreview = Preview
local modes = { objectives = "quests", announcements = "zone",
    questProgress = "progress", afkScreen = "character" }
-- The banner's frame edges and outline share one target (MarkBanner, HUDPreviewMeta "frame").
local FRAME = { label = "Banner frame" }
local ARTWORK = { label = "Banner artwork" }
local TEXT = { label = "Text" }
local FRAME_EDGE = 10
-- Above the canvas, the banner's targets layer as the banner draws its parts:
-- text over artwork over frame.
local LEVEL = { frame = 2, artwork = 3, text = 4 }
local SyncBanner

function Preview.Mode(id) return modes[id] end

-- The Sample menu's choice: view only, nothing is saved.
function Preview.SetMode(ui, value)
    if not ui.id or modes[ui.id] == value then return end
    modes[ui.id] = value
    Preview.Stop(ui)
    ui.Paint(ui)
    Preview.Tools.Animate(ui)
end

function Preview.Stop(ui)
    if ui.bannerArt then Art.StopGleam(ui.bannerArt) end
    if ui.questProgress then Preview.QuestProgress.Stop(ui.questProgress) end
    if ui.dismissTimer then
        ui.dismissTimer:Cancel()
        ui.dismissTimer = nil
    end
    if ui.animation then
        ui.animation:Stop()
        ui.leave:Stop()
    end
    ui.playing, ui.finished, ui.replay = false, false, nil
    ui.canvas:SetAlpha(1)
end

local function FinishPreview(ui)
    -- Keep the editable still visible between automatic replays.
    if ui.replay then return Preview.Stop(ui) end
    ui.playing, ui.finished = false, true
    ui.canvas:SetAlpha(0)
end

local function Animation(ui)
    local group = ui.canvas:CreateAnimationGroup()
    group:SetToFinalAlpha(true)
    local enter = group:CreateAnimation("Alpha")
    enter:SetOrder(1)
    enter:SetFromAlpha(0)
    enter:SetToAlpha(1)
    enter:SetDuration(.22)
    group:SetScript("OnFinished", function()
        -- Commit the visible hold after the native fade, instead of relying
        -- on its transient alpha until the independent display clock expires.
        if ui.playing and ui.dismissTimer then ui.canvas:SetAlpha(1) end
    end)
    local leave = ui.canvas:CreateAnimationGroup()
    leave:SetToFinalAlpha(true)
    local fadeOut = leave:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1)
    fadeOut:SetToAlpha(0)
    fadeOut:SetDuration(.36)
    leave:SetScript("OnFinished", function() FinishPreview(ui) end)
    ui.animation, ui.leave = group, leave
end

-- One run of the banner or the notice as the game plays it (the animation driver replays it).
function Preview.Play(ui, replay)
    if ui.id == "questProgress" and ui.host:IsVisible() then
        Preview.QuestProgress.Play(ui)
        return
    end
    if ui.id ~= "announcements" or not ui.host:IsVisible() then return end
    Preview.Stop(ui)
    local config = S.Config("announcements")
    local duration, animate = config.duration, config.animateBanner ~= false
    ui.playing, ui.replay = true, replay
    if animate then
        if not ui.animation then Animation(ui) end
        ui.animation:Play()
        if config.bannerGleam ~= false then Art.PlayGleam(ui.bannerArt, ui.bannerKind) end
    end
    -- Match the actual banner: fade-in and the display clock start together;
    -- only the one-shot deadline starts the independent fade-out group.
    local timer
    timer = P.MenuTimer.NewTimer(duration, function()
        if ui.dismissTimer ~= timer then return end
        ui.dismissTimer = nil
        if ui.playing and ui.id == "announcements" and ui.host:IsVisible() then
            if animate then ui.leave:Play() else FinishPreview(ui) end
        end
    end)
    ui.dismissTimer = timer
end

-- The already loaded public palette while the Suite skin is on, without
-- acquiring a runtime skin client or loading/enabling a feature just to
-- display its example.
function Preview.Skin()
    local provider = _G.MapkoSkin
    if not Suite.Skin.WindowsEnabled() or type(provider) ~= "table" or type(provider.GetAPI) ~= "function" then return nil end
    return provider.GetAPI(2, 0)
end

function Preview.Color(c, key, fallback, token)
    if c.colorStyle == 2 then return P.RGB(c[key]) end
    local api = token and Preview.Skin()
    if api then return api:GetColor(token) end
    return unpack(fallback)
end

------------------------------------------------------------------ drawn elements
-- The renderers name the meta handle (HUDPreviewMeta) of what they draw next: its hit button covers the
-- union of the drawn rectangles (HUDPreviewTools.lua Sync), in canvas offsets.
function Preview.Tag(ui, id) ui.tag = id end

local function Union(ui, x, y, width, height)
    local id, bounds = ui.tag, ui.bounds
    if not (id and bounds) then return end
    local rect, right, bottom = bounds[id], x + width, y - height
    if not rect then
        rect = ui.rectangles[id] or {}
        rect[1], rect[2], rect[3], rect[4] = x, y, right, bottom
        ui.rectangles[id], bounds[id] = rect, rect
        return
    end
    rect[1], rect[2] = math.min(rect[1], x), math.max(rect[2], y)
    rect[3], rect[4] = math.max(rect[3], right), math.min(rect[4], bottom)
end

-- A rectangle of its own for an id (a group's block, the whole object), whatever the current tag.
function Preview.Area(ui, id, x, y, width, height)
    local tag = ui.tag
    ui.tag = id
    Union(ui, x, y, width, height)
    ui.tag = tag
end

-- role: the text style role of the screen's own text (Suite.HUDTextArgs), for
-- headline text that takes a stronger shadow.
function Preview.Label(ui, text, x, y, width, size, color, role)
    ui.used = ui.used + 1
    local label = ui.labels[ui.used]
    if not label then
        label = ui.canvas:CreateFontString(nil, "OVERLAY")
        ui.labels[ui.used] = label
    end
    P.StylePreviewFont(label, Suite.ResolveFont(ui.config.font), size, Suite.HUDTextArgs(ui.config, role))
    label:ClearAllPoints()
    label:SetPoint("TOPLEFT", x, y)
    label:SetWidth(width)
    label:SetJustifyH("LEFT")
    label:SetWordWrap(false)
    label:SetText(text)
    label:SetTextColor(unpack(color))
    label:Show()
    Union(ui, x, y, width, size + 4)
    return label
end

function Preview.Fill(ui, x, y, width, height, color, alpha)
    ui.fillsUsed = ui.fillsUsed + 1
    local fill = ui.fills[ui.fillsUsed]
    if not fill then
        fill = ui.canvas:CreateTexture(nil, "BACKGROUND")
        ui.fills[ui.fillsUsed] = fill
    end
    fill:ClearAllPoints()
    fill:SetPoint("TOPLEFT", x, y)
    fill:SetSize(width, height)
    fill:SetDrawLayer("BACKGROUND", 0)
    if fill.surfaceEdges or fill.line or fill.surfaceBorder then Suite.HideSurfaceEdges(fill) end
    Suite.PaintHUDBackground(fill, nil, color[1], color[2], color[3], alpha or 1)
    fill:Show()
    Union(ui, x, y, width, height)
    return fill
end

-- A panel fill in the runtime's Shapes panel (STYLE > Shapes, HUD), as ObjectivesTracker.lua and AFKScreen.lua cut it.
function Preview.ShapePanel(fill, r, g, b, alpha, trial, texture)
    local Shape = Suite.Shape
    local family = Shape.Family("hud", trial)
    local shape = family ~= "square" and Suite.Skin.GetWindowShape(family, Shape.Strength(family), Shape.Lean("hud"))
    if shape or texture and texture ~= "" then
        Suite.PaintHUDBackground(fill, Suite.HUDBackgroundPath(texture), r, g, b, alpha, shape)
    end
    return fill, shape
end

-- An icon (a quest item button), cropped as the runtime crops its button icon.
function Preview.Icon(ui, texture, x, y, size)
    ui.iconsUsed = ui.iconsUsed + 1
    local icon = ui.icons[ui.iconsUsed]
    if not icon then
        icon = P.Suite.PrepareIconTexture(ui.canvas:CreateTexture(nil, "ARTWORK"), true)
        ui.icons[ui.iconsUsed] = icon
    end
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", x, y)
    icon:SetSize(size, size)
    icon:SetTexture(texture)
    icon:Show()
    Union(ui, x, y, size, size)
    return icon
end

local function HideUnused(ui)
    for i = ui.used + 1, #ui.labels do ui.labels[i]:Hide() end
    for i = ui.fillsUsed + 1, #ui.fills do
        local fill = ui.fills[i]
        fill:Hide()
        if fill.surfaceEdges or fill.line or fill.surfaceBorder then Suite.HideSurfaceEdges(fill) end
    end
    for i = ui.iconsUsed + 1, #ui.icons do ui.icons[i]:Hide() end
end

local function Render(ui)
    ui.used, ui.fillsUsed, ui.iconsUsed, ui.tag = 0, 0, 0, nil
    for id in pairs(ui.bounds) do ui.bounds[id] = nil end
    if ui.afk and ui.id ~= "afkScreen" then ui.afk.host:Hide() end
    if ui.afkView and ui.id ~= "afkScreen" then Suite.AFKView.Hide(ui.afkView) end
    if ui.id ~= "objectives" and ui.canvas.suiteTrackerHeading then Suite.PaintTrackerHeading(ui.canvas, nil, false) end
    local art = ui.bannerArt
    local previousArt = art and art.revision
    local previousOpacity = art and art.backgroundOpacity
    local width, height = Preview.Render[ui.id](ui, modes[ui.id])
    ui.tag = nil
    if ui.id == "announcements" then
        -- An artwork or frame edit during playback brings back the sample.
        art = ui.bannerArt
        if previousArt ~= art.revision or previousOpacity ~= art.backgroundOpacity then Preview.Stop(ui) end
    elseif art then
        Art.Clear(art)
    end
    HideUnused(ui)
    ui.canvas:SetSize(width, height)
    return width, height
end

local function Paint(ui, refresh)
    if not ui.id or not ui.host:IsVisible() then return end
    local afk = ui.id == "afkScreen"
    if afk and P.Combat() then return end
    ui.config = P.PreviewConfig(ui.id, ui.host, Paint, ui)
    local width, height
    local reused = afk and Preview.SyncAFK(ui)
    if afk and (not reused or not ui.afkWatch) then Preview.WatchAFK(ui, ui.config) end
    if reused then
        if refresh == true then return end
        -- Zoom and resizing still fit the existing canvas to the viewport.
        width, height = ui.canvas:GetWidth(), ui.canvas:GetHeight()
    else
        width, height = Render(ui)
    end
    -- A single notice is small inside the preview, particularly at Menu2's
    -- lower zoom levels. Keep its hit targets readable while fitting stacks.
    local zoom = ui.id == "questProgress" and 1.35 or 1
    local room = Preview.Tools.Chips(ui)
    ui.chipRoom = room
    -- Tall tracker samples use the column's scroll range instead of shrinking every line; a banner column sizes
    -- its canvas in Layout from the column's height.
    local canvasHeight = math.max(310, math.min(540, math.ceil(height + room + 4)))
    if not ui.bannerColumn and ui.canvasHeight ~= canvasHeight then
        ui.canvasHeight = canvasHeight
        ui.host:SetHeight(canvasHeight)
        ui:Layout()
    end
    local fit = math.min((ui.config.scale or 100) / 100 * zoom, ui.width / width, (ui.canvasHeight - 4 - room) / height)
    local scale = ui.zoom or fit
    local resized = scale ~= ui.scale
    ui.scale, ui.fit = scale, fit
    ui.canvas:SetScale(scale)
    -- The view onto a part moves the sample in the clipping host (HUDPreviewTools View; offsets in host units).
    ui.canvas:ClearAllPoints()
    ui.canvas:SetPoint("CENTER", ui.host, "CENTER", ui.view.x / scale, (ui.view.y + room / 2) / scale)
    if not ui.playing then ui.canvas:SetAlpha(ui.finished and 0 or 1) end
    if ui.bannerArt then SyncBanner(ui) end
    Preview.Tools.Sync(ui)
    if resized then ui.toolbar:Refresh() end
end

-- Outlines the banner part that is hovered or in a Shift group; the selected one is outlined by the geometry.
local function MarkBanner(ui, hovered)
    local geo = ui.geo
    local selected = geo and geo.selected and geo.buttons[geo.selected]
    for _, region in ipairs(ui.marks) do
        if region ~= selected then
            local grouped = ui.handles and ui.handles:Grouped(region)
            local lit = region:IsShown() and (grouped or hovered ~= nil and region.target == hovered)
            P.PreviewInteraction.Outline(region, lit, not grouped and 1 or nil)
        end
    end
end

local BannerEditor

local function Select(ui, id)
    local same = ui.id == id
    if not same then
        if ui.id == "afkScreen" then Preview.ReleaseAFK(ui) end
        Preview.Stop(ui)
        if ui.geo then
            ui.geo:Select(nil, true)
            for _, button in pairs(ui.geo.buttons) do
                if not button._hudAdopted then button:Hide() end
            end
        end
        ui.geo = nil
    end
    ui.id = id
    local announcements = id == "announcements"
    Preview.QuestProgress.SetShown(ui, id == "questProgress")
    if announcements and not ui.bannerArt then BannerEditor(ui) end
    if ui.groupHint then ui.groupHint:SetShown(announcements) end
    for _, target in ipairs(ui.bannerTargets or {}) do target:SetShown(announcements) end
    if not id then
        ui.host:Hide()
        ui.selection:Hide()
        ui.toolbar:Hide()
        return
    end
    ui.host:Show()
    ui.toolbar:Show()
    local geo = Preview.Tools.Geometry(ui)
    if announcements then Preview.Tools.Adopt(ui, "banner", ui.canvas) end
    if not same then geo:Select(nil, true) end
    -- Only the AFK example reads character events, and only while visible.
    ui.host:UnregisterAllEvents()
    ui.afkWatch = nil
    if id == "afkScreen" and ui.host:IsVisible() then
        if P.Combat() then
            ui.canvas:Hide()
            ui.host:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
    end
    Paint(ui)
    ui.toolbar:Refresh()
    Preview.Tools.Animate(ui)
end

------------------------------------------------------------------ banner editor
-- The banner sample's parts are handles of the preview kit. Headline and
-- subtitle move by drag or arrow keys and save their offsets; the artwork's
-- parts and the frame's edges select while they are drawn (an off part is
-- neither drawn nor selectable). The empty canvas selects the whole banner.
local function Part(ui, region, target, level)
    HM.SkipHistoryCheckpoint(region)
    HM.AllowCombatClick(region)
    region:SetFrameLevel(ui.canvas:GetFrameLevel() + level)
    region.target = target
    region:Hide()
    return region
end

-- Shown and hidden with the banner's HUD tab.
local function Target(ui, region, target, level)
    ui.bannerTargets[#ui.bannerTargets + 1] = Part(ui, region, target, level)
    return region
end

-- Rounded and clamped to the settings' ranges, in one undo step.
local function WriteOffset(key, x, y)
    local keys, rules = Art.OFFSET_KEYS[key], P.catalog.announcements.rules
    local xRule, yRule = rules[keys[1]], rules[keys[2]]
    return P.SetMany("announcements", {
        [keys[1]] = math.max(xRule.min, math.min(xRule.max, math.floor(x + .5))),
        [keys[2]] = math.max(yRule.min, math.min(yRule.max, math.floor(y + .5))),
    }) ~= false
end

-- The meta handle a banner region stands for (HUDPreviewMeta Announcements): its text, the frame's outline
-- or the artwork; it becomes that handle when picked, so grips and numbers follow it.
local function PickBanner(ui, region, quiet)
    if not region or ui.id ~= "announcements" then return end
    local id = region.textKey or (region.target == FRAME and "frame") or "artwork"
    if id == "frame" then region = ui.frameOutline end
    Preview.Tools.Adopt(ui, id, region)
    ui.geo:Select(id, quiet)
    MarkBanner(ui)
end

-- Sized to the drawn text (SyncBanner): the rest of its row belongs to the
-- artwork and frame below it.
local function TextHandle(ui, key)
    local art, region = ui.bannerArt, CreateFrame("Button", nil, ui.canvas)
    region:SetPoint("CENTER", art[key], "CENTER")
    Target(ui, region, TEXT, LEVEL.text)
    region.textKey = key
    ui.texts[key], ui.marks[#ui.marks + 1] = region, region
    local function Read() return Art.TextOffset(S.Config("announcements"), key) end
    ui.handles:Add(key, region, Read, function(x, y) return WriteOffset(key, x, y) end, {
        scale = function() return ui.canvas:GetEffectiveScale() end,
        -- The dragged row is drawn where it goes; the repaint after the
        -- write (or a cancel) places it from the settings again.
        follow = function(_, dx, dy)
            local x, y = Read()
            art.placed = nil
            Art.PlaceText(art, key, x + dx, y + dy)
        end,
    })
end

local function FrameHandles(ui)
    local panel, edge, half = Art.PANEL, FRAME_EDGE, FRAME_EDGE / 2
    local x, y, width, height = panel.x, panel.y, panel.width, panel.height
    -- The frame's mark: the panel the frame draws, whatever its shape.
    local outline = CreateFrame("Frame", nil, ui.canvas)
    outline:SetPoint("TOPLEFT", x, y)
    outline:SetSize(width, height)
    Target(ui, outline, FRAME, LEVEL.frame)
    ui.frameOutline, ui.marks[#ui.marks + 1] = outline, outline
    for index, rect in ipairs({ { x - half, y + half, width + edge, edge }, { x - half, y - height + half, width + edge, edge },
        { x - half, y + half, edge, height + edge }, { x + width - half, y + half, edge, height + edge } }) do
        local region = CreateFrame("Button", nil, ui.canvas)
        region:SetPoint("TOPLEFT", rect[1], rect[2])
        region:SetSize(rect[3], rect[4])
        ui.handles:Add("frame" .. index, Target(ui, region, FRAME, LEVEL.frame))
    end
end

-- One target per drawn part of the artwork, a little larger than the part so
-- a thin line can be hit. The parts are made on the first paint of a style.
local function ArtworkHandle(ui, accent, index)
    local region = CreateFrame("Button", nil, ui.canvas)
    region:SetPoint("TOPLEFT", accent, "TOPLEFT", -4, 4)
    region:SetPoint("BOTTOMRIGHT", accent, "BOTTOMRIGHT", 4, -4)
    Part(ui, region, ARTWORK, LEVEL.artwork)
    ui.artwork[index], ui.marks[#ui.marks + 1] = region, region
    ui.handles:Add("artwork" .. index, region)
    return region
end

-- After each paint: the text targets fit the drawn text, the artwork targets
-- follow the parts the style shows, and the marks follow both.
SyncBanner = function(ui)
    local art, banner = ui.bannerArt, ui.id == "announcements"
    local kind = banner and ui.bannerKind
    local frame = kind and not art.cleanLevel and S.Config("announcements").showFrame ~= false
    for _, region in ipairs(ui.bannerTargets) do
        if region.target == FRAME then region:SetShown(frame or false) end
    end
    for key, region in pairs(ui.texts) do
        local text = art[key]
        region:SetShown(banner and text:IsShown())
        region:SetSize(math.max(24, text:GetStringWidth() + 12), math.max(12, text:GetStringHeight() + 6))
        if banner and region:IsShown() then Preview.Tools.Adopt(ui, key, region) end
    end
    if frame then Preview.Tools.Adopt(ui, "frame", ui.frameOutline) end
    local drawnArtwork
    for index, accent in ipairs(art.accents) do
        local region = ui.artwork[index] or ArtworkHandle(ui, accent, index)
        region:SetShown(banner and accent:IsShown())
        if region:IsShown() then drawnArtwork = drawnArtwork or region end
    end
    local current = ui.geo and ui.geo.buttons.artwork
    if drawnArtwork and not (current and current:IsShown()) then Preview.Tools.Adopt(ui, "artwork", drawnArtwork) end
    if banner then MarkBanner(ui) end
end

BannerEditor = function(ui)
    ui.bannerArt, ui.bannerTargets, ui.texts, ui.artwork, ui.marks = Art.Create(ui.canvas), {}, {}, {}, {}
    ui.groupHint = P.PreviewGroup.Hint(ui.host, true)
    ui.handles = P.PreviewInteraction.Handles(ui.kit, {
        owner = ui.host, threshold = 2,
        overlap = {
            label = function(region)
                return P.PreviewInteraction.PartLabel(ui.id, region.textKey) or region.target.label
            end,
            groupKey = function(region) return region.textKey or region.target end,
        },
        group = P.PreviewGroup.Options("announcements", {
            member = function(region) return region.textKey and region or nil end,
            limits = function(region)
                local keys, rules = Art.OFFSET_KEYS[region.textKey], P.catalog.announcements.rules
                return rules[keys[1]], rules[keys[2]]
            end,
            target = function(region) return ui.bannerArt[region.textKey] end,
            -- Forever places the biome row relative to subtitleOffsetY; only its X moves when both are grouped.
            rides = function(region, set) return region.textKey == "biome" and set[ui.texts.subtitle] and "y" or false end,
        }),
        tip = function(region, entering) MarkBanner(ui, entering and region.target or nil) end,
        select = function(region) if region then PickBanner(ui, region, true) else MarkBanner(ui) end end,
        click = function(region, _, moved) if not moved then PickBanner(ui, region) end end,
        drag = function(region, phase, moved)
            if phase == "cancel" or phase == "stop" then ui.bannerArt.placed = nil end
            if phase == "done" and moved then PickBanner(ui, region) end
        end,
        escape = function() ui.handles:Release() end,
    })
    ui.view.input:Handles(ui.handles)
    Preview.Tools.SnapDrag(ui.handles, ui.canvas)
    TextHandle(ui, "title")
    TextHandle(ui, "subtitle")
    if ui.bannerArt.biome then TextHandle(ui, "biome") end
    FrameHandles(ui)
end

-- The empty canvas selects the whole object (owner rule: empty space = the global part).
local function ClickCanvas(ui)
    if not ui.id or P.Combat() then return end
    if ui.handles then ui.handles:Select(nil) end
    if ui.geo and ui.geo:Select(Preview.Tools.Global(ui)) then return end
    local mod = P.EditorRegistry.Modules()[ui.id]
    if mod and mod.nav then mod.nav.SelectPart(nil) end
end

-- TOOLBAR_TOP: the toolbar's inset, as on every page (left, top and right); INSET: the sample's and its bars'.
local INSET, TOOLBAR_TOP, CANVAS_HEIGHT, BAR_GAP = 16, P.PreviewToolbar.INSET, 310, 8
local TOOLBAR_WIDER = 2 * (INSET - TOOLBAR_TOP)

-- Keep the sample, selection and exact fields inside the editor's current preview column.
local function Layout(ui, width)
    width = math.max(1, math.floor(width or ui.width))
    local changed = width ~= ui.width
    ui.width = width
    if changed then
        ui.host:SetWidth(width)
        ui.toolbar:Layout(width + TOOLBAR_WIDER)
        P.PreviewInteraction.SizeBar(ui.selection, width)
        if ui.geo then ui.geo:SetValuesWidth(width) end
    end
    local top = TOOLBAR_TOP + (ui.toolbar.rowHeight or 0) + BAR_GAP + (ui.id == "announcements" and P.PreviewGroup.ROW or 0)
    if ui.bannerColumn then
        local room = math.floor(ui.bannerColumn:GetHeight()) - top - 2 * BAR_GAP - 24 - (ui.fieldsHeight or 0)
        local height = math.max(CANVAS_HEIGHT, room)
        if height ~= ui.canvasHeight then
            ui.canvasHeight, changed = height, true
            ui.host:SetHeight(height)
        end
    end
    ui.host:SetPoint("TOPLEFT", ui.parent, "TOPLEFT", INSET, -top)
    local height = top + ui.canvasHeight + BAR_GAP + 24 + BAR_GAP + (ui.fieldsHeight or 0)
    if ui.height ~= height then
        ui.height = height
        HM.SetFixedPreviewHeight(ui.parent, height)
        if ui.onHeight then ui.onHeight(height) else ui.parent:SetHeight(height) end
    end
    if changed and ui.id then ui:Paint() end
end

------------------------------------------------------------------ stills
-- A still sample of one HUD feature on a canvas of its own (the All HUD tab's cards and screen), drawn by the same
-- renderers as the tab's preview, without selection, grips or playback. Returns the drawn width and height.
function Preview.Still(canvas)
    return { canvas = canvas, labels = {}, fills = {}, icons = {}, rectangles = {}, clock = 0 }
end

function Preview.PaintStill(ui, id, mode)
    ui.config, ui.used, ui.fillsUsed, ui.iconsUsed, ui.tag = S.Config(id), 0, 0, 0, nil
    if id == "announcements" and not ui.bannerArt then ui.bannerArt = Art.Create(ui.canvas) end
    local width, height = Preview.Render[id](ui, mode or modes[id])
    HideUnused(ui)
    ui.canvas:SetSize(width, height)
    return width, height
end

local function SampleEvent(ui, host, event, unit)
    if event == "PLAYER_REGEN_DISABLED" then
        ui.kit:Deactivate()
        if ui.motion then ui.motion:Stop() end
        ui.canvas:Hide()
        host:UnregisterAllEvents()
        host:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if event == "PLAYER_REGEN_ENABLED" then
        host:UnregisterAllEvents()
        if host:IsVisible() then
            ui.canvas:Show()
            ui.kit:Activate()
        end
        return
    end
    if event == "UNIT_MODEL_CHANGED" and (Suite.IsSecret(unit) or unit ~= "player") then return end
    ui.afkSample = nil
    if event == "UNIT_MODEL_CHANGED" then Preview.ReleaseAFK(ui) end
    ui.kit:Request("event")
end

-- id: the HUD tab the sample is for.
function Preview.Build(ctx, parent, width, id, onHeight)
    local canvasHeight = CANVAS_HEIGHT
    local host = CreateFrame("Frame", nil, parent)
    host:SetPoint("TOPLEFT", parent, "TOPLEFT", INSET, -TOOLBAR_TOP)
    host:SetSize(width, canvasHeight)
    host:SetClipsChildren(true)
    local canvas = CreateFrame("Button", nil, host)
    canvas:SetPoint("CENTER")
    HM.SkipHistoryCheckpoint(canvas)
    HM.AllowCombatClick(canvas)
    local ui = { ctx = ctx, host = host, canvas = canvas, width = width, canvasHeight = canvasHeight, labels = {}, fills = {},
        icons = {}, bounds = {}, rectangles = {}, geometries = {}, parent = parent, onHeight = onHeight }
    canvas:SetScript("OnClick", function() ClickCanvas(ui) end)
    ui.Select, ui.Paint = Select, Paint
    -- The kit host opens with the preview; the AFK events repaint once a frame.
    ui.kit = Suite.PreviewKit.NewHost(nil, { frame = host, paint = function() Paint(ui) end,
        activate = function() if ui.id then Select(ui, ui.id) end end,
        deactivate = function()
            host:UnregisterAllEvents()
            if ui.id == "afkScreen" then Preview.ReleaseAFK(ui) end
            if ui.handles then ui.handles:Release() end
            Preview.Stop(ui)
        end })
    Preview.Tools.Toolbar(ui, parent, width + TOOLBAR_WIDER)
    host:SetScript("OnMouseUp", function(_, button) if button == "LeftButton" then ClickCanvas(ui) end end)
    P.PreviewCanvas.BindView(ui.view, host):Button(canvas, true)
    ui.selection = P.PreviewInteraction.Bar(ctx, parent, width)
    ui.selection:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -BAR_GAP)
    ui.Layout = Layout
    ui:Layout()
    parent:HookScript("OnSizeChanged", function(_, room)
        if room and room > 0 then ui:Layout(room - 2 * INSET) end
    end)
    host:SetScript("OnShow", function()
        if ui.id == "afkScreen" and P.Combat() then
            ui.canvas:Hide()
            host:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        ui.canvas:Show()
        ui.kit:Activate()
    end)
    host:SetScript("OnHide", function()
        host:UnregisterAllEvents()
        ui.kit:Deactivate()
    end)
    host:SetScript("OnEvent", function(...) SampleEvent(ui, ...) end)
    if host:IsVisible() then ui.kit:Activate() end
    M.TrackRefresh(ctx, function()
        if not ui.id or not host:IsVisible() or (ui.id == "afkScreen" and P.Combat()) then return end
        Paint(ui, true)
        ui.toolbar:Refresh()
        Preview.Tools.Animate(ui)
    end)
    return ui
end
