local _, Suite = ...
local Layout = {}
Suite.InstallerLayout = Layout
-- The supplied Modern layout was authored with a 2560-unit UIParent.
-- Move its right-hand groups to the right edge, preserving their distances
-- and dimensions rather than relying on the destination's screen width.
local MODERN_WIDTH = 2560

function Layout.Prepare(modules)
    local texts, bars = modules.dataTexts, modules.actionbars
    if texts and texts.bar1Point == 8 and texts.bar1X == 1020 then
        texts.bar1Point, texts.bar1X = 9, 0
    end
    if not bars then return end
    for _, index in ipairs({ 3, 5 }) do
        local prefix = "bar" .. index
        local sourceX = index == 3 and 2480 or 2520
        if bars[prefix .. "Point"] == 7 and bars[prefix .. "X"] == sourceX then
            local count = math.max(1, bars[prefix .. "Buttons"])
            local rows = math.min(count, math.max(1, bars[prefix .. "Rows"]))
            local columns = math.ceil(count / rows)
            local width = columns * bars[prefix .. "Size"] + (columns - 1) * bars[prefix .. "Spacing"]
            bars[prefix .. "Point"], bars[prefix .. "X"] = 9, sourceX + width - MODERN_WIDTH
        end
    end
end

-- Keep the compact Wayfarer panel clear of the action bars. Heights below
-- 100 use the single-row header in Chat.Shared. Reserve one full loot row.
local function WayfarerChat(chat, viewport, room, feed)
    local outside = math.min(352, math.max(248, math.floor(viewport.width / 2) - 214 - 16 - 18))
    chat.windowWidth = outside - chat.padding * 2
    local reserve = feed and (room < 358 and 28 or 36) + feed.subtitleSize + 6 or 0
    local free = room - reserve - 4 - chat.windowY
    local chrome = 30 + 4 + chat.tabHeight
    chat.windowHeight = math.max(80, math.min(96, free - chrome))
    chat.inputHeight = 20
    if feed and room < 358 then feed.rowHeight, feed.iconSize = 28, 24 end
    return chat.windowY + chat.windowHeight + chrome + 4
end

-- A full Wayfarer raid ends at y=459. Stack completed loot above the
-- chat input and manual decisions above the feed, keeping the player clear.
local function WayfarerLoot(modules, viewport)
    local loot, rolls = modules.lootWindow, modules.lootRolls
    if not loot or not rolls then return end
    local room = math.floor(viewport.height) - 462
    local showRolls = rolls.enabled ~= false
    local showFeed = loot.enabled ~= false and loot.feed
    -- Leave the native tab strip and the focused edit box unobstructed.
    local bottom = 252
    local chat = modules.chat
    if chat and chat.enabled and chat.separateHeader and chat.headerToolbar then
        bottom = WayfarerChat(chat, viewport, room, showFeed and loot)
    elseif showFeed and (not chat or chat.enabled == false) then
        bottom = math.max(0, math.min(bottom, room - loot.rowHeight - loot.subtitleSize - 6))
    elseif showFeed then
        chat.inputHeight = 24
        if room < bottom + loot.rowHeight + loot.subtitleSize + 6 then
            loot.rowHeight, loot.iconSize = 28, 24
            chat.inputHeight = 20
            local chrome = chat.windowY + chat.inputY + 2 + chat.inputHeight + 4
            local oneRow = loot.rowHeight + loot.subtitleSize + 6
            chat.windowHeight = math.max(80, math.min(chat.windowHeight, room - chrome - oneRow))
            bottom = chrome + chat.windowHeight
        end
    end
    local step = rolls.rowHeight + rolls.rowGap
    local two = 2 * step - rolls.rowGap
    local feedStep = loot.rowHeight + loot.rowGap
    local extra = loot.subtitleSize + 6 - loot.rowGap -- overflow count
    local first = showFeed and feedStep + extra + 8 or 0
    local stack = room >= bottom + two + first
    if showFeed then
        local limit = room - (stack and showRolls and two + 8 or 0)
        loot.feedY = bottom
        loot.feedRows = math.min(3, math.max(1, math.floor((limit - loot.feedY - extra) / feedStep)))
        bottom = loot.feedY + loot.feedRows * feedStep + extra + 8
    end
    if not showRolls then return end
    if stack then
        rolls.y = bottom
        rolls.maxRows = math.min(4, math.floor((room - bottom + rolls.rowGap) / step))
        return
    end
    -- Never cover the target, announcement banner or center with roll buttons.
    -- The right column fits two decisions at 90%. Additional actionable rolls
    -- stay with the native window, as in LootRolls.SelectRows.
    rolls.point, rolls.x, rolls.growth = 9, -32, 2
    rolls.width, rolls.scale, rolls.maxRows = 320, 90, 2
    return rolls, math.ceil(two * rolls.scale / 100) + 10
end

-- Keep the full quest list and two readable meter headings. Reduce the map
-- only by the missing height. The footer and tracker already dock to it.
local function FitWayfarerMap(modules, viewport, gap)
    local map, tracker = modules.minimap, modules.objectives
    if not map or map.enabled == false or not tracker or tracker.enabled == false then return end
    local meter = modules.damageMeter
    local minimum = meter and meter.enabled ~= false and 148 or 8
    local missing = math.ceil(-tracker.y + 220 + gap + minimum - viewport.height)
    if missing > 0 then
        local shrink = math.min(missing, math.max(0, map.size - 178))
        map.size, tracker.y = map.size - shrink, tracker.y + shrink
    end
end

-- Preview and install both work on a private copy. Reserve the right column
-- below the map, footer and quest list, and leave the centered action rows clear.
function Layout.PrepareWayfarer(modules, viewport)
    local rolls, gap = WayfarerLoot(modules, viewport)
    gap = gap or 6
    if rolls then FitWayfarerMap(modules, viewport, gap) end
    local meter, tracker = modules.damageMeter, modules.objectives
    if not meter or meter.enabled == false then
        if rolls then
            rolls.y = 15
            if tracker then
                local remaining = viewport.height + tracker.y - gap - 8
                tracker.height = math.min(tracker.height, math.max(220, math.floor(remaining / 10) * 10))
            end
        end
        return
    end
    local width = math.min(290, math.max(150, math.floor(viewport.width / 2) - 214 - 16 + meter.w1X))
    local top = tracker and tracker.enabled ~= false and -tracker.y or 0
    local reserved = top > 0 and top + 220 + gap or 0
    if rolls and top == 0 then reserved = 336 + gap end
    local available = (viewport.height - reserved - meter.w1Y - meter.w2AnchorGap) / 2
    local header = meter.headerHeight + 2 - meter.barSpacing
    local step = meter.barHeight + meter.barSpacing
    local rows = math.max(2, math.min(7, math.floor((available - header) / step)))
    local height = header + rows * step
    meter.w1Width, meter.w2Width = width, width
    meter.w1Height, meter.w2Height = height, height
    meter.w2Y = meter.w1Y + height + meter.w2AnchorGap
    if rolls then rolls.y = math.ceil((meter.w2Y + height + 5) * 100 / rolls.scale) end
    if top > 0 then
        local remaining = viewport.height - meter.w2Y - height - top - gap
        tracker.height = math.min(tracker.height, math.max(220, math.floor(remaining / 10) * 10))
    end
end

local LEGACY_TEXTS = { enabled = true, bar1Enabled = true, bar1Point = 8, bar1X = 0,
    bar1Y = 170, bar1Height = 26, bar1Layout = 1, bar1FullScreen = false, bar1Dock = 1, bar1Vertical = false }
local LEGACY_METERS = { enabled = true, windowCount = 2, w1X = 0, w2X = -260,
    w1Y = 0, w2Y = 0, w1Width = 260, w2Width = 260, w1Height = 170, w2Height = 170 }
local LEGACY_MENU = { positionPreset = "custom", layoutMode = "owned", layoutPoint = "BOTTOMRIGHT",
    layoutRelativePoint = "BOTTOMRIGHT", layoutX = -522, layoutY = 0,
    orientation = "vertical", buttonsPerLine = 6, scale = 0.7, spacing = 5, padding = 5,
    buttonSize = 30, iconSize = 22, growth = "LEFT_UP" }

local function Matches(values, expected)
    if not values then return false end
    for key, value in pairs(expected) do
        if values[key] ~= value then return false end
    end
    return true
end

-- Repair only the old installer's complete, untouched paired panel.
-- A moved, resized or disabled group remains the player's choice.
function Layout.IsLegacyPanel(modules, skinProfile)
    local texts = modules and modules.dataTexts
    local menu = skinProfile and skinProfile.icons and skinProfile.icons.microMenu
    return skinProfile and skinProfile.enabled == true and Matches(texts, LEGACY_TEXTS) and texts.bar1Width == 522
        and Matches(modules.damageMeter, LEGACY_METERS) and Matches(menu, LEGACY_MENU)
end
