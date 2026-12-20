local _, NS = ...

-- Gethe ptr2 c774b447, Blizzard_HousingDashboard.toc: DashboardOverview,
-- DashboardHouseInfoContent and HousingShowcase (XML and Lua). The overview
-- and showcase tab do not exist on 12.1 or Forever.
local Shared = NS.MajorWindowsShared
local MajorWindows = NS.MajorWindows
local Kit, Safety = NS.AdapterKit, NS.Safety
local Field, Path = Safety.Field, Kit.Path
local Attach, FadeFields = Kit.Reconcile, Kit.FadeFields
local OVERLAY = { "Divider", "DividerBL", "FiligreeBL", "FiligreeTR", "FiligreeTL", "BottomFade" }
local PANEL_ART = { "Background", "ButtonBackground" }
local ROW_ART = { "Background", "ButtonBackground", "Divider" }
local BAR_ART = { "Background", "Frame" }
local DIALOG_ART = { "Background", "Header", "DecorativeFoliage" }
local DIALOG_MODE = { role = "popup", maxDepth = 4, maxNodes = 80, childSurfaces = false, allowImplicitProtected = true }
local SHOWCASE_CARD = {
    role = "card", radius = 6, inset = 1, pillHeight = 85,
    regions = { "Texture", "Divider" },
}
local SIDE_TAB = {
    role = "navigation", activeRole = "navigationActive", selectionEdge = true, radius = 6, inset = 1,
}
local watched = Kit.WeakSet()

-- LargeSideTabButtonTemplate is a Frame. Blizzard's SetTab shows one
-- content panel and chooses the icon atlas. Follow the panel for selection.
local function SkinTab(state, tab, panel)
    if not tab or not panel then return end
    local painted, surface = Kit.Ensure(state, tab, SIDE_TAB)
    if not painted or not Kit.SelectionIndicator(state, MajorWindows.indicators, tab, panel) then return end
    Kit.FitSideTab(tab, surface)
    Kit.Fade(state, Field(tab, "Background"))
    Kit.Fade(state, Field(tab, "SelectedTexture"))
    Kit.SuppressVertexAlpha(state, Field(tab, "TabGlow"))
end

local function SkinPanel(state, panel)
    if Attach(state, panel, Shared.PANEL) then FadeFields(state, panel, PANEL_ART) end
end

local function SkinDialog(state, frame)
    if frame and Shared.ApplyGeneric(frame, state.owner, DIALOG_MODE) then
        FadeFields(state, frame, DIALOG_ART)
    end
end

-- The two ScrollBoxes recycle house, empty-slot and showcase entry rows.
-- The listing's hover, likes and visit flags and the house's active flag,
-- teleport cooldown, chest and actual bar fill are native state.
local function SkinRow(state, row)
    if not Safety.Public(row) or not Attach(state, row, Shared.CARD_ROW) then return end
    FadeFields(state, row, ROW_ART)
    local bar = Path(row, "InitiativeInfoFrame", "ProgressBar")
    if Attach(state, bar, Shared.STATUS) then FadeFields(state, bar, BAR_ART) end
end

local function SkinShowcaseCards(state, showcase)
    local pool = Field(showcase, "showcaseButtonPool")
    if not Safety.HasMethod(pool, "EnumerateActive") then return end
    for button in pool:EnumerateActive() do
        Kit.SkinControl(state, button, SHOWCASE_CARD)
    end
end

-- One catch-up per owner. Rows and pool members can change during combat.
local function RefreshHousing(state)
    if Shared.CategoryEnabled("housing") then
        MajorWindows.ApplyHousingOverview(_G.HousingDashboardFrame, state)
    end
end

local function DeferHousing(state)
    Shared.RunOrDefer(state, "housing-overview", RefreshHousing)
end

local function OnRowInitialized(state, row)
    if not state.active or not Shared.CategoryEnabled("housing") then return end
    if NS.IsCombatLocked() then return DeferHousing(state) end
    SkinRow(state, row)
end

local function SkinList(state, panel)
    SkinPanel(state, panel)
    local box = Field(panel, "ScrollBox")
    if not box then return end
    if not state.housingLists then
        state.housingLists = Kit.WeakSet()
        state.visitHousingRow = function(row) SkinRow(state, row) end
    end
    if not state.housingLists[box] then
        state.housingLists[box] = Kit.RegisterRowCallback(box, Safety.Isolated(OnRowInitialized), state)
    end
    Kit.ForEachRow(box, state.visitHousingRow)
end

-- Blizzard fills the button pool in the XML-bound OnEvent script. Observe
-- that script after it runs, without acquiring buttons or reading event data.
local function AfterShowcaseEvent(showcase, event)
    if event ~= "ON_SHOWCASE_EVENTS_RECIEVED" or not Shared.CategoryEnabled("housing") then return end
    for _, state in pairs(MajorWindows.owners) do
        if state.active then
            if NS.IsCombatLocked() then DeferHousing(state)
            else Safety.Dispatch(SkinShowcaseCards, state, showcase) end
        end
    end
end

local function SkinShowcase(state, showcase)
    if not showcase then return end
    SkinPanel(state, showcase)
    if not watched[showcase] and type(Safety.Read(showcase, "GetScript", "OnEvent")) == "function" then
        Safety.HookScript(showcase, "OnEvent", Safety.Isolated(AfterShowcaseEvent))
        watched[showcase] = true
    end
    SkinShowcaseCards(state, showcase)
end

function MajorWindows.ApplyHousingOverview(root, state)
    local overview = Path(root, "HouseInfoContent", "ContentFrame", "OverviewFrame")
    local detail = Field(root, "ShowcaseContent")
    if not overview and not detail then return end
    if NS.IsCombatLocked() then return DeferHousing(state) end
    SkinTab(state, Field(root, "HouseInfoTabButton"), Field(root, "HouseInfoContent"))
    SkinTab(state, Field(root, "CatalogTabButton"), Field(root, "CatalogContent"))
    SkinTab(state, Field(root, "CollectionTabButton"), Field(root, "CollectionContent"))
    SkinTab(state, Field(root, "ShowcaseTabButton"), detail)
    FadeFields(state, Field(overview, "OverlayFrame"), OVERLAY)
    SkinShowcase(state, Field(overview, "ShowcaseOverview"))
    SkinList(state, Field(overview, "HousesOverview"))
    FadeFields(state, Field(detail, "OverlayFrame"), OVERLAY)
    SkinPanel(state, Field(detail, "OverviewFrame"))
    SkinList(state, Field(detail, "ShowcaseListFrame"))
    SkinDialog(state, _G.HousingVisitCodeFrame)
    SkinDialog(state, _G.HousingSubmitShowcaseFrame)
    SkinDialog(state, _G.HousingViewShowcaseSubmissionFrame)
end

function MajorWindows.DisableHousingOverview(state)
    for box, event in pairs(state.housingLists) do
        Kit.UnregisterRowCallback(box, event, state)
    end
    state.housingLists, state.visitHousingRow = nil, nil
end
