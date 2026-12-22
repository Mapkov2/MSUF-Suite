local _, Suite = ...
local Client = Suite.Client
if not Client.isForever then return end

-- Camelot has one spec ID per class. Use the committed group and display
-- order of Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.lua
-- (Gethe forever 28a0b341). Never read previewed, uncommitted talent points.
local trees = {
    WARRIOR = { "arms", "fury", "protWarrior" },
    PALADIN = { "holyPaladin", "protPaladin", "ret" },
    HUNTER = { "beasts", "marks", "survival" },
    ROGUE = { "assassination", "combat", "subtlety" },
    PRIEST = { "discipline", "holyPriest", "shadow" },
    SHAMAN = { "elemental", "enhancement", "restoShaman" },
    MAGE = { "arcane", "fire", "frost" },
    WARLOCK = { "affliction", "demonology", "destruction" },
    DRUID = { "balance", "feral", "restoDruid" },
}
local function Readable(value)
    return Suite.Public(value) and type(value) == "table"
end
local primalBite = { 407995, 1238069, 1238070 }
local function BearBuild()
    -- Primal Bite is the bear capstone. Shifting Power belongs to Cat.
    -- A temporary shapeshift must never change the selected preset.
    local bank = Enum.SpellBookSpellBank.Player
    for _, id in ipairs(primalBite) do
        local known = C_SpellBook.IsSpellKnown(id, bank)
        if Suite.Public(known) and known == true then return true end
    end
end

-- Called at a rebuild outside combat, or for a combat event (Suite.InCombat).
-- A tie, an unavailable group or an unspent tree leaves the caller on its
-- class fallback.
function Client.ForeverBuild(event)
    if Suite.InCombat(event) then return end
    local _, class = UnitClass("player")
    local row = Suite.Public(class) and trees[class]
    local spec, traits, finite = C_SpecializationInfo, C_Traits, Suite.Finite
    if not row then return end
    local group = spec.GetActiveSpecGroup()
    if not finite(group) or (group ~= 1 and group ~= 2) then return end
    local config = spec.GetCombatConfigIDForSpecGroup(group)
    if not finite(config) or config <= 0 then return end
    local info = traits.GetConfigInfo(config)
    local tree = Readable(info) and Readable(info.treeIDs) and info.treeIDs[1]
    if not finite(tree) or tree <= 0 then return end
    local groups = C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupDisplayInfoByTreeID(tree)
    if not Readable(groups) or #groups ~= 3 then return end
    local ids = {}
    for i, display in ipairs(groups) do
        if not Readable(display) or not finite(display.groupID) then return end
        ids[i] = display.groupID
    end
    local costs = traits.GetGroupCurrencyInfo(config, ids)
    if not Readable(costs) then return end
    local best, largest = nil, 0
    for i, id in ipairs(ids) do
        local points
        for _, cost in ipairs(costs) do
            if Readable(cost) and finite(cost.traitNodeGroupID) and cost.traitNodeGroupID == id then
                local currency = Readable(cost.currencyInfos) and cost.currencyInfos[1]
                if not Readable(currency) or not finite(currency.spent) then return end
                points = currency.spent
                break
            end
        end
        if not points then return end
        if points > largest then
            best, largest = row[i], points
        elseif points == largest then
            best = nil
        end
    end
    if best == "feral" and BearBuild() then return "guardian" end
    return best
end
