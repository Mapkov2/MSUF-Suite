local _, P = ...
-- The All nameplates tab (NameplatesWorkspace): "Pick a look for all nameplates" on the generic look page
-- (Menu/LookPage.lua) beside every plate type at once (NameplatesMultiPreview).
--   Cards: Current look, MSUF Default (look 4), Modern Dark (the setup preset), Candies (look 1), MSUF Blizzard (the
--   setup preset), Blizzard (look 2). A card writes, for every plate type, its look setting and the appearance
--   settings that look governs (Looks.Appearance: colors, textures, fonts, borders, bar shapes); positions, sizes,
--   parts on or off, names-only, visibility, distance, stacking, aura filters and lists stay. Current look restores
--   the same set. The two setup presets come through the preset reader once per session (cold path);
--   a client without one does not show its card.
--   "Friendly players and NPCs": four bundles of the existing friendly name settings, one undo step each.
--   "For all nameplates": the Whole nameplate part (size, font, distance, stacking) of the plate type shown last.
-- Cold path only: built on the tab's first show, pictures repaint after a write while the tab shows.
local Looks = {}
P.NameplatesLooks = Looks
local ID = "nameplates"
local KINDS = { "enemy", "neutral", "friendly", "friendlyNpc" }
local CARDS = {
    { key = 4, name = "MSUF Default" },
    { key = "modernDark", name = "Modern Dark" },
    { key = 1, name = "Candies" },
    { key = "blizzard", name = "MSUF Blizzard" },
    { key = 2, name = "Blizzard", note = "The game's own" },
}
-- The two plates of a card picture: the target enemy with its cast, and a neutral. The scene is just their size
-- (side auras included), so they fill the card at any width.
local CARD_SAMPLES = {
    { side = "enemy", scope = "enemy", role = 4, health = 53, cast = true, target = true, y = 22 },
    { side = "enemy", scope = "neutral", role = 8, health = 100, y = -40 },
}
local SCENE_W, SCENE_H = 264, 104
local FRIENDLY = {
    { key = "name", name = "Just the name", values = { friendlyNamesOnly = 2, friendlyNameClassColor = 2, friendlyNPCs = 5,
        friendlyNpcPlateNameTypeColor = true } },
    { key = "quiet", name = "Quiet name", values = { friendlyNamesOnly = 2, friendlyNameClassColor = 3, friendlyNPCs = 5,
        friendlyNpcPlateNameTypeColor = false } },
    { key = "bar", name = "Name and bar", values = { friendlyNamesOnly = 4, friendlyNPCs = 2 } },
    { key = "blizzard", name = "Blizzard", values = { friendlyNamesOnly = 1, friendlyNameClassColor = 1, friendlyNPCs = 1 } },
}

------------------------------------------------------------------ what a look writes
local keys, layoutValues = nil, {}

-- Appearance only: colors, textures, fonts and their outline or shadow, borders, frames, glow, bar shapes and the
-- color rules. Never a position, size, width, height, anchor, a part switched on or off, visibility, timing or
-- behavior: those stay what the player set (a look changes how the plates look, not what they show or where).
local LOOK_SECTIONS = { barGradients = true, nativeTextures = true, enemyColors = true, roleColors = true,
    frameOutline = true }
local LOOK_NAMES = { "Look$", "Colors?$", "Texture$", "Font$", "CustomFont$", "Outline$", "OutlineMode$", "Shadow$",
    "ShadowEnabled$", "Style$", "ColorEnabled$", "Backdrop%u%l+$", "Border%u?%l*$", "OuterFrame%u?%l*$",
    "Glow%u?%l*$", "RoundedHealth$", "SlantedHealth$", "SlantedDirection$", "HighlightBorderSize$" }
local NOT_LOOK = { "Offset[XY]$", "%l[XY]$", "Saved$", "Anchor$", "Point$", "Width", "Height", "Delta$" }
function Looks.Appearance(key, rule)
    for _, pattern in ipairs(NOT_LOOK) do
        if key:find(pattern) then return false end
    end
    if LOOK_SECTIONS[rule.section] then return true end
    for _, pattern in ipairs(LOOK_NAMES) do
        if key:find(pattern) then return true end
    end
    return false
end

-- Each plate type's look setting, and every visual or preset setting that look governs. Class Style too: a batch
-- with a color clears it (Suite.lua StoreValues), so Current look must put it back.
function Looks.Keys()
    if keys then return keys end
    local look, Kinds = P.catalog[ID].look, P.Suite.NameplateKinds
    local owners, seen = {}, { classStyle = true }
    keys = { "classStyle" }
    local function Add(key)
        local rule = P.catalog[ID].rules[key]
        if not seen[key] and rule and owners[look.keyFor(key) or ""] and Looks.Appearance(key, rule) then
            seen[key] = true
            keys[#keys + 1] = key
        end
    end
    for _, kind in ipairs(KINDS) do owners[Kinds.Key(kind, "look")] = true end
    for key in pairs(owners) do Add(key) end
    for key in pairs(look.visualKeys) do Add(key) end
    for _, preset in pairs(look.presets or {}) do
        for key in pairs(preset) do Add(key) end
    end
    table.sort(keys)
    return keys
end

-- A look choice: what choosing it on every plate type writes today (its preset's settings of that type).
local function PresetValues(choice)
    local look = P.catalog[ID].look
    local preset = look.presets and look.presets[choice]
    if not preset then return nil end
    local values = {}
    for _, key in ipairs(Looks.Keys()) do
        if look.keyFor(key) == key then values[key] = choice
        elseif preset[key] ~= nil then values[key] = preset[key] end
    end
    return values
end

-- A setup layout: the values of the same settings in the Suite's setup preset (the catalog default where the
-- preset keeps one), nil when this client has no such preset. Read once per session.
local function LayoutValues(layout)
    local cached = layoutValues[layout]
    if cached ~= nil then return cached or nil end
    local modules = P.Suite.Presets.LayoutModules(layout)
    local plates = modules and modules.nameplates
    local values = false
    if type(plates) == "table" then
        local rules = P.catalog[ID].rules
        values = {}
        for _, key in ipairs(Looks.Keys()) do
            local value = plates[key]
            if value == nil then value = rules[key].default end
            values[key] = value
        end
    end
    layoutValues[layout] = values
    return values or nil
end

function Looks.Values(key)
    if type(key) == "number" then return PresetValues(key) end
    return LayoutValues(key)
end

------------------------------------------------------------------ pictures
-- The saved settings with a card's values over them (Kinds.Resolve reads every key of a full table).
local function CardConfig(values)
    local live = P.S.Config(ID)
    if not values then return live end
    local config = {}
    for key, value in pairs(live) do config[key] = value end
    for key, value in pairs(values) do config[key] = value end
    return config
end

local function RenderScene(scene)
    for _, plate in ipairs(scene.plates) do
        local s = plate.sample
        P.NameplatesMultiPreview.Render(plate.editor, s)
        s.cell:SetScale(plate.editor.scope == "neutral" and .75 or 1)
    end
end

local function PaintCard(ui, picture, values)
    local Multi, scene = P.NameplatesMultiPreview, picture.scene
    if not scene then
        P.T.ApplyMenuFont(picture:GetParent().name, nil, "card")
        picture:GetParent().name:SetScale(1.2)
        scene = CreateFrame("Frame", nil, picture)
        P.Suite.PixelLayoutRegion(scene)
        scene:SetSize(SCENE_W, SCENE_H)
        scene:SetPoint("CENTER", picture, "CENTER", 0, 0)
        scene.plates = {}
        for index, info in ipairs(CARD_SAMPLES) do
            local editor = Multi.Editor(ui, scene, info)
            scene.plates[index] = { editor = editor, sample = Multi.Plate(editor, info, 0, info.y) }
        end
        picture.scene = scene
    end
    local width, height = picture:GetWidth() or 0, picture:GetHeight() or 0
    if width > 0 and height > 0 then scene:SetScale(math.max(.05, math.min(width / SCENE_W, height / SCENE_H))) end
    P.NameplatesPreviewState.PaintWith(CardConfig(values), RenderScene, scene)
end

-- A friendly tile: the name as it would show (class colored, quiet, over a bar, or the game's own).
local TILE_COLORS = { name = { 0.25, 0.78, 0.92 }, quiet = { 0.92, 0.92, 0.92 }, bar = { 0.92, 0.92, 0.92 },
    blizzard = { 0.45, 0.6, 1 } }
local function PaintTile(item, picture)
    if picture.name then return end
    local T = P.T
    local name = T.Font(picture, item.key == "bar" and "GameFontHighlightSmall" or "GameFontNormal", "", T.colors.text)
    name:SetPoint("CENTER", picture, "CENTER", 0, item.key == "bar" and 8 or 2)
    P.SetTranslatedText(name, "Jainara")
    local color = TILE_COLORS[item.key]
    name:SetTextColor(color[1], color[2], color[3], 1)
    if item.key == "bar" then
        local bar = picture:CreateTexture(nil, "ARTWORK")
        bar:SetSize(96, 7)
        bar:SetPoint("TOP", name, "BOTTOM", 0, -3)
        bar:SetColorTexture(0.25, 0.78, 0.92, 1)
    end
    picture.name = name
end

------------------------------------------------------------------ the page
local function Available(item)
    return function()
        local rules = P.catalog[ID].rules
        for key in pairs(item.values) do
            if not rules[key] then return false end
        end
        return true
    end
end

-- Each setup card reads a complete profile. Prepare at most one per frame, including unavailable layouts.
local function PrepareLayout()
    for _, card in ipairs(CARDS) do
        if type(card.key) == "string" and layoutValues[card.key] == nil then
            LayoutValues(card.key)
            return false
        end
    end
    return true
end

local function Spec(ui)
    local tiles = {}
    for index, item in ipairs(FRIENDLY) do
        tiles[index] = { key = item.key, name = item.name, values = item.values, available = Available(item) }
    end
    return { id = ID, page = "suite_nameplates", scope = "All nameplates", columns = 2, stone = true, firstPaintBatch = 1,
        title = "Pick a look for all nameplates", caption = "Enemy and neutral plates match. Friendly ones you choose below.",
        looks = CARDS, keys = Looks.Keys, values = Looks.Values, prepare = PrepareLayout,
        paint = function(_, picture, values) PaintCard(ui, picture, values) end,
        rows = { { kind = "tiles", title = "Friendly players and NPCs", caption = "most players only want the name here",
            columns = 4, minWidth = 96, height = 84, items = tiles, paint = PaintTile } },
        wide = { title = "For all nameplates", caption = "size, font, distance, stacking",
            click = function() P.NameplatesNav.SelectPart(nil, { view = true }) end } }
end

-- The look column of the editor ui, built on its first use (NameplatesPreviewLayout places it).
function Looks.Page(ui)
    local page = ui.looksPage
    if not page then
        page = P.LookPage.New(ui.body, Spec(ui))
        ui.looksPage = page
    end
    return page
end
