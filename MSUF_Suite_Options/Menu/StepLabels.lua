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

-- Keep units on both ends of a change, including the individual lines of a multi-bar copy.
local PIXEL_FIELDS = {
    Size = true, Spacing = true, KeybindSize = true, MacroSize = true, CountSize = true, CooldownSize = true,
    LeftEndcapSize = true, RightEndcapSize = true,
}
function P.StepValue(id, rule, value)
    if P.Suite.IsSecret(value) then return nil end
    local text = P.RuleValueText(id, rule, value)
    if text and id == "actionbars" and type(value) == "number" and PIXEL_FIELDS[rule.key:match("^bar%d+(.+)$")] then
        return text .. " px"
    end
    return text
end

-- Only a standalone write owns a step. Never capture or format intermediate values of a drag.
-- Read the committed value, since a destination can have a narrower range than its source.
function P.RuleStepLabel(id, key, place)
    local page = P.catalog[id]
    local rule = page.rules[key]
    if M.IsHistoryCapturing() then return rule.label end
    local before = P.Get(id, key)
    return M.HistoryStepLabel(function()
        if place then return place end
        -- Use the catalog title without loading the editor when an external control edits a bar.
        local bar = id == "actionbars" and key:match("^bar(%d+)")
        if bar then return Tr(P.Suite.ActionBarTitles[tonumber(bar)]) end
        return Tr(page.title)
    end, Tr(rule.label), nil, function()
        return P.StepValue(id, rule, P.Get(id, key)), P.StepValue(id, rule, before)
    end)
end

-- Callers pass only fields that differ. A single changed field gets its own before/after pair.
function P.CopyStepLabel(id, values, target, section)
    local key = next(values)
    if key and not next(values, key) and P.catalog[id].rules[key].label then
        return P.RuleStepLabel(id, key, target)
    end
    local place = Tr("Copied to %s"):format(target)
    local count = 0
    for _ in pairs(values) do count = count + 1 end
    return P.TranslatedStepLabel(place .. " · " .. (section or Tr(P.catalog[id].title)) .. " (" .. count .. ")")
end

function P.StepTargets(names)
    if #names <= 3 then return table.concat(names, ", ") end
    return table.concat(names, ", ", 1, 2) .. ", " .. Tr("%d more"):format(#names - 2)
end
