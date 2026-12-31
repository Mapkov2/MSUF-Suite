local _, P = ...
-- The All nameplates tab (NameplatesWorkspace): "Pick a look for all nameplates" on the generic look page
-- (Menu/LookPage.lua) beside every plate type at once (NameplatesMultiPreview).
--   Cards: Current look, MSUF Default (look 4), Modern Dark (the setup preset), Candies (look 1), MSUF Blizzard (the
--   setup preset), Blizzard (look 2) and, on Forever, Classic (gold-rimmed, the level in an elite ring). A card
--   writes, for every plate type, its look setting and the appearance settings that look governs (Looks.Appearance:
--   colors, textures, fonts, borders, bar shapes); positions, sizes, parts on or off, names-only, visibility,
--   distance, stacking, aura filters and lists stay, except Classic's centered names and ringed level numbers for
--   enemies and neutrals. Current look restores the same set. The two setup presets come through the preset reader
--   once per session (cold path); a client without one does not show its card.
--   "Friendly players and NPCs": four bundles of the existing friendly name settings, one undo step each.
--   "Size": the Nameplate size of every plate type at once (each type keeps its own under Whole nameplate).
--   The overview uses the same switches as the individual player panels.
-- Cold path only: built on the tab's first show, pictures repaint after a write while the tab shows.
local Looks = {}
P.NameplatesLooks = Looks
local ID = "nameplates"
local KINDS = { "enemy", "neutral", "friendly", "friendlyNpc" }
local CLASSIC = "foreverClassic"
local CARDS = {
    { key = 4, name = "MSUF Default" },
    { key = "modernDark", name = "Modern Dark" },
    { key = 1, name = "Candies" },
    { key = "blizzard", name = "MSUF Blizzard" },
    { key = 2, name = "Blizzard", note = "The game's own" },
}
if P.Suite.Client.isForever then CARDS[#CARDS + 1] = { key = CLASSIC, name = "Classic" } end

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
local keys, layoutValues, lookKeys = nil, {}, {}

-- Appearance only: colors, textures, fonts and their outline or shadow, borders, frames, glow, bar shapes and the
-- color rules. The Classic card also owns its centered names and ringed levels so Current look can undo them.
-- Other positions, dimensions, part switches, visibility, timing and behavior stay what the player set.
local LOOK_SECTIONS = { barGradients = true, nativeTextures = true, enemyColors = true, roleColors = true,
    frameOutline = true }
local LOOK_NAMES = { "Look$", "Colors?$", "Texture$", "Font$", "CustomFont$", "Outline$", "OutlineMode$", "Shadow$",
    "ShadowEnabled$", "Style$", "ColorEnabled$", "Backdrop%u%l+$", "Border%u?%l*$", "OuterFrame%u?%l*$",
    "Glow%u?%l*$", "RoundedHealth$", "SlantedHealth$", "SlantedDirection$", "HighlightBorderSize$",
    "LevelAppearance$", "BaseFillEnabled$" }
local NOT_LOOK = { "Offset[XY]$", "%l[XY]$", "Saved$", "Anchor$", "Point$", "Width", "Height", "Delta$", "PlateSize$", "GlowSize$" }
local CLASSIC_PLACEMENT = { enemyCenterName = true, neutralCenterName = true,
    enemyLevelEnabled = true, neutralLevelEnabled = true, enemyLevelAnchor = true, neutralLevelAnchor = true,
    enemyLevelOffsetX = true, neutralLevelOffsetX = true, enemyLevelOffsetY = true, neutralLevelOffsetY = true }
for _, kind in ipairs(KINDS) do CLASSIC_PLACEMENT[kind .. "LevelElite"] = true end
local function ClassicExtra(key)
    return CLASSIC_PLACEMENT[key] or key:match("LevelAppearance$") or key:match("BaseFillColor$")
end
function Looks.Appearance(key, rule)
    if CLASSIC_PLACEMENT[key] then return P.Suite.Client.isForever == true end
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
    local spec, Kinds = P.catalog[ID], P.Suite.NameplateKinds
    local look, seen = spec.look, { classStyle = true }
    local IsPlateKey = P.NameplatesRegistry.IsPlateKey
    keys = { "classStyle" }
    local function Add(key, explicit)
        if seen[key] then return end
        local rule = spec.rules[key]
        if not rule or not (explicit or IsPlateKey(key)) then return end
        -- A rejected key may also occur in several presets.
        seen[key] = true
        if Looks.Appearance(key, rule) then keys[#keys + 1] = key end
    end
    for _, kind in ipairs(KINDS) do
        local key = Kinds.Key(kind, "look")
        lookKeys[key] = true
        Add(key)
    end
    for key in pairs(look.visualKeys) do Add(key) end
    for _, preset in pairs(look.presets or {}) do
        for key in pairs(preset) do Add(key) end
    end
    if P.Suite.Client.isForever then
        for _, kind in ipairs({ "enemy", "neutral" }) do
            Add(Kinds.Key(kind, "enemyBaseFillEnabled"))
            Add(Kinds.Key(kind, "enemyBaseFillColor"))
        end
        for key in pairs(CLASSIC_PLACEMENT) do Add(key, true) end
    end
    table.sort(keys)
    return keys
end

-- Each named look owns the single-color switch so a saved Classic fill cannot mask its palette.
-- Keep the custom swatch available when the switch is off.
-- A look choice: what choosing it on every plate type writes today (its preset's settings of that type).
local function PresetValues(choice)
    local look = P.catalog[ID].look
    local preset = look.presets and look.presets[choice]
    if not preset then return nil end
    local values = {}
    for _, key in ipairs(Looks.Keys()) do
        if lookKeys[key] then values[key] = choice
        elseif key:match("BaseFillEnabled$") then values[key] = preset[key] == true
        elseif not ClassicExtra(key) and preset[key] ~= nil then values[key] = preset[key] end
    end
    return values
end

-- A setup layout: the values of the same settings in the Suite's setup preset (the catalog default where the
-- preset keeps one), nil when this client has no such preset. Read once per session.
local function LayoutValues(layout)
    local cached = layoutValues[layout]
    if cached ~= nil then return cached or nil end
    local modules = P.Suite.Presets.LayoutModules(layout, Looks.Keys())
    local plates = modules and modules.nameplates
    local values = false
    if type(plates) == "table" then
        local rules = P.catalog[ID].rules
        values = {}
        for _, key in ipairs(Looks.Keys()) do
            local value = plates[key]
            if value == nil then value = rules[key].default end
            if not ClassicExtra(key) then values[key] = value end
        end
    end
    layoutValues[layout] = values
    return values or nil
end

-- The Forever reference: rounded bars with gold edges, blue enemy and neutral health, steel-teal casts, centered names
-- and the level in a gold elite ring right of the bar. Keep dimensions, filters and other indicators. (Rounded casts
-- follow MSUF's shared castbar style.)
local CLASSIC_TRIM = { OutlineMode = 3, BorderEnabled = true, BorderSize = 1, BorderColor = "bd9958",
    BackdropEnabled = true, BackdropColor = "203851", BackdropAlpha = 100, RoundedHealth = true,
    NativeCastFillColor = "83b0b5", LevelAppearance = 1, LevelElite = true }
-- Enemies and neutrals. Level anchor 7 = Right (NameplateStyle.AnchorLabels); X moves the default 24 px ring just
-- outside the bar's end.
local CLASSIC_PLATE = { CenterName = true, LevelEnabled = true, LevelAnchor = 7, LevelOffsetX = 13, LevelOffsetY = 0,
    BaseFillEnabled = true, BaseFillColor = "3f9be2" }
local function ClassicValues()
    if not P.Suite.Client.isForever then return nil end
    local values = PresetValues(4)
    for _, kind in ipairs(KINDS) do
        values[kind .. "Look"] = 3
        for suffix, value in pairs(CLASSIC_TRIM) do values[kind .. suffix] = value end
    end
    for _, kind in ipairs({ "enemy", "neutral" }) do
        for suffix, value in pairs(CLASSIC_PLATE) do values[kind .. suffix] = value end
    end
    return values
end

function Looks.Values(key)
    if type(key) == "number" then return PresetValues(key) end
    if key == CLASSIC then return ClassicValues() end
    return LayoutValues(key)
end

------------------------------------------------------------------ pictures
-- Read unchanged settings from the live config without copying it for every picture.
local function CardConfig(values)
    local live = P.S.Config(ID)
    if not values then return live end
    local config = setmetatable({}, { __index = live })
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

-- Prepare at most one setup card per frame, including unavailable layouts.
local function PrepareLayout()
    for _, card in ipairs(CARDS) do
        if type(card.key) == "string" and card.key ~= CLASSIC and layoutValues[card.key] == nil then
            LayoutValues(card.key)
            return false
        end
    end
    return true
end

-- A different named look must not inherit Classic's exclusive colors and placement. The values Classic replaced stay
-- with the profile (moduleState.nameplates.beforeClassic), so a second copy of the page, a /reload and Undo know them.
local recipe
local function BeforeClassic()
    recipe = recipe or ClassicValues()
    local state = P.S.ModuleState(ID, false)
    local before = state and state.beforeClassic
    return type(before) == "table" and before or nil
end

-- Classic still holds a setting it replaced: its own value, neither edited nor reset since.
local function Held(before, setting)
    return before and before[setting] ~= nil and P.Get(ID, setting) == recipe[setting] and P.Edited(ID, setting)
end

-- What a pick of that card writes, so its picture shows the same: other looks keep their previous setting scope.
local function Leaving(values, key)
    local before = BeforeClassic()
    if not (before and values and key ~= CLASSIC and key ~= P.LookPage.CURRENT) then return values end
    local merged = {}
    for setting, value in pairs(values) do merged[setting] = value end
    for setting in pairs(recipe) do
        if Held(before, setting) then merged[setting] = before[setting] end
    end
    return merged
end

-- What Classic replaces when these values are written, nil when they are not Classic's (Current look can be).
local function Replaced(values)
    local before, replaced = BeforeClassic(), {}
    for setting, value in pairs(recipe) do
        if ClassicExtra(setting) then
            if values[setting] ~= value then return nil end
            if Held(before, setting) then replaced[setting] = before[setting] else replaced[setting] = P.Get(ID, setting) end
        end
    end
    return replaced
end

local function WriteLook(label, values, key)
    if not key then return P.SetMany(ID, values, label) end
    values = Leaving(values, key)
    local replaced = Replaced(values)
    return P.WithHistory(label, "suite:nameplates.multiple", function()
        local ok = P.SetMany(ID, values, label)
        if ok then P.S.ModuleState(ID).beforeClassic = replaced end
        return ok
    end, "provider:MSUF_Suite")
end

local function SkinAvailable()
    if P.Get(ID, "enemyLook") ~= 2 or P.Get(ID, "friendlyLook") ~= 2 then return true end
    P.M.ShowStatusFeedback(P.Tr("Choose a nameplate look other than Blizzard under Look."), "warning", 3)
    return false
end

-- "Size": a chip writes every plate type's Nameplate size in one undo step and is marked while all types hold it.
-- The Blizzard look keeps the game's own size (NameplateStyle OwnSize).
local function SizeChip(page, parent, item)
    local chip = P.LookPage.Surface(parent)
    chip.item, chip.choice = item, true
    chip.text = P.T.Font(chip, "GameFontHighlight", "", P.T.colors.text)
    chip.text:SetPoint("CENTER")
    P.SetTranslatedText(chip.text, P.Tr(item.name))
    chip:SetScript("OnClick", function()
        if item.needsSkin and not SkinAvailable() then return end
        P.LookPage.ApplyTile(page, item.row, item)
    end)
    return chip
end

local function SizeRow()
    local row = { kind = "chips", title = "Size", make = SizeChip, items = {} }
    for choice, name in ipairs(P.catalog[ID].rules.enemyPlateSize.choices) do
        local values = {}
        for _, kind in ipairs(KINDS) do values[kind .. "PlateSize"] = choice end
        row.items[choice] = { name = name, values = values, row = row,
            get = function() return P.LookPage.Matches(ID, values) end }
    end
    return row
end

local function SwitchChip(page, parent, item)
    local chip = P.LookPage.Surface(parent)
    chip.item = item
    chip.text = P.T.Font(chip, "GameFontHighlight", "", P.T.colors.text)
    chip.text:SetPoint("LEFT", chip, "LEFT", 5, 0)
    P.SetTranslatedText(chip.text, P.Tr(item.name))
    local model = {}
    function model.Presence() return item.name, item.get() == true end
    function model.Locked() return nil end
    function model.SetPresence(_, _, on)
        if item.set(on) == false then return false end
        page:Refresh(true)
        return true
    end
    local holder = { model = model, texts = { presenceTitle = P.Tr(item.name), presenceHelp = "Turns this on or off." } }
    chip.toggle = P.ElementList.Switch(holder, chip, item)
    chip:SetScript("OnClick", chip.toggle:GetScript("OnClick"))
    return chip
end

local function MarkChip(chip, on)
    if chip.toggle then P.ElementList.PaintSwitch(chip.toggle, on) end
    P.LookPage.SetSelected(chip, on)
end

local function ClassRow()
    local rows, label = P.NameplatesSettingRows, "Class icon"
    local row = { kind = "chips", title = "With the name", make = SizeChip, mark = MarkChip, items = { {
        name = label, make = SwitchChip,
        get = function()
            local enemy, friendly = rows.ClassOn("enemyIdentityIcons"), rows.ClassOn("friendlyIdentityIcons")
            if enemy ~= friendly then return "mixed" end
            return enemy
        end,
        set = function(on)
            if on and not SkinAvailable() then return false end
            return P.SetMany(ID, { enemyIdentityIcons = rows.ClassValue("enemyIdentityIcons", on),
                friendlyIdentityIcons = rows.ClassValue("friendlyIdentityIcons", on) }, P.Tr(label))
        end } } }
    for _, mode in ipairs({ 2, 5, 6 }) do
        local values = { enemyIdentityIcons = mode, friendlyIdentityIcons = mode }
        local label = mode == 2 and "Blizzard" or P.Suite.NameplateExtensions.IdentityIcons[mode]
        row.items[#row.items + 1] = { name = label, values = values, row = row, needsSkin = true,
            get = function() return P.LookPage.Matches(ID, values) end }
    end
    return row
end

local function RealmRow()
    local label = "Hide realm names"
    return { kind = "chips", title = "Realm", make = SwitchChip, mark = MarkChip, items = { { name = label,
        get = function()
            local friendly, enemy = P.Get(ID, "friendlyRealm") == 3, P.Get(ID, "enemyHideRealm")
            if friendly ~= enemy then return "mixed" end
            return friendly
        end,
        set = function(on)
            P.SetMany(ID, { friendlyRealm = on and 3 or 2, enemyHideRealm = on }, P.Tr(label))
        end } } }
end

local function Spec(ui)
    local forever, tiles = P.Suite.Client.isForever, {}
    for index, item in ipairs(FRIENDLY) do
        tiles[index] = { key = item.key, name = item.name, values = item.values, available = Available(item) }
    end
    return { id = ID, page = "suite_nameplates", scope = "All nameplates", columns = 2, stone = true, firstPaintBatch = 1,
        title = "Pick a look for all nameplates", caption = "Enemy and neutral plates match. Friendly ones you choose below.",
        looks = CARDS, keys = Looks.Keys, values = Looks.Values, prepare = PrepareLayout,
        get = forever and function(key) return P.Get(ID, key) end or nil,
        write = forever and WriteLook or nil,
        paint = function(card, picture, values)
            -- Current is always first. Publish the saved settings once for the
            -- gallery, even when the runtime skin has not yet been loaded.
            if card.key == P.LookPage.CURRENT then P.Suite.NameplateKinds.Resolve(P.S.Config(ID)) end
            PaintCard(ui, picture, forever and Leaving(values, card.key) or values)
        end,
        rows = { { kind = "tiles", title = "Friendly players and NPCs", caption = "most players only want the name here",
            columns = 4, minWidth = 96, height = 84, items = tiles, paint = PaintTile }, SizeRow(), P.ShapeRow(ID), ClassRow(),
            not forever and RealmRow() or nil },
        wide = { title = "For all nameplates", caption = "Distance and stacking",
            click = function() P.NameplatesOverlay.OpenAll(ui) end } }
end

-- The look column of the editor ui, built on its first use (NameplatesPreviewLayout places it).
function Looks.Page(ui)
    local page = ui.looksPage
    if not page then
        page = P.LookPage.New(ui.body, Spec(ui))
        -- EditorNav records the overview itself, including its scroll position.
        ui.lookPage, ui.looksPage = page, page
        page.OpenLooks = function() P.NameplatesWorkspace.Open("all") end
    end
    page.active = true
    return page
end
