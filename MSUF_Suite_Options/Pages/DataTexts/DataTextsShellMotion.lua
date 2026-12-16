local _, P = ...
-- Live samples in the DataTexts preview (pattern v2 item 9; owner default 2026-12-01: the clock,
-- FPS and compass run only while the preview shows, never in combat). ONE shared driver
-- (Menu/PreviewMotion.lua) per preview: it is armed only while a shown place holds one of these
-- sources, and stops on hide and in combat. The first paint stays the static sample (the gallery
-- contract pins the compass at 90 degrees right after Refresh); the next tick shows live values.
--   clock / fps / fpsLatency  the label text, once a second (P.DataTextsPreviewData.live)
--   compass                   the heading strip, when the player's facing changes (20 checks a second)
-- Only the moving labels repaint; the bar keeps the layout of its last paint.
local Suite = P.Suite
local Data = P.DataTextsPreviewData
local Motion = {}
P.DataTextsShellMotion = Motion
local LIVE = { clock = true, fps = true, fpsLatency = true, compass = true }

local function Clock(config)
    local hour, minute
    if config.clockSource == Suite.DataTextClockSource.LOCAL then
        local now = date("*t")
        hour, minute = now.hour, now.min
    else
        hour, minute = GetGameTime()
    end
    local seconds = tonumber(date("%S")) or 0
    local text
    if config.clock24Hour ~= false then
        text = ("%02d:%02d"):format(hour, minute)
        if config.clockSeconds then text = text .. (":%02d"):format(seconds) end
        return text
    end
    local format = (hour >= 12 and TIME_TWELVEHOURPM or TIME_TWELVEHOURAM) or "%d:%02d"
    text = format:format((hour - 1) % 12 + 1, minute)
    return config.clockSeconds and (text:gsub("%d+:%d%d", "%0" .. (":%02d"):format(seconds), 1)) or text
end

-- The live values the samples show (nil: the static sample).
local function Values(config)
    local fps = math.floor((GetFramerate() or 0) + 0.5)
    local world = select(4, GetNetStats()) or 0
    return { clock = Clock(config), fps = tostring(fps), fpsLatency = tostring(fps) .. " / " .. P.Tr("%d ms"):format(world) }
end

local function Facing()
    local facing = GetPlayerFacing()
    if Suite.Finite(facing) then return (-facing * 180 / math.pi) % 360 end
end

-- Repaints the label text of the live places from the preview's last paint.
local function PaintTexts(preview)
    local config, style = preview.config, preview.liveStyle
    if not style then return end
    Data.live = Values(config)
    for _, entry in ipairs(preview.entries or {}) do
        local button = entry.button
        local source = button:IsShown() and Suite.DataTextSourceKeys[config[entry.block]]
        if source and source ~= "compass" and LIVE[source] then
            button.label:SetText(Data.Text(source, style, config, entry.block))
        end
    end
    Data.live = nil
end

local function PaintCompass(preview, bearing)
    for _, entry in ipairs(preview.entries or {}) do
        local button = entry.button
        if entry.compass and button:IsShown() and rawget(button, "dataCompass") then
            Suite.Compass.PaintSlot(button, bearing, CreateFrame, button.CreateTexture)
        end
    end
end

local function Mover(preview)
    local second, bearing = 0, nil
    return function(dt)
        local live, compass = false, false
        for _, entry in ipairs(preview.entries or {}) do
            local source = entry.button:IsShown() and Suite.DataTextSourceKeys[preview.config[entry.block]]
            live = live or (LIVE[source] and source ~= "compass") or false
            compass = compass or source == "compass"
        end
        second = second + dt
        if live and second >= 1 then
            second = 0
            PaintTexts(preview)
        end
        local now = compass and Facing()
        if now and now ~= bearing then
            bearing = now
            PaintCompass(preview, now)
        end
        return live or compass
    end
end

-- Arms the driver after a paint while a live source shows.
function Motion.Refresh(ui)
    local preview, motion = ui and ui.preview, ui and ui.dataTextMotion
    if not (preview and motion) then return end
    local wanted = false
    for _, entry in ipairs(preview.entries or {}) do
        local source = Suite.DataTextSourceKeys[preview.config[entry.block]]
        wanted = wanted or LIVE[source] == true
    end
    if wanted and not preview.pauseSamples then motion:Track("samples", Mover(preview)) else motion:Untrack("samples") end
    motion:Refresh()
end

function Motion.Attach(ui)
    local preview = ui.preview
    if not (preview and P.PreviewMotion) then return end
    ui.dataTextMotion = P.PreviewMotion.New(preview.host, { fps = 20 })
    local refresh = preview.Refresh
    function preview:Refresh()
        refresh(self)
        Motion.Refresh(ui)
    end
    Motion.Refresh(ui)
end
