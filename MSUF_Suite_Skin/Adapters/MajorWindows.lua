local _, NS = ...

-- Purpose-built clean-room skins for visually unique Blizzard windows
-- which cannot be completed by the conservative catalog traversal alone.
-- Exact fields were verified against Gethe/wow-ui-source upstream/ptr at
-- a1f5e990cb945b0586a26789fa56bdc6c5331e89:
--
--   Blizzard_ProfessionsBook/Blizzard_ProfessionsBook.xml
--   Blizzard_HousingDashboard/*.xml and *.lua
--   Blizzard_PVPUI/Mainline/Blizzard_PVPUI.xml and *.lua
--   Blizzard_GroupFinder/Mainline/{PVEFrame,LFDFrame,LFGList}.xml
--   Blizzard_WeeklyRewards/{Blizzard_WeeklyRewards.xml,.lua}
--   Blizzard_ItemSocketingUI/Blizzard_ItemSocketingUI.xml
--   Blizzard_ItemInteractionUI/Blizzard_ItemInteractionUI.xml
--   Blizzard_ItemUpgradeUI/Mainline/Blizzard_ItemUpgradeUI.xml
--
-- The item-service fields are unchanged between upstream/live
-- 027d26c3406d3de2cbd2b1f67d468fe033a1bcd4 and upstream/ptr
-- e9e8bf68cb7b4177566532f8da9373590759587d.
--
-- Only explicitly named cosmetic regions and addon-owned surfaces are
-- changed. Blizzard scripts, anchors, data providers, secure profession
-- buttons, semantic icons, rewards and progress fills stay untouched.
--
-- In TOC order: MajorWindows.lua (the group list, owner state,
-- housing, PvP, Group Finder and Scouting Map skins and the adapter
-- lifecycle), MajorWindowsHousing.lua (12.2 overview and showcase),
-- MajorWindowsProfessions.lua (the Retail Professions Book skin)
-- and MajorWindowsItems.lua (the Great Vault, item-service skins and PvP
-- button states, which clears NS.MajorWindowsShared as the last reader).
local MajorWindows = {
    waiting = {},
    indicators = setmetatable({}, { __mode = "k" }),
    activeOwnerCount = 0,
    housingCallbacksRegistered = false,
    -- HouseUpgradeFrame instances whose SetRewards is post-hooked
    rewardHooks = setmetatable({}, { __mode = "k" }),
    scoutingHooks = setmetatable({}, { __mode = "k" }),
    popupHooks = setmetatable({}, { __mode = "k" }),
}
NS.MajorWindows = MajorWindows

local Field = NS.Safety.Field
local Dispatch = NS.Safety.Dispatch
local Kit = NS.AdapterKit
local Path = Kit.Path
local Fade = Kit.Fade
local FadeFields = Kit.FadeFields
local Attach = Kit.Reconcile
local SkinControl = Kit.SkinControl
local SurfaceSpec = Kit.SurfaceSpec

local DEFAULT_OWNER = "blizzardWindows"
local HOUSING_SHOWN_CALLBACK = "HousingUpgradeFrame.Shown"

local groups = {
    {
        id = "profession-book",
        category = "profession",
        addon = "Blizzard_ProfessionsBook",
        root = "ProfessionsBookFrame",
        retailOnly = true,
        prepareHidden = true,
    },
    {
        id = "housing-dashboard",
        category = "housing",
        addon = "Blizzard_HousingDashboard",
        root = "HousingDashboardFrame",
    },
    {
        id = "pvp",
        category = "group",
        addon = "Blizzard_PVPUI",
        root = "PVPUIFrame",
    },
    {
        id = "group-finder",
        category = "group",
        addon = "Blizzard_GroupFinder",
        root = "PVEFrame",
    },
    {
        id = "great-vault",
        category = "expansion",
        addon = "Blizzard_WeeklyRewards",
        root = "WeeklyRewardsFrame",
    },
    {
        id = "scouting-map",
        category = "expansion",
        addon = "Blizzard_GarrisonUI",
        root = "CovenantMissionFrame",
    },
    {
        id = "item-socketing",
        category = "item-service",
        addon = "Blizzard_ItemSocketingUI",
        root = "ItemSocketingFrame",
    },
    {
        id = "item-interaction",
        category = "item-service",
        addon = "Blizzard_ItemInteractionUI",
        root = "ItemInteractionFrame",
    },
    {
        id = "item-upgrade",
        category = "item-service",
        addon = "Blizzard_ItemUpgradeUI",
        root = "ItemUpgradeFrame",
    },
}

local PANEL = SurfaceSpec("panel", 6, 0)
-- ProfessionsContentFrame exactly covers the book shell. A second material
-- fill there makes Glass nearly opaque, so it keeps only its edge.
local PANEL_EDGE = SurfaceSpec("panel", 6, 0, false, false, false)
local CARD = SurfaceSpec("card", 6, 0)
local CARD_ROW = SurfaceSpec("card", 6, 1, true)
local POPUP = SurfaceSpec("popup", 8, 0)
local STATUS = SurfaceSpec("status", 4, 1)

local PVP_CATEGORY_BUTTON = Kit.NavigationSpec(60, { "Background", "Ring" })
local function PVPActivitySpec(regions)
    return {
        role = "card", activeRole = "navigationActive", radius = 6,
        inset = 1, pillHeight = 54, listItem = true, regions = regions,
    }
end

-- HonorFrameBonusFrame_Update sets NormalTexture alpha for BGs and Brawls
-- but never for Skirmish. Keep Blizzard's enabled/disabled art on all five.
local PVP_QUICK_MATCH = PVPActivitySpec({ "Bg" })
local PVP_ACTIVITY = PVPActivitySpec({ "NormalTexture", "Bg" })
local GROUP_FINDER_NAVIGATION = {
    role = "navigation", activeRole = "navigationActive",
    radius = 6, inset = 2, pillHeight = 64,
    regions = { "bg", "ring" },
}

local PROFESSION_BOOK_MODE = {
    role = "shell", maxDepth = 6, maxNodes = 260,
    childSurfaces = false,
    allowImplicitProtected = true,
}
local HOUSING_MODE = {
    role = "shell", maxDepth = 9, maxNodes = 1000,
    allowImplicitProtected = true,
}
local PVP_MODE = {
    role = "panel", maxDepth = 9, maxNodes = 1000,
    allowImplicitProtected = true,
}
local GROUP_FINDER_MODE = {
    role = "shell", maxDepth = 10, maxNodes = 1200,
    registerDynamicRows = true, allowImplicitProtected = true,
}

local PROFESSION_CARDS = {
    "PrimaryProfession1", "PrimaryProfession2", "SecondaryProfession1",
    "SecondaryProfession2", "SecondaryProfession3",
}
local PVP_POPUP_FIELDS = {
    "Background", "BottomLeftCorner", "BottomRightCorner",
    "TopLeftCorner", "TopRightCorner", "BottomBorder", "TopBorder",
    "LeftBorder", "RightBorder", "LeftHide", "LeftHide2",
    "RightHide", "RightHide2", "BottomHide", "BottomHide2",
    "TopLeftFiligree", "TopRightFiligree",
}
-- The dark parchment inks of the season popup; 12.2 replaced the reward line.
local PVP_POPUP_TEXTS = {
    "SeasonDescriptionHeader", "SeasonRewardText", "SeasonJourneyDescription", "SeasonJourneyRewardLabel",
}
local PVP_BONUS_BUTTONS = {
    "RandomBGButton", "RandomEpicBGButton", "Arena1Button",
    "BrawlButton", "BrawlButton2",
}
local PVP_RATED_BUTTONS = {
    "RatedSoloShuffle", "RatedBGBlitz", "Arena2v2", "Arena3v3", "RatedBG",
}
-- 12.1.5 and Forever renamed RandomTrainingGroundButton to RandomTrainingGroundBGButton
-- (ptr2 and forever Blizzard_PVPUI/Mainline/Blizzard_PVPUI.xml:1543); 12.1.0 keeps the
-- old key. A client has one of the two.
local PVP_TRAINING_BUTTONS = {
    "RandomTrainingGroundBGButton", "RandomTrainingGroundButton", "RandomTrainingGroundArenaButton",
}
local GROUP_FINDER_PANELS = { "LFDParentFrame", "RaidFinderFrame", "LFGListFrame", "ChallengesFrame" }
local LFG_LIST_PANELS = { "CategorySelection", "SearchPanel", "ApplicationViewer", "EntryCreation" }
local GROUP_FINDER_PANEL_ART = {
    "Background", "Bg", "TopTileStreaks", "RoleBackground",
    "InfoBackground", "CustomBG",
}
local INSET_ART = { "Background", "Bg" }
-- PVPQueueFrame's CategoryButton1..5 select these panels, in this order.
local PVP_CATEGORY_COUNT = 5
local INITIATIVE_TASKS_ART = { "BG", "BorderTop", "BorderRight", "TitleCornerTR" }
local INITIATIVE_ACTIVITY_ART = { "BG", "BGTexture", "BorderTop", "TitleCornerTR" }
-- HousingCatalogCategoriesVisualsTemplate is shared by the catalog and
-- blueprints. Keep its divider in the layout when Blizzard expands a group.
local HOUSING_RAIL_ART = { "Background", "TopBorder", "SubcategoriesDivider" }
local HOUSING_CATALOG_CARDS = { "Filters", "Categories", "OptionsContainer", "PreviewFrame" }
local HOUSING_COLLECTION_CARDS = { "Categories", "BlueprintCollection", "BlueprintDetails" }
local BACKGROUND_AND_BORDER = { "Background", "Border" }

local function CategoryEnabled(category)
    return NS.GenericWindows.IsCategoryEnabled(category)
end

local Owners = Kit.NewOwners({
    prefix = "major-windows",
    default = DEFAULT_OWNER,
    surfaces = true,
    init = function(state) state.textColors = Kit.NewTextColors() end,
})
MajorWindows.owners = Owners.owners

local function FadeNineSlice(state, target)
    Kit.FadeNineSlice(state, Field(target, "NineSlice"))
end

local function ApplyGeneric(root, owner, mode)
    return NS.GenericWindows.ApplyFrame(root, owner, mode, true)
end

-- Fallback when MajorWindows.lua runs without MajorWindowsProfessions.lua;
-- the dedicated module replaces groupSkinners["profession-book"] next in TOC.
local function SkinProfessionBook(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, PROFESSION_BOOK_MODE)
    if not applied then return false, reason end

    local content = Field(root, "ProfessionsContentFrame") or Field(_G, "ProfessionsContentFrame")
    Attach(state, content, PANEL_EDGE)
    local bookFades = NS.ContentMotion.Watch(root, state.owner)
    for index = 1, #PROFESSION_CARDS do
        local key = PROFESSION_CARDS[index]
        local card = Field(content, key) or Field(_G, key)
        if card and not bookFades then
            NS.ContentMotion.Watch(Field(card, "StatusBar") or Field(card, "statusBar"), state.owner)
        end
    end
    return true, "applied"
end

local function SkinHousingReward(state, reward)
    if not reward then return end
    Attach(state, reward, CARD_ROW)
    Fade(state, Field(reward, "Background"))
    Fade(state, Field(reward, "Divider"))
end

local function GetHousingUpgrade(root)
    return Path(root, "HouseInfoContent", "ContentFrame", "HouseUpgradeFrame")
end

local function SkinHousingPool(state, pool)
    if type((Field(pool, "EnumerateActive"))) ~= "function" then return end
    for reward in pool:EnumerateActive() do
        SkinHousingReward(state, reward)
    end
end

-- The reward cards Blizzard itself acquired for the selected level. The
-- pools are never driven from here: frames that addon code acquires are
-- created in addon (tainted) execution.
local function SkinHousingPools(state, upgrade)
    SkinHousingPool(state, Field(upgrade, "rewardPoolLarge"))
    SkinHousingPool(state, Field(upgrade, "rewardPoolSmall"))
end

local RefreshHousingRewards
local function HousingEnabled()
    return MajorWindows.activeOwnerCount > 0 and CategoryEnabled("housing")
end

-- HousingUpgradeFrameMixin:SetRewards (Blizzard_HousingDashboardHouseUpgrade.lua)
-- releases both pools and acquires, fills and shows the cards of the selected
-- level; its post-hook skins them before they are drawn. Each owner's pass is
-- its own error boundary.
local function OnHousingRewardsSet(upgrade)
    if not HousingEnabled() then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("major-windows:housing-rewards", RefreshHousingRewards)
        return
    end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then Dispatch(SkinHousingPools, state, upgrade) end
    end
end

-- The HouseUpgradeFrame carries its own copy of HousingUpgradeFrameMixin and
-- self:SetRewards() resolves on it, so the instance is hooked, once.
local function HookHousingRewards(upgrade)
    if not upgrade or MajorWindows.rewardHooks[upgrade] then return end
    MajorWindows.rewardHooks[upgrade] = Kit.HookFunction(upgrade, "SetRewards", OnHousingRewardsSet)
end

-- GetLayoutChildren returns one list table; GetChildren returns frames.
local function SkinHousingRewardList(state, first, ...)
    if select("#", ...) == 0 and type(first) == "table"
        and type((Field(first, "GetObjectType"))) ~= "function" then
        for index = 1, #first do
            SkinHousingReward(state, first[index])
        end
        return
    end
    SkinHousingReward(state, first)
    for index = 1, select("#", ...) do
        SkinHousingReward(state, (select(index, ...)))
    end
end

local function SkinHousingRewards(root, state)
    local rewards = Path(root, "HouseInfoContent", "ContentFrame", "HouseUpgradeFrame", "RewardsFrame")
    if not rewards then return end
    Attach(state, rewards, PANEL)

    local method = type((Field(rewards, "GetLayoutChildren"))) == "function" and "GetLayoutChildren"
        or "GetChildren"
    SkinHousingRewardList(state, NS.Safety.Call(rewards, method))
    local upgrade = GetHousingUpgrade(root)
    SkinHousingPools(state, upgrade)
    HookHousingRewards(upgrade)
end

local function SkinHousingInitiatives(root, state)
    local initiatives = Path(root, "HouseInfoContent", "ContentFrame", "InitiativesFrame")
    if not initiatives then return end
    Attach(state, initiatives, PANEL)

    local art = Field(initiatives, "InitiativesArt")
    Fade(state, Field(art, "InitiativesBG"))
    Kit.FadeNativeTextures(state, Field(art, "BorderArt"))

    local setFrame = Field(initiatives, "InitiativeSetFrame")
    local tasks = Field(setFrame, "InitiativeTasks")
    local activity = Field(setFrame, "InitiativeActivity")
    Attach(state, tasks, CARD)
    Attach(state, activity, CARD)
    FadeFields(state, tasks, INITIATIVE_TASKS_ART)
    FadeFields(state, activity, INITIATIVE_ACTIVITY_ART)
end

local function SkinHousingCollection(state, collection, cardKeys)
    Attach(state, collection, PANEL)
    Fade(state, Field(collection, "Background"))
    for index = 1, #cardKeys do
        Attach(state, Field(collection, cardKeys[index]), CARD)
    end
    FadeFields(state, Field(collection, "Categories"), HOUSING_RAIL_ART)
    Fade(state, Field(collection, "Divider"))
end

local function SkinHousingContent(root, state)
    local houseInfo = Field(root, "HouseInfoContent")
    local noHouse = Field(houseInfo, "DashboardNoHousesFrame")
    local content = Field(houseInfo, "ContentFrame")
    local upgrade = Field(content, "HouseUpgradeFrame")

    Attach(state, houseInfo, PANEL)
    Attach(state, noHouse, PANEL)
    Fade(state, Field(noHouse, "Background"))
    Attach(state, content, PANEL)
    Attach(state, upgrade, PANEL)
    -- Every direct texture on HousingUpgradeFrame is verified decorative:
    -- the full Elwynn background, four filigree corners and header divider.
    -- The level medallion, progress fill and reward icons are child frames.
    Kit.FadeNativeTextures(state, upgrade)
    Attach(state, Field(upgrade, "TrackFrame"), CARD)
    Fade(state, Path(upgrade, "TrackFrame", "Background"))

    SkinHousingCollection(state, Field(root, "CatalogContent"), HOUSING_CATALOG_CARDS)
    local collection = Field(root, "CollectionContent")
    SkinHousingCollection(state, collection, HOUSING_COLLECTION_CARDS)
    Fade(state, Path(collection, "BlueprintDetails", "PreviewBackground"))

    SkinHousingInitiatives(root, state)
    SkinHousingRewards(root, state)
end

local function SkinHousingDashboard(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, HOUSING_MODE)
    if not applied then return false, reason end
    SkinHousingContent(root, state)
    if MajorWindows.ApplyHousingOverview then MajorWindows.ApplyHousingOverview(root, state) end
    return true, "applied"
end

local function SkinPVPStatus(state, statusBar)
    if not statusBar then return end
    Attach(state, statusBar, STATUS)
    FadeFields(state, statusBar, BACKGROUND_AND_BORDER)
end

local function SkinPVPActivity(state, button)
    SkinControl(state, button, PVP_ACTIVITY)
end

local function ColorPVPPopup(state, popup)
    Kit.SetTextColor(state.textColors, Field(popup, "NewSeason"), "title")
    for index = 1, #PVP_POPUP_TEXTS do
        Kit.SetTextColor(state.textColors, Field(popup, PVP_POPUP_TEXTS[index]), "text")
    end
    local descriptions = Field(popup, "SeasonDescriptions")
    if type(descriptions) ~= "table" then return end
    for index = 1, #descriptions do Kit.SetTextColor(state.textColors, descriptions[index], "text") end
end

-- Blizzard creates the description lines when the popup first shows.
local function OnPVPPopupShown(popup)
    if not CategoryEnabled("group") then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then ColorPVPPopup(state, popup) end
    end
end

local function SkinPVPPopup(state, popup)
    if not popup then return end
    Attach(state, popup, POPUP)
    FadeFields(state, popup, PVP_POPUP_FIELDS)
    ColorPVPPopup(state, popup)
    if MajorWindows.popupHooks[popup] then return end
    MajorWindows.popupHooks[popup] = true
    NS.Safety.HookScript(popup, "OnShow", NS.Safety.Isolated(OnPVPPopupShown))
end

local function SkinInsetCard(state, inset)
    Attach(state, inset, CARD)
    FadeNineSlice(state, inset)
    Fade(state, Field(inset, "Bg"))
end

-- The five panels in category order; reused, and a missing panel stays a
-- nil slot instead of shortening the list (the length of a table with nil
-- holes is undefined in Lua).
local pvpPanels = {}

local function SkinPVPCategories(state, queue)
    for index = 1, PVP_CATEGORY_COUNT do
        local button = Field(queue, "CategoryButton" .. index)
        if SkinControl(state, button, PVP_CATEGORY_BUTTON) then
            Kit.SelectionIndicator(state, MajorWindows.indicators, button, pvpPanels[index])
        end
        pvpPanels[index] = nil
    end
end

local function SkinPVPQueuePanel(state, panel)
    SkinInsetCard(state, Field(panel, "Inset"))
    SkinPVPStatus(state, Field(panel, "ConquestBar"))
end

local function SkinPVPContent(root, state)
    local queue = _G.PVPQueueFrame or Field(root, "PVPQueueFrame")
    if not queue then return end

    local honor = _G.HonorFrame or Field(queue, "HonorFrame")
    local conquest = _G.ConquestFrame or Field(queue, "ConquestFrame")
    local training = _G.TrainingGroundsFrame or Field(queue, "TrainingGroundsFrame")
    local plunder = _G.PlunderstormFrame or Field(queue, "PlunderstormFrame")
    pvpPanels[1], pvpPanels[2], pvpPanels[3], pvpPanels[4], pvpPanels[5] = honor, conquest,
        _G.LFGListPVPStub or Field(queue, "LFGListPVPStub"), training, plunder
    SkinPVPCategories(state, queue)

    -- The category panels are visibility/controller frames, not visual
    -- panels. In Blizzard's PvP layout their content uses the same frame
    -- level as the controller, so a late full-frame surface can composite
    -- above and hide the Rated queue rows. Skin the concrete Insets/cards.
    SkinPVPQueuePanel(state, honor)
    SkinPVPQueuePanel(state, conquest)
    SkinPVPQueuePanel(state, training)

    local bonus = Field(honor, "BonusFrame")
    Attach(state, bonus, PANEL)
    Fade(state, Field(bonus, "WorldBattlesTexture"))
    Fade(state, Field(bonus, "ShadowOverlay"))
    Fade(state, Field(conquest, "RatedBGTexture"))
    Fade(state, Field(conquest, "ShadowOverlay"))
    local trainingBonus = Field(training, "BonusTrainingGroundList")
    Attach(state, trainingBonus, PANEL)
    Fade(state, Field(trainingBonus, "WorldBattlesTexture"))
    Fade(state, Field(trainingBonus, "ShadowOverlay"))
    if MajorWindows.SkinPVPButtons then
        MajorWindows.SkinPVPButtons(state, honor, conquest, training)
    else
        for index = 1, #PVP_BONUS_BUTTONS do
            SkinControl(state, Field(bonus, PVP_BONUS_BUTTONS[index]), PVP_QUICK_MATCH)
        end
        for index = 1, #PVP_RATED_BUTTONS do
            SkinPVPActivity(state, Field(conquest, PVP_RATED_BUTTONS[index]))
        end
        for index = 1, #PVP_TRAINING_BUTTONS do
            SkinPVPActivity(state, Field(trainingBonus, PVP_TRAINING_BUTTONS[index]))
        end
    end

    Fade(state, Field(plunder, "Background"))
    SkinInsetCard(state, Field(plunder, "Inset"))

    local honorInset = Field(queue, "HonorInset")
    SkinInsetCard(state, honorInset)
    Fade(state, Field(honorInset, "Background"))

    SkinPVPPopup(state, Field(queue, "NewSeasonPopup"))
    local prestige = Field(queue, "PrestigeLevelDialog")
    if prestige then
        Attach(state, prestige, POPUP)
        FadeNineSlice(state, prestige)
    end
end

local function SkinPVP(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, PVP_MODE)
    if not applied then return false, reason end
    SkinPVPContent(root, state)
    return true, "applied"
end

local function SkinGroupFinderPanel(state, panel)
    if not panel then return end
    Attach(state, panel, PANEL)
    FadeFields(state, panel, GROUP_FINDER_PANEL_ART)
    local inset = Field(panel, "Inset")
    if inset then
        Attach(state, inset, CARD)
        FadeNineSlice(state, inset)
        FadeFields(state, inset, INSET_ART)
    end
end

local function SkinGroupFinder(root, state)
    local applied, reason = ApplyGeneric(root, state.owner, GROUP_FINDER_MODE)
    if not applied then return false, reason end

    Kit.FadeFinderChrome(state, root)

    -- PVEFrame.xml defines GroupFinderFrame with the root, so it exists
    -- whenever this runs (Forever has neither: Blizzard_GroupFinder
    -- excludes the camelot game type, and the root is never resolved there).
    local navigation = GroupFinderFrame
    for index = 1, 4 do
        local button = Field(navigation, "groupButton" .. index)
            or _G["GroupFinderFrameGroupButton" .. index]
        SkinControl(state, button, GROUP_FINDER_NAVIGATION)
    end

    for index = 1, #GROUP_FINDER_PANELS do
        SkinGroupFinderPanel(state, _G[GROUP_FINDER_PANELS[index]])
    end
    local list = _G.LFGListFrame
    for index = 1, #LFG_LIST_PANELS do
        SkinGroupFinderPanel(state, Field(list, LFG_LIST_PANELS[index]))
    end
    return true, "applied"
end


-- Retail upstream/live 09b9db79 and Forever 94376449 share these fields in
-- Blizzard_GarrisonUI/Mainline/Blizzard_CovenantMissionUI.xml/.lua. Prey
-- uses its midnight texture kit. UpdateTextures runs on every native show
-- and changes both the modern Border texture and legacy nine-slice chrome.
local SCOUTING_SHELL = { role = "shell", radius = 8, inset = 0, fillVisible = false }
local SCOUTING_CLOSE = { role = "button", radius = 4, inset = 2 }
local SCOUTING_ART = {
    "Border", "BackgroundTile", "Top", "Bottom", "Left", "Right",
    "TopLeftCorner", "TopRightCorner", "BotLeftCorner", "BotRightCorner",
    "TopBorder", "BottomBorder", "LeftBorder", "RightBorder",
}

local function SkinScoutingChrome(root, state)
    if not Kit.Ensure(state, root, SCOUTING_SHELL) then return false, "protected" end
    FadeFields(state, root, SCOUTING_ART)
    Kit.FadeNineSlice(state, Field(root, "RaisedBorder"))
    Fade(state, Path(root, "OverlayElements", "CloseButtonBorder"))
    SkinControl(state, Field(root, "CloseButton"), SCOUTING_CLOSE)
    return true, "applied"
end

local function RefreshScoutingChrome()
    if MajorWindows.activeOwnerCount == 0 or not CategoryEnabled("expansion") then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("major-windows:scouting-map", RefreshScoutingChrome)
        if not NS.Safety.CanCreateRegions(Field(_G, "CovenantMissionFrame")) then return end
    end
    local root = Field(_G, "CovenantMissionFrame")
    if not root then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then SkinScoutingChrome(root, state) end
    end
end

local function OnScoutingTextures()
    Dispatch(RefreshScoutingChrome)
end

local function SkinScoutingMap(root, state)
    local applied, reason = SkinScoutingChrome(root, state)
    if applied and not MajorWindows.scoutingHooks[root] then
        MajorWindows.scoutingHooks[root] = Kit.HookFunction(root, "UpdateTextures", OnScoutingTextures)
    end
    return applied, reason
end

local groupSkinners = {
    ["profession-book"] = SkinProfessionBook,
    ["housing-dashboard"] = SkinHousingDashboard,
    pvp = SkinPVP,
    ["group-finder"] = SkinGroupFinder,
    ["scouting-map"] = SkinScoutingMap,
}

-- Shared by the housing, profession and item adapters in TOC order.
-- MajorWindowsItems.lua clears it as the last reader.
NS.MajorWindowsShared = {
    groupSkinners = groupSkinners,
    RunOrDefer = Owners.RunOrDefer,
    STATUS = STATUS,
    ApplyGeneric = ApplyGeneric,
    FadeNineSlice = FadeNineSlice,
    PANEL = PANEL,
    PANEL_EDGE = PANEL_EDGE,
    CARD = CARD,
    CARD_ROW = CARD_ROW,
    POPUP = POPUP,
    PROFESSION_BOOK_MODE = PROFESSION_BOOK_MODE,
    BACKGROUND_AND_BORDER = BACKGROUND_AND_BORDER,
    PVP_QUICK_MATCH = PVP_QUICK_MATCH,
    PVP_ACTIVITY = PVP_ACTIVITY,
    PVP_BONUS_BUTTONS = PVP_BONUS_BUTTONS,
    PVP_RATED_BUTTONS = PVP_RATED_BUTTONS,
    PVP_TRAINING_BUTTONS = PVP_TRAINING_BUTTONS,
    CategoryEnabled = CategoryEnabled,
}

local ApplyGroupForOwners
local function ApplyVisibleGroup(spec, root, state)
    if (not spec.prepareHidden or NS.IsCombatLocked())
        and Kit.DeferHidden(root, spec, ApplyGroupForOwners, spec, nil, nil, 10) then return true, "waiting" end
    return groupSkinners[spec.id](root, state)
end

local function GroupEnabled(spec)
    return (not spec.retailOnly or not NS.Client.isForever) and CategoryEnabled(spec.category)
end

local function ApplyGroup(spec, state)
    if not state or not state.active then return false, "disabled" end
    if not GroupEnabled(spec) then return true, "disabled" end
    local root = _G[spec.root]
    if not root then return false, NS.Client.IsAddOnLoaded(spec.addon) and "missing" or "waiting" end
    -- Each group is its own error boundary: a raising group is reported and
    -- the other groups (and owners) still apply.
    local finished, applied, reason = Kit.Isolate(ApplyVisibleGroup, spec, root, state)
    if not finished then return false, "error" end
    return applied, reason
end

ApplyGroupForOwners = function(spec)
    if NS.IsCombatLocked() then
        if not spec.combatRefresh then
            spec.combatRefresh = function() ApplyGroupForOwners(spec) end
        end
        NS.CombatGate.RunOrDefer("major-windows:load:" .. spec.id, spec.combatRefresh)
        if not NS.Safety.CanCreateRegions(Field(_G, spec.root)) then return end
    end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then ApplyGroup(spec, state) end
    end
end

RefreshHousingRewards = function()
    if not HousingEnabled() then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer("major-windows:housing-rewards", RefreshHousingRewards)
        return
    end
    local root = _G.HousingDashboardFrame
    if not root then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then SkinHousingRewards(root, state) end
    end
end

local function Schedule(spec)
    if MajorWindows.waiting[spec.id] then return true end
    if NS.Client.IsAddOnLoaded(spec.addon) then return false end
    MajorWindows.waiting[spec.id] = true
    EventUtil.ContinueOnAddOnLoaded(spec.addon, function()
        MajorWindows.waiting[spec.id] = nil
        if MajorWindows.activeOwnerCount == 0 or not GroupEnabled(spec) then return end
        ApplyGroupForOwners(spec)
        if spec.id == "housing-dashboard" then MajorWindows.RegisterHousingCallbacks() end
    end)
    return true
end

-- Reward cards that arrive later (their data loads asynchronously) come
-- through the SetRewards post-hook.
local function OnHousingUpgradeShown()
    RefreshHousingRewards()
end

local function UnregisterHousingCallbacks()
    if not MajorWindows.housingCallbacksRegistered then return end
    EventRegistry:UnregisterCallback(HOUSING_SHOWN_CALLBACK, MajorWindows)
    MajorWindows.housingCallbacksRegistered = false
end

function MajorWindows.RegisterHousingCallbacks()
    if not HousingEnabled() then
        UnregisterHousingCallbacks()
        return false
    end
    if MajorWindows.housingCallbacksRegistered or not _G.HousingDashboardFrame then
        return false
    end
    EventRegistry:RegisterCallback(HOUSING_SHOWN_CALLBACK, OnHousingUpgradeShown, MajorWindows)
    MajorWindows.housingCallbacksRegistered = true
    return true
end

local function RefreshOwnerTextColors()
    if NS.IsCombatLocked() then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then Kit.RefreshTextColors(state.textColors) end
    end
end

-- Once per frame of settings writes.
function MajorWindows.OnThemeChanged(_, domain, key)
    if domain == "appearance" then
        if key == "flatBlizzardButtons" and MajorWindows.RefreshPVPButtons then
            NS.Registry.QueueJob(MajorWindows.RefreshPVPButtons)
        elseif MajorWindows.RefreshProfessionBook then
            NS.Registry.QueueJob(MajorWindows.RefreshProfessionBook)
        end
        return
    end
    if domain ~= "theme" and domain ~= "profile" and domain ~= "color" then return end
    if (domain == "profile" or (domain == "theme" and key == "look")) and MajorWindows.RefreshPVPButtons then
        NS.Registry.QueueJob(MajorWindows.RefreshPVPButtons)
    end
    if MajorWindows.RefreshProfessionBook then
        NS.Registry.QueueJob(MajorWindows.RefreshProfessionBook)
    end
    NS.Registry.QueueJob(RefreshOwnerTextColors)
end

function MajorWindows.Apply(owner)
    local state = Owners.State(owner)
    if not state.active then
        state.active = true
        MajorWindows.activeOwnerCount = MajorWindows.activeOwnerCount + 1
    end
    if NS.IsCombatLocked() then return false, "combat" end

    local applied, waiting, failed = 0, 0, 0
    for index = 1, #groups do
        local spec = groups[index]
        if GroupEnabled(spec) then
            local ok, reason = ApplyGroup(spec, state)
            if ok and reason == "waiting" then
                waiting = waiting + 1
            elseif ok then
                applied = applied + 1
            elseif reason == "waiting" and Schedule(spec) then
                waiting = waiting + 1
            else
                failed = failed + 1
            end
        end
    end
    MajorWindows.RegisterHousingCallbacks()
    NS.Registry.AddListener(MajorWindows, MajorWindows.OnThemeChanged)

    if failed > 0 and applied == 0 and waiting == 0 then return false, "missing" end
    if failed > 0 then return true, "partial" end
    if waiting > 0 and applied == 0 then return true, "waiting" end
    return true, waiting > 0 and "partial" or "applied"
end

function MajorWindows.Disable(owner)
    owner = owner or DEFAULT_OWNER
    local state = MajorWindows.owners[owner]
    if not state then return true end
    if NS.IsCombatLocked() then return false, "combat" end
    if MajorWindows.DisablePVPButtons then MajorWindows.DisablePVPButtons(state) end
    if state.housingLists then MajorWindows.DisableHousingOverview(state) end
    if state.profBook then MajorWindows.DisableProfessionBook(state) end
    Owners.Release(state)
    Kit.HideIndicators(MajorWindows.indicators)
    Kit.RestoreTextColors(state.textColors)
    MajorWindows.activeOwnerCount = math.max(0, MajorWindows.activeOwnerCount - 1)
    if MajorWindows.activeOwnerCount == 0 then
        UnregisterHousingCallbacks()
        NS.Registry.RemoveListener(MajorWindows)
        NS.CombatGate.Cancel("major-windows:housing-rewards")
        NS.CombatGate.Cancel("major-windows:scouting-map")
        NS.CombatGate.Cancel("major-windows:pvp-buttons")
        NS.CombatGate.Cancel("major-windows:professions-book")
        for index = 1, #groups do
            Kit.CancelHidden(groups[index])
            NS.CombatGate.Cancel("major-windows:load:" .. groups[index].id)
        end
    end
    -- GenericWindows owns shared ControlSkin/Cosmetics restoration and runs
    -- after this module in the blizzardWindows adapter teardown.
    return true
end

return MajorWindows
