local _, P = ...
local NS, S = P.NS, P.Suite
local O = P.Objectives
local Read = O.Read
local Finite = S.Finite
local Tr = S.Text

-- What the objective tracker's rows do: Blizzard's quest, achievement and
-- group finder actions and the context menus (see ObjectivesData.lua for
-- how the files fit together).

------------------------------------------------------------------ Blizzard actions
-- Whether a row click may open a Blizzard window from the Suite's code now.
-- In combat the panel manager refuses the call, so the player is told, the
-- same way for every row. Under the Gamepad UI nothing opens from here: the
-- click went to Blizzard's own button (row.secureWindow, O.RowPreClick) or
-- has none to go to. The quest log and a quest's details always open from
-- Blizzard's own button, on every client.
local function WindowAllowed()
    if NS.IsCombatLocked() then
        S.Print(NS.RestrictedNotice())
        return false
    end
    return S.CanOpenNativeWindow()
end
O.WindowAllowed = WindowAllowed

-- The group finder loads with Retail/Forever game UI. Achievement and
-- Adventure Guide bootstraps depend on game type, so those two are checked.
-- Each opens a panel of Blizzard's panel manager (ShowUIPanel), which refuses
-- the Suite's call in combat ("Interface action failed because of an AddOn",
-- CheckProtectedFunctionsAllowed) and under WoW Forever's Gamepad UI would
-- run the frame controls manager in it: they act only while
-- S.CanOpenNativeWindow allows (MSUF_Suite_Modules/MicroMenu.lua).
-- The quest log and a quest's details open only from Blizzard's own code: a
-- row's click goes to Blizzard's button (O.RowPreClick). Called from here,
-- QuestMapFrame_OpenToQuestDetails and OpenQuestLog would write the focused
-- quest and the map's id inside this addon's call; Blizzard's quest pins read
-- both on every super-tracking change, also while the map is closed, and
-- their SetPassThroughButtons is then blocked in combat. Without such a
-- button the world map opens through the panel manager's secure delegate
-- (S.ShowPanel, MicroMenu.lua), on the player's zone.
local function OpenQuestWindow()
    if S.CanOpenNativeWindow() then S.ShowPanel("worldMap") end
end

local function OpenAchievement(achievementID)
    if type(_G.ShowAchievementFrameForAchievement) == "function" and S.CanOpenNativeWindow() then
        _G.ShowAchievementFrameForAchievement(achievementID)
    end
end

local function OpenJournal()
    if type(_G.ToggleEncounterJournal) == "function" and S.CanOpenNativeWindow() then _G.ToggleEncounterJournal() end
end

local function WatchTogglePressed()
    -- Blizzard's QUESTWATCHTOGGLE binding defaults to Shift. Keep Shift working
    -- even when that binding has been customized by the player.
    return Read(IsModifiedClick, "QUESTWATCHTOGGLE") == true or Read(IsShiftKeyDown) == true
end

function O.InsertQuestChatLink(questID)
    if NS.ChatLocked() then return end
    local link = S.ReadText(GetQuestLink, questID)
    if link then ChatFrameUtil.InsertLink(link) end
end

local function CanUntrack(button)
    if Finite(button.recipeID) or Finite(button.contentID) then return true end
    if Finite(button.achievementID) then return true end
    if not Finite(button.questID) or not button.tracked then return false end
    if button.group == "world" then return true end
    return button.group ~= "bonus" and Read(QuestUtil.CanRemoveQuestWatch) == true
end

local function Untrack(button)
    if not CanUntrack(button) then return end
    if Finite(button.recipeID) then
        C_TradeSkillUI.SetRecipeTracked(button.recipeID, false, button.isRecraft == true)
    elseif Finite(button.contentID) then
        O.UntrackContent(button)
    elseif Finite(button.achievementID) then
        C_ContentTracking.StopTracking(Enum.ContentTrackingType.Achievement,
            button.achievementID, Enum.ContentTrackingStopType.Manual)
    elseif button.group == "world" then
        QuestUtil.UntrackWorldQuest(button.questID)
    else
        C_QuestLog.RemoveQuestWatch(button.questID)
    end
end

local function OpenRecipe(button)
    if not Finite(button.recipeID) or button.isRecraft or not WindowAllowed() then return end
    ProfessionsFrame_LoadUI()
    if Read(C_TradeSkillUI.IsRecipeProfessionLearned, button.recipeID) == true then
        C_TradeSkillUI.OpenRecipe(button.recipeID)
    else
        Professions.InspectRecipe(button.recipeID)
    end
end

function O.OnRecipeClick(button)
    if Read(IsModifiedClick, "RECIPEWATCHTOGGLE") == true or WatchTogglePressed() then
        Untrack(button)
    else
        OpenRecipe(button)
    end
end

-- The tracker rows and header are InsecureActionButtonTemplate buttons on
-- every client (ObjectivesTracker.lua). Under WoW Forever's Gamepad UI
-- (S.GamepadUI) a click that would open a Blizzard window or menu from the
-- Suite's code clicks Blizzard's own button from the template's handler
-- instead (out of combat, as the template acts), with the same mouse button.
-- Without the Gamepad UI a left click on the header, on a quest row or on a
-- collectible that opens the map goes the same way (they must open from
-- Blizzard's own code, see OpenQuestWindow); right clicks and every other row
-- stay with the Suite. The native tracker
-- stays shown at alpha 0 (Objectives.lua), so its blocks exist for the
-- quests it tracks, and their block headers answer as on Blizzard's tracker
-- (OnBlockHeaderClick, upstream/forever Blizzard_ObjectiveTracker; Blizzard's
-- own gamepad tracker clicks HeaderButton with RightButton the same way,
-- ObjectiveTrackerFrameMixin:OpenQuestOptionsFromTracker):
--   * quest and campaign quests (QuestObjectiveTrackerMixin): left opens the
--     quest's details, right Blizzard's quest menu, Abandon quest included;
--   * world quests (WorldQuestObjectiveTracker, showWorldQuests) and threat
--     quests in the bonus module (BonusObjectiveTrackerMixin): left opens the
--     quest's zone map when it has one, right Blizzard's stop-tracking menu
--     while the quest is watched; other bonus objectives answer nothing.
-- Without such a header a left click uses the quest log micro button, a
-- scenario's the Adventure Guide's (S.PanelButton), a recipe's the professions
-- window's and a Traveler's Log or collectible row's the nearest window's
-- (O.ContentPanelButton), and a right click opens the Suite's own menu
-- (S.ContextMenu).
local function TaskHeaderAnswers(module, questID, mouseButton)
    local threat = Read(C_QuestLog.IsThreatQuest, questID) == true
    if not (module.showWorldQuests == true or threat) then return false end
    if mouseButton == "LeftButton" then
        local mapID = Read(C_TaskQuest.GetQuestZoneID, questID)
        return Finite(mapID) and mapID > 0
    end
    return not threat and Read(QuestUtils_IsQuestWatched, questID) == true
end

-- The header of the block a native module shows for id, and that block.
local function NativeBlockHeader(module, id)
    local block = module and module:GetExistingBlock(id)
    if not S.Public(block) or not block then return end
    local used, header = block.used, block.HeaderButton
    if not S.Public(used) or not used or not S.Public(header) or not header or NS.Safety.IsForbidden(header) then return end
    if Read(header.IsShown, header) == true then return header, block end
end
O.NativeBlockHeader = NativeBlockHeader

local function NativeQuestHeader(row, mouseButton)
    local questID = row.questID
    if not Finite(questID) then return nil end
    local task = row.group == "world" or row.group == "bonus"
    local modules = task and { WorldQuestObjectiveTracker, BonusObjectiveTracker }
        or { QuestObjectiveTracker, CampaignQuestObjectiveTracker }
    for _, module in ipairs(modules) do
        local header = NativeBlockHeader(module, questID)
        if header and (not task or TaskHeaderAnswers(module, questID, mouseButton)) then
            return header
        end
    end
end

-- Blizzard's quest log button: the Gamepad UI's (S.PanelButton), elsewhere
-- the micro menu's, which runs ToggleQuestLog from Blizzard's own click. A
-- button that is shown takes Click() even while the micro menu is hidden.
local function QuestLogButton()
    local button = S.PanelButton("questLog")
    if button then return button end
    button = _G.QuestLogMicroButton
    if type(button) ~= "table" or NS.Safety.IsForbidden(button) then return nil end
    local shown, enabled = button:IsShown(), button:IsEnabled()
    if S.Public(shown) and shown == true and S.Public(enabled) and enabled == true then return button end
end

-- Progress notices share the native quest buttons with tracker rows. A notice
-- can also outlive its native tracker block, in which case it opens the log.
function O.QuestProgressButton(questID)
    if NS.IsCombatLocked() then return nil end
    if Finite(questID) and not WatchTogglePressed() then
        local row = { questID = questID }
        local header = NativeQuestHeader(row, "LeftButton")
        if header then return header end
        row.group = "world"
        header = NativeQuestHeader(row, "LeftButton")
        if header then return header end
    end
    return QuestLogButton()
end

local function WindowButton(row)
    if row.kind == "header" then return QuestLogButton() end
    if Finite(row.questID) then
        if O.CanCompleteQuest(row.questID) then return nil end
        return NativeQuestHeader(row, "LeftButton") or QuestLogButton()
    elseif row.group == "scenario" then
        return S.PanelButton("journal")
    elseif Finite(row.recipeID) then
        -- The professions window; a recraft row opens nothing.
        return not row.isRecraft and S.PanelButton("professions") or nil
    elseif Finite(row.contentID) then
        return O.ContentPanelButton(row)
    end
end

function O.IsQuestCollapseClick(row, mouseButton)
    return mouseButton == "LeftButton" and row.altCollapse and O.M.config.altClickQuestCollapse
        and IsAltKeyDown() and not WatchTogglePressed()
end

-- Pick the chat action before native delegation or the quest-watch binding.
-- Both bindings default to Shift, so an open chat box gives linking priority.
function O.RowPreClick(row, mouseButton)
    row.chatLinkClick = mouseButton == "LeftButton" and Finite(row.questID)
        and Read(IsModifiedClick, "CHATLINK") == true and Read(ChatFrameUtil.GetActiveWindow) ~= nil or nil
    local target
    local pinNavigate = row.focusPinned and mouseButton == "LeftButton" and not WatchTogglePressed()
    if not row.chatLinkClick and not pinNavigate and row.kind ~= "section" and not NS.IsCombatLocked()
        and not O.IsQuestCollapseClick(row, mouseButton) then
        if S.GamepadUI() then
            if mouseButton == "LeftButton" then
                target = not WatchTogglePressed() and WindowButton(row) or nil
            elseif mouseButton == "RightButton" then
                target = NativeQuestHeader(row, mouseButton)
            end
        elseif mouseButton == "LeftButton" and not WatchTogglePressed() then
            -- Without the Gamepad UI only the quest log, a quest's details and
            -- a collectible's map go to Blizzard's button; every other row
            -- keeps the Suite's own click and menu.
            if row.kind == "header" or Finite(row.questID) then
                target = WindowButton(row)
            elseif row.group == "collectibles" and Finite(row.contentID) then
                target = O.CollectibleMapHeader(row)
            end
        end
    end
    row:SetAttribute("type", target and "click" or nil)
    row:SetAttribute("clickbutton", target)
    row.secureWindow = target ~= nil or nil
end

-- The tracker's row and header buttons are InsecureActionButtonTemplate
-- buttons whose PreClick (O.RowPreClick) lets the template click Blizzard's
-- own button (out of combat, as the template acts); the Suite's click handler
-- runs after it.
function O.ClickButton(parent, onClick)
    local button = S.CreateFrame("Button", nil, parent, "InsecureActionButtonTemplate")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PreClick", O.RowPreClick)
    button:HookScript("OnClick", onClick)
    return button
end

function O.OnHeaderClick(header, mouseButton)
    if header.secureWindow then
        header.secureWindow = nil
        return
    end
    if mouseButton == "RightButton" then
        O.ShowQuestPinMenu(O.M, header)
    else
        OpenQuestWindow()
    end
end

function O.NavigatePinnedQuest(questID)
    if not Finite(questID) or NS.InCombat() then return end
    C_SuperTrack.SetSuperTrackedQuestID(questID)
end

------------------------------------------------------------------ group finder
-- The LFG list keeps state that the player's next search or group listing
-- reads (LFGListFrame_BeginFindQuestGroup in LFGList.lua sets the category
-- and the auto-create quest; C_LFGList.Search and CreateListing are
-- restricted). LFGListUtil_FindQuestGroup or PVEFrame_ShowFrame called from
-- here would write that state inside this addon's call and taint it. The
-- row's group button is therefore an InsecureActionButtonTemplate (the
-- tracker stays unprotected and group searches act only out of combat)
-- that clicks Blizzard's own buttons from Blizzard's
-- click handler:
--   * the green-eye button the hidden native tracker keeps for the quest
--     (QuestObjectiveFindGroupButtonMixin:OnClick runs the quest search);
--   * for a scenario, the find-group button of the native stage block
--     (ScenarioObjectiveTrackerFindGroupButtonMixin:OnClick runs
--     LFGListUtil_FindScenarioGroup, which reaches the same search);
--   * else the group finder micro button, its first tab and Premade Groups.
local NATIVE_QUEST_MODULES = { "QuestObjectiveTracker", "CampaignQuestObjectiveTracker",
    "WorldQuestObjectiveTracker", "BonusObjectiveTracker" }
local SHOW_PREMADE = "/click PVEFrameTab1\n/click GroupFinderFrameGroupButton3"
local OPEN_PREMADE = "/click LFDMicroButton\n" .. SHOW_PREMADE

-- Native modules create their right-edge frames on first use.
local function NativeGroupButton(questID)
    local setUp = QuestObjectiveFindGroupButtonMixin.SetUp
    for i = 1, #NATIVE_QUEST_MODULES do
        local module = _G[NATIVE_QUEST_MODULES[i]]
        local frames = module and module.usedRightEdgeFrames
        for _, frame in pairs(frames or {}) do
            if frame.used and frame.SetUp == setUp and frame:GetAttribute("questID") == questID then
                return frame
            end
        end
    end
end

-- The stage block (Blizzard_ObjectiveTracker loads at startup on every
-- supported client) creates its button on first use, shows it while
-- C_LFGList.CanCreateScenarioGroup allows it and keeps the scenario it was
-- set up for.
local function NativeScenarioGroupButton(scenarioID)
    local stageButton = ScenarioObjectiveTracker.StageBlock.findGroupButton
    if stageButton and stageButton:IsShown() and stageButton.scenarioID == scenarioID then return stageButton end
end

-- PreClick of the row's group button. It runs before Blizzard's click
-- handler and writes only the button's own attributes.
function O.FindGroupPreClick(button)
    local row = button.ownerRow
    local native
    if row.group == "scenario" then
        native = Finite(row.scenarioID) and NativeScenarioGroupButton(row.scenarioID)
    else
        native = row.questGroupSearch and Finite(row.questID) and NativeGroupButton(row.questID)
    end
    if native then
        button:SetAttribute("type", "click")
        button:SetAttribute("clickbutton", native)
    else
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", PVEFrame:IsShown() and SHOW_PREMADE or OPEN_PREMADE)
    end
end

-- A menu action runs in this addon's code: it opens the group finder window
-- through Blizzard's secure panel delegate (ShowUIPanel) and leaves the
-- quest search to the row's group button.
local function OpenGroupFinder()
    if not S.CanOpenNativeWindow() or NS.Client.isForever then return end
    ShowUIPanel(PVEFrame)
end

------------------------------------------------------------------ context menus
-- Menu labels are Blizzard's global strings; its own objective tracker uses
-- them on every supported client. Entries that open a Blizzard window or
-- dialog from the menu's (the Suite's) call are off while
-- S.CanOpenNativeWindow refuses; under the Gamepad UI the menu is the
-- Suite's own list (S.ContextMenu) and Abandon quest is off too
-- (QuestMapQuestOptions_AbandonQuest shows Blizzard's ABANDON_QUEST popup).
local function BuildAchievementMenu(root, entry)
    local achievementID = entry.achievementID
    O.FavoriteAction(O.M, root, achievementID)
    if type(_G.ShowAchievementFrameForAchievement) == "function" then
        root:CreateButton(OBJECTIVES_VIEW_ACHIEVEMENT, function()
            OpenAchievement(achievementID)
        end):SetEnabled(S.CanOpenNativeWindow())
    end
    if CanUntrack(entry) then
        root:CreateButton(OBJECTIVES_STOP_TRACKING, function() Untrack(entry) end)
    end
end

-- LFGListUtil_FindScenarioGroup would write the LFG list state inside this
-- menu call (see "group finder" above): the menu opens the window only and
-- the row's group button runs the scenario search.
local function BuildScenarioMenu(root, scenarioID)
    if type(_G.ToggleEncounterJournal) == "function" then
        root:CreateButton(ENCOUNTER_JOURNAL, OpenJournal):SetEnabled(S.CanOpenNativeWindow())
    end
    if not NS.Client.isForever and Finite(scenarioID)
        and Read(C_LFGList.CanCreateScenarioGroup, scenarioID) == true then
        root:CreateButton(Tr("Open group finder"), OpenGroupFinder):SetEnabled(S.CanOpenNativeWindow())
    end
end

local questLinkDialog
local function CopyQuestLink(questID)
    local path = NS.Client.isForever and "/forever/" or "/"
    questLinkDialog = questLinkDialog or S.QoLCopyDialog("Copy Wowhead link", "Copy this URL with Ctrl+C", 500)
    S.QoLShowCopy(questLinkDialog, ("https://www.wowhead.com%squest=%d"):format(path, questID))
end

local function BuildQuestMenu(root, entry)
    local questID, group = entry.questID, entry.group
    local task = group == "world" or group == "bonus"
    O.GuideActions(root, questID)
    if not task then O.AddQuestPinAction(O.M, root, questID) end
    local windows = S.CanOpenNativeWindow()
    if entry.findGroup then root:CreateButton(Tr("Open group finder"), OpenGroupFinder):SetEnabled(windows) end
    local current = Read(C_SuperTrack.GetSuperTrackedQuestID)
    local selected = Finite(current) and current == questID
    root:CreateButton(selected and STOP_SUPER_TRACK_QUEST or SUPER_TRACK_QUEST, function()
        C_SuperTrack.SetSuperTrackedQuestID(selected and 0 or questID)
    end)
    local navigation = S.Navigation
    if navigation and navigation.owner and navigation.owner.config.trackerLinks then
        root:CreateButton(Tr("Navigate to quest"), function() navigation.FocusQuest(questID) end)
    end
    if CanUntrack(entry) then
        root:CreateButton(OBJECTIVES_STOP_TRACKING, function() Untrack(entry) end)
    end
    if Finite(questID) and questID > 0 and questID == math.floor(questID) then
        root:CreateButton(Tr("Copy Wowhead link"), function() CopyQuestLink(questID) end)
    end
    if not task and Read(C_QuestLog.IsPushableQuest, questID) == true
        and Read(IsInGroup) == true then
        root:CreateButton(SHARE_QUEST, function() QuestUtil.ShareQuest(questID) end)
    end
    if not task and Read(C_QuestLog.CanAbandonQuest, questID) == true then
        root:CreateButton(ABANDON_QUEST_ABBREV, function()
            if not S.GamepadUI() then QuestMapQuestOptions_AbandonQuest(questID) end
        end):SetEnabled(not S.GamepadUI())
    end
end

-- What a row shows now. Rows are pooled: one can pass to another entry, shown again in the same update, under
-- an open menu, so the menu keeps the entry it was opened for and never reads the row again.
local function MenuEntry(row)
    return { group = row.group, questID = row.questID, tracked = row.tracked, findGroup = row.findGroup,
        achievementID = row.achievementID, scenarioID = row.scenarioID, recipeID = row.recipeID, isRecraft = row.isRecraft,
        contentID = row.contentID, contentType = row.contentType }
end

-- extra(root) adds entries below the row's own (the scenario heading's group moves).
local function ShowContextMenu(button, extra)
    local group, title = button.group, button.menuTitle or Tr("Objective")
    if not (Finite(button.questID) or Finite(button.achievementID) or Finite(button.recipeID)
        or Finite(button.contentID) or group == "scenario") or O.IsPopUp(button) then return end
    local entry = MenuEntry(button)
    S.ContextMenu(button, function(_, root)
        root:CreateTitle(title)
        if Finite(entry.contentID) then
            O.BuildContentMenu(root, entry)
        elseif Finite(entry.recipeID) then
            if not entry.isRecraft then
                root:CreateButton(PROFESSIONS_TRACKING_VIEW_RECIPE, function() OpenRecipe(entry) end):SetEnabled(S.CanOpenNativeWindow())
            end
            root:CreateButton(PROFESSIONS_UNTRACK_RECIPE, function() Untrack(entry) end)
        elseif Finite(entry.achievementID) then
            BuildAchievementMenu(root, entry)
        elseif group == "scenario" then
            BuildScenarioMenu(root, entry.scenarioID)
        else
            BuildQuestMenu(root, entry)
        end
        if extra then extra(root) end
    end)
end

-- Retail ff5f9e75a and Forever 733304ddc, Blizzard_ObjectiveTracker/
-- Blizzard_ObjectiveTrackerShared.xml + .lua. Keep the template's OnClick:
-- the native quest action takes a log index, not a bag slot or a hotkey.
local function ItemIndex(button)
    local id = button.ownerRow.questID
    local index = Finite(id) and Read(C_QuestLog.GetLogIndexForQuestID, id)
    if Finite(index) and index > 0 and Read(GetQuestLogSpecialItemInfo, index) == button.itemLink then return index end
end

local function ItemDown(button, mouse)
    button.untrackID = nil
    if mouse ~= "LeftButton" then return end
    local index = ItemIndex(button)
    if index and not WatchTogglePressed() then
        button:SetAttribute("questLogIndex", index)
        button:RegisterForClicks("LeftButtonUp")
    else
        button:RegisterForClicks()
        if index then button.untrackID = button.ownerRow.questID end
    end
end

local function ItemUp(button, mouse)
    if not Read(button.IsMouseOver, button) then return end
    if mouse == "LeftButton" and not button.untrackID then
        local index = ItemIndex(button)
        if not index then
            button:RegisterForClicks()
        elseif index ~= button:GetAttribute("questLogIndex") then
            button:SetAttribute("questLogIndex", index)
        end
    elseif mouse == "RightButton" then
        ShowContextMenu(button.ownerRow)
    elseif mouse == "LeftButton" and button.untrackID and button.untrackID == button.ownerRow.questID then
        button.untrackID = nil
        Untrack(button.ownerRow)
    end
end

local function OnItemEnter(button)
    local index = ItemIndex(button)
    if not index then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetQuestLogSpecialItem(index)
    GameTooltip:Show()
end

function O.EnsureItemButton(row, onLeave)
    if row.itemButton then return row.itemButton end
    local button = S.CreateFrame("Button", nil, row, "QuestObjectiveItemButtonTemplate")
    -- Only the action belongs to the native template. Our own instance uses
    -- the tracker's event-driven count and cooldown, without a range poll.
    button:SetScript("OnUpdate", nil)
    button:SetScript("OnShow", nil)
    button:SetScript("OnHide", onLeave)
    button:SetScript("OnEvent", nil)
    button:UnregisterAllEvents()
    button:SetSize(22, 22)
    button:EnableMouse(true)
    button.Cooldown:EnableMouse(false)
    button.HotKey:Hide()
    button.NormalTexture:Hide()
    button:SetScript("OnMouseDown", ItemDown)
    button:SetScript("OnMouseUp", ItemUp)
    button:SetScript("OnEnter", OnItemEnter)
    button:SetScript("OnLeave", onLeave)
    button.icon:SetAllPoints(button)
    S.PrepareIconTexture(button.icon, true)
    button.ownerRow, row.itemButton = row, button
    return button
end

O.OpenQuestWindow, O.OpenAchievement, O.OpenJournal = OpenQuestWindow, OpenAchievement, OpenJournal
O.WatchTogglePressed, O.Untrack, O.ShowContextMenu = WatchTogglePressed, Untrack, ShowContextMenu
