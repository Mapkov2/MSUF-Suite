local _, P = ...
-- What the meter sample shows (pattern v2 true preview): exactly what the window draws with
-- the current settings. There are no preview-only layers: a part that is on is drawn with its
-- real look, a part that is off is not drawn. The sample states (the toolbar's Sample menu,
-- one at a time): the spell breakdown ("Breakdown open", also while Details is selected; like a
-- bar click in the game it replaces the rows), the hover tooltip ("Hover a bar", also while
-- Hover tooltip is selected) and "In a raid" (Rows in raids). Header buttons set to show only on
-- mouseover appear while the pointer is over the sample or a header button part is selected (the
-- game: Window.lua ApplyHeaderControls).
local Layers = {}
P.MeterPreviewLayers = Layers
-- The parts of the sample (the element list's keys) and their names.
local SPECS = {
    { "window", "Window" }, { "header", "Header" }, { "bars", "Bars" },
    { "icon", "Bar icons" }, { "name", "Name" }, { "value", "Value" },
    { "details", "Details" }, { "floatingTimer", "Floating timer" }, { "title", "Title" }, { "timer", "Combat timer" }, { "buttons", "Buttons" },
}
Layers.SPECS = SPECS

local HEADER_LAYERS = { header = true, title = true, timer = true, buttons = true }
local TEXT_SWITCHES = { name = "showNames", value = "showValues", title = "showTitle" }
-- The setting that keeps a part off besides its own switch (the runtime's own rule), or nil.
local function Blocked(layer)
    local c = P.S.Config("damageMeter")
    if HEADER_LAYERS[layer] and c.headerVisible == false then return "headerVisible" end
    local textSwitch = TEXT_SWITCHES[layer]
    if textSwitch and c[textSwitch] == false then return textSwitch end
    if layer == "icon" and c.iconStyle == 1 then return "iconStyle" end
    if (layer == "timer" or layer == "floatingTimer") and not c.combatTime then return "combatTime" end
    if layer == "timer" and not c.headerTimer then return "headerTimer" end
    if layer == "floatingTimer" and not c.timer then return "timer" end
end

Layers.Blocked = Blocked

local ROW_LAYERS = { bars = true, icon = true, name = true, value = true }

-- The sample state a selected part needs: Details opens the breakdown, Hover tooltip the hover
-- (key "hover"), a part of the rows closes the breakdown; a header button part keeps
-- mouseover-only buttons shown while it is selected.
function Layers.Reveal(preview, key)
    if key == "details" or key == "hover" then
        preview.sample = key
    elseif ROW_LAYERS[key] and preview.sample == "details" then
        preview.sample = nil
    end
    preview.buttonsPinned = key == "buttons"
end

function Layers.Build(preview)
    preview.sample, preview.buttonsPinned, preview.hovered = nil, false, false
end

local function Show(region, visible)
    if region then region:SetShown(visible == true) end
end

local function Bars(row, c)
    Show(row.bar:GetStatusBarTexture(), true)
    Show(row.track, true)
    Show(row.rowSeparator, c.rowSeparators)
    Show(row.iconSeparator, c.iconSeparator and c.iconStyle ~= 1)
    Show(row.fillBorder, c.rowBorderMode ~= 1 and not row.rimBorder)
    if row.bar.gradientOverlays then
        for key, texture in pairs(row.bar.gradientOverlays) do
            local direction = key:gsub("^gradient", "gradientDir")
            Show(texture, c.gradientEnabled and c.gradientStrength > 0 and c[direction])
        end
    end
end

-- Whether the header buttons show now: always, or with "only on mouseover" while the pointer
-- is over the sample or a header button part is selected (in the list or in the sample).
local function ButtonsShown(preview, c)
    if not c.headerMouseover or preview.hovered == true or preview.buttonsPinned == true then return true end
    local selected = preview.viewport and preview.viewport._selectedHandle
    return selected and selected._previewLayerKey == "buttons" or false
end

local function PaintButtons(preview, win, c)
    local targets, header = preview.targets, c.headerVisible ~= false
    local shown, any = header and (win.menuKey == "headerButtonStyle" or ButtonsShown(preview, c)), false
    for key, button in pairs(win.buttons) do
        local visible = shown and button.configuredShown ~= false
        Show(button, visible)
        Show(targets.buttons[key], visible)
        any = any or visible and key ~= "sessionToggle"
    end
    Show(preview.buttonGroup, any)
end

-- The pointer entered or left the sample: mouseover-only header buttons follow it.
function Layers.Hover(preview, over)
    over = over == true
    if preview.hovered == over then return end
    preview.hovered = over
    local win = preview.win
    local c = win and win.menuConfig or P.S.Config("damageMeter")
    if win and preview.targets and c.headerMouseover then PaintButtons(preview, win, c) end
end

function Layers.Paint(preview, win)
    local targets, c = preview.targets, win.menuConfig or P.S.Config("damageMeter")
    local details = win.detailsSample == true or win.bd and win.bd.open == true
    Show(win.frame, true)
    Show(win.panel, details)
    Show(targets.details, details)
    Show(targets.body, not details)
    local header = c.headerVisible ~= false
    local title = header and c.showTitle ~= false
    Show(win.header, header)
    Show(targets.header, header)
    Show(win.title, title)
    Show(targets.title, title)
    Show(win.sampleTimer, win.previewTimerShown)
    Show(targets.floatingTimer, win.previewTimerShown)
    local timer = header and c.combatTime and c.headerTimer and not win.hideHeaderTimer and not win.overall
    Show(win.timer, timer)
    Show(targets.timer, timer)
    PaintButtons(preview, win, c)
    Show(targets.tooltip, win.tipShown == true)
    -- Rank numbers have their own switch: they stay with the names switched off.
    local names, values, ranks, icons = c.showNames ~= false, c.showValues ~= false, c.rank, c.iconStyle ~= 1
    local count = win.sampleRows or win.sampleCount or #win.rows
    for i, row in ipairs(win.rows) do
        Show(row, (not win.capacity or i <= win.capacity) and i <= count and not details)
        Bars(row, c)
        Show(targets.rows[i].barHit, true)
        local showIcon = icons and row.class ~= false
        Show(row.iconBorder, showIcon and c.iconBorder and not row.iconSkinApplied)
        Show(row.nameText, names)
        Show(row.rankText, ranks)
        Show(row.valueHost or row.valueText, values)
        Show(row.icon, showIcon)
        Show(targets.rows[i].name, names)
        Show(targets.rows[i].rank, ranks)
        Show(targets.rows[i].value, values)
        Show(targets.rows[i].icon, showIcon)
        Layers.Columns(targets.rows[i], row, values)
    end
end

-- The rate and percent columns' handles show with their columns (number format Columns).
function Layers.Columns(hits, row, values)
    local columns = values and row.columns == true
    Show(hits.rateColumn, columns and row.rateText ~= nil and row.rateText:IsShown())
    Show(hits.percentColumn, columns and row.percentText ~= nil and row.percentText:IsShown())
end
