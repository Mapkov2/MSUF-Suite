local _, private = ...
local NS = private.NS
local Filter = {}
private.AuraFilter = Filter

local Model, Emphasis = NS.NameplateAuraDisplay, NS.NameplateAuraEmphasis

local WHITE = "Interface\\Buttons\\WHITE8X8"

-- AddDispelTypeTexture copies and processes these options on every call,
-- four times a button (2026-11-10 combat trace: 0.83 ms a button). A colour
-- object carries all its methods; the map's documented element is colorRGB,
-- so it gets the three numbers only.
local function Plain(color)
    local r, g, b = color:GetRGB()
    return { r = r, g = g, b = b }
end

local function DispelOptions(look)
    local assets, colors = {}, {}
    if look.auraDispelHighlight then
        for _, key in ipairs({ "Magic", "Curse", "Disease", "Poison", "Bleed" }) do
            assets[key] = { asset = WHITE }
            colors[key] = Plain(AuraUtil.GetAuraBorderColor(key))
        end
    end
    if look.auraEnrageHighlight then
        -- Enrages use the empty dispel-name token on legacy clients. The
        -- named token is accepted too, without treating nil as an enrage.
        assets[""], assets.Enrage = { asset = WHITE }, { asset = WHITE }
        colors[""], colors.Enrage = { r = 1, g = .55, b = .1 }, { r = 1, g = .55, b = .1 }
    end
    return { style = Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset,
        showWhenHelpful = true, showWhenHarmful = true, customDispelAssetMap = assets, customDispelColorMap = colors }
end

-- Same highlights, assets and colours: the next plan keeps the options table,
-- which is what a button's binding is compared by. Style and the show flags
-- are constants; every colour key has its asset key.
local function SameDispel(left, right)
    if not left or not right then return left == right end
    local assets, colors = left.customDispelAssetMap, left.customDispelColorMap
    local otherAssets, otherColors = right.customDispelAssetMap, right.customDispelColorMap
    for key, color in pairs(colors) do
        local other, asset = otherColors[key], otherAssets[key]
        if not other or not asset or asset.asset ~= assets[key].asset
            or other.r ~= color.r or other.g ~= color.g or other.b ~= color.b then return false end
    end
    for key in pairs(otherColors) do if not colors[key] then return false end end
    return true
end

-- The dispel options of a look: false when no highlight is on, or the held table while identical.
function Filter.DispelOptions(look, held)
    if not look.auraDispelHighlight and not look.auraEnrageHighlight then return false end
    local options = DispelOptions(look)
    return held and SameDispel(held, options) and held or options
end

local function PrepareScope(c, excluded, prepared)
    if not c.enabled then return end
    local emphasis = c.look.emphasis
    if c.fixed then
        c.fixedSlots, c.cropMax, c.missingOpacity = {}, 1 - c.crop, c.missingAlpha / 100
        for index, row in ipairs(c.rows) do
            local x, y = Model.SlotOffset(c, index)
            local artID = c.missing and c.missingOpacity > 0 and not (excluded and excluded[row.id]) and row.id or nil
            c.fixedSlots[index] = { x = x, y = y, artID = artID, candidate = Model.Excluding(row.candidate, excluded) }
            if artID then prepared.artIDs[artID] = true end
        end
        if emphasis then Emphasis.Fixed(c, emphasis) end
    else
        c.groupCandidate = Model.Excluding(c.candidate, excluded)
        c.groupAnyCandidate = Model.Excluding(c.anyCandidate, excluded)
        if emphasis then c.emphasisGroups = Emphasis.Groups(c, emphasis) end
    end
end

function Filter.PrepareDisplay(plan)
    plan.artIDs = {}
    for kind, containers in pairs(plan.scopes) do
        local exclusions = plan.exclusions[kind]
        for _, c in ipairs(containers) do PrepareScope(c, exclusions and exclusions[c.key], plan) end
    end
end

function Filter.ConfigureGroups(record, c, group, clearGroups, empty)
    local packets = c.emphasisGroups
    if not packets then
        if record.groupOrder then
            clearGroups(record)
            record.groupOrder, record.groupAppearance = nil, nil
        end
        group(record, c, "auras", 1, c.filter, c.groupCandidate, c.groupCount)
        group(record, c, "any", 2, c.anyFilter, c.groupAnyCandidate, c.anyCount, true)
        return
    end
    local order, appearances, keep = {}, {}, {}
    record.groupOrder, record.groupAppearance = order, appearances
    for index, packet in ipairs(packets) do
        local name = packet.name
        order[index], appearances[name], keep[name] = name, packet.appearance, true
        group(record, c, name, index, packet.filter, packet.candidate, packet.count, packet.any, packet.appearance)
    end
    for name in pairs(record.groups) do
        if not keep[name] then record.frame:SetAuraGroupCandidateFilters(name, empty) end
    end
end

local Accessible = private.CanAccessContext

function Filter.SpellArt(configured, id, refresh)
    local texture = not refresh and configured.spellArt[id]
    if texture then return texture end
    texture = C_Spell.GetSpellTexture(id)
    if NS.Public(texture) and texture then
        configured.spellArt[id], configured.staleArt[id] = texture, nil
        return texture
    end
end

function Filter.MissingArt(slot, texture)
    if slot.texture and slot.art ~= texture then
        slot.texture:SetTexture(texture)
        slot.art = texture
    end
end

function Filter.SeedArt(prepared, previous)
    local inplace = previous == nil and prepared.spellArt ~= nil
    local oldArt = previous or prepared.spellArt
    if not inplace then
        prepared.spellArt, prepared.staleArt = {}, {}
    end
    local changed = false
    for id in pairs(prepared.artIDs) do
        local prev = oldArt and oldArt[id]
        local texture = Filter.SpellArt(prepared, id, inplace)
        if texture then
            if texture ~= prev then changed = true end
        elseif prev then
            prepared.spellArt[id], prepared.staleArt[id] = prev, true
        end
    end
    return changed
end

function Filter.RepaintArt(plan, states, id)
    for _, state in pairs(states) do
        if state.visible then
            for _, record in pairs(state.sides[state.side].records) do
                if record.shown and record.c.fixed then
                    for index = 1, #record.c.rows do
                        local slot = record.slots[index]
                        local texture = slot.artID and plan.spellArt[slot.artID]
                        if texture and (not id or id == slot.artID) and slot.art ~= texture and slot.texture and Accessible(slot.texture) then
                            Filter.MissingArt(slot, texture)
                        end
                    end
                end
            end
        end
    end
end

local function Visible(button)
    if not Accessible(button) then return false end
    local shown = button:IsVisible()
    return NS.Public(shown) and shown == true
end

local function CanMatchSource(filter, lane)
    local mine = lane.requireSourceIsLocalPlayer
    return not filter:find("|PLAYER|", 1, true) or NS.Public(mine) and mine == true
end

local function PublicTable(value)
    return NS.Public(value) and type(value) == "table" and canaccesstable(value)
end

-- Blizzard exposes frames, not their assignments. Only claim IDs when the
-- public candidates fit and the exact number of replacements is visible.
local function ConfirmedIDs(state, record, key, filter, candidate, visible)
    local result = record.dedup[key]
    if result ~= nil then return result end
    record.dedup[key] = false
    if visible == 0 then return false end
    local cache = state.dedupAuras
    if not cache then cache = {} state.dedupAuras = cache end
    local auras = cache[filter]
    if auras == nil then
        local fetched = C_UnitAuras.GetUnitAuras(record.unit, filter)
        auras = PublicTable(fetched) and fetched or false
        cache[filter] = auras
    end
    if not auras then return false end
    local pool = record.dedupTables
    if not pool then pool = {} record.dedupTables = pool end
    local ids = pool[key]
    if ids then wipe(ids) else ids = {} pool[key] = ids end
    local count = 0
    for _, aura in ipairs(auras) do
        if not PublicTable(aura) then return false end
        local id = aura.spellId
        if not NS.Finite(id) then return false end
        if candidate.includeSpellIDs[id] and not (record.excluded and record.excluded[id])
            and not (candidate.excludeSpellIDs and candidate.excludeSpellIDs[id]) then
            local duration, maxDuration = aura.duration, candidate.maxDuration
            if maxDuration and not NS.Finite(duration) then return false end
            if not maxDuration or duration > 0 and duration <= maxDuration then
                count = count + 1
                if count > visible then return false end
                ids[id] = ids[id] == nil
            end
        end
    end
    if count ~= visible then return false end
    record.dedup[key] = ids
    return ids
end

local function Fixed(state, record, id, lane)
    if not Accessible(record.frame) or type(record.frame.GetAuraSlotFrame) ~= "function" then return false end
    for index, row in ipairs(record.c.rows) do
        local ids = row.candidate.includeSpellIDs
        if ids[id] and not (record.excluded and record.excluded[id]) and CanMatchSource(row.filter, lane) then
            if not Visible(record.frame:GetAuraSlotFrame(record.slots[index].key)) then return false end
            if next(ids) == id and not next(ids, id) then return true end
            local confirmed = ConfirmedIDs(state, record, index, row.filter, row.candidate, 1)
            return confirmed and confirmed[id]
        end
    end
    return false
end

local function PackedIDs(state, record, group, filter, candidate)
    local result = record.dedup[group]
    if result ~= nil then return result end
    local frame = record.frame
    if not Accessible(frame) or type(frame.GetAuraGroupFrameCount) ~= "function" then
        record.dedup[group] = false
        return false
    end
    local owned = frame:GetAuraGroupFrameCount(group)
    if not NS.Finite(owned) or owned == 0 then
        record.dedup[group] = false
        return false
    end
    local visible = 0
    for index = 1, owned do
        if Visible(frame:GetAuraGroupFrame(group, index)) then visible = visible + 1 end
    end
    return ConfirmedIDs(state, record, group, filter, candidate, visible)
end

local function Packed(state, record, id, lane)
    local c = record.c
    if c.emphasisGroups then
        for _, packet in ipairs(c.emphasisGroups) do
            local ids = packet.candidate.includeSpellIDs
            if ids and ids[id] and CanMatchSource(packet.filter, lane) then
                local shown = PackedIDs(state, record, packet.name, packet.filter, packet.candidate)
                if shown and shown[id] then return true end
            end
        end
        return false
    end
    if c.groupCount > 0 and c.candidate.includeSpellIDs[id] and CanMatchSource(c.filter, lane) then
        local ids = PackedIDs(state, record, "auras", c.filter, c.candidate)
        return ids and ids[id]
    end
    if c.anyCount > 0 and c.anyCandidate.includeSpellIDs[id] then
        local ids = PackedIDs(state, record, "any", c.anyFilter, c.anyCandidate)
        return ids and ids[id]
    end
end

function Filter.Visible(state)
    return state.visible and Visible(state.wrapper)
end

function Filter.Match(state, helpful, id, lane)
    for _, record in pairs(state.sides[state.side].records) do
        local c = record.c
        if record.shown and c.hideDuplicates and c.helpful == helpful and c.alpha > 0 then
            if c.fixed then
                if Fixed(state, record, id, lane) then return true end
            elseif not c.filtersOnly and Packed(state, record, id, lane) then
                return true
            end
        end
    end
    return false
end

function Filter.End(state)
    if state.dedupAuras then wipe(state.dedupAuras) end
    for _, record in pairs(state.sides[state.side].records) do
        if record.dedup then wipe(record.dedup) end
    end
end
