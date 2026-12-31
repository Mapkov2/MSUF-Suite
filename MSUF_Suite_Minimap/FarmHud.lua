local _, P = ...
local MM = P.Minimap
-- FarmHud shows the map in its own full-screen frame and gives it back when it closes. It calls the map's methods
-- past the hooks in Host.lua, so ask who holds the map: placing it while the HUD is open would empty the HUD.
local hooked = false
function MM.HeldByFarmHud(map)
    local hud = _G.FarmHud
    if not hud or map:GetParent() ~= hud then return false end
    if not hooked then
        hooked = true
        hud:HookScript("OnHide", function()
            MM.Queue("claim")
            MM.Queue("mask")
        end)
    end
    return true
end
-- Before the Suite lets go of the map: the HUD would later hand it back to the Suite's hidden frame.
function MM.CloseFarmHud()
    local map = _G.Minimap
    if MM.Usable(map) and MM.HeldByFarmHud(map) then _G.FarmHud:Hide() end
end
