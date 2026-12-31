-- FarmHud borrows the map for its full-screen view: it calls the map's own methods past every hook on the frame,
-- changes rotateMinimap while it opens and gives the map back when it closes. The Suite leaves the map alone
-- meanwhile and applies its own place, with anything that changed, afterwards.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local function equal(actual, expected, why)
    assert(actual == expected, (why or "value") .. ": " .. tostring(actual) .. " ~= " .. tostring(expected))
end
local client = assert(arg[2], "client required")
-- A loaded client with a FarmHud that opens and closes the way the addon does.
local function New(rotation)
    local W = H.New(root, client, { beforeModules = function(W)
        W.iconWidths = {}
        W.G.LibStub = { GetLibrary = function(_, name)
            return name == "LibDBIcon-1.0" and { GetButtonList = function() return { "Kept" } end,
                Refresh = function() W.iconWidths[#W.iconWidths + 1] = W.map:GetWidth() end } or nil
        end }
    end })
    W.editModeReady, W.cvars.rotateMinimap = true, rotation
    local map = W.map
    local class = getmetatable(map).__index
    local function Raw(name, ...)
        return (type(class) == "table" and class[name] or class(map, name))(map, ...)
    end
    local function Rotate(value)
        if rotation == "1" then return end
        W.cvars.rotateMinimap = value
        W.Event("CVAR_UPDATE", "rotateMinimap", value)
    end
    local hud, home, width, height = W.G.CreateFrame("Frame", "FarmHud", W.G.UIParent)
    hud:Hide()
    W.G.FarmHud = hud
    hud:SetScript("OnHide", function()
        Rotate("0")
        Raw("SetParent", home)
        Raw("SetSize", width, height)
        Raw("ClearAllPoints")
        Raw("SetPoint", "CENTER", home, "CENTER", 0, 0)
    end)
    local function Open()
        home, width, height = map:GetParent(), map:GetSize()
        hud:Show()
        Raw("SetParent", hud)
        Raw("ClearAllPoints")
        Raw("SetPoint", "CENTER", hud, "CENTER", 0, 0)
        Raw("SetSize", 900, 900)
        Rotate("1")
        W.Step()
    end
    return W, hud, Open
end
for _, rotation in ipairs({ "0", "1" }) do
    for _, resize in ipairs({ false, true }) do
        local why = client .. ", rotation " .. rotation .. (resize and ", resized" or "")
        local W, hud, Open = New(rotation)
        H.Enable(W, { captured = true, collectButtons = false })
        W.Step()
        local map, MM = W.map, W.MM
        local width = map:GetWidth()
        equal(map:GetParent(), MM.clip, why .. ": the Suite holds the map before the HUD opens")
        for _ = 1, 2 do
            Open()
            if resize then W.S.Set("minimap", "size", 250) W.Step() end
            equal(map:GetParent(), hud, why .. ": the open HUD keeps the map")
            equal(map:GetWidth(), 900, why .. ": the open HUD keeps its size")
            for i = 1, #W.iconWidths do assert(W.iconWidths[i] < 900, why .. ": map icons were laid out around the HUD") end
            hud:Hide()
            W.iconWidths = {}
            W.Step()
            assert(#W.iconWidths > 0 or not resize, why .. ": map icons were not laid out again")
            equal(W.iconWidths[#W.iconWidths] or map:GetWidth(), math.max(MM.width, MM.height), why .. ": map icons were laid out at a wrong size")
            equal(map:GetParent(), MM.clip, why .. ": the Suite has the map back")
            equal(map:GetWidth(), math.max(MM.width, MM.height), why .. ": the map has the Suite's size")
            assert(W.M.mapOwned, why .. ": the Suite gave the map up")
        end
        if resize then assert(map:GetWidth() ~= width, why .. ": the new size was lost") end
    end
    -- Switched off under the open HUD: the HUD closes first, so the map ends where Blizzard had it.
    local W, hud, Open = New(rotation)
    local native = W.map:GetParent()
    H.Enable(W, { captured = true })
    W.Step()
    Open()
    W.S.Set("minimap", "enabled", false)
    W.Step()
    equal(hud:IsShown(), false, "switched off: the HUD closed")
    equal(W.map:GetParent(), native, "switched off: the map is back in Blizzard's frame")
    -- Switched on under the open HUD: the map is taken, and its size imported, only after the HUD closed.
    W, hud, Open = New(rotation)
    native = W.map:GetParent()
    Open()
    H.Enable(W, {})
    W.Step()
    equal(W.map:GetParent(), hud, "switched on: the open HUD keeps the map")
    hud:Hide()
    W.Step()
    equal(W.map:GetParent(), W.MM.clip, "switched on: the Suite takes the map afterwards")
    assert(W.M.config.size < 600, "switched on: the HUD's size was imported")
    W.S.Set("minimap", "enabled", false)
    W.Step()
    equal(W.map:GetParent(), native, "switched off later: the map is back in Blizzard's frame")
end
print("suite minimap FarmHud: map left to the open HUD, placed again afterwards, on and off under the open HUD")
