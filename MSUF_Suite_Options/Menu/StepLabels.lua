local _, P = ...
local M, Tr = P.M, P.Tr

-- Keep the spelling of player-facing names when the host normalizes internal keys for display.
P.TranslatedStepLabel = P.Suite.HostBridge.MenuAction(M, "TranslatedHistoryLabel") or function(label) return label end

function P.SwitchStepLabel(name, on, scope)
    local prefix = scope and Tr(scope) .. ", " or ""
    return P.TranslatedStepLabel(prefix .. Tr(name) .. ": " .. Tr(on and "On" or "Off"))
end

-- A rule's value as its row shows it: On or Off, the choice's text, the number; nil for a color (the swatch is the value)
-- and for a value its list does not hold.
function P.RuleValueText(id, rule, value)
    if rule.color then return nil end
    if rule.choices then
        -- A stored choice is its index in rule.choices (a two-choice switch stores true or false); Controls.lua ChoiceValues.
        if type(rule.default) == "boolean" then value = value == true and 2 or 1 end
        local text = rule.choices[value]
        return text and (rule.choicePrefix and rule.choicePrefix[value] or "") .. Tr(text) or nil
    end
    if rule.font or rule.texture or rule.border then
        local list = rule.font and P.FontValues or rule.border and P.BorderValues or P.TextureValues
        for _, item in ipairs(list(value, rule.defaultLabel)) do
            if item.value == value then return item.text end
        end
        return nil
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) ~= "number" then return nil end
    if id == "chat" and (rule.key == "tabFontSize" or rule.key == "fontSize") and value <= 0 then return Tr("Default") end
    if value ~= math.floor(value) then return string.format("%.2f", value) end
    return tostring(value)
end

-- A setting's undo step (P.Set, on a host with M.HistoryStepLabel) reads as core names its steps,
-- "<page>, <setting>: <new value>": the host builds the text once, when the step is recorded.
function P.RuleStepLabel(id, key, value)
    local page = P.catalog[id]
    local rule = page.rules[key]
    return M.HistoryStepLabel(function() return Tr(page.title) end, Tr(rule.label), nil,
        function() return P.RuleValueText(id, rule, value) end)
end
