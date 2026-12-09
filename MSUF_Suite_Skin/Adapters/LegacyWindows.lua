local _, NS = ...

-- Exact, clean-room styling for four static Blizzard layouts whose useful
-- child chrome is not covered by the conservative catalog traversal.
-- Names and lifecycles were verified against Gethe/wow-ui-source
-- upstream/live 8ea15b61e45c0ed4eba01439c90757f86eb78d34:
--
--   Blizzard_Calendar/Mainline/{Blizzard_Calendar.xml,
--     Blizzard_CalendarTemplates.xml,Blizzard_Calendar.lua}
--   Blizzard_UIPanels_Game/Mainline/{MerchantFrame.xml,TradeFrame.xml,
--     TradeFrame.lua}
--   Blizzard_AchievementUI/Mainline/Blizzard_AchievementUI.xml
--
-- Retail AchievementUI also builds category rows and summary cards on demand.
-- Verified its Mainline XML and Lua at live 7e9910727304619bf239e9ef67f8099200880a78.
local LegacyWindows = {
    waiting = {},
    surfaceTargets = setmetatable({}, { __mode = "k" }),
}
NS.LegacyWindows = LegacyWindows

local Field = NS.Safety.Field
local Read = NS.Safety.Read
local Kit = NS.AdapterKit
local Fade = Kit.Fade

local DEFAULT_OWNER = "blizzardWindows"
local CALENDAR_DAY_COUNT = 42

local ROW_SPEC = Kit.SurfaceSpec("card", 4, 1, true)

local groups = {
    {
        id = "calendar-days",
        category = "calendar",
        addon = "Blizzard_Calendar",
        root = "CalendarFrame",
    },
    {
        id = "merchant-rows",
        category = "npc",
        addon = "Blizzard_UIPanels_Game",
        root = "MerchantFrame",
    },
    {
        id = "trade-rows",
        category = "npc",
        addon = "Blizzard_UIPanels_Game",
        root = "TradeFrame",
    },
    {
        id = "achievement-chrome",
        category = "journal",
        addon = "Blizzard_AchievementUI",
        root = "AchievementFrame",
    },
}

local calendarChrome = {
    "CalendarFrameTopLeftTexture",
    "CalendarFrameTopMiddleTexture",
    "CalendarFrameTopRightTexture",
    "CalendarFrameLeftTopTexture",
    "CalendarFrameLeftMiddleTexture",
    "CalendarFrameLeftBottomTexture",
    "CalendarFrameRightTopTexture",
    "CalendarFrameRightMiddleTexture",
    "CalendarFrameRightBottomTexture",
    "CalendarFrameBottomLeftTexture",
    "CalendarFrameBottomMiddleTexture",
    "CalendarFrameBottomRightTexture",
    "CalendarWeekday1Background",
    "CalendarWeekday2Background",
    "CalendarWeekday3Background",
    "CalendarWeekday4Background",
    "CalendarWeekday5Background",
    "CalendarWeekday6Background",
    "CalendarWeekday7Background",
    "CalendarMonthBackground",
    "CalendarYearBackground",
}

local tradeChrome = {
    "TradeRecipientBotLeftCorner",
    "TradeRecipientLeftBorder",
    "TradeRecipientBG",
}

local achievementChrome = {
    "AchievementFrameMetalBorderLeft",
    "AchievementFrameMetalBorderRight",
    "AchievementFrameMetalBorderBottom",
    "AchievementFrameMetalBorderTop",
    "AchievementFrameMetalBorderTopLeft",
    "AchievementFrameMetalBorderTopRight",
    "AchievementFrameMetalBorderBottomLeft",
    "AchievementFrameMetalBorderBottomRight",
    "AchievementFrameWoodBorderTopLeft",
    "AchievementFrameWoodBorderTopRight",
    "AchievementFrameWoodBorderBottomLeft",
    "AchievementFrameWoodBorderBottomRight",
    "AchievementFrameCategoriesBG",
}

local achievementBackdropChrome = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}

local achievementHeaderChrome = { "Left", "Right" }

local function CategoryEnabled(category)
    return NS.GenericWindows.IsCategoryEnabled(category)
end

-- Deferral keys are legacy-windows:<owner>:<suffix>.
local Owners = Kit.NewOwners({
    prefix = "legacy-windows",
    default = DEFAULT_OWNER,
    init = function(state, owner)
        state.ownerKey = tostring(owner)
        state.groups = {}
    end,
})
LegacyWindows.owners = Owners.owners

-- Each group is its own skin context and cosmetic owner.
local function GroupState(state, spec)
    local group = state.groups[spec.id]
    if not group then
        group = {
            owner = state.ownerKey .. ":legacy-windows:" .. spec.id,
            surfaces = Kit.WeakSet(),
        }
        state.groups[spec.id] = group
    end
    return group
end

local function Global(name) return _G[name] end

local function FadeGlobal(group, name)
    local region = Global(name)
    if not region then return false end
    Fade(group, region)
    return true
end

local function OwnsSurface(target, surface)
    local spec = LegacyWindows.surfaceTargets[target]
    if not spec then return false end
    surface = surface or NS.Registry.GetSurface(target)
    return surface and surface.spec == spec
end

local function Attach(group, target, spec)
    -- Surface has one registry slot per target. Do not take ownership of a
    -- surface installed by GenericWindows or another focused adapter.
    local surface = target and NS.Registry.GetSurface(target)
    if surface and not OwnsSurface(target, surface) then return true end
    spec = spec or ROW_SPEC
    if not Kit.Attach(group, target, spec) then return false end
    LegacyWindows.surfaceTargets[target] = spec
    return true
end

local function StaticResult(found, expected)
    if found <= 0 then return false, "missing" end
    if found < expected then return true, "partial" end
    return true, "applied"
end

local function SkinCalendar(_, group)
    local found = 0
    for index = 1, CALENDAR_DAY_COUNT do
        local button = _G["CalendarDayButton" .. index]
        if button then
            found = found + 1
            Attach(group, button)
            -- Only the parchment normal texture is decorative. EventTexture,
            -- EventBackgroundTexture, PendingInviteTexture, OverlayFrame,
            -- DarkFrame, the highlight, and CalendarTodayFrame remain native.
            Fade(group, NS.Safety.Call(button, "GetNormalTexture"))
        end
    end
    for index = 1, #calendarChrome do
        FadeGlobal(group, calendarChrome[index])
    end
    -- WeekdaySelectedTexture, CalendarTodayTexture/Glow, event markers and
    -- all day-state overlays are intentionally absent from calendarChrome.
    return StaticResult(found, CALENDAR_DAY_COUNT)
end

local function SkinNamedRows(group, prefix, count)
    local found = 0
    for index = 1, count do
        local name = prefix .. index
        local row = _G[name]
        if row then
            found = found + 1
            local attached = Attach(group, row)
            local slot, plate = Field(row, "SlotTexture"), Global(name .. "NameFrame")
            if prefix == "MerchantItem" then
                if attached and Kit.ParentIs(slot, row) then NS.Cosmetics.FadeDecoration(slot, group.owner) end
                if attached and Kit.ParentIs(plate, row) then NS.Cosmetics.FadeDecoration(plate, group.owner) end
            else
                Fade(group, slot)
                Fade(group, plate)
            end
        end
    end
    return found
end

-- MerchantFrame.xml: each page button's BACKGROUND layer holds an anonymous
-- UI-PageButton-Background, the stone square behind its four state textures.
local MERCHANT_PAGE_BUTTONS = {
    { name = "MerchantPrevPageButton", direction = "left" },
    { name = "MerchantNextPageButton", direction = "right" },
}
local PAGE_BACKPLATE = "interface\\buttons\\ui-pagebutton-background"
local PAGE_BACKPLATE_FILE = 130822

local function IsPageBackplate(texture)
    return texture == PAGE_BACKPLATE_FILE
        or type(texture) == "string" and texture:gsub("/", "\\"):lower():gsub("%.blp$", "") == PAGE_BACKPLATE
end

local function FadePageBackplate(region, group, button)
    if Read(region, "GetTextureFileID") == PAGE_BACKPLATE_FILE
        or IsPageBackplate(Read(region, "GetTextureFilePath"))
        or IsPageBackplate(Read(region, "GetTexture")) then
        if Kit.ParentIs(region, button) then NS.Cosmetics.FadeDecoration(region, group.owner) end
    end
end

local function SkinMerchant(merchant, group)
    for index = 1, #MERCHANT_PAGE_BUTTONS do
        local options = MERCHANT_PAGE_BUTTONS[index]
        local button = Global(options.name)
        if Kit.ParentIs(button, merchant) then
            local applied = NS.WindowActionSkin.ApplyExplicit(button, group.owner, "page", false, options)
            if applied then Kit.ForEachRegion(button, FadePageBackplate, group, button) end
        end
    end
    -- ItemButton, icon/quality, MoneyFrame, AltCurrencyFrame, repair/sell
    -- controls, layout and scripts remain entirely Blizzard-owned.
    return StaticResult(SkinNamedRows(group, "MerchantItem", 12), 12)
end

local function SkinTrade(_, group)
    local found = SkinNamedRows(group, "TradeRecipientItem", 7)
        + SkinNamedRows(group, "TradePlayerItem", 7)
    for index = 1, #tradeChrome do
        FadeGlobal(group, tradeChrome[index])
    end
    -- Preserve both item buttons and Alert animations. In particular, never
    -- touch TradeHighlightPlayer/Recipient/PlayerEnchant/RecipientEnchant,
    -- TradePlayerInputMoneyFrame (forbidden), either money inset/amount/edit
    -- box, or TradeRecipientMoneyBg.
    return StaticResult(found, 14)
end

local summaryHooked
local STAT_HEADER_ART = { "Left", "Middle", "Right", "Left2", "Middle2", "Right2" }
local STAT_HEADER = Kit.SurfaceSpec("card", 3, 1, false, true)
local ACHIEVEMENT_TAB = {
    role = "navigation", activeRole = "navigationActive", activeEdge = true,
    useControlShape = true, pillHeight = 28, inset = 1,
}

local function SkinSummaryBar(group, name)
    if not Attach(group, Global(name)) then return end
    FadeGlobal(group, name .. "Left")
    FadeGlobal(group, name .. "Middle")
    FadeGlobal(group, name .. "Right")
    FadeGlobal(group, name .. "FillBar")
    NS.Checkmarks.TrackTexture(Global(name .. "Bar"), group.owner, "accentBright")
end

local function RestoreSummaryHeading(group)
    local saved = group.emptyHeading
    if not saved then return end
    if Read(saved.title, "GetText") == saved.message then saved.title:SetText(saved.original) end
    NS.Cosmetics.Restore(saved.empty, group.owner)
    group.emptyHeading = nil
end

local function UpdateSummaryHeading(group, hasVisibleCard)
    local empty = Global("AchievementFrameSummaryAchievementsEmptyText")
    if not hasVisibleCard or Read(empty, "IsShown") ~= true then
        RestoreSummaryHeading(group)
        return
    end
    if group.emptyHeading then return end
    local title = Global("AchievementFrameSummaryAchievementsHeaderTitle")
    local original, message = Read(title, "GetText"), Read(empty, "GetText")
    if type(original) == "string" and type(message) == "string" and Kit.CanPaint(title) and Fade(group, empty) then
        group.emptyHeading = { title = title, original = original, empty = empty, message = message }
        title:SetText(message)
    end
end

local function FitSummaryDescription(group, card, description)
    if not description or group.descriptionLayouts[description] or not Kit.CanPaint(description)
        or Read(description, "GetNumPoints") ~= 1 then return end
    local point, parent, relative, x, y = Kit.ReadValues(description.GetPoint, description, 1)
    local height = Read(description, "GetHeight")
    if point ~= "TOP" or parent ~= card or relative ~= "TOP" or type(x) ~= "number"
        or type(y) ~= "number" or type(height) ~= "number" then return end
    -- The 50px summary template leaves two lines between the title and bottom rim.
    group.descriptionLayouts[description] = { card = card, x = x, y = y, height = height }
    description:SetPoint("TOP", card, "TOP", x, -24)
    description:SetHeight(24)
end

local function SkinSummaryCards(group)
    local cards = Field(Global("AchievementFrameSummaryAchievements"), "buttons")
    local hasVisibleCard = false
    if not cards then
        RestoreSummaryHeading(group)
        return
    end
    for index = 1, #cards do
        local card = cards[index]
        if group.surfaces[card] or Attach(group, card) then
            Fade(group, Field(card, "Background"))
            Fade(group, Field(card, "Glow"))
            -- Blizzard rewrites the title plate alpha when the guild tab changes.
            NS.Cosmetics.HideDecoration(Field(card, "TitleBar"), group.owner)
            local description = Field(card, "Description")
            hasVisibleCard = hasVisibleCard or Read(card, "IsShown") == true
            FitSummaryDescription(group, card, description)
            if Field(card, "saturatedStyle") then
                Kit.SetTextColor(group.textColors, description, "text", true)
            elseif description then
                -- Blizzard has restored the incomplete card's light text.
                Kit.ForgetTextColor(group.textColors, description)
            end
        end
    end
    UpdateSummaryHeading(group, hasVisibleCard)
end

local function SkinCategoryButton(group, row)
    local button = Field(row, "Button")
    if button and (group.surfaces[button] or Attach(group, button)) then
        Fade(group, Field(button, "Background"))
        NS.Checkmarks.TrackTexture(Read(button, "GetHighlightTexture"), group.owner, "accent")
    end
end

local function SkinStatRow(group, row)
    local header = Field(row, "isHeader")
    if not NS.Safety.Public(header) then return end
    if group.surfaces[row] and OwnsSurface(row) then
        NS.Surface.SetVisible(row, header == true)
    end
    if header == true and (group.surfaces[row] or Attach(group, row, STAT_HEADER)) then
        Kit.FadeFields(group, row, STAT_HEADER_ART)
    end
end

local function RefreshAchievementRows(state)
    local group = state.groups["achievement-chrome"]
    if not group or not CategoryEnabled("journal") then return end
    for box, paint in pairs(group.lists) do Kit.ForEachRow(box, paint) end
    SkinSummaryCards(group)
end

local function WatchAchievementList(group, box, skin)
    if not NS.Safety.HasMethod(box, "RegisterCallback") or group.lists[box] then return end
    local function Paint(row) skin(group, row) end
    group.lists[box] = Paint
    -- The catalog owns motion. Listen only for native row (re)initialization.
    box:RegisterCallback(ScrollBoxListMixin.Event.OnInitializedFrame, function(_, row)
        if not group.state.active or not CategoryEnabled("journal") then return end
        if NS.IsCombatLocked() then
            Owners.RunOrDefer(group.state, "achievement-rows", RefreshAchievementRows)
        else
            Paint(row)
        end
    end, group)
end

local function SummaryUpdated()
    for _, state in pairs(Owners.owners) do
        local group = state.active and state.groups["achievement-chrome"]
        if group and group.textColors and CategoryEnabled("journal") then
            if NS.IsCombatLocked() then
                Owners.RunOrDefer(state, "achievement-rows", RefreshAchievementRows)
            else
                SkinSummaryCards(group)
            end
        end
    end
end

local function FadeGoldBorders(group, ...)
    local gold = Global("ACHIEVEMENT_GOLD_BORDER_COLOR")
    for index = 1, select("#", ...) do
        local child = select(index, ...)
        local color = NS.Safety.Public(child) and not NS.Safety.IsForbidden(child) and Field(child, "backdropBorderColor")
        if NS.Safety.Public(color) and color and color == gold then
            Kit.FadeFields(group, child, achievementBackdropChrome)
        end
    end
end

local function FadePaneBorder(group, pane)
    if Kit.CanPaint(pane) and NS.Safety.HasMethod(pane, "GetChildren") then
        FadeGoldBorders(group, pane:GetChildren())
    end
end

local function SkinRetailSummary(root, group, state)
    local stats, comparison = Global("AchievementFrameStats"), Global("AchievementFrameComparison")
    Fade(group, Field(root, "Background"))
    Fade(group, Field(root, "Center"))
    FadeGlobal(group, "AchievementFrameWaterMark")
    Kit.FadeFields(group, Field(root, "Categories"), achievementBackdropChrome)
    FadePaneBorder(group, Global("AchievementFrameSummary"))
    FadePaneBorder(group, Global("AchievementFrameAchievements"))
    FadePaneBorder(group, stats)
    FadePaneBorder(group, comparison)
    NS.Checkmarks.TrackTexture(Kit.Path(root, "Header", "PointBorder"), group.owner, "rim")
    FadeGlobal(group, "AchievementFrameSummaryAchievementsHeaderHeader")
    FadeGlobal(group, "AchievementFrameSummaryCategoriesHeaderTexture")
    SkinSummaryBar(group, "AchievementFrameSummaryCategoriesStatusBar")
    for index = 1, 12 do
        SkinSummaryBar(group, "AchievementFrameSummaryCategoriesCategory" .. index)
    end
    if not group.textColors then
        group.state = state
        group.textColors = Kit.NewTextColors()
        group.descriptionLayouts = Kit.WeakSet()
        group.lists = {}
    end
    -- The three XML tabs already exist while the first catalog pass waits for OnShow.
    for index = 1, 3 do
        local tab = Field(root, "Tab" .. index)
        if tab and not NS.ControlSkin.IsApplied(tab) then
            Kit.SkinControl(group, tab, ACHIEVEMENT_TAB, "ApplyPanelTab")
        end
    end
    WatchAchievementList(group, Kit.Path(root, "Categories", "ScrollBox"), SkinCategoryButton)
    WatchAchievementList(group, Field(stats, "ScrollBox"), SkinStatRow)
    WatchAchievementList(group, Kit.Path(comparison, "StatContainer", "ScrollBox"), SkinStatRow)
    if not summaryHooked then
        summaryHooked = Kit.HookGlobal("AchievementFrameSummary_UpdateAchievements", SummaryUpdated)
    end
    RefreshAchievementRows(state)
end

local function SkinAchievements(root, group, state)
    local found = 0
    for index = 1, #achievementChrome do
        if FadeGlobal(group, achievementChrome[index]) then
            found = found + 1
        end
    end

    Kit.FadeFields(group, Field(root, "Header") or _G.AchievementFrameHeader, achievementHeaderChrome)
    Kit.FadeFields(group, root, achievementBackdropChrome)
    Fade(group, Kit.Path(root, "HeaderDetails", "TopTileStreaks"))

    -- These exact frames contain only their structural material textures as
    -- direct Texture regions. FontStrings and every child card/control remain
    -- untouched; the generic catalog continues to own the root Glass shell.
    Kit.FadeTextures(group, _G.AchievementFrameAchievements)
    Fade(group, Field(_G.AchievementFrameSummary, "Background"))
    Kit.FadeTextures(group, _G.AchievementFrameStatsBG)
    FadeGlobal(group, "AchievementFrameComparisonBackground")
    Fade(group, Field(_G.AchievementFrameComparison, "Dark"))
    Kit.FadeTextures(group, Field(root, "SearchResults"))

    if not NS.Client.isForever then SkinRetailSummary(root, group, state) end
    return StaticResult(found, #achievementChrome)
end

local groupSkinners = {
    ["calendar-days"] = SkinCalendar,
    ["merchant-rows"] = SkinMerchant,
    ["trade-rows"] = SkinTrade,
    ["achievement-chrome"] = SkinAchievements,
}

local function DisableGroup(state, spec)
    local group = state and state.groups[spec.id]
    if not group then return true end
    if NS.IsCombatLocked() then return false, "combat" end
    if spec.id == "merchant-rows" then NS.WindowActionSkin.DisableOwner(group.owner) end
    if group.textColors then
        RestoreSummaryHeading(group)
        for description, saved in pairs(group.descriptionLayouts) do
            description:SetPoint("TOP", saved.card, "TOP", saved.x, saved.y)
            description:SetHeight(saved.height)
        end
        for box in pairs(group.lists) do
            Kit.UnregisterRowCallback(box, ScrollBoxListMixin.Event.OnInitializedFrame, group)
        end
        NS.ControlSkin.DisableOwner(group.owner)
        Kit.RestoreTextColors(group.textColors)
    end

    for target in pairs(group.surfaces) do
        if OwnsSurface(target) then
            NS.Surface.SetVisible(target, false)
        end
    end
    NS.Cosmetics.RestoreOwner(group.owner)
    state.groups[spec.id] = nil
    return true
end

local function ApplyGroup(spec, state)
    if not state or not state.active then return false, "disabled" end
    if NS.IsCombatLocked() then return false, "combat" end
    if not CategoryEnabled(spec.category) then
        DisableGroup(state, spec)
        return true, "disabled"
    end

    local root = _G[spec.root]
    if not root then
        return false, NS.Client.IsAddOnLoaded(spec.addon) and "missing" or "waiting"
    end
    -- Each group is its own error boundary: a raising group is reported and
    -- the other groups still apply.
    local finished, applied, reason = Kit.Isolate(groupSkinners[spec.id], root, GroupState(state, spec), state)
    if not finished then return false, "error" end
    return applied, reason
end

local Schedule

-- The pass a combat request runs afterwards, for the owner's state then.
local function ApplyGroupAfterCombat(state, spec)
    local applied, reason = ApplyGroup(spec, state)
    if not applied and reason == "waiting" then Schedule(spec) end
end

local function ApplyGroupOrDefer(spec, state)
    if not state or not state.active then return false, "disabled" end
    if not NS.IsCombatLocked() then return ApplyGroup(spec, state) end
    return Owners.RunOrDefer(state, "apply:" .. spec.id, ApplyGroupAfterCombat, spec)
end

local function ApplyGroupForOwners(spec)
    for _, state in pairs(LegacyWindows.owners) do
        if state.active and CategoryEnabled(spec.category) then
            local applied, reason = ApplyGroupOrDefer(spec, state)
            if not applied and reason == "waiting" then Schedule(spec) end
        end
    end
end

Schedule = function(spec)
    if LegacyWindows.waiting[spec.id] then return true end
    if NS.Client.IsAddOnLoaded(spec.addon) then return false end
    LegacyWindows.waiting[spec.id] = true
    EventUtil.ContinueOnAddOnLoaded(spec.addon, function()
        LegacyWindows.waiting[spec.id] = nil
        ApplyGroupForOwners(spec)
    end)
    return true
end

local function DisableNow(state)
    for index = 1, #groups do
        DisableGroup(state, groups[index])
    end
    Owners.Forget(state)
    return true
end

function LegacyWindows.Apply(owner)
    local state = Owners.State(owner)
    Kit.CancelDeferred(state)
    state.active = true

    local enabled, applied, waiting, queued, failed = 0, 0, 0, 0, 0
    for index = 1, #groups do
        local spec = groups[index]
        if CategoryEnabled(spec.category) then enabled = enabled + 1 end
        local success, reason = ApplyGroupOrDefer(spec, state)
        if success then
            if reason ~= "disabled" then applied = applied + 1 end
        elseif reason == "waiting" and Schedule(spec) then
            waiting = waiting + 1
        elseif reason == "combat" then
            queued = queued + 1
        elseif reason ~= "disabled" then
            failed = failed + 1
        end
    end

    if enabled == 0 then return true, "disabled" end
    if queued > 0 and applied == 0 and waiting == 0 and failed == 0 then
        return false, "combat"
    end
    if failed > 0 and applied == 0 and waiting == 0 and queued == 0 then
        return false, "missing"
    end
    if failed > 0 or queued > 0 or (waiting > 0 and applied > 0) then
        return true, "partial"
    end
    if waiting > 0 then return true, "waiting" end
    return true, "applied"
end

-- In combat the disable runs once afterwards while the owner stays disabled.
function LegacyWindows.Disable(owner)
    local state = LegacyWindows.owners[owner or DEFAULT_OWNER]
    if not state then return true end
    return Owners.DisableOrDefer(state, DisableNow)
end

return LegacyWindows
