local _, NS = ...
local Safety, Kit, Chrome = NS.Safety, NS.AdapterKit, NS.PaperDollChrome
local Field = Safety.Field
local Views = {}
NS.SkinCharacterTabViews = Views
local CURRENCY, REPUTATION = "TokenFrame", "ReputationFrame"
local TABS = {
    { REPUTATION, "ReputationDetailFrame" },
    { CURRENCY, "DetailFrame" },
    { "SkillsFrame", "SkillDetailFrame" },
    { "PVPRankFrame", "DetailFrame" },
    { "StatisticsFrame" },
}

local PANE = Chrome.Spec("panel", 4, 0)
local DETAIL = Chrome.Spec("card", 4, 0)
local FILTER = { role = "button", useControlShape = true, pillHeight = 26, inset = 1, regions = { "Background" } }
local LIST_MODE = { allowImplicitProtected = true, maxDepth = 1, maxNodes = 16 }
local STAT_HEADER = Chrome.Spec("card", 3, 1, false)
local STAT_ROW = Chrome.Spec("card", 2, 1, true)
local STAT_THUMB = Chrome.Spec("navigationActive", 2, 0)

local function SkinList(state, view)
    local list = Field(view, "ScrollBox")
    if not list then return end
    Chrome.Attach(state, list, PANE, true)
    if NS.IsCombatLocked() or Safety.Read(list, "IsVisible") ~= true then return end
    local seen = state.nativeLists or {}
    state.nativeLists = seen
    if not seen[list] then seen[list] = NS.GenericWindows.ApplyDescendant(list, state.owner, LIST_MODE) end
    local bar = Field(view, "ScrollBar")
    if bar and not seen[bar] then seen[bar] = NS.ScrollBarSkin.Apply(bar, state.owner) ~= nil end
end

local function SkinStatRow(registration, row)
    local state = registration.state
    if not state.active then return end
    local background = Field(row, "Background")
    local atlas = Safety.Read(background, "GetAtlas")
    local header = atlas == "UI-Character-Info-Title"
    if not header and atlas ~= "UI-Character-Info-Line-Bounce2" then return end
    if not header and Safety.Read(background, "IsShown") ~= true then
        NS.Surface.SetVisible(row, false)
        return
    end
    if Chrome.Attach(state, row, header and STAT_HEADER or STAT_ROW, true) then
        Chrome.Fade(state, background)
    end
end
local OnStatRow = Safety.Isolated(SkinStatRow)

local function SkinStatScrollBar(state, bar)
    if not bar then return end
    local parts, contract = NS.ScrollBarSkin.PublicParts(bar)
    if not parts or contract.kind ~= "minimal" then return end
    local visualParts = {}
    for index = 1, #parts do visualParts[parts[index]] = true end
    if not NS.ScrollBarSkin.Apply(bar, state.owner, visualParts, contract) then return end
    if Chrome.Attach(state, contract.thumb, STAT_THUMB, true) then
        for _, texture in ipairs(contract.thumbRegions) do Chrome.Fade(state, texture) end
    end
end

-- Camelot displays the player and pet stats in these recycled lists. The
-- legacy CharacterStatsPane pool only supplies values to their initializers.
local function SkinForeverStats(state, root, pane, refresh)
    if not Kit.ParentIs(pane, root) then return end
    local box = Field(pane, "ScrollBox")
    if not box then return end
    local lists = state.foreverStats or {}
    state.foreverStats = lists
    local registration = lists[box]
    if (registration and not refresh) or not Chrome.Attach(state, pane, PANE, true) then return end
    Chrome.Fade(state, Field(pane, "Border"))
    Chrome.Fade(state, Field(pane, "ClassBackground"))
    Kit.FadeAtlas(state, pane, "UI-Character-Info-ScrollLine")
    SkinStatScrollBar(state, Field(pane, "ScrollBar"))
    if not registration then
        registration = { state = state }
        local event = ScrollBoxListMixin.Event.OnInitializedFrame
        if Safety.Invoke(box, "RegisterCallback", event, OnStatRow, registration) then registration.event = event end
        lists[box] = registration
    end
    Kit.ForEachRow(box, function(row) SkinStatRow(registration, row) end)
end

local TITLE_CHROME = { "BgTop", "BgBottom", "BgMiddle", "Stripe" }

local function SkinTitleRow(registration, row)
    local state = registration.state
    if not state.active or not row then return end
    Kit.FadeFields(state, row, TITLE_CHROME)
    Chrome.Attach(state, row, STAT_ROW, true)
end
local OnTitleRow = Safety.Isolated(SkinTitleRow)

local function SkinGearSetRow(registration, row)
    local state = registration.state
    if not state.active or not row then return end
    Kit.FadeFields(state, row, TITLE_CHROME)
    if NS.Client.isForever then
        Kit.FadeAtlas(state, row, "UI-Character-Info-OutfitCard")
        Kit.FadeAtlas(state, row, "UI-Character-Info-OutfitIcon-Frame")
    end
    Chrome.Attach(state, row, STAT_ROW, true)
end
local OnGearSetRow = Safety.Isolated(SkinGearSetRow)

local function RegisterSidebarList(state, pane, callback)
    local box = Field(pane, "ScrollBox")
    if not box then return end
    local lists = state.sidebarLists or {}
    state.sidebarLists = lists
    local registration = lists[box]
    if not registration then
        registration = { state = state }
        local event = ScrollBoxListMixin and ScrollBoxListMixin.Event and ScrollBoxListMixin.Event.OnInitializedFrame
        if event and Safety.Invoke(box, "RegisterCallback", event, callback, registration) then
            registration.event = event
        end
        lists[box] = registration
    end
    Kit.ForEachRow(box, function(row) callback(registration, row) end)
end

local function SkinSidebarPane(state, pane, rowCallback)
    if not pane then return end
    Chrome.Fade(state, Field(pane, "Border"))
    Kit.FadeAtlas(state, pane, "UI-Character-Info-ScrollLine")
    if NS.IsCombatLocked() or Safety.Read(pane, "IsVisible") ~= true then return end
    SkinStatScrollBar(state, Field(pane, "ScrollBar"))
    RegisterSidebarList(state, pane, rowCallback)
end

function Views.SkinSidebarPanes(state, root)
    if not state.active then return end
    local paperDoll = Field(_G, "PaperDollFrame")
    local equip = Field(paperDoll, "EquipmentManagerPane")
    if equip then
        Chrome.Action(state, Field(equip, "EquipSet"))
        Chrome.Action(state, Field(equip, "SaveSet"))
        local newSet = Field(equip, "NewSet")
        Chrome.Action(state, newSet)
        if NS.Client.isForever then Chrome.Fade(state, Field(newSet, "StateTexture")) end
        SkinSidebarPane(state, equip, OnGearSetRow)
    end
    SkinSidebarPane(state, Field(paperDoll, "TitleManagerPane"), OnTitleRow)
    if NS.Client.isForever and root and not NS.IsCombatLocked() then
        SkinForeverStats(state, root, Field(_G, "CharacterStatsPaneScrollBox"), false)
        SkinForeverStats(state, root, Field(_G, "CharacterStatsPanePetScrollBox"), false)
    end
end

function Views.Apply(state, root, refreshStats)
    if not state.active then return end
    for index = 1, #TABS do
        local name, detailKey = unpack(TABS[index])
        local view = Field(_G, name)
        if view and Kit.ParentIs(view, root) then
            local detail = detailKey and Field(view, detailKey)
            SkinList(state, view)
            local filter = Field(view, "filterDropdown")
            if Kit.ParentIs(filter, view) then Kit.SkinControl(state, filter, FILTER) end
            if name == CURRENCY then
                local currencyDetail = detail or Field(view, "Popup")
                Chrome.Action(state, Field(currencyDetail, "CurrencyTransferToggleButton"))
            end
            if detail then
                Chrome.Attach(state, detail, DETAIL, true)
                if NS.Client.isForever then
                    Chrome.Fade(state, Field(detail, "Divider"))
                    if not NS.IsCombatLocked() then SkinStatScrollBar(state, Field(detail, "DescriptionScrollBar")) end
                end
                if name == REPUTATION then Chrome.Action(state, Field(detail, "ViewRenownButton")) end
            end
        end
    end
    if NS.Client.isForever and not NS.IsCombatLocked() then
        SkinForeverStats(state, root, Field(_G, "CharacterStatsPaneScrollBox"), refreshStats)
        SkinForeverStats(state, root, Field(_G, "CharacterStatsPanePetScrollBox"), refreshStats)
    end
end

local function UnregisterLists(lists)
    if not lists then return end
    for box, registration in pairs(lists) do
        Kit.UnregisterRowCallback(box, registration.event, registration)
    end
end

function Views.Disable(state)
    UnregisterLists(state.foreverStats)
    UnregisterLists(state.sidebarLists)
    state.foreverStats, state.sidebarLists = nil, nil
end
