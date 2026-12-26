local rootPath = assert(arg[1], "Suite root required")
local secretCase = arg[2] == "secret"
local secretStrata = newproxy(true)
issecretvalue = function(value) return rawequal(value, secretStrata) end

-- Blizzard's callback isolation: an error is reported and the caller goes on.
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end
-- The client's frame clock: GetTime() stays the same within one frame.
local clock = 0
GetTime = function() return clock end

local function Texture(atlas)
    return { atlas = atlas, vertex = { 1, 1, 1, 1 },
        GetAtlas = function(self) return self.atlas end,
        GetVertexColor = function(self) return unpack(self.vertex) end,
        SetVertexColor = function(self, ...) self.vertex = { ... } end,
        GetAlpha = function(self) return self.alpha or 1 end,
        SetAlpha = function(self, alpha) self.alpha = alpha end,
        ClearAllPoints = function(self) self.points = {} end,
        SetPoint = function(self, ...) self.points = self.points or {}; self.points[#self.points + 1] = { ... } end,
        SetHeight = function() end,
        SetColorTexture = function() end,
        IsShown = function(self) return self.shown ~= false end,
        Show = function(self) self.shown = true end,
        Hide = function(self) self.shown = false end,
        SetShown = function(self, shown) self.shown = shown end }
end
local function Frame(regions)
    return { points = {}, width = 646, height = 540,
        frameStrata = "MEDIUM", frameLevel = 0,
        GetAlpha = function(self) return self.alpha or 1 end,
        SetAlpha = function(self, alpha) self.alpha = alpha end,
        GetFrameStrata = function(self) return self.frameStrata end,
        SetFrameStrata = function(self, value)
            assert(not issecretvalue(value), "character skin restored a secret strata")
            self.frameStrata = value
        end,
        GetFrameLevel = function(self) return self.frameLevel end,
        SetFrameLevel = function(self, value) self.frameLevel = value end,
        GetParent = function(self) return self.parent end,
        GetRegions = function() return unpack(regions or {}) end,
        GetNumPoints = function(self) return #self.points end,
        GetPoint = function(self, index) return unpack(self.points[index]) end,
        GetWidth = function(self) return self.width end,
        GetHeight = function(self) return self.height end,
        ClearAllPoints = function(self) self.points = {} end,
        SetPoint = function(self, ...) self.points[#self.points + 1] = { ... } end,
        SetSize = function(self, width, height) self.width, self.height = width, height end,
        CreateTexture = function() return Texture() end,
        CreateFontString = function()
            return { SetPoint = function() end, SetWidth = function() end,
                SetJustifyH = function() end,
                SetText = function(self, text) self.text = text end,
                SetTextColor = function() end,
                Show = function(self) self.shown = true end,
                Hide = function(self) self.shown = false end }
        end }
end

local leftArt = Texture("UI-Character-Info-General-BG")
local rightArt = Texture("UI-Character-Info-Stat-BG")
local left, right = Frame({ leftArt }), Frame({ rightArt })
left.width = 398
right.StoneBg = Texture("UI-Character-Info-Stat-StoneBG")
local dividerArt = Texture("common-framedivider")
local divider = Frame({ dividerArt })
function right:GetChildren() return divider end
local tabs = {}
for index = 1, 6 do
    tabs[index] = Frame()
    tabs[index].tooltipText = ({ "Character", "Reputation", "Skills",
        "PvP", "Currency", "Statistics" })[index]
    tabs[index].Icon = Texture()
    tabs[index].Background = Texture("common-sidetab")
    tabs[index].SelectedTexture = Texture("common-sidetab-selected")
    tabs[index].HighlightTexture = Texture("common-sidetab-hover")
end
local character = Frame()
character.LeftPaneHost, character.RightPaneHost = left, right
local metal = Texture("_UI-Frame-Metal-EdgeTop")
local portrait = Texture()
character.NineSlice, character.PortraitContainer = Frame({ metal }), Frame({ portrait })
character.FrameGlow, character.TitleContainer = Frame(), Frame()
character.NineSlice.TopEdge, character.PortraitContainer.portrait = metal, portrait
character.NineSlice:SetAlpha(.8)
local reputation = Frame()
reputation.parent = character
reputation.ScrollBox = Frame()
reputation.ReputationDetailFrame = Frame()
ReputationFrame = reputation
character.ModeTabs = Frame()
character.ModeTabs.Tabs = tabs
character.ModeTabs:SetPoint("TOPLEFT", character, "TOPRIGHT", 0, -30)
function character:UpdateTabLayout()
    for index, tab in ipairs(tabs) do
        tab:ClearAllPoints()
        tab:SetPoint("TOPLEFT", self.ModeTabs, "TOPLEFT", 0, -(index - 1) * 55)
    end
end
character:UpdateTabLayout()
character.selectedTab = 2
function character:SetSelectedModeTabByFrame(index) self.selectedTab = index end
function character:ShowSubFrame() end
character.TitleText = Texture()
CharacterFrame = character
local stripArt, stripEdge = Texture(), Texture()
PaperDollFrame = { TopBackgroundStripHost = { TopBackgroundStrip = stripArt, TopBackgroundStripBottomEdge = stripEdge } }
ScrollBoxListMixin = { Event = { OnInitializedFrame = "initialized" } }
local function StatRow(atlas)
    local row = Frame()
    row.Background = Texture(atlas)
    return row
end
local function StatsList()
    local pane, box = Frame(), Frame()
    pane.parent, pane.ScrollBox, pane.ScrollBar = character, box, Frame()
    pane.Border, pane.ClassBackground = Texture(), Texture()
    local scrollLine = Texture("UI-Character-Info-ScrollLine")
    pane.scrollLine = scrollLine
    function pane:GetRegions() return scrollLine end
    pane.ScrollBar.thumb, pane.ScrollBar.thumbTexture = Frame(), Texture()
    box.rows = { StatRow("UI-Character-Info-Title"), StatRow("UI-Character-Info-Line-Bounce2") }
    function box:HasView() return true end
    function box:ForEachFrame(callback)
        self.scans = (self.scans or 0) + 1
        for _, row in ipairs(self.rows) do callback(row) end
    end
    function box:RegisterCallback(event, callback, owner)
        assert(event == ScrollBoxListMixin.Event.OnInitializedFrame and not self.callback)
        self.callback, self.callbackOwner = callback, owner
    end
    function box:UnregisterCallback(event, owner)
        assert(event == ScrollBoxListMixin.Event.OnInitializedFrame and self.callbackOwner == owner)
        self.callback, self.callbackOwner = nil, nil
    end
    return pane
end
CharacterStatsPaneScrollBox, CharacterStatsPanePetScrollBox = StatsList(), StatsList()
local playerStats = CharacterStatsPaneScrollBox.ScrollBox
CharacterModelScene = Frame()
CharacterModelScene.BackgroundOverlay = Texture("UI-Character-Info-RaceBG-Overlay")
-- Blizzard_UIPanels_Game creates the stat pane with CharacterFrame.
CharacterStatsPane = Frame()
-- PaperDollFrame_SetItemLevel wrote Blizzard's own item-level text; the
-- skin shows its two-decimal text and gives Blizzard's back on disable.
local itemLevelValue = { text = "612",
    GetText = function(self) return self.text end,
    SetText = function(self, value) self.text = value end }
CharacterStatsPane.ItemLevelFrame = Frame()
CharacterStatsPane.ItemLevelFrame.Value = itemLevelValue
CharacterStatsPane.ItemLevelFrame.parent = CharacterStatsPane
GetAverageItemLevel = function() return 615.5, 612.25 end
PaperDollFrame_SetItemLevel = function() error("contract: the skin ran PaperDoll item-level code") end
local modelBackgrounds = {}
for _, name in ipairs({ "CharacterModelFrameBackgroundTopLeft",
    "CharacterModelFrameBackgroundTopRight", "CharacterModelFrameBackgroundBotLeft",
    "CharacterModelFrameBackgroundBotRight" }) do
    modelBackgrounds[#modelBackgrounds + 1] = Texture()
    _G[name] = modelBackgrounds[#modelBackgrounds]
end

local hooks = {}
local themeListeners = {}
local function themeListener(...)
    for _, callback in pairs(themeListeners) do callback(...) end
end
hooksecurefunc = function(target, method, callback)
    if type(target) == "string" then
        hooks[target] = method
        return
    end
    assert(target == character and (method == "SetSelectedModeTabByFrame"
        or method == "UpdateTabLayout" or method == "ShowSubFrame"))
    hooks[method] = callback
end
-- PaperDoll slot updates arrive through this global.
PaperDollItemSlotButton_Update = function() end
-- So do native stats updates.
PaperDollFrame_UpdateStats = function() end
local headSlot = Frame()
headSlot.Icon, headSlot.IconBorder = Texture(), Texture()
local slotGold = Texture("UI-Character-Info-GearSlot")
headSlot.BorderFrame = Frame({ slotGold })
CharacterHeadSlot = headSlot
-- Forever's ranged and ammo slots (Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml:863, :868).
local rangedSlot, ammoSlot = Frame(), Frame()
rangedSlot.Icon, rangedSlot.IconBorder = Texture(), Texture()
ammoSlot.Icon, ammoSlot.IconBorder = Texture(), Texture()
CharacterRangedSlot, CharacterAmmoSlot = rangedSlot, ammoSlot
PAPERDOLL_SIDEBARS = { "Stats", "Equipment", "Titles", "Pet" }
PaperDollSidebarTabs = Frame()
for index = 1, #PAPERDOLL_SIDEBARS do
    local background = Texture("UI-Character-Info-StatTab")
    local tab = Frame({ background })
    tab.TabBg, tab.Hider, tab.Highlight = Texture(), Texture(), Texture()
    tab.foreverBackground, tab.checkedArt = background, Texture("UI-Character-Info-StatTab-Selected")
    function tab:GetCheckedTexture() return self.checkedArt end
    _G["PaperDollSidebarTab" .. index] = tab
end
PaperDollFrame_UpdateSidebarTabs = function() end
local iconSpecs = {}
local combatLocked = false
-- Registry.QueueJob runs a job once on the next frame (Core/Registry.lua).
local queuedJobs = {}
local function QueueJob(job)
    for _, pending in ipairs(queuedJobs) do if pending == job then return end end
    queuedJobs[#queuedJobs + 1] = job
end
local function NextFrame()
    clock = clock + 1
    local jobs = queuedJobs
    queuedJobs = {}
    for _, job in ipairs(jobs) do job() end
end
local gamepadUI = false
-- Surface.Attach paints; Surface.Ensure leaves a surface alone that shows this
-- spec and was painted for the current generation (any settings notification
-- starts a new one, Rendering/Surface.lua).
local paint = { generation = 1, attaches = 0, ensures = 0, buttons = 0 }
local reusableControlSpecs = {}
local function AttachSurface(target, spec)
    paint.attaches = paint.attaches + 1
    target.surface, target.paintedFor, target.surfaceVisible = spec, paint.generation, true
    return spec
end
themeListeners.surfaceGeneration = function() paint.generation = paint.generation + 1 end
local ns = {
    Client = { isForever = true, IsGamepadUI = function() return gamepadUI end },
    DB = { theme = { look = "foreverGlass" } },
    Theme = { IsSolidScope = function() return false end, GetColor = function() return 0.7, 0.5, 0.3, 1 end },
    Registry = { AddListener = function(owner, callback) themeListeners[owner] = callback end, QueueJob = QueueJob,
        GetSurface = function(target) return target.surface end },
    SuiteOwnership = { Owns = function() return false end, Owned = function() return false end },
    IsCombatLocked = function() return combatLocked end,
    Safety = assert(loadfile(rootPath .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", {}),
    Surface = {
        Attach = AttachSurface,
        Ensure = function(target, spec)
            paint.ensures = paint.ensures + 1
            if target.surface == spec and target.surfaceVisible and target.paintedFor == paint.generation then return spec end
            return AttachSurface(target, spec)
        end,
        SetActive = function(target, active) target.active = active; return true end,
        SetVisible = function(target, shown) target.surfaceVisible = shown; return true end,
    },
    ControlSkin = {
        MarkFixedButtonSpec = function(spec, reusePaint)
            reusableControlSpecs[spec] = reusePaint
            return spec
        end,
        ApplyButton = function(tab, _, spec)
            paint.buttons = paint.buttons + 1
            tab.surface = spec
            return true
        end,
    },
    CharacterStats = { Apply = function() end, Disable = function() end },
    GearAnnotations = { IsWide = function() return false end },
    GearGeometry = { Owns = function() return false end, DeferStats = function() return false end },
    -- Square windows: no Round all windows, no Suite shapes.
    Geometry = { ShapedWindows = function() return false end },
    CharacterDetails = { Apply = function() end, Disable = function() end, views = {} },
    EQoLCharacter = { Apply = function() end, Disable = function() end },
    GenericWindows = { IsCategoryEnabled = function() return true end, ApplyDescendant = function(list) list.skinnedRows = true return true end },
    ScrollBarSkin = {
        PublicParts = function(bar)
            return { bar.thumb, bar.thumbTexture }, { kind = "minimal", thumb = bar.thumb, thumbRegions = { bar.thumbTexture } }
        end,
        Apply = function(bar, _, parts)
            if parts then assert(parts[bar.thumb] and parts[bar.thumbTexture], "the stats bar did not use the static visual contract") end
            bar.skinned = true
            return {}
        end,
    },
    CombatGate = { RunOrDefer = function(_, callback) callback(); return true end,
        Cancel = function() end },
    IconSkin = { Apply = function(_, _, spec)
        iconSpecs[#iconSpecs + 1] = spec
        return {}
    end },
}
assert(loadfile(rootPath .. "/MSUF_Suite/Appearance/Cosmetics.lua"))("MSUF_Suite", ns)
for _, file in ipairs({ "AdapterKit", "AdapterTextColors", "SharedChrome", "PaperDollChrome", "CharacterTabViews", "CharacterPanel" }) do
    assert(loadfile(rootPath .. "/MSUF_Suite_Skin/Adapters/" .. file .. ".lua"))("MSUF_Suite_Skin", ns)
end
if secretCase then
    character.ModeTabs.frameStrata = secretStrata
    tabs[2].frameStrata = secretStrata
end
assert(ns.CharacterPanel.Apply("blizzardWindows"))
assert(character.NineSlice:GetAlpha() == 0 and character.PortraitContainer:GetAlpha() == 0
    and character.FrameGlow:GetAlpha() == 1 and character.TitleContainer:GetAlpha() == 1,
    "Forever's native gold shell or portrait still covered the skin, or the title was hidden")
assert(metal:GetAlpha() == 1 and portrait:GetAlpha() == 1,
    "native changes to individual art pieces could bypass host-level suppression")
assert(dividerArt:GetAlpha() == 0 and headSlot.BorderFrame:GetAlpha() == 0
    and slotGold:GetAlpha() == 1 and headSlot.Icon:GetAlpha() == 1,
    "Forever's divider or decorative gear frame was retained, or the item icon was hidden")
assert(PaperDollSidebarTab1.foreverBackground:GetAlpha() == 0 and PaperDollSidebarTab1.checkedArt:GetAlpha() == 0,
    "the Forever sidebar retained Blizzard's gold tab frame")
for _, pane in ipairs({ CharacterStatsPaneScrollBox, CharacterStatsPanePetScrollBox }) do
    assert(pane.surface and pane.Border.alpha == 0 and pane.ClassBackground.alpha == 0 and pane.ScrollBar.skinned,
        "the visible Forever stats list retained its native chrome")
    assert(pane.scrollLine:GetAlpha() == 0 and pane.ScrollBar.thumb.surface
        and pane.ScrollBar.thumbTexture:GetAlpha() == 0, "the stat scrollbar retained native brown art")
    for _, row in ipairs(pane.ScrollBox.rows) do
        assert(row.surface and row.Background.alpha == 0, "a visible Forever stat header or row stayed unskinned")
    end
end
assert(stripArt.alpha == 0 and stripEdge.alpha == 0, "Forever's native PaperDoll header strip stayed visible")
assert(CharacterModelScene.BackgroundOverlay.alpha == 0, "Forever's model overlay retained the native art")
local recycled = playerStats.rows[2]
recycled.Background:Hide()
playerStats.callback(playerStats.callbackOwner, recycled)
assert(recycled.surfaceVisible == false, "recycling a row did not preserve the unstriped background")
recycled.Background:Show()
playerStats.callback(playerStats.callbackOwner, recycled)
assert(recycled.surfaceVisible == true, "a recycled striped row did not get its skin again")
local newRow = StatRow("UI-Character-Info-Line-Bounce2")
playerStats.callback(playerStats.callbackOwner, newRow)
assert(newRow.surface and newRow.Background.alpha == 0, "scrolling created an unskinned stat row")
assert(PaperDollSidebarTab4.surface, "70170 pet sidebar tab was not skinned")
assert(rangedSlot.surface and ammoSlot.surface, "Forever's ranged and ammo slots stayed unskinned (FV-10)")
rangedSlot.surface = nil
hooks.PaperDollItemSlotButton_Update(rangedSlot)
assert(rangedSlot.surface, "a native ranged slot update did not refresh its skin (FV-10)")
assert(hooks.PaperDollFrame_UpdateSidebarTabs, "native sidebar updates were not observed")
PaperDollSidebarTab4.surface = nil
clock = clock + 1 -- a later frame
hooks.PaperDollFrame_UpdateSidebarTabs()
assert(PaperDollSidebarTab4.surface, "native sidebar update lost the fourth tab")
-- A three-tab native layout leaves a stray fourth frame alone.
PAPERDOLL_SIDEBARS[4] = nil
PaperDollSidebarTab4.surface = nil
clock = clock + 1
hooks.PaperDollFrame_UpdateSidebarTabs()
assert(not PaperDollSidebarTab4.surface and PaperDollSidebarTab3.surface,
    "three-tab native layouts did not retain their own sidebar count")
PAPERDOLL_SIDEBARS[4] = "Pet"
clock = clock + 1
hooks.PaperDollFrame_UpdateSidebarTabs()
local function Parts(index) return ns.CharacterPanel.tabParts[tabs[index]] end
assert(itemLevelValue.text == "612.25 / 615.50", "the skin did not format the item level")
assert(left.surface.role == "panel" and right.surface.role == "panel"
    and leftArt.alpha == 0 and rightArt.alpha == 0 and right.StoneBg.alpha == 0,
    "Camelot panes did not receive the Forever material")
assert(reputation.ScrollBox.surface.role == "panel"
    and reputation.ReputationDetailFrame.surface.role == "card",
    "native Forever reputation content was not skinned")
assert(tabs[2].active and not tabs[1].active and not tabs[3].active
    and tabs[2].surface.activeRole == "navigationActive"
    and tabs[2].Background.alpha == 0,
    "Forever mode tabs lost their native selection state")
assert(character.ModeTabs.points[1][2] == character
    and character.ModeTabs.points[1][4] == 8
    and character.ModeTabs.points[1][5] == -26
    and character.ModeTabs.frameStrata == "HIGH"
    and character.ModeTabs.frameLevel >= 520
    and character.ModeTabs.width + 8 <= left.width - 34
    and tabs[2].points[1][4] > 0
    and Parts(2).label.shown == true
    and Parts(2).label.text == "Reputation"
    and tabs[2].Icon.alpha == 0 and character.TitleText:GetAlpha() == 1
    and Parts(2).rule.shown
    and not Parts(1).rule.shown,
    "Forever tabs did not form a visible, labelled row above the content")
assert(modelBackgrounds[1].vertex[1] == 0.36
    and modelBackgrounds[1].vertex[3] == 0.54,
    "Forever character model lost its toned race backdrop")
assert(hooks.SetSelectedModeTabByFrame, "native mode-tab update was not observed")
local currency = Frame()
currency.parent = character
currency.ScrollBox = Frame()
currency.DetailFrame = Frame()
TokenFrame = currency
character.selectedTab = 5
clock = clock + 1
hooks.SetSelectedModeTabByFrame()
assert(currency.ScrollBox.surface.role == "panel"
    and currency.DetailFrame.surface.role == "card"
    and tabs[5].active and Parts(5).rule.shown,
    "lazy native Forever currency content did not receive its skin")
character.selectedTab = 3
clock = clock + 1
hooks.SetSelectedModeTabByFrame()
assert(not tabs[2].active and tabs[3].active
    and Parts(3).rule.shown and not Parts(2).rule.shown,
    "native mode-tab change did not refresh the Forever selection")
assert(hooks.UpdateTabLayout, "native tab layout was not observed")
character:UpdateTabLayout()
hooks.UpdateTabLayout()
assert(tabs[3].points[1][4] > tabs[2].points[1][4],
    "native layout refresh undid the Forever icon rail")
assert(themeListeners[ns.CharacterPanel], "Forever tabs did not observe look changes")
ns.DB.theme.look = "midnight"
themeListener(nil, "theme", "look")
NextFrame()
assert(character.ModeTabs.points[1][3] == "TOPRIGHT"
    and Parts(2).label.shown == false
    and tabs[2].Icon.alpha == 1
    and character.ModeTabs.frameStrata == (secretCase and "HIGH" or "MEDIUM")
    and character.ModeTabs.frameLevel == 0
    and modelBackgrounds[1].vertex[1] == 1,
    "switching looks did not restore the native tabs")
ns.DB.theme.look = "foreverGlass"
themeListener(nil, "theme", "look")
NextFrame()
assert(Parts(2).label.shown == true and Parts(3).rule.shown
    and modelBackgrounds[1].vertex[1] == 0.36,
    "reselecting Forever did not restore the tab row and backdrop")
character.width = 398
character:UpdateTabLayout()
hooks.UpdateTabLayout()
assert(character.ModeTabs.points[1][3] == "TOPRIGHT"
    and character.ModeTabs.frameStrata == (secretCase and "HIGH" or "MEDIUM")
    and Parts(2).label.shown == false,
    "collapsed Forever panel did not fall back to accessible native side tabs")
character.width = 646
themeListener(nil, "profile", nil)
NextFrame()
assert(character.ModeTabs.frameStrata == "HIGH"
    and Parts(2).label.shown == true,
    "expanded Forever panel did not restore visible top tabs")
-- Forever's Gamepad UI: CharacterFrameTabIndicators is vertical (Camelot/
-- CharacterFrame.xml:606-610) and puts LB above the first and RB below the
-- last tab (Tab/TabIndicators.lua:66-72); the native rail stays, still skinned.
gamepadUI = true
clock = clock + 1
hooks.SetSelectedModeTabByFrame()
assert(character.ModeTabs.points[1][3] == "TOPRIGHT" and character.ModeTabs.points[1][5] == -30
    and tabs[3].points[1][2] == character.ModeTabs and tabs[3].points[1][4] == 0
    and tabs[3].points[1][5] == -110 and Parts(2).label.shown == false
    and tabs[2].surface and tabs[2].surface.fillVisible ~= false and tabs[3].active,
    "the Gamepad UI kept the horizontal tab row under its vertical LB/RB prompts (FV-12b)")
gamepadUI = false
clock = clock + 1
hooks.SetSelectedModeTabByFrame()
assert(character.ModeTabs.points[1][4] == 8 and Parts(2).label.shown == true,
    "leaving the Gamepad UI did not bring the Forever tab row back")

-- One opening frame repeats the selection and sidebar refresh up to three times
-- (PaperDollFrame_OnShow and RefreshRightPane both run Expand). Surfaces painted
-- for this generation are ensured, never repainted, and a repeat with unchanged
-- readable inputs in the same frame does no work. The next frame, a changed
-- input or a settings notification still repaints.
reputation.ReputationDetailFrame.ViewRenownButton = Frame()
local tab1 = PaperDollSidebarTab1
function tab1:GetChecked() return self.checked end
clock = clock + 1
local attaches, ensures, buttons, statScans = paint.attaches, paint.ensures, paint.buttons, playerStats.scans
hooks.SetSelectedModeTabByFrame()
local firstEnsures, firstButtons = paint.ensures, paint.buttons
hooks.SetSelectedModeTabByFrame()
hooks.SetSelectedModeTabByFrame()
assert(paint.attaches == attaches, "a warm mode-tab refresh repainted current surfaces instead of ensuring them")
assert(firstEnsures > ensures and firstButtons > buttons
    and paint.ensures == firstEnsures and paint.buttons == firstButtons,
    "a repeated mode-tab refresh in the same frame skinned the tabs and native panes again")
assert(playerStats.scans == statScans, "ordinary tab refreshes rescanned the stats list")
assert(reusableControlSpecs[reputation.ReputationDetailFrame.ViewRenownButton.surface],
    "the character action button did not opt in to reuse of its current paint")
hooks.PaperDollFrame_UpdateSidebarTabs()
local sidebarButtons = paint.buttons
hooks.PaperDollFrame_UpdateSidebarTabs()
hooks.PaperDollFrame_UpdateSidebarTabs()
assert(sidebarButtons > firstButtons and paint.buttons == sidebarButtons and paint.attaches == attaches,
    "a repeated sidebar refresh in the same frame skinned the sidebar tabs again")
assert(reusableControlSpecs[tab1.surface] and tab1.surface.active == false,
    "the inactive character sidebar tab did not reuse its current paint")
-- A changed selection, width or checked state within the frame runs in full.
character.selectedTab = 4
hooks.SetSelectedModeTabByFrame()
assert(paint.ensures > firstEnsures and tabs[4].active and not tabs[3].active,
    "a selection change in the same frame was skipped")
local selectedEnsures = paint.ensures
character.width = 647
hooks.SetSelectedModeTabByFrame()
assert(paint.ensures > selectedEnsures, "a width change in the same frame was skipped")
character.width, character.selectedTab = 646, 3
hooks.SetSelectedModeTabByFrame()
tab1.checked = true
hooks.PaperDollFrame_UpdateSidebarTabs()
assert(paint.buttons > sidebarButtons and tab1.surface.active == true,
    "a sidebar selection change in the same frame was skipped")
assert(reusableControlSpecs[tab1.surface], "the active character sidebar tab did not reuse its current paint")
-- The next frame runs both passes in full again.
local frameEnsures, frameButtons = paint.ensures, paint.buttons
clock = clock + 1
hooks.SetSelectedModeTabByFrame()
assert(paint.ensures > frameEnsures and paint.buttons > frameButtons, "the next frame's mode-tab refresh was skipped")
frameButtons = paint.buttons
hooks.PaperDollFrame_UpdateSidebarTabs()
assert(paint.buttons > frameButtons, "the next frame's sidebar refresh was skipped")
-- An unreadable selection is never a key: every pass runs.
if secretCase then
    character.selectedTab = secretStrata
    local secretEnsures = paint.ensures
    hooks.SetSelectedModeTabByFrame()
    local once = paint.ensures
    hooks.SetSelectedModeTabByFrame()
    assert(once > secretEnsures and paint.ensures - once == once - secretEnsures,
        "a secret selection was used as a pass key")
    character.selectedTab = 3
end
-- A settings notification starts a new paint generation; the theme job repaints.
attaches = paint.attaches
themeListener(nil, "profile", nil)
NextFrame()
assert(paint.attaches > attaches and tabs[3].paintedFor == paint.generation
    and reputation.ScrollBox.paintedFor == paint.generation
    and CharacterStatsPaneScrollBox.paintedFor == paint.generation
    and playerStats.rows[1].paintedFor == paint.generation,
    "a settings change did not repaint the warm character surfaces")
tab1.checked = nil

-- Blizzard's PaperDoll post-hooks: a raising pass is reported and never
-- reaches Blizzard's caller.
local getColor = ns.Theme.GetColor
ns.Theme.GetColor = function() error("contract: theme raised") end
local before = #reported
local finished = pcall(hooks.UpdateTabLayout)
ns.Theme.GetColor = getColor
assert(finished and #reported == before + 1,
    "a raising PaperDoll pass escaped into Blizzard's tab layout caller")

-- Slot updates repeat for every equipment change; the icon skin reuses one spec.
local specCount = #iconSpecs
hooks.PaperDollItemSlotButton_Update(headSlot)
hooks.PaperDollItemSlotButton_Update(headSlot)
assert(#iconSpecs == specCount + 2 and iconSpecs[#iconSpecs] == iconSpecs[#iconSpecs - 1],
    "every PaperDoll slot update built a new icon spec")
-- Native combat updates immediately refresh safe rows and their details.
local synced, statsPasses = {}, 0
ns.CharacterStats.SyncDetails = function(pane) synced[#synced + 1] = pane end
ns.CharacterStats.Apply = function() statsPasses = statsPasses + 1 end
assert(hooks.PaperDollFrame_UpdateStats, "native stats updates were not observed")
combatLocked = true
hooks.PaperDollFrame_UpdateStats()
combatLocked = false
assert(#synced == 1 and synced[1] == CharacterStatsPane and statsPasses == 1,
    "a stats update during combat did not refresh the safe stat pane")
hooks.PaperDollFrame_UpdateStats()
assert(#synced == 1 and statsPasses == 2, "an out-of-combat stats update did not run the stats pass")
-- DejaCharacterStats moves the item level and the class crest to its own list; the pane keeps both keys.
local foreignList, crest = Frame(), Texture()
function crest:GetParent() return foreignList end
CharacterStatsPane.ClassBackground, CharacterStatsPane.ItemLevelFrame.parent = crest, foreignList
itemLevelValue.text = "613"
hooks.PaperDollFrame_UpdateStats()
assert(itemLevelValue.text == "613" and crest:GetAlpha() == 1,
    "the skin wrote to the item level or class crest another addon had moved to its own list")
function crest:GetParent() return CharacterStatsPane end
CharacterStatsPane.ItemLevelFrame.parent = CharacterStatsPane
itemLevelValue.text = "612"
hooks.PaperDollFrame_UpdateStats()
assert(itemLevelValue.text == "612.25 / 615.50" and crest:GetAlpha() == 0,
    "the skin no longer styles the item level and class crest inside Blizzard's own pane")

assert(ns.CharacterPanel.Disable("blizzardWindows")
    and left.surfaceVisible == false and right.surfaceVisible == false
    and character.ModeTabs.points[1][3] == "TOPRIGHT"
    and Parts(2).label.shown == false
    and modelBackgrounds[1].vertex[1] == 1,
    "disabling the character skin left its materials visible")
-- GenericWindows.Disable releases the shared Blizzard Windows cosmetics owner
-- after CharacterPanel.Disable hides and unregisters the specialized surfaces.
ns.Cosmetics.RestoreOwner("blizzardWindows")
assert(character.NineSlice:GetAlpha() == .8 and character.PortraitContainer:GetAlpha() == 1
    and character.FrameGlow:GetAlpha() == 1 and headSlot.BorderFrame:GetAlpha() == 1 and dividerArt:GetAlpha() == 1,
    "disabling Character and equipment did not restore its native frame or slot art")
assert(CharacterStatsPaneScrollBox.ScrollBar.thumb.surfaceVisible == false
    and CharacterStatsPaneScrollBox.ScrollBar.thumbTexture:GetAlpha() == 1,
    "disabling Character and equipment did not restore the scrollbar thumb")
assert(itemLevelValue.text == "612", "disabling the character skin did not give back Blizzard's item level")
assert(not playerStats.callback and not CharacterStatsPanePetScrollBox.ScrollBox.callback
    and playerStats.rows[1].surfaceVisible == false and newRow.surfaceVisible == false
    and CharacterStatsPaneScrollBox.surfaceVisible == false,
    "disabling the character skin left a Forever stat surface or scroll callback active")
local categoryEnabled = ns.GenericWindows.IsCategoryEnabled
ns.GenericWindows.IsCategoryEnabled = function() return false end
assert(ns.CharacterPanel.Apply("blizzardWindows") and not playerStats.callback,
    "disabled Character and equipment reattached the native skin")
ns.GenericWindows.IsCategoryEnabled = categoryEnabled
-- Runtime state lives in side tables, not in fields on Blizzard's frames.
local blizzardFrames = { character, character.ModeTabs, CharacterModelScene, CharacterStatsPane }
for _, tab in ipairs(tabs) do blizzardFrames[#blizzardFrames + 1] = tab end
for _, frame in ipairs(blizzardFrames) do
    for key in pairs(frame) do
        assert(type(key) ~= "string" or not key:find("^_msuf"), "the skin wrote " .. key .. " onto a Blizzard frame")
    end
end
-- A FontString created without a template must get its font before the first write.
do
    local createChild, fontPath = ns.Safety.CreateChildFrame, ns.AdapterKit.FontPath
    local badgeFrame = Frame()
    badgeFrame.EnableMouse = function() end
    badgeFrame.CreateTexture = function()
        local fill = Texture()
        fill.SetAllPoints = function() end
        return fill
    end
    local text = badgeFrame:CreateFontString()
    badgeFrame.Show, badgeFrame.Hide = text.Show, text.Hide
    local fontWrites, textWrites = 0, 0
    local rejectFont = false
    text.SetFont = function(self, path)
        fontWrites = fontWrites + 1
        if rejectFont then return false end
        self.font = path
        return true
    end
    text.SetText = function(self, value)
        assert(self.font, "item level written before its font was set")
        self.text = value
        textWrites = textWrites + 1
    end
    badgeFrame.CreateFontString = function(_, _, _, template)
        text.font = template
        return text
    end
    ns.Safety.CreateChildFrame = function() return badgeFrame end
    ns.AdapterKit.FontPath = function() return "Fonts\\FRIZQT__.TTF" end

    local row, info = {}, { itemLevel = 18 }
    ns.PaperDollChrome.UpdateBadge(row, headSlot, info)
    assert(badgeFrame.shown and text.text == "18", "first item level did not appear")
    ns.PaperDollChrome.UpdateBadge(row, headSlot, info)
    info.itemLevel = 21
    ns.PaperDollChrome.UpdateBadge(row, headSlot, info)
    assert(text.text == "21" and fontWrites == 1 and textWrites == 2,
        "item level refresh rewrote an unchanged font or value")
    ns.PaperDollChrome.UpdateBadge(row, headSlot, nil)
    assert(not badgeFrame.shown, "empty equipment slot kept its item level")

    rejectFont = true
    ns.PaperDollChrome.UpdateBadge({}, headSlot, { itemLevel = 22 })
    assert(text.font == "GameFontNormalSmall" and text.text == "22", "unavailable font hid the item level")
    ns.Safety.CreateChildFrame, ns.AdapterKit.FontPath = createChild, fontPath
end
print("Suite Forever character: panes, mode tabs, item level and restore passed (secret strata: " .. tostring(secretCase) .. ")")
