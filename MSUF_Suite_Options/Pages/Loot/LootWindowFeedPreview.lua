local _, P = ...
-- The loot feed in the minimal loot window's preview (owner 2026-12-01: only
-- what is on, live where the game animates). While "Show what you looted" is
-- on, the feed draws right of the window with the runtime's own view
-- (S.DrawLootFeedPreview): sample loot arrives one entry at a time, each stays
-- its feed duration and the empty feed fades out, then the loop starts again.
-- One throttled driver (Menu/PreviewMotion.lua) steps it, only while the
-- preview shows and out of combat; a step draws only when the list changes.
-- A click on the feed selects it (its settings tab follows); its screen place
-- stays in MSUF Edit Mode.
local Feed = {}
P.LootWindowFeedPreview = Feed
local S = P.S
local ID = "lootWindow"
local ARRIVE, PAUSE = .8, 1.5

local function Now() return GetTime() or 0 end

-- The entries listed at t seconds into the loop, and the loop's length.
local function Listed(samples, config, t)
    local shown, last = {}, 0
    for index, entry in ipairs(samples) do
        local start = (index - 1) * ARRIVE
        if t >= start and t < start + config.feedSeconds then shown[#shown + 1] = entry end
        last = start + config.feedSeconds
    end
    return shown, last + (config.feedFadeOut or 0) + PAUSE
end

local function Viewport(ui)
    local viewport = ui.feedViewport or {}
    viewport.scale, viewport.width, viewport.height = ui.viewport.scale, ui.width / 2 - 12, ui.height - 20
    ui.feedViewport = viewport
    return viewport
end

local function Place(ui, host, config)
    local up = config.feedGrowth == 2
    host:ClearAllPoints()
    host:SetPoint(up and "BOTTOM" or "TOP", ui.stage, up and "BOTTOM" or "TOP", config.window == false and 0 or ui.width / 4,
        up and 10 or -10)

    local target = ui.feedTarget
    if not target then
        target = CreateFrame("Button", nil, ui.stage)
        target.layer, target.label = "feed", "Loot feed"
        target.level = ui.stage:GetFrameLevel() + 18
        target:SetFrameLevel(target.level)
        P.HM.SkipHistoryCheckpoint(target)
        ui.moves:Add("feed", target, function() return 0, 0 end, nil, {})
        ui.feedTarget = target
    end
    target:ClearAllPoints()
    target:SetAllPoints(host)
    target:SetShown(host:IsShown() and not P.Combat())
end

local function Step(ui)
    local config = S.Config(ID)
    if config.feed ~= true or not ui.feedSamples then return false end
    if ui.resizing then return true end
    local t = (Now() - ui.feedStart) % ui.feedLoop
    local shown = Listed(ui.feedSamples, config, t)
    local key = #shown > 0 and (shown[1].name .. #shown) or ""
    if key ~= ui.feedKey then
        ui.feedKey = key
        local host = S.DrawLootFeedPreview(ui.stage, config, shown, "step", Viewport(ui))
        if host then Place(ui, host, config) end
    end
    return true
end

-- After every paint of the window (QoLLayerEditor spec.bound): the window
-- moves to the left half while the feed is on, the feed redraws its settings.
function Feed.Paint(ui, view)
    if not S.DrawLootFeedPreview then return end
    local config = S.Config(ID)
    if config.feed ~= true then
        Feed.Release(ui.stage)
        if ui.feedTarget then ui.feedTarget:Hide() end
        return
    end
    local host = view.host
    local half, width = ui.width / 2 - 12, host:GetWidth() * host:GetScale()
    if width > half then host:SetScale(host:GetScale() * half / width) end
    host:ClearAllPoints()
    host:SetPoint("CENTER", ui.stage, "CENTER", -ui.width / 4, 0)
    ui.feedSamples = S.LootFeedPreviewSamples(config)
    local shown
    shown, ui.feedLoop = Listed(ui.feedSamples, config, ui.feedStart and (Now() - ui.feedStart) or 0)
    ui.feedStart = ui.feedStart or Now()
    ui.feedKey = #shown > 0 and (shown[1].name .. #shown) or ""
    local feed = S.DrawLootFeedPreview(ui.stage, config, shown, "layout", Viewport(ui))
    Place(ui, feed, config)
    if not ui.feedMotion then ui.feedMotion = P.PreviewMotion.New(ui.stage, { fps = 10 }) end
    ui.feedMotion:Track("feed", function() return Step(ui) end)
    ui.feedMotion:Refresh()
end

function Feed.Release(stage)
    local view = stage.suiteLootFeedPreview
    if view and view.host then view.host:Hide() end
end
