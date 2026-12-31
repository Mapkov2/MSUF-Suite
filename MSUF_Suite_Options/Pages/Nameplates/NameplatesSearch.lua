local _, P = ...
-- The Nameplates search (plan D7, D12): the shared editor search
-- (Menu/EditorSearch.lua: one index over every setting the registry places in
-- a part and group, built on the first query; Query for the page's search
-- box, Entries for MSUF's menu search, Open through P.NameplatesNav). The
-- nameplate parts: MSUF's own nameplate settings carry no catalog rule and
-- are named like MSUF's Fonts, Colors and Castbar pages name them (keys
-- without a name have no control of their own on the page); the elements'
-- search words; retired bar settings stay out.
local ID = "nameplates"
local mod = P.EditorShell.Module(ID)
local Search = P.EditorSearch.New(mod)
P.NameplatesSearch = Search
Search.KINDS = P.NameplatesRegistry.KINDS
local A = mod.adapter

A.HostLabels = {
    ["nameplates.fontOverride"] = "Use custom settings for this scope", ["nameplates.fontKey"] = "Nameplate font",
    ["nameplates.noOutline"] = "Outline", ["nameplates.boldText"] = "Outline",
    ["nameplates.fontColorR"] = "Default font color", ["nameplates.fontColorG"] = "Default font color",
    ["nameplates.fontColorB"] = "Default font color",
    ["nameplates.fontMonochrome"] = "Rendering", ["nameplates.fontSlug"] = "Rendering",
    ["nameplates.textBackdrop"] = "Text shadow", ["nameplates.fontShadowOpacity"] = "Shadow opacity",
    ["nameplates.fontShadowStrength"] = "Shadow opacity", ["nameplates.fontShadowDistance"] = "Shadow distance",
    ["nameplates.fontTextAlpha"] = "Text opacity", ["nameplates.fontBaselineOffset"] = "Baseline",
    ["nameplates.nameColorMode"] = "Player Name Color", ["nameplates.nameClassColor"] = "Player Name Color",
    ["nameplates.nameColorR"] = "Custom player name color", ["nameplates.nameColorG"] = "Custom player name color",
    ["nameplates.nameColorB"] = "Custom player name color",
    ["nameplates.npcNameRed"] = "NPC / Boss Name Color", ["nameplates.nameNpcClassColor"] = "NPC / Boss Name Color",
    ["nameplates.nameFormat"] = "Shorten names", ["nameplates.shortenNames"] = "Shorten names",
    ["nameplates.shortenNameMaxChars"] = "Approx. name length",
    ["colors.npc.color.friendly"] = "Friendly NPC Color",
    ["general.kickReadyShowNameplates"] = "Show on enemy nameplates (MSUF Suite)",
}

function A.HostAvailable(key)
    if key:find("^nameplates%.") then return P.NameplateFonts.HostTypography() and true or false end
    return true
end

function A.Searchable(_, key) return not P.NameplateBarTextures.LegacyRule(key) end

-- Spell IDs use a dedicated list editor. Include that editor in Find in <plate> as well as the global search.
function A.SearchHidden(_, key)
    local record = P.NameplatesRegistry.Setting(key)
    return record and record.editor == "overlay:spellList"
end

function A.Words(partKey) return P.NameplatesElements.WORDS[partKey] end

-- The page's search box asks P.NameplatesSearch when it searches (contracts replace it).
function A.SearchApi() return P.NameplatesSearch end

-- The language index owns the keys. A custom name belongs to one plate type,
-- not to every setting that shares its part.
function A.SearchLabel(part, kind, info, state)
    local key = P.NameplatesRegistry.NameKey(part, kind)
    if not key then return part.label end
    local name = { info = info, key = key, kind = kind }
    info.names = info.names or {}
    info.names[kind] = name
    state.names = state.names or {}
    state.names[#state.names + 1] = name
end

local list = Search.List()
local CustomName = P.Suite.NameplateAuraDisplay.CustomName

-- An open list can survive a profile switch or a separate page query. Compare
-- the displayed revision first, then just the twelve names in the live profile.
function list.Current(revision)
    local state = mod.searchState.index
    if not state or revision ~= list.revision then return false end
    if not state.names then return true end
    local config = P.S.Config(ID)
    for _, name in ipairs(state.names) do
        if name.label ~= CustomName(config, name.key) then return false end
    end
    return true
end

function A.NamedParts(state, query, kind, parts, otherParts)
    local config = P.S.Config(ID)
    for _, name in ipairs(state.names) do
        local label = CustomName(config, name.key)
        if label ~= name.label then
            name.label, name.fold = label, label and Search.Fold(label)
            list.revision = (list.revision or 0) + 1
        end
        local at = label and name.fold:find(query, 1, true)
        name.matched = at
        if at then
            local tier = name.fold == query and 1 or at == 1 and 2 or 4
            local bucket = (name.kind == kind and parts or otherParts)[tier]
            bucket[#bucket + 1] = { info = name.info, kind = name.kind, label = label, order = name.info.order, tier = tier }
        end
    end
end
