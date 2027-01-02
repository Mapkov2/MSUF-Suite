local _, P = ...
local S = P.Suite
-- "Show spell costs": the cost in a button's top left corner, red while the
-- player is short of the resource. A cost is read once per spell and kept
-- until forms, spells, gear or the level change or a fight ends, so a buff that
-- changes a cost in a fight shows afterwards; red reuses the usability answer
-- the icon tint already has. Switched off, nothing here runs.
local AB = P.ActionBars
local Public = S.Public
local NO_POWER = S.USABLE.NO_POWER
local MANA, COMBO = Enum.PowerType.Mana, Enum.PowerType.ComboPoints
local costs = {}
local SpellCosts = { BaseTint = AB.TintIcon }
AB.SpellCosts = SpellCosts

-- What a button names when a spell spends several resources: the class
-- resource, else mana, else combo points.
local function Weight(power) return power == COMBO and 1 or power == MANA and 2 or 3 end

-- The least a cast needs: minCost leaves out the part a spell only may spend.
local function Read(spell)
    local list, cost, best = C_Spell.GetSpellPowerCost(spell), nil, 0
    if not Public(list) or type(list) ~= "table" then return "" end
    for i = 1, #list do
        local entry = list[i]
        local amount, aura, hasAura, power = entry.minCost, entry.requiredAuraID, entry.hasRequiredAura, entry.type
        if Public(amount) and Public(aura) and Public(hasAura) and Public(power)
            and type(amount) == "number" and amount > 0 and (not aura or aura == 0 or hasAura)
            and Weight(power) > best then
            cost, best = amount, Weight(power)
        end
    end
    if not cost then return "" end
    return cost >= 10000 and AbbreviateNumbers(cost) or tostring(cost)
end

local function CostOf(spell)
    if not spell then return "" end
    local override = C_Spell.GetOverrideSpell(spell)
    if Public(override) and type(override) == "number" and override > 0 then spell = override end
    local cost = costs[spell]
    if not cost then
        cost = Read(spell)
        costs[spell] = cost
    end
    return cost
end

function SpellCosts.Paint(rec)
    local text = rec.costText
    if not text then return end
    local spell = (rec.native or rec.filled) and AB.Painter.ButtonSpell(rec) or nil
    local cost = Public(spell) and CostOf(spell) or ""
    if rec.costValue == cost then return end
    rec.costValue = cost
    text:SetText(cost)
end

function SpellCosts.Color(rec)
    local text, short = rec.costText, rec.usable == NO_POWER
    if not text or rec.costShort == short then return end
    rec.costShort = short
    local style = AB.style
    if short then text:SetTextColor(1, .2, .2) else text:SetTextColor(style.pr, style.pg, style.pb) end
end

-- The icon tint runs after every usability answer; the cost color follows it.
function SpellCosts.Tint(rec, nativePaint)
    SpellCosts.BaseTint(rec, nativePaint)
    SpellCosts.Color(rec)
end

-- Something a cost depends on changed: read each cost again on its next paint.
function SpellCosts.Drop()
    for spell in pairs(costs) do costs[spell] = nil end
    AB.costsStale = true
end
