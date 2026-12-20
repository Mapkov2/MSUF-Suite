-- The Bags look cards' pictures (Pages/Bags/BagsLooks.lua Paint) on the Bags runtime and the menu preview's
-- own kit (BagsPreview.lua): each card draws a small bag window in its look's colors (header and accent line),
-- twelve slots with the sample's items and two empty ones, the free count and gold, never the side panel,
-- and a repaint reuses the same frames. Current look (no values) draws the saved settings.
-- usage: lua suite_bags_look_pictures_contract.lua <root> [flavor]
local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local W = H.New(root, { client = arg[2] or "Mainline" })
local P = { S = W.S, PreviewConfig = W.S.Config, Suite = W.NS, Tr = function(s) return s end, catalog = { bags = W.NS.SuiteCatalog.bags },
    T = { colors = { text = { 1, 1, 1 }, accent = { .2, .8, .7 } } }, HM = { SkipHistoryCheckpoint = function() end },
    Combat = function() return false end, StylePreviewFont = function() end,
    SetTranslatedText = function(label, text) label:SetText(text) end }
P.Text = function(parent, text, x, y, width)
    local region = parent:CreateFontString(nil, "OVERLAY")
    region:SetText(text)
    region:SetHeight(12)
    region:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    region:SetWidth(width)
    return region
end
P.M = { AddTooltip = function() end, TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end }
P.W = {}
for _, file in ipairs({ "Workspace", "PreviewInteraction", "PreviewCanvas" }) do
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/" .. file .. ".lua"))("Options", P)
end
local ui = { width = 720, selected = "bags", spec = { height = 220 }, header = CreateFrame("Frame", nil, UIParent),
    ctx = { wrapper = CreateFrame("Frame", nil, UIParent), refreshers = {} }, Focus = function() return true end }
ui.header:SetSize(720, 220)
for _, file in ipairs({ "BagsPreview", "BagsPreviewList", "BagsPreviewReagent", "BagsLooks" }) do
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Bags/" .. file .. ".lua"))("Options", P)
end
P.BuildBagsMenuPreview(ui)
P.BagsAdapter = { preview = { preview = ui.bagsPreview } }
local Looks = P.BagsLooks
local config = W.S.Config("bags")
config.windowPresentation = W.NS.BagsPresentation.PANEL

config.backpackBorderStyle, config.backpackBorderColor = W.NS.BagsBorderStyle.CUSTOM, "286da3"
config.backpackBorderWidth, config.backpackBorderOpacity = 4, 67

local function Hex(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
local function Near(color, r, g, b, lift)
    lift = lift or 0
    return color and math.abs(color[1] - r - lift) < .01 and math.abs(color[2] - g - lift) < .01
        and math.abs(color[3] - b - lift) < .01
end

local cards = Looks.Cards()
assert(#cards == 5, "five looks besides Current look")
local function CheckPicture(name, frame, colors)
    local mini = assert(frame.bagsMini, name .. ": no bag window picture")
    assert(mini.slots[1].level:GetPoint(1) == "BOTTOM", "card item levels cover the upper marks")
    local t = mini.chrome
    local br, bg, bb = Hex(colors.backgroundColor)
    local ar, ag, ab = Hex(colors.accentColor)
    assert(Near(t[3].color, br, bg, bb, .025), name .. ": the header is not drawn in the look's background color")
    assert(Near(t[4].color, ar, ag, ab), name .. ": the accent line is not the look's accent color")
    -- At card size the look shows as a full accent line along the top, on the preview's stone.
    assert(Near(mini.accent.color, ar, ag, ab) and mini.accent.color[4] == 1, name .. ": no full accent line on top")
    assert(mini.stone.texture and mini.stone.texture:find("dark_stone", 1, true), name .. ": the picture has no stone behind it")
    assert(t.panel ~= true, name .. ": the picture draws the side panel")
    assert(#mini.slots == 12, name .. ": not twelve slots")
    local items = Looks.snapshot.items
    for index, slot in ipairs(mini.slots) do
        if index <= 10 then
            assert(slot.icon:IsShown() and slot.icon.texture == items[index].icon, name .. ": slot " .. index .. " lacks its item")
        else
            assert(not slot.icon:IsShown(), name .. ": slot " .. index .. " is not empty")
        end
    end
    assert(mini.free:GetText() == "22 free" and t.goldLabel:GetText():find("12,345", 1, true), name .. ": no free count or gold")
    return mini
end
for _, card in ipairs(cards) do
    local frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(340, 118)
    local values = Looks.Values(card.key)
    assert(values and values.look == card.key, card.name .. ": no values")
    Looks.Paint(card, frame, values)
    local mini = CheckPicture(card.name, frame, values)
    assert(mini:GetScale() * mini:GetHeight() <= frame:GetHeight() - 4, "the accent touches the clipped edge")
    assert(mini.accent:GetHeight() * mini:GetScale() >= 2, "the accent line is thinner than two pixels")
    local edge = mini.chrome[8]
    assert(Near(edge.color, Hex(config.backpackBorderColor)) and edge:GetWidth() == config.backpackBorderWidth
        and edge.color[4] == config.backpackBorderOpacity / 100, card.name .. ": picture changed the saved border")
    Looks.Paint(card, frame, values)
    assert(frame.bagsMini == mini and #mini.slots == 12, card.name .. ": a repaint built a second picture")
end
-- Current look before a pick: the saved settings.
local frame = CreateFrame("Frame", nil, UIParent)
frame:SetSize(340, 118)
Looks.Paint({ key = "current" }, frame, nil)
CheckPicture("Current look", frame, config)
assert(config.windowPresentation == W.NS.BagsPresentation.PANEL, "a picture wrote the saved settings")
print(("suite bags look pictures contract (%s): %d cards"):format(arg[2] or "Mainline", #cards + 1))
