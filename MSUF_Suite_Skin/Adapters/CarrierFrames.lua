local _, NS = ...

-- Retail 12.2, Gethe/wow-ui-source f12160a6, Blizzard_Deprecated_ArenaUI/
-- Deprecated_ArenaUI.lua:1-4,143-181. Only battleground objective carriers
-- use these five frames. Their bars, secure clicks and visibility stay native.
if NS.Client.isForever then return end
local Shared, Kit = NS.DeepWindowsShared, NS.AdapterKit
local track = { role = "status", shape = "continuous", radius = 2, inset = 0,
    allowImplicitProtected = true }

local function Apply(state)
    for i = 1, 5 do
        local prefix = "ArenaEnemyMatchFrame" .. i
        local frame = _G[prefix]
        if frame then
            local health, power = _G[prefix .. "HealthBar"], _G[prefix .. "ManaBar"]
            if health then Kit.Ensure(state, health, track) end
            if power then Kit.Ensure(state, power, track) end
            -- The button itself is explicitly protected: the frame that shows its border art carries the ring.
            Kit.PortraitBezel(NS.Safety.Read(_G[prefix .. "Texture"], "GetParent"), frame.classPortrait, state.owner, 2)
        end
    end
    return true
end

Shared.AddAddonSpec({
    addon = "Blizzard_Deprecated_ArenaUI",
    relevant = function() return Shared.CategoryEnabled("hud") end,
    ready = function() return _G.ArenaEnemyMatchFrame1 ~= nil end,
    apply = Apply,
})
