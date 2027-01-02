local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
-- "Show unexplored areas": the pictures of undiscovered areas, darker, below
-- Blizzard's own explored pictures. Painted once per opened map; nothing runs
-- per frame and Blizzard's pins stay untouched.
local Reveal = {}
P.ForeverMapReveal = Reveal
local maps = P.ForeverMapRevealData
local TILE = 256
local textures, frame, painted, brightness = {}, nil, nil, nil

-- The used part of a tile and the power of two its file is stored in.
local function Extent(rest)
    local used, file = math.min(rest, TILE), 16
    while file < used do file = file * 2 end
    return used, used / file
end

local function Paint(data)
    local count = 0
    for picture in data:gmatch("[^;]+") do
        local read = picture:gmatch("%d+")
        local width, height, left, top = tonumber(read()), tonumber(read()), tonumber(read()), tonumber(read())
        for y = 0, height - 1, TILE do
            local h, bottom = Extent(height - y)
            for x = 0, width - 1, TILE do
                local w, right = Extent(width - x)
                count = count + 1
                local texture = textures[count]
                if not texture then
                    texture = S.CreateTexture(frame, nil, "ARTWORK")
                    textures[count] = texture
                end
                texture:SetSize(w, h)
                texture:SetTexCoord(0, right, 0, bottom)
                texture:SetPoint("TOPLEFT", left + x, -(top + y))
                texture:SetTexture(tonumber(read()), nil, nil, "TRILINEAR")
                texture:Show()
            end
        end
    end
    for i = count + 1, #textures do textures[i]:Hide() end
end

local function Level(map)
    for pin in map:EnumeratePinsByTemplate("MapExplorationPinTemplate") do
        local level = pin:GetFrameLevel()
        return S.Finite(level) and math.max(0, level - 1) or nil
    end
end

function Reveal.Refresh(map, config, mapID)
    local data = config.unexplored and maps[mapID]
    local level = data and Level(map)
    if not level then
        if frame then frame:Hide() end
        return
    end
    if not frame then
        frame = S.CreateFrame("Frame", nil, map:GetCanvas())
        frame:SetAllPoints()
        frame:EnableMouse(false)
    end
    frame:SetFrameLevel(level)
    if painted ~= mapID then
        painted, brightness = mapID, nil
        Paint(data)
    end
    if brightness ~= config.unexploredBrightness then
        brightness = config.unexploredBrightness
        local shade = brightness / 100
        for i = 1, #textures do textures[i]:SetVertexColor(shade, shade, shade) end
    end
    frame:Show()
end

function Reveal.Hide()
    if frame then frame:Hide() end
end
