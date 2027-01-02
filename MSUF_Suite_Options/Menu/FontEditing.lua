local _, P = ...
local L, W, Tr = P.LinkedText, P.W, P.Tr
local Edit = {}
P.FontEditing = Edit
local function Slug(id, rendering) return L.Get(id, rendering) == P.Suite.FontRendering.SLUG end

-- The Core picker verifies the visible row and Core profile. Suite profiles
-- can also change independently while that same row stays visible.
function Edit.ChooseRendering(anchor, apply)
    if not anchor or not W.ChooseShadowRendering then return end
    local current = P.ProfileGuard()
    return W.ChooseShadowRendering(anchor, function(mode)
        if current() then return apply(mode) end
    end)
end

function Edit.Set(id, key, value)
    local link = L.Find(id, key)
    if link then return link:Set(key, value, nil, true) end
    return P.Set(id, key, value)
end

-- Keep real feature and client gates. A Slug shadow switch can instead offer
-- the two renderers that draw it. The choice is the first and only write.
local function ShadowRendering(id, key)
    local prefix = key:match("^(.*)Shadow$")
    if not prefix then return end
    local rendering = prefix .. "Rendering"
    if P.catalog[id].rules[rendering] then return rendering end
end
local function Rendering(id, key, rule)
    local prefix = key:match("^(.*)Outline$")
    if not prefix or not rule.choices then return end
    local rules = P.catalog[id].rules
    if rules[prefix .. "Rendering"] then return prefix .. "Rendering" end
    if rules[prefix .. "TextRendering"] then return prefix .. "TextRendering" end
    if id == "dataTexts" then
        local bar = key:match("^(bar%d+)TextOutline$")
        if bar and rules[bar .. "FontRendering"] then return bar .. "FontRendering" end
    end
    if key == "textOutline" and rules.fontRendering then return "fontRendering" end
end
local function Choice(rule, text)
    for i, label in ipairs(rule.choices or {}) do if label == text then return i end end
end

-- If the switch is hidden by the active renderer, the available rendering
-- control is authoritative. All other rules keep their regular blockers.
function Edit.Enabled(id, rule, resolve, explain, off)
    if rule.key:sub(-6) == "Shadow" then
        local key = resolve and resolve(rule.key) or rule.key
        local rendering = ShadowRendering(id, key)
        if rendering and Slug(id, rendering) then
            return L.Enabled(id, P.catalog[id].rules[rendering], nil, explain, off)
        end
    end
    return L.Enabled(id, rule, resolve, explain, off)
end
P.RuleEnabled = Edit.Enabled

local function BindChoice(row, id, keyFn, rule, off, shadow, thick)
    local function Key() return keyFn and keyFn(rule.key) or rule.key end
    local function Renderer(key) return shadow and ShadowRendering(id, key) or Rendering(id, key, rule) end
    local mono = thick and Choice(rule, "Monochrome outline")
    local function Needs(v)
        return shadow and (v == true or v == 2) or thick and v == thick or mono and v == mono
    end
    local get, set = row.get, row.set
    local thin = thick and Choice(rule, "Outline")
    row.textSwitch, row.chooseRendering = shadow and row.kind == "toggle", true
    row.get = function()
        local value = get()
        if Needs(value) and Slug(id, Renderer(Key())) then
            if thin then return thin end
            if row.kind == "toggle" then return false end
            return Choice(rule, "Off") or 1
        end
        return value
    end
    row.set = function(v, anchor)
        local key = Key()
        local render = Renderer(key)
        if not Needs(v) or not Slug(id, render) then return set(v) end
        Edit.ChooseRendering(anchor, function(mode)
            if key ~= Key() or not Slug(id, render) or not Edit.Enabled(id, rule, keyFn, false, off) then return end
            local rendering = mode == "SHARP" and 2 or 1
            local link = L.Find(id, render)
            local edits
            if link then edits = link:Edits(render, rendering, nil, off)
            elseif L.Enabled(id, P.catalog[id].rules[render], nil, false, off) then edits = { [render] = rendering } end
            if edits then
                edits[key] = type(rule.default) == "boolean" and true or v
                P.SetMany(id, edits)
            end
        end)
    end
end

function Edit.Bind(row, id, rule, keyFn, off)
    L.Bind(row, id, rule, keyFn, off)
    local key = rule.key
    if id == "damageMeter" then return P.MeterText.Bind(row, key, off) end
    if key:sub(-6) == "Shadow" and ShadowRendering(id, key) then
        BindChoice(row, id, keyFn, rule, off, true)
    elseif key:sub(-7) == "Outline" and Rendering(id, key, rule) then
        local thick = Choice(rule, "Thick outline")
        if thick then BindChoice(row, id, keyFn, rule, off, false, thick) end
    end
    return row
end

function Edit.Owner(row)
    local link = row.binding
    if not link or not link.gate then return end
    local key = link.gate
    return {
        label = row.part == "HealthText" and not P.NameplateFonts.UsesSharedFont(row.plate) and Tr("Name")
            or row.plate and Tr("Nameplates") or row.mod == "damageMeter" and Tr("Same as meter") or row.mod == "actionbars" and Tr("Bar font")
            or row.mod == "chat" and Tr("Bubble font") or Tr("Shared text style"),
        get = function() return link:Own() end,
        enabled = function() return link:Can(key, false, true) end,
        set = function(value) return link:Set(key, value, true, true) end,
    }
end
