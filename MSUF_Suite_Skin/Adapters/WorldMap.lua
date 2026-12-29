local _, NS = ...

-- Purpose-built World Map and Quest Log chrome. The implementation is based
-- on Gethe/wow-ui-source upstream/live 31c7f7b9c:
--
--   Blizzard_WorldMap/Blizzard_WorldMap.xml and .lua
--   Blizzard_WorldMap/Blizzard_WorldMapTemplates.xml and .lua
--   Blizzard_MapCanvas/Blizzard_MapCanvas.xml and .lua
--   Blizzard_UIPanels_Game/Mainline/QuestMapFrame.xml
--   Blizzard_FrameXML/Mainline/NavigationBar.xml and .lua
--
-- Map tiles, pins, exploration overlays, quest icons and other semantic map
-- content are intentionally never recolored or hidden. Only exact chrome,
-- navigation controls and quest-panel materials are replaced.

local WorldMapSkin = {
    overlayLimit = 32,
    navButtonLimit = 16,
}
NS.WorldMapSkin = WorldMapSkin

local Safety = NS.Safety
local Field = Safety.Field
local Kit = NS.AdapterKit
local Fade = Kit.Fade
local FadeFields = Kit.FadeFields
local Attach = Kit.Reconcile
local SkinControl = Kit.SkinControl

local SHOW_CALLBACK = "WorldMapOnShow"
local DISPLAY_MODE_CALLBACK = "QuestLog.SetDisplayMode"

local frameStates = setmetatable({}, { __mode = "k" })
local activeFrames = setmetatable({}, { __mode = "k" })
local callbacksRegistered = false
local questLogUpdateHooked = false
local completedMapOpens = setmetatable({}, { __mode = "k" })
local observedMapHides = setmetatable({}, { __mode = "k" })
local readinessOwner = {}

local function ObserveMapHide(frame)
    if observedMapHides[frame] then return end
    observedMapHides[frame] = true
    Safety.HookScript(frame, "OnHide", function()
        completedMapOpens[frame] = nil
        local state = frameStates[frame]
        if state then
            -- False marks an observed hide. A late attach can have unknown readiness.
            state.questMapReady, state.questReadyQueued = false, nil
            state.questOpenEpoch = (state.questOpenEpoch or 0) + 1
        end
    end)
end

local function MarkMapReady(frame)
    if not Safety.Public(frame) or Safety.Read(frame, "IsShown") ~= true then return end
    ObserveMapHide(frame)
    completedMapOpens[frame] = true
    local state = frameStates[frame]
    if state then state.questMapReady = true end
end

local function AdoptCompletedMapOpen(frame, state)
    if state.questMapReady or state.questReadyQueued ~= nil or Safety.Read(frame, "IsShown") ~= true then return end
    local epoch = state.questOpenEpoch or 0
    state.questReadyQueued = epoch
    -- A LoD skin can first load while the map is already open. A real native
    -- timer, rather than the render queue, guarantees the opening stack ended.
    C_Timer.After(0, function()
        if state.questReadyQueued ~= epoch then return end
        state.questReadyQueued = nil
        if frameStates[frame] ~= state or not state.active or (state.questOpenEpoch or 0) ~= epoch
            or Safety.Read(frame, "IsShown") ~= true then return end
        MarkMapReady(frame)
        if state.questFolds then NS.Registry.QueueJob(state.questFolds.reapply) end
    end)
end

-- Record completion even while the skin is disabled or combat blocks paint.
-- This observer changes only our external readiness state, never map data.
EventRegistry:RegisterCallback(SHOW_CALLBACK, function() MarkMapReady(Field(_G, "WorldMapFrame")) end, readinessOwner)

local SHELL_SPEC = { role = "shell", radius = 8, inset = 0 }
local TITLE_SPEC = { role = "navigation", backgroundSurface = true, radius = 6, inset = 0 }
local NAV_BAR_SPEC = { role = "navigation", backgroundSurface = true, radius = 6, inset = 0 }
local TAB_SPEC = { role = "navigation", radius = 6, inset = 2 }
local ACTIVE_TAB_SPEC = { role = "navigationActive", radius = 6, inset = 2 }
-- QuestMapFrame sits at HIGH strata over the WorldMap shell. Suppress its
-- fill under Glass compositing to avoid compounding, while keeping a solid
-- panel backing behind Quests, Details, Events and MapLegend when solid.
local QUEST_LOG_SPEC = { role = "panel", radius = 8, inset = 0, keepGlassFill = false }
local QUEST_PANEL_SPEC = { role = "panel", radius = 6, inset = 0, fillVisible = false }
local STORY_SPEC = { role = "card", radius = 4, inset = 1, listItem = true }
local REWARDS_SPEC = { role = "card", radius = 4, inset = 0 }

local WINDOW_BUTTON_SPEC = { role = "button", radius = 4, inset = 2 }
local function NavButtonSpec(active)
    return NS.ControlSkin.MarkFixedButtonSpec({
        active = active,
        role = "navigation",
        activeRole = "navigationActive",
        radius = 6,
        pillHeight = 24,
        inset = 1,
        regions = { "selected" },
    }, true)
end
local NAV_BUTTON_SPEC, ACTIVE_NAV_BUTTON_SPEC = NavButtonSpec(false), NavButtonSpec(true)
-- Keep the material on identical breadcrumb slots. The control owner still
-- checks each current button, state texture, native label and selected slice.
local MENU_ARROW_SPEC = NS.ControlSkin.MarkFixedButtonSpec({ role = "button", radius = 4, pillHeight = 20, inset = 4 }, true)
local OVERFLOW_SPEC = { role = "button", radius = 4, inset = 3 }
local OVERLAY_SPEC = {
    role = "button",
    radius = 6,
    pillHeight = 24,
    inset = 2,
    regions = { "Background", "Border" },
}
local SIDE_TOGGLE_SPEC = { role = "button", radius = 6, inset = 2 }
local QUEST_SEARCH_SPEC = {
    role = "input", radius = 6, inset = 0, pillHeight = 28,
    useControlShape = true, allowImplicitProtected = true,
}
local QUEST_COUNT_ART = { "Left", "Middle", "Right" }
local QUEST_HOVER_MATERIAL = { opacity = "control" }
local questHovers = Kit.WeakSet()
local hoverListening = false

-- Native QuestMapLogTitleButton_OnEnter owns the tooltip, map pin highlight
-- and difficulty colors. Add only a soft full-row plate beneath that content;
-- never replace the native scripts or read quest data into a second tooltip.
local function PaintQuestHover(row)
    local record = questHovers[row]
    if not record then return end
    if not Safety.CanDecorate(row, true) then
        if NS.IsCombatLocked() then NS.CombatGate.RunOrDefer(record.key, record.repaint) end
        return
    end
    local theme = NS.DB.theme
    if theme.hoverStyle == "off" then
        if record.suppressed then NS.Cosmetics.Restore(record.highlight, record.state.owner) end
        record.suppressed = false
    elseif record.state.active and not record.suppressed then
        Fade(record.state, record.highlight)
        record.suppressed = true
    end
    local visible = record.state.active and theme.hoverStyle ~= "off"
        and Safety.Read(row, "IsVisible") == true
        -- Native OnLeave hides this even while IsMouseOver still reports true.
        -- The same texture also carries Blizzard's map-pin callout state.
        and Safety.Read(record.highlight, "IsShown") == true
    if visible then
        local r, g, b, a = NS.Theme.GetColor("hover")
        local opacity = NS.Theme.GetMaterialOpacity(QUEST_HOVER_MATERIAL)
        record.fill:SetColorTexture(r, g, b, a * 0.22 * (theme.hoverIntensity or 1) * opacity)
    end
    visible = visible == true
    if visible ~= record.visible then
        record.fill:SetShown(visible)
        record.visible = visible
    end
end

local function RefreshQuestHovers()
    for row in pairs(questHovers) do PaintQuestHover(row) end
end

local function OnQuestRowVisibilityChanged(row)
    local record = questHovers[row]
    if record and record.enabled then NS.Registry.QueueJob(record.repaint) end
end

-- Closing the map hides every pooled row. Only a plate that was actually
-- shown needs to follow the hide, including Blizzard's map-pin highlight.
local function OnQuestRowHidden(row)
    local record = questHovers[row]
    if not record or not record.enabled or not record.visible then return end
    if NS.Client.isForever then NS.Registry.QueueJob(record.repaint)
    else PaintQuestHover(row) end
end

local function OnQuestHoverTheme(_, domain)
    if domain == "color" or domain == "theme" or domain == "profile" or domain == "appearance" then
        RefreshQuestHovers()
    end
end

local function EnsureQuestHover(row, state)
    local record = questHovers[row]
    if record and record.state == state and record.enabled then
        PaintQuestHover(row)
        return
    end
    local highlight = Field(row, "HighlightTexture")
    if not highlight or not Safety.CanDecorate(row, true) then return end
    if not record then
        local fill = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        fill:SetAllPoints(row)
        fill:Hide()
        record = { fill = fill, highlight = highlight, visible = false, key = "world-map-quest-hover:" .. tostring(row) }
        record.repaint = function() PaintQuestHover(row) end
        questHovers[row] = record
        row:HookScript("OnEnter", PaintQuestHover)
        row:HookScript("OnLeave", PaintQuestHover)
        -- Native pool resets can show or hide rows during the map open stack.
        local onVisibility = NS.Client.isForever and OnQuestRowVisibilityChanged or PaintQuestHover
        Safety.HookScript(row, "OnHide", OnQuestRowHidden)
        Safety.HookScript(row, "OnShow", onVisibility)
    end
    record.state = state
    record.enabled = true
    -- Blizzard shows this yellow glow explicitly, independently of the
    -- button's GetHighlightTexture. Restore it with the adapter's owner.
    Fade(state, highlight)
    record.suppressed = true
    PaintQuestHover(row)
    if not hoverListening then
        NS.Registry.AddListener(WorldMapSkin, OnQuestHoverTheme)
        hoverListening = true
    end
end

local function SkinQuestSearch(state, scroll)
    local search = Field(scroll, "SearchBox")
    if search then NS.ControlSkin.ApplySearchBox(search, state.owner, QUEST_SEARCH_SPEC) end
    SkinControl(state, Field(scroll, "SettingsDropdown"), OVERFLOW_SPEC)
    local count = Field(_G, "QuestLogCount")
    if count and Safety.Read(count, "GetParent") == scroll then FadeFields(state, count, QUEST_COUNT_ART) end
end

local QUEST_LOG_MODE = {
    role = "panel",
    rootSurface = false,
    childSurfaces = false,
    maxDepth = 6,
    maxNodes = 420,
    allowImplicitProtected = true,
}

-- Quest log rows come from QuestScrollFrame's pools, which only
-- QuestLogQuests_Update fills (Blizzard_UIPanels_Game QuestMapFrame.lua,
-- Retail and Forever). The rows sit four levels below the quest log, so a
-- row keeps QUEST_LOG_MODE's depth with two levels of its own.
local QUEST_ROW_POOLS = {
    "titleFramePool", "objectiveFramePool", "headerFramePool",
    "campaignHeaderFramePool", "campaignHeaderMinimalFramePool",
    "covenantCallingsHeaderFramePool",
}
local QUEST_ROW_LIMIT = 256
local QUEST_ROW_MODE = {
    role = "panel",
    rootSurface = false,
    childSurfaces = false,
    maxDepth = 2,
    maxNodes = 60,
    allowImplicitProtected = true,
}

local BORDER_FRAME_ART = { "Border", "TopDetail", "Shadow" }
local QUEST_TABS = { "QuestsTab", "EventsTab", "MapLegendTab" }
local NAV_BAR_INSET_BORDERS = {
    "InsetBorderBottomLeft", "InsetBorderBottomRight", "InsetBorderBottom",
    "InsetBorderLeft", "InsetBorderRight",
}
local WINDOW_BORDER_ART = { "Bg", "TopTileStreaks", "InsetBorderTop", "Underlay" }
local QUEST_TAB_ART = { "Background", "SelectedTexture" }
local SCROLL_ART = { "Background", "Edge" }
local STORY_ART = { "Background", "Divider" }
local DETAILS_ART = { "Bg", "SealMaterialBG" }
local REWARDS_ART = { "Background", "Bottom", "Top" }
local CAMPAIGN_SCROLL_ART = { "TopShadow", "BottomShadow" }
local EVENTS_SCROLL_ART = { "Background" }

-- NavigationBar.xml uses dedicated breadcrumb templates, never action
-- buttons. Reconcile bindings and native slices on each reuse. A different
-- button, selection, owner, generation or failed repair takes the full pass.
local function NavControl(state, button, spec)
    if not Safety.Public(button) or not button then return end
    if NS.ControlSkin.IsWarm(button, state.owner, spec) and NS.ControlSkin.RepairBindings(button) then return end
    SkinControl(state, button, spec)
end

local function SkinNavButton(state, button, active)
    NavControl(state, button, active and ACTIVE_NAV_BUTTON_SPEC or NAV_BUTTON_SPEC)
    -- NavButtonTemplate's tiled normal texture is anonymous and otherwise
    -- remains above the replacement material. Arrow and menu glyph textures
    -- are separate and remain semantic.
    Fade(state, Safety.Call(button, "GetNormalTexture"))
    NavControl(state, Field(button, "MenuArrowButton"), MENU_ARROW_SPEC)
end

local function SkinNavBar(state, navBar)
    if not Safety.Public(navBar) or not navBar or Safety.IsForbidden(navBar) then return end

    Attach(state, navBar, NAV_BAR_SPEC)
    Kit.FadeNativeTextures(state, navBar)
    Kit.FadeNativeTextures(state, Field(navBar, "overlay"))
    FadeFields(state, navBar, NAV_BAR_INSET_BORDERS)

    local list = Field(navBar, "navList")
    if Safety.Public(list) and type(list) == "table" then
        for index = 1, math.min(#list, WorldMapSkin.navButtonLimit) do
            local button = list[index]
            if Safety.Public(button) and button then SkinNavButton(state, button, index == #list) end
        end
    end

    local overflow = Field(navBar, "overflow")
    if Safety.Public(overflow) and not overflow then overflow = Field(navBar, "overflowButton") end
    -- NavBarTemplate embeds the overflow glyph in its normal and pushed textures.
    if Safety.Public(overflow) and overflow then Attach(state, overflow, OVERFLOW_SPEC) end
end

local function SkinOverlayControls(state, frame)
    local overlays = Field(frame, "overlayFrames")
    if type(overlays) == "table" then
        local navBar = Field(frame, "NavBar")
        for index = 1, math.min(#overlays, WorldMapSkin.overlayLimit) do
            local control = overlays[index]
            local objectType = control ~= navBar and Kit.ObjectType(control)
            if objectType == "Button" or objectType == "DropdownButton" then
                SkinControl(state, control, OVERLAY_SPEC)
            end
        end
    end

    local sideToggle = Field(frame, "SidePanelToggle")
    if sideToggle then
        SkinControl(state, Field(sideToggle, "OpenButton"), SIDE_TOGGLE_SPEC)
        SkinControl(state, Field(sideToggle, "CloseButton"), SIDE_TOGGLE_SPEC)
    end
end

local QUEST_TABS_JOB = "world-map-quest-tabs"
local TABS_DIRTY, TABS_QUEUED = 1, 2

local function ClearPendingTabs(state)
    local queued = state.questTabsPending == TABS_QUEUED
    state.questTabsPending = nil
    if not queued then return end
    for _, other in pairs(activeFrames) do
        if other.questTabsPending == TABS_QUEUED then return end
    end
    NS.CombatGate.Cancel(QUEST_TABS_JOB)
end

local function SkinQuestTabs(state, questLog)
    if state.questTabsPending then ClearPendingTabs(state) end
    local displayMode = Field(questLog, "displayMode")
    for index = 1, #QUEST_TABS do
        local tab = Field(questLog, QUEST_TABS[index])
        if tab then
            local active = displayMode ~= nil and Field(tab, "displayMode") == displayMode
            Attach(state, tab, active and ACTIVE_TAB_SPEC or TAB_SPEC)
            FadeFields(state, tab, QUEST_TAB_ART)
        end
    end
end

-- Row visitors: callback(row, state, generation) for Kit.ForEachActive.
-- questRows maps each pooled row to the skin generation of its node pass.
-- Only rows within the quest log pass's depth took that pass; the caller
-- skips marking when its node limit cut the pass short.
local function MarkQuestRow(row, state, generation)
    EnsureQuestHover(row, state)
    NS.WorldMapQuests.PaintRow(row, state)
    if Kit.IsDescendantOf(row, state.questLog, QUEST_LOG_MODE.maxDepth) then
        state.questRows[row] = generation
    end
end

-- QuestLogQuests_Update repaints every reused title in Blizzard's quest
-- colors, so a row with its pass only has its gold text tracked again.
local function SkinQuestRow(row, state, generation, skipColumns)
    EnsureQuestHover(row, state)
    if not skipColumns then NS.WorldMapQuests.PaintRow(row, state) end
    if state.questRows[row] == generation then
        NS.GenericWindows.RefreshDescendant(row, state.owner, QUEST_ROW_MODE)
        return
    end
    local applied, complete = NS.GenericWindows.ApplyDescendant(row, state.owner, QUEST_ROW_MODE)
    if applied and complete then state.questRows[row] = generation end
end

-- WorldMapQuests already refreshes Compact columns on PLAYER_REGEN_ENABLED.
local function ReplayQuestRow(row, state, generation)
    SkinQuestRow(row, state, generation, true)
end

-- Bounded and allocation-free: Blizzard's pools enumerate their active rows.
local function VisitQuestRows(state, questLog, visit)
    local scroll = Field(Field(questLog, "QuestsFrame"), "ScrollFrame")
    if not scroll then return end
    local generation = Kit.SkinGeneration()
    local budget = QUEST_ROW_LIMIT
    for index = 1, #QUEST_ROW_POOLS do
        if budget <= 0 then return end
        budget = budget - Kit.ForEachActive(Field(scroll, QUEST_ROW_POOLS[index]), budget,
            visit, state, generation)
    end
end

local function SkinQuestLog(state, questLog)
    if not questLog then return end

    local applied, _, metrics = NS.GenericWindows.ApplyFrame(questLog, state.owner, QUEST_LOG_MODE)
    if applied and metrics and not metrics.nodeLimited then
        state.questLog = questLog
        VisitQuestRows(state, questLog, MarkQuestRow)
    end
    Attach(state, questLog, QUEST_LOG_SPEC)
    Fade(state, Field(questLog, "VerticalSeparator"))
    SkinQuestTabs(state, questLog)

    local quests = Field(questLog, "QuestsFrame")
    local scroll = Field(quests, "ScrollFrame")
    SkinQuestSearch(state, scroll)
    local details = Field(quests, "DetailsFrame")
    local campaign = Field(quests, "CampaignOverview")
    local story = Kit.Path(scroll, "Contents", "StoryHeader")
    local rewards = Kit.Path(details, "RewardsFrameContainer", "RewardsFrame")
    local events = Field(questLog, "EventsFrame")
    local legend = Field(questLog, "MapLegend")

    Attach(state, quests, QUEST_PANEL_SPEC)
    Attach(state, details, QUEST_PANEL_SPEC)
    Attach(state, events, QUEST_PANEL_SPEC)
    Attach(state, legend, QUEST_PANEL_SPEC)
    Attach(state, story, STORY_SPEC)
    Attach(state, rewards, REWARDS_SPEC)

    FadeFields(state, scroll, SCROLL_ART)
    FadeFields(state, Field(scroll, "BorderFrame"), BORDER_FRAME_ART)
    FadeFields(state, story, STORY_ART)
    FadeFields(state, details, DETAILS_ART)
    FadeFields(state, Field(details, "BorderFrame"), BORDER_FRAME_ART)
    Kit.FadeNativeTextures(state, Field(details, "BackFrame"))
    FadeFields(state, rewards, REWARDS_ART)
    Fade(state, Field(campaign, "BG"))
    FadeFields(state, Field(campaign, "BorderFrame"), BORDER_FRAME_ART)
    FadeFields(state, Field(campaign, "ScrollFrame"), CAMPAIGN_SCROLL_ART)
    FadeFields(state, Field(events, "ScrollBox"), EVENTS_SCROLL_ART)
    FadeFields(state, Field(events, "BorderFrame"), BORDER_FRAME_ART)
    Kit.FadeNativeTextures(state, events)
    FadeFields(state, Field(legend, "ScrollFrame"), SCROLL_ART)
    FadeFields(state, Field(legend, "BorderFrame"), BORDER_FRAME_ART)
    Fade(state, Kit.Path(questLog, "QuestSessionManagement", "BG"))
end

local function SkinFrame(frame, state)
    if not frame or NS.IsCombatLocked() then return false, "combat" end
    if not Safety.CanDecorate(frame, true) then return false, "protected-frame" end
    if not Attach(state, frame, SHELL_SPEC) then return false, "shell-failed" end
    Attach(state, Field(frame, "TitleCanvasSpacerFrame"), TITLE_SPEC)

    local border = Field(frame, "BorderFrame")
    FadeFields(state, border, WINDOW_BORDER_ART)
    Kit.FadeNineSlice(state, Field(border, "NineSlice"))

    SkinControl(state, Field(border, "CloseButton"), WINDOW_BUTTON_SPEC)
    local maxMin = Field(border, "MaximizeMinimizeFrame")
    SkinControl(state, Field(maxMin, "MaximizeButton"), WINDOW_BUTTON_SPEC)
    SkinControl(state, Field(maxMin, "MinimizeButton"), WINDOW_BUTTON_SPEC)

    SkinNavBar(state, Field(frame, "NavBar"))
    SkinOverlayControls(state, frame)
    SkinQuestLog(state, Field(frame, "QuestLog"))
    state.generation = Kit.SkinGeneration()
    return true
end

local questRowsQueued, combatReplay = false, false

-- Blizzard can refill the pools while the map is closed. The map-open
-- callback also requests this pass to catch up on rows skipped while hidden.
local function OnQuestLogUpdated()
    local visit = combatReplay and ReplayQuestRow or SkinQuestRow
    questRowsQueued, combatReplay = false, false
    for frame, state in pairs(activeFrames) do
        if state.active and state.generation ~= nil and Safety.Read(frame, "IsVisible") == true then
            VisitQuestRows(state, Field(frame, "QuestLog"), visit)
        end
    end
end

-- The combat layout handles columns and folds. The registry holds the row
-- skin until unlock and coalesces it with any pre-combat pass.
local function QueueQuestRows(combatLayout)
    combatReplay = combatLayout
    for frame, state in pairs(activeFrames) do
        if state.questMapReady ~= false then
            if combatLayout then
                NS.WorldMapQuests.QueueCombatRefresh()
                combatLayout = false
            end
            if questRowsQueued then return end
            if state.generation ~= nil and Safety.Read(frame, "IsVisible") == true then
                questRowsQueued = true
                NS.Registry.QueueJob(OnQuestLogUpdated)
                return
            end
        end
    end
end

-- A hidden or unreadable map still needs paint, but its job has been consumed.
local function ReplayQuestTabs()
    local locked = NS.IsCombatLocked()
    for frame, state in pairs(activeFrames) do
        if state.questTabsPending == TABS_QUEUED then
            if not locked and Safety.Read(frame, "IsVisible") == true then
                state.questTabsPending = nil
                SkinQuestTabs(state, Field(frame, "QuestLog"))
            else
                state.questTabsPending = TABS_DIRTY
            end
        end
    end
end

local function QueueQuestTabs(state)
    state.questTabsPending = TABS_QUEUED
    NS.CombatGate.RunOrDefer(QUEST_TABS_JOB, ReplayQuestTabs)
end

local function PaintNavBars()
    for frame, state in pairs(activeFrames) do
        if state.generation ~= nil and Safety.Read(frame, "IsVisible") == true then
            SkinNavBar(state, Field(frame, "NavBar"))
        end
    end
end

-- Every map change frees the breadcrumbs and takes them back in reverse, or
-- creates new ones. While the map is closed or opening, OnWorldMapShown follows.
local function OnNavBarRefreshed(state)
    if not state.active or state.questMapReady == false then return end
    if NS.Client.isForever or NS.IsCombatLocked() then NS.Registry.QueueJob(PaintNavBars)
    else PaintNavBars() end
end

-- WorldMapMixin:OnShow sets the player's map first, which can rebuild the
-- navigation bar. The rest of the window keeps what this skin generation
-- applied: the quest log's display-mode callback covers its panels, and
-- QuestLogQuests_Update its pooled rows.
function WorldMapSkin:OnWorldMapShown()
    for frame in pairs(activeFrames) do MarkMapReady(frame) end
    if NS.IsCombatLocked() then
        for _, state in pairs(activeFrames) do
            if state.questTabsPending == TABS_DIRTY then QueueQuestTabs(state) end
        end
        NS.Registry.QueueJob(PaintNavBars)
        return QueueQuestRows(true)
    end
    for frame, state in pairs(activeFrames) do
        if state.active then
            if state.generation == Kit.SkinGeneration() then
                if state.questTabsPending and Safety.Read(frame, "IsVisible") == true then
                    SkinQuestTabs(state, Field(frame, "QuestLog"))
                end
                SkinNavBar(state, Field(frame, "NavBar"))
                combatReplay = false
                NS.Registry.QueueJob(OnQuestLogUpdated)
            else
                SkinFrame(frame, state)
            end
        end
    end
end

-- WorldMapMixin:OnShow can rebuild the list before its protected reading
-- emote. Queue the row writes after the native map open and coalesce rebuilds.
local function OnQuestLogUpdatedHook()
    QueueQuestRows(NS.IsCombatLocked())
end

local function PaintQuestLogMode()
    local locked = NS.IsCombatLocked()
    for frame, state in pairs(activeFrames) do
        if state.active then
            if not locked then
                SkinQuestLog(state, Field(frame, "QuestLog"))
            elseif state.generation and state.questTabsPending ~= TABS_QUEUED then
                QueueQuestTabs(state)
            end
        end
    end
end

-- QuestLogMixin fires after switching ContentFrames on both clients. The
-- legend has no native OnShow. Only a live observer may defer its first walk.
function WorldMapSkin.WatchesLegend(root)
    if not callbacksRegistered then return false end
    for frame, state in pairs(activeFrames) do
        local log = Field(frame, "QuestLog")
        if state.active and Safety.Public(log) and log == root then return true end
    end
    return false
end

function WorldMapSkin:OnQuestLogModeChanged()
    for frame, state in pairs(activeFrames) do
        local log = Field(frame, "QuestLog")
        local legend = Safety.Public(log) and not Safety.IsForbidden(log) and Field(log, "MapLegend")
        if state.active and Safety.Public(legend) and legend and Safety.Read(legend, "IsVisible") == true then
            NS.MenuMotion.ActivateDeferredPane(log, legend)
        end
    end
    if NS.Client.isForever then NS.Registry.QueueJob(PaintQuestLogMode)
    else PaintQuestLogMode() end
end

local function RefreshMapControls()
    for frame, state in pairs(activeFrames) do
        if state.active then NS.WindowControls.RefreshFrame(frame) end
    end
end

local function MapDisplayChanged()
    -- The initial display state can change inside WorldMapMixin:OnShow,
    -- before the protected emote and before Blizzard finishes its layout.
    if NS.Client.isForever then NS.Registry.QueueJob(RefreshMapControls)
    else RefreshMapControls() end
end

local function RegisterCallbacks()
    if callbacksRegistered then return end
    EventRegistry:RegisterCallback(SHOW_CALLBACK, WorldMapSkin.OnWorldMapShown, WorldMapSkin)
    EventRegistry:RegisterCallback(DISPLAY_MODE_CALLBACK, WorldMapSkin.OnQuestLogModeChanged, WorldMapSkin)
    EventRegistry:RegisterCallback("WorldMapMaximized", MapDisplayChanged, WorldMapSkin)
    EventRegistry:RegisterCallback("WorldMapMinimized", MapDisplayChanged, WorldMapSkin)
    callbacksRegistered = true
end

local function UnregisterCallbacksIfIdle()
    if not callbacksRegistered or next(activeFrames) ~= nil then return end
    callbacksRegistered = false
    EventRegistry:UnregisterCallback("WorldMapMaximized", WorldMapSkin)
    EventRegistry:UnregisterCallback("WorldMapMinimized", WorldMapSkin)
    EventRegistry:UnregisterCallback(SHOW_CALLBACK, WorldMapSkin)
    EventRegistry:UnregisterCallback(DISPLAY_MODE_CALLBACK, WorldMapSkin)
end

-- Cold combat opens can prepare the plain quest list while all map chrome,
-- window controls and protected work remain in the adapter's combat queue.
function WorldMapSkin.AttachCombatQuestLog(frame, owner)
    if not frame or not NS.IsCombatLocked() or Safety.IsForbidden(frame) then return false end
    local state = frameStates[frame]
    if state and state.active and state.owner ~= (owner or "worldMap") then return false end
    if not state then
        state = { surfaces = Kit.WeakSet(), questRows = Kit.WeakSet() }
        frameStates[frame] = state
        ObserveMapHide(frame)
    end
    state.owner, state.active = owner or "worldMap", true
    state.questMapReady = completedMapOpens[frame]
    activeFrames[frame] = state
    if NS.Client.isForever then AdoptCompletedMapOpen(frame, state) end
    NS.WorldMapQuests.Activate(state, frame)
    RegisterCallbacks()
    if not questLogUpdateHooked then
        questLogUpdateHooked = Kit.HookGlobal("QuestLogQuests_Update", OnQuestLogUpdatedHook)
    end
    NS.WorldMapQuests.QueueCombatRefresh()
    return true
end

function WorldMapSkin.Apply(frame, owner)
    frame = frame or _G.WorldMapFrame
    owner = owner or "worldMap"
    if not frame then return false, "missing-frame" end
    if NS.IsCombatLocked() then return false, "combat" end

    local state = frameStates[frame]
    if not state then
        state = { surfaces = Kit.WeakSet(), questRows = Kit.WeakSet() }
        frameStates[frame] = state
        ObserveMapHide(frame)
    end
    state.questMapReady = completedMapOpens[frame]
    state.owner = owner
    state.active = true
    activeFrames[frame] = state
    if NS.Client.isForever then AdoptCompletedMapOpen(frame, state) end
    NS.WorldMapQuests.Activate(state, frame)

    local applied, reason = SkinFrame(frame, state)
    if not applied then
        state.active = false
        activeFrames[frame] = nil
        NS.WorldMapQuests.Release(state)
        return false, reason
    end
    RegisterCallbacks()
    if not questLogUpdateHooked then
        questLogUpdateHooked = Kit.HookGlobal("QuestLogQuests_Update", OnQuestLogUpdatedHook)
    end
    if not state.navBarHooked then
        state.navBarHooked = Kit.HookFunction(Field(frame, "NavBar"), "Refresh",
            Safety.Isolated(function() OnNavBarRefreshed(state) end))
    end
    NS.QuestText.Activate(frame, owner)
    -- Blizzard loads the detail and exploration layers at zero alpha on first open.
    NS.GenericWindows.TrackMenuMotion(Field(frame, "QuestLog"), owner)
    return true
end

function WorldMapSkin.Disable(frame, owner)
    frame = frame or _G.WorldMapFrame
    owner = owner or "worldMap"
    if not frame then return false, "missing-frame" end
    if NS.IsCombatLocked() then return false, "combat" end

    local state = frameStates[frame]
    if state then
        state.active = false
        state.generation = nil
        state.questRows = Kit.WeakSet()
        activeFrames[frame] = nil
        if state.questTabsPending then ClearPendingTabs(state) end
        for _, record in pairs(questHovers) do
            if record.state == state then record.enabled, record.suppressed = false, false end
        end
        RefreshQuestHovers()
        NS.WorldMapQuests.Release(state)
    end

    NS.GenericWindows.Disable(owner)

    if state then
        NS.QuestText.Deactivate(frame, owner)
        Kit.HideSurfaces(state)
    end
    UnregisterCallbacksIfIdle()
    return true
end
