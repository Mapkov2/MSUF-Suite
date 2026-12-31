local _, NS = ...

-- Which loaded addon already does a module's job. A module names those addons in its catalog entry (conflicts, by
-- folder). Most of them have one job, so being loaded is the answer. The addons below are whole interfaces with a
-- switch per part, and a player who turned a part off there wants the Suite's.
-- Each check returns false when that part is off, and anything else keeps the entry's plain meaning: a missing
-- table or a renamed key means the other addon still owns the part.
local Client, Dispatch = NS.Client, NS.Dispatch

-- Follows a path of keys through another addon's settings; nil where the path breaks.
local function Read(value, ...)
    for i = 1, select("#", ...) do
        if NS.IsSecret(value) or type(value) ~= "table" then return nil end
        value = value[select(i, ...)]
    end
    if NS.IsSecret(value) then return nil end
    return value
end

local PARTS = {
    GW2_UI = function(id)
        if id == "lootRolls" then return Read(_G.GW2_ADDON, "settings", "skins", "lootRoll", "enabled") end
        return Read(_G.GW2_ADDON, "settings", id, "enabled")
    end,
    SpartanUI = function(id)
        local SUI = _G.SUI
        if id == "actionbars" then
            return SUI:GetModule("Handler.BarSystem"):GetEffectiveSystem() == "SpartanUI"
        end
        -- On Retail its plates stay off until the player picks a style, and nothing public tells whether one was:
        -- after that its plates cover the Suite's until the player switches one of them off.
        if id == "nameplates" and not Client.isForever then return false end
        return SUI:IsModuleEnabled(id == "chat" and "Chatbox" or id == "minimap" and "Minimap" or "Nameplates")
    end,
    LUI = function(id)
        local name = id == "bags" and "Bags" or id == "chat" and "Chat" or id == "minimap" and "Minimap" or "Tooltip"
        return _G.LUI:GetModule(name):IsEnabled()
    end,
    -- Only the loot rolls: ElvUI's other entries stay blocked as a whole.
    ElvUI = function(id)
        if id == "lootRolls" then return Read(_G.ElvUI, 1, "private", "general", "lootRoll") end
    end,
    -- Its bags are off until the player turns them on.
    NaowhForever_Bags = function() return _G.NaowhForever.Bags.On() end,
    ArcUI = function()
        -- WoW Forever has a bridge addon of the same folder name that owns no icons.
        if Client.isForever then return false end
        return Read(_G.ArcUIDB, "global", "cdmStylingEnabled")
    end,
}

-- The folder name of the loaded addon that owns this module's job, or nil.
function NS.ModuleConflict(spec)
    for i = 1, #spec.conflicts do
        local name = spec.conflicts[i]
        if Client.IsAddOnLoaded(name) then
            local part = PARTS[name]
            if not part or Dispatch(part, spec.id) ~= false then return name end
        end
    end
end
