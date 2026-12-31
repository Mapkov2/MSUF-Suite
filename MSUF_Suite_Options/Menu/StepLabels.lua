local _, P = ...
local M, Tr = P.M, P.Tr

-- Keep the spelling of player-facing names when the host normalizes internal keys for display.
P.TranslatedStepLabel = P.Suite.HostBridge.MenuAction(M, "TranslatedHistoryLabel") or function(label) return label end

function P.SwitchStepLabel(name, on, scope)
    local prefix = scope and Tr(scope) .. ", " or ""
    return P.TranslatedStepLabel(prefix .. Tr(name) .. ": " .. Tr(on and "On" or "Off"))
end

local function Whole(value) return type(value) == "number" and value == math.floor(value) end

-- Wide whole ranges step by one. Fractional ranges use the declared step or hundredths.
local FRACTION_STEP = 0.01
function P.SliderStep(minimum, maximum, default, declaredStep)
    local declared = tonumber(declaredStep) or 1
    local whole = Whole(minimum) and Whole(maximum) and (default == nil or Whole(default))
    if whole and (declared >= 1 or maximum - minimum > 2) then return 1 end
    return declared > 0 and declared < 1 and declared or FRACTION_STEP
end

local function CooldownPercent(value)
    if tonumber(value) == P.Suite.CDM.INHERIT_ZOOM then return Tr("All bars") end
    return tostring(value) .. "%"
end
local function CooldownSlider(row, rule)
    if rule.suffix == "zoom" or rule.key == "assistIconZoom" or rule.key == "globalScale" or rule.key == "globalZoom" then
        row.valueBoxWidth, row.format = 88, CooldownPercent
    end
end

-- The slider and the history label use the same presentation for automatic values.
function P.NumericRuleRow(row, id, rule, Key, DecimalFormat)
    row.kind = "slider"
    row.min, row.max, row.default = rule.min, rule.max, rule.default
    row.step = P.SliderStep(rule.min, rule.max, rule.default, rule.step)
    row.roundStep = row.step >= 1
    if id == "cooldownManager" then CooldownSlider(row, rule) end
    if id == "chat" and (rule.key == "tabFontSize" or rule.key == "fontSize") then
        row.summaryLabel = Tr("Font size")
        row.valueBoxWidth = 72
        row.format = function(value)
            if (tonumber(value) or 0) <= 0 then return Tr("Default") end
            return tostring(math.floor((tonumber(value) or 0) + 0.5))
        end
    end
    -- Old half-step values stay visible until the slider is moved.
    if not row.format and row.step == 1 and (rule.step or 1) < 1 then row.format = DecimalFormat end
    row.get = function() return P.Get(id, Key()) end
    row.set = function(value) P.Set(id, Key(), tonumber(value) or rule.default) end
    -- Show the layout's effective value until edited. The leftmost stop
    -- really turns the layer off. Reset restores automatic sizing/opacity.
    if id == "flightTimer" and (rule.min == -1 or rule.key == "timerFontSize") then
        row.min, row.valueBoxWidth = rule.key == "timerFontSize" and 8 or 0, 94
        row.get = function()
            local value = P.Get(id, rule.key)
            return value == rule.default and P.Suite.FlightTimerAuto(P.S.Config(id), rule.key) or value
        end
        row.format = function(value)
            if P.Get(id, rule.key) == rule.default then return Tr("Auto") .. " (" .. tostring(value) .. ")" end
            return tostring(value)
        end
    end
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
        for _, item in ipairs(P.MediaList(rule)(value, rule.defaultLabel)) do
            if item.value == value then return item.text end
        end
        return nil
    end
    if type(value) == "boolean" then return Tr(value and "On" or "Off") end
    if type(value) ~= "number" then return nil end
    if id == "flightTimer" and value == rule.default and (rule.min == -1 or rule.key == "timerFontSize") then return Tr("Auto") end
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
        return Tr("%s px"):format(text)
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
