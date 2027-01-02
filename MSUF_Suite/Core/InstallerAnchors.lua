local _, Suite = ...
-- Resolve the relationships in the authored layouts once, on private setup
-- copies. Moving a unit or a panel later must not move unrelated UI with it.
local Anchors = {}
Suite.InstallerAnchors = Anchors
local floor, max, min = math.floor, math.max, math.min
local X = { LEFT = 0, RIGHT = 1, TOPLEFT = 0, TOPRIGHT = 1, BOTTOMLEFT = 0, BOTTOMRIGHT = 1 }
local Y = { TOP = 0, BOTTOM = 1, TOPLEFT = 0, TOPRIGHT = 0, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }

-- Return a point on the fitted unit relative to the same point on UIParent
-- used by its original screen anchor. CDM units keep their own live anchor.
local function OnUnit(owner, key, point, layout, view)
    local x, y = owner.offsetX or 0, owner.offsetY or 0
    local from, relative = owner.point or "CENTER", owner.relativePoint or owner.point or "CENTER"
    if owner.anchorFrameName == "EssentialCooldownViewer" then
        local raid = layout == "preMidnight"
        local half = raid and 287 / 2 or 309 / 2
        local top = raid and Suite.InstallerProfiles.RaidEssentialY(view, -152)
            or max(-310, Suite.Presets.ModernPanelHeight(view) + 178 - floor(view.height / 2))
        x = x + (key == "player" and -half - 20 - owner.width or half + 20)
        y, from, relative = y + top, "TOPLEFT", "CENTER"
    elseif owner.screenPositionMode == "relativeHeight" and not owner.anchorToUnitframe
        and owner.screenPositionHeight and owner.screenPositionHeight >= 400 then
        local factor = view.height / owner.screenPositionHeight
        x, y = x * factor, y * factor
    end
    return x + ((X[point] or .5) - (X[from] or .5)) * owner.width,
        y - ((Y[point] or .5) - (Y[from] or .5)) * owner.height, relative
end

local function FreeUnit(f, row, layout, view)
    local key = row and row.anchorToUnitframe
    if key ~= "player" and key ~= "target" then return end
    local parent = f[key]
    if not parent or not parent.width or not parent.height then return end
    local x, y, relative = OnUnit(parent, key, row.relativePoint or row.point, layout, view)
    row.offsetX, row.offsetY = x + (row.offsetX or 0), y + (row.offsetY or 0)
    row.anchorFrameName, row.anchorToUnitframe, row.relativePoint = "UIParent", "FREE", relative
    row.screenPositionMode, row.screenPositionHeight, row._screenRefH = nil, nil, nil
end

function Anchors.Frames(f, layout, view)
    for _, key in ipairs({ "focus", "pet", "targettarget", "focustarget", "pettarget", "arena", "boss" }) do
        FreeUnit(f, f[key], layout, view)
    end
    for _, key in ipairs({ "gf_party", "gf_raid", "gf_mythicraid" }) do
        local group = f[key]
        if group and group.anchorToFrame == "MSUF_player" and f.player then
            local x, y = OnUnit(f.player, "player", "TOPLEFT", layout, view)
            group.offsetX = view.width / 2 + x + group.offsetX
            group.offsetY = -view.height / 2 + y + group.offsetY
            group.anchorToFrame, group.anchorPoint, group.point, group.relativePoint = "UIParent", "TOPLEFT", "TOPLEFT", "TOPLEFT"
        end
    end
    local timer = f.gameplay
    if timer and timer.combatTimerAnchor == "chat" and layout == "preMidnight" then
        local w, h = Suite.InstallerRaid.ChatSize(view, 294, 157)
        timer.combatOffsetX = 5 + w + timer.combatOffsetX - 2 * timer.combatFontSize - view.width / 2
        timer.combatOffsetY = 5 + h + timer.combatOffsetY - view.height / 2
        timer.combatTimerAnchor = "none"
    elseif timer and timer.combatTimerAnchor == "player" and f.player then
        local x, y = OnUnit(f.player, "player", "CENTER", layout, view)
        timer.combatOffsetX, timer.combatOffsetY = x + timer.combatOffsetX, y + timer.combatOffsetY
        timer.combatTimerAnchor = "none"
    end
end

local function MapPanels(m, view)
    local map, a, data, tracker = m.minimap, m.playerAuras, m.dataTexts, m.objectives
    if not map or not map.size or not map.x or not map.y then return end
    -- The Steam Deck map uses BOTTOMRIGHT. The other presets use TOPRIGHT.
    local top = map.y + (map.point == 9 and map.size - view.height or 0)
    if a and not a.anchorToScreen and a.x and a.y then
        a.x, a.y, a.anchorToScreen = map.x - map.size + a.x, top + a.y, true
    end
    local bottom = top - map.size
    if data and data.bar1MinimapDock then
        local y = bottom - data.bar1MinimapDockGap
        data.bar1MinimapDock, data.bar1Point, data.bar1X, data.bar1Y = false, 3, map.x, y
        if data.enabled and data.bar1Enabled then bottom = y - data.bar1Height end
    end
    if tracker and tracker.dockBelowMinimap then
        local scale = (tracker.scale or 100) / 100
        tracker.dockBelowMinimap, tracker.point = false, 3
        tracker.x, tracker.y = map.x / scale, bottom / scale - tracker.minimapDockGap
    end
end

function Anchors.ChatTop(config)
    if config.separateHeader and config.headerToolbar then
        return (config.windowHeight < 100 and 30 or 52) + 4 + config.tabHeight
    end
    if config.tabPanel then return (config.tabHeight or 24) + (config.tabPanelGap or 0) end
    return config.hideTabArt and 0 or config.padding or 0
end

function Anchors.Modules(m, view)
    MapPanels(m, view)
    local chat, res = m.chat, m.battleRes
    if res and res.anchorTarget == 2 and chat and chat.windowHeight then
        local header = Anchors.ChatTop(chat)
        local scale = (res.scale or 100) / 100
        res.anchorTarget, res.point = 1, 7
        res.x = ((chat.windowX or 12) + (chat.tabX or 0)) / scale
        res.y = ((chat.windowY or 12) + chat.windowHeight + max(header, chat.tabHeight or 24) + (chat.tabY or 0) + 5) / scale
    end
    local meter, tracker = m.damageMeter, m.actionTracker
    if not meter then return end
    if tracker and tracker.anchorTarget == 2 and meter.w1Width then
        local width = tracker.rows * tracker.rowHeight + (tracker.rows - 1) * tracker.rowGap
        tracker.anchorTarget, tracker.point = 1, 9
        tracker.x = meter.w1X - meter.w1Width - 1 + width
        tracker.y = meter.w1Y + meter.w1Height + (meter.headerOutside and meter.headerHeight or 0)
    end
    -- The factory stores each window's fitted bottom-right coordinates too.
    for i = 2, meter.windowCount or 1 do meter["w" .. i .. "AnchorWindow"] = 1 end
end
