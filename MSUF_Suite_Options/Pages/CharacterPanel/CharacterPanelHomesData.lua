local _, P = ...
-- The Character tab's homes (format: Menu/EditorHomes.lua) on both scopes (own character, inspect): list rows,
-- sections and the style tiles, keyed on the registry's part and setting keys (CharacterPanelRegistryData.lua).
-- The header fields are a picker home (a tile with its switch each; the picked field's settings below). The tab
-- bar's checklist stays in the Tabs home; custom tabs, tab order and positions stay in the preview and its toolbar.
local BINDINGS = "reputationBindingTab currencyBindingTab pvpBindingTab professionsBindingTab statisticsBindingTab "
    .. "characterBindingSlot1 characterBindingSlot2 characterBindingSlot3 characterBindingSlot4 characterBindingSlot5 "
    .. "characterBindingSlot6 characterBindingSlot7 characterBindingSlot8"
local RANKS = "reputationColorHated reputationColorHostile reputationColorUnfriendly reputationColorNeutral "
    .. "reputationColorFriendly reputationColorHonored reputationColorRevered reputationColorExalted"

local function Field(name)
    local prefix = "header" .. name
    return { ["Color"] = prefix .. "Color", ["Font"] = prefix .. "Font " .. prefix .. "Outline " .. prefix .. "Rendering",
        ["Shadow"] = prefix .. "Shadow " .. prefix .. "ShadowOpacity " .. prefix .. "ShadowDistance" }
end

P.CharacterPanelHomesData = {
    homes = {
        { key = "window", label = "Whole window", sub = "Style, border, key bindings", switch = "panel",
            parts = { "panel", "outline", "header" }, sections = { "+Style", "+Border", "Key bindings" },
            styles = { ["Style"] = "tiles" } },
        { key = "header", label = "Header", sub = "Portrait, name, level, item level", picker = true,
            parts = { "portrait", "name", "level", "class", "specialization", "guild", "zone", "itemLevel" },
            sections = { "+Color", "+Font", "Shadow" } },
        { key = "tabs", label = "Tabs", sub = "Which tabs show, start tab, search", parts = { "tabs", "overview", "gear",
            "attributes", "skills", "pvp", "statistics", "compare", "customTab" },
            sections = { "+Shown tabs", "+Start tab", "Overview", "Search boxes" } },
        { key = "reputation", label = "Reputation", sub = "Values, bars, rank colors", switch = "reputation",
            parts = { "reputation", "reputationBars" }, sections = { "+Reputation tab", "+Bars", "Rank colors" } },
        { key = "currency", label = "Currency", sub = "Icons, caps, sort, search", switch = "currency", parts = { "currency" },
            sections = { "+What it shows", "+Sort and search" } },
        { key = "reputationBar", label = "Reputation bar", sub = "A faction's bar on your screen", switch = "reputationBar",
            parts = { "reputationBar" }, sections = { "+Reputation bar", "+Bar", "Background", "Border", "Text", "Size and place" } },
        { key = "details", label = "Character details", sub = "Blizzard's window: gear details", switch = "characterDetails",
            parts = { "characterDetails" }, sections = { "+Character details" } },
        { key = "stats", label = "Character stats", sub = "Blizzard's stats: diminishing returns", switch = "characterStats",
            parts = { "characterStats" }, sections = { "+Character stats" } },
    },
    rules = {
        panel = { ["Style"] = "mode skin:character.view uiShape", ["Key bindings"] = BINDINGS },
        outline = { ["Border"] = "windowOutline windowOutlineColor" },
        name = Field("Name"), level = Field("Level"), class = Field("Class"), specialization = Field("Specialization"),
        guild = Field("Guild"), zone = Field("Zone"), itemLevel = Field("ItemLevel"),
        tabs = { ["Start tab"] = "homeTab", ["Search boxes"] = "searchTabs" },
        overview = { ["Shown tabs"] = "tabVisible.overview", ["Overview"] = "showFullStats showEquipmentSetsInOverview" },
        gear = { ["Shown tabs"] = "showEquipmentTab" },
        attributes = { ["Shown tabs"] = "showAttributesTab" },
        skills = { ["Shown tabs"] = "tabVisible.skills" },
        pvp = { ["Shown tabs"] = "tabVisible.pvp" },
        statistics = { ["Shown tabs"] = "tabVisible.statistics" },
        compare = { ["Shown tabs"] = "tabVisible.compare" },
        reputation = { ["Reputation tab"] = "reputationValue reputationGoal tabVisible.reputation" },
        reputationBars = { ["Bars"] = "showReputationBars reputationBarHeight reputationBarColor", ["Rank colors"] = RANKS },
        currency = {
            ["What it shows"] = "currencyIcons currencyCaps currencyHideZero currencyShowInactive tabVisible.currency",
            ["Sort and search"] = "currencySort currencySearch",
        },
        reputationBar = {
            ["Reputation bar"] = "reputationBar:factionID",
            ["Bar"] = "reputationBar:barTexture reputationBar:barColor reputationBar:showSegments",
            ["Background"] = "reputationBar:backgroundTexture reputationBar:backgroundColor reputationBar:trackOpacity",
            ["Border"] = "reputationBar:borderSize reputationBar:borderColor",
            ["Text"] = "reputationBar:showName reputationBar:showPercent reputationBar:font reputationBar:fontSize "
                .. "reputationBar:textColor reputationBar:outline reputationBar:fontRendering reputationBar:fontShadow "
                .. "reputationBar:fontShadowOpacity reputationBar:fontShadowDistance",
            ["Size and place"] = "reputationBar:width reputationBar:height reputationBar:manualPosition",
        },
        characterDetails = { ["Character details"] = "skin:characterDetails.expanded skin:characterDetails.styleEQoL "
            .. "skin:characterDetails.inlineGear skin:characterDetails.showItemLevel skin:characterDetails.showEnchants "
            .. "skin:characterDetails.showGems skin:characterDetails.showUpgradeTrack skin:characterDetails.showDurability "
            .. "skin:characterDetails.wideLayout" },
        characterStats = { ["Character stats"] = "skin:characterStats.diminishingReturns" },
    },
    -- Catalog choices (Catalog/CharacterPanel.lua mode): Basic (Blizzard's windows with the Basic skin), Suite.
    tiles = {
        ["window/Style"] = { { label = "Basic", set = { mode = 1 } }, { label = "Suite", set = { mode = 2 } } },
    },
}
-- WoW Forever has no stats window skin and no specialization to name (Retail's parts): the home and the header's tile go,
-- the list stays the same otherwise.
if P.Suite.Client.isForever then
    table.remove(P.CharacterPanelHomesData.homes)
    P.CharacterPanelHomesData.rules.characterStats = nil
    table.remove(P.CharacterPanelHomesData.homes[2].parts, 5)
    P.CharacterPanelHomesData.rules.specialization = nil
end
