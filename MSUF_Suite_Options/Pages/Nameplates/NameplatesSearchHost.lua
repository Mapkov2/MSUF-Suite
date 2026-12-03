local _, P = ...
-- MSUF's menu search on the Nameplates page (plan D12): the shared editor
-- search feed (Menu/EditorSearchHost.lua: one row per setting and per part
-- from the registry, every hit revealed once through P.NameplatesNav, old
-- section ids through the registry's LegacySection). The nameplate parts:
-- MSUF's Fonts page keeps the Suite's text settings while the shared font is
-- in use, and the aura DoT actions (MSUF's search actions, old links) name
-- the DoT colors editor's setting.
local ID, PAGE = "nameplates", "suite_nameplates"
local mod = P.EditorShell.Module(ID)
local Host = P.EditorSearchHost.New(mod)
P.NameplatesSearchHost = Host
local A = mod.adapter

local dotActions
function A.TargetKey(target)
    if not target.controlId then return nil end
    if not dotActions then
        dotActions = {}
        for _, action in ipairs({ "action.auraSpec", "action.auraSuggestion", "action.auraCustom", "action.auraSample",
            "action.flameShock" }) do
            local id = P.Meta(PAGE, ID, action, "action", PAGE .. "_auraWorkspace").controlId
            if id then dotActions[id] = true end
        end
    end
    return dotActions[target.controlId] and "enemyAuraColorsData" or nil
end

function A.Redirect(target)
    return P.NameplateFonts.TargetForSetting(target.settingKey)
end
