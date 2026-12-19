local _, NS = ...

-- Clean-room Retail & Forever skinning for Blizzard_AchievementUI (loaded right
-- after LegacyWindows.lua in TOC order). Verified against Gethe/wow-ui-source
-- upstream/live Blizzard_AchievementUI.{xml,lua}, SharedTooltipTemplates.xml,
-- MenuTemplates.{xml,lua} and InputBoxTemplates.xml.
--
-- Owns only verified decorative chrome, addon-owned surfaces/icons/arrows, and
-- reversible readability text/shadow fixes. Blizzard layout, scripts, data
-- providers and semantic icons/shields remain untouched.
local Shared = NS.LegacyWindowsShared
NS.LegacyWindowsShared = nil

local Field = NS.Safety.Field
local Read = NS.Safety.Read
local Call = NS.Safety.Call
local Kit = NS.AdapterKit
local Fade = Kit.Fade
local Owners = Shared.Owners
local CategoryEnabled = Shared.CategoryEnabled
local Global = Shared.Global
local FadeGlobal = Shared.FadeGlobal
local OwnsSurface = Shared.OwnsSurface
local Attach = Shared.Attach
local StaticResult = Shared.StaticResult

local ACHIEVEMENT_CHROME = {
    "AchievementFrameMetalBorderLeft", "AchievementFrameMetalBorderRight",
    "AchievementFrameMetalBorderBottom", "AchievementFrameMetalBorderTop",
    "AchievementFrameMetalBorderTopLeft", "AchievementFrameMetalBorderTopRight",
    "AchievementFrameMetalBorderBottomLeft", "AchievementFrameMetalBorderBottomRight",
    "AchievementFrameWoodBorderTopLeft", "AchievementFrameWoodBorderTopRight",
    "AchievementFrameWoodBorderBottomLeft", "AchievementFrameWoodBorderBottomRight",
    "AchievementFrameCategoriesBG",
}
local BACKDROP_PIECES = {
    "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge",
}
local HEADER_CHROME = { "Left", "Right", "RightDDLInset" }
local STAT_HEADER_ART = { "Left", "Middle", "Right", "Left2", "Middle2", "Right2" }
local SEARCH_BORDER_ART = {
    "Left", "Middle", "Right", "LeftTex", "MiddleTex", "RightTex", "Background", "Backdrop",
}
local PREVIEW_BORDER_ART = {
    "Background", "BorderAnchor", "BotRightCorner",
    "BottomBorder", "LeftBorder", "RightBorder", "TopBorder",
}
local ACHIEVEMENT_CARD_ART = {
    "Background", "BottomLeftTsunami", "BottomRightTsunami",
    "TopLeftTsunami", "TopRightTsunami", "GuildCornerL", "GuildCornerR",
}
local ACHIEVEMENT_CARD_CONCEAL = { "TitleBar", "Glow", "RewardBackground", "TopTsunami1", "BottomTsunami1" }
local COMPARISON_CARD_ART = { "Background" }
local PROGRESS_BAR_SUFFIXES = { "BorderLeft", "BorderRight", "BorderCenter", "BG" }

-- Inner panes share the root shell's glass/solid fill so translucent looks stay
-- continuous; only their themed border frames each section.
local PANE_SPEC = Kit.SurfaceSpec("panel", 6, 0, false, true, false)
local POPUP_SPEC = Kit.SurfaceSpec("popup", 6, 0, false, true)
local SUMMARY_BAR_SPEC = Kit.SurfaceSpec("input", 3, 0, false, true)
local STAT_HEADER = Kit.SurfaceSpec("card", 3, 1, false, true)
local ACHIEVEMENT_CARD_SPEC = {
    role = "card", activeRole = "navigationActive", activeEdge = true,
    radius = 4, inset = 2, forceEdge = true, interactive = true, allowImplicitProtected = true,
}
local SUMMARY_CARD_SPEC = {
    role = "card", radius = 4, inset = 1, forceEdge = true, interactive = true, allowImplicitProtected = true,
}
local BAR_HOVER_SPEC = {
    role = "button", radius = 3, inset = 0, border = 0,
    fillVisible = false, interactive = true, allowImplicitProtected = true,
}
local CATEGORY_BUTTON_SPEC = {
    role = "navigation", activeRole = "navigationActive", activeEdge = true,
    useControlShape = true, radius = 4, inset = 1, pillHeight = 24,
    listItem = true, regions = { "Background" },
}
local FILTER_DROPDOWN_SPEC = {
    role = "button", activeRole = "buttonPrimary",
    useControlShape = true, pillHeight = 20, inset = -2, regions = { "Background" },
}
local TRACK_CHECK_SPEC = {
    role = "button", useControlShape = true, radius = 3, inset = 1,
    interactive = true, allowImplicitProtected = true,
}
local PREVIEW_ROW_SPEC = {
    role = "card", radius = 3, inset = 1, listItem = true, interactive = true, allowImplicitProtected = true,
}
local ACHIEVEMENT_TAB = {
    role = "navigation", activeRole = "navigationActive", activeEdge = true,
    useControlShape = true, pillHeight = 28, inset = 1,
}

local ARROW_TEXTURE = "Interface\\ChatFrame\\ChatFrameExpandArrow"
local ARROW_ROTATION = -math.pi / 2

local summaryHooked, objectivesHooked, progressiveHooked
local statHooks = {}
local themeListenerRegistered = false
local themeListener = {}
local achievementRowHooks = Kit.WeakSet()
local categoryRowHooks = Kit.WeakSet()
local comparisonRowHooks = Kit.WeakSet()
local statRowHooks = Kit.WeakSet()
local filterArrows = Kit.WeakSet()
local RefreshAchievementRows

local function ForEachActiveGroup(callback, arg1, arg2)
    for _, state in pairs(Owners.owners) do
        local group = state.active and state.groups["achievement-chrome"]
        if group and group.textColors and CategoryEnabled("journal") then
            callback(state, group, arg1, arg2)
        end
    end
end

local function RunOrDeferRows(callback, arg)
    ForEachActiveGroup(function(state, group)
        if NS.IsCombatLocked() then
            Owners.RunOrDefer(state, "achievement-rows", RefreshAchievementRows)
        else
            callback(group, arg)
        end
    end)
end

local function ConcealBackdrop(group, frame)
    if not frame then return end
    Kit.FadeFields(group, frame, BACKDROP_PIECES)
    local nineSlice = Field(frame, "NineSlice")
    if nineSlice then Kit.ConcealNineSlice(group, nineSlice) end
end

local function ApplyReadableShadow(group, fontString)
    if not fontString or not Kit.CanPaint(fontString)
        or not NS.Safety.HasMethod(fontString, "SetShadowOffset") then return end
    if not group.shadows[fontString] then
        local x, y = Kit.ReadValues(fontString.GetShadowOffset, fontString)
        if type(x) == "number" and type(y) == "number" then
            group.shadows[fontString] = { x, y }
        end
    end
    fontString:SetShadowOffset(1, -1)
end

local function ForgetShadow(group, fontString)
    if fontString and group.shadows then group.shadows[fontString] = nil end
end

local function SkinAchievementIcon(group, iconHolder)
    if not iconHolder then return end
    local texture = Field(iconHolder, "texture")
    local frame = Field(iconHolder, "frame")
    if texture and frame then
        Kit.SkinItemIcon(iconHolder, group.owner, texture, frame, true, false)
        Kit.ConcealDecoration(group, frame)
    end
    Kit.ConcealDecoration(group, Field(iconHolder, "bling"))
end

local function PaintFilterArrow(arrow, button)
    if not arrow then return end
    local role = Read(button, "IsEnabled") == false and "disabled" or "blizzardArrow"
    local r, g, b, a = NS.Theme.GetColor(role)
    arrow:SetVertexColor(r, g, b, a or 1)
end

local function AttachFilterArrow(group, filter)
    if not filter or not NS.Safety.CanCreateRegions(filter, not NS.IsCombatLocked()) then return end
    local arrow = filterArrows[filter]
    if not arrow then
        arrow = filter:CreateTexture(nil, "OVERLAY")
        if type(arrow.SetTexture) == "function" then
            arrow:SetTexture(ARROW_TEXTURE)
            arrow:SetSize(12, 12)
            arrow:SetPoint("RIGHT", filter, "RIGHT", -4, 0)
            arrow:SetRotation(ARROW_ROTATION)
        end
        filterArrows[filter] = arrow
    end
    group.filterArrow = arrow
    group.filterButton = filter
    if type(arrow.SetVertexColor) == "function" then PaintFilterArrow(arrow, filter) end
    if type(arrow.Show) == "function" then arrow:Show() end
end

local function OnThemeChanged(_, domain)
    if domain ~= "theme" and domain ~= "color" and domain ~= "profile" then return end
    ForEachActiveGroup(function(_, group)
        Kit.RefreshTextColors(group.textColors)
        if group.filterArrow and type(group.filterArrow.SetVertexColor) == "function" then
            PaintFilterArrow(group.filterArrow, group.filterButton)
        end
    end)
end

local function EnsureThemeListener()
    if themeListenerRegistered then return end
    themeListenerRegistered = true
    NS.Registry.AddListener(themeListener, OnThemeChanged)
end

------------------------------------------------------------------ summary
local function SkinSummaryBar(group, name)
    local bar = Global(name)
    if not bar or not Attach(group, bar, SUMMARY_BAR_SPEC) then return end
    FadeGlobal(group, name .. "Left")
    FadeGlobal(group, name .. "Middle")
    FadeGlobal(group, name .. "Right")
    FadeGlobal(group, name .. "FillBar")
    FadeGlobal(group, name .. "ButtonHighlight")
    local button = Global(name .. "Button")
    if button then Attach(group, button, BAR_HOVER_SPEC) end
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
        if group.surfaces[card] or Attach(group, card, SUMMARY_CARD_SPEC) then
            ConcealBackdrop(group, card)
            Fade(group, Field(card, "Highlight"))
            Fade(group, Field(card, "Background"))
            Kit.ConcealDecoration(group, Field(card, "Glow"))
            -- Blizzard rewrites the title plate alpha when the guild tab changes.
            NS.Cosmetics.HideDecoration(Field(card, "TitleBar"), group.owner)
            SkinAchievementIcon(group, Field(card, "Icon"))
            local description = Field(card, "Description")
            hasVisibleCard = hasVisibleCard or Read(card, "IsShown") == true
            FitSummaryDescription(group, card, description)
            if Field(card, "saturatedStyle") then
                Kit.SetTextColor(group.textColors, description, "text", true)
                ApplyReadableShadow(group, description)
            elseif description then
                -- Blizzard has restored the incomplete card's light text.
                Kit.ForgetTextColor(group.textColors, description)
                ForgetShadow(group, description)
            end
        end
    end
    UpdateSummaryHeading(group, hasVisibleCard)
end

------------------------------------------------------------------ categories
local function SyncCategorySelection(group, row, selected)
    local button = Field(row, "Button")
    if not button or not group.surfaces[button] then return end
    if selected == nil then
        local data = Call(row, "GetElementData")
        selected = Field(data, "selected") == true
    end
    if Kit.CanPaint(button) then NS.Surface.SetActive(button, selected == true) end
end

local function OnCategorySelectionChanged(row, selected)
    ForEachActiveGroup(function(_, group)
        SyncCategorySelection(group, row, selected)
    end)
end

local function SkinCategoryButton(group, row)
    local button = Field(row, "Button")
    if not button then return end
    if not group.surfaces[button] then
        if not Kit.SkinControl(group, button, CATEGORY_BUTTON_SPEC) then return end
    end
    NS.Cosmetics.HideDecoration(Field(button, "Background"), group.owner)
    if not categoryRowHooks[row] then
        categoryRowHooks[row] = true
        Kit.HookFunction(row, "UpdateSelectionState", OnCategorySelectionChanged)
    end
    SyncCategorySelection(group, row)
end

------------------------------------------------------------------ achievements
local function PaintAchievementRowText(group, row)
    local completed = Field(row, "saturatedStyle") ~= nil
    local colors = group.textColors
    Kit.SetTextColor(colors, Field(row, "Label"), completed and "title" or "muted", true)
    local description = Field(row, "Description")
    if completed then
        Kit.SetTextColor(colors, description, "text", true)
        ApplyReadableShadow(group, description)
    elseif description then
        Kit.ForgetTextColor(colors, description)
        ForgetShadow(group, description)
    end
    local hidden = Field(row, "HiddenDescription")
    if hidden then
        Kit.SetTextColor(colors, hidden, completed and "text" or "muted", true)
        ApplyReadableShadow(group, hidden)
    end
    Kit.SetTextColor(colors, Field(row, "Reward"), completed and "accentBright" or "muted", true)
end

local function SyncAchievementRowState(group, row)
    if not group.surfaces[row] then return end
    PaintAchievementRowText(group, row)
    if Kit.CanPaint(row) then
        local selected = Read(row, "IsSelected") == true
        NS.Surface.SetActive(row, selected)
    end
end

local function OnAchievementRowMutated(row)
    ForEachActiveGroup(function(_, group)
        SyncAchievementRowState(group, row)
    end)
end

local function HookAchievementRow(row)
    if achievementRowHooks[row] then return end
    achievementRowHooks[row] = true
    Kit.HookFunction(row, "Saturate", OnAchievementRowMutated)
    Kit.HookFunction(row, "Desaturate", OnAchievementRowMutated)
    Kit.HookFunction(row, "Expand", OnAchievementRowMutated)
    Kit.HookFunction(row, "Collapse", OnAchievementRowMutated)
    Kit.HookFunction(row, "SetSelected", OnAchievementRowMutated)
end

local function SkinTrackedCheck(group, tracked)
    if not tracked or not Attach(group, tracked, TRACK_CHECK_SPEC) then return end
    Fade(group, Call(tracked, "GetNormalTexture"))
    Fade(group, Call(tracked, "GetPushedTexture"))
    Fade(group, Call(tracked, "GetHighlightTexture"))
    NS.Checkmarks.TrackButton(tracked, group.owner)
end

local function SkinAchievementRow(group, row)
    if not row or not (group.surfaces[row] or Attach(group, row, ACHIEVEMENT_CARD_SPEC)) then return end
    ConcealBackdrop(group, row)
    Fade(group, Field(row, "Highlight"))
    Kit.FadeFields(group, row, ACHIEVEMENT_CARD_ART)
    for index = 1, #ACHIEVEMENT_CARD_CONCEAL do
        Kit.ConcealDecoration(group, Field(row, ACHIEVEMENT_CARD_CONCEAL[index]))
    end
    SkinAchievementIcon(group, Field(row, "Icon"))
    NS.Checkmarks.TrackTexture(Field(row, "PlusMinus"), group.owner, "blizzardExpand")
    SkinTrackedCheck(group, Field(row, "Tracked"))
    HookAchievementRow(row)
    SyncAchievementRowState(group, row)
end

------------------------------------------------------------------ objectives
local function SkinObjectiveProgressBar(group, bar)
    if not bar or not Attach(group, bar, SUMMARY_BAR_SPEC) then return end
    local name = Read(bar, "GetName")
    if type(name) == "string" and name ~= "" then
        for index = 1, #PROGRESS_BAR_SUFFIXES do
            FadeGlobal(group, name .. PROGRESS_BAR_SUFFIXES[index])
        end
    end
    NS.Checkmarks.TrackTexture(Call(bar, "GetStatusBarTexture"), group.owner, "accentBright")
end

local function SkinObjectiveEntries(group, objectives)
    if not objectives then return end
    local completed = Field(objectives, "completed") == true
    local criterias = Field(objectives, "criterias")
    if type(criterias) == "table" then
        for index = 1, #criterias do
            local entry = criterias[index]
            local label = Field(entry, "Name")
            if completed and Read(Field(entry, "Check"), "IsShown") == true then
                Kit.SetTextColor(group.textColors, label, "success", true)
                ApplyReadableShadow(group, label)
            elseif label then
                Kit.ForgetTextColor(group.textColors, label)
                ForgetShadow(group, label)
            end
        end
    end
    local metas = Field(objectives, "metas")
    if type(metas) == "table" then
        for index = 1, #metas do
            local meta = metas[index]
            local border = Field(meta, "Border")
            Kit.SkinItemIcon(meta, group.owner, Field(meta, "Icon"), border, true, false)
            Kit.ConcealDecoration(group, border)
            local label = Field(meta, "Label")
            if completed and Read(Field(meta, "Check"), "IsShown") == true then
                Kit.SetTextColor(group.textColors, label, "success", true)
                ApplyReadableShadow(group, label)
            elseif label then
                Kit.ForgetTextColor(group.textColors, label)
                ForgetShadow(group, label)
            end
        end
    end
    local bars = Field(objectives, "progressBars")
    if type(bars) == "table" then
        for index = 1, #bars do SkinObjectiveProgressBar(group, bars[index]) end
    end
end

local function SkinProgressiveMini(group, objectives)
    local minis = Field(objectives, "mini")
    if type(minis) ~= "table" then return end
    for index = 1, #minis do
        local mini = minis[index]
        Kit.SkinItemIcon(mini, group.owner, Field(mini, "Icon"), Field(mini, "Border"), true, false)
    end
end

------------------------------------------------------------------ stats & comparison
local function IsSurfaceRegion(surface, region)
    return surface ~= nil and (region == surface.fill or region == surface.edge
        or region == surface.depth or region == surface.hoverOverlay
        or region == surface.highlight or region == surface.pushed or region == surface.disabled)
end

local function ConcealStatTexture(region, group, surface)
    if not IsSurfaceRegion(surface, region) and Kit.ObjectType(region) == "Texture" then
        Kit.ConcealDecoration(group, region)
    end
end

local SkinStatRow

local function OnStatRowInit(row) RunOrDeferRows(SkinStatRow, row) end

local function RefreshStatBox(group, box)
    local paint = box and group.lists[box]
    if paint then Kit.ForEachRow(box, paint) end
end

local function StatsUpdated()
    RunOrDeferRows(RefreshStatBox, Field(Global("AchievementFrameStats"), "ScrollBox"))
    RunOrDeferRows(RefreshStatBox, Kit.Path(Global("AchievementFrameComparison"), "StatContainer", "ScrollBox"))
end

SkinStatRow = function(group, row)
    local header = Field(row, "isHeader")
    if not NS.Safety.Public(header) then return end
    if group.surfaces[row] and OwnsSurface(row) then
        NS.Surface.SetVisible(row, header == true)
    end
    if header == true and not group.surfaces[row] then
        Attach(group, row, STAT_HEADER)
    end
    for index = 1, #STAT_HEADER_ART do
        Kit.ConcealDecoration(group, Field(row, STAT_HEADER_ART[index]))
    end
    Kit.ConcealDecoration(group, Field(row, "Background"))
    Kit.ForEachRegion(row, ConcealStatTexture, group, NS.Registry.GetSurface(row))
    local title = Field(row, "Title")
    if header == true then
        Kit.SetTextColor(group.textColors, title, "accentBright", true)
    elseif title then
        Kit.ForgetTextColor(group.textColors, title)
    end
    if not statRowHooks[row] then
        statRowHooks[row] = true
        Kit.HookFunction(row, "Init", OnStatRowInit)
    end
end

local function PaintComparisonCardText(group, card)
    local completed = Field(card, "saturatedStyle") ~= nil
    local description = Field(card, "Description")
    if completed then
        Kit.SetTextColor(group.textColors, description, "text", true)
        ApplyReadableShadow(group, description)
    elseif description then
        Kit.ForgetTextColor(group.textColors, description)
        ForgetShadow(group, description)
    end
end

local function OnComparisonCardMutated(card)
    ForEachActiveGroup(function(_, group)
        if group.surfaces[card] then PaintComparisonCardText(group, card) end
    end)
end

local function SkinComparisonCard(group, card)
    if not card or not (group.surfaces[card] or Attach(group, card, SUMMARY_CARD_SPEC)) then return end
    ConcealBackdrop(group, card)
    Kit.FadeFields(group, card, COMPARISON_CARD_ART)
    Kit.ConcealDecoration(group, Field(card, "Glow"))
    NS.Cosmetics.HideDecoration(Field(card, "TitleBar"), group.owner)
    SkinAchievementIcon(group, Field(card, "Icon"))
    if not comparisonRowHooks[card] then
        comparisonRowHooks[card] = true
        Kit.HookFunction(card, "Saturate", OnComparisonCardMutated)
        Kit.HookFunction(card, "Desaturate", OnComparisonCardMutated)
    end
    PaintComparisonCardText(group, card)
end

local function SkinComparisonRow(group, row)
    SkinComparisonCard(group, Field(row, "Player"))
    SkinComparisonCard(group, Field(row, "Friend"))
end

local function SkinComparisonSummaryBar(group, bar)
    if not bar or not Attach(group, bar, SUMMARY_BAR_SPEC) then return end
    Kit.FadeFields(group, bar, { "Left", "Middle", "Right" })
    NS.Checkmarks.TrackTexture(Field(bar, "Bar"), group.owner, "accentBright")
end

local function SkinComparisonSummary(group, comparison)
    local summary = Field(comparison, "Summary")
    if not summary then return end
    local player, friend = Field(summary, "Player"), Field(summary, "Friend")
    if player and Attach(group, player, SUMMARY_CARD_SPEC) then
        ConcealBackdrop(group, player)
        FadeGlobal(group, "AchievementFrameComparisonSummaryPlayerBackground")
        SkinComparisonSummaryBar(group, Field(player, "StatusBar"))
    end
    if friend and Attach(group, friend, SUMMARY_CARD_SPEC) then
        ConcealBackdrop(group, friend)
        FadeGlobal(group, "AchievementFrameComparisonSummaryFriendBackground")
        SkinComparisonSummaryBar(group, Field(friend, "StatusBar"))
    end
end

------------------------------------------------------------------ header & search
local function SkinPreviewButton(group, button)
    if not button or not Attach(group, button, PREVIEW_ROW_SPEC) then return end
    Fade(group, Call(button, "GetNormalTexture"))
    Fade(group, Call(button, "GetPushedTexture"))
    NS.Checkmarks.TrackTexture(Field(button, "SelectedTexture"), group.owner, "accent")
    local icon, frame = Field(button, "Icon"), Field(button, "IconFrame")
    if icon and frame then Kit.SkinItemIcon(button, group.owner, icon, frame, true, false) end
    Kit.SetTextColor(group.textColors, Field(button, "Name"), "title")
    Kit.SetTextColor(group.textColors, Field(button, "Text"), "accentBright")
end

local function SkinSearchResultRow(group, row)
    if not row or not (group.surfaces[row] or Attach(group, row, PREVIEW_ROW_SPEC)) then return end
    Fade(group, Call(row, "GetNormalTexture"))
    Fade(group, Call(row, "GetPushedTexture"))
    NS.Checkmarks.TrackTexture(Call(row, "GetHighlightTexture"), group.owner, "accent")
    local icon, frame = Field(row, "Icon"), Field(row, "IconFrame")
    if icon and frame then Kit.SkinItemIcon(row, group.owner, icon, frame, true, false) end
    Kit.SetTextColor(group.textColors, Field(row, "Name"), "title")
    Kit.SetTextColor(group.textColors, Field(row, "Path"), "muted")
    Kit.SetTextColor(group.textColors, Field(row, "ResultType"), "accentBright")
end

local function SkinHeaderControls(root, group)
    local filters = Kit.Path(root, "HeaderDetails", "Filters")
    local filter = Field(filters, "FilterDropdown")
    if filter and Kit.SkinControl(group, filter, FILTER_DROPDOWN_SPEC) then
        NS.Cosmetics.HideDecoration(Field(filter, "Background"), group.owner)
        AttachFilterArrow(group, filter)
    end
    local searchBox = Field(filters, "SearchBox")
    if searchBox then
        Kit.SkinSearchBox(group, searchBox)
        if NS.Safety.CanCreateRegions(searchBox, not NS.IsCombatLocked()) then
            for index = 1, #SEARCH_BORDER_ART do
                NS.Cosmetics.HideDecoration(Field(searchBox, SEARCH_BORDER_ART[index]), group.owner)
            end
        end
        local preview = Field(searchBox, "SearchPreviewContainer")
        if preview and Attach(group, preview, POPUP_SPEC) then
            Kit.FadeFields(group, preview, PREVIEW_BORDER_ART)
            for index = 1, 5 do SkinPreviewButton(group, Field(preview, "SearchPreview" .. index)) end
            SkinPreviewButton(group, Field(preview, "ShowAllSearchResults"))
        end
    end
    local results = Field(root, "SearchResults")
    if results then Attach(group, results, POPUP_SPEC) end
end

------------------------------------------------------------------ lifecycle
RefreshAchievementRows = function(state)
    local group = state.groups["achievement-chrome"]
    if not group or not CategoryEnabled("journal") then return end
    for box, paint in pairs(group.lists) do Kit.ForEachRow(box, paint) end
    SkinSummaryCards(group)
    SkinObjectiveEntries(group, Global("AchievementFrameAchievementsObjectives"))
    SkinProgressiveMini(group, Global("AchievementFrameAchievementsObjectives"))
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

local function SummaryUpdated() RunOrDeferRows(SkinSummaryCards) end
local function ObjectivesDisplayed(objectives) RunOrDeferRows(SkinObjectiveEntries, objectives) end
local function ProgressiveDisplayed(objectives) RunOrDeferRows(SkinProgressiveMini, objectives) end

local function FadeGoldBorders(group, ...)
    local gold = Global("ACHIEVEMENT_GOLD_BORDER_COLOR")
    for index = 1, select("#", ...) do
        local child = select(index, ...)
        local color = NS.Safety.Public(child) and not NS.Safety.IsForbidden(child) and Field(child, "backdropBorderColor")
        if NS.Safety.Public(color) and color and color == gold then
            ConcealBackdrop(group, child)
        end
    end
end

local function SkinPane(group, pane)
    if not pane then return end
    if Kit.CanPaint(pane) and NS.Safety.HasMethod(pane, "GetChildren") then
        FadeGoldBorders(group, pane:GetChildren())
    end
    Attach(group, pane, PANE_SPEC)
end

local function RefreshHeaderControls(state, root)
    local group = state.groups["achievement-chrome"]
    if group and CategoryEnabled("journal") then SkinHeaderControls(root, group) end
end

local function DeferredHeaderControls(root, group)
    if not group.state or not group.state.active or not CategoryEnabled("journal") then return end
    if NS.IsCombatLocked() then
        Owners.RunOrDefer(group.state, "achievement-header", RefreshHeaderControls, root)
        return
    end
    SkinHeaderControls(root, group)
end

local function SkinRetailAchievements(root, group, state)
    local summary = Global("AchievementFrameSummary")
    local achievements = Global("AchievementFrameAchievements")
    local stats = Global("AchievementFrameStats")
    local comparison = Global("AchievementFrameComparison")
    Fade(group, Field(root, "Background"))
    Fade(group, Field(root, "Center"))
    FadeGlobal(group, "AchievementFrameWaterMark")
    local categories = Field(root, "Categories")
    ConcealBackdrop(group, categories)
    if categories then Attach(group, categories, PANE_SPEC) end
    SkinPane(group, summary)
    SkinPane(group, achievements)
    SkinPane(group, stats)
    SkinPane(group, comparison)
    FadeGlobal(group, "AchievementFrameComparisonHeaderBG")
    Fade(group, Field(comparison, "Watermark"))
    SkinComparisonSummary(group, comparison)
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
        group.shadows = Kit.WeakSet()
        group.lists = {}
    end
    EnsureThemeListener()
    -- The three XML tabs already exist while the first catalog pass waits for OnShow.
    for index = 1, 3 do
        local tab = Field(root, "Tab" .. index)
        if tab and not NS.ControlSkin.IsApplied(tab) then
            Kit.SkinControl(group, tab, ACHIEVEMENT_TAB, "ApplyPanelTab")
        end
    end
    SkinHeaderControls(root, group)
    -- Re-assert header controls after GenericWindows' OnShow pass (priority 0).
    Kit.DeferHidden(root, group, DeferredHeaderControls, root, group, nil, 10)
    WatchAchievementList(group, Kit.Path(categories, "ScrollBox"), SkinCategoryButton)
    WatchAchievementList(group, Field(achievements, "ScrollBox"), SkinAchievementRow)
    WatchAchievementList(group, Field(stats, "ScrollBox"), SkinStatRow)
    WatchAchievementList(group, Kit.Path(comparison, "AchievementContainer", "ScrollBox"), SkinComparisonRow)
    WatchAchievementList(group, Kit.Path(comparison, "StatContainer", "ScrollBox"), SkinStatRow)
    WatchAchievementList(group, Kit.Path(root, "SearchResults", "ScrollBox"), SkinSearchResultRow)
    if not summaryHooked then
        summaryHooked = Kit.HookGlobal("AchievementFrameSummary_UpdateAchievements", SummaryUpdated)
    end
    if not objectivesHooked then
        objectivesHooked = Kit.HookGlobal("AchievementObjectives_DisplayCriteria", ObjectivesDisplayed)
    end
    if not progressiveHooked then
        progressiveHooked = Kit.HookGlobal("AchievementObjectives_DisplayProgressiveAchievement", ProgressiveDisplayed)
    end
    if not statHooks.stats then
        statHooks.stats = Kit.HookGlobal("AchievementFrameStats_UpdateDataProvider", StatsUpdated)
    end
    if not statHooks.compStats then
        statHooks.compStats = Kit.HookGlobal("AchievementFrameComparison_UpdateStatsDataProvider", StatsUpdated)
    end
    if not statHooks.statMixin then
        statHooks.statMixin = Kit.HookFunction(Global("AchievementStatTemplateMixin"), "Init", OnStatRowInit)
    end
    if not statHooks.compMixin then
        statHooks.compMixin = Kit.HookFunction(Global("AchivementComparisonStatMixin"), "Init", OnStatRowInit)
    end
    RefreshAchievementRows(state)
end

local function SkinAchievements(root, group, state)
    local found = 0
    for index = 1, #ACHIEVEMENT_CHROME do
        if FadeGlobal(group, ACHIEVEMENT_CHROME[index]) then found = found + 1 end
    end

    Kit.FadeFields(group, Field(root, "Header") or Global("AchievementFrameHeader"), HEADER_CHROME)
    ConcealBackdrop(group, root)
    Fade(group, Kit.Path(root, "HeaderDetails", "TopTileStreaks"))

    -- These exact frames contain only their structural material textures as
    -- direct Texture regions. FontStrings and every child card/control remain
    -- untouched; the generic catalog continues to own the root Glass shell.
    Kit.FadeTextures(group, Global("AchievementFrameAchievements"))
    Fade(group, Field(Global("AchievementFrameSummary"), "Background"))
    Kit.FadeTextures(group, Global("AchievementFrameStatsBG"))
    FadeGlobal(group, "AchievementFrameComparisonBackground")
    Fade(group, Field(Global("AchievementFrameComparison"), "Dark"))
    Kit.FadeTextures(group, Field(root, "SearchResults"))

    if not NS.Client.isForever then SkinRetailAchievements(root, group, state) end
    return StaticResult(found, #ACHIEVEMENT_CHROME)
end

local function CleanupAchievements(group)
    Kit.CancelHidden(group)
    if group.filterArrow and type(group.filterArrow.Hide) == "function" then
        group.filterArrow:Hide()
    end
    group.filterArrow, group.filterButton = nil, nil
    if not group.textColors then return end
    RestoreSummaryHeading(group)
    for description, saved in pairs(group.descriptionLayouts) do
        description:SetPoint("TOP", saved.card, "TOP", saved.x, saved.y)
        description:SetHeight(saved.height)
    end
    for fontString, saved in pairs(group.shadows) do
        if Kit.CanPaint(fontString) then fontString:SetShadowOffset(saved[1], saved[2]) end
    end
    for box in pairs(group.lists) do
        Kit.UnregisterRowCallback(box, ScrollBoxListMixin.Event.OnInitializedFrame, group)
    end
    NS.IconSkin.DisableOwner(group.owner)
    NS.ControlSkin.DisableOwner(group.owner)
    NS.Checkmarks.UntrackOwner(group.owner)
    Kit.RestoreTextColors(group.textColors)
end

Shared.groupSkinners["achievement-chrome"] = SkinAchievements
Shared.groupCleaners["achievement-chrome"] = CleanupAchievements
