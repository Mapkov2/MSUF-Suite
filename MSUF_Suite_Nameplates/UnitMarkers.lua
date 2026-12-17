local _, private = ...
local NS, S = private.NS, private.Suite
local Layout = private.ExtensionLayout
local Kinds, PlateScope = NS.NameplateKinds, private.PlateScope
local Markers = {}
private.UnitMarkers = Markers

local arenaUnits = { "arena1", "arena2", "arena3", "arena4", "arena5" }
local objectiveArt = {
    FlagCarrierAlliance = "nameplates-icon-flag-alliance",
    FlagCarrierHorde = "nameplates-icon-flag-horde",
    FlagCarrierNeutral = "nameplates-icon-flag-neutral",
    OrbCarrierBlue = "nameplates-icon-orb-blue",
    OrbCarrierGreen = "nameplates-icon-orb-green",
    OrbCarrierOrange = "nameplates-icon-orb-orange",
    OrbCarrierPurple = "nameplates-icon-orb-purple",
}
local objectiveByClassification = {}
for key, atlas in pairs(objectiveArt) do
    local classification = Enum.PvPUnitClassification[key]
    if classification then objectiveByClassification[classification] = atlas end
end

local function Text(value)
    return NS.Public(value) and type(value) == "string" and value ~= "" and value or nil
end

local function Compile(config)
    return {
        objectives = config.nameplateObjectives == true,
        size = config.nameplateMarkerSize or 18, y = config.nameplateMarkerY or 4,
    }
end

function Markers.Context(plan)
    local _, kind = IsInInstance()
    local arena, battle = NS.Public(kind) and kind == "arena", NS.Public(kind) and kind == "pvp"
    local changed = arena ~= plan.inArena or battle ~= plan.inBattle
    plan.inArena, plan.inBattle = arena, battle
    if not plan.arena or not arena then return changed end
    local specAPI = GetArenaOpponentSpec or (C_PvP.GetArenaOpponentSpec)
    for i = 1, #arenaUnits do
        local text = plan.arenaNumber and tostring(i) or nil
        if plan.arenaSpec and specAPI then
            local id = specAPI(i)
            if NS.Public(id) and S.Finite(id) and id > 0 then
                local _, name = GetSpecializationInfoByID(id)
                name = Text(name)
                if name then
                    local abbreviation = NS.NameplatePortableText.Format({}, name, "CUT", 4, false, "RIGHT")
                    text = text and (text .. " " .. abbreviation) or abbreviation
                end
            end
        end
        plan.labels[i] = text
    end
    return changed
end

local function NewMarker(uf)
    local frame = CreateFrame("Frame", nil, uf)
    frame:SetSize(1, 1)
    local level = uf:GetFrameLevel()
    if S.Finite(level) then frame:SetFrameLevel(level + 5) end
    return { frame = frame, labels = {} }
end

local function Glyph(marker, key, x, height)
    local label = marker.labels[key]
    if not label then
        label = marker.frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetSize(64, 20)
        label:SetPoint("BOTTOM", marker.frame, "TOP", x, 0)
        marker.labels[key] = label
    end
    marker.textHeights = marker.textHeights or {}
    if marker.textHeights[key] ~= height then
        label:SetTextHeight(height)
        marker.textHeights[key] = height
    end
    return label
end

local function Image(marker, key, x)
    local texture = marker[key]
    if not texture then
        texture = marker.frame:CreateTexture(nil, "OVERLAY")
        texture:SetPoint("BOTTOM", marker.frame, "TOP", x, 0)
        marker[key] = texture
    end
    return texture
end

local function GroupPointer(state, marker, show, size)
    if not show then
        if marker.labels.group then marker.labels.group:Hide() end
        return
    end
    local label = Glyph(marker, "group", 0, size)
    local _, token = UnitClass(state.unit)
    local color = Text(token) and RAID_CLASS_COLORS[token]
    if color then label:SetTextColor(color.r, color.g, color.b) else label:SetTextColor(1, 1, 1) end
    label:SetText("▼")
    label:Show()
end

local function ArenaLabels(state, marker, plan, show, size)
    for i, token in ipairs(arenaUnits) do
        local text = show and plan.labels[i]
        local match = text and UnitIsUnit(state.unit, token)
        local restricted = NS.IsSecret(match)
        if text and (restricted or match == true) then
            local label = Glyph(marker, i, 0, size)
            label:SetText(text)
            if restricted then label:SetAlphaFromBoolean(match, 1, 0) else label:SetAlpha(1) end
            label:Show()
        elseif marker.labels[i] then
            marker.labels[i]:Hide()
        end
    end
end

local function ObjectiveAtlas(state, plan, own)
    if not own.objectives or not plan.inBattle then return end
    local classification = UnitPvpClassification(state.unit)
    if not S.Finite(classification) then return end
    local native = state.uf.ClassificationFrame
    if native and not NS.Safety.IsForbidden(native) then
        local shown = native:IsShown()
        if not NS.Public(shown) or shown then return end
    end
    return objectiveByClassification[classification]
end

local function GroupMember(unit)
    local party = UnitInParty(unit)
    if NS.Public(party) and party == true then return true end
    local index = UnitInRaid(unit)
    return S.Finite(index) and index > 0
end

-- plan: the markers plan of the nameplates plan (Markers.Extend), own: the rules of the plate's type in it.
function Markers.Paint(state, plan)
    local own = plan and plan.types[PlateScope(state.uf)]
    if not Layout.Mutable(state, state.uf) then return end
    local player = state.kind == "friendlyPlayer" or state.kind == "enemyPlayer"
    if not own or state.visible == false or not player then
        Markers.Release(state)
        return
    end
    local group = state.prefix == "friendly" and plan.group and GroupMember(state.unit)
    local arena = state.prefix == "enemy" and plan.arena and plan.inArena
    local atlas = ObjectiveAtlas(state, plan, own)
    local marker = state.unitMarker
    if not group and not arena and not atlas then
        if marker then marker.frame:Hide() end
        return
    end
    marker = marker or NewMarker(state.uf)
    state.unitMarker = marker
    if marker.y ~= own.y then
        marker.frame:ClearAllPoints()
        local label = state.uf.name
        local anchor = NS.Public(label) and label and not NS.Safety.IsForbidden(label) and label or state.uf
        marker.frame:SetPoint("BOTTOM", anchor, "TOP", 0, own.y)
        marker.y = own.y
    end
    GroupPointer(state, marker, group, own.size)
    if arena or marker.arena then ArenaLabels(state, marker, plan, arena, own.size) end
    marker.arena = arena
    if atlas then
        local indicator = Image(marker, "objective", 20)
        indicator:SetSize(own.size, own.size)
        indicator:SetAtlas(atlas)
        indicator:Show()
    elseif marker.objective then
        marker.objective:Hide()
    end
    marker.frame:Show()
end

-- Every plate type has its own marker rules (types, by plate type); the arena labels and the group pointer are
-- one setting of the player plates they belong to, kept here with the context they depend on.
function Markers.Extend(plan, config)
    if not Kinds.Skinned.any then return end
    local types, objectives = {}, false
    for _, scope in ipairs(Kinds.List) do
        local own = Compile(Kinds.Views[scope])
        types[scope] = own
        if Kinds.Skinned[scope] then objectives = objectives or own.objectives end
    end
    local number, spec = config.nameplateArenaNumbers == true, config.nameplateArenaSpecs == true
    local group = config.nameplateGroupPointer == true
    if not objectives and not number and not spec and not group then return end
    local markers = { types = types, labels = {}, objectives = objectives, group = group,
        arena = number or spec, arenaNumber = number, arenaSpec = spec }
    plan.markers = markers
    plan.enabled, plan.questTextOnly = true, false
    Markers.Context(markers)
end

function Markers.Refresh(plan, event, unit, states, activeUnits, restores, paint)
    if not plan then return end
    if event == "UNIT_CLASSIFICATION_CHANGED" then
        local state = unit and states[activeUnits[unit]]
        if state and not restores[state] and not NS.Safety.IsForbidden(state.uf) then paint(state) end
        return
    end
    Markers.Context(plan)
    for _, state in pairs(states) do
        if state.unit and not restores[state] and not NS.Safety.IsForbidden(state.uf) then paint(state) end
    end
end

function Markers.Events(subscribe, refresh, plan, units)
    subscribe("UNIT_CLASSIFICATION_CHANGED", refresh, plan and plan.objectives, units)
    subscribe("GROUP_ROSTER_UPDATE", refresh, plan and plan.group)
    subscribe("ARENA_OPPONENT_UPDATE", refresh, plan and plan.arena)
    subscribe("ARENA_PREP_OPPONENT_SPECIALIZATIONS", refresh, plan and plan.arena)
end

function Markers.Release(state)
    if state.unitMarker then state.unitMarker.frame:Hide() end
end
