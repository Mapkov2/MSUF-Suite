local _, P = ...
-- The meter persists six combined edge styles. Both editors present two independent controls.
-- A role copies the visible parent only on its first direct edit. Its size and color have their own owners.
local ID, L, Tr = "damageMeter", P.LinkedText, P.Tr
local Meter, entries = {}, {}
P.MeterText = Meter
local role = {}
role.__index = role
local plain, shaded = { 4, 2, 3, 4, 2, 3 }, { 1, 5, 6, 1, 5, 6 }
local function Get(key) return P.Get(ID, key) end
local function Can(key, why, off) return L.BaseEnabled(ID, P.catalog[ID].rules[key], nil, why, off) end

function role:Own() return not self.gate or Get(self.gate) == true end
function role:Get(key)
    if not self:Own() then
        if key == self.opacity then return 0 end
        if key == self.distance then return 1 end
        if self.parent[key] then return Get(self.parent[key]) end
    end
    return Get(key)
end
function role:Shadow()
    local mode = self:Get(self.outline)
    return mode == shaded[mode] and self:Get(self.rendering) ~= P.Suite.FontRendering.SLUG
end
function role:Can(key, why, off)
    if key == self.opacity or key == self.distance then
        if not self.gate then return Can(key, why, off) end
        if not self:Shadow() then return false, nil, self.outline end
    end
    return Can(self.gate or self.outline, why, off)
end
function role:Edits(key, value, revive, off)
    if not self:Can(key, false, off) then return end
    if not self.gate or self:Own() or key == self.gate and not value then return { [key] = value }, key end
    if revive or key == self.gate then
        if P.Edited(ID, self.gate) or Get(self.opacity) > 0 or Get(self.distance) > 1 then return { [self.gate] = true }, self.gate end
        for child in pairs(self.parent) do
            if Get(child) ~= P.catalog[ID].rules[child].default then return { [self.gate] = true }, self.gate end
        end
    end
    local edits = { [self.gate] = true, [self.opacity] = 0, [self.distance] = 1 }
    for child, source in pairs(self.parent) do edits[child] = Get(source) end
    edits[key] = value
    return edits
end
function role:Set(key, value, revive, off)
    local edits, single = self:Edits(key, value, revive, off)
    if not edits then return false end
    if single then return P.Set(ID, single, value) end
    return P.SetMany(ID, edits)
end

local function Register(prefix)
    local b = setmetatable({ parent = {} }, role)
    for _, suffix in ipairs({ "Font", "Outline", "Rendering", "ShadowOpacity", "ShadowDistance" }) do
        local source = suffix:sub(1, 1):lower() .. suffix:sub(2)
        local key = prefix and prefix .. suffix or source
        if prefix and (suffix == "Outline" or suffix == "Font" or suffix == "Rendering") then b.parent[key] = source end
        entries[key], b[source] = b, key
    end
    b.opacity, b.distance = b.shadowOpacity, b.shadowDistance
    if prefix then
        b.gate = b.font .. "Custom"
        entries[b.gate] = b
    end
end
Register()
for _, prefix in ipairs({ "names", "values", "header", "details", "timer" }) do Register(prefix) end

-- Fixed color selection and picker cancel must include the color mode, independently of font ownership.
local tint = {}
tint.__index = tint
function tint:Get(key) return Get(key) end
function tint:Can(_, why, off) return Can(self.class, why, off) end
function tint:Capture(values)
    values[self.class] = Get(self.class)
    if self.heat then values.valueHeat = Get("valueHeat") end
end
function tint:Edits(key, value, _, off)
    if not self:Can(key, false, off) then return end
    local edits = { [self.class] = false, [key] = value }
    if self.heat then edits.valueHeat = false end
    return edits
end
tint.Set = role.Set
entries.leftColor = setmetatable({ class = "leftClassColor" }, tint)
entries.rightColor = setmetatable({ class = "rightClassColor", heat = true }, tint)
L.Register(ID, function(key) return entries[key] end)

local function WithRendering(b, key, value, anchor, off)
    local previous, custom = b:Get(key), b:Own()
    local function Choose(rendering)
        if b:Own() ~= custom or b:Get(key) ~= previous or b:Get(b.rendering) ~= P.Suite.FontRendering.SLUG then return end
        local edits = b:Edits(key, value, false, off)
        if not edits then return end
        edits[b.rendering] = rendering == "SHARP" and 2 or 1
        P.SetMany(ID, edits)
    end
    return P.FontEditing.ChooseRendering(anchor, Choose)
end

function Meter.ShadowField(key, off)
    local b = entries[key]
    return {
        label = Tr("Text shadow"), kind = "toggle", textSwitch = true, chooseRendering = true,
        enabled = function() return b:Can(b.outline, false, off) end,
        get = function() return b:Shadow() end,
        set = function(on, anchor)
            local mode = b:Get(b.outline)
            if on and b:Get(b.rendering) == P.Suite.FontRendering.SLUG then
                return WithRendering(b, b.outline, shaded[mode], anchor, off)
            end
            return b:Set(b.outline, on and shaded[mode] or plain[mode], false, off)
        end,
    }
end
local function Outlines()
    return { { value = 4, text = Tr("None") }, { value = 2, text = Tr("Outline") }, { value = 3, text = Tr("Thick outline") } }
end
function Meter.Bind(row, key, off)
    local b = entries[key]
    if not b or key ~= b.outline then return row end
    row.label, row.values, row.chooseRendering = Tr("Text outline"), Outlines, true
    row.get = function()
        local value = plain[b:Get(key)]
        if value == 3 and b:Get(b.rendering) == P.Suite.FontRendering.SLUG then return 2 end
        return value
    end
    local function Combined(value)
        local mode = b:Get(key)
        return shaded[mode] == mode and shaded[value] or plain[value]
    end
    row.previewValues = function(value) return b:Edits(key, Combined(value), false, off) end
    row.set = function(value, anchor)
        if value == 3 and b:Get(b.rendering) == P.Suite.FontRendering.SLUG then
            return WithRendering(b, key, Combined(value), anchor, off)
        end
        return b:Set(key, Combined(value), false, off)
    end
    return row
end
function Meter.ShowShadow(key)
    local b = entries[key]
    if not b or (key ~= b.opacity and key ~= b.distance) then return true end
    return b:Can(key, false, true)
end

-- Size and color stay local, even when the face and the three style controls follow the meter.
function Meter.ColorMode(right, owner, off)
    local class, key = right and "rightClassColor" or "leftClassColor", right and "rightColor" or "leftColor"
    local rule = P.catalog[ID].rules[key]
    local options = { { value = "fixed", text = Tr("Custom color") }, { value = "class", text = Tr("Class") } }
    if right then options[3] = { value = "heat", text = Tr("Gradient") } end
    local function Enabled() return entries[key]:Can(key, false, off) end
    return {
        label = Tr(rule.label), id = owner .. ".colorMode", kind = "segment", values = options, enabled = Enabled, reapplySelection = true,
        get = function() return right and Get("valueHeat") and "heat" or Get(class) and "class" or "fixed" end,
        set = function(value, anchor)
            if not Enabled() then return end
            if value == "fixed" then
                local target = P.RuleColorTarget(ID, rule, nil, Enabled)
                local set, touched = target.set, false
                target.set = function(r, g, b)
                    touched = true
                    return set(r, g, b)
                end
                P.W.OpenContextColors(anchor, { title = Tr(rule.label), maxTargets = 1 }, { target }, function(cancelled)
                    -- An unchanged color invokes no live callback. Confirming it still selects this mode.
                    if not cancelled and not touched and (Get(class) or right and Get("valueHeat")) then
                        set(target.get())
                    end
                end)
            elseif right then P.SetMany(ID, { rightClassColor = value == "class", valueHeat = value == "heat" })
            else P.Set(ID, class, true) end
        end,
    }
end
