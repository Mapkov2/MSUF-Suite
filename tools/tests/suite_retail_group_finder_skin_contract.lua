local root = assert(arg[1], "Suite root required")
local skin = root .. "/MSUF_Suite_Skin/"
local owner = "blizzardWindows"
local combat, deferred = false, {}
local nativeOpening, nativeLoaded, loader = false, false, nil
local timers = {}
Enum = { LFGListFilter = { PvE = 1, PvP = 2 } }

securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return combat end
ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
C_Timer = { After = function(delay, callback)
    assert(delay == 0)
    timers[#timers + 1] = callback
end }
EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
    assert(addon == "Blizzard_GroupFinder" and not nativeLoaded and not loader)
    loader = callback
end }

hooksecurefunc = function(target, name, callback)
    if type(target) == "string" then target, name, callback = _G, target, name end
    local native = assert(target[name])
    target[name] = function(...)
        native(...)
        callback(...)
    end
end

local function RunTimers()
    local pending = timers
    timers = {}
    for _, callback in ipairs(pending) do callback() end
end

local function Widget(kind)
    local widget = { alpha = 1, shown = true, kind = kind or "Frame", hooks = {}, paints = 0 }
    function widget:GetObjectType() return self.kind end
    function widget:GetAlpha() return self.alpha end
    function widget:SetAlpha(alpha)
        assert(not combat)
        self.alpha = alpha
    end
    function widget:IsVisible() return self.shown end
    function widget:IsShown()
        self.shownReads = (self.shownReads or 0) + 1
        return self.shown
    end
    function widget:HookScript(event, fn) self.hooks[event] = fn end
    function widget:Show()
        self.shown = true
        if self.hooks.OnShow then self.hooks.OnShow(self) end
    end
    function widget:Hide() self.shown = false end
    function widget:SetShown(shown) self.shown = shown end
    function widget:GetRegions() return unpack(self.regions or {}) end
    function widget:GetNormalTexture() return self.Normal end
    function widget:GetHighlightTexture() return self.Highlight end
    function widget:GetPushedTexture() return self.Pushed end
    function widget:GetDisabledTexture() return self.Disabled end
    function widget:SetHighlightTexture(texture)
        self.Highlight = texture
        self.highlightWrites = (self.highlightWrites or 0) + 1
    end
    function widget:SetPushedTexture(texture) self.Pushed = texture end
    function widget:SetDisabledTexture(texture) self.Disabled = texture end
    function widget:CreateTexture() return Widget("Texture") end
    return widget
end

local function Button(kind)
    local button = Widget(kind or "Button")
    button.Middle, button.Highlight = Widget("Texture"), Widget("Texture")
    return button
end

local function Paint(target, spec)
    assert(not combat, "finder skinned a control in combat")
    assert(not nativeOpening or target.categoryID, "finder styled the window inside Blizzard's opening stack")
    target.paints = target.paints + 1
    local surface = target.surface or {}
    surface.spec, surface.visible, surface.stale = spec, true, false
    target.surface = surface
    return surface
end

local NS = { TutorialPointers = { Enable = function() end, Disable = function() end },
    Client = { isForever = false, IsAddOnLoaded = function() return nativeLoaded end },
    DB = { enabled = true, skins = {} },
    BlizzardCatalog = {},
    BlizzardYellow = { TrackFrame = function() end },
    GenericWindows = {
        IsCategoryEnabled = function(category) return category == "group" end,
        ApplyAll = function() return false, "unavailable" end,
    },
    WindowControls = { TrackFocus = function() end },
    IsCombatLocked = InCombatLockdown,
    Registry = { GetSurface = function(target) return target.surface end },
    Surface = {
        Attach = Paint, Ensure = Paint,
        IsWarm = function(button, spec, active)
            local surface = button.surface
            return surface and surface.spec == spec and surface.visible and surface.active == active and not surface.stale
        end,
        SetActive = function(button, active)
            Paint(button, button.surface.spec).active = active
            return true
        end,
        SkinOwnedButton = function(target, spec, active)
            local surface = Paint(target, spec)
            surface.kind, surface.active = "button", active
            surface.highlight = surface.highlight or Widget("Texture")
            surface.pushed = surface.pushed or Widget("Texture")
            surface.disabled = surface.disabled or Widget("Texture")
            surface.pushed.alpha = 1 -- The paint's vertex alpha is the region's alpha.
            return surface
        end,
        EnsureOwnedButtonHighlightLayer = function() end,
        SetNativeStateSync = function() end,
        SetVisible = function(target, visible) target.surface.visible = visible end,
    },
    CombatGate = {
        RunOrDefer = function(key, callback)
            if combat then deferred[key] = callback else callback() end
        end,
        Cancel = function(key) deferred[key] = nil end,
    },
    Checkmarks = {
        GetWindowAction = function() end,
        TrackButton = function(button) if button then button.tracked = true end end,
        TrackDropdown = function() end,
        UntrackDropdown = function() end,
        UntrackOwner = function() end,
    },
    WindowActionSkin = {},
}

for _, path in ipairs({
    "../tools/fixtures/appearance_safety.lua", "../MSUF_Suite/Appearance/Cosmetics.lua",
    "Rendering/ControlSkin.lua", "Adapters/AdapterKit.lua",
}) do
    assert(loadfile(skin .. path))("MSUF_Suite_Skin", NS)
end
assert(loadfile(arg[2] or skin .. "Adapters/CommonArt.lua"))("MSUF_Suite_Skin", NS)
assert(loadfile(arg[3] or skin .. "Adapters/Blizzard.lua"))("MSUF_Suite_Skin", NS)

-- Reload before the native frames exist. Even a catalog apply that returns
-- early must leave the exact Retail finder armed for Blizzard's load.
assert(not NS.Adapters.Apply(owner) and loader and #timers == 0,
    "the normal adapter path lost the Retail finder when the catalog or native addon was unavailable")

local function ScrollBox(row)
    local box = Widget()
    box.row = row
    function box:RegisterCallback(event, callback, context)
        assert(event == "OnInitializedFrame" and not self.initialized)
        self.initialized, self.context = callback, context
    end
    function box:UnregisterCallback(event, context)
        assert(event == "OnInitializedFrame" and self.context == context)
        self.initialized, self.context = nil, nil
    end
    function box:HasView() return true end
    function box:ForEachFrame(callback) callback(self.row) end
    function box:Initialize() self.initialized(self.context, self.row) end
    return box
end

local function Choice()
    local checkbox, disclosure = Button("CheckButton"), Button()
    checkbox.Normal, checkbox.Checked = Widget("Texture"), Widget("Texture")
    return { enableButton = checkbox, expandOrCollapseButton = disclosure, lockedIndicator = Widget("Texture") }
end

PVEFrame, PVEFrameBlueBg = Widget(), Widget("Texture")
PVEFrame.shown, PVEFrame.shadows = false, Widget()
PVEFrame.Inset = Widget()
GroupFinderFrame = { groupButton1 = Button(), groupButton3 = Button() }
local navigation = GroupFinderFrame.groupButton1
navigation.bg, navigation.ring, navigation.icon = Widget("Texture"), Widget("Texture"), Widget("Texture")
LFDQueueFrameFindGroupButton, RaidFinderFrameFindRaidButton = Button(), Button()
local findGroup = LFDQueueFrameFindGroupButton
local nativeHighlight = findGroup.Highlight
local specific, follower = Choice(), Choice()
local specificBox, followerBox = ScrollBox(specific), ScrollBox(follower)
LFDQueueFrame = { Specific = { ScrollBox = specificBox }, Follower = { ScrollBox = followerBox }, TypeDropdown = Button() }
local dropdown = LFDQueueFrame.TypeDropdown
dropdown.Background, dropdown.Arrow = Widget("Texture"), Widget("Texture")
LFDQueueFrameRoleButtonDPS = Button()
local role = LFDQueueFrameRoleButtonDPS
role.background, role.Normal = Widget("Texture"), Widget("Texture")
RaidFinderFrameBottomInset = Widget()
RaidFinderFrameBottomInset.NineSlice = { BottomEdge = Widget("Texture") }

local category, search, entry = Widget(), Widget(), Widget()
category.StartGroupButton, category.FindGroupButton = Button(), Button()
search.SearchBox, search.SignUpButton, search.AutoCompleteFrame = Widget("EditBox"), Button(), Widget()
search.AutoCompleteFrame.BottomBorder = Widget("Texture")
search.RefreshButton, role.checkButton = Button(), Button("CheckButton")
for _, button in ipairs({ search.RefreshButton, role.checkButton }) do
    button.Normal, button.Pushed = Widget("Texture"), Widget("Texture")
    button.nativePushed = button.Pushed
end
local result = Button()
result.ResultBG, result.BackgroundTexture = Widget("Texture"), Widget("Texture")
search.ScrollBox = ScrollBox(result)
local description, activity = Widget("ScrollFrame"), Widget()
description.TopTex, description.EditBox = Widget("Texture"), Widget("EditBox")
activity.BorderFrame = { NineSlice = { TopEdge = Widget("Texture") } }
activity.EntryBox, activity.SelectButton = Widget("EditBox"), Button()
entry.Description, entry.ActivityFinder, entry.ListGroupButton = description, { Dialog = activity }, Button()
LFGListFrame = { CategorySelection = category, SearchPanel = search, EntryCreation = entry }
LFGDungeonReadyPopup = Widget()
LFGDungeonReadyPopup.shown = false
LFGDungeonReadyDialog = { background = Widget("Texture"), enterButton = Button(), roleIcon = Widget("Texture") }

function GroupFinderFrame_ShowGroupFrame()
    assert(nativeOpening)
end
-- Mainline/LFGList.xml captures updateAll before the addon hooks the global.
-- The PvP stub reuses the PvE list and sets PvE filters first, then PvP.
local pvpCategories = { 4, 7, 8, 9, 6 }
function LFGListCategorySelection_UpdateCategoryButtons(selection)
    if not selection.CategoryButtons then return end
    local ids = LFGListFrame.baseFilters == Enum.LFGListFilter.PvP and pvpCategories or { 2 }
    for index, id in ipairs(ids) do
        local card = selection.CategoryButtons[index]
        if not card then
            card = Button()
            card.Icon, card.Cover, card.SelectedTexture = Widget("Texture"), Widget("Texture"), Widget("Texture")
            selection.CategoryButtons[index] = card
        end
        card.shown, card.categoryID, card.filters = true, id, 0
    end
    for index = #ids + 1, #selection.CategoryButtons do selection.CategoryButtons[index].shown = false end
end
category.updateAll = LFGListCategorySelection_UpdateCategoryButtons
function LFGListFrame_SetBaseFilters(list, filters)
    list.baseFilters = filters
    list.activePanel.updateAll(list.activePanel)
end
local function OpenPremadePVP()
    LFGListFrame.activePanel = category
    LFGListFrame_SetBaseFilters(LFGListFrame, Enum.LFGListFilter.PvE)
    LFGListFrame_SetBaseFilters(LFGListFrame, Enum.LFGListFilter.PvP)
end

local function OpenNativeFinder(shellAlreadyShown)
    nativeOpening = true
    if shellAlreadyShown then PVEFrame.shown = true else PVEFrame:Show() end
    GroupFinderFrame_ShowGroupFrame()
    nativeOpening = false
end

nativeLoaded = true
loader()
assert(not findGroup.surface and #timers == 0, "native addon loading painted a closed finder")
category.CategoryButtons = {}
nativeOpening = true
PVEFrame:Show()
OpenPremadePVP()
nativeOpening = false
local cards = category.CategoryButtons
assert(#cards == 5 and #timers == 1, "PvP must share the one deferred window pass")
for _, card in ipairs(cards) do
    assert(card.paints == 1 and card.Icon.alpha == 0 and card.Cover.alpha == 0,
        "first PvP filter pass left native cards visible until a later refresh")
    -- Retail can have a current card surface and both stock layers back at
    -- full opacity. No further list update is required to exhibit the bug.
    card.Icon:SetAlpha(1)
    card.Cover:SetAlpha(1)
    assert(not card.Icon:IsShown() and not card.Cover:IsShown(),
        "restored opacity exposed Blizzard artwork over the active Premade Groups skin")
    card.Icon:Show()
    card.Cover:SetShown(true)
    assert(not card.Icon:IsShown() and not card.Cover:IsShown() and card.shown and card.paints == 1,
        "native artwork reappeared or forced a repaint of the category button")
end
PVEFrame.shown = false
RunTimers()
assert(not findGroup.surface, "closing directly after the PvP click painted the hidden window")
combat = true
LFGDungeonReadyPopup:Show()
-- The native page selection can follow an early shell show that already ran.
OpenNativeFinder(true)
assert(#timers == 1, "native group selection did not schedule the missing paint")
RunTimers()
assert(next(deferred) and not findGroup.surface and not LFGDungeonReadyDialog.enterButton.surface,
    "first opening in combat did not defer both surfaces")
local function EndCombat()
    combat = false
    local pending = deferred
    deferred = {}
    for _, callback in pairs(pending) do callback() end
end
EndCombat()

assert(findGroup.surface and findGroup.Middle.alpha == 0 and RaidFinderFrameFindRaidButton.Middle.alpha == 0,
    "Dungeon and Raid Finder queue buttons kept the native skin")
assert(PVEFrame.Inset.surface and PVEFrameBlueBg.alpha == 0 and PVEFrame.shadows.alpha == 0
    and navigation.bg.alpha == 0 and navigation.ring.alpha == 0 and navigation.icon.alpha == 1,
    "the navigation kept native chrome or lost a category icon")
assert(dropdown.Background.alpha == 0 and dropdown.Arrow.alpha == 1 and role.background.alpha == 0 and role.Normal.alpha == 1,
    "queue controls kept native chrome or lost an arrow or role icon")
assert(RaidFinderFrameBottomInset.surface and RaidFinderFrameBottomInset.NineSlice.BottomEdge.alpha == 0,
    "Raid Finder's lower inset kept its native frame")
assert(category.StartGroupButton.Middle.alpha == 0 and category.FindGroupButton.Middle.alpha == 0
    and search.SignUpButton.Middle.alpha == 0 and entry.ListGroupButton.Middle.alpha == 0,
    "one of the Premade Groups actions remained red")
assert(search.SearchBox.surface and search.AutoCompleteFrame.BottomBorder.alpha == 0 and result.ResultBG.alpha == 0
    and result.BackgroundTexture.alpha == 1, "the search skin missed chrome or concealed a result status")
assert(description.surface and description.TopTex.alpha == 0 and not description.EditBox.surface
    and activity.EntryBox.surface and activity.BorderFrame.NineSlice.TopEdge.alpha == 0,
    "the listing form kept native borders or styled the protected inner edit box")
assert(LFGDungeonReadyDialog.background.alpha == 0 and LFGDungeonReadyDialog.enterButton.Middle.alpha == 0
    and LFGDungeonReadyDialog.roleIcon.alpha == 1, "the ready prompt missed its skin or lost a role icon")

for _, row in ipairs({ specific, follower }) do
    assert(row.enableButton.Normal.alpha == 0 and row.enableButton.Checked.alpha == 1
        and row.expandOrCollapseButton.tracked and row.lockedIndicator.alpha == 1,
        "a dungeon row lost its native state or kept its stock checkbox")
end
local reused = follower.enableButton
followerBox:Initialize()
assert(reused.paints == 1, "the pooled row repainted its fixed checkbox on reuse")
followerBox.row = Choice()
followerBox:Initialize()
assert(followerBox.row.enableButton.surface, "a late dungeon row missed the skin")
combat = true
followerBox.row = Choice()
followerBox:Initialize()
assert(next(deferred) and not followerBox.row.enableButton.surface, "combat row arrival lost its deferred pass")
EndCombat()
assert(followerBox.row.enableButton.surface, "combat row arrival missed the skin after combat")

NS.CommonArt.Disable(owner)
NS.ControlSkin.DisableOwner(owner)
NS.Cosmetics.RestoreOwner(owner)
OpenPremadePVP()
for _, card in ipairs(cards) do
    assert(not card.surface.visible and card.Icon:IsShown() and card.Cover:IsShown()
        and card.Icon.alpha == 1 and card.Cover.alpha == 1, "disabling the skin lost native PvP artwork")
end
assert(not specificBox.initialized and not followerBox.initialized and not search.ScrollBox.initialized
    and not next(deferred), "finder callbacks survived teardown")
assert(not findGroup.surface.visible and findGroup.Middle.alpha == 1 and findGroup.Highlight == nativeHighlight
    and PVEFrameBlueBg.alpha == 1 and reused.Normal.alpha == 1 and description.TopTex.alpha == 1,
    "turning off the skin failed to restore native art and button feedback")

PVEFrame.shown = false
NS.Adapters.Apply(owner)
category.CategoryButtons = {}
LFGListFrame_SetBaseFilters(LFGListFrame, Enum.LFGListFilter.PvE)
OpenNativeFinder(false)
assert(#timers == 1 and findGroup.Middle.alpha == 1, "shell show and native page selection did not coalesce")
RunTimers()
assert(findGroup.Middle.alpha == 0, "normal first open did not paint the queue button")
local queuePaints = findGroup.paints
OpenPremadePVP()
cards = category.CategoryButtons
assert(cards[5].surface and cards[5].Icon.alpha == 0, "PvP cards added after the PvE pass waited for an availability event")
for _ = 1, 10 do
    OpenPremadePVP()
    LFGListCategorySelection_UpdateCategoryButtons(category)
end
for _, card in ipairs(cards) do
    assert(card.paints == 1 and card.highlightWrites == 1, "unchanged PvP cards repainted or rebound their textures")
    assert(card.shownReads == 1, "current PvP cards queried native visibility again")
end
category.selectedCategory, category.selectedFilters = 7, 0
LFGListCategorySelection_UpdateCategoryButtons(category)
assert(cards[2].surface.active and cards[2].paints == 2 and cards[1].paints == 1,
    "a selection change must repaint only its card")
assert(cards[2].highlightWrites == 1 and NS.ControlSkin.states[cards[2]].requestedActive == true,
    "selection rebound the card textures or lost the requested state")
category.selectedFilters = 1
OpenPremadePVP()
assert(not cards[2].surface.active and cards[2].paints == 3, "the XML refresh missed a filter-only deselection")
assert(cards[2].highlightWrites == 1 and NS.ControlSkin.states[cards[2]].requestedActive == false,
    "deselection rebound the card textures or lost the requested state")
cards[3].surface.stale = true
OpenPremadePVP()
assert(cards[3].paints == 2 and cards[4].paints == 1, "a stale card failed to refresh independently")
combat = true
cards[5] = nil
OpenPremadePVP()
assert(next(deferred) and not cards[5].surface, "the PvP callback must defer new cards during combat")
EndCombat()
assert(cards[5].paints == 1 and cards[4].paints == 1, "combat catch-up missed a new card or repainted a current one")
assert(findGroup.paints == queuePaints and #timers == 0, "PvP updates repainted or rescheduled the window")
OpenNativeFinder(true)
assert(#timers == 0, "a warm group selection scheduled a full paint")
PVEFrame.shown = false
local newCategory = Button()
category.CategoryButtons = { newCategory }
LFGListCategorySelection_UpdateCategoryButtons(category)
assert(not newCategory.surface and #timers == 0, "a hidden category update painted the finder")
OpenNativeFinder(false)
RunTimers()
assert(newCategory.surface, "a category added while hidden missed its first visible paint")
assert(findGroup.paints == queuePaints, "a hidden category update invalidated the entire finder")

-- A profile or look change paints the controls again. Their pushed slot then
-- holds the skin's own texture: it is their pressed look, not Blizzard's art.
local function CheckPressed(when)
    for _, button in ipairs({ search.RefreshButton, role.checkButton }) do
        assert(button.Normal.alpha == 0 and button.Pushed == button.surface.pushed and button.Pushed.alpha == 1,
            "a finder button lost its pressed look " .. when)
    end
end
CheckPressed("on opening")
NS.Adapters.Apply(owner)
RunTimers()
CheckPressed("after a profile switch")
NS.Adapters.Apply(owner)
assert(#timers == 1, "a visible refresh did not schedule a paint")
NS.CommonArt.Disable(owner)
NS.ControlSkin.DisableOwner(owner)
NS.Cosmetics.RestoreOwner(owner)
RunTimers()
assert(findGroup.Middle.alpha == 1, "a queued paint survived disabling the finder")
for _, button in ipairs({ search.RefreshButton, role.checkButton }) do
    assert(button.Pushed == button.nativePushed and button.Pushed.alpha == 1 and button.Normal.alpha == 1,
        "turning off the skin kept a finder button's native states hidden")
end

NS.Client.isForever = true
assert(NS.CommonArt.Apply(owner) and not next(NS.CommonArt.owners) and not findGroup.surface.visible,
    "the Retail finder initialized in Forever")

print("Retail Group Finder chrome, pooled rows, combat and restoration passed")
