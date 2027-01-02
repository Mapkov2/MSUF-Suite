local _, P = ...
-- The Experience bar and Skyriding HUD tabs' previews (Suite pattern v2). The runtime painters draw the
-- sample (S.DrawExperienceBarPreview / S.DrawSkyridingPreview, as the QoL page's indicator preview did), with
-- no captions and no sample sliders: the sample values live in the preview toolbar's Sample menu (view only,
-- as on Nameplates). A click on an element selects its part in the tab's inspector (owner rule 2); the
-- selected element shows its resize grips and its exact values in the row under the sample (owner rule 3,
-- Pages/HUD/HUDPreviewGeometry.lua with XPBarPreviewMeta / HUDPreviewMeta). The experience bar's texts stay
-- the drag handles of XPBarPreviewEditor.lua.
--   P.HUDIndicatorPreview.Build(ctx, holder, id, width) -> preview ui (ui.Paint, ui.Focus(key, part),
--     ui.OpenLayer(anchor))
-- Performance: paints on settings refreshes and sample changes only, while the stage is visible.
local Indicator = {}
P.HUDIndicatorPreview = Indicator
local S, K, T, Tr, HM = P.S, P.PreviewCanvas, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local EXPORTS = { xpBar = "DrawExperienceBarPreview", skyriding = "DrawSkyridingPreview" }
local HEIGHTS = { xpBar = 160, skyriding = 230 }
local ROW, GAP = 24, 6
-- TOOL: the toolbar's inset, as on every page (left, top and right); SIDE: the stage's and its rows'.
local TOOL, SIDE = P.PreviewToolbar.INSET, T.spacing.md
-- The Sample menu: { sample key, menu title, values, label format }.
local SAMPLES = {
    xpBar = { { "xp", "Experience", { 0, 25, 62, 90, 100 }, "%d%%" }, { "rested", "Rested XP", { 0, 25, 50 }, "%d%%" } },
    skyriding = { { "vigor", "Vigor", { 0, 1.5, 3, 4.5, 6 }, "%.1f" }, { "speed", "Speed", { 0, 450, 760, 1200 }, "%d%%" } },
}
local START = { xpBar = { xp = 62, rested = 25 }, skyriding = { vigor = 4.5, speed = 760 } }
-- These views only change the sample. The menu keeps the chosen XP value.
local SHOW = { xpBar = { { id = "leveling", label = "Leveling", rested = 0 }, { id = "rested", label = "Rested", rested = 25 },
    { id = "reputation", label = "Reputation" }, { id = "maxLevel", label = "Max level" } } }
-- Keys whose 0 means "inherit" or "automatic": the grips start from the drawn size.
local INHERIT = { speedHeight = "barHeight", vigorHeight = "barHeight", windHeight = "barHeight" }

------------------------------------------------------------------ geometry
-- Layer units per setting unit: the runtime host is scaled inside the stage.
local function HostUnit(ui)
    return function()
        local host = ui.host
        local stage = ui.stage:GetEffectiveScale()
        return host and stage > 0 and host:GetEffectiveScale() / stage or 1
    end
end

-- The tab's meta with the page's runtime extras (units; when a size applies).
local function Meta(ui)
    local source = ui.id == "xpBar" and P.XPBarPreviewMeta.Handles() or P.HUDPreviewMeta.Handles(ui.id)
    local meta, unit = {}, HostUnit(ui)
    for id, entry in pairs(source) do
        local copy = {}
        for key, value in pairs(entry) do copy[key] = value end
        if copy.resize and not copy.resize.size then copy.unit = unit end
        meta[id] = copy
    end
    if meta.vigor then meta.vigor.enabled = function() return P.PreviewConfig("skyriding").vigorDisplay ~= 2 end end
    if meta.surge then meta.surge.enabled = function() return S.Config("skyriding").surgeAutoSize == false end end
    if ui.id == "xpBar" then
        meta.restedMarker = meta.rested
        meta.panelFrame = meta.panel
    else
        meta.speedLabel = { part = "skySpeed" }
    end
    return meta
end

-- The drawn value of a key stored as 0 (inherit / automatic): the grips start from it (HUDPreviewGeometry opts.drawn).
local function Drawn(ui, key, handle)
    local config = S.Config(ui.id)
    if INHERIT[key] then return tonumber(config[INHERIT[key]]) or 0 end
    local region = handle and handle.region
    if region and region.GetFont then
        local _, size = region:GetFont()
        return tonumber(size) or 0
    end
    return 0
end

------------------------------------------------------------------ selection
local function PartLabel(ui, part)
    local mod = P.EditorRegistry.Modules()[ui.id]
    local record = mod and mod.registry and mod.registry.Part(part)
    return record and record.label or P.catalog[ui.id].title
end

local function Picked(ui, id, button)
    local entry = button and button.entry
    if ui.resetSize then ui.resetSize:SetShown(id == "displayStyle" or id == "petXP") end
    local label = id == "displayStyle" and Tr("Bar") or entry and Tr(PartLabel(ui, entry.part)) or ""
    if ui.id == "skyriding" and entry and entry.font then label = label .. "  ·  " .. Tr("Shared text style") end
    P.SetTranslatedText(ui.selectionLabel, label)
    -- A bar or row selection releases the experience bar's text handle (one selection at a time).
    if id and ui.xpEditor and not P.Suite.ExperienceBarLayout.ByID[id] and ui.xpEditor.selected and not ui.adopting then
        ui.xpEditor.kit:Select(nil)
    end
end

-- The experience bar's texts are XPBarPreviewEditor's handles: the geometry adopts the selected one.
local function TextPicked(ui, handle)
    local geo = ui.geo
    local id = handle and handle.spec and handle.spec.id
    if id and geo.opts.meta[id] then
        handle.id, handle.entry, geo.buttons[id] = id, geo.opts.meta[id], handle
        ui.adopting = true
        geo:Select(id, true)
        ui.adopting = nil
    elseif geo.selected and geo.buttons[geo.selected] and geo.buttons[geo.selected].spec then
        geo:Select(nil, true)
    end
end

local function SelectPart(ui, part)
    local mod = P.EditorRegistry.Modules()[ui.id]
    if P.Combat() or not (mod and mod.nav and part and mod.registry.Part(part)) then return false end
    return mod.nav.SelectPart(part) ~= false
end

------------------------------------------------------------------ targets
local SKY = { { "host", "host", 2 }, { "state", "state", 6 }, { "title", "title", 6 }, { "speed", "speed", 5 },
    { "speedText", "speedValue", 7 }, { "speedLabel", "speedText", 6 }, { "vigor", "vigor", 4 },
    { "wind", "wind", 4 }, { "surge", "surge", 5 } }

local function BindPieces(geo, id, pieces, level)
    for i, piece in ipairs(pieces) do
        local key = i == 1 and id or id .. i
        geo.opts.meta[key] = geo.opts.meta[id]
        geo:Bind(key, piece, level)
    end
end

local function BindTargets(ui, host)
    local geo = ui.geo
    ui.host = host
    if ui.id == "xpBar" then
        local view = ui.layer.suiteXPPreview
        geo:Bind("displayStyle", host, 2)
        geo:Bind("panelFrame", view.panel, 3)
        geo:Bind("panel", view.background, 4)
        geo:Bind("fill", view.fill, 5)
        geo:Bind("rested", view.rested, 5)
        geo:Bind("restedMarker", view.restedMarker, 6)
        if view.questXPStrip then geo:Bind("questXPStrip", view.questXPStrip, 8) end
        if view.petXP then geo:Bind("petXP", view.petXP.host, 8) end
        BindPieces(geo, "segments", view.segments, 7)
        BindPieces(geo, "edges", view.edges, 7)
        if ui.xpEditor then
            P.XPBarPreviewEditor.Bind(ui, view)
            for _, handle in ipairs(ui.xpEditor.kit.list) do geo:Adopt(handle.spec.id, handle) end
        end
        return
    end
    local view = ui.layer.suiteFlightPreview
    for _, spec in ipairs(SKY) do
        local region = view and (spec[2] == "host" and host or view[spec[2]])
        if region and geo.opts.meta[spec[1]] then geo:Bind(spec[1], region, spec[3]) end
    end
end

------------------------------------------------------------------ live sample (Skyriding)
-- The game animates the Skyriding HUD: Vigor recharges pip by pip and the speed bar moves. One throttled
-- driver (Menu/PreviewMotion.lua, 10 ticks a second) runs it while the stage is visible and out of combat,
-- around the values the Sample menu chose; a grip gesture pauses it. The experience bar only changes on
-- events, so it has none.
local RECHARGE, SWAY = 4, .06
local function Live(ui, dt)
    local base, sample = ui.base, ui.sample
    ui.clock = (ui.clock or 0) + dt
    sample.vigor = base.vigor >= 6 and 6 or math.min(6, math.floor(base.vigor) + (ui.clock % RECHARGE) / RECHARGE)
    sample.speed = base.speed > 0 and math.floor(base.speed * (1 + SWAY * math.sin(ui.clock * 1.5)) + .5) or 0
    S.DrawSkyridingPreview(ui.layer, P.PreviewConfig(ui.id), sample, ui.viewport)
    return true
end

local function Motion(ui, config)
    if ui.id ~= "skyriding" then return end
    if not config.showSpeed and not config.showVigor then
        if ui.motion then ui.motion:Untrack("sample") end
        return
    end
    if not ui.motion then
        ui.motion = P.PreviewMotion.New(ui.stage, { fps = 10, paused = function() return ui.geo.resizing == true end })
        ui.liveSample = function(dt) return Live(ui, dt) end
    end
    ui.motion:Track("sample", ui.liveSample)
    ui.motion:Refresh()
end

-- Leveling and Rested change only the XP sample: with Reputation (2) or Honor (3) tracked the bar ignores rested XP.
local function ViewsShown(ui)
    local track = SHOW[ui.id] and P.Get(ui.id, "track")
    return track ~= 2 and track ~= 3
end

local function Paint(ui)
    if not ui.stage:IsVisible() then return end
    if not K.Runtime("MSUF_Suite_QualityOfLife", EXPORTS[ui.id]) then
        ui.geo:HideAll()
        P.SetTranslatedText(ui.status, Tr("Preview is available outside combat."))
        return
    end
    P.SetTranslatedText(ui.status, "")
    -- A track change shows or hides Leveling | Rested (the toolbar asks ViewsShown on a refresh).
    local views = ViewsShown(ui)
    if ui.viewsShown ~= nil and ui.viewsShown ~= views then
        ui.sample.track, ui.sample.maxLevel = nil, nil
        ui.sample.xp, ui.sample.rested = ui.base.xp, ui.base.rested
        ui.toolbar:Refresh()
    end
    ui.viewsShown = views
    local config = P.PreviewConfig(ui.id, ui.stage, Paint, ui)
    local native = UIParent:GetEffectiveScale() / ui.stage:GetEffectiveScale()
    ui.viewport.scale = native * (config.scale or 100) / 100
    -- Reputation and Max level override the saved track. Keep that sample for cancellation.
    local trial = ui.id == "xpBar" and P.PreviewChoice(ui.id)
    local sample = trial and trial.key == "track" and ui.base or ui.sample
    local host, _, _, dx, dy = S[EXPORTS[ui.id]](ui.layer, config, sample, ui.viewport)
    host:ClearAllPoints()
    host:SetPoint("CENTER", ui.layer, "CENTER", dx or 0, dy or 0)
    host:Show()
    BindTargets(ui, host)
    ui.geo:Refresh()
    Motion(ui, config)
end

------------------------------------------------------------------ toolbar
-- The same one-shot preview for the XP bar and the filtered loot sample.
-- Only animate the painter's sample, never the canvas, handles or live module.
function Indicator.StopActivity(ui)
    if ui.activityTimer then
        ui.activityTimer:Cancel()
        ui.activityTimer = nil
    end
    if ui.activitySample then
        P.Suite.HUDVisibility.Fade(ui.activitySample, 1)
        ui.activitySample = nil
    end
end

local function PlayActivity(ui)
    Indicator.StopActivity(ui)
    if ui.selectPart then ui.selectPart("animation") end
    local host = ui.id == "xpBar" and ui.host or ui.display
    if not host or not host:IsVisible() or P.Suite.HostBridge.MenuReducedMotion() then return end
    local c, fade = S.Config(ui.id), P.Suite.HUDVisibility.Fade
    local enter, leave = c.fadeIn, c.fadeOut
    ui.activitySample = host
    fade(host, 0)
    fade(host, 1, enter)
    ui.activityTimer = P.MenuTimer.NewTimer(c.displaySeconds, function()
        fade(host, 0, leave)
        ui.activityTimer = P.MenuTimer.NewTimer(leave + .2, function()
            ui.activityTimer = nil
            fade(host, 1, .2)
        end)
    end)
end

function Indicator.ActivityActions(ui)
    if ui.id ~= "xpBar" and ui.id ~= "lootToastFilter" then return end
    return { { id = "animation", label = "Play animation", run = function() PlayActivity(ui) end } }
end

local function SampleText(spec, value) return spec[4]:format(value) end

local function SampleMenu(ui, menu)
    for _, spec in ipairs(SAMPLES[ui.id]) do
        if spec[1] ~= "rested" or ViewsShown(ui) then
            menu:CreateTitle(Tr(spec[2]))
            for _, value in ipairs(spec[3]) do
                menu:CreateRadio(SampleText(spec, value), function() return ui.base[spec[1]] == value end, function()
                    if ui.sample.maxLevel or (spec[1] == "rested" and ui.sample.track == 2) then
                        ui.sample.track, ui.sample.maxLevel = nil, nil
                        ui.sample.xp, ui.sample.rested = ui.base.xp, ui.base.rested
                    end
                    ui.sample[spec[1]], ui.base[spec[1]], ui.clock = value, value, 0
                    ui.Paint()
                    ui.toolbar:Refresh()
                end)
            end
        end
    end
end

local function ShownView(ui)
    if not SHOW[ui.id] then return nil end
    if ui.sample.maxLevel then return "maxLevel" end
    if ui.sample.track == 2 then return "reputation" end
    return (ui.base.rested or 0) > 0 and "rested" or "leveling"
end

local function ShowView(ui, id)
    if id == ShownView(ui) then return end
    for _, view in ipairs(SHOW[ui.id] or {}) do
        if view.id == id then
            if view.rested then ui.base.rested = view.rested end
            ui.sample.track = id == "reputation" and 2 or nil
            ui.sample.maxLevel = id == "maxLevel"
            ui.sample.xp = ui.sample.maxLevel and 100 or ui.base.xp
            ui.sample.rested = view.rested or 0
        end
    end
    ui.Paint()
end

local function ReportHeight(ui)
    local hintRow = ui.id == "xpBar" and P.PreviewGroup.ROW or 0
    local height = TOOL + ui.toolbar.rowHeight + P.PreviewToolbar.BELOW + hintRow + ui.height + GAP + ROW
        + (ui.fieldsHeight or 0) + GAP
    height = height + (ui.chipHeight or 0)
    if ui.onHeight and height ~= ui.contentHeight then
        ui.contentHeight = height
        ui.onHeight(height)
    end
end

local function ViewFooter(ui, parent)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    row:SetPoint("TOPLEFT", ui.stage, "BOTTOMLEFT", 0, -GAP)
    row.buttons = {}
    for i, view in ipairs(SHOW[ui.id]) do row.buttons[i] = ui.toolbar.views[view.id] end
    function row:Layout()
        ui.chipHeight = self:IsShown() and P.PreviewToolbar.LayoutChips(self, ui.width) + GAP or 0
        ui.selectionRow:ClearAllPoints()
        ui.selectionRow:SetPoint("TOPLEFT", ui.stage, "BOTTOMLEFT", 0, -GAP - ui.chipHeight)
        ReportHeight(ui)
    end
    ui.toolbar.viewFooter = row
    ui.toolbar:Layout(ui.toolbar.rowWidth)
end

local function SelectionRow(ui, parent)
    local row = PixelLayoutRegion(CreateFrame("Frame", nil, parent))
    row:SetPoint("TOPLEFT", ui.stage, "BOTTOMLEFT", 0, -GAP)
    row:SetSize(ui.width, ROW)
    ui.selectionLabel = T.Font(row, "GameFontHighlightSmall", "", T.colors.muted)
    ui.selectionLabel:SetPoint("LEFT", row, "LEFT", 0, 0)
    if ui.id == "xpBar" then
        local reset = T.Button(row, "Reset size", 90, 22)
        K.FitToolbarButton(reset)
        reset:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        reset:SetScript("OnClick", function()
            local keys = ui.geo.selected == "petXP" and { "petWidth", "petHeight" } or { "width", "height" }
            P.ResetRules(ui.id, nil, nil, keys)
        end)
        reset:Hide()
        ui.resetSize = reset
    end
    ui.selectionLabel:SetPoint("RIGHT", row, "RIGHT", ui.resetSize and -ui.resetSize:GetWidth() - GAP or 0, 0)
    ui.selectionLabel:SetJustifyH("LEFT")
    ui.selectionLabel:SetWordWrap(false)
    local strip = ui.geo:Values(ui.ctx, parent, ui.width, function(height)
        ui.fieldsHeight = height
        ReportHeight(ui)
    end)
    strip:SetPoint("TOPLEFT", row, "BOTTOMLEFT")
    return row
end

------------------------------------------------------------------ build
local function Stage(ui, parent, width, height)
    local stage = CreateFrame("Button", nil, parent)
    stage:SetSize(width, height)
    stage:SetClipsChildren(true)
    HM.SkipHistoryCheckpoint(stage)
    HM.AllowCombatClick(stage)
    -- Empty space selects the whole display.
    stage:SetScript("OnClick", function()
        if P.Combat() then return end
        local whole = ui.id == "xpBar" and "displayStyle" or "host"
        ui.geo:Select(whole, true)
        SelectPart(ui, ui.id == "xpBar" and "whole" or "skyriding")
    end)
    ui.status = P.Text(stage, "", 0, -8, width)
    return stage
end

local function Events(ui)
    local stage = ui.stage
    stage:SetScript("OnShow", function()
        stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        stage:RegisterEvent("PLAYER_REGEN_DISABLED")
        ui.Paint()
    end)
    stage:SetScript("OnHide", function()
        Indicator.StopActivity(ui)
        stage:UnregisterAllEvents()
        ui.geo.grips:Hide()
    end)
    stage:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then ui.geo.grips:Cancel() end
        ui.Paint()
    end)
end

-- Selects the element of a setting (else of the part): a text of the experience bar through its handle.
function Indicator.Focus(ui, key, part)
    local selected = ui.geo.buttons[ui.geo.selected]
    if not key and selected and selected:IsVisible() and selected.entry.part == part then return true end
    local editor = ui.xpEditor
    if editor and (key or part) then
        for _, handle in ipairs(editor.kit.list) do
            local entry = ui.geo.opts.meta[handle.spec.id]
            local move, resize = entry and entry.move or {}, entry and entry.resize or {}
            local names = key and (move.x == key or move.y == key or resize.size == key) or not key and entry and entry.part == part
            if names and handle:IsVisible() then
                editor.kit:Select(handle)
                if key and ui.geo.values then ui.geo.values:FocusField(key) end
                return true
            end
        end
    end
    if ui.geo:Focus(key, part) then return true end
    if ui.xpEditor then ui.xpEditor.kit:Select(nil) end
    ui.geo:Select(nil, true)
    return false
end

-- The experience bar's layer (MSUF layer, -1 = Auto) for MSUF's layer overview (owner rule 6): the bar is
-- the tab's only layered element.
function Indicator.LayerOptions(ui)
    local button = ui.geo.buttons.displayStyle
    if ui.id ~= "xpBar" or not (button and button:IsShown()) then return nil end
    local name = Tr(PartLabel(ui, "whole"))
    return {
        module = "xpBar", selected = button,
        candidates = function() return { button } end,
        layer = function()
            local value = tonumber(P.Get("xpBar", "layer")) or -1
            return P.PreviewLayerMenu.Number("layer", value)
        end,
        label = function() return name end,
        scope = function() return Tr("Experience") end,
        write = function(_, value) return P.SetMany("xpBar", { layer = value }) end,
        select = function() end,
    }
end

-- The Suite's own layer menu (an older host).
function Indicator.OpenLayer(ui, anchor)
    local opts = not P.Combat() and Indicator.LayerOptions(ui)
    if not opts then return false end
    ui.geo:Select("displayStyle", true)
    return P.PreviewLayerMenu.Open(anchor or opts.selected, opts)
end

local function Layout(ui, width)
    local room = math.floor(width) - 2 * SIDE
    if room < 1 or room == ui.width then return end
    ui.width, ui.viewport.width = room, room
    ui.stage:SetWidth(room)
    ui.layer:SetWidth(room)
    ui.status:SetWidth(room)
    ui.selectionRow:SetWidth(room)
    ui.toolbar:Layout(room + 2 * (SIDE - TOOL))
    ui.geo:SetValuesWidth(room)
    ReportHeight(ui)
    ui.Paint()
end

function Indicator.Build(ctx, parent, id, width, onHeight)
    if not EXPORTS[id] then return nil end
    local parentWidth = parent:GetWidth()
    local room = math.max(1, math.floor(parentWidth > 2 * SIDE and parentWidth or width) - 2 * SIDE)
    local height = HEIGHTS[id]
    local ui = { id = id, ctx = ctx, width = room, height = height, onHeight = onHeight, targets = {},
        viewport = { width = room, height = height }, sample = {} }
    ui.base = {}
    for key, value in pairs(START[id]) do ui.sample[key], ui.base[key] = value, value end
    ui.Paint = function() Paint(ui) end
    ui.stage = Stage(ui, parent, room, height)
    ui.layer = CreateFrame("Frame", nil, ui.stage)
    ui.layer:SetSize(room, height)
    ui.toolbar = P.PreviewToolbar.New(parent, {
        views = SHOW[id], view = function() return ShownView(ui) end, setView = function(view) ShowView(ui, view) end,
        viewShown = function() return ViewsShown(ui) end,
        actions = K.ZoomStage(ui, ui.stage, ui.layer, Indicator.ActivityActions(ui)),
        sample = { tip = "The example values the preview shows. Nothing is saved.",
            menu = function(menu) SampleMenu(ui, menu) end } })
    ui.toolbar:SetPoint("TOPLEFT", parent, "TOPLEFT", TOOL, -TOOL)
    ui.toolbar:Refresh()
    ui.toolbar:Layout(room + 2 * (SIDE - TOOL))
    ui.sampleButton = ui.toolbar.sample
    local hintRow = id == "xpBar" and P.PreviewGroup.ROW or 0
    ui.stage:SetPoint("TOPLEFT", ui.toolbar, "BOTTOMLEFT", SIDE - TOOL, -P.PreviewToolbar.BELOW - hintRow)
    local geo = P.HUDPreviewGeometry.New({ module = id, meta = Meta(ui), layer = ui.stage, paint = ui.Paint, input = ui.zoom.input,
        drawn = function(key, button) return Drawn(ui, key, button) end,
        picked = function(picked, button) Picked(ui, picked, button) end })
    ui.geo = geo
    ui.selectionRow = SelectionRow(ui, parent)
    parent:HookScript("OnSizeChanged", function(_, nextWidth) Layout(ui, nextWidth) end)
    ReportHeight(ui)
    -- Clicks select the part (the inspector follows); the texts keep their drag (XPBarPreviewEditor.lua).
    ui.selectPart = function(part) return SelectPart(ui, part) end
    -- The stage's own scripts first: the text editor hooks its release onto them (hide, combat).
    Events(ui)
    if id == "xpBar" then
        ViewFooter(ui, parent)
        ui.picked = function(handle) TextPicked(ui, handle) end
        geo.opts.pickText = function(handle)
            ui.xpEditor.kit:Select(handle)
            ui.selectPart(handle.spec.id)
        end
        P.XPBarPreviewEditor.Build(ui, parent, 0, room, { hud = true })
        ui.zoom.input:Handles(ui.xpEditor.kit)
    end
    P.M.TrackRefresh(ctx, ui.Paint)
    ui.Focus = function(key, part) return Indicator.Focus(ui, key, part) end
    ui.LayerOptions = function() return Indicator.LayerOptions(ui) end
    ui.OpenLayer = function(anchor) return Indicator.OpenLayer(ui, anchor) end
    if ui.stage:IsVisible() then
        ui.stage:RegisterEvent("PLAYER_REGEN_ENABLED")
        ui.stage:RegisterEvent("PLAYER_REGEN_DISABLED")
        ui.Paint()
    end
    return ui
end
