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
        size = config.nameplateMarkerSize or 18, x = config.nameplateMarkerX or 0, y = config.nameplateMarkerY or 4,
    }
end

local formatCache = {}
function Markers.Context(plan)
    local _, kind = IsInInstance()
    local known = not NS.IsSecret(kind)
    local arena, battle = known and kind == "arena", known and kind == "pvp"
    local changed = arena ~= plan.inArena or battle ~= plan.inBattle
    plan.inArena, plan.inBattle = arena, battle
    if not plan.arena or not arena then return changed end
    local specInfo = plan.arenaSpec and UnitFrameUtil and UnitFrameUtil.GetArenaOpponentSpecDisplayInfo
    for i = 1, #arenaUnits do
        local text = plan.arenaNumber and tostring(i) or nil
        if specInfo then
            local name = specInfo(i).specName
            -- A secret name stays whole; only the label's own setters can take it.
            if NS.IsSecret(name) then
                text = name
            elseif Text(name) then
                local abbreviation = NS.NameplatePortableText.Format(formatCache, name, "CUT", 4, false, "RIGHT")
                text = text and (text .. " " .. abbreviation) or abbreviation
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
        label:SetWordWrap(false)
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
        if marker.groupShown and marker.group then
            marker.group:Hide()
            marker.groupShown = false
        end
        return
    end
    local pointer = Image(marker, "group", 0)
    if not marker.groupSize then
        pointer:SetTexture("Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\msuf_dropdown_chevron_down.tga")
    end
    if marker.groupSize ~= size then
        pointer:SetSize(size, size)
        marker.groupSize = size
    end
    local restricted = C_Secrets.ShouldUnitIdentityBeSecret(state.unit)
    local key = NS.Public(restricted) and restricted == false and private.ExtensionEffects.PlayerClass(state) or ""
    if marker.groupClass ~= key then
        local color = key ~= "" and RAID_CLASS_COLORS[key]
        if color then pointer:SetVertexColor(color.r, color.g, color.b) else pointer:SetVertexColor(1, 1, 1) end
        marker.groupClass = key
    end
    if not marker.groupShown then
        pointer:Show()
        marker.groupShown = true
    end
end

local function ArenaLabels(state, marker, plan, show, size)
    for i, token in ipairs(arenaUnits) do
        local text = show and plan.labels[i]
        local hidden = NS.IsSecret(text)
        local match = (hidden or text) and UnitIsUnit(state.unit, token)
        local restricted = NS.IsSecret(match)
        local caps = NS.Client and NS.Client.SecretCaps
        if restricted and caps and not NS.Client.HasSecretCaps(match, caps.Toggle) then restricted, match = false, false end
        if restricted or match == true then
            local label = Glyph(marker, i, 0, size)
            if hidden and plan.arenaNumber then label:SetFormattedText("%d %s", i, text) else label:SetText(text) end
            if restricted then label:SetAlphaFromBoolean(match, 1, 0) else label:SetAlpha(1) end
            label:Show()
        elseif marker.labels[i] then
            marker.labels[i]:Hide()
        end
    end
end

local Safe = private.CanAccess

local function ObjectiveAtlas(state, plan, own)
    if not own.objectives or not plan.inBattle then return end
    local classification = UnitPvpClassification(state.unit)
    if not S.Finite(classification) then return end
    local native = state.uf.ClassificationFrame
    if Safe(native) then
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
    local player = state.kind == "friendlyPlayer" or state.kind == "enemyPlayer" or state.kind == "friendlyName" and plan and plan.group
    if not own or state.visible == false or not player then
        if state.unitMarker and Layout.Mutable(state, state.uf) then Markers.Release(state) end
        return
    end
    local group = state.prefix == "friendly" and plan.group and GroupMember(state.unit)
    local arena = state.prefix == "enemy" and plan.arena and plan.inArena
    local atlas
    if state.kind ~= "friendlyName" then atlas = ObjectiveAtlas(state, plan, own) end
    local marker = state.unitMarker
    if not group and not arena and not atlas then
        if marker and marker.frameShown ~= false and Layout.Mutable(state, state.uf) then
            marker.frame:Hide()
            marker.frameShown = false
        end
        return
    end
    if not Layout.Mutable(state, state.uf) then return end
    marker = marker or NewMarker(state.uf)
    state.unitMarker = marker
    if marker.x ~= own.x or marker.y ~= own.y then
        marker.frame:ClearAllPoints()
        local label = state.uf.name
        local anchor = Safe(label) and label or state.uf
        marker.frame:SetPoint("BOTTOM", anchor, "TOP", own.x, own.y)
        marker.x, marker.y = own.x, own.y
    end
    GroupPointer(state, marker, group, own.size)
    if arena or marker.arena then ArenaLabels(state, marker, plan, arena, own.size) end
    marker.arena = arena
    if atlas then
        local indicator = Image(marker, "objective", 20)
        if marker.objectiveSize ~= own.size then
            indicator:SetSize(own.size, own.size)
            marker.objectiveSize = own.size
        end
        if marker.objectiveAtlas ~= atlas then
            indicator:SetAtlas(atlas)
            marker.objectiveAtlas = atlas
        end
        if not marker.objectiveShown then
            indicator:Show()
            marker.objectiveShown = true
        end
    elseif marker.objective and marker.objectiveShown then
        marker.objective:Hide()
        marker.objectiveShown = false
    end
    if not marker.frameShown then
        marker.frame:Show()
        marker.frameShown = true
    end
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
        if not (plan.objectives and plan.inBattle) then return end
        local state = unit and states[activeUnits[unit]]
        if state and state.unit and (state.kind == "friendlyPlayer" or state.kind == "enemyPlayer")
            and not restores[state] and Safe(state.uf) then
            Markers.Paint(state, plan)
        end
        return
    end
    local roster = event == "GROUP_ROSTER_UPDATE"
    if roster and not plan.group then return end
    if not roster then Markers.Context(plan) end
    local wantedKind = roster and "friendlyPlayer" or "enemyPlayer"
    for _, state in pairs(states) do
        if state.unit and (state.kind == wantedKind or roster and state.kind == "friendlyName") and not restores[state]
            and Safe(state.uf) then
            Markers.Paint(state, plan)
        end
    end
end

-- An event keeps one callback: the skin owns the roster and classification events and passes them on to Refresh.
function Markers.Events(subscribe, refresh, plan)
    subscribe("ARENA_OPPONENT_UPDATE", refresh, plan and plan.arena)
    subscribe("ARENA_PREP_OPPONENT_SPECIALIZATIONS", refresh, plan and plan.arena)
end

function Markers.Release(state)
    if state.unitMarker then
        state.unitMarker.frame:Hide()
        state.unitMarker.frameShown = false
    end
end
