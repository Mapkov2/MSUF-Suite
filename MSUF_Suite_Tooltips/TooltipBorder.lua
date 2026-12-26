local _, P = ...
local NS, S, Chrome = P.NS, P.Suite, P.TooltipChrome

-- Colors the border of Blizzard's main tooltip by item quality or by the
-- unit's class or reaction. The color is chosen once per tooltip build, from
-- the item link of the tooltip data or the unit token (TooltipLines.lua), and
-- given back when the tooltip clears or hides, and when the helper stops.
-- The tooltip chrome receives the override. Without it, or while combat
-- protects the tooltip, this helper colors and restores Blizzard's border directly.
local B = {}
S.TooltipBorder = B
-- Values of the "Tooltip border color" choice (1 keeps the border as it is).
local ITEMS, UNITS, BOTH = 2, 3, 4
local SKIN, NATIVE = "skin", "native"
local painted = setmetatable({}, { __mode = "k" })
-- Blizzard's border color before ours: r, g, b, alpha.
local native = setmetatable({}, { __mode = "k" })

local function ItemColor(data)
    local link = S.PublicText(data.hyperlink)
    if not link then return end
    local quality = C_Item.GetItemQualityByID(link)
    if not S.Finite(quality) then return end
    local r, g, b = C_Item.GetItemQualityColor(quality)
    if S.Finite(r) and S.Finite(g) and S.Finite(b) then return r, g, b end
end

-- Players take their class color, every other unit its reaction color.
local function UnitColor(unit)
    local player = UnitIsPlayer(unit)
    if not S.Public(player) then return end
    local color
    if player then
        local _, class = UnitClass(unit)
        class = S.PublicText(class)
        color = class and RAID_CLASS_COLORS[class]
    else
        local reaction = UnitReaction(unit, "player")
        color = S.Finite(reaction) and FACTION_BAR_COLORS[reaction]
    end
    if color then return color.r, color.g, color.b end
end

local function PaintNative(tooltip, r, g, b)
    local slice = tooltip.NineSlice
    if not NS.Safety.CanAccessFrame(slice) then return false end
    local red, green, blue, alpha = slice:GetBorderColor()
    if not (S.Finite(red) and S.Finite(green) and S.Finite(blue) and S.Finite(alpha)) then return false end
    local previous = native[tooltip] or {}
    previous[1], previous[2], previous[3], previous[4] = red, green, blue, alpha
    native[tooltip] = previous
    slice:SetBorderColor(r, g, b, alpha)
    return true
end

function B.Restore(tooltip)
    local owner = painted[tooltip]
    painted[tooltip] = nil
    if not owner or not NS.Safety.CanAccessFrame(tooltip) then return end
    if Chrome then Chrome.TintEdge(tooltip) end
    if owner == NATIVE then
        local slice, previous = tooltip.NineSlice, native[tooltip]
        if NS.Safety.CanAccessFrame(slice) then slice:SetBorderColor(previous[1], previous[2], previous[3], previous[4]) end
    end
end

local function Paint(tooltip, r, g, b)
    B.Restore(tooltip)
    if not (Chrome and Chrome.TintEdge(tooltip, r, g, b)) and PaintNative(tooltip, r, g, b) then
        painted[tooltip] = NATIVE
    elseif Chrome then
        painted[tooltip] = SKIN
    end
end

-- mode is the "Tooltip border color" choice: item tooltips take theirs in
-- the item and both modes, unit tooltips in the unit and both modes.
function B.Item(tooltip, data, mode)
    if mode ~= ITEMS and mode ~= BOTH then return end
    local r, g, b = ItemColor(data)
    if r then Paint(tooltip, r, g, b) end
end

function B.Unit(tooltip, unit, mode)
    if mode ~= UNITS and mode ~= BOTH then return end
    local r, g, b = UnitColor(unit)
    if r then Paint(tooltip, r, g, b) end
end
