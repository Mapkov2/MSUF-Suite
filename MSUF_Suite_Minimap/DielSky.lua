local _, P = ...
local NS, S = P.NS, P.Suite
local MM = P.Minimap
local M = MM.M
-- A living sky inside WoW Forever's day/night ring. The painter is
-- MSUF_Suite/Core/MinimapSky.lua (the options preview draws the same sky);
-- this file lays it over Blizzard's ring while the suite map shows the ring
-- (Elements.lua LayoutDiel) and drives it. Hiding the sky brings Blizzard's
-- picture back.
-- Cost: one clock read every Sky.TICK seconds while the sky is visible, and a
-- repaint only when the game minute changed. The weather is read on the
-- weather event and zone transitions only, like the weather text in Info.lua.
-- Precipitation scrolls with native translation animations that play only
-- while the sky is visible and MSUF's reduced motion is off (the options
-- preview does the same); with it on, the weather stands still.
-- Retail has no ring, and the painter returns there before it defines Sky.
local Sky = NS.MinimapSky
-- The weather text's refresh events (Info.lua), plus the loading screen.
local WEATHER_EVENTS = { "WEATHER_CHANGED", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_ENTERING_WORLD" }

local sky, motionAllowed

local function SyncWeather(force)
    if not sky or not sky:IsVisible() then return end
    local allowed = not NS.HostBridge.MenuReducedMotion()
    if force or motionAllowed ~= allowed then
        motionAllowed = allowed
        Sky.ApplyWeather(sky, allowed)
    end
end

local function MotionPreferenceChanged() SyncWeather(false) end

local function Tick()
    if not sky or not sky:IsVisible() then return end
    MotionPreferenceChanged()
    Sky.Paint(sky)
    M.context:After(Sky.TICK, Tick)
end

local function WeatherChanged()
    if not sky or not sky:IsVisible() or not Sky.ReadWeather(sky) then return end
    SyncWeather(true)
    Sky.Paint(sky, true)
end

local function ListenWeather(wanted)
    for _, event in ipairs(WEATHER_EVENTS) do
        if wanted then MM.Listen(event, "sky", WeatherChanged) else MM.Unlisten(event, "sky") end
    end
end

local function Start()
    if not M.active then return end
    NS.HostBridge.SetMenuMotionObserver(MotionPreferenceChanged)
    Sky.ReadWeather(sky)
    SyncWeather(true)
    Sky.Paint(sky, true)
    M.context:After(Sky.TICK, Tick)
end

local function Stop()
    NS.HostBridge.SetMenuMotionObserver(nil)
    motionAllowed = nil
    if M.context then M.context:Cancel(Tick) end
    Sky.StopMotion(sky)
end

-- Elements.lua calls these when it places or parks Blizzard's ring.
function MM.ShowDielSky(ring)
    if not NS.Client.isForever or not Sky.Available() then return end
    if not sky then
        sky = Sky.Build(ring, S.CreateFrame, S.CreateTexture)
        sky:SetScript("OnShow", Start)
        sky:SetScript("OnHide", Stop)
    end
    if sky:GetParent() ~= ring then return end
    sky:SetFrameLevel(ring:GetFrameLevel() + 1)
    ListenWeather(true)
    local resized = Sky.Size(sky, ring)
    if not sky:IsShown() then
        sky:Show()
    elseif resized and sky:IsVisible() then
        SyncWeather(true)
        Sky.Paint(sky, true)
    end
end

function MM.HideDielSky()
    if not sky then return end
    ListenWeather(false)
    Stop()
    sky:Hide()
end
