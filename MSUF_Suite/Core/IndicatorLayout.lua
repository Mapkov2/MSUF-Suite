local _, Suite = ...
local max, min, floor = math.max, math.min, math.floor

-- The installer must know the flight display's actual dimensions even
-- when the Quality of Life addon has never been loaded.
local function ContentTop(c) return c.displayStyle == 2 and -4 or -max(29, c.fontSize + 17) end
local function BarHeight(c, kind)
    local height = c[kind .. "Height"]
    return height and height > 0 and height or c.barHeight
end
local function RowHeight(c, kind)
    local height = BarHeight(c, kind or "vigor")
    if kind == "vigor" and c.vigorDisplay == 2 then height = 45 * (c.gemScale or 100) / 100 end
    return c.fontSize + height + 7 + c.rowGap
end
local function SurgeSize(c)
    return c.surgeAutoSize ~= false and BarHeight(c, "vigor") * 2.8 or (c.surgeSize or 28)
end

local function DisplayHeight(c)
    local contentTop = ContentTop(c)
    local surgeHeight = max(49, c.fontSize + SurgeSize(c) + 10)
    local y = contentTop
    if c.showSecondWind then y = y - RowHeight(c, "wind") end
    if c.showVigor then y = y - RowHeight(c, "vigor") end
    if c.showSpeed then y = y - RowHeight(c, "speed") end
    return max(-y + 10, c.showWhirlingSurge and (-contentTop + surgeHeight + 10) or 0)
end

-- A centered flight HUD shares the top lane with the XP bar and the
-- reminder row. Both setup and reset use the same fitted coordinates.
local function ClearTop(c, view, height, scale, row, width, rowHeight)
    if not row.enabled or row.point ~= 2 or not width or not rowHeight then return end
    if math.abs(c.x * scale - row.x) >= (c.width * scale + width) / 2 then return end
    local top = view.height / 2 - (c.y + height / 2) * scale
    local bottom = rowHeight - row.y
    if top < bottom + 6 and top + height * scale > -row.y then
        c.y = min(c.y, floor((view.height / 2 - bottom - 6) / scale - height / 2))
    end
end

local function FitCenter(c, view, modules)
    if not c or not c.point or Suite.AnchorPoints[c.point] ~= "CENTER" then return end
    local height = modules and DisplayHeight(c) or c.height
    local scale = c.scale / 100
    local x = max(0, floor((view.width / scale - c.width) / 2) - 2)
    local y = max(0, floor((view.height / scale - height) / 2) - 2)
    c.x, c.y = max(-x, min(c.x, x)), max(-y, min(c.y, y))
    if not modules then return end
    local xp, buffs = modules.xpBar, modules.buffReminders
    if xp and xp.width and xp.height then
        local k = xp.scale / 100
        ClearTop(c, view, height, scale, xp, xp.width * k, xp.height * k)
    end
    if buffs and buffs.size and buffs.columns then
        local count = min(4, buffs.columns)
        ClearTop(c, view, height, scale, buffs, buffs.size * count + buffs.spacing * (count - 1), buffs.size)
    end
    c.y = max(-y, c.y)
end

-- The exported group indicator used a single desktop's center offset. Its
-- clamped bottom-left location overlapped the chat, tracker or action bars.
-- Use the free space by the top reminders, also when resetting a preset.
local function FitSetup(m, view, layout)
    local chat, rolls = m.chat, m.lootRolls
    -- Input fitting can raise the whole chat after the initial loot placement.
    -- Bottom-left rolls must start above its tabs and their attached counter.
    local battle = m.battleRes
    if chat and chat.enabled and chat.lockWindowPosition and chat.lockWindowSize
        and battle and battle.enabled and battle.anchorTarget == 2 then
        local chrome = chat.windowY + chat.tabHeight + chat.tabY + 5 + battle.height
        if layout == "modernDark" and view.width < 1340 then
            -- The pet extends over the first tab. Leave four units below it.
            chat.windowHeight = math.min(chat.windowHeight, Suite.Presets.ModernPanelHeight(view) + 48 - chrome)
        end
        if rolls and rolls.point == 7 then
            -- The raid grid already bounds the other side of the loot stack.
            local room = math.floor(rolls.y * rolls.scale / 100) - chrome - 5
            chat.windowHeight = math.max(80, math.min(chat.windowHeight, room))
        end
    end

    local c = m.groupBloodlust
    if c and c.point == 5 and c.scale then
        local x, y = 12, 10
        if layout == "nexus" or layout == "wayfarer" then x = 184
        elseif layout == "deck" then x = 210 -- leave the left chat tabs exposed
        elseif layout == "modernDark" then y = 40
        elseif layout == "preMidnight" then y = 104
        elseif layout == "yulu" and chat then
            x = chat.windowX - chat.padding
            y = view.height - chat.windowY + chat.padding + 8
        end
        local k = 100 / c.scale
        c.point, c.x, c.y = 1, math.floor(x * k + .5), -math.floor(y * k + .5)
    end
    local range = m.targetDistance
    if range and range.attachTarget then
        -- Use the gap under the cast on Modern Dark. Wayfarer leaves
        -- 21 pixels between the target and its cast, above target-of-target.
        if layout == "modernDark" then range.attachY, range.width, range.fontSize = -38, 80, 14
        elseif layout == "wayfarer" then range.attachY, range.fontSize = -1, 11 end
    end
end

local function Fit(modules, view)
    FitCenter(modules.skyriding, view, modules)
    FitCenter(modules.groupBloodlust, view)
end

Suite.IndicatorLayout = {
    BarHeight = BarHeight, RowHeight = RowHeight, ContentTop = ContentTop,
    SurgeSize = SurgeSize, DisplayHeight = DisplayHeight, Fit = Fit, FitSetup = FitSetup,
}
