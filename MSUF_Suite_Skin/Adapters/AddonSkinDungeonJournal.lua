local _, NS = ...

-- Exehn's ForeverDungeonJournal uses its own panels and BackdropTemplate art.
-- Forever's Blizzard_SharedXML/Backdrop.lua (Gethe d9c22e32) writes vertex
-- alpha when themes change. Hiding the reviewed chrome pieces preserves
-- those writes and exposes the current native art when the skin is released.
local ID, MAIN = "dungeonJournal", "ForeverDungeonJournalFrame"
local Safety, Visuals = NS.Safety, NS.AddonSkinVisuals
local Field, Read, Call = Safety.Field, Safety.Read, Safety.Call
local Skin = {}
NS.AddonSkinDungeonJournal = Skin

local scripts = setmetatable({}, { __mode = "k" })
local methods = setmetatable({}, { __mode = "k" })
local settingsChrome = setmetatable({}, { __mode = "k" })
local mainPanels = { "homePanel", "contentPanel", "headerPanel", "leftPanel", "rightPanel",
    "questLeftPanel", "questRightPanel", "dungeonMapPanel", "dungeonMapCanvas", "routePanel" }
local mainArt = { "topStrip", "topStripLine", "topStripBottomLine", "homeLine", "homeParchment",
    "contentParchment", "headerParchment", "leftParchment", "rightParchment", "questLeftParchment",
    "questRightParchment", "questHeaderSeparator" }
local mainTitles = { "mainTitle", "dungeonTitle", "bossListTitle", "questListTitle", "dungeonMapTitle", "routeTitle" }
local mainButtons = { "languageSelectorButton", "hideDungeonsButton", "homeShowAllButton", "favouritesButton",
    "lootFilterButton", "bugReportButton", "exportButton", "optionsCogButton", "runLogButton",
    "backButton", "bossesTab", "questsTab", "mapTab",
    "dungeonRouteButton", "routeBackButton", "routeMapButton", "questShareButton", "questChainButton",
    "questStartLinkButton", "questLeadsToButton" }
local scrolls = { "homeScroll", "bossListScroll", "lootScroll", "questListScroll", "questDetailScroll", "routeStepScroll" }
local lists = { "homeCardsContent", "bossContent", "lootContent", "questContent", "questDetailContent", "routeStepContent" }
local extraPages = { "ForeverDungeonJournalTierPanel", "ForeverDungeonJournalPvPPanel" }
local opensWindows = { "ToggleJournal", "ToggleSettingsPanel", "OpenSettingsAt", "OpenExportTab",
    "ShowExportDialog", "ToggleBugReportWindow", "ToggleFavouritesWindow", "ToggleLootFilterWindow",
    "ShowLootFilterList", "ShowProgressExport", "ShowProgressImport", "ToggleRunLog", "ToggleRunTracker",
    "ReopenDungeonTracker", "ShowModeChooser", "ShowRPGConfirm", "ShowRPGDoneBox", "ShowCopyBox",
    "ShowItemFavouriteMenu", "ShowLFGMenu", "ShowEditModeNote" }
local updatesMain = { "RefreshLook", "RefreshHomeCards", "RelayoutForSize", "UpdateDungeonArrows",
    "SetHomeEditMode", "OpenTierPage", "OpenPvPPage", "OpenPvPRewards", "RefreshRPGPage", "ShowLootFilterResults" }
local buttonSpec = { role = "button", useControlShape = true, pillHeight = 26 }

local function Enabled()
    local skins = NS.AddonSkins
    return NS.Client.isForever and skins.IsEnabled(ID) and not skins.cooperative[ID]
end

local function CheckWindows()
    if Enabled() then NS.AddonSkins.CheckNamedRoots(ID) end
end

local function RefreshMain()
    local frame = rawget(_G, MAIN)
    if Enabled() and Read(frame, "IsVisible") == true then NS.AddonSkins.RefreshFrame(frame) end
end

local function WatchScript(frame, script, callback)
    if not Visuals.Safe(frame) or not Safety.HasMethod(frame, "HookScript") then return end
    local watched = scripts[frame]
    if not watched then
        watched = {}
        scripts[frame] = watched
    end
    if watched[script] then return end
    Safety.HookScript(frame, script, callback)
    watched[script] = true
end

local function WatchMethod(target, key, callback)
    if not Safety.Public(target) or not Safety.HasMethod(target, key) then return end
    local watched = methods[target]
    if not watched then
        watched = {}
        methods[target] = watched
    end
    if watched[key] == Field(target, key) then return end
    hooksecurefunc(target, key, callback)
    watched[key] = Field(target, key)
end

function Skin.Install()
    if not Enabled() then return end
    local journal = rawget(_G, "ForeverDungeonJournal_NS")
    for _, method in ipairs(opensWindows) do WatchMethod(journal, method, CheckWindows) end
    for _, method in ipairs(updatesMain) do WatchMethod(journal, method, RefreshMain) end
    WatchMethod(journal, "RefreshRunLog", function()
        if Enabled() then NS.AddonSkins.RefreshFrame(rawget(_G, "ForeverDungeonJournalRunLog")) end
    end)
    WatchMethod(journal, "RefreshLootFilterResults", function()
        if Enabled() then NS.AddonSkins.RefreshFrame(rawget(_G, "ForeverDungeonJournalLootFilterResults")) end
    end)
end

local function HideChrome(region, owner)
    if Safety.Public(region) and Safety.CanDecorate(region) then NS.Cosmetics.HideDecoration(region, owner) end
end

local function Chrome(frame, owner, role, keepCenter)
    if not Visuals.Surface(frame, owner, role) then return false end
    if Read(frame, "GetBackdrop") then
        NS.Cosmetics.VisitNineSlice(frame, function(piece)
            if not keepCenter or piece ~= Field(frame, "Center") then HideChrome(piece, owner) end
        end)
    end
    return true
end

local function ScrollBar(frame, owner)
    local bar = Field(frame, "ScrollBar")
    if not Safety.Public(bar) or not bar then bar = Field(frame, "scrollBar") end
    if Visuals.Safe(bar) then NS.ScrollBarSkin.Apply(bar, owner) end
end

local function FontRegions(frame, owner)
    for _, region in ipairs({ Call(frame, "GetRegions") }) do Visuals.Label(region, owner) end
end

local function Button(frame, owner, onClick)
    if not Visuals.Safe(frame) then return end
    if Read(frame, "GetBackdrop") then
        Chrome(frame, owner, "button")
    elseif Read(frame, "GetFontString") then
        NS.ControlSkin.ApplyButton(frame, owner, buttonSpec)
    end
    FontRegions(frame, owner)
    WatchScript(frame, "OnClick", onClick)
end

local function PaintCards(list, owner)
    if not Visuals.Safe(list) or Read(list, "IsVisible") ~= true then return end
    for _, card in ipairs({ Call(list, "GetChildren") }) do
        if Visuals.Safe(card) and Read(card, "IsVisible") == true and Read(Field(card, "art"), "GetObjectType") == "Texture"
            and Read(card, "GetBackdrop") and Visuals.Surface(card, owner, "panel") then
            -- The Journal sets this border for hover, lock and Edit Mode.
            HideChrome(Field(card, "Center"), owner)
        end
    end
end

local function ContentShown(frame)
    if not Enabled() then return end
    local current = frame
    for _ = 1, 8 do
        local state = NS.AddonSkins.roots[current]
        if state and state.id == ID then
            NS.AddonSkins.RefreshFrame(current)
            return
        end
        current = Read(current, "GetParent")
        if not current then return end
    end
end

local function DialogAction(frame)
    ContentShown(frame)
    CheckWindows()
end

local function SkinChild(frame, owner, kind, dialog)
    if kind == "ScrollFrame" then
        ScrollBar(frame, owner)
    elseif dialog and kind == "CheckButton" then
        NS.Checkmarks.TrackButton(frame, owner)
    elseif dialog and kind == "EditBox" then
        if Read(frame, "GetBackdrop") then
            Chrome(frame, owner, "input")
        elseif Read(Field(frame, "Left"), "GetObjectType") == "Texture" then
            NS.ControlSkin.ApplySearchBox(frame, owner)
        end
    elseif kind == "Button" then
        -- Item rows and cards keep their rarity, selection and hover artwork.
        -- Only ordinary text buttons using the stock three-slice kit are restyled.
        local action = dialog and NS.Checkmarks.GetWindowAction(frame)
        if action == "close" then
            NS.WindowActionSkin.ApplyExplicit(frame, owner, "close")
        elseif dialog and Read(frame, "GetFontString") and Read(Field(frame, "Left"), "GetObjectType") == "Texture" then
            Button(frame, owner, DialogAction)
            return
        else
            WatchScript(frame, "OnClick", dialog and DialogAction or CheckWindows)
        end
    end
    FontRegions(frame, owner)
end

local function SkinChildren(frame, owner, budget, depth, dialog)
    if budget <= 0 or not Visuals.Safe(frame) or Read(frame, "IsVisible") ~= true then return budget end
    budget = budget - 1
    SkinChild(frame, owner, Read(frame, "GetObjectType"), dialog)
    if depth > 0 then
        for _, child in ipairs({ Call(frame, "GetChildren") }) do
            if budget <= 0 then break end
            budget = SkinChildren(child, owner, budget, depth - 1, dialog)
        end
    end
    return budget
end

local function PaintLists(frame, owner)
    PaintCards(Field(frame, "homeCardsContent"), owner)
    for _, key in ipairs(lists) do
        local list = Field(frame, key)
        WatchScript(list, "OnSizeChanged", RefreshMain)
        SkinChildren(list, owner, 240, 4, false)
    end
    for _, name in ipairs(extraPages) do
        local page = rawget(_G, name)
        WatchScript(page, "OnShow", RefreshMain)
        SkinChildren(page, owner, 240, 5, true)
    end
end

local function PaintMain(frame, owner)
    if not Chrome(frame, owner, "shell") then return false end
    WatchScript(frame, "OnShow", RefreshMain)
    Visuals.Close(frame, owner)
    for _, key in ipairs(mainPanels) do
        local panel = Field(frame, key)
        Chrome(panel, owner, "panel")
        WatchScript(panel, "OnShow", RefreshMain)
    end
    for _, key in ipairs(mainArt) do HideChrome(Field(frame, key), owner) end
    -- The inset is the Journal's reading surface. Keep its parchment and
    -- its native text contrast, and replace the surrounding trim.
    if Chrome(Field(frame, "questTextInset"), owner, "panel", true) then
        local edges = Field(frame, "questInsetEdges")
        if Safety.Public(edges) and type(edges) == "table" then
            for _, edge in ipairs(edges) do HideChrome(edge, owner) end
        end
    end
    for _, key in ipairs(mainTitles) do Visuals.Text(Field(frame, key), owner, "title") end
    for _, key in ipairs(mainButtons) do Button(Field(frame, key), owner, CheckWindows) end
    for _, key in ipairs(scrolls) do ScrollBar(Field(frame, key), owner) end
    Chrome(Field(frame, "searchEditBox"), owner, "input")
    Visuals.Text(Field(frame, "searchPlaceholder"), owner, "muted")
    Visuals.Text(Field(frame, "languageSelectorText"), owner, "text")
    for _, key in ipairs({ "searchResultsFrame", "languageMenu" }) do
        local popup = Field(frame, key)
        Chrome(popup, owner, "panel")
        WatchScript(popup, "OnShow", RefreshMain)
        SkinChildren(popup, owner, 48, 3, false)
    end
    PaintLists(frame, owner)
    return true
end

local function PaintSettings(frame, owner)
    -- All direct textures belong to the settings shell. Its icon and title
    -- live on a separate overlay. Capture before adding our own regions.
    local art = settingsChrome[frame]
    if not art then
        art = { Call(frame, "GetRegions") }
        settingsChrome[frame] = art
    end
    if not Chrome(frame, owner, "shell") then return false end
    for _, texture in ipairs(art) do HideChrome(texture, owner) end
    local copied = Field(frame, "fdjNine")
    if Visuals.Safe(copied) then
        for _, texture in ipairs({ Call(copied, "GetRegions") }) do HideChrome(texture, owner) end
    end
    return true
end

local function PaintModeCards(frame, owner)
    for _, key in ipairs({ "gamer", "rpg" }) do
        local card = Field(frame, key)
        if Visuals.Surface(card, owner, "panel") then
            HideChrome(Field(card, "Center"), owner)
            Visuals.Text(Field(card, "title"), owner, "title")
        end
    end
end

function Skin.Paint(frame, owner)
    if frame == rawget(_G, MAIN) then return PaintMain(frame, owner) end
    local paintShell = frame == rawget(_G, "ForeverDungeonJournalSettings") and PaintSettings or Chrome
    if not paintShell(frame, owner, "shell") then return false end
    WatchScript(frame, "OnShow", ContentShown)
    Visuals.Close(frame, owner)
    local close = Field(frame, "fdjCloseButton")
    if Visuals.Safe(close) then NS.WindowActionSkin.ApplyExplicit(close, owner, "close") end
    if Read(Field(frame, "bg"), "GetObjectType") == "Frame" then Chrome(Field(frame, "bg"), owner, "panel") end
    if frame == rawget(_G, "ForeverDungeonJournalModeChooser") then PaintModeCards(frame, owner) end
    for _, child in ipairs({ Call(frame, "GetChildren") }) do WatchScript(child, "OnShow", ContentShown) end
    SkinChildren(frame, owner, 420, 8, true)
    return true
end
