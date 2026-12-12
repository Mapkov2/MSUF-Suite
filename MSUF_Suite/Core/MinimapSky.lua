local _, NS = ...
-- WoW Forever's living day/night sky: one painter shared by the live minimap
-- (MSUF_Suite_Minimap/DielSky.lua lays it over Blizzard's ring and runs its
-- clock and weather events) and the minimap options preview
-- (MSUF_Suite_Options/Pages/Minimap/MinimapPreviewExtras.lua draws it on the
-- preview's ring without the minimap addon and plays its motion on the page's
-- preview driver).
-- Blizzard's ring (Blizzard_Minimap/Camelot/Diel.lua, upstream/forever
-- d9c22e32) shows one painted day or night picture and swaps it on
-- DIEL_CYCLE_CHANGED. The sky is a child frame of the ring that covers that
-- picture: the sun and the moon cross it from right to left with the game
-- clock (GetGameTime), the sky colours follow night, dawn, day and dusk, and
-- the zone's weather (C_Weather, the reader of the minimap's weather text)
-- lays rain, snow, sand or haze over it. A copy of Blizzard's ring atlas sits
-- on top, so the frame looks unchanged. Blizzard's own textures are never
-- touched. Precipitation scrolls with native translation animations that the
-- owner of the sky plays.
-- Retail has no ring: this file returns there, so neither the minimap nor the
-- preview builds a sky on Retail.
if not NS.Client.isForever then return end
local Finite, Public = NS.Finite, NS.Public
local Sky = {}
NS.MinimapSky = Sky
local MEDIA = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\"
-- The Suite's painted weather sun (MSUF_Suite/Media/Weather, also the
-- clear-weather icon of the weather text).
local SUN_ART = "Interface\\AddOns\\MSUF_Suite\\Media\\Weather\\Clear.tga"
-- Diel.lua DielFrameData: the ring is sized to its border atlas and the
-- picture to the day atlas.
Sky.RING_ATLAS = "UI-HUD-Minimap-Frame-Cycle"
local PICTURE_ATLAS = "UI-HUD-Minimap-DayCycle"
local WRAP = "CLAMPTOBLACKADDITIVE"
-- Seconds between two reads of the game clock while the sky shows: the game
-- clock has no event, and the sun moves about a pixel per quarter hour.
Sky.TICK = 60

-- Sky keyframes by game hour: sky top rgb, sky bottom rgb, star strength,
-- cloud rgb, cloud alpha. Paint interpolates between neighbours.
local NIGHT = { .02, .03, .12, .08, .10, .28, 1, .35, .38, .55, .22 }
local DAY = { .20, .45, .85, .60, .80, .98, 0, 1, 1, 1, .85 }
local KEYS = {
    { 0, NIGHT },
    { 4.5, NIGHT },
    { 5.25, { .08, .10, .30, .36, .22, .45, .7, .55, .45, .65, .35 } },
    { 6, { .22, .30, .62, .92, .58, .52, .15, 1, .76, .70, .6 } },
    { 7.5, DAY },
    { 17.5, DAY },
    { 18.5, { .22, .30, .65, .98, .55, .32, 0, 1, .70, .55, .7 } },
    { 19.75, { .12, .12, .38, .55, .28, .48, .45, .60, .45, .65, .4 } },
    { 21, NIGHT },
    { 24, NIGHT },
}
local CHANNELS = #NIGHT
local mix = {}

-- A body is centred at its peak hour, rises on the right and sets on the
-- left. Its centre crosses the rim `half` hours before and after the peak
-- (half of it shows), then it leaves quickly; size: of the sky width.
local SUN = { peak = 12, half = 6.25, size = .66 }
local MOON = { peak = 0, half = 5.5, size = .8 }
local LEAVE, ARC, LIFT = 1.5, .1, .06

-- WeatherType (upstream/forever WeatherConstantsDocumentation): 0 Clear,
-- 1 Rain, 2 Snow, 3 Sandstorm, 4 Miscellaneous. The client names no thunder,
-- so heavy rain (STORM_INTENSITY and above) gets the storm look and
-- Miscellaneous the haze. tint: rgb, alpha. art: the scrolling layer; fall
-- scrolls down, drift to the right; period: seconds per sky width.
local WEATHER = {
    [1] = { tint = { .32, .38, .50, .40 }, art = "SkyRain", fall = true, period = .55,
        color = { .80, .88, 1, .75 }, light = .7 },
    [2] = { tint = { .85, .90, 1, .22 }, art = "SkySnow", fall = true, period = 3.2,
        color = { 1, 1, 1, .95 }, light = .8 },
    [3] = { tint = { .80, .56, .26, .55 }, art = "SkySand", period = .9,
        color = { .95, .78, .50, .8 }, light = .55 },
    [4] = { tint = { .70, .70, .76, .45 }, art = "SkyHaze", period = 7,
        color = { .85, .86, .90, .6 }, light = .6 },
}
local STORM = { tint = { .12, .14, .22, .62 }, art = "SkyRain", fall = true, period = .4,
    color = { .78, .84, 1, .85 }, light = .3, flash = true }
local STORM_INTENSITY = .75
-- The far layer: the same art turned half a circle, fainter and slower.
local FAR_ALPHA, FAR_SLOWER = .5, 1.5

local function NewTexture(parent, ...) return parent:CreateTexture(...) end

local function Layer(sky, createTexture, layer, sublevel, file)
    local texture = createTexture(sky, nil, layer, nil, sublevel)
    if file then texture:SetTexture(file) else texture:SetColorTexture(1, 1, 1, 1) end
    texture:AddMaskTexture(sky.mask)
    return texture
end

-- A looping translation of one period; its offset follows the sky size.
local function Scroll(texture)
    local group = texture:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    texture.motion, texture.move = group, group:CreateAnimation("Translation")
end

-- A lightning flash every seven seconds: a quick strike, then a flicker.
local function Flash(texture)
    local group = texture:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    group:SetToFinalAlpha(false)
    local steps = { { 0, .8, .06, 5.5 }, { .8, 0, .3, 0 }, { 0, .45, .05, .1 }, { .45, 0, .45, 0 } }
    for i, step in ipairs(steps) do
        local alpha = group:CreateAnimation("Alpha")
        alpha:SetFromAlpha(step[1])
        alpha:SetToAlpha(step[2])
        alpha:SetDuration(step[3])
        alpha:SetStartDelay(step[4])
        alpha:SetOrder(i)
    end
    texture.motion = group
end

-- The sky of one ring: a hidden child frame covering the ring, mouse off.
-- createFrame/createTexture build its regions (the runtime passes its own
-- surface constructors); the client's by default.
function Sky.Build(ring, createFrame, createTexture)
    createTexture = createTexture or NewTexture
    local sky = (createFrame or CreateFrame)("Frame", nil, ring)
    sky:EnableMouse(false)
    sky:SetAllPoints(ring)
    sky:Hide()
    sky.diel = { minute = -1, size = 0, intensity = 0 }
    local mask = sky:CreateMaskTexture()
    mask:SetTexture(MEDIA .. "Circle.tga", WRAP, WRAP)
    mask:SetPoint("CENTER", sky, "CENTER")
    sky.mask = mask
    sky.base = Layer(sky, createTexture, "BACKGROUND", 0)
    sky.stars = Layer(sky, createTexture, "BACKGROUND", 1, MEDIA .. "SkyStars.tga")
    sky.stars:SetBlendMode("ADD")
    sky.moon = Layer(sky, createTexture, "BACKGROUND", 2, MEDIA .. "SkyMoon.tga")
    sky.sun = Layer(sky, createTexture, "BACKGROUND", 3, SUN_ART)
    sky.clouds = Layer(sky, createTexture, "BORDER", 0, MEDIA .. "SkyClouds.tga")
    sky.tint = Layer(sky, createTexture, "BORDER", 1)
    sky.tint:Hide()
    sky.far = Layer(sky, createTexture, "ARTWORK", 0, MEDIA .. "SkyRain.tga")
    sky.far.turned = true
    sky.near = Layer(sky, createTexture, "ARTWORK", 1, MEDIA .. "SkyRain.tga")
    sky.far:Hide()
    sky.near:Hide()
    Scroll(sky.far)
    Scroll(sky.near)
    sky.flash = Layer(sky, createTexture, "ARTWORK", 2)
    sky.flash:SetBlendMode("ADD")
    sky.flash:SetAlpha(0)
    sky.flash:Hide()
    Flash(sky.flash)
    sky.ring = createTexture(sky, nil, "OVERLAY", nil, 7)
    sky.ring:SetAtlas(Sky.RING_ATLAS)
    sky.ring:SetAllPoints(sky)
    for _, texture in ipairs({ sky.base, sky.stars, sky.tint, sky.flash }) do
        texture:SetPoint("CENTER", sky, "CENTER")
    end
    return sky
end

-- Whether the client has Blizzard's ring art.
function Sky.Available()
    return C_Texture.GetAtlasInfo(Sky.RING_ATLAS) ~= nil
end

-- The sky disc covers Blizzard's picture inside the ring; returns whether
-- its size changed.
function Sky.Size(sky, ring)
    local state = sky.diel
    local width = ring:GetWidth()
    if not Finite(width) or width <= 0 then return false end
    local info = C_Texture.GetAtlasInfo(PICTURE_ATLAS)
    local picture = info and Finite(info.width) and info.width > 0 and info.width or width
    local size = math.min(picture, width * .84)
    if size == state.size then return false end
    state.size = size
    for _, region in ipairs({ sky.mask, sky.base, sky.stars, sky.tint, sky.flash }) do region:SetSize(size, size) end
    sky.sun:SetSize(size * SUN.size, size * SUN.size)
    sky.moon:SetSize(size * MOON.size, size * MOON.size)
    sky.clouds:SetSize(size, size / 2)
    sky.clouds:ClearAllPoints()
    sky.clouds:SetPoint("BOTTOM", sky, "CENTER", 0, -size / 2)
    return true
end

local function Blend(hour)
    for i = 2, #KEYS do
        local after = KEYS[i]
        if hour <= after[1] then
            local before = KEYS[i - 1]
            local t = (hour - before[1]) / (after[1] - before[1])
            local a, b = before[2], after[2]
            for c = 1, CHANNELS do mix[c] = a[c] + (b[c] - a[c]) * t end
            return
        end
    end
end

local function PlaceBody(sky, texture, body, hour, alpha)
    local hours = (hour - body.peak + 12) % 24 - 12
    local u = hours / body.half
    local far = math.abs(u)
    local x = far <= 1 and far / 2 or .5 + (far - 1) * LEAVE
    if u > 0 then x = -x end
    if math.abs(x) >= .5 + body.size / 2 then
        texture:Hide()
        return
    end
    local size = sky.diel.size
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", sky, "CENTER", x * size, (LIFT - ARC * u * u) * size)
    texture:SetAlpha(alpha)
    texture:Show()
end

-- Repaints when the game minute changed (or force); the weather look dims
-- the sun, the moon and the stars and darkens the clouds.
function Sky.Paint(sky, force)
    local state = sky.diel
    local hour, minute = GetGameTime()
    if not Finite(hour) or not Finite(minute) or state.size <= 0 then return end
    local now = hour * 60 + minute
    if now == state.minute and not force then return end
    state.minute = now
    hour = now / 60
    Blend(hour)
    sky.base:SetGradient("VERTICAL", CreateColor(mix[4], mix[5], mix[6], 1), CreateColor(mix[1], mix[2], mix[3], 1))
    local look = state.look
    local light = look and look.light or 1
    local starAlpha = mix[7] * (look and .25 or 1)
    sky.stars:SetAlpha(starAlpha)
    sky.stars:SetShown(starAlpha > 0)
    PlaceBody(sky, sky.sun, SUN, hour, light)
    PlaceBody(sky, sky.moon, MOON, hour, math.min(1, light + .15))
    local shade = look and .7 or 1
    sky.clouds:SetVertexColor(mix[8] * shade, mix[9] * shade, mix[10] * shade)
    sky.clouds:SetAlpha(look and math.max(.9, mix[11]) or mix[11])
end

local function PlaceScroll(sky, texture, look, alpha, slower)
    local size = sky.diel.size
    texture:SetTexture(MEDIA .. look.art .. ".tga")
    -- Turned half a circle, slanted rain keeps its direction.
    if texture.turned then texture:SetTexCoord(1, 0, 1, 0) end
    texture:ClearAllPoints()
    -- Two periods long; one period of travel shows the same picture again.
    if look.fall then
        texture:SetSize(size, size * 2)
        texture:SetPoint("BOTTOM", sky, "CENTER", 0, -size / 2)
        texture.move:SetOffset(0, -size)
    else
        texture:SetSize(size * 2, size)
        texture:SetPoint("RIGHT", sky, "CENTER", size / 2, 0)
        texture.move:SetOffset(size, 0)
    end
    texture.move:SetDuration(look.period * slower)
    texture:SetVertexColor(look.color[1], look.color[2], look.color[3])
    texture:SetAlpha(look.color[4] * alpha)
    texture:Show()
end

function Sky.StopMotion(sky)
    sky.far.motion:Stop()
    sky.near.motion:Stop()
    sky.flash.motion:Stop()
end

-- The animation groups the shown weather plays: the far and the near layer
-- and, in a storm, the lightning; nothing while the sky shows no weather.
function Sky.Motion(sky)
    local state = sky.diel
    local look = state.look
    if not look or state.size <= 0 then return nil end
    return sky.far.motion, sky.near.motion, look.flash and sky.flash.motion or nil
end

-- Lays the current weather over the sky; play starts its motion (the owner
-- plays it only while the sky is visible).
function Sky.ApplyWeather(sky, play)
    Sky.StopMotion(sky)
    local state = sky.diel
    local look = state.look
    if not look or state.size <= 0 then
        sky.tint:Hide()
        sky.far:Hide()
        sky.near:Hide()
        sky.flash:Hide()
        return
    end
    local strength = .45 + .55 * state.intensity
    local tint = look.tint
    sky.tint:SetVertexColor(tint[1], tint[2], tint[3])
    sky.tint:SetAlpha(tint[4] * strength)
    sky.tint:Show()
    PlaceScroll(sky, sky.far, look, FAR_ALPHA * strength, FAR_SLOWER)
    PlaceScroll(sky, sky.near, look, strength, 1)
    sky.flash:SetShown(look.flash == true)
    if not play then return end
    local far, near, flash = Sky.Motion(sky)
    far:Play()
    near:Play()
    if flash then flash:Play() end
end

local function Look(kind, intensity)
    if kind == 1 and intensity >= STORM_INTENSITY then return STORM end
    return WEATHER[kind]
end

-- The zone's weather record. WoW Forever has C_Weather; the core TOC also
-- declares 12.1.0, which lacks it, and the structure gate does not see this
-- file's Retail return, so the read stays guarded (none reads as clear).
local function CurrentWeather()
    if not C_Weather or not C_Weather.GetCurrentWeather then return nil end
    return C_Weather.GetCurrentWeather()
end

-- Reads the zone's weather; returns whether the weather look changed.
function Sky.ReadWeather(sky)
    local state = sky.diel
    local kind, intensity = 0, 0
    local info = CurrentWeather()
    if Public(info) and type(info) == "table" then
        if Finite(info.type) then kind = info.type end
        if Finite(info.intensity) then intensity = math.min(1, math.max(0, info.intensity)) end
    end
    local look = Look(kind, intensity)
    if look == state.look and math.abs(intensity - state.intensity) < .05 then return false end
    state.look, state.intensity = look, intensity
    return true
end
