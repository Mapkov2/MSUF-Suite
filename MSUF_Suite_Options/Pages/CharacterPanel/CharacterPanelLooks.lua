local _, P = ...
-- Presets (Looks) for the Character Panel tab on the shared LookPage framework (Menu/LookPage.lua).
-- Cards switch cleanly between Suite, Basic Enhanced (Blizzard + EnhanceQoL-style gear details),
-- Basic Clean, Basic Wide, Basic List (Retail), and Pure Blizzard (Off). Chips toggle Basic & Suite
-- character details right beside the live Basic / Suite preview. Cold path only.
local Tr = P.Tr
local ID, PAGE = "characterPanel", "suite_hud"
local MODE = P.Suite.CharacterPanelMode
local Looks = {}
P.CharacterPanelLooks = Looks

local TAB_STATE = "MSUF_Suite_CharacterLooks"
local KEYS = {
    "enabled", "mode", "view", "detailsEnabled", "inlineGear", "wideLayout",
    "showItemLevel", "showEnchants", "showGems", "showUpgradeTrack", "showDurability",
    "statsEnabled", "diminishingReturns", "showFullStats", "showEquipmentSetsInOverview",
}

local CARDS = {
    { key = "suite", name = "Suite", note = "Unified panel" },
    { key = "basicEnhanced", name = "Basic Enhanced", note = "With gear details" },
    { key = "basicClean", name = "Basic Clean", note = "Minimal skin" },
}
if not P.Suite.Client.isForever then
    CARDS[#CARDS + 1] = { key = "basicWide", name = "Basic Wide", note = "Wide dossier" }
    CARDS[#CARDS + 1] = { key = "basicList", name = "Basic List", note = "Equipment list" }
end
CARDS[#CARDS + 1] = { key = "blizzard", name = "Blizzard", note = "The game's own" }

local PRESETS = {
    suite = {
        enabled = true, mode = MODE.SUITE, showFullStats = true, showEquipmentSetsInOverview = true,
    },
    basicEnhanced = {
        enabled = true, mode = MODE.BASIC, view = "classic", detailsEnabled = true, inlineGear = true,
        wideLayout = false, showItemLevel = true, showEnchants = true, showGems = true,
        showUpgradeTrack = true, showDurability = true, statsEnabled = true, diminishingReturns = true,
    },
    basicClean = {
        enabled = true, mode = MODE.BASIC, view = "classic", detailsEnabled = false, inlineGear = false,
        wideLayout = false, statsEnabled = false,
    },
    basicWide = {
        enabled = true, mode = MODE.BASIC, view = "modern", detailsEnabled = true, inlineGear = true,
        wideLayout = true, showItemLevel = true, showEnchants = true, showGems = true,
        showUpgradeTrack = true, showDurability = true, statsEnabled = true, diminishingReturns = true,
    },
    basicList = {
        enabled = true, mode = MODE.BASIC, view = "list", detailsEnabled = true, inlineGear = true,
    },
    blizzard = { enabled = false },
}

local function Engine(load)
    local kit = P.SkinPageKit
    if not kit then return nil end
    return load and kit.Engine() or kit.LoadedEngine()
end

local function GetValue(key)
    if key == "enabled" or key == "mode" or key == "showFullStats" or key == "showEquipmentSetsInOverview" then
        return P.Get(ID, key)
    end
    local skin = Engine(false)
    local d = skin and skin.DB and skin.DB.characterDetails
    local s = skin and skin.DB and skin.DB.characterStats
    if key == "view" then return d and d.view or "modern" end
    if key == "detailsEnabled" then return d == nil or d.enabled ~= false end
    if key == "statsEnabled" then return s == nil or s.enabled ~= false end
    if key == "diminishingReturns" then return s == nil or s.diminishingReturns ~= false end
    if d and d[key] ~= nil then return d[key] end
    return true
end

local SKIN_DETAIL_MAP = {
    detailsEnabled = "enabled", inlineGear = "inlineGear", wideLayout = "wideLayout",
    showItemLevel = "showItemLevel", showEnchants = "showEnchants", showGems = "showGems",
    showUpgradeTrack = "showUpgradeTrack", showDurability = "showDurability",
}

local function ApplySkinValues(skin, values)
    if not skin or not skin.DB then return end
    local d, s = skin.DB.characterDetails, skin.DB.characterStats
    local changed = false
    if values.view ~= nil and d and d.view ~= values.view then
        d.view, changed = values.view, true
    end
    for key, target in pairs(SKIN_DETAIL_MAP) do
        if values[key] ~= nil and d and d[target] ~= values[key] then
            d[target], changed = values[key], true
        end
    end
    if values.statsEnabled ~= nil and s and s.enabled ~= values.statsEnabled then
        s.enabled, changed = values.statsEnabled, true
    end
    if values.diminishingReturns ~= nil and s and s.diminishingReturns ~= values.diminishingReturns then
        s.diminishingReturns, changed = values.diminishingReturns, true
    end
    if changed then
        local db = skin.DB
        if db.enabled and db.blizzardWindowsEnabled ~= false and db.skins.blizzardWindows ~= false
            and skin.GenericWindows.IsCategoryEnabled("character") then
            skin.CharacterPanel.Apply("blizzardWindows")
            skin.InspectPanel.Apply("blizzardWindows")
        end
        if skin.Registry and skin.Registry.NotifyListeners then
            skin.Registry.NotifyListeners("characterDetails", "preset")
        end
    end
end

local function WriteValues(label, values)
    if P.Combat() or type(values) ~= "table" then return false end
    local patch = {}
    for _, key in ipairs({ "enabled", "mode", "showFullStats", "showEquipmentSetsInOverview" }) do
        if values[key] ~= nil then patch[key] = values[key] end
    end
    local skin = Engine(true)
    local ok = P.WithHistory(label, "suite:characterPanel.look", function()
        if next(patch) and P.SetMany(ID, patch, label) == false then return false end
        ApplySkinValues(skin, values)
        return true
    end)
    if ok then P.Refresh() end
    return ok ~= false
end

local function BuildSuiteMini(frame)
    local mini = CreateFrame("Frame", nil, frame)
    mini:SetSize(240, 138)
    mini:SetPoint("CENTER")
    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.05, .06, .08, .96)
    local header = mini:CreateTexture(nil, "BORDER")
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(20)
    header:SetColorTexture(.09, .11, .14, .98)
    local accent = mini:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 1, -21)
    accent:SetPoint("TOPRIGHT", -1, -21)
    accent:SetHeight(2)
    accent:SetColorTexture(.36, .62, .98, 1)
    local title = P.T.Font(mini, "GameFontHighlightSmall", "Mapko", P.T.colors.title)
    title:SetPoint("TOPLEFT", 8, -4)
    local ilvl = P.T.Font(mini, "GameFontHighlightSmall", "115.7", P.T.colors.accent)
    ilvl:SetPoint("TOPRIGHT", -8, -4)
    for col = 0, 1 do
        for row = 0, 5 do
            local card = mini:CreateTexture(nil, "BORDER")
            card:SetSize(56, 14)
            card:SetPoint("TOPLEFT", 6 + col * 104, -30 - row * 17)
            card:SetColorTexture(.11, .13, .17, .96)
            local icon = mini:CreateTexture(nil, "ARTWORK")
            icon:SetSize(12, 12)
            icon:SetPoint("TOPLEFT", card, "TOPLEFT", 1, -1)
            icon:SetColorTexture(.64, .21, .93, .95)
        end
    end
    local model = mini:CreateTexture(nil, "BORDER")
    model:SetPoint("TOPLEFT", 66, -30)
    model:SetSize(40, 100)
    model:SetColorTexture(.08, .10, .13, .95)
    local portrait = mini:CreateTexture(nil, "ARTWORK")
    portrait:SetSize(28, 28)
    portrait:SetPoint("CENTER", model, "CENTER")
    SetPortraitTexture(portrait, "player")
    local rail = mini:CreateTexture(nil, "BORDER")
    rail:SetPoint("TOPRIGHT", -6, -30)
    rail:SetSize(64, 100)
    rail:SetColorTexture(.09, .11, .14, .95)
    local rTab = mini:CreateTexture(nil, "ARTWORK")
    rTab:SetPoint("TOPLEFT", rail, "TOPLEFT", 2, -2)
    rTab:SetSize(29, 10)
    rTab:SetColorTexture(.36, .62, .98, .85)
    frame.characterSuiteMini = mini
    return mini
end

local function PaintSuiteMini(frame)
    local mini = frame.characterSuiteMini or BuildSuiteMini(frame)
    local fw, fh = frame:GetWidth() or 0, frame:GetHeight() or 0
    if fw > 0 and fh > 0 then mini:SetScale(math.max(.1, math.min((fw - 8) / 240, (fh - 8) / 138))) end
    mini:Show()
end

local function PaintCard(_, frame, values)
    local isSuite = values and values.enabled ~= false and values.mode == MODE.SUITE
    if frame.characterBasicMini then frame.characterBasicMini:SetShown(not isSuite) end
    if frame.characterSuiteMini then frame.characterSuiteMini:SetShown(isSuite) end
    if isSuite then PaintSuiteMini(frame) else P.CharacterBasicPreview.PaintMini(frame, values) end
end

local function BlockedByBlizzard()
    if GetValue("enabled") ~= true then
        return "Choose Suite, Basic with gear details, or pure Blizzard. Toggle slot details below."
    end
end

local function ModernBasic()
    return GetValue("view") == "modern" and GetValue("mode") == MODE.BASIC
end

local function DetailChip(key, name)
    return {
        key = key, name = name, blocked = BlockedByBlizzard,
        get = function()
            return GetValue("enabled") == true and (GetValue("detailsEnabled") == true or ModernBasic())
                and GetValue("inlineGear") == true and GetValue(key) == true
        end,
        set = function(on)
            if GetValue("enabled") ~= true then return end
            WriteValues(Tr(name), {
                -- Enabling a Modern player slot must not turn on Inspect.
                detailsEnabled = on and not ModernBasic() or nil,
                inlineGear = on or GetValue("inlineGear"),
                [key] = on,
            })
        end,
    }
end

local function PlainChip(key, name)
    return {
        key = key, name = name, blocked = BlockedByBlizzard,
        get = function() return GetValue("enabled") == true and GetValue(key) == true end,
        set = function(on)
            if GetValue("enabled") ~= true then return end
            WriteValues(Tr(name), { [key] = on })
        end,
    }
end

local function Chips()
    local list = {
        DetailChip("showItemLevel", "Item level"),
        DetailChip("showEnchants", "Enchants"),
        DetailChip("showGems", "Gems and sockets"),
        DetailChip("showDurability", "Durability"),
        PlainChip("showFullStats", "Full stats"),
        PlainChip("showEquipmentSetsInOverview", "Equipment sets"),
    }
    if not P.Suite.Client.isForever then
        table.insert(list, 4, DetailChip("showUpgradeTrack", "Upgrade track"))
        table.insert(list, 6, {
            key = "diminishingReturns", name = "Diminishing returns", blocked = BlockedByBlizzard,
            get = function()
                return GetValue("enabled") == true and GetValue("statsEnabled") == true
                    and GetValue("diminishingReturns") == true
            end,
            set = function(on)
                if GetValue("enabled") ~= true then return end
                WriteValues(Tr("Diminishing returns"), {
                    statsEnabled = on or GetValue("statsEnabled"),
                    diminishingReturns = on,
                })
            end,
        })
    end
    return list
end

function Looks.Keys() return KEYS end
function Looks.Values(key) return PRESETS[key] end

function Looks.Spec()
    return {
        id = ID, page = PAGE, scope = "Character", columns = 2, stone = true, cardHeight = 136,
        title = "Pick a look for your character window",
        caption = "Choose Suite, Basic with gear details, or pure Blizzard. Toggle slot details below.",
        looks = CARDS, keys = Looks.Keys, values = Looks.Values, get = GetValue, write = WriteValues,
        paint = PaintCard,
        rows = { { kind = "chips", title = "Character details", items = Chips() } },
    }
end

local function State()
    return P.Suite.HostBridge.GetPersistentMenuState(P.M, TAB_STATE)
end

function Looks.IsActive(shell)
    return shell and shell.characterLooks and shell.characterLooks.active == true or false
end

function Looks.SetActive(shell, active)
    if not (shell and shell.characterLooks) then return end
    active = active == true
    State().active = active
    shell.characterLooks:SetActive(active)
    local ui = P.HUDMenu.ui
    if ui and ui.scopeBar then ui.scopeBar:Refresh() end
end

function Looks.Attach(ctx, shell)
    if shell.characterLooks then return shell.characterLooks end
    local page = P.LookPage.AttachShell(shell, Looks.Spec())
    shell.characterLooks = page
    P.M.TrackRefresh(ctx, function() page:Refresh() end)
    return page
end
