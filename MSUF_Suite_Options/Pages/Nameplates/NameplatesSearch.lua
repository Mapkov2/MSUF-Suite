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

function A.Words(partKey) return P.NameplatesElements.WORDS[partKey] end

-- The page's search box asks P.NameplatesSearch when it searches (contracts replace it).
function A.SearchApi() return P.NameplatesSearch end
