local _, NS = ...
local suite = assert(MSUFSuite, "MSUF_Suite is required")
NS.Host, NS.Suite = suite, suite.Suite
NS.Text, NS.Public, NS.String = suite.Text, suite.Public, suite.PublicText

function NS.Number(value)
    if suite.Finite(value) then return value end
end

function NS.CanOpenCharacter()
    local disabled = C_GameRules.IsGameRuleActive(Enum.GameRule.CharacterPanelDisabled)
    return NS.Public(disabled) and disabled == false
end

function NS.CanReplace(event)
    return not suite.InCombat(event) and not NS.Suite.GamepadUI() and NS.CanOpenCharacter()
end
