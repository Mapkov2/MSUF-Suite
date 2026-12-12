local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Share spell reads within a flush and keep immediate cooldown event queries independent.
local Time = {}
local wipe, issecret = C.wipe, P.NS.IsSecret
local GetCooldown = C_Spell.GetSpellCooldown
local GetDuration = C_Spell.GetSpellCooldownDuration
local GetCharges = C_Spell.GetSpellCharges
local GetChargeDuration = C_Spell.GetSpellChargeDuration
local GetDisplayCount = C_Spell.GetSpellDisplayCount

-- Spell state readers are scoped to a flush or an immediate cooldown event.
-- Explicit event readers stay independent of an enclosing deferred flush.
local LiveReads = {
    cooldown = GetCooldown, duration = GetDuration, charges = GetCharges,
    chargeDuration = GetChargeDuration, displayCount = GetDisplayCount,
}
Time.LiveReads = LiveReads

local function SharedReader(reader, reads, argument)
    local seen, values, dirty = {}, {}, false
    local function Read(spell)
        if reads.invalidated or issecret(spell) then
            if argument ~= nil then return reader(spell, argument) end
            return reader(spell)
        end
        if not seen[spell] then
            local value
            if argument ~= nil then value = reader(spell, argument) else value = reader(spell) end
            seen[spell], values[spell], dirty = true, value, true
        end
        return values[spell]
    end
    local function Clear()
        if not dirty then return end
        dirty = false
        wipe(seen)
        wipe(values)
    end
    return Read, Clear
end

function Time.NewReads()
    local reads = {}
    local cooldown, clearCooldown = SharedReader(GetCooldown, reads)
    local baseDuration, clearBase = SharedReader(GetDuration, reads, true)
    local displayDuration, clearDisplay = SharedReader(GetDuration, reads, false)
    local charges, clearCharges = SharedReader(GetCharges, reads)
    local chargeDuration, clearRecharge = SharedReader(GetChargeDuration, reads)
    local displayCount, clearCount = SharedReader(GetDisplayCount, reads)
    reads.cooldown, reads.charges = cooldown, charges
    reads.chargeDuration, reads.displayCount = chargeDuration, displayCount
    reads.duration = function(spell, ignoreGCD)
        if ignoreGCD then return baseDuration(spell) end
        return displayDuration(spell)
    end
    reads.clear = function()
        clearCooldown()
        clearBase()
        clearDisplay()
        clearCharges()
        clearRecharge()
        clearCount()
        reads.invalidated = nil
    end
    return reads
end

C.QueryReads = Time
